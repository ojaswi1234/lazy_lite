-- mod-version: 3
local core = require "core"
local common = require "core.common"

-- Hotfix: inject missing common.truncate_text
if not common.truncate_text then
  function common.truncate_text(text, font, max_w)
    text = tostring(text or "")
    font = font or (style and style.font)
    if not font then return text end
    max_w = max_w or 100
    if font:get_width(text) <= max_w then return text end
    local dots_w = font:get_width("...")
    local w = 0
    local i = 1
    local res = ""
    while i <= #text do
      local c = text:sub(i, i)
      -- rudimentary char byte sizing (not true utf8 but safe enough for ascii/basic)
      w = w + font:get_width(c)
      if w > (max_w - dots_w) then
        return res .. "..."
      end
      res = res .. c
      i = i + 1
    end
    return text
  end
end


-- [AUTO-GENERATED CACHED COLORS FOR GC OPTIMIZATION]
local _COLOR_CACHE_0 = {0,0,0,0}
local command = require "core.command"
local keymap = require "core.keymap"
local style = require "core.style"
local View = require "core.view"
local system = require "system"
local ok_ab, ActivityBar = pcall(require, "plugins.activity_bar")

local YTView = View:extend()

function YTView:new()
  YTView.super.new(self)
  self.name = "YouTube Player"
  self.search_query = ""
  self.results = {}
  self.ml_concised = false
  self.repeat_mode = false
  self.is_playing = false
  self.current_time = 0
  self.total_time = 0
  self.scroll_y = 0
    self.scrollable = true
    self.max_scroll_y = 0
  self.status_msg = "Ready"
  self.active_input = false
  self.cursor_pos = 1
  self.sel_all = false
  self._search_scroll_x = 0
  self.playing_title = ""
  self.models = { { provider = "loading", name = "Fetching models..." } }
  self.selected_model_idx = 1
  
  -- New state for pagination, languages, and playlists
  self.current_page = 1
  self.total_pages = 1
  self.search_type = "video"
  self.search_types = {"video", "playlist"}
  self.selected_search_type_idx = 1
  self.available_languages = {}
  self.selected_language = "original"
  self.expanded_playlists = {}
  self.playlist_videos = {}
  self:load_history()
  
  self:fetch_models()
  
  self.backend_proc = nil
  self:start_backend()
end


local history_file = USERDIR .. "/yt_player_history.txt"

function YTView:save_history()
  if not self.playing_video_id then return end
  local fp = io.open(history_file, "w")
  if fp then
    fp:write(self.playing_video_id .. "\n")
    fp:write((self.playing_title or "") .. "\n")
    fp:write(tostring(self.current_time or 0) .. "\n")
    fp:write(tostring(self.total_time or 0) .. "\n")
    fp:close()
  end
end

function YTView:load_history()
  local fp = io.open(history_file, "r")
  if fp then
    local id = fp:read("*l")
    local title = fp:read("*l")
    local time_str = fp:read("*l")
    local total_str = fp:read("*l")
    if id and title and time_str then
      self.last_video_id = id
      self.last_video_title = title
      self.last_video_time = tonumber(time_str) or 0
      
      self.playing_video_id = self.last_video_id
      self.playing_title = "(Recently Played) " .. self.last_video_title
      self.current_time = self.last_video_time
      self.total_time = tonumber(total_str) or 0
      self.is_playing = false
    end
    fp:close()
  end
end

function YTView:fetch_models()
  core.add_thread(function()
    local script_path = USERDIR .. "/scripts/ai_api_bridge.py"
    if not system.get_file_info(script_path) then return end
    local ok, p = pcall(process.start, {"python", script_path, "--list-models", "--provider", "all"})
    if not ok or not p then return end
    local out = ""
    while p:running() do
      local chunk = p:read_stdout(4096)
      if chunk then out = out .. chunk end
      coroutine.yield(0.1)
    end
    local chunk = p:read_stdout(4096)
    if chunk then out = out .. chunk end
    
    local new_models = {}
    for line in out:gmatch("[^\r\n]+") do
      local prov, name = line:match("^(.-)/(.-)$")
      if prov and name and (prov == "groq" or prov == "ollama") then
        table.insert(new_models, { provider = prov, name = name })
      end
    end
    
    if #new_models > 0 then
      self.models = new_models
      self.selected_model_idx = 1
      core.redraw = true
    else
      self.models = { { provider = "error", name = "No models found" } }
      core.redraw = true
    end
  end)
end

function YTView:try_close(do_close)
  -- Do not kill the backend process so the music keeps playing in the background
  -- It will naturally exit when Lite-XL closes
  do_close()
end

function YTView:start_backend()
  local exe_path = USERDIR .. "/plugins/yt_player/yt_backend.exe"
  local py_path = USERDIR .. "/plugins/yt_player/yt_backend.py"
  local proc = nil
  local proc_opts = {
    stdin  = process.REDIRECT_PIPE,
    stdout = process.REDIRECT_PIPE,
    stderr = process.REDIRECT_DISCARD
  }

  if system.get_file_info(exe_path) then
    local ok, p = pcall(process.start, {exe_path}, proc_opts)
    if ok and p then proc = p end
  end

  if not proc and system.get_file_info(py_path) then
    local py_cmd = PLATFORM == "Windows" and "python" or "python3"
    local ok, p = pcall(process.start, {py_cmd, py_path}, proc_opts)
    if ok and p then proc = p end
  end

  if not proc then
    self.status_msg = "Error starting backend"
    return
  end
  self.backend_proc = proc
  
  core.add_thread(function()
    local buf = ""
    while self.backend_proc and self.backend_proc:running() do
      local read_ok, out = pcall(function() return self.backend_proc:read_stdout() end)
      if read_ok and out and out ~= "" then
        buf = buf .. out
        while true do
          local nl = buf:find("\n")
          if not nl then break end
          local line = buf:sub(1, nl - 1):gsub("\r$", "")
          buf = buf:sub(nl + 1)
          if line ~= "" then
            self:handle_backend_msg(line)
          end
        end
      end
      coroutine.yield(0.05)
    end
  end)
  
  -- Status poller
  core.add_thread(function()
    while self.backend_proc and self.backend_proc:running() do
      self:send({cmd = "status"})
      coroutine.yield(1.0)
    end
  end)
end

function YTView:ensure_backend()
  if not self.backend_proc or not self.backend_proc:running() then
    self:start_backend()
  end
end

local ok_json_top, _cached_lsp_json = pcall(require, "plugins.lsp.json")

function YTView:send(data)
  if not self.backend_proc or not self.backend_proc:running() then
    self:start_backend()
  end
  if self.backend_proc and self.backend_proc:running() then
    if not _cached_lsp_json then return end
    local ok_enc, encoded = pcall(_cached_lsp_json.encode, data)
    if ok_enc and encoded then
      local write_ok = pcall(function()
        self.backend_proc:write(encoded .. "\n")
      end)
      if not write_ok then
        self.backend_proc = nil
      end
    end
  end
end

function YTView:handle_backend_msg(line)
  if not _cached_lsp_json then return end
  local ok, msg = pcall(_cached_lsp_json.decode, line)
  if not ok or type(msg) ~= "table" then return end
  
  if msg.event == "search_results" then
    self.results = msg.results or {}
    if msg.page then self.current_page = msg.page end
    self.status_msg = "Page " .. self.current_page .. " of " .. self.total_pages .. " (" .. #self.results .. " results)"
    
    if self.auto_play_first and #self.results > 0 then
      self.auto_play_first = false
      local first = nil
      for _, r in ipairs(self.results) do
        if not r.type or r.type == "video" then first = r; break end
      end
      if first then
        self.playing_video_id = first.id
        self.playing_title = first.title
        self.video_mode = false
        self.pending_resume_time = nil
        self:send({cmd = "play", video_id = first.id, ml_concised = self.ml_concised, ml_model = self.models[self.selected_model_idx], language = self.selected_language, sponsor_block = true})
      end
    end
    
    core.redraw = true
  elseif msg.event == "search_pagination" then
    self.total_pages = msg.total_pages or 1
    self.status_msg = "Page " .. self.current_page .. " of " .. self.total_pages .. " (" .. #self.results .. " results)"
    core.redraw = true
  elseif msg.event == "languages_available" then
    if msg.languages and #msg.languages > 0 then
      self.available_languages = {"original"}
      for _, l in ipairs(msg.languages) do
        table.insert(self.available_languages, l)
      end
      if msg.current and msg.current ~= "" then
        self.selected_language = msg.current
      else
        self.selected_language = "original"
      end
      core.redraw = true
    end
  elseif msg.event == "playlist_videos" then
    local pid = msg.playlist_id
    if pid and msg.videos then
      self.playlist_videos[pid] = msg.videos
      core.redraw = true
    end
  elseif msg.event == "playing" then
    self.is_playing = true
    self.status_msg = "Playing..."
    core.redraw = true
  elseif msg.event == "status" then
    self.is_playing = msg.playing or false
    self.current_time = tonumber(msg.time) or 0
    self.total_time = tonumber(msg.length) or 0
    
    if self.pending_resume_time and self.is_playing and self.current_time < 5 then
      local resume_to = self.pending_resume_time
      self.pending_resume_time = nil
      if resume_to > 2 then
        self:send({cmd = "seek_abs", offset = resume_to})
      end
    end

    if os.time() - (self.last_save_os_time or 0) >= 10 then
      if self.playing_title and not self.playing_title:match("^%(Recently Played%)") then
        self:save_history()
      end
      self.last_save_os_time = os.time()
    end
    
    core.redraw = true
  elseif msg.event == "transcript_ready" then
    self.status_msg = msg.message or "ML Analyzing transcript..."
    core.redraw = true
  elseif msg.event == "skipped_filler" then
    self.status_msg = "ML Skipped Filler!"
    core.redraw = true
  elseif msg.event == "skipped_sponsor" then
    self.status_msg = "Skipped Sponsored Segment!"
    core.redraw = true
  elseif msg.event == "info" or msg.event == "producing" then
    self.status_msg = msg.message
    core.redraw = true
  elseif msg.event == "error" then
    self.status_msg = "Error: " .. tostring(msg.message)
    core.redraw = true
  elseif msg.event == "stopped" then
    self.is_playing = false
    self.current_time = 0
    self.total_time = 0
    self.status_msg = "Stopped."
    core.redraw = true
  end
end

function YTView:get_name()
  return self.name
end

function YTView:update()
  YTView.super.update(self)
  -- The Activity Bar explicitly hides tabs, so this view might be the sole view driving the sidebar width.
  -- To properly render in a locked resizable node (like the AI sidebar), it needs a target size.
  self.target_size = self.target_size or (400 * SCALE)
  self:move_towards(self.size, "x", self.target_size)
end

function YTView:set_target_size(axis, value)
  if axis == "x" then
    self.target_size = value
    return true
  end
end

function YTView:get_scrollable_size()
  return self.max_scroll_y or 0
end

function YTView:draw()
  self:draw_background(style.background3 or style.background)
  local font = style.font
  local th = font:get_height()
  local pad = 10
  
  local x, y = self.position.x + pad, self.position.y + pad
  local w = self.size.x - pad*2
  
  local mouse_x, mouse_y = core.root_view.mouse.x, core.root_view.mouse.y
  
  local function is_hovered(rect)
    return rect
      and mouse_x >= self.position.x and mouse_x <= self.position.x + self.size.x
      and mouse_y >= self.position.y and mouse_y <= self.position.y + self.size.y
      and mouse_x >= rect[1] and mouse_x <= rect[1] + rect[3]
      and mouse_y >= rect[2] and mouse_y <= rect[2] + rect[4]
  end
  
  -- ==========================================
  -- 1. SEARCH BAR (Top)
  -- ==========================================
  -- Search Type Selector (Text only, no icon to avoid '?')
  local search_type_text = self.search_types[self.selected_search_type_idx]:sub(1,1):upper() .. self.search_types[self.selected_search_type_idx]:sub(2)
  local type_w = font:get_width("Playlist") + pad*3
  local search_h = th + pad*2
  self.btn_search_type = {x, y, type_w, search_h}
  renderer.draw_rect(x, y, type_w, search_h, is_hovered(self.btn_search_type) and style.background3 or style.background2)
  renderer.draw_text(font, search_type_text, x + (type_w - font:get_width(search_type_text))/2, y + pad, style.text)
  
  -- Search Box
  local search_x = x + type_w + pad
  local search_w = w - type_w - pad
  self.search_box_rect = {search_x, y, search_w, search_h}
  renderer.draw_rect(search_x, y, search_w, search_h, is_hovered(self.search_box_rect) and style.background3 or style.background2)
  if self.active_input then
    local bcol = style.accent or style.caret or style.text
    renderer.draw_rect(search_x, y + search_h - 1, search_w, 1, bcol)
  end
  local search_icon = "\xef\x80\x82" -- fa-search
  renderer.draw_text(style.icon_font, search_icon, search_x + pad, y + pad, self.active_input and style.text or style.dim)

  local inner_x = search_x + pad * 2 + style.icon_font:get_width(search_icon)
  local inner_w = math.max(20, (search_x + search_w - pad) - inner_x)
  local q = self.search_query or ""
  self.cursor_pos = math.max(1, math.min(#q + 1, self.cursor_pos or (#q + 1)))

  local before_cursor = q:sub(1, self.cursor_pos - 1)
  local caret_px = font:get_width(before_cursor)
  local scroll_x = self._search_scroll_x or 0
  if caret_px - scroll_x > inner_w - 4 then
    scroll_x = caret_px - (inner_w - 4)
  elseif caret_px - scroll_x < 0 then
    scroll_x = caret_px
  end
  if font:get_width(q) <= inner_w - 4 then
    scroll_x = 0
  end
  self._search_scroll_x = math.max(0, scroll_x)
  self._search_text_x = inner_x

  core.push_clip_rect(inner_x, y, inner_w, search_h)
  local text_x = inner_x - self._search_scroll_x
  if self.active_input and self.sel_all and #q > 0 then
    local sel_w = math.min(inner_w, font:get_width(q))
    renderer.draw_rect(text_x, y + pad, sel_w, th, style.selection or style.background3)
  end
  local show_placeholder = (q == "" and not self.active_input)
  renderer.draw_text(font, show_placeholder and "Search YouTube..." or q, text_x, y + pad, self.active_input and style.text or style.dim)
  if self.active_input and math.floor(system.get_time() * 2) % 2 == 0 then
    renderer.draw_rect(text_x + caret_px, y + pad, 2, th, style.caret or style.accent or style.text)
  end
  core.pop_clip_rect()
  y = y + search_h + pad

  -- ==========================================
  -- 2. TOOLBAR (Below Search)
  -- ==========================================
  -- AI Trim toggle
  local trim_icon = "\xef\x83\x88" -- fa-magic
  local trim_txt = " Trim: " .. (self.ml_concised and "ON" or "OFF")
  local trim_color = self.ml_concised and style.accent or style.dim
  local trim_w = style.icon_font:get_width(trim_icon) + font:get_width(trim_txt) + pad
  self.btn_ml = {x, y, trim_w, th + pad}
  if is_hovered(self.btn_ml) then renderer.draw_rect(x, y, trim_w, th+pad, style.background2) end
  renderer.draw_text(style.icon_font, trim_icon, x + pad/2, y + pad/2, trim_color)
  renderer.draw_text(font, trim_txt, x + pad/2 + style.icon_font:get_width(trim_icon), y + pad/2, trim_color)
  
  -- Language Toggle
  local lx = x + trim_w + pad
  if #self.available_languages > 1 then
    local lang_txt = "Lang: " .. self.selected_language
    local lang_w = font:get_width(lang_txt) + pad*2
    self.btn_lang = {lx, y, lang_w, th+pad}
    if is_hovered(self.btn_lang) then renderer.draw_rect(lx, y, lang_w, th+pad, style.background2) end
    renderer.draw_text(font, lang_txt, lx + pad, y + pad/2, style.text)
    lx = lx + lang_w + pad
  else
    self.btn_lang = nil
  end
  
  -- Model Selector (Right aligned)
  local current_mod = self.models[self.selected_model_idx]
  local mod_text = "Model: " .. (current_mod.provider == "loading" and "Loading..." or current_mod.name)
  local mod_w = font:get_width(mod_text) + pad
  self.btn_model = {x + w - mod_w, y, mod_w, th+pad}
  if is_hovered(self.btn_model) then renderer.draw_rect(x + w - mod_w, y, mod_w, th+pad, style.background2) end
  renderer.draw_text(font, mod_text, x + w - mod_w + pad/2, y + pad/2, style.dim)
  
  y = y + th + pad*2

  -- Divider
  renderer.draw_rect(x, y, w, 1, style.background2)
  y = y + pad

  -- ==========================================
  -- 3. RESULTS AREA (Middle, takes remaining space)
  -- ==========================================
  -- Calculate bottom area height
  local player_h = th * 3 + pad * 4 -- For the player at the bottom
  local results_h = self.position.y + self.size.y - player_h - y - pad
  
  -- Status message / Pagination
  local disp_msg = self.status_msg or ""
  if disp_msg:match("Searching") or disp_msg:match("Loading") or disp_msg:match("Extracting") then
    local now_yt = system.get_time()
    local dots = string.rep(".", math.floor(now_yt * 3) % 4)
    disp_msg = disp_msg:gsub("%.%.%.", "") .. dots
    if not self._last_spin_redraw or (now_yt - self._last_spin_redraw) >= 0.30 then
      self._last_spin_redraw = now_yt
      core.redraw = true
    end
  end
  renderer.draw_text(font, disp_msg, x, y, style.dim)
  
  -- Pagination controls
  if self.total_pages > 1 then
    local ptext = "Page " .. self.current_page .. "/" .. self.total_pages
    local pw = font:get_width(ptext)
    local pbtn_w = font:get_width("< Prev") + pad
    local nbtn_w = font:get_width("Next >") + pad
    
    local nx = x + w - nbtn_w
    local mx = nx - pw - pad
    local px = mx - pbtn_w - pad
    
    self.btn_prev = {px, y, pbtn_w, th}
    if is_hovered(self.btn_prev) then renderer.draw_rect(px, y, pbtn_w, th, style.background2) end
    renderer.draw_text(font, "< Prev", px + pad/2, y, self.current_page > 1 and style.text or style.dim)
    
    renderer.draw_text(font, ptext, mx, y, style.text)
    
    self.btn_next = {nx, y, nbtn_w, th}
    if is_hovered(self.btn_next) then renderer.draw_rect(nx, y, nbtn_w, th, style.background2) end
    renderer.draw_text(font, "Next >", nx + pad/2, y, self.current_page < self.total_pages and style.text or style.dim)
  else
    self.btn_prev = nil
    self.btn_next = nil
  end
  y = y + th + pad
  
  -- Save results clipping rect
    local clip_y = y
    self.results_clip_rect = { x, clip_y, w, results_h }
    core.push_clip_rect(x, clip_y, w, results_h)
    local list_virtual_y = 0

    local function draw_item(res, indent)
      local row_h = th * 2 + pad
      local draw_y = clip_y + list_virtual_y - (self.scroll.y or 0)
      list_virtual_y = list_virtual_y + row_h

      if draw_y + row_h <= clip_y or draw_y >= clip_y + results_h then
        res.rect = nil
        return true
      end

      local ry1 = math.max(clip_y, draw_y)
      local ry2 = math.min(clip_y + results_h, draw_y + row_h)
      local hovered = (ry2 > ry1) and is_hovered({ x, ry1, w, ry2 - ry1 })
      local bg = hovered and style.background2 or _COLOR_CACHE_0
      renderer.draw_rect(x, draw_y, w, row_h, bg)

      local ix = x + pad + indent
      local iw = w - pad - indent

      local right_str = ""
      local dur = tonumber(res.duration) or 0
      if res.type == "playlist" then
        right_str = (res.entry_count or dur) .. " items"
      else
        right_str = string.format("%02d:%02d", math.floor(dur / 60), math.floor(dur % 60))
      end

      local right_w = font:get_width(right_str)
      local max_title_w = iw - pad*2 - right_w - (res.type == "playlist" and font:get_width("[+] ") or 0)
      if max_title_w < 10 then max_title_w = 10 end

      local title = common.truncate_text(res.title or "", font, max_title_w)

      if res.type == "playlist" then
        local exp_text = self.expanded_playlists[res.id] and "[-]" or "[+]"
        renderer.draw_text(font, exp_text, ix, draw_y + pad + (th/2), hovered and style.text or style.dim)
        ix = ix + font:get_width(exp_text) + pad/2
      end

      local t_col = hovered and style.text or style.dim
      if res.id == self.playing_video_id then t_col = style.accent end
      renderer.draw_text(font, title, ix, draw_y + pad + (th/2), t_col)
      renderer.draw_text(font, right_str, x + w - pad - right_w, draw_y + pad + (th/2), style.dim)

      if ry2 > ry1 then
        res.rect = { x, ry1, w, ry2 - ry1 }
      else
        res.rect = nil
      end
      return true
    end
  
    for i, res in ipairs(self.results) do
      draw_item(res, 0)
      
      if res.type == "playlist" and self.expanded_playlists[res.id] then
        local pvs = self.playlist_videos[res.id]
        if pvs then
          for _, v in ipairs(pvs) do
            draw_item(v, pad*3)
          end
        else
          local row_h = th + pad
          local draw_y = clip_y + list_virtual_y - (self.scroll.y or 0)
          list_virtual_y = list_virtual_y + row_h
          if draw_y + row_h >= clip_y and draw_y <= clip_y + results_h then
            renderer.draw_text(font, "Loading...", x + pad + pad*3, draw_y + pad/2, style.dim)
          end
        end
      end
    end
    
    self.max_scroll_y = list_virtual_y
    core.pop_clip_rect()
    
    -- ==========================================
  -- 4. PLAYER AREA (Sticky at Bottom)
  -- ==========================================
  local px_y = self.position.y + self.size.y - player_h - pad
  
  -- Divider for player
  renderer.draw_rect(x, px_y, w, 2, style.accent)
  px_y = px_y + pad
  
  -- Player Background
  renderer.draw_rect(x, px_y, w, player_h, style.background2)
  
  -- Time text (Right aligned over progress bar)
  local time_str = string.format("%02d:%02d / %02d:%02d", 
    math.floor((self.current_time or 0) / 60), math.floor((self.current_time or 0) % 60),
    math.floor((self.total_time or 0) / 60), math.floor((self.total_time or 0) % 60))
  local tw_time = style.code_font:get_width(time_str)
  local time_x = x + w - pad - tw_time
  renderer.draw_rect(time_x, px_y + pad, tw_time, th, style.background2)
  renderer.draw_text(style.code_font, time_str, time_x, px_y + pad, style.dim)

  -- Title (bounded strictly to not overlap time)
  local title = (self.playing_title and self.playing_title ~= "") and self.playing_title or "No media playing"
  local avail_title_w = math.max(10, time_x - (x + pad) - pad)
  local title_trunc = common.truncate_text(title, font, avail_title_w)
  renderer.draw_text(font, title_trunc, x + pad, px_y + pad, style.text)
  
  -- Progress Bar
  local py = px_y + pad*2 + th
  local pw = w - pad*2
  local p_h = 4
  self.progress_bar_rect = {x + pad, py - pad, pw, p_h + pad*2}
  local pb_hover = is_hovered(self.progress_bar_rect)
  renderer.draw_rect(x + pad, py, pw, pb_hover and p_h + 2 or p_h, style.background3)
  local progress = (self.total_time and self.total_time > 0) and (self.current_time / self.total_time) or 0
  renderer.draw_rect(x + pad, py, pw * progress, pb_hover and p_h + 2 or p_h, style.accent)
  
  -- Controls
  local cy = py + pad*1.5
  local btn_size = th + pad
  
  -- Center the main controls
  local controls_w = btn_size * 4 + pad * 3
  local start_x = x + (w - controls_w) / 2
  
  local function draw_btn(rect, icon, active, force_col)
    local hovered = is_hovered(rect)
    if hovered then
      renderer.draw_rect(rect[1], rect[2], rect[3], rect[4], style.background3)
    end
    local col = force_col or (active and style.accent or (hovered and style.text or style.dim))
    renderer.draw_text(style.icon_font, icon, rect[1] + (rect[3] - style.icon_font:get_width(icon))/2, rect[2] + (rect[4] - style.icon_font:get_height())/2, col)
  end

  -- Rewind
  self.btn_rew = {start_x, cy, btn_size, btn_size}
  draw_btn(self.btn_rew, "\xef\x81\x8a", false)
  
  -- Play/Pause
  start_x = start_x + btn_size + pad
  self.btn_play = {start_x, cy, btn_size, btn_size}
  draw_btn(self.btn_play, self.is_playing and "\xef\x81\x8c" or "\xef\x81\x8b", self.is_playing)
  
  -- Forward
  start_x = start_x + btn_size + pad
  self.btn_fwd = {start_x, cy, btn_size, btn_size}
  draw_btn(self.btn_fwd, "\xef\x81\x8e", false)
  
  -- Repeat
  start_x = start_x + btn_size + pad
  self.btn_rep = {start_x, cy, btn_size, btn_size}
  draw_btn(self.btn_rep, "\xef\x80\x9e", self.repeat_mode)
  
	-- Stop Button (far left)
	self.btn_stop = {x + pad, cy, btn_size, btn_size}
	draw_btn(self.btn_stop, "\xef\x81\x8d", false, (self.playing_title ~= "" and style.text or style.dim))

  -- Show Video (far right)
  local vx = x + w - pad - btn_size
  self.btn_video = {vx, cy, btn_size, btn_size}
  draw_btn(self.btn_video, "\xef\x89\xac", self.playing_video_id ~= nil)
end

function YTView:on_mouse_pressed(button, x, y, clicks)
    if YTView.super.on_mouse_pressed(self, button, x, y, clicks) then return true end
  if button ~= "left" then return false end
  local function in_rect(rx, ry, rw, rh)
    return x >= rx and y >= ry and x <= rx + rw and y <= ry + rh
  end
  
  if self.search_box_rect and in_rect(table.unpack(self.search_box_rect)) then
    self.active_input = true
    core.set_active_view(self)
    local q = self.search_query or ""
    if clicks and clicks >= 2 and #q > 0 then
      self.sel_all = true
      self.cursor_pos = #q + 1
    else
      self.sel_all = false
      local tx = (self._search_text_x or self.search_box_rect[1]) - (self._search_scroll_x or 0)
      local rel_x = x - tx
      local best_pos = #q + 1
      if rel_x <= 0 then
        best_pos = 1
      else
        local i = 1
        local prev_w = 0
        while i <= #q do
          local nxt = i + 1
          while nxt <= #q and q:byte(nxt) >= 0x80 and q:byte(nxt) < 0xc0 do
            nxt = nxt + 1
          end
          local cur_w = style.font:get_width(q:sub(1, nxt - 1))
          if rel_x < (prev_w + cur_w) * 0.5 then
            best_pos = i
            break
          end
          prev_w = cur_w
          i = nxt
        end
      end
      self.cursor_pos = best_pos
    end
    core.redraw = true
    return true
  else
    self.active_input = false
    self.sel_all = false
    core.redraw = true
  end
  
  if self.btn_play and in_rect(table.unpack(self.btn_play)) then
    self:ensure_backend()
    if self.is_playing then 
      self:send({cmd = "pause"}) 
    else 
      if self.playing_video_id and self.playing_title and self.playing_title:match("^%(Recently Played%)") then
        self.playing_title = self.playing_title:gsub("^%(Recently Played%) ", "")
        self.pending_resume_time = self.current_time
        self:send({cmd = "play", video_id = self.playing_video_id, ml_concised = self.ml_concised, ml_model = self.models[self.selected_model_idx], language = self.selected_language, sponsor_block = true})
      else
        self:send({cmd = "resume"}) 
      end
    end
    return true
  end
  
  if self.progress_bar_rect and in_rect(table.unpack(self.progress_bar_rect)) then
    if self.total_time and self.total_time > 0 then
      local click_x = x - self.progress_bar_rect[1]
      local ratio = click_x / self.progress_bar_rect[3]
      local target_time = self.total_time * ratio
      self:ensure_backend()
      self:send({cmd = "seek_abs", offset = target_time})
      -- Optimistically update UI
      self.current_time = target_time
      core.redraw = true
    end
    return true
  end
  
  if self.btn_stop and in_rect(table.unpack(self.btn_stop)) then
    self:ensure_backend()
    self:send({cmd = "stop"})
    return true
  end
  if self.btn_rew and in_rect(table.unpack(self.btn_rew)) then
    self:ensure_backend()
    self:send({cmd = "seek", offset = -10})
    return true
  end
  if self.btn_fwd and in_rect(table.unpack(self.btn_fwd)) then
    self:ensure_backend()
    self:send({cmd = "seek", offset = 10})
    return true
  end
  if self.btn_rep and in_rect(table.unpack(self.btn_rep)) then
    self:ensure_backend()
    self.repeat_mode = not self.repeat_mode
    self:send({cmd = "set_repeat", enabled = self.repeat_mode})
    core.redraw = true
    return true
  end
  if self.btn_video and in_rect(table.unpack(self.btn_video)) then
    if self.playing_video_id then
      self:ensure_backend()
      self.status_msg = "Opening video in VLC GUI..."
      self.video_mode = true
      self.pending_resume_time = self.current_time
      self:send({cmd = "open_video", video_id = self.playing_video_id, language = self.selected_language, sponsor_block = true})
      core.redraw = true
    end
    return true
  end
  if self.btn_ml and in_rect(table.unpack(self.btn_ml)) then
    self.ml_concised = not self.ml_concised
    core.redraw = true
    return true
  end
  if self.btn_model and in_rect(table.unpack(self.btn_model)) then
    self.selected_model_idx = self.selected_model_idx + 1
    if self.selected_model_idx > #self.models then self.selected_model_idx = 1 end
    core.redraw = true
    return true
  end
  
  if self.btn_search_type and in_rect(table.unpack(self.btn_search_type)) then
    self.selected_search_type_idx = self.selected_search_type_idx + 1
    if self.selected_search_type_idx > #self.search_types then
      self.selected_search_type_idx = 1
    end
    self.search_type = self.search_types[self.selected_search_type_idx]
    core.redraw = true
    return true
  end
  
  if self.btn_lang and in_rect(table.unpack(self.btn_lang)) then
    local current_idx = 1
    for i, l in ipairs(self.available_languages) do
      if l == self.selected_language then current_idx = i; break end
    end
    current_idx = current_idx + 1
    if current_idx > #self.available_languages then current_idx = 1 end
    self.selected_language = self.available_languages[current_idx]
    
    if self.playing_video_id then
      self:ensure_backend()
      if self.video_mode then
        self.status_msg = "Reopening video in " .. self.selected_language .. "..."
        self.pending_resume_time = self.current_time
        self:send({cmd = "open_video", video_id = self.playing_video_id, language = self.selected_language, sponsor_block = true})
      else
        self.pending_resume_time = self.current_time
        self:send({cmd = "play", video_id = self.playing_video_id, ml_concised = self.ml_concised, ml_model = self.models[self.selected_model_idx], language = self.selected_language, sponsor_block = true})
      end
    end
    core.redraw = true
    return true
  end
  
  if self.btn_prev and in_rect(table.unpack(self.btn_prev)) then
    if self.current_page > 1 then
      self:ensure_backend()
      self.status_msg = "Loading Page " .. (self.current_page - 1) .. "..."
      self:send({cmd = "search", query = self.search_query, page = self.current_page - 1, search_type = self.search_type})
      core.redraw = true
    end
    return true
  end
  
  if self.btn_next and in_rect(table.unpack(self.btn_next)) then
    if self.current_page < self.total_pages then
      self:ensure_backend()
      self.status_msg = "Loading Page " .. (self.current_page + 1) .. "..."
      self:send({cmd = "search", query = self.search_query, page = self.current_page + 1, search_type = self.search_type})
      core.redraw = true
    end
    return true
  end
  
  local function handle_item_click(res)
    if res.type == "playlist" then
      self.expanded_playlists[res.id] = not self.expanded_playlists[res.id]
      if self.expanded_playlists[res.id] and not self.playlist_videos[res.id] then
        self:ensure_backend()
        self:send({cmd = "playlist_videos", playlist_id = res.id})
      end
      core.redraw = true
      return true
    else
      self:ensure_backend()
      self.status_msg = "Loading..."
      self.playing_title = res.title or ""
      self.playing_video_id = res.id
      self.video_mode = false
      self.pending_resume_time = nil
      self:send({cmd = "play", video_id = res.id, ml_concised = self.ml_concised, ml_model = self.models[self.selected_model_idx], language = self.selected_language, sponsor_block = true})
      return true
    end
  end

  if not self.results_clip_rect or in_rect(table.unpack(self.results_clip_rect)) then
    for _, res in ipairs(self.results) do
      if res.rect and in_rect(table.unpack(res.rect)) then
        if handle_item_click(res) then return true end
      end
      if res.type == "playlist" and self.expanded_playlists[res.id] then
        local pvs = self.playlist_videos[res.id]
        if pvs then
          for _, v in ipairs(pvs) do
            if v.rect and in_rect(table.unpack(v.rect)) then
              if handle_item_click(v) then return true end
            end
          end
        end
      end
    end
  end
  return false
end

local function utf8_prev_pos(str, pos)
  if pos <= 1 then return 1 end
  local i = pos - 1
  while i > 1 and str:byte(i) >= 0x80 and str:byte(i) < 0xc0 do
    i = i - 1
  end
  return i
end

local function utf8_next_pos(str, pos)
  local len = #str
  if pos > len then return len + 1 end
  local i = pos + 1
  while i <= len and str:byte(i) >= 0x80 and str:byte(i) < 0xc0 do
    i = i + 1
  end
  return i
end

function YTView:insert_search_text(text)
  if not text or text == "" then return end
  text = tostring(text):gsub("[\r\n]+", " ")
  if self.sel_all then
    self.search_query = ""
    self.cursor_pos = 1
    self.sel_all = false
  end
  local q = self.search_query or ""
  local pos = math.max(1, math.min(#q + 1, self.cursor_pos or (#q + 1)))
  self.search_query = q:sub(1, pos - 1) .. text .. q:sub(pos)
  self.cursor_pos = pos + #text
  core.redraw = true
end

function YTView:submit_search()
  self:ensure_backend()
  self.status_msg = "Searching..."
  self.results = {}
  self.current_page = 1
  self.total_pages = 1
  self:send({cmd = "search", query = self.search_query or "", page = 1, search_type = self.search_type})
  self.active_input = false
  self.sel_all = false
  core.redraw = true
end

function YTView:on_text_input(text)
  if self.active_input then
    self:insert_search_text(text)
    return true
  end
end

function YTView:handle_search_key(key)
  if not self.active_input then return false end
  local q = self.search_query or ""
  local pos = math.max(1, math.min(#q + 1, self.cursor_pos or (#q + 1)))

  if key == "backspace" or key == "shift+backspace" then
    if self.sel_all then
      self.search_query = ""
      self.cursor_pos = 1
      self.sel_all = false
    elseif pos > 1 then
      local prev = utf8_prev_pos(q, pos)
      self.search_query = q:sub(1, prev - 1) .. q:sub(pos)
      self.cursor_pos = prev
    end
    core.redraw = true
    return true
  elseif key == "ctrl+backspace" then
    if self.sel_all then
      self.search_query = ""
      self.cursor_pos = 1
      self.sel_all = false
    elseif pos > 1 then
      local p = pos
      while p > 1 and q:sub(p - 1, p - 1):match("%s") do p = p - 1 end
      while p > 1 and not q:sub(p - 1, p - 1):match("%s") do p = p - 1 end
      self.search_query = q:sub(1, p - 1) .. q:sub(pos)
      self.cursor_pos = p
    end
    core.redraw = true
    return true
  elseif key == "delete" then
    if self.sel_all then
      self.search_query = ""
      self.cursor_pos = 1
      self.sel_all = false
    elseif pos <= #q then
      local nxt = utf8_next_pos(q, pos)
      self.search_query = q:sub(1, pos - 1) .. q:sub(nxt)
    end
    core.redraw = true
    return true
  elseif key == "left" then
    self.sel_all = false
    self.cursor_pos = utf8_prev_pos(q, pos)
    core.redraw = true
    return true
  elseif key == "right" then
    self.sel_all = false
    self.cursor_pos = utf8_next_pos(q, pos)
    core.redraw = true
    return true
  elseif key == "ctrl+left" then
    self.sel_all = false
    local p = pos
    while p > 1 and q:sub(p - 1, p - 1):match("%s") do p = p - 1 end
    while p > 1 and not q:sub(p - 1, p - 1):match("%s") do p = p - 1 end
    self.cursor_pos = p
    core.redraw = true
    return true
  elseif key == "ctrl+right" then
    self.sel_all = false
    local p = pos
    while p <= #q and not q:sub(p, p):match("%s") do p = p + 1 end
    while p <= #q and q:sub(p, p):match("%s") do p = p + 1 end
    self.cursor_pos = p
    core.redraw = true
    return true
  elseif key == "home" then
    self.sel_all = false
    self.cursor_pos = 1
    core.redraw = true
    return true
  elseif key == "end" then
    self.sel_all = false
    self.cursor_pos = #q + 1
    core.redraw = true
    return true
  elseif key == "ctrl+a" then
    self.sel_all = (#q > 0)
    self.cursor_pos = #q + 1
    core.redraw = true
    return true
  elseif key == "ctrl+c" then
    if #q > 0 then system.set_clipboard(q) end
    return true
  elseif key == "ctrl+x" then
    if #q > 0 then
      system.set_clipboard(q)
      self.search_query = ""
      self.cursor_pos = 1
      self.sel_all = false
      core.redraw = true
    end
    return true
  elseif key == "ctrl+v" then
    local clip = system.get_clipboard()
    if clip and #clip > 0 then
      self:insert_search_text(clip)
    end
    return true
  elseif key == "return" or key == "keypad enter" or key == "enter" then
    self:submit_search()
    return true
  elseif key == "escape" then
    if self.sel_all then
      self.sel_all = false
    else
      self.active_input = false
    end
    core.redraw = true
    return true
  end
  return false
end

function YTView:on_key_pressed(key)
  return self:handle_search_key(key)
end

-- Ensure legacy accidental global bindings for return/backspace are completely removed
if keymap and keymap.unbind then
  pcall(keymap.unbind, "youtube-player:search")
  pcall(keymap.unbind, "youtube-player:backspace")
end

local yt_view_instance = nil

local function is_yt_search_active()
  local v = core.active_view
  return v ~= nil
     and (v == yt_view_instance or v.name == "YouTube Player")
     and v.active_input == true
end

local function get_active_yt_view()
  local v = core.active_view
  if v and (v == yt_view_instance or v.name == "YouTube Player") then
    return v
  end
  return yt_view_instance
end

command.add(is_yt_search_active, {
  ["youtube-player:input-backspace"]      = function() local v = get_active_yt_view(); return v and v:handle_search_key("backspace") or false end,
  ["youtube-player:input-ctrl-backspace"] = function() local v = get_active_yt_view(); return v and v:handle_search_key("ctrl+backspace") or false end,
  ["youtube-player:input-delete"]         = function() local v = get_active_yt_view(); return v and v:handle_search_key("delete") or false end,
  ["youtube-player:input-left"]           = function() local v = get_active_yt_view(); return v and v:handle_search_key("left") or false end,
  ["youtube-player:input-right"]          = function() local v = get_active_yt_view(); return v and v:handle_search_key("right") or false end,
  ["youtube-player:input-ctrl-left"]      = function() local v = get_active_yt_view(); return v and v:handle_search_key("ctrl+left") or false end,
  ["youtube-player:input-ctrl-right"]     = function() local v = get_active_yt_view(); return v and v:handle_search_key("ctrl+right") or false end,
  ["youtube-player:input-home"]           = function() local v = get_active_yt_view(); return v and v:handle_search_key("home") or false end,
  ["youtube-player:input-end"]            = function() local v = get_active_yt_view(); return v and v:handle_search_key("end") or false end,
  ["youtube-player:input-select-all"]     = function() local v = get_active_yt_view(); return v and v:handle_search_key("ctrl+a") or false end,
  ["youtube-player:input-copy"]           = function() local v = get_active_yt_view(); return v and v:handle_search_key("ctrl+c") or false end,
  ["youtube-player:input-cut"]            = function() local v = get_active_yt_view(); return v and v:handle_search_key("ctrl+x") or false end,
  ["youtube-player:input-paste"]          = function() local v = get_active_yt_view(); return v and v:handle_search_key("ctrl+v") or false end,
  ["youtube-player:input-submit"]         = function() local v = get_active_yt_view(); return v and v:handle_search_key("return") or false end,
  ["youtube-player:input-escape"]         = function() local v = get_active_yt_view(); return v and v:handle_search_key("escape") or false end,
})

command.add(nil, {
  ["youtube-player:toggle"] = function()
    local sidebar = _G.get_sidebar_node and _G.get_sidebar_node()
    
    local node = yt_view_instance and core.root_view.root_node:get_node_for_view(yt_view_instance)
    
    if yt_view_instance and node then
      if sidebar and node == sidebar then
        if sidebar.active_view == yt_view_instance then
          node:close_view(core.root_view.root_node, yt_view_instance)
          -- DO NOT set to nil, so the music keeps playing in the background
        else
          node:set_active_view(yt_view_instance)
          core.set_active_view(yt_view_instance)
        end
      else
        node:set_active_view(yt_view_instance)
        core.set_active_view(yt_view_instance)
      end
    else
      if not yt_view_instance then
        yt_view_instance = YTView()
        rawset(_G, "_yt_instance", yt_view_instance)
      end
      
      if sidebar then
        sidebar:add_view(yt_view_instance)
        sidebar:set_active_view(yt_view_instance)
        core.set_active_view(yt_view_instance)
      else
        local node = core.root_view:get_active_node_default()
        local w = core.root_view.size.x
        local h = core.root_view.size.y
        -- Safely split the active leaf node instead of the root
        node:split("right", yt_view_instance, {x = w - 400, y = h}, true)
        core.set_active_view(yt_view_instance)
      end
    end
  end,
  
  ["youtube-player:play-pause"] = function()
    if yt_view_instance then
      yt_view_instance:ensure_backend()
      if yt_view_instance.is_playing then
        yt_view_instance:send({cmd = "pause"})
      else
        yt_view_instance:send({cmd = "resume"})
      end
    end
  end,
  
  ["youtube-player:seek-forward"] = function()
    if yt_view_instance then
      yt_view_instance:ensure_backend()
      yt_view_instance:send({cmd = "seek", offset = 10})
    end
  end,
  
  ["youtube-player:seek-backward"] = function()
    if yt_view_instance then
      yt_view_instance:ensure_backend()
      yt_view_instance:send({cmd = "seek", offset = -10})
    end
  end,
  
  ["youtube-player:quick-play"] = function(query)
    local function do_play(text)
      if not yt_view_instance then
        yt_view_instance = YTView()
        rawset(_G, "_yt_instance", yt_view_instance)
        local sidebar = _G.get_sidebar_node and _G.get_sidebar_node()
        if sidebar then
          sidebar:add_view(yt_view_instance)
        else
          local node = core.root_view:get_active_node_default()
          if node then
            local w = core.root_view.size.x
            local h = core.root_view.size.y
            node:split("right", yt_view_instance, {x = math.max(200, w - 400), y = h}, true)
          end
        end
      end
      if yt_view_instance then
        yt_view_instance:ensure_backend()
        yt_view_instance.status_msg = "Quick Playing: " .. tostring(text)
        yt_view_instance.results = {}
        yt_view_instance.auto_play_first = true
        yt_view_instance.pending_resume_time = nil
        yt_view_instance:send({cmd = "search", query = text, page = 1, search_type = "video"})
        core.redraw = true
      end
    end
    if query and type(query) == "string" and #query > 0 then
      do_play(query)
    else
      core.command_view:enter("Search YouTube to Quick Play", {
        submit = do_play
      })
    end
  end,

  ["youtube-player:search"] = function(query)
    if not yt_view_instance then
      yt_view_instance = YTView()
      rawset(_G, "_yt_instance", yt_view_instance)
      local sidebar = _G.get_sidebar_node and _G.get_sidebar_node()
      if sidebar then
        sidebar:add_view(yt_view_instance)
      else
        local node = core.root_view:get_active_node_default()
        if node then
          local w = core.root_view.size.x
          local h = core.root_view.size.y
          node:split("right", yt_view_instance, {x = math.max(200, w - 400), y = h}, true)
        end
      end
    end
    if query and type(query) == "string" and #query > 0 then
      if yt_view_instance then
        yt_view_instance:ensure_backend()
        yt_view_instance:send({cmd = "search", query = query, page = 1, search_type = "video"})
      end
    else
      core.command_view:enter("Search YouTube", {
        submit = function(text)
          if yt_view_instance and text and #text > 0 then
            yt_view_instance:ensure_backend()
            yt_view_instance:send({cmd = "search", query = text, page = 1, search_type = "video"})
          end
        end
      })
    end
  end
})

keymap.add {
  ["alt+q"]          = "youtube-player:play-pause",
  ["alt+right"]      = "youtube-player:seek-forward",
  ["alt+left"]       = "youtube-player:seek-backward",
  ["backspace"]      = "youtube-player:input-backspace",
  ["shift+backspace"]= "youtube-player:input-backspace",
  ["ctrl+backspace"] = "youtube-player:input-ctrl-backspace",
  ["delete"]         = "youtube-player:input-delete",
  ["left"]           = "youtube-player:input-left",
  ["right"]          = "youtube-player:input-right",
  ["ctrl+left"]      = "youtube-player:input-ctrl-left",
  ["ctrl+right"]     = "youtube-player:input-ctrl-right",
  ["home"]           = "youtube-player:input-home",
  ["end"]            = "youtube-player:input-end",
  ["ctrl+a"]         = "youtube-player:input-select-all",
  ["ctrl+c"]         = "youtube-player:input-copy",
  ["ctrl+x"]         = "youtube-player:input-cut",
  ["ctrl+v"]         = "youtube-player:input-paste",
  ["cmd+v"]          = "youtube-player:input-paste",
  ["shift+insert"]   = "youtube-player:input-paste",
  ["return"]         = "youtube-player:input-submit",
  ["keypad enter"]   = "youtube-player:input-submit",
  ["escape"]         = "youtube-player:input-escape",
}

-- Status Bar Integration (Mini Player)
local status_view = require "core.statusview"
if status_view and core.status_view then
  core.status_view:add_item({
    name = "youtube_player_playpause",
    alignment = status_view.Item.RIGHT,
    position = 1,
    get_item = function()
      local v = yt_view_instance
      if not v or not v.playing_title or v.playing_title == "" then return {} end
      if v.playing_title:match("^%(Recently Played%)") or v.status_msg == "Stopped." then return {} end
      local icon = v.is_playing and "\xef\x81\x8c" or "\xef\x81\x8b"
      return { style.icon_font, style.accent, icon }
    end,
    command = "youtube-player:play-pause"
  })

  core.status_view:add_item({
    name = "youtube_player_status",
    alignment = status_view.Item.RIGHT,
    position = 2,
    get_item = function()
      local v = yt_view_instance
      if not v or not v.playing_title or v.playing_title == "" then return {} end
      if v.playing_title:match("^%(Recently Played%)") or v.status_msg == "Stopped." then return {} end
      return { style.text, " " .. v.playing_title:sub(1, 30) .. (v.playing_title:len() > 30 and "..." or "") }
    end,
    command = "youtube-player:toggle"
  })
end

return YTView

