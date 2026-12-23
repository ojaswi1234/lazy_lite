-- mod-version:3
-- Stylised bottom status bar (VS Code style) with Git branch indicator.

local core    = require "core"
local system = require "system"
local style   = require "core.style"
local common  = require "core.common"
local process = require "process"

local _BG_CONTRAST_KEY = ""
local _BG_CONTRAST_VAL = nil
local _BORDER_CONTRAST_KEY = ""
local _BORDER_CONTRAST_VAL = nil
local _LEFT_ITEMS_BUF = {}
local _RIGHT_ITEMS_BUF = {}

local function get_contrast_bg(bg, is_border)
  if type(bg) ~= "table" then return bg end
  local r, g, b, a = bg[1] or 0, bg[2] or 0, bg[3] or 0, bg[4] or 255
  local key = r .. "," .. g .. "," .. b .. "," .. a
  if is_border and _BORDER_CONTRAST_KEY == key and _BORDER_CONTRAST_VAL then
    return _BORDER_CONTRAST_VAL
  elseif not is_border and _BG_CONTRAST_KEY == key and _BG_CONTRAST_VAL then
    return _BG_CONTRAST_VAL
  end
  local lum = (r * 0.299 + g * 0.587 + b * 0.114)
  local res
  if lum > 128 then
    res = { math.max(0, math.floor(r * 0.92)), math.max(0, math.floor(g * 0.92)), math.max(0, math.floor(b * 0.92)), a }
  else
    res = { math.min(255, math.floor(r + (255 - r) * 0.08)), math.min(255, math.floor(g + (255 - g) * 0.08)), math.min(255, math.floor(b + (255 - b) * 0.08)), a }
  end
  if is_border then
    _BORDER_CONTRAST_KEY = key
    _BORDER_CONTRAST_VAL = res
  else
    _BG_CONTRAST_KEY = key
    _BG_CONTRAST_VAL = res
  end
  return res
end

-- ── 1. Override Status View Background & Overlap-Proof Drawing ────────────────
local StatusView = require "core.statusview"

local function draw_clean_status_bg(self)
  local status_bg = (style.mossy and style.mossy.status_bg) or get_contrast_bg(style.background, false)
  local full_w = math.max(self.size.x, (core.root_view and core.root_view.size.x) or self.size.x)
  -- Clear across full window width to prevent un-cleared ghost artifacts in gutters/sidebars
  renderer.draw_rect(0, self.position.y, full_w, self.size.y, status_bg)
  local border_bg = (style.mossy and style.mossy.border) or get_contrast_bg(status_bg, true)
  renderer.draw_rect(0, self.position.y, full_w, math.max(1, math.floor(1 * SCALE)), border_bg)
end

core.status_view.draw_background = draw_clean_status_bg
StatusView.draw_background = draw_clean_status_bg

local function ensure_statusbar_item_hooks(status_view)
  if not status_view or status_view._mossy_items_hooked then return end
  -- Wrap codespaces item lazily (github_codespaces loads after mossy_statusbar in init.lua)
  local cs_item = status_view:get_item("codespaces")
  if cs_item and not cs_item._mossy_wrapped then
    cs_item._mossy_wrapped = true
    local old_cs_get_item = cs_item.get_item
    cs_item.get_item = function(it)
      local items = old_cs_get_item(it)
      if items then
        for i, val in ipairs(items) do
          if type(val) == "string" and val:match("^ ") then
            local name = val:sub(2)
            if name == "GitHub Codespaces" then
              items[i] = "  GW"
            elseif #name > 15 then
              items[i] = " " .. name:sub(1, 12) .. "..."
            end
            break
          end
        end
      end
      return items
    end
  end
  if cs_item then
    status_view._mossy_items_hooked = true
  end
end

-- The REAL fix: hook update_active_items() where item.cached_item is built.
local old_update_active = core.status_view.update_active_items
function core.status_view:update_active_items(...)
  ensure_statusbar_item_hooks(self)
  local old_text   = style.text
  local old_dim    = style.dim
  local old_icon   = style.icon_color
  local old_accent = style.accent
  if style.mossy and style.mossy.status_text then
    local st = style.mossy.status_text
    style.text       = st
    style.dim        = st
    style.icon_color = st
    style.accent     = st
  end
  local ok_up, err_up = pcall(old_update_active, self, ...)
  style.text       = old_text
  style.dim        = old_dim
  style.icon_color = old_icon
  style.accent     = old_accent
  if not ok_up then error(err_up) end
end

local function get_item_bg(self, item)
  local hovered = self.hovered_item == item
  local item_bg = hovered and item.background_color_hover or item.background_color
  return hovered, item_bg
end

local function item_gap_after(prev_item, next_item)
  if prev_item and next_item and prev_item.name == "youtube_player_playpause" and next_item.name == "youtube_player_status" then
    return math.floor(10 * SCALE), false
  end
  return math.floor(26 * SCALE), true
end

-- NerdFont glyphs in icon_font often render wider visually (~icon height) than their advance width;
-- pad layout width so icon items never overhang onto dividers or adjacent buttons.
local function effective_item_w(item)
  local w = item.w or 0
  if w <= 0 or item.on_draw then return w end
  local cached = item.cached_item
  if type(cached) == "table" then
    local uses_icon = false
    for _, v in ipairs(cached) do
      if v == style.icon_font then
        uses_icon = true
        break
      end
    end
    if uses_icon and style.icon_font then
      local min_icon_w = math.floor(style.icon_font:get_height() + 4 * SCALE)
      if w < min_icon_w then
        return min_icon_w
      end
      -- Extra breathing room for NerdFont glyphs followed by text
      return w + math.floor(4 * SCALE)
    end
  end
  return w
end

-- Bulletproof draw() with uniform compact spacing & crisp dividers across left/right status items
function core.status_view:draw(...)
  if not self.visible and self.size.y <= 0 then return end

  local old_text   = style.text
  local old_dim    = style.dim
  local old_icon   = style.icon_color
  local old_accent = style.accent
  local status_bg  = (style.mossy and style.mossy.status_bg) or get_contrast_bg(style.background, false)
  local base_div   = (style.mossy and style.mossy.border) or get_contrast_bg(status_bg, true)
  local div_col    = type(base_div) == "table" and { base_div[1] or 120, base_div[2] or 120, base_div[3] or 120, 110 } or base_div
  if style.mossy and style.mossy.status_text then
    local st = style.mossy.status_text
    style.text       = st
    style.dim        = st
    style.icon_color = st
    style.accent     = st
  end

  local ok_sb, err_sb = pcall(function()
  draw_clean_status_bg(self)

  if self.message and (system.get_time() <= self.message_timeout or (self.scroll and self.scroll.y and self.scroll.y > 0.5)) then
    core.push_clip_rect(self.position.x, self.position.y, self.size.x, self.size.y)
    self:draw_items(self.message, false, 0, self.size.y)
    core.pop_clip_rect()
  else
    if self.scroll and self.scroll.y then self.scroll.y = 0 end
    local base_x = self.position.x
    local bar_w = self.size.x
    local bar_y = self.position.y
    local bar_h = self.size.y
    local pad = style.padding.x
    local edge_pad = math.max(math.floor(12 * SCALE), math.floor(pad))
    local fh = style.font:get_height()
    local div_h = math.max(8 * SCALE, math.floor(fh * 0.65))
    local div_y = bar_y + math.floor((bar_h - div_h) / 2)

    local max_tip_w = math.floor(bar_w * 0.60)
    local tip_w = 0
    if self.tooltip_mode then
      local tip_font = style.font
      if type(self.tooltip) == "table" then
        for _, v in ipairs(self.tooltip) do
          if type(v) == "userdata" then
            tip_font = v
          elseif type(v) == "string" then
            tip_w = tip_w + tip_font:get_width(v)
          elseif type(v) == "number" then
            tip_w = tip_w + v
          end
        end
      end
      core.push_clip_rect(base_x, bar_y, max_tip_w, bar_h)
      self:draw_items(self.tooltip)
      core.pop_clip_rect()
    end

    if #self.active_items > 0 then
      -- Filter out core StatusView's oversized 6-space filler items and lay out with uniform gaps
      for i = #_LEFT_ITEMS_BUF, 1, -1 do _LEFT_ITEMS_BUF[i] = nil end
      for i = #_RIGHT_ITEMS_BUF, 1, -1 do _RIGHT_ITEMS_BUF[i] = nil end
      local left_items = _LEFT_ITEMS_BUF
      local right_items = _RIGHT_ITEMS_BUF
      local total_right_w = 0
      for _, item in ipairs(self.active_items) do
        if item.name == "space" then
          item._mossy_x = nil
          item._mossy_w = 0
        elseif item.alignment == StatusView.Item.LEFT then
          left_items[#left_items + 1] = item
        else
          if #right_items > 0 then
            local gap = item_gap_after(right_items[#right_items], item)
            total_right_w = total_right_w + gap
          end
          right_items[#right_items + 1] = item
          total_right_w = total_right_w + effective_item_w(item)
        end
      end

      -- Draw left items sequentially from left edge with uniform gap + subtle divider
      local cur_left_x = base_x + edge_pad
      if self.tooltip_mode then
        for _, item in ipairs(left_items) do
          item._mossy_x = nil
          item._mossy_w = 0
        end
        cur_left_x = base_x + math.min(max_tip_w, pad + tip_w + pad)
      else
        local max_left_reach = base_x + math.max(math.floor(bar_w * 0.40), bar_w - total_right_w - edge_pad * 2 - 26 * SCALE)

        for idx, item in ipairs(left_items) do
          if idx > 1 then
            local gap, draw_div = item_gap_after(left_items[idx - 1], item)
            if cur_left_x + gap < max_left_reach then
              if draw_div then
                renderer.draw_rect(cur_left_x + math.floor(gap / 2), div_y, 1, div_h, div_col)
              end
              cur_left_x = cur_left_x + gap
            end
          end

          local iw = effective_item_w(item)
          if cur_left_x + iw > max_left_reach then
            local avail = math.max(0, max_left_reach - cur_left_x)
            if avail > 10 * SCALE then
              item._mossy_x = cur_left_x
              item._mossy_w = avail
              core.push_clip_rect(cur_left_x, bar_y, avail, bar_h)
              local hovered, item_bg = get_item_bg(self, item)
              if type(item_bg) == "table" then
                renderer.draw_rect(cur_left_x, bar_y, avail, bar_h, item_bg)
              end
              if item.on_draw then
                item.on_draw(cur_left_x, bar_y, bar_h, hovered)
              else
                self:draw_items(item.cached_item, false, (cur_left_x - base_x) - pad)
              end
              core.pop_clip_rect()
            else
              item._mossy_x = nil
              item._mossy_w = 0
            end
            for j = idx + 1, #left_items do
              left_items[j]._mossy_x = nil
              left_items[j]._mossy_w = 0
            end
            cur_left_x = max_left_reach
            break
          else
            item._mossy_x = cur_left_x
            item._mossy_w = iw
            core.push_clip_rect(cur_left_x, bar_y, iw + 2 * SCALE, bar_h)
            local hovered, item_bg = get_item_bg(self, item)
            if type(item_bg) == "table" then
              renderer.draw_rect(cur_left_x, bar_y, iw, bar_h, item_bg)
            end
            if item.on_draw then
              item.on_draw(cur_left_x, bar_y, bar_h, hovered)
            else
              self:draw_items(item.cached_item, false, (cur_left_x - base_x) - pad)
            end
            core.pop_clip_rect()
            cur_left_x = cur_left_x + iw
          end
        end
      end

      -- Draw right items backwards from the right edge with uniform gaps + subtle dividers
      local cur_right_x = base_x + bar_w - edge_pad
      local min_right_reach = cur_left_x + 20 * SCALE

      for i = #right_items, 1, -1 do
        local item = right_items[i]
        local iw = effective_item_w(item)
        local gap, draw_div = 0, false
        if i < #right_items then
          gap, draw_div = item_gap_after(item, right_items[i + 1])
        end
        local item_x = cur_right_x - gap - iw

        if item_x < min_right_reach then
          for j = i, 1, -1 do
            right_items[j]._mossy_x = nil
            right_items[j]._mossy_w = 0
          end
          break
        end

        if gap > 0 and draw_div then
          renderer.draw_rect(cur_right_x - gap + math.floor(gap / 2), div_y, 1, div_h, div_col)
        end

        item._mossy_x = item_x
        item._mossy_w = iw
        core.push_clip_rect(item_x, bar_y, iw + 2 * SCALE, bar_h)
        local hovered, item_bg = get_item_bg(self, item)
        if type(item_bg) == "table" then
          renderer.draw_rect(item_x, bar_y, iw, bar_h, item_bg)
        end
        if item.on_draw then
          item.on_draw(item_x, bar_y, bar_h, hovered)
        else
          self:draw_items(item.cached_item, false, (item_x - base_x) - pad)
        end
        core.pop_clip_rect()

        cur_right_x = item_x
      end

      if self.hovered_item and self.hovered_item.tooltip and self.hovered_item.tooltip ~= "" and self.hovered_item.active then
        -- Restore normal theme text/dim colors before tooltip so dark/contrast themes stay legible
        style.text       = old_text
        style.dim        = old_dim
        style.icon_color = old_icon
        style.accent     = old_accent
        self:draw_item_tooltip(self.hovered_item)
      end
    end
  end
  end)

  style.text       = old_text
  style.dim        = old_dim
  style.icon_color = old_icon
  style.accent     = old_accent
  if not ok_sb then error(err_sb) end
end

-- Synchronize hit testing with actual rendered coordinates so clicks & hover always hit accurately!
local old_get_item_visible_area = StatusView.get_item_visible_area
function StatusView:get_item_visible_area(item)
  if item and item._mossy_x and item._mossy_w then
    return item._mossy_x, item._mossy_w
  end
  if old_get_item_visible_area then
    return old_get_item_visible_area(self, item)
  end
  return (item and item.x or 0), (item and item.w or 0)
end
core.status_view.get_item_visible_area = StatusView.get_item_visible_area

-- ── 2. Git Branch, Upstream/Downstream & Conflict Indicator ───────────────────
local ok_git_core, git_core = pcall(require, "libraries.git_core")
if not ok_git_core then git_core = nil end

local current_branch     = nil
local current_summary    = nil
local last_check         = 0
local check_interval     = 10 -- seconds: low-priority background check
local git_checking       = false
local _GIT_WARN_COLOR    = { 245, 165, 65, 255 }

local function has_git_ancestor(dir)
  local cur = dir
  for _ = 1, 6 do
    if not cur or cur == "" then break end
    if system.get_file_info(cur:gsub("[/\\]+$", "") .. PATHSEP .. ".git") then
      return true
    end
    local parent = cur:match("^(.*)[/\\][^/\\]+$")
    if not parent or parent == cur then break end
    cur = parent
  end
  return false
end

local function check_git_branch()
  if not core.project_dir then
    current_branch, current_summary = nil, nil
    return
  end

  if not has_git_ancestor(core.project_dir) then
    current_branch, current_summary = nil, nil
    return
  end

  if git_core and git_core.get_repo_summary then
    git_checking = true
    git_core.get_repo_summary(core.project_dir, function(summary)
      git_checking = false
      if summary and summary.branch then
        current_branch  = summary.branch
        current_summary = summary
        local base = summary.repo_root or core.project_dir
        local cmap = {}
        for _, c in ipairs(summary.conflicts or {}) do
          local abs = (base:gsub("[/\\]+$", "") .. PATHSEP .. c.path:gsub("[/\\]+", PATHSEP)):lower()
          cmap[abs] = c.code
        end
        core.git_conflict_files = cmap
      else
        current_branch, current_summary = nil, nil
      end
      core.redraw = true
    end)
    return
  end

  git_checking = true
  local p = process.start(
    { "git", "branch", "--show-current" },
    { stdout = process.REDIRECT_PIPE, stderr = process.REDIRECT_DISCARD, cwd = core.project_dir }
  )
  if not p then
    current_branch, current_summary = nil, nil
    git_checking = false
    return
  end
  local output = ""
  local start_time = system.get_time()
  while p:running() do
    if system.get_time() - start_time > 3 then p:kill(); break end
    local chunk = p:read_stdout()
    if chunk and #chunk > 0 then output = output .. chunk end
    coroutine.yield(0.2)
  end
  local chunk = p:read_stdout()
  if chunk and #chunk > 0 then output = output .. chunk end
  if p:returncode() == 0 and #output > 0 then
    current_branch = output:match("^%s*(.-)%s*$")
    if current_branch == "" then current_branch = nil end
  else
    current_branch = nil
  end
  git_checking = false
  core.redraw = true
end

function core.refresh_git_status_indicator()
  last_check = system.get_time()
  if not git_checking then
    core.add_thread(check_git_branch)
  end
end

-- Register the Git branch + upstream/downstream + conflict indicator on the left
local _GIT_ITEMS_BUF = {}
local _GIT_CACHE_SIG = nil
local _GIT_CACHE_TEXT = nil
local _GIT_CACHE_CONF = nil

core.status_view:add_item({
  name = "mossy:git_branch",
  alignment = core.status_view.Item.LEFT,
  position = 1,
  separator = core.status_view.separator2,
  tooltip = "Git Branch, Upstream Sync & Conflicts (Click to open Git panel)",
  get_item = function()
    local now = system.get_time()
    if now - last_check > check_interval and not git_checking then
      last_check = now
      core.add_thread(check_git_branch)
    end

    if not current_branch then
      return {}
    end

    local s = current_summary
    local ahead = s and s.ahead or 0
    local behind = s and s.behind or 0
    local has_up = s and s.upstream and "1" or "0"
    local f_ref = s and s.fork_upstream_ref or ""
    local fa = s and s.fork_ahead or 0
    local fb = s and s.fork_behind or 0
    local conf_n = (s and s.conflicts) and #s.conflicts or 0
    local sig = current_branch .. "|" .. has_up .. "|" .. ahead .. "|" .. behind .. "|" .. f_ref .. "|" .. fa .. "|" .. fb .. "|" .. conf_n

    if _GIT_CACHE_SIG ~= sig then
      _GIT_CACHE_SIG = sig
      local suffix = ""
      if s then
        if s.upstream then
          if ahead > 0 or behind > 0 then
            suffix = string.format(" ↑%d↓%d", ahead, behind)
          end
        else
          suffix = " *"
        end
        if s.fork_upstream_ref and (fa > 0 or fb > 0) then
          suffix = suffix .. string.format(" ⇄%d/%d", fa, fb)
        end
      end
      _GIT_CACHE_TEXT = " " .. current_branch .. suffix
      _GIT_CACHE_CONF = (conf_n > 0) and string.format(" ⚠ %d", conf_n) or nil
    end

    local items = _GIT_ITEMS_BUF
    for i = #items, 1, -1 do items[i] = nil end
    items[1] = style.text
    items[2] = style.icon_font or style.font
    items[3] = "\u{f418}"
    items[4] = style.font
    items[5] = _GIT_CACHE_TEXT
    if _GIT_CACHE_CONF then
      items[6] = _GIT_WARN_COLOR
      items[7] = _GIT_CACHE_CONF
    end
    return items
  end,
  command = "git-timeline:toggle",
})

-- ── 3. Truncate Long Filenames & Codespace Names ────────────────────────────────────────────────
local status_view = core.status_view

-- Truncate document filename
local doc_file_item = status_view:get_item("doc:file")
if doc_file_item then
  local old_get_item = doc_file_item.get_item
  doc_file_item.get_item = function(self)
    local items = old_get_item(self)
    if not items or #items == 0 then return items end
    
    local path = items[#items]
    if type(path) == "string" then
      local max_len = 30
      if #path > max_len then
        local file = path:match("[^/\\]+$") or ""
        local dir = path:sub(1, #path - #file)
        
        if #file > max_len - 5 then
          items[#items] = "..." .. path:sub(-(max_len - 3))
        else
          local keep_dir = max_len - #file - 3
          items[#items] = dir:sub(1, math.max(1, math.floor(keep_dir / 2))) .. "..." .. dir:sub(-math.max(1, math.ceil(keep_dir / 2))) .. file
        end
      end
    end
    return items
  end
end

-- Truncate Codespace name indicator or show compact "GW" label locally
ensure_statusbar_item_hooks(status_view)

-- Remove percentage from doc:position
local pos_item = status_view:get_item("doc:position")
if pos_item then
  local old_pos_get_item = pos_item.get_item
  pos_item.get_item = function(self)
    local items = old_pos_get_item(self)
    -- Original ends with: self.separator, string.format("%.f%%", ...)
    if items and #items >= 2 then
      if type(items[#items]) == "string" and items[#items]:match("%%$") then
        table.remove(items, #items) -- remove percentage
        table.remove(items, #items) -- remove separator
      end
    end
    return items
  end
end

-- Wheel events pass through cleanly so views underneath aren't swallowed by an unscrollable statusbar

-- Clean Up Clutter ────────────────────────────────────────────────────────
-- Remove rarely used items to save space
status_view:remove_item("doc:line-ending")
status_view:remove_item("doc:lines")
