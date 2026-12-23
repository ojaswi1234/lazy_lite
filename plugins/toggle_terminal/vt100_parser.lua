-- vt100_parser.lua
-- High-throughput, regex-batch-accelerated VT100/ANSI/UTF-8 terminal parser in Lua.
-- Supports Windows ConPTY + Linux/macOS/WSL PTY streams (pip, npm, go, apt, rich, tqdm).

local STATE_GROUND    = 0
local STATE_ESCAPE    = 1
local STATE_CSI_ENTRY = 2
local STATE_CSI_PARAM = 3
local STATE_OSC       = 4
local STATE_STR       = 5
local STATE_ESC_SKIP1 = 6

local _ASCII_CHAR = {}
for b = 32, 126 do
  _ASCII_CHAR[b] = string.char(b)
end

-- Nearest basic ANSI 0..7 + bold flag from xterm-256 index
local function ansi256_to_basic(idx)
  if not idx or idx < 0 then return 7, false end
  if idx < 8 then return idx, false end
  if idx < 16 then return idx - 8, true end
  if idx >= 232 then
    local gray = (idx - 232) * 10 + 8
    if gray < 64 then return 0, false
    elseif gray < 160 then return 0, true
    elseif gray < 216 then return 7, false
    else return 7, true end
  end
  local c = idx - 16
  local r6 = math.floor(c / 36)
  local g6 = math.floor((c % 36) / 6)
  local b6 = c % 6
  local r = (r6 > 0) and (r6 * 40 + 55) or 0
  local g = (g6 > 0) and (g6 * 40 + 55) or 0
  local b = (b6 > 0) and (b6 * 40 + 55) or 0
  local rb = (r >= 128) and 1 or 0
  local gb = (g >= 128) and 2 or 0
  local bb = (b >= 128) and 4 or 0
  local bright = (math.max(r, g, b) >= 195)
  return rb + gb + bb, bright
end

local function rgb_to_basic(r, g, b)
  r = tonumber(r) or 0
  g = tonumber(g) or 0
  b = tonumber(b) or 0
  local mx = math.max(r, g, b)
  local mn = math.min(r, g, b)
  if mx - mn < 36 and mx < 105 then
    return (mx < 45) and 0 or 0, (mx >= 45)
  end
  local rb = (r >= 115) and 1 or 0
  local gb = (g >= 115) and 2 or 0
  local bb = (b >= 115) and 4 or 0
  return rb + gb + bb, (mx >= 195)
end

local Terminal = {}
Terminal.__index = Terminal

function Terminal.new(cols, rows)
  local self = setmetatable({}, Terminal)
  self.cols = math.max(1, cols or 80)
  self.rows = math.max(1, rows or 24)
  self.grid = {}
  self.cursor_x = 1
  self.cursor_y = 1
  self.pending_wrap = false

  self.fg = 7
  self.bg = 0
  self.bold = false

  self.scroll_top = 1
  self.scroll_bot = self.rows

  self.saved_x = 1
  self.saved_y = 1
  self.saved_fg = 7
  self.saved_bg = 0
  self.saved_bold = false

  self.scrollback = {}
  self.max_scrollback = 3000
  self._row_pool = {}

  for y = 1, self.rows do
    self.grid[y] = self:_alloc_line(self.cols)
  end

  self.state = STATE_GROUND
  self.params = {}
  self.param_val = 0
  self.has_param = false
  self.csi_private = false
  self.conpty_clear_lines = 0
  self.was_cleared = false

  self._utf8_buf = nil
  self._utf8_need = 0
  self._osc_buf = ""
  self.on_osc = nil

  self._version = 1
  self._cached_h_ver = 0
  self._cached_h_val = 1

  return self
end

function Terminal:_alloc_line(cols)
  local pool = self._row_pool
  local np = #pool
  local fg, bg, bold = self.fg, self.bg, self.bold
  if np > 0 then
    local line = pool[np]
    pool[np] = nil
    local cur_len = #line
    for x = 1, cols do
      local c = line[x]
      if c then
        c.char = ' '
        c.fg = fg
        c.bg = bg
        c.bold = bold
      else
        line[x] = { char = ' ', fg = fg, bg = bg, bold = bold }
      end
    end
    for x = cols + 1, cur_len do
      line[x] = nil
    end
    line._dirty = true
    line._draw_chunks = nil
    return line
  end
  local line = { _dirty = true }
  for x = 1, cols do
    line[x] = { char = ' ', fg = fg, bg = bg, bold = bold }
  end
  return line
end

function Terminal:empty_line_for_cols(cols)
  return self:_alloc_line(cols)
end

function Terminal:empty_line()
  return self:_alloc_line(self.cols)
end

function Terminal:_push_scrollback(row)
  row._dirty = true
  row._draw_chunks = nil
  local sb = self.scrollback
  sb[#sb + 1] = row
  local limit = self.max_scrollback
  if #sb > limit + 400 then
    local drop = #sb - limit
    local pool = self._row_pool
    for j = 1, drop do
      if #pool < 96 then
        pool[#pool + 1] = sb[j]
      end
    end
    local total = #sb
    table.move(sb, drop + 1, total, 1)
    for j = total - drop + 1, total do
      sb[j] = nil
    end
  end
end

function Terminal:clear_all()
  for y = 1, self.rows do
    local row = self.grid[y]
    if row then
      row._dirty = true
      row._draw_chunks = nil
      for x = 1, self.cols do
        local cell = row[x]
        if cell then
          cell.char = ' '
          cell.fg = 7
          cell.bg = 0
          cell.bold = false
        end
      end
    end
  end
  self.scrollback = {}
  self.cursor_x = 1
  self.cursor_y = 1
  self.pending_wrap = false
  self.was_cleared = true
  self._version = self._version + 1
end

function Terminal:resize(cols, rows)
  cols = math.max(1, cols)
  rows = math.max(1, rows)
  if self.cols == cols and self.rows == rows then return end

  if rows < self.rows then
    local diff = self.rows - rows
    local bottom_empty = self.rows - self.cursor_y
    local remove_bottom = math.min(diff, math.max(0, bottom_empty))
    local remove_top = diff - remove_bottom

    for i = 1, remove_bottom do
      local dropped = self.grid[#self.grid]
      self.grid[#self.grid] = nil
      if dropped and #self._row_pool < 96 then
        self._row_pool[#self._row_pool + 1] = dropped
      end
    end

    for i = 1, remove_top do
      local top_line = table.remove(self.grid, 1)
      if top_line then
        self:_push_scrollback(top_line)
      end
    end

    self.cursor_y = math.max(1, self.cursor_y - remove_top)
  elseif rows > self.rows then
    local diff = rows - self.rows
    local pull_count = 0
    if self.cursor_y >= self.rows then
      pull_count = math.min(diff, #self.scrollback)
    end

    for i = 1, pull_count do
      local line = table.remove(self.scrollback)
      line._dirty = true
      table.insert(self.grid, 1, line)
    end

    self.cursor_y = self.cursor_y + pull_count

    local pad_count = diff - pull_count
    for i = 1, pad_count do
      table.insert(self.grid, self:_alloc_line(cols))
    end
  end

  local fg, bg, bold = self.fg, self.bg, self.bold
  for y = 1, rows do
    local row = self.grid[y]
    if row then
      row._dirty = true
      row._draw_chunks = nil
      if cols > self.cols then
        for x = self.cols + 1, cols do
          row[x] = { char = ' ', fg = fg, bg = bg, bold = bold }
        end
      elseif cols < self.cols then
        for x = cols + 1, self.cols do
          row[x] = nil
        end
      end
    end
  end

  if self.cursor_x > cols then self.cursor_x = cols end
  self.cols = cols
  self.rows = rows
  self.scroll_top = 1
  self.scroll_bot = rows
  self.pending_wrap = false
  self._version = self._version + 1
end

function Terminal:scroll_region_up(n)
  n = n or 1
  local top = math.max(1, self.scroll_top or 1)
  local bot = math.min(self.rows, self.scroll_bot or self.rows)
  if top >= bot then return end
  n = math.min(n, bot - top + 1)
  for _ = 1, n do
    local removed = table.remove(self.grid, top)
    if removed then
      if top == 1 then
        self:_push_scrollback(removed)
      elseif #self._row_pool < 96 then
        self._row_pool[#self._row_pool + 1] = removed
      end
    end
    table.insert(self.grid, bot, self:_alloc_line(self.cols))
  end
  self._version = self._version + 1
end

function Terminal:scroll_region_down(n)
  n = n or 1
  local top = math.max(1, self.scroll_top or 1)
  local bot = math.min(self.rows, self.scroll_bot or self.rows)
  if top >= bot then return end
  n = math.min(n, bot - top + 1)
  for _ = 1, n do
    local removed = table.remove(self.grid, bot)
    if removed and #self._row_pool < 96 then
      self._row_pool[#self._row_pool + 1] = removed
    end
    table.insert(self.grid, top, self:_alloc_line(self.cols))
  end
  self._version = self._version + 1
end

function Terminal:line_feed()
  self.pending_wrap = false
  local bot = self.scroll_bot or self.rows
  if self.cursor_y == bot then
    self:scroll_region_up(1)
  elseif self.cursor_y < self.rows then
    self.cursor_y = self.cursor_y + 1
  end
end

function Terminal:print_char(c)
  if c ~= ' ' then
    self.conpty_clear_lines = 0
  end
  if self.pending_wrap then
    self.cursor_x = 1
    self:line_feed()
    self.pending_wrap = false
  end
  local row = self.grid[self.cursor_y]
  if row then
    local cell = row[self.cursor_x]
    if cell then
      cell.char = c
      cell.fg = self.fg
      cell.bg = self.bg
      cell.bold = self.bold
      row._dirty = true
    end
  end
  if self.cursor_x < self.cols then
    self.cursor_x = self.cursor_x + 1
  else
    self.pending_wrap = true
  end
end

-- High-speed batch feed: fast-paths contiguous printable ASCII runs without per-byte Lua calls
function Terminal:feed(data)
  if not data or data == "" then return end
  local len = #data
  local pos = 1
  local byte = string.byte
  local sub = string.sub
  local find = string.find

  while pos <= len do
    if self.state == STATE_GROUND and self._utf8_need == 0 then
      local sp = find(data, "[\000-\031\127-\255]", pos)
      local run_end = sp and (sp - 1) or len
      if run_end >= pos then
        local fg, bg, bold = self.fg, self.bg, self.bold
        local cols = self.cols
        local p = pos
        while p <= run_end do
          if self.pending_wrap then
            self.cursor_x = 1
            self:line_feed()
            self.pending_wrap = false
          end
          local row = self.grid[self.cursor_y]
          local avail = cols - self.cursor_x + 1
          local rem = run_end - p + 1
          local take = (rem < avail) and rem or avail
          local cx = self.cursor_x
          for k = 0, take - 1 do
            local ch = _ASCII_CHAR[byte(data, p + k)]
            if ch ~= ' ' then self.conpty_clear_lines = 0 end
            local cell = row[cx + k]
            cell.char = ch
            cell.fg = fg
            cell.bg = bg
            cell.bold = bold
          end
          row._dirty = true
          p = p + take
          if cx + take - 1 >= cols then
            self.cursor_x = cols
            self.pending_wrap = true
          else
            self.cursor_x = cx + take
          end
        end
        if not sp then break end
        pos = sp
      end
    elseif self.state == STATE_OSC then
      local esc_pos = find(data, "[\007\027]", pos)
      if not esc_pos then
        if self.on_osc and #self._osc_buf < 512 then
          self._osc_buf = self._osc_buf .. sub(data, pos, math.min(len, pos + 511 - #self._osc_buf))
        end
        pos = len + 1
        break
      end
      if self.on_osc and esc_pos > pos and #self._osc_buf < 512 then
        self._osc_buf = self._osc_buf .. sub(data, pos, math.min(esc_pos - 1, pos + 511 - #self._osc_buf))
      end
      local payload = self._osc_buf
      self._osc_buf = ""
      local eb = byte(data, esc_pos)
      if eb == 0x07 then
        self.state = STATE_GROUND
        pos = esc_pos + 1
      else
        -- ESC inside OSC: either ESC \ (ST) ends OSC, or another ESC starts new escape sequence
        self.state = STATE_GROUND
        if esc_pos + 1 <= len and byte(data, esc_pos + 1) == 0x5C then
          pos = esc_pos + 2
        else
          pos = esc_pos
        end
      end
      if self.on_osc and payload and #payload > 0 then
        pcall(self.on_osc, payload)
      end
      goto continue_loop
    elseif self.state == STATE_STR then
      local esc_pos = find(data, "\027", pos, true)
      if not esc_pos then
        pos = len + 1
        break
      end
      self.state = STATE_GROUND
      if esc_pos + 1 <= len and byte(data, esc_pos + 1) == 0x5C then
        pos = esc_pos + 2
      else
        pos = esc_pos
      end
      goto continue_loop
    elseif self.state == STATE_CSI_ENTRY or self.state == STATE_CSI_PARAM then
      while pos <= len do
        local b = byte(data, pos)
        if b >= 0x30 and b <= 0x39 then
          self.param_val = self.param_val * 10 + (b - 0x30)
          self.has_param = true
          self.state = STATE_CSI_PARAM
          pos = pos + 1
        elseif b == 0x3B or b == 0x3A then
          self.params[#self.params + 1] = self.has_param and self.param_val or 0
          self.param_val = 0
          self.has_param = false
          self.state = STATE_CSI_PARAM
          pos = pos + 1
        elseif b >= 0x3C and b <= 0x3F then
          self.csi_private = true
          self.state = STATE_CSI_PARAM
          pos = pos + 1
        elseif b >= 0x20 and b <= 0x2F then
          self.state = STATE_CSI_PARAM
          pos = pos + 1
        elseif b >= 0x40 and b <= 0x7E then
          if self.has_param then
            self.params[#self.params + 1] = self.param_val
          elseif self.state == STATE_CSI_PARAM and #self.params > 0 then
            self.params[#self.params + 1] = 0
          end
          if not self.csi_private then
            self:dispatch_csi(b)
          end
          self.state = STATE_GROUND
          pos = pos + 1
          break
        else
          -- ESC / CR / LF inside CSI handled by process_byte
          self:process_byte(b)
          pos = pos + 1
          break
        end
      end
      goto continue_loop
    end

    do
      local b = byte(data, pos)
      -- Complete multi-byte UTF-8 sequence if active or starting
      if self.state == STATE_GROUND and (self._utf8_need > 0 or b >= 0xC2) then
        if self._utf8_need > 0 then
          if b >= 0x80 and b <= 0xBF then
            self._utf8_buf = self._utf8_buf .. sub(data, pos, pos)
            self._utf8_need = self._utf8_need - 1
            pos = pos + 1
            if self._utf8_need == 0 then
              local ch = self._utf8_buf
              self._utf8_buf = nil
              self:print_char(ch)
            end
          else
            self._utf8_buf = nil
            self._utf8_need = 0
            -- Reprocess current byte cleanly
          end
          goto continue_loop
        elseif b >= 0xC2 and b <= 0xF4 then
          local seq_len = (b < 0xE0) and 2 or ((b < 0xF0) and 3 or 4)
          if pos + seq_len - 1 <= len then
            local valid = true
            for k = 1, seq_len - 1 do
              local nb = byte(data, pos + k)
              if nb < 0x80 or nb > 0xBF then valid = false; break end
            end
            if valid then
              self:print_char(sub(data, pos, pos + seq_len - 1))
              pos = pos + seq_len
              goto continue_loop
            end
          else
            self._utf8_buf = sub(data, pos, pos)
            self._utf8_need = seq_len - 1
            pos = pos + 1
            goto continue_loop
          end
        end
      end

      self:process_byte(b)
      pos = pos + 1
    end
    ::continue_loop::
  end

  self._version = self._version + 1
end

function Terminal:process_byte(b)
  if b == 0x1B then
    self.state = STATE_ESCAPE
    self._utf8_buf = nil
    self._utf8_need = 0
    return
  end

  if self.state == STATE_GROUND then
    if b >= 0x20 and b <= 0x7E then
      self:print_char(_ASCII_CHAR[b] or string.char(b))
    elseif b == 0x0A or b == 0x0B or b == 0x0C then
      self:line_feed()
    elseif b == 0x0D then
      self.cursor_x = 1
      self.pending_wrap = false
    elseif b == 0x08 then
      self.pending_wrap = false
      if self.cursor_x > 1 then self.cursor_x = self.cursor_x - 1 end
    elseif b == 0x09 then
      self.pending_wrap = false
      local next_tab = ((math.floor((self.cursor_x - 1) / 8) + 1) * 8) + 1
      self.cursor_x = math.min(self.cols, next_tab)
    end

  elseif self.state == STATE_ESCAPE then
    if b == 0x5B then -- '[' CSI
      self.state = STATE_CSI_ENTRY
      self.params = {}
      self.param_val = 0
      self.has_param = false
      self.csi_private = false
    elseif b == 0x5D then -- ']' OSC (titles, hyperlinks, taskbar progress 9;4;...)
      self._osc_buf = ""
      self.state = STATE_OSC
    elseif b == 0x50 or b == 0x58 or b == 0x5E or b == 0x5F then -- DCS, SOS, PM, APC
      self.state = STATE_STR
    elseif b == 0x28 or b == 0x29 or b == 0x2A or b == 0x2B or b == 0x20 or b == 0x23 then -- Charset designate etc.
      self.state = STATE_ESC_SKIP1
    elseif b == 0x37 then -- DECSC ('7') save cursor
      self.saved_x = self.cursor_x
      self.saved_y = self.cursor_y
      self.saved_fg = self.fg
      self.saved_bg = self.bg
      self.saved_bold = self.bold
      self.state = STATE_GROUND
    elseif b == 0x38 then -- DECRC ('8') restore cursor
      self.cursor_x = math.max(1, math.min(self.cols, self.saved_x or 1))
      self.cursor_y = math.max(1, math.min(self.rows, self.saved_y or 1))
      self.fg = self.saved_fg or 7
      self.bg = self.saved_bg or 0
      self.bold = self.saved_bold or false
      self.pending_wrap = false
      self.state = STATE_GROUND
    elseif b == 0x4D then -- RI ('M') reverse index
      self.pending_wrap = false
      if self.cursor_y <= (self.scroll_top or 1) then
        self:scroll_region_down(1)
      else
        self.cursor_y = self.cursor_y - 1
      end
      self.state = STATE_GROUND
    elseif b == 0x45 then -- NEL ('E')
      self.cursor_x = 1
      self:line_feed()
      self.state = STATE_GROUND
    elseif b == 0x63 then -- RIS ('c') reset
      self.fg = 7
      self.bg = 0
      self.bold = false
      self.scroll_top = 1
      self.scroll_bot = self.rows
      self:clear_all()
      self.state = STATE_GROUND
    else
      self.state = STATE_GROUND
    end

  elseif self.state == STATE_ESC_SKIP1 then
    self.state = STATE_GROUND

  elseif self.state == STATE_OSC then
    if b == 0x07 then
      self.state = STATE_GROUND
    end

  elseif self.state == STATE_STR then
    -- Consumed up to ESC in feed()

  elseif self.state == STATE_CSI_ENTRY or self.state == STATE_CSI_PARAM then
    if b >= 0x30 and b <= 0x39 then -- '0'-'9'
      self.param_val = self.param_val * 10 + (b - 0x30)
      self.has_param = true
      self.state = STATE_CSI_PARAM
    elseif b == 0x3B or b == 0x3A then -- ';' or ':' (sub-params)
      self.params[#self.params + 1] = self.has_param and self.param_val or 0
      self.param_val = 0
      self.has_param = false
      self.state = STATE_CSI_PARAM
    elseif b >= 0x3C and b <= 0x3F then -- Private markers '<', '=', '>', '?'
      self.csi_private = true
      self.state = STATE_CSI_PARAM
    elseif b >= 0x20 and b <= 0x2F then -- Intermediate bytes
      self.state = STATE_CSI_PARAM
    elseif b >= 0x40 and b <= 0x7E then -- Final byte
      if self.has_param then
        self.params[#self.params + 1] = self.param_val
      elseif self.state == STATE_CSI_PARAM and #self.params > 0 then
        self.params[#self.params + 1] = 0
      end
      if not self.csi_private then
        self:dispatch_csi(b)
      end
      self.state = STATE_GROUND
    elseif b == 0x0A or b == 0x0D then
      -- Execute embedded CR/LF inside CSI gracefully (rare ConPTY edge case)
      if b == 0x0A then self:line_feed() else self.cursor_x = 1; self.pending_wrap = false end
    end
  end
end

function Terminal:dispatch_csi(action)
  local char = _ASCII_CHAR[action] or string.char(action)
  local params = self.params

  if char == 'H' or char == 'f' then -- CUP / HVP
    local row = math.max(1, params[1] or 1)
    local col = math.max(1, params[2] or 1)
    if row == 0 then row = 1 end
    if col == 0 then col = 1 end
    self.cursor_y = math.min(row, self.rows)
    self.cursor_x = math.min(col, self.cols)
    self.pending_wrap = false
    if self.cursor_y == 1 and self.cursor_x == 1 then
      if (self.conpty_clear_lines or 0) >= math.min(self.rows - 1, 5) then
        self.scrollback = {}
        self.was_cleared = true
      end
    end
    self.conpty_clear_lines = 0

  elseif char == 'A' then -- CUU
    local n = params[1] or 1
    if n < 1 then n = 1 end
    self.cursor_y = math.max(1, self.cursor_y - n)
    self.pending_wrap = false

  elseif char == 'B' then -- CUD
    local n = params[1] or 1
    if n < 1 then n = 1 end
    self.cursor_y = math.min(self.rows, self.cursor_y + n)
    self.pending_wrap = false

  elseif char == 'C' then -- CUF
    local n = params[1] or 1
    if n < 1 then n = 1 end
    self.cursor_x = math.min(self.cols, self.cursor_x + n)
    self.pending_wrap = false

  elseif char == 'D' then -- CUB
    local n = params[1] or 1
    if n < 1 then n = 1 end
    self.cursor_x = math.max(1, self.cursor_x - n)
    self.pending_wrap = false

  elseif char == 'E' then -- CNL
    local n = params[1] or 1
    if n < 1 then n = 1 end
    self.cursor_y = math.min(self.rows, self.cursor_y + n)
    self.cursor_x = 1
    self.pending_wrap = false

  elseif char == 'F' then -- CPL
    local n = params[1] or 1
    if n < 1 then n = 1 end
    self.cursor_y = math.max(1, self.cursor_y - n)
    self.cursor_x = 1
    self.pending_wrap = false

  elseif char == 'G' or char == '`' then -- CHA / HPA (heavily used by pip, npm, apt, tqdm)
    local col = params[1] or 1
    if col < 1 then col = 1 end
    self.cursor_x = math.min(self.cols, col)
    self.pending_wrap = false

  elseif char == 'd' then -- VPA
    local row = params[1] or 1
    if row < 1 then row = 1 end
    self.cursor_y = math.min(self.rows, row)
    self.pending_wrap = false

  elseif char == 'J' then -- ED
    local n = params[1] or 0
    if n == 0 then
      for x = self.cursor_x, self.cols do self:clear_cell(x, self.cursor_y) end
      for y = self.cursor_y + 1, self.rows do
        for x = 1, self.cols do self:clear_cell(x, y) end
      end
    elseif n == 1 then
      for y = 1, self.cursor_y - 1 do
        for x = 1, self.cols do self:clear_cell(x, y) end
      end
      for x = 1, self.cursor_x do self:clear_cell(x, self.cursor_y) end
    elseif n == 2 then
      for y = 1, self.rows do
        for x = 1, self.cols do self:clear_cell(x, y) end
      end
      self.scrollback = {}
      self.was_cleared = true
    elseif n == 3 then
      self.scrollback = {}
      self.was_cleared = true
    end

  elseif char == 'K' then -- EL (inlined hot loop for progress bars)
    local n = params[1] or 0
    local row = self.grid[self.cursor_y]
    if row then
      local s_col = (n == 0) and self.cursor_x or 1
      local e_col = (n == 1) and self.cursor_x or self.cols
      local fg, bg, bold = self.fg, self.bg, self.bold
      local mutated = false
      for x = s_col, e_col do
        local cell = row[x]
        if cell and (cell.char ~= ' ' or cell.fg ~= fg or cell.bg ~= bg or cell.bold ~= bold) then
          cell.char = ' '
          cell.fg = fg
          cell.bg = bg
          cell.bold = bold
          mutated = true
        end
      end
      if mutated then row._dirty = true end
    end
    if self.cursor_x == 1 then
      if self.cursor_y == 1 then
        self.conpty_clear_lines = 1
      elseif self.cursor_y == (self.conpty_clear_lines or 0) + 1 then
        self.conpty_clear_lines = self.cursor_y
      else
        self.conpty_clear_lines = 0
      end
    else
      self.conpty_clear_lines = 0
    end

  elseif char == 'L' then -- IL (Insert Line)
    local n = params[1] or 1
    if n < 1 then n = 1 end
    local bot = math.min(self.rows, self.scroll_bot or self.rows)
    if self.cursor_y <= bot then
      n = math.min(n, bot - self.cursor_y + 1)
      for _ = 1, n do
        local rem = table.remove(self.grid, bot)
        if rem and #self._row_pool < 96 then self._row_pool[#self._row_pool + 1] = rem end
        table.insert(self.grid, self.cursor_y, self:_alloc_line(self.cols))
      end
    end

  elseif char == 'M' then -- DL (Delete Line)
    local n = params[1] or 1
    if n < 1 then n = 1 end
    local bot = math.min(self.rows, self.scroll_bot or self.rows)
    if self.cursor_y <= bot then
      n = math.min(n, bot - self.cursor_y + 1)
      for _ = 1, n do
        local rem = table.remove(self.grid, self.cursor_y)
        if rem and #self._row_pool < 96 then self._row_pool[#self._row_pool + 1] = rem end
        table.insert(self.grid, bot, self:_alloc_line(self.cols))
      end
    end

  elseif char == 'S' then -- SU (Scroll Up)
    local n = params[1] or 1
    if n < 1 then n = 1 end
    self:scroll_region_up(n)

  elseif char == 'T' then -- SD (Scroll Down)
    local n = params[1] or 1
    if n < 1 then n = 1 end
    self:scroll_region_down(n)

  elseif char == 'r' then -- DECSTBM (Scrolling Region, used by apt/dpkg in WSL)
    local top = params[1] or 1
    local bot = params[2] or self.rows
    if top < 1 then top = 1 end
    if bot < 1 or bot > self.rows then bot = self.rows end
    if top < bot then
      self.scroll_top = top
      self.scroll_bot = bot
    else
      self.scroll_top = 1
      self.scroll_bot = self.rows
    end
    self.cursor_x = 1
    self.cursor_y = 1
    self.pending_wrap = false

  elseif char == 's' then -- SCP
    self.saved_x = self.cursor_x
    self.saved_y = self.cursor_y

  elseif char == 'u' then -- RCP
    self.cursor_x = math.max(1, math.min(self.cols, self.saved_x or 1))
    self.cursor_y = math.max(1, math.min(self.rows, self.saved_y or 1))
    self.pending_wrap = false

  elseif char == '@' then -- ICH
    local n = params[1] or 1
    if n < 1 then n = 1 end
    local row = self.grid[self.cursor_y]
    if row then
      for i = self.cols, self.cursor_x + n, -1 do
        row[i] = row[i - n]
      end
      for i = self.cursor_x, math.min(self.cols, self.cursor_x + n - 1) do
        row[i] = { char = ' ', fg = self.fg, bg = self.bg, bold = self.bold }
      end
      row._dirty = true
    end

  elseif char == 'P' then -- DCH
    local n = params[1] or 1
    if n < 1 then n = 1 end
    local row = self.grid[self.cursor_y]
    if row then
      for i = self.cursor_x, self.cols - n do
        row[i] = row[i + n]
      end
      for i = math.max(1, self.cols - n + 1), self.cols do
        row[i] = { char = ' ', fg = self.fg, bg = self.bg, bold = self.bold }
      end
      row._dirty = true
    end

  elseif char == 'X' then -- ECH
    local n = params[1] or 1
    if n < 1 then n = 1 end
    for x = self.cursor_x, math.min(self.cols, self.cursor_x + n - 1) do
      self:clear_cell(x, self.cursor_y)
    end

  elseif char == 'm' then -- SGR
    local np = #params
    if np == 0 then
      self.fg = 7
      self.bg = 0
      self.bold = false
      return
    end
    local i = 1
    while i <= np do
      local param = params[i]
      if param == 0 then
        self.fg = 7
        self.bg = 0
        self.bold = false
      elseif param == 1 then
        self.bold = true
      elseif param == 22 then
        self.bold = false
      elseif param >= 30 and param <= 37 then
        self.fg = param - 30
      elseif param == 38 then
        local mode = params[i + 1]
        if mode == 5 and params[i + 2] then
          local c, br = ansi256_to_basic(params[i + 2])
          self.fg = c
          if br then self.bold = true end
          i = i + 2
        elseif mode == 2 and params[i + 4] then
          local c, br = rgb_to_basic(params[i + 2], params[i + 3], params[i + 4])
          self.fg = c
          if br then self.bold = true end
          i = i + 4
        end
      elseif param == 39 then
        self.fg = 7
      elseif param >= 40 and param <= 47 then
        self.bg = param - 40
      elseif param == 48 then
        local mode = params[i + 1]
        if mode == 5 and params[i + 2] then
          local c = ansi256_to_basic(params[i + 2])
          self.bg = c
          i = i + 2
        elseif mode == 2 and params[i + 4] then
          local c = rgb_to_basic(params[i + 2], params[i + 3], params[i + 4])
          self.bg = c
          i = i + 4
        end
      elseif param == 49 then
        self.bg = 0
      elseif param >= 90 and param <= 97 then
        self.fg = param - 90
        self.bold = true
      elseif param >= 100 and param <= 107 then
        self.bg = param - 100
      end
      i = i + 1
    end
  end
end

function Terminal:clear_cell(x, y)
  local row = self.grid[y]
  local cell = row and row[x]
  if cell then
    cell.char = ' '
    cell.fg = self.fg
    cell.bg = self.bg
    cell.bold = self.bold
    row._dirty = true
  end
end

function Terminal:render_text()
  local lines = {}
  for y = 1, self.rows do
    local row = self.grid[y]
    local chars = {}
    for x = 1, self.cols do
      chars[x] = row[x].char
    end
    lines[y] = table.concat(chars)
  end
  return table.concat(lines, "\n")
end

function Terminal:get_absolute_line(y)
  local sb_len = #self.scrollback
  if y <= sb_len then
    return self.scrollback[y]
  else
    return self.grid[y - sb_len]
  end
end

function Terminal:get_content_height()
  local sb_len = #self.scrollback
  local cy = self.cursor_y or 1
  if self._cached_h_ver == self._version and self._cached_h_sb == sb_len and self._cached_h_cy == cy and self._cached_h_val then
    return self._cached_h_val
  end
  local last_y = cy
  for y = self.rows, 1, -1 do
    local row = self.grid[y]
    if row then
      local has_text = false
      for x = 1, self.cols do
        local cell = row[x]
        if cell and cell.char and cell.char ~= ' ' and cell.char ~= '' and cell.char ~= '\0' then
          has_text = true
          break
        end
      end
      if has_text then
        last_y = math.max(last_y, y)
        break
      end
    end
  end
  local h = sb_len + last_y
  self._cached_h_ver = self._version
  self._cached_h_sb = sb_len
  self._cached_h_cy = cy
  self._cached_h_val = h
  return h
end

return Terminal
