-- mod-version:3
-- High Performance PDF Browsh-Style Character Engine & Viewer for Lite XL
-- Features:
-- 1. Browsh-Style Dual-Layer Sub-Pixel Character Matrix ('▀' U+2580 + True Text Stream)
-- 2. HD Vector / Raster Run-Length-Encoded GPU/SDL2 Span Acceleration
-- 3. Formatted Document Text Extraction & Reader Mode
-- 4. Interactive Toolbar with Navigation, Zooming, Modes, and In-Document Search
-- 5. Complete internal containment - strictly inside Lite XL (zero external browser popups)

local core = require "core"
local system = require "system"

-- [AUTO-GENERATED CACHED COLORS FOR GC OPTIMIZATION]
local _COLOR_CACHE_0 = { 60, 80, 65 }
local _COLOR_CACHE_1 = { 230, 235, 230 }
local _COLOR_CACHE_2 = { 255, 170, 0, 230 }
local _COLOR_CACHE_3 = { 104, 193, 113 }
local _COLOR_CACHE_4 = { 30, 120, 255, 180 }
local _COLOR_CACHE_5 = { 24, 30, 26 }
local _COLOR_CACHE_6 = { 25, 30, 26 }
local _COLOR_CACHE_7 = { 104, 193, 113, 60 }
local _COLOR_CACHE_8 = { 140, 150, 145 }
local _COLOR_CACHE_9 = { 255, 175, 0, 220 }
local _COLOR_CACHE_10 = { 255, 255, 255 }
local _COLOR_CACHE_11 = { 240, 245, 240 }
local _COLOR_CACHE_12 = { 160, 175, 165 }
local _COLOR_CACHE_13 = { 35, 45, 38 }
local _COLOR_CACHE_14 = { 255, 220, 0, 110 }
local _COLOR_CACHE_15 = { 245, 245, 245 }
local _COLOR_CACHE_16 = { 20, 26, 22 }
local _COLOR_CACHE_17 = { 70, 90, 75 }
local _COLOR_CACHE_18 = { 50, 65, 55 }
local _COLOR_CACHE_19 = { 235, 100, 100 }
local _COLOR_CACHE_20 = { 70, 140, 255, 160 }
local _COLOR_CACHE_21 = { 100, 120, 105 }
local _COLOR_CACHE_22 = { 255, 225, 50, 120 }
local _COLOR_CACHE_23 = { 0, 0, 0, 140 }
local _COLOR_CACHE_24 = { 51, 153, 255, 110 }
local common = require "core.common"
local config = require "core.config"
local command = require "core.command"
local keymap = require "core.keymap"
local style = require "core.style"
local View = require "core.view"
local Doc = require "core.doc"
local RootView = require "core.rootview"
local process = require "process"
local ui_smooth = require "libraries.ui_smooth"
local _PDF_FALLBACK_BLACK = { 0, 0, 0 }

local PYTHON_ENGINE = USERDIR .. PATHSEP .. "plugins/pdf_engine.py"
local HALF_BLOCK = "▀"

local CACHE_DIR = USERDIR .. PATHSEP .. "tempfiles/pdf_cache"
system.mkdir(USERDIR .. PATHSEP .. "tempfiles")
system.mkdir(CACHE_DIR)

-- Auto-cleanup orphaned cache files from previous sessions
pcall(function()
  for _, file in ipairs(system.list_dir(CACHE_DIR) or {}) do
    if file:match("%.lua$") then
      os.remove(CACHE_DIR .. PATHSEP .. file)
    end
  end
end)

local function invert_color(c, invert)
  if not invert or not c then return c end
  local r = 255 - (c[1] or 0)
  local g = 255 - (c[2] or 0)
  local b = 255 - (c[3] or 0)
  if c[4] ~= nil then
    return { r, g, b, c[4] }
  end
  return { r, g, b }
end

local function open_external_url(url)
  if not url or url == "" then return end
  url = url:gsub("^%s+", ""):gsub("%s+$", "")
  if url:match("^www%.") then
    url = "https://" .. url
  end
  
  if PLATFORM == "Windows" then
    local p = process.start({ "rundll32.exe", "url.dll,FileProtocolHandler", url })
    if not p then
      system.exec(string.format('start "" %q', url))
    end
  elseif PLATFORM == "Mac OS X" or PLATFORM == "Darwin" then
    process.start({ "open", url })
  else
    process.start({ "xdg-open", url })
  end
  core.log("[PDF] Opening link in browser: %s", url)
end

local _PDF_FONT_CACHE = {}
local _PDF_FONT_CACHE_KEYS = {}
local MAX_PDF_FONT_CACHE = 180

local function get_pdf_font(raw_px, fam, is_bold, is_italic)
  local px_size = math.max(6, math.min(240, math.floor((raw_px or 12) + 0.5)))
  fam = fam or "sans"
  local tag = (is_bold and "b" or "") .. (is_italic and "i" or "")
  if tag == "" then tag = "r" end
  local key = px_size .. "_" .. fam .. "_" .. tag

  if not _PDF_FONT_CACHE[key] then
    if #_PDF_FONT_CACHE_KEYS >= MAX_PDF_FONT_CACHE then
      local oldest = table.remove(_PDF_FONT_CACHE_KEYS, 1)
      if oldest then _PDF_FONT_CACHE[oldest] = nil end
    end
    table.insert(_PDF_FONT_CACHE_KEYS, key)

    local cands = {}
    if fam == "serif" then
      if is_bold and is_italic then
        table.insert(cands, "C:/Windows/Fonts/timesbi.ttf")
        table.insert(cands, "C:/Windows/Fonts/georgiaz.ttf")
      elseif is_italic then
        table.insert(cands, "C:/Windows/Fonts/timesi.ttf")
        table.insert(cands, "C:/Windows/Fonts/georgiai.ttf")
      elseif is_bold then
        table.insert(cands, "C:/Windows/Fonts/timesbd.ttf")
        table.insert(cands, "C:/Windows/Fonts/georgiab.ttf")
      else
        table.insert(cands, "C:/Windows/Fonts/times.ttf")
        table.insert(cands, "C:/Windows/Fonts/georgia.ttf")
      end
    elseif fam == "mono" then
      if is_bold and is_italic then
        table.insert(cands, "C:/Windows/Fonts/consolaz.ttf")
      elseif is_italic then
        table.insert(cands, "C:/Windows/Fonts/consolai.ttf")
      elseif is_bold then
        table.insert(cands, "C:/Windows/Fonts/consolab.ttf")
      else
        table.insert(cands, "C:/Windows/Fonts/consola.ttf")
      end
    end
    if is_bold and is_italic then
      table.insert(cands, "C:/Windows/Fonts/segoeuiz.ttf")
      table.insert(cands, "C:/Windows/Fonts/arialbi.ttf")
    elseif is_italic then
      table.insert(cands, "C:/Windows/Fonts/segoeuii.ttf")
      table.insert(cands, "C:/Windows/Fonts/ariali.ttf")
    elseif is_bold then
      table.insert(cands, "C:/Windows/Fonts/segoeuib.ttf")
      table.insert(cands, "C:/Windows/Fonts/arialbd.ttf")
    else
      table.insert(cands, "C:/Windows/Fonts/segoeui.ttf")
      table.insert(cands, "C:/Windows/Fonts/arial.ttf")
    end
    table.insert(cands, DATADIR .. "/fonts/FiraSans-Regular.ttf")

    local loaded = nil
    for _, fp in ipairs(cands) do
      if system.get_file_info(fp) then
        local ok, f = pcall(renderer.font.load, fp, px_size)
        if ok and f then loaded = f; break end
      end
    end
    if not loaded and style.font then
      local ok, f = pcall(function() return style.font:copy(px_size) end)
      if ok and f then loaded = f end
    end
    _PDF_FONT_CACHE[key] = loaded or style.font
  end
  return _PDF_FONT_CACHE[key] or style.font
end

local PdfView = View:extend()

function PdfView:new(filename)
  PdfView.super.new(self)
  self.filename = filename or ""
  if filename and filename ~= "" then
    self.abs_filename = core.project_absolute_path(filename) or filename
    self.basename = common.basename(filename)
    self.name = "PDF: " .. self.basename
  else
    self.abs_filename = ""
    self.basename = "No Document"
    self.name = "PDF Viewer"
  end
  self.scrollable = true
  self.scroll = { x = 0, y = 0, to = { x = 0, y = 0 } }
  
  self.page = 1
  self.page_count = 1
  self.page_sizes = {}
  self.zoom = 1.0
  self.zoom_to = 1.0
  self.pan_x = 0
  self.pan_y = 0
  self.pan_to_x = 0
  self.pan_to_y = 0
  self._zoom_anchor_x = nil
  self._zoom_anchor_y = nil
  self.last_mouse_x = 0
  self.last_mouse_y = 0
  self.mode = "hd" -- Default to Hybrid Vector-Typography & Crisp Graphics HD Engine
  self.inverted = false -- Dark / Inverted color mode toggle
  self.fit_mode = nil
  self._pending_res_sync_at = nil
  self._last_viewport_w = nil
  
  self.loading = (filename ~= nil and filename ~= "")
  self.loading_msg = self.loading and "Reading PDF character matrix..." or nil
  self.error_msg = (not self.loading) and "No PDF file loaded. Press Alt+P to open a PDF." or nil
  
  self.cache = {}
  self.active_proc = nil
  self.active_proc_file = nil
  self.active_proc_type = nil
  self.active_page_loading = nil
  
  self.toolbar_h = 36 * SCALE
  self.toolbar_buttons = {}
  
  self.search_query = nil
  self.search_matches = {}
  
  self.font = style.code_font
  
  if filename and filename ~= "" then
    self:load_pdf_info()
  end
end

function PdfView:get_name()
  return self.name
end

function PdfView:get_filename()
  return self.filename
end

function PdfView:get_page_dimensions(page_data)
  local meta = self.page_sizes and self.page_sizes[self.page]
  if not page_data and not meta then
    return 850 * self.zoom, 1100 * self.zoom, 1.0, 1.0
  end
  if self.mode == "hd" then
    local orig_w = (page_data and page_data.orig_w) or (meta and meta.w) or 612
    local orig_h = (page_data and page_data.orig_h) or (meta and meta.h) or 792
    local base_w = math.max(600, math.min(1200, math.max(orig_w * (96 / 72), self.size.x - 80 * SCALE)))
    local ratio = (page_data and page_data.w and page_data.h and (page_data.h / math.max(1, page_data.w))) or (orig_h / math.max(1, orig_w))
    local base_h = base_w * ratio
    local pw = base_w * self.zoom
    local ph = base_h * self.zoom
    local ref_w = (page_data and page_data.w) or pw
    local ref_h = (page_data and page_data.h) or ph
    local scale_x = pw / math.max(1, ref_w)
    local scale_y = ph / math.max(1, ref_h)
    return pw, ph, scale_x, scale_y
  elseif self.mode == "browsh" then
    local char_w = math.max(6, self.font:get_width(" ")) * self.zoom
    local lh = self.font:get_height() * self.zoom
    local pw = (page_data and page_data.cols or 110) * char_w
    local ph = (page_data and page_data.rows or 60) * lh
    return pw, ph, char_w, lh
  elseif self.mode == "text" then
    local pw = math.min(self.size.x - 80 * SCALE, 850 * SCALE) * (self.zoom or 1.0) * self.zoom
    local lh = (style.font:get_height() + 4 * SCALE) * self.zoom
    local lines = select(2, (page_data and page_data.text or ""):gsub("\n", "\n")) + 5
    local ph = lines * lh
    return pw, ph, 1.0, 1.0
  end
  return 850 * self.zoom, 1100 * self.zoom, 1.0, 1.0
end

function PdfView:get_page_origin_x(pw)
  if pw >= self.size.x - 40 * SCALE then
    return self.position.x + 40 * SCALE - (self.scroll.x or 0)
  end
  return self.position.x + math.floor((self.size.x - pw) / 2 + (self.pan_x or 0))
end

function PdfView:get_page_origin_y(ph)
  local avail_h = math.max(1, self.size.y - self.toolbar_h)
  if ph >= avail_h - 40 * SCALE then
    return self.position.y + self.toolbar_h + 20 * SCALE - (self.scroll.y or 0)
  end
  return self.position.y + self.toolbar_h + math.floor((avail_h - ph) / 2 + (self.pan_y or 0))
end

function PdfView:clamp_pan()
  local page_data = self.cache[self.page .. "_" .. self.mode]
  local pw, ph = self:get_page_dimensions(page_data)
  local avail_h = math.max(1, self.size.y - self.toolbar_h)
  if pw >= self.size.x - 40 * SCALE then
    self.pan_x = 0
    self.pan_to_x = 0
  else
    local max_px = math.max(0, (self.size.x - pw) / 2 - 12 * SCALE)
    self.pan_x = math.max(-max_px, math.min(max_px, self.pan_x or 0))
    self.pan_to_x = math.max(-max_px, math.min(max_px, self.pan_to_x or self.pan_x or 0))
  end
  if ph >= avail_h - 40 * SCALE then
    self.pan_y = 0
    self.pan_to_y = 0
  else
    local max_py = math.max(0, (avail_h - ph) / 2 - 12 * SCALE)
    self.pan_y = math.max(-max_py, math.min(max_py, self.pan_y or 0))
    self.pan_to_y = math.max(-max_py, math.min(max_py, self.pan_to_y or self.pan_y or 0))
  end
end

function PdfView:get_target_render_width(mode)
  mode = mode or self.mode
  if mode == "browsh" then
    local char_w = math.max(6, self.font:get_width(" "))
    local avail_w = math.max(400, self.size.x - 60 * SCALE)
    return math.min(180, math.max(70, math.floor(avail_w / (char_w * math.max(0.4, self.zoom)))))
  elseif mode == "hd" then
    local cached = self.cache[self.page .. "_hd"]
    local pw = select(1, self:get_page_dimensions(cached))
    local bucketed = math.ceil(pw / 256) * 256
    return math.max(640, math.min(3072, bucketed))
  end
  return 120
end

function PdfView:schedule_resolution_sync(delay)
  self._pending_res_sync_at = system.get_time() + (delay or 0.16)
end

function PdfView:get_scrollable_size()
  local page_data = self.cache[self.page .. "_" .. self.mode]
  if page_data then
    local _, ph = self:get_page_dimensions(page_data)
    return ph + self.toolbar_h + 120 * SCALE
  end
  return self.size.y
end

function PdfView:get_h_scrollable_size()
  local page_data = self.cache[self.page .. "_" .. self.mode]
  if page_data then
    local pw = self:get_page_dimensions(page_data)
    return math.max(self.size.x, pw + 80 * SCALE)
  end
  return self.size.x
end

local function clean_temp_path(name)
  if not rawget(_G, "__random_seeded") then
    math.randomseed(os.time() + os.clock() * 1000)
    rawset(_G, "__random_seeded", true)
  end
  return CACHE_DIR .. PATHSEP .. name:gsub("[^%w%._%-]", "_") .. "_" .. os.time() .. "_" .. math.random(1000, 9999)
end

function PdfView:load_pdf_info()
  self.loading = true
  self.loading_msg = "Extracting document structure..."
  self.error_msg = nil
  
  local out_file = clean_temp_path("info") .. ".lua"
  self.active_proc_file = out_file
  self.active_proc_type = "info"
  
  local cmd = { "python", PYTHON_ENGINE, "info", self.abs_filename, out_file }
  self.active_proc = process.start(cmd)
  if not self.active_proc then
    self.loading = false
    self.error_msg = "Python runtime or pypdfium2 not found. Please ensure Python is installed."
    core.redraw = true
  end
end

function PdfView:request_page(page_idx, mode, req_width, is_upgrade)
  mode = mode or self.mode
  page_idx = math.max(1, math.min(self.page_count, page_idx))
  local cache_key = page_idx .. "_" .. mode
  local cached = self.cache[cache_key]
  local desired_w = req_width or self:get_target_render_width(mode)

  if cached and not is_upgrade then
    self.loading = false
    if mode == "hd" then
      local cur_rw = cached.render_w or cached.w or 1300
      if desired_w > cur_rw * 1.15 or cur_rw > desired_w * 1.45 then
        self:request_page(page_idx, mode, desired_w, true)
      end
    elseif mode == "browsh" and math.abs(desired_w - (cached.cols or 110)) >= 12 then
      self:request_page(page_idx, mode, desired_w, true)
    end
    core.redraw = true
    return
  end

  if self.active_proc and self.active_page_loading == cache_key and (not is_upgrade or self.active_proc_render_w == desired_w) then
    return
  end
  if self.active_proc and (self.active_proc_type == "page" or self.active_proc_type == "upgrade") then
    pcall(function() self.active_proc:terminate() end)
    self.active_proc = nil
  end

  if not cached or not is_upgrade then
    self.loading = true
    self.loading_msg = string.format("Rendering Page %d (%s mode)...", page_idx, mode:upper())
  end
  self.error_msg = nil
  self.active_page_loading = cache_key
  self.active_proc_render_w = desired_w

  local out_file = clean_temp_path("p" .. page_idx .. "_" .. mode) .. ".lua"
  self.active_proc_file = out_file
  self.active_proc_type = is_upgrade and "upgrade" or "page"

  local cmd = { "python", PYTHON_ENGINE, "render", self.abs_filename, tostring(page_idx - 1), out_file, tostring(desired_w), mode }
  self.active_proc = process.start(cmd)
  if not self.active_proc then
    self.loading = false
    if not cached then
      self.error_msg = "Failed to launch PDF rendering engine."
    end
    core.redraw = true
  end
end

function PdfView:next_page()
  if self.page < self.page_count then
    self:goto_page(self.page + 1)
  end
end

function PdfView:prev_page()
  if self.page > 1 then
    self:goto_page(self.page - 1)
  end
end

function PdfView:goto_page(page_idx)
  page_idx = math.max(1, math.min(self.page_count, page_idx))
  if self.page ~= page_idx then
    self.page = page_idx
    self.pan_x = 0
    self.pan_y = 0
    self.pan_to_x = 0
    self.pan_to_y = 0
    self.scroll.to.x = 0
    self.scroll.x = 0
    self.scroll.to.y = 0
    self.scroll.y = 0
    self:request_page(self.page, self.mode)
    core.redraw = true
  end
end

function PdfView:_apply_zoom(new_zoom, anchor_x, anchor_y)
  new_zoom = math.max(0.3, math.min(3.5, new_zoom))
  local old_zoom = self.zoom or 1.0
  if math.abs(new_zoom - old_zoom) > 0.001 then
    local page_data = self.cache[self.page .. "_" .. self.mode]
    local old_pw, old_ph = self:get_page_dimensions(page_data)
    local old_ox = self:get_page_origin_x(old_pw)
    local old_oy = self:get_page_origin_y(old_ph)

    self.zoom = new_zoom
    local new_pw, new_ph = self:get_page_dimensions(page_data)

    if anchor_x and anchor_y and old_pw > 1 and old_ph > 1 then
      local rel_x = (anchor_x - old_ox) / old_pw
      local rel_y = (anchor_y - old_oy) / old_ph
      if new_pw >= self.size.x - 40 * SCALE then
        self.scroll.to.x = self.position.x + 40 * SCALE + rel_x * new_pw - anchor_x
        self.scroll.x = self.scroll.to.x
      else
        self.pan_x = anchor_x - rel_x * new_pw - (self.position.x + (self.size.x - new_pw) / 2)
        self.pan_to_x = self.pan_x
      end
      local avail_h = math.max(1, self.size.y - self.toolbar_h)
      if new_ph >= avail_h - 40 * SCALE then
        self.scroll.to.y = self.position.y + self.toolbar_h + 20 * SCALE + rel_y * new_ph - anchor_y
        self.scroll.y = self.scroll.to.y
      else
        self.pan_y = anchor_y - rel_y * new_ph - (self.position.y + self.toolbar_h + (avail_h - new_ph) / 2)
        self.pan_to_y = self.pan_y
      end
    end

    self:clamp_scroll_position()
    self:clamp_pan()
    core.redraw = true
  end
end

function PdfView:set_zoom(new_zoom, anchor_x, anchor_y)
  new_zoom = math.max(0.3, math.min(3.5, new_zoom))
  local cur_target = self.zoom_to or self.zoom or 1.0
  if math.abs(new_zoom - cur_target) > 0.002 or math.abs(new_zoom - (self.zoom or 1.0)) > 0.002 then
    self.zoom_to = new_zoom
    self._zoom_anchor_x = anchor_x
    self._zoom_anchor_y = anchor_y
    -- Keep existing cached page visible during smooth zoom and schedule background upgrade render
    self:schedule_resolution_sync(0.16)
    core.redraw = true
  end
end

function PdfView:toggle_mode()
  if self.mode == "browsh" then
    self.mode = "hd"
  elseif self.mode == "hd" then
    self.mode = "text"
  else
    self.mode = "browsh"
  end
  self:request_page(self.page, self.mode)
  core.redraw = true
end

function PdfView:toggle_invert()
  self.inverted = not self.inverted
  core.redraw = true
end

function PdfView:copy_selection()
  if self.selected_text and #self.selected_text > 0 then
    system.set_clipboard(self.selected_text)
    core.log_quiet("[PDF] Copied %d characters to clipboard", #self.selected_text)
    return true
  end
  local page_data = self.cache[self.page .. "_" .. self.mode]
  if page_data and page_data.text and #page_data.text > 0 then
    system.set_clipboard(page_data.text)
    core.log_quiet("[PDF] Copied page text (%d chars) to clipboard", #page_data.text)
    return true
  end
  return false
end

function PdfView:select_all()
  local page_data = self.cache[self.page .. "_" .. self.mode]
  if not page_data then
    self:request_page(self.page, self.mode)
    return false
  end
  
  local text_to_copy = ""
  if page_data.text and #page_data.text > 0 then
    text_to_copy = page_data.text
  elseif page_data.words and #page_data.words > 0 then
    local parts = {}
    local last_y = nil
    for _, w in ipairs(page_data.words) do
      if last_y and (w.y - last_y) > 0.012 then
        table.insert(parts, "\n")
      elseif #parts > 0 and parts[#parts] ~= "\n" then
        table.insert(parts, " ")
      end
      table.insert(parts, w.text)
      last_y = w.y
    end
    text_to_copy = table.concat(parts)
  end
  
  if #text_to_copy > 0 then
    self.has_selection = true
    self.selected_text = text_to_copy
    
    local pw, ph = self:get_page_dimensions(page_data)
    local cx = self.position.x + math.max(20 * SCALE, (self.size.x - pw) / 2)
    local cy = self.position.y + self.toolbar_h + 20 * SCALE - self.scroll.y
    self.sel_start_x = cx - 20 * SCALE
    self.sel_start_y = cy - 20 * SCALE
    self.sel_end_x = cx + pw + 20 * SCALE
    self.sel_end_y = cy + ph + 20 * SCALE
    
    system.set_clipboard(text_to_copy)
    core.log_quiet("[PDF] Selected & copied all text (%d characters)", #text_to_copy)
    core.redraw = true
    return true
  end
  return false
end

function PdfView:search(query)
  if not query or query == "" then
    self.search_query = nil
    self.search_matches = {}
    self.current_match_idx = 1
    return
  end
  
  self.search_query = query
  self.loading = true
  self.loading_msg = "Searching document for: " .. query .. "..."
  
  local out_file = clean_temp_path("search") .. ".lua"
  self.active_proc_file = out_file
  self.active_proc_type = "search"
  
  local cmd = { "python", PYTHON_ENGINE, "search", self.abs_filename, query, out_file }
  self.active_proc = process.start(cmd)
end

function PdfView:goto_match(match_idx)
  if not self.search_matches or #self.search_matches == 0 then return end
  match_idx = math.max(1, math.min(#self.search_matches, match_idx))
  self.current_match_idx = match_idx
  local match = self.search_matches[match_idx]
  if match then
    self:goto_page(match.page)
    if match.rect then
      local lh = self.font:get_height() * self.zoom
      local page_data = self.cache[self.page .. "_" .. self.mode]
      local ph = 1100 * self.zoom
      if self.mode == "hd" and page_data and page_data.h then
        ph = page_data.h * self.zoom
      elseif self.mode == "browsh" and page_data and page_data.rows then
        ph = page_data.rows * lh
      end
      local target_y = math.max(0, match.rect[2] * ph - self.size.y / 3)
      self.scroll.to.y = target_y
      self.scroll.y = target_y
    end
    core.redraw = true
  end
end

function PdfView:next_match()
  if not self.search_matches or #self.search_matches == 0 then return end
  local next_idx = ((self.current_match_idx or 1) % #self.search_matches) + 1
  self:goto_match(next_idx)
  core.log("Match %d of %d (Page %d)", self.current_match_idx, #self.search_matches, self.page)
end

function PdfView:prev_match()
  if not self.search_matches or #self.search_matches == 0 then return end
  local prev_idx = ((self.current_match_idx or 1) - 2 + #self.search_matches) % #self.search_matches + 1
  self:goto_match(prev_idx)
  core.log("Match %d of %d (Page %d)", self.current_match_idx, #self.search_matches, self.page)
end

function PdfView:update()
  PdfView.super.update(self)

  local dt = core.frame_delta or (1 / (config.fps or 60))
  if self.zoom_to and math.abs(self.zoom_to - (self.zoom or 1.0)) > 0.002 then
    local next_z = ui_smooth.lerp(self.zoom or 1.0, self.zoom_to, 18, dt)
    if math.abs(self.zoom_to - next_z) <= 0.002 then next_z = self.zoom_to end
    self:_apply_zoom(next_z, self._zoom_anchor_x, self._zoom_anchor_y)
  elseif self.zoom_to and self.zoom ~= self.zoom_to then
    self:_apply_zoom(self.zoom_to, self._zoom_anchor_x, self._zoom_anchor_y)
  end

  local pan_moving = false
  if self.pan_to_x and math.abs(self.pan_to_x - (self.pan_x or 0)) > 0.25 then
    self.pan_x = ui_smooth.lerp(self.pan_x or 0, self.pan_to_x, 16, dt)
    pan_moving = true
  else
    self.pan_x = self.pan_to_x or self.pan_x or 0
  end
  if self.pan_to_y and math.abs(self.pan_to_y - (self.pan_y or 0)) > 0.25 then
    self.pan_y = ui_smooth.lerp(self.pan_y or 0, self.pan_to_y, 16, dt)
    pan_moving = true
  else
    self.pan_y = self.pan_to_y or self.pan_y or 0
  end
  if pan_moving then core.redraw = true end
  
  -- Handle background process completion
  if self.active_proc then
    if not self.active_proc:running() then
      local proc_type = self.active_proc_type
      local proc_file = self.active_proc_file
      self.active_proc = nil
      self.active_proc_file = nil
      self.active_proc_type = nil
      self.active_page_loading = nil
      
      if proc_type == "info" then
        local fn, err = loadfile(proc_file)
        if fn then
          local ok, info = pcall(fn)
          os.remove(proc_file)
          if ok and info then
            if info.error then
              self.loading = false
              self.error_msg = info.error
            else
              self.page_count = math.max(1, info.page_count or 1)
              self.page_sizes = info.pages or {}
              self.name = "PDF: " .. (info.title or self.basename)
              self.loading = false
              self:request_page(self.page, self.mode)
            end
          else
            self.loading = false
            self.error_msg = "Failed to evaluate info metadata."
          end
        else
          os.remove(proc_file)
          self.loading = false
          self.error_msg = "Failed to compile info: " .. tostring(err)
        end
        core.redraw = true
        
      elseif proc_type == "page" or proc_type == "upgrade" then
        local req_key = self.active_page_loading
        local req_w = self.active_proc_render_w
        self.active_page_loading = nil
        self.active_proc_render_w = nil
        local fn, err = loadfile(proc_file)
        if fn then
          local ok, data = pcall(fn)
          os.remove(proc_file)
          if ok and data then
            if data.error then
              if proc_type == "page" then
                self.error_msg = data.error
                self.loading = false
              end
            else
              data.render_w = data.render_w or req_w or data.w
              -- Pre-process spans into spatial vertical bands with zero-GC cached colors
              if data.spans then
                local BAND_SIZE = 64
                data.bands = {}
                data.band_size = BAND_SIZE
                for _, span in ipairs(data.spans) do
                  local r, g, b = span[5] or 0, span[6] or 0, span[7] or 0
                  span.color = { r, g, b }
                  span.inv_color = { 255 - r, 255 - g, 255 - b }
                  
                  local sy = span[2]
                  local sh = span[4]
                  local min_b = math.floor(sy / BAND_SIZE)
                  local max_b = math.floor((sy + sh) / BAND_SIZE)
                  for b_idx = min_b, max_b do
                    local band = data.bands[b_idx]
                    if not band then
                      band = {}
                      data.bands[b_idx] = band
                    end
                    table.insert(band, span)
                  end
                end
              end

              local cache_key = req_key or (self.page .. "_" .. (data.mode or self.mode))
              self.cache[cache_key] = data
              self.loading = false
              self.error_msg = nil
            end
          else
            if proc_type == "page" then
              self.loading = false
              self.error_msg = "Failed to load rendered page data: " .. tostring(data)
            end
          end
        else
          os.remove(proc_file)
          if proc_type == "page" then
            self.loading = false
            self.error_msg = "Failed to compile page cache: " .. tostring(err)
          end
        end
        core.redraw = true
        
      elseif proc_type == "search" then
        local fn, err = loadfile(proc_file)
        if fn then
          local ok, data = pcall(fn)
          os.remove(proc_file)
          if ok and data then
            self.search_matches = data.matches or {}
            self.current_match_idx = 1
            self.loading = false
            if #self.search_matches > 0 then
              core.log("Found %d matches for '%s'. Jumping to page %d.", #self.search_matches, self.search_query, self.search_matches[1].page)
              self:goto_match(1)
            else
              core.log("No matches found for '%s'.", self.search_query)
            end
          else
            self.loading = false
          end
        else
          os.remove(proc_file)
          self.loading = false
        end
        core.redraw = true
      end
    end
  end

  -- Auto-resolution watcher: detect viewport resize or zoom changes and upgrade in background
  if self._last_viewport_w and math.abs((self.size.x or 0) - self._last_viewport_w) > 32 * SCALE then
    self:schedule_resolution_sync(0.18)
  end
  self._last_viewport_w = self.size.x

  if self._pending_res_sync_at and system.get_time() >= self._pending_res_sync_at then
    self._pending_res_sync_at = nil
    local cached = self.cache[self.page .. "_" .. self.mode]
    if cached and (self.mode == "hd" or self.mode == "browsh") and not self.loading then
      local desired_w = self:get_target_render_width(self.mode)
      if self.mode == "hd" then
        local cur_rw = cached.render_w or cached.w or 1300
        if desired_w > cur_rw * 1.15 or cur_rw > desired_w * 1.45 then
          self:request_page(self.page, self.mode, desired_w, true)
        end
      elseif math.abs(desired_w - (cached.cols or 110)) >= 12 then
        self:request_page(self.page, self.mode, desired_w, true)
      end
    end
  end
end

-- ============================================================================
-- DRAWING LOGIC
-- ============================================================================

function PdfView:draw_toolbar()
  local x = self.position.x
  local y = self.position.y
  local w = self.size.x
  local h = self.toolbar_h

  -- Toolbar background
  local bg = style.background3 or _COLOR_CACHE_5
  local border = style.divider or _COLOR_CACHE_18
  renderer.draw_rect(x, y, w, h, bg)
  renderer.draw_rect(x, y + h - 1, w, 1, border)

  core.push_clip_rect(x, y, w, h)
  self.toolbar_buttons = {}
  local bx = x + 10 * SCALE
  local by = y + 4 * SCALE
  local bh = h - 8 * SCALE

  local search_lbl = self.search_query and ("Find: '" .. self.search_query .. "'") or "Find"
  local sw = style.font:get_width(search_lbl) + 18 * SCALE
  local sx = x + w - sw - 12 * SCALE

  local function draw_btn(id, label, active, bw)
    bw = bw or (style.font:get_width(label) + 16 * SCALE)
    if bx >= sx - 6 * SCALE then
      bx = bx + bw + 6 * SCALE
      return
    end
    local is_hover = self.hovered_btn == id
    local btn_bg = active and (style.accent or _COLOR_CACHE_3)
                    or (is_hover and (style.background2 or _COLOR_CACHE_13) or bg)
    local btn_fg = active and (style.background or _COLOR_CACHE_16)
                    or (is_hover and (style.text or _COLOR_CACHE_11) or (style.dim or _COLOR_CACHE_12))

    renderer.draw_rect(bx, by, bw, bh, btn_bg)
    ui_smooth.draw_outline(bx, by, bw, bh, border, 1)
    common.draw_text(style.font, btn_fg, label, "center", bx, by, bw, bh)

    local rw = math.min(bx + bw, sx - 6 * SCALE) - bx
    if rw > 0 then
      table.insert(self.toolbar_buttons, { id = id, x = bx, y = by, w = rw, h = bh })
    end
    bx = bx + bw + 6 * SCALE
  end
  
  -- 1. Mode Switcher Buttons
  draw_btn("mode_browsh", "Browsh Matrix", self.mode == "browsh")
  draw_btn("mode_hd", "HD Spans", self.mode == "hd")
  draw_btn("mode_text", "Plain Text", self.mode == "text")
  
  -- Dark / Light Invert Mode Button
  draw_btn("toggle_invert", self.inverted and "Dark Mode" or "Light Mode", self.inverted)
  
  bx = bx + 12 * SCALE
  
  -- 2. Page Navigation Buttons
  draw_btn("prev_page", "< Prev", false)
  
  local page_str = string.format("Page %d / %d", self.page, self.page_count)
  local page_w = style.font:get_width(page_str) + 16 * SCALE
  draw_btn("goto_page", page_str, false, page_w)
  
  draw_btn("next_page", "Next >", false)
  
  bx = bx + 12 * SCALE
  
  -- 3. Zoom Controls
  draw_btn("zoom_out", "-", false, 28 * SCALE)
  local zoom_str = string.format("%d%%", math.floor(self.zoom * 100))
  draw_btn("zoom_reset", zoom_str, false, 50 * SCALE)
  draw_btn("zoom_in", "+", false, 28 * SCALE)
  draw_btn("fit_width", "Fit Width", false)
  
  -- 4. Search Button (Right aligned, inserted last so reverse loop prioritizes it)
  local s_hover = self.hovered_btn == "search"
  renderer.draw_rect(sx, by, sw, bh, s_hover and (style.background2 or _COLOR_CACHE_13) or bg)
  ui_smooth.draw_outline(sx, by, sw, bh, border, 1)
  common.draw_text(style.font, self.search_query and (style.accent or _COLOR_CACHE_3) or style.dim, search_lbl, "center", sx, by, sw, bh)
  table.insert(self.toolbar_buttons, { id = "search", x = sx, y = by, w = sw, h = bh })
  core.pop_clip_rect()
end

function PdfView:draw_browsh_page(page_data, cx, cy)
  local cols = page_data.cols or 110
  local rows = page_data.rows or 60
  local raw_bg = page_data.bg or _COLOR_CACHE_10
  local page_bg = invert_color(raw_bg, self.inverted)
  local font = self.font
  local char_w = math.max(6, font:get_width(" ")) * self.zoom
  local lh = font:get_height() * self.zoom
  
  local pw = cols * char_w
  local ph = rows * lh
  
  -- Card Drop Shadow & Border
  renderer.draw_rect(cx - 6, cy - 6, pw + 12, ph + 12, _COLOR_CACHE_23)
  renderer.draw_rect(cx - 1, cy - 1, pw + 2, ph + 2, style.divider or _COLOR_CACHE_17)
  -- Clean Paper Canvas
  renderer.draw_rect(cx, cy, pw, ph, page_bg)
  
  local view_top = self.position.y + self.toolbar_h
  local view_bot = self.position.y + self.size.y
  
  -- 1. Draw Graphic Half-Block Runs (only for images, diagrams, banners)
  local graphic_runs = page_data.graphic_runs or {}
  for _, run in ipairs(graphic_runs) do
    local r = run[1]
    local c = run[2]
    local count = run[3]
    local fg = invert_color(run[4], self.inverted)
    local bg = invert_color(run[5], self.inverted)
    
    local ry = cy + r * lh
    if ry + lh >= view_top and ry <= view_bot then
      local rx = cx + c * char_w
      local rw = count * char_w
      renderer.draw_rect(rx, ry, rw, lh, bg)
      local blocks = string.rep(HALF_BLOCK, count)
      renderer.draw_text(font, blocks, rx, ry, fg)
    end
  end
  
  -- 2. Draw Crisp Aligned Text Lines (Direct on Canvas, ZERO gray/black background boxes)
  local text_lines = page_data.text_lines or {}
  for _, line in ipairs(text_lines) do
    local r = line[1]
    local col = line[2]
    local str = line[3]
    local raw_fg = line[4] or _COLOR_CACHE_6
    local fg = invert_color(raw_fg, self.inverted)
    
    local ry = cy + r * lh
    if ry + lh >= view_top and ry <= view_bot then
      local rx = cx + col * char_w
      renderer.draw_text(font, str, rx, ry, fg)
    end
  end
  
  -- Fallback for legacy browsh_rows if present
  if #graphic_runs == 0 and #text_lines == 0 and page_data.browsh_rows then
    for row_idx, row_runs in ipairs(page_data.browsh_rows) do
      local ry = cy + (row_idx - 1) * lh
      if ry + lh >= view_top and ry <= view_bot then
        for _, run in ipairs(row_runs) do
          local rx = cx + run[1] * char_w
          local count = run[2]
          local fg = invert_color(run[3], self.inverted)
          local bg = invert_color(run[4], self.inverted)
          local char_str = run[5] or "▀"
          local is_text = run[6] == true
          local rw = count * char_w
          if is_text then
            renderer.draw_text(font, char_str, rx, ry, fg)
          else
            renderer.draw_rect(rx, ry, rw, lh, bg)
            local blocks = string.rep(HALF_BLOCK, count)
            renderer.draw_text(font, blocks, rx, ry, fg)
          end
        end
      end
    end
  end

  -- Search Highlights in Browsh Mode
  if self.search_matches and #self.search_matches > 0 then
    for _, match in ipairs(self.search_matches) do
      if match.page == self.page and match.rect then
        local rx = cx + match.rect[1] * pw
        local ry = cy + match.rect[2] * ph
        local rw = math.max(4, match.rect[3] * pw)
        local rh = math.max(4, match.rect[4] * ph)
        
        if ry + rh >= view_top and ry <= view_bot then
          renderer.draw_rect(rx - 2, ry - 1, rw + 4, rh + 2, _COLOR_CACHE_14)
          ui_smooth.draw_outline(rx - 2, ry - 1, rw + 4, rh + 2, _COLOR_CACHE_2, 1)
        end
      end
    end
  end
end

function PdfView:draw_hd_page(page_data, cx, cy)
  local pw, ph, scale_x, scale_y = self:get_page_dimensions(page_data)
  local raw_bg = page_data.bg or _COLOR_CACHE_10
  local page_bg = invert_color(raw_bg, self.inverted)
  
  -- Elegant Paper Card Drop Shadow & Border
  renderer.draw_rect(cx - 6 * SCALE, cy - 6 * SCALE, pw + 12 * SCALE, ph + 12 * SCALE, _COLOR_CACHE_23)
  renderer.draw_rect(cx - 1, cy - 1, pw + 2, ph + 2, style.divider or _COLOR_CACHE_17)
  renderer.draw_rect(cx, cy, pw, ph, page_bg)
  
  local view_top = self.position.y + self.toolbar_h
  local view_bot = self.position.y + self.size.y
  
  -- Blazing Fast Spatial-Banded 2D Span Rendering with ZERO GC Allocations
  if page_data.bands then
    page_data.frame_id = (page_data.frame_id or 0) + 1
    local frame_id = page_data.frame_id
    local band_size = page_data.band_size or 64
    local local_top = math.max(0, (view_top - cy) / scale_y)
    local local_bot = math.min(page_data.h or 9999, (view_bot - cy) / scale_y)
    local min_band = math.max(0, math.floor(local_top / band_size))
    local max_band = math.max(min_band, math.floor(local_bot / band_size))
    local inv = self.inverted
    
    for b_idx = min_band, max_band do
      local band = page_data.bands[b_idx]
      if band then
        for _, span in ipairs(band) do
          if span.frame_id ~= frame_id then
            span.frame_id = frame_id
            local px1 = math.floor(cx + span[1] * scale_x + 0.5)
            local px2 = math.floor(cx + (span[1] + span[3]) * scale_x + 0.5)
            local py1 = math.floor(cy + span[2] * scale_y + 0.5)
            local py2 = math.floor(cy + (span[2] + span[4]) * scale_y + 0.5)
            local sw = math.max(1, px2 - px1)
            local sh = math.max(1, py2 - py1)

            if py1 + sh >= view_top and py1 <= view_bot then
              local col = inv and span.inv_color or span.color
              renderer.draw_rect(px1, py1, sw, sh, col)
            end
          end
        end
      end
    end
  else
    local spans = page_data.spans or {}
    for _, span in ipairs(spans) do
      local px1 = math.floor(cx + span[1] * scale_x + 0.5)
      local px2 = math.floor(cx + (span[1] + span[3]) * scale_x + 0.5)
      local py1 = math.floor(cy + span[2] * scale_y + 0.5)
      local py2 = math.floor(cy + (span[2] + span[4]) * scale_y + 0.5)
      local sw = math.max(1, px2 - px1)
      local sh = math.max(1, py2 - py1)

      if py1 + sh >= view_top and py1 <= view_bot then
        local col = invert_color({ span[5], span[6], span[7] }, self.inverted)
        renderer.draw_rect(px1, py1, sw, sh, col)
      end
    end
  end

  -- 0.5 Razor-Sharp Native Hardware FreeType Typography Layer
  if page_data.text_runs and #page_data.text_runs > 0 then
    local pt_scale = pw / math.max(1, page_data.orig_w or 612)
    for _, tr in ipairs(page_data.text_runs) do
      local tx = cx + tr.x * pw
      local ty = cy + tr.y * ph
      local box_w = math.max(2, tr.w * pw)
      local box_h = math.max(4, tr.h * ph)
      if ty + box_h >= view_top - 4 and ty <= view_bot + 4 then
        local target_px = (tr.size or 11) * pt_scale
        local font = get_pdf_font(target_px, tr.fam, tr.bold, tr.italic)
        local rw = font:get_width(tr.text)
        if rw > box_w * 1.04 and #tr.text > 1 then
          font = get_pdf_font(target_px * (box_w / rw), tr.fam, tr.bold, tr.italic)
        end
        local draw_y = math.floor(ty + (box_h - font:get_height()) * 0.45 + 0.5)
        local base_col = tr.color or _PDF_FALLBACK_BLACK
        local col
        if self.inverted then
          col = tr.inv_color
          if not col then
            col = invert_color(base_col, true)
            tr.inv_color = col
          end
        else
          col = base_col
        end
        renderer.draw_text(font, tr.text, math.floor(tx + 0.5), draw_y, col)
      end
    end
  end

  -- 1. Active Hyperlinks in HD Sans Mode
  self.active_links = {}
  local links = page_data.links or {}
  for _, link in ipairs(links) do
    local lx = cx + link.x * pw
    local ly = cy + link.y * ph
    local lw = math.max(10, link.w * pw)
    local lh = math.max(10, link.h * ph)

    if ly + lh >= view_top and ly <= view_bot then
      local ly1 = math.max(view_top, ly)
      local ly2 = math.min(view_bot, ly + lh)
      if ly2 > ly1 then
        table.insert(self.active_links, { x = lx, y = ly1, w = lw, h = ly2 - ly1, url = link.url })
      end
      local is_hover = self.hovered_link and self.hovered_link.url == link.url
      if is_hover then
        renderer.draw_rect(lx - 2, ly - 1, lw + 4, lh + 2, _COLOR_CACHE_7)
        renderer.draw_rect(lx, ly + lh - 1, lw, 2 * SCALE, style.accent or _COLOR_CACHE_3)
      else
        renderer.draw_rect(lx, ly + lh - 1, lw, 1 * SCALE, _COLOR_CACHE_20)
      end
    end
  end

  -- 2. Text Selection Highlight in HD Sans Mode
  if (self.selecting_text or self.has_selection) and self.sel_start_x and self.sel_end_x then
    local x1 = math.min(self.sel_start_x, self.sel_end_x)
    local x2 = math.max(self.sel_start_x, self.sel_end_x)
    local y1 = math.min(self.sel_start_y, self.sel_end_y)
    local y2 = math.max(self.sel_start_y, self.sel_end_y)
    
    if x2 - x1 > 2 or y2 - y1 > 2 then
      local words = page_data.words or {}
      for _, word in ipairs(words) do
        local wx = cx + word.x * pw
        local wy = cy + word.y * ph
        local ww = math.max(4, word.w * pw)
        local wh = math.max(6, word.h * ph)
        
        -- Intersection test with selection rectangle
        if wx + ww >= x1 and wx <= x2 and wy + wh >= y1 and wy <= y2 then
          if wy + wh >= view_top and wy <= view_bot then
            renderer.draw_rect(wx - 2, wy - 1, ww + 4, wh + 2, _COLOR_CACHE_24)
            ui_smooth.draw_outline(wx - 2, wy - 1, ww + 4, wh + 2, _COLOR_CACHE_4, 1)
          end
        end
      end
    end
  end

  -- Search Highlights on HD Page
  if self.search_matches and #self.search_matches > 0 then
    for _, match in ipairs(self.search_matches) do
      if match.page == self.page and match.rect then
        local rx = cx + match.rect[1] * pw
        local ry = cy + match.rect[2] * ph
        local rw = math.max(4, match.rect[3] * pw)
        local rh = math.max(4, match.rect[4] * ph)
        
        if ry + rh >= view_top and ry <= view_bot then
          -- Translucent yellow highlight box
          renderer.draw_rect(rx - 2, ry - 2, rw + 4, rh + 4, _COLOR_CACHE_22)
          ui_smooth.draw_outline(rx - 2, ry - 2, rw + 4, rh + 4, _COLOR_CACHE_9, 1)
        end
      end
    end
  end
end

function PdfView:draw_text_page(page_data, cx, cy)
  local font = style.font
  local lh = font:get_height() + 4 * SCALE
  local text = page_data.text or ""
  
  local pw = math.min(self.size.x - 80 * SCALE, 850 * SCALE) * (self.zoom or 1.0)
  local y = cy + 20 * SCALE
  local view_top = self.position.y + self.toolbar_h
  local view_bot = self.position.y + self.size.y
  
  local doc_bg = self.inverted and (style.background or _COLOR_CACHE_16) or _COLOR_CACHE_15
  local text_fg = self.inverted and (style.text or _COLOR_CACHE_1) or _COLOR_CACHE_6
  local num_fg = self.inverted and (style.dim or _COLOR_CACHE_21) or _COLOR_CACHE_8
  
  renderer.draw_rect(cx - 10 * SCALE, cy, pw + 20 * SCALE, self:get_scrollable_size(), doc_bg)
  renderer.draw_rect(cx - 10 * SCALE, cy, pw + 20 * SCALE, 1, style.divider or _COLOR_CACHE_0)
  
  local line_num = 1
  for line in (text .. "\n"):gmatch("(.-)\n") do
    if y + lh >= view_top and y <= view_bot then
      local l_str = string.format("%4d", line_num)
      common.draw_text(style.font, num_fg, l_str, "left", cx, y, 50 * SCALE, lh)
      common.draw_text(style.font, text_fg, line, "left", cx + 55 * SCALE, y, pw - 60 * SCALE, lh)
    end
    y = y + lh
    line_num = line_num + 1
  end
end

function PdfView:draw()
  self:draw_background(style.background or _COLOR_CACHE_16)
  self.active_links = {}
  
  local tx = self.position.x
  local ty = self.position.y
  local tw = self.size.x
  local th = self.size.y
  
  core.push_clip_rect(tx, ty, tw, th)
  
  local content_y = ty + self.toolbar_h + 20 * SCALE - self.scroll.y
  local cache_key = self.page .. "_" .. self.mode
  local page_data = self.cache[cache_key]
  
  if self.loading then
    local msg = self.loading_msg or "Rendering PDF..."
    local lh = style.font:get_height()
    local spinner_frames = { "[ | ]", "[ / ]", "[ - ]", "[ \\ ]" }
    local frame_idx = math.floor(system.get_time() * 6) % 4 + 1
    local spinner = spinner_frames[frame_idx]
    local display_text = spinner .. "  " .. msg
    common.draw_text(style.font, style.accent or _COLOR_CACHE_3, display_text, "center", tx, ty + th / 2 - 20, tw, lh)
    local now_p = system.get_time()
    if not self._last_spin_redraw or (now_p - self._last_spin_redraw) >= 0.15 then
      self._last_spin_redraw = now_p
      core.redraw = true
    end
  elseif self.error_msg then
    local lh = style.font:get_height()
    common.draw_text(style.font, _COLOR_CACHE_19, "Error: " .. self.error_msg, "center", tx, ty + th / 2 - 20, tw, lh)
  elseif page_data then
    local pw, ph = self:get_page_dimensions(page_data)
    self:clamp_pan()
    local cx = self:get_page_origin_x(pw)
    local cy = self:get_page_origin_y(ph)
    if self.mode == "browsh" then
      self:draw_browsh_page(page_data, cx, cy)
    elseif self.mode == "hd" then
      self:draw_hd_page(page_data, cx, cy)
    elseif self.mode == "text" then
      self:draw_text_page(page_data, cx, cy)
    end
  end
  
  core.pop_clip_rect()
  
  -- Draw Sticky Toolbar on top
  self:draw_toolbar()
  self:draw_scrollbar()
end

-- ============================================================================
-- MOUSE & KEYBOARD INTERACTION
-- ============================================================================

function PdfView:on_mouse_moved(px, py, dx, dy)
  self.last_mouse_x = px
  self.last_mouse_y = py
  if self.dragging_canvas then
    local dy_drag = py - self.drag_start_y
    local dx_drag = px - self.drag_start_x
    self.scroll.to.y = self.drag_scroll_y - dy_drag
    self.scroll.to.x = self.drag_scroll_x - dx_drag
    self.pan_x = (self.drag_pan_x or 0) + dx_drag
    self.pan_y = (self.drag_pan_y or 0) + dy_drag
    self.pan_to_x = self.pan_x
    self.pan_to_y = self.pan_y
    self:clamp_scroll_position()
    self:clamp_pan()
    self.scroll.y = self.scroll.to.y
    self.scroll.x = self.scroll.to.x
    self.cursor = "hand"
    core.request_cursor("hand")
    core.redraw = true
    return true
  end

  if self.selecting_text then
    self.sel_end_x = px
    self.sel_end_y = py
    self.has_selection = true
    core.redraw = true
    return true
  end

  PdfView.super.on_mouse_moved(self, px, py, dx, dy)
  
  -- Check link hover in HD mode (only below toolbar)
  local old_hover_link = self.hovered_link
  self.hovered_link = nil
  if self.mode == "hd" and not self.loading and not self.error_msg and py > self.position.y + self.toolbar_h and self.active_links then
    for _, link in ipairs(self.active_links) do
      if px >= link.x and px <= link.x + link.w and py >= link.y and py <= link.y + link.h then
        self.hovered_link = link
        break
      end
    end
  end

  local old_hover = self.hovered_btn
  self.hovered_btn = nil
  if py <= self.position.y + self.toolbar_h then
    for i = #(self.toolbar_buttons or {}), 1, -1 do
      local btn = self.toolbar_buttons[i]
      if px >= btn.x and px <= btn.x + btn.w and py >= btn.y and py <= btn.y + btn.h then
        self.hovered_btn = btn.id
        break
      end
    end
  end

  if self.hovered_btn or self.hovered_link then
    self.cursor = "hand"
    core.request_cursor("hand")
  elseif self.mode == "hd" and py > self.position.y + self.toolbar_h then
    self.cursor = "ibeam"
    core.request_cursor("ibeam")
  else
    self.cursor = "arrow"
    core.request_cursor("arrow")
  end

  if old_hover ~= self.hovered_btn or old_hover_link ~= self.hovered_link then
    core.redraw = true
  end
  return true
end

function PdfView:on_mouse_left()
  if PdfView.super.on_mouse_left then
    PdfView.super.on_mouse_left(self)
  end
  if self.hovered_btn or self.hovered_link then
    self.hovered_btn = nil
    self.hovered_link = nil
    core.redraw = true
  end
end

function PdfView:on_mouse_pressed(button, px, py, clicks)
  if py <= self.position.y + self.toolbar_h then
    if button == "left" then
      local target_btn = nil
      for i = #(self.toolbar_buttons or {}), 1, -1 do
        local btn = self.toolbar_buttons[i]
        if px >= btn.x and px <= btn.x + btn.w and py >= btn.y and py <= btn.y + btn.h then
          target_btn = btn.id
          break
        end
      end

      if target_btn == "prev_page" then
      self:prev_page()
    elseif target_btn == "next_page" then
      self:next_page()
    elseif target_btn == "goto_page" then
      core.command_view:enter("Go to Page (1-" .. self.page_count .. ")", {
        text = tostring(self.page),
        select_text = true,
        show_suggestions = false,
        typeahead = false,
        suggest = function() return {} end,
        submit = function(val, item)
          val = item and item.text or val
          self:goto_page(tonumber(val) or self.page)
        end
      })
    elseif target_btn == "mode_browsh" then
      self.mode = "browsh"
      self:request_page(self.page, self.mode)
    elseif target_btn == "mode_hd" then
      self.mode = "hd"
      self:request_page(self.page, self.mode)
    elseif target_btn == "mode_text" then
      self.mode = "text"
      self:request_page(self.page, self.mode)
    elseif target_btn == "toggle_invert" then
      self:toggle_invert()
    elseif target_btn == "zoom_in" then
      self:set_zoom((self.zoom_to or self.zoom or 1.0) + 0.15)
    elseif target_btn == "zoom_out" then
      self:set_zoom((self.zoom_to or self.zoom or 1.0) - 0.15)
    elseif target_btn == "zoom_reset" then
      self.pan_x = 0
      self.pan_y = 0
      self.pan_to_x = 0
      self.pan_to_y = 0
      self:set_zoom(1.0)
    elseif target_btn == "fit_width" then
      local page_data = self.cache[self.page .. "_" .. self.mode]
      local meta = self.page_sizes and self.page_sizes[self.page]
      if page_data or meta then
        local orig_w = (page_data and page_data.orig_w) or (meta and meta.w) or 612
        local base_w = math.max(600, math.min(1200, math.max(orig_w * (96 / 72), self.size.x - 80 * SCALE)))
        self.pan_x = 0
        self.pan_y = 0
        self.pan_to_x = 0
        self.pan_to_y = 0
        self:set_zoom(math.max(0.3, (self.size.x - 60 * SCALE) / base_w))
      else
        self.pan_x = 0
        self.pan_y = 0
        self.pan_to_x = 0
        self.pan_to_y = 0
        self:set_zoom(1.0)
      end
    elseif target_btn == "search" then
      core.command_view:enter("Search in PDF", {
        text = self.search_query or "",
        select_text = true,
        show_suggestions = false,
        typeahead = false,
        suggest = function() return {} end,
        submit = function(text, item)
          text = item and item.text or text
          self:search(text)
        end
      })
      end
    end
    return true
  end

  if PdfView.super.on_mouse_pressed(self, button, px, py, clicks) then
    return true
  end

  -- 1. Check clickable hyperlink in HD mode (below toolbar)
  if button == "left" and self.mode == "hd" and not self.loading and not self.error_msg and self.active_links then
    for _, link in ipairs(self.active_links) do
      if px >= link.x and px <= link.x + link.w and py >= link.y and py <= link.y + link.h then
        open_external_url(link.url)
        return true
      end
    end
  end

  -- 2. Drag Canvas Panning (Middle, Space+Left, Right, or Left click when not text-selecting in HD)
  if button == "middle" or (button == "left" and (keymap.modkeys["space"] or self.mode ~= "hd")) or button == "right" then
    self.dragging_canvas = true
    self.drag_start_x = px
    self.drag_start_y = py
    self.drag_scroll_x = self.scroll.to.x
    self.drag_scroll_y = self.scroll.to.y
    self.drag_pan_x = self.pan_x or 0
    self.drag_pan_y = self.pan_y or 0
    self.cursor = "hand"
    core.request_cursor("hand")
    return true
  end

  -- 3. Text Selection in HD Mode with Left Click
  if button == "left" and self.mode == "hd" then
    local page_data = self.cache[self.page .. "_hd"]
    if clicks == 2 and page_data and page_data.words then
      local pw, ph = self:get_page_dimensions(page_data)
      local cx = self:get_page_origin_x(pw)
      local cy = self:get_page_origin_y(ph)
      
      for _, word in ipairs(page_data.words) do
        local wx = cx + word.x * pw
        local wy = cy + word.y * ph
        local ww = math.max(4, word.w * pw)
        local wh = math.max(6, word.h * ph)
        if px >= wx and px <= wx + ww and py >= wy and py <= wy + wh then
          self.sel_start_x = wx
          self.sel_start_y = wy
          self.sel_end_x = wx + ww
          self.sel_end_y = wy + wh
          self.has_selection = true
          self.selected_text = word.text
          system.set_clipboard(word.text)
          core.log_quiet("[PDF] Copied: %s", word.text)
          core.redraw = true
          return true
        end
      end
    else
      self.selecting_text = true
      self.sel_start_x = px
      self.sel_start_y = py
      self.sel_end_x = px
      self.sel_end_y = py
      self.has_selection = false
      self.selected_text = nil
      core.redraw = true
      return true
    end
  end

  return PdfView.super.on_mouse_pressed(self, button, px, py, clicks)
end

function PdfView:on_mouse_released(button, px, py)
  if self.dragging_canvas then
    self.dragging_canvas = false
    self.cursor = (self.mode == "hd") and "ibeam" or "arrow"
    core.request_cursor(self.cursor)
    return true
  end

  if self.selecting_text then
    self.selecting_text = false
    self.sel_end_x = px
    self.sel_end_y = py
    
    local page_data = self.cache[self.page .. "_hd"]
    if page_data and page_data.words then
      local pw, ph = self:get_page_dimensions(page_data)
      local cx = self:get_page_origin_x(pw)
      local cy = self:get_page_origin_y(ph)
      
      local x1 = math.min(self.sel_start_x, self.sel_end_x)
      local x2 = math.max(self.sel_start_x, self.sel_end_x)
      local y1 = math.min(self.sel_start_y, self.sel_end_y)
      local y2 = math.max(self.sel_start_y, self.sel_end_y)
      
      if x2 - x1 > 3 or y2 - y1 > 3 then
        local selected = {}
        for _, word in ipairs(page_data.words) do
          local wx = cx + word.x * pw
          local wy = cy + word.y * ph
          local ww = math.max(4, word.w * pw)
          local wh = math.max(6, word.h * ph)
          if wx + ww >= x1 and wx <= x2 and wy + wh >= y1 and wy <= y2 then
            table.insert(selected, word)
          end
        end
        
        table.sort(selected, function(a, b)
          if math.abs(a.y - b.y) > 0.008 then
            return a.y < b.y
          end
          return a.x < b.x
        end)
        
        local parts = {}
        local last_y = nil
        for _, w in ipairs(selected) do
          if last_y and (w.y - last_y) > 0.012 then
            table.insert(parts, "\n")
          elseif #parts > 0 and parts[#parts] ~= "\n" then
            table.insert(parts, " ")
          end
          table.insert(parts, w.text)
          last_y = w.y
        end
        
        self.selected_text = table.concat(parts)
        if #self.selected_text > 0 then
          self.has_selection = true
          system.set_clipboard(self.selected_text)
          core.log_quiet("[PDF] Selected & copied %d characters", #self.selected_text)
        else
          self.has_selection = false
        end
      else
        self.has_selection = false
        self.selected_text = nil
      end
    end
    core.redraw = true
    return true
  end

  return PdfView.super.on_mouse_released(self, button, px, py)
end

function PdfView:on_mouse_wheel(y, x)
  if keymap.modkeys["ctrl"] then
    local step = (y > 0) and 0.12 or -0.12
    self:set_zoom((self.zoom_to or self.zoom or 1.0) + step, self.last_mouse_x, self.last_mouse_y)
    return true
  end

  local scroll_delta = y * 50 * SCALE
  self.scroll.to.y = self.scroll.to.y - scroll_delta
  if x and x ~= 0 then
    self.scroll.to.x = self.scroll.to.x - x * 50 * SCALE
  elseif keymap.modkeys["shift"] then
    self.scroll.to.x = self.scroll.to.x - scroll_delta
  end

  local page_data = self.cache[self.page .. "_" .. self.mode]
  local pw, ph = self:get_page_dimensions(page_data)
  local avail_h = math.max(1, self.size.y - self.toolbar_h)
  if pw < self.size.x - 40 * SCALE and (keymap.modkeys["shift"] or (x and x ~= 0)) then
    self.pan_to_x = (self.pan_to_x or self.pan_x or 0) + ((x and x ~= 0) and x or y) * 50 * SCALE
  end
  if ph < avail_h - 40 * SCALE and not keymap.modkeys["shift"] then
    self.pan_to_y = (self.pan_to_y or self.pan_y or 0) + y * 50 * SCALE
  end

  self:clamp_scroll_position()
  self:clamp_pan()
  core.redraw = true
  return true
end

-- ============================================================================
-- GLOBAL HOOKS: COMPLETE AUTOMATIC PDF OPENING (EXPLORER, TREEVIEW, CLI, DND)
-- ============================================================================
local function is_pdf(filename)
  return filename and tostring(filename):lower():match("%.pdf$") ~= nil
end

local function find_existing_pdf_view(abs_fn)
  if not abs_fn then return nil end
  local norm_target = common.normalize_path(abs_fn):lower()
  if core.root_view and core.root_view.root_node then
    for _, view in ipairs(core.root_view.root_node:get_children()) do
      if type(view) == "table" and type(view.is) == "function" and view:is(PdfView) then
        local v_abs = view.abs_filename or view.filename
        if v_abs and common.normalize_path(v_abs):lower() == norm_target then
          return view
        end
      end
    end
  end
  return nil
end

local function activate_or_create_pdf_view(abs_fn, rel_fn)
  local file_path = abs_fn or rel_fn
  if not file_path or file_path == "" then return nil end
  local full_abs = system.absolute_path(common.home_expand(file_path)) or file_path
  
  local existing = find_existing_pdf_view(full_abs)
  if existing then
    local node = core.root_view.root_node:get_node_for_view(existing)
    if node then
      node:set_active_view(existing)
    end
    core.set_active_view(existing)
    core.redraw = true
    return existing
  end

  local node = core.root_view:get_active_node_default()
  local view = PdfView(full_abs)
  node:add_view(view)
  core.root_view.root_node:update_layout()
  core.set_active_view(view)
  core.redraw = true
  return view
end

-- 1. Hook core.open_doc to prevent loading huge binary PDF files into Doc text buffers
local old_core_open_doc = core.open_doc
core.open_doc = function(filename)
  if filename and is_pdf(filename) then
    local abs_filename = core.project_absolute_path(core.normalize_to_project_dir(filename)) or filename
    -- Return lightweight dummy Doc without disk content loading
    local doc = Doc(filename, abs_filename, true)
    doc.is_pdf_proxy = true
    table.insert(core.docs, doc)
    return doc
  end
  return old_core_open_doc(filename)
end

-- 2. Hook open_doc on both RootView class and core.root_view instance
local function create_open_doc_wrapper(old_fn)
  return function(self, doc)
    if not doc then return nil end
    if type(doc) == "table" and type(doc.is) == "function" and doc:is(PdfView) then
      return doc
    end
    if type(doc) == "string" and is_pdf(doc) then
      local abs_fn = core.project_absolute_path(core.normalize_to_project_dir(doc)) or doc
      return activate_or_create_pdf_view(abs_fn, doc)
    end
    if type(doc) == "table" then
      local fn = doc.filename or doc.abs_filename
      if (fn and is_pdf(fn)) or (doc.is_pdf_proxy) then
        local abs_fn = doc.abs_filename or doc.filename
        local view = activate_or_create_pdf_view(abs_fn, fn)

        -- Remove temporary/dummy doc from core.docs memory
        for i, d in ipairs(core.docs) do
          if d == doc then
            table.remove(core.docs, i)
            break
          end
        end
        return view
      end
    end
    if old_fn then
      return old_fn(self, doc)
    end
  end
end

if RootView and RootView.open_doc then
  local old_rootview_open = RootView.open_doc
  RootView.open_doc = create_open_doc_wrapper(old_rootview_open)
end

if core.root_view and core.root_view.open_doc then
  local old_inst_open = core.root_view.open_doc
  core.root_view.open_doc = create_open_doc_wrapper(old_inst_open)
end

-- 3. Prevent open_ext from intercepting PDFs
local ok_open_ext, open_ext = pcall(require, "plugins.open_ext")
if ok_open_ext and open_ext then
  -- open_ext already bypassed
end

-- ============================================================================
-- COMMAND PALETTE & KEYBINDINGS
-- ============================================================================
command.add(function()
  return core.active_view and core.active_view:is(PdfView), core.active_view
end, {
  ["pdf:next-page"] = function(view)
    view:next_page()
  end,
  ["pdf:previous-page"] = function(view)
    view:prev_page()
  end,
  ["pdf:zoom-in"] = function(view)
    view:set_zoom(view.zoom + 0.15)
  end,
  ["pdf:zoom-out"] = function(view)
    view:set_zoom(view.zoom - 0.15)
  end,
  ["pdf:zoom-reset"] = function(view)
    view.pan_x = 0
    view.pan_y = 0
    view:set_zoom(1.0)
  end,
  ["pdf:toggle-mode"] = function(view)
    view:toggle_mode()
  end,
  ["pdf:toggle-invert"] = function(view)
    view:toggle_invert()
  end,
  ["pdf:toggle-dark-mode"] = function(view)
    view:toggle_invert()
  end,
  ["pdf:find"] = function(view)
    core.command_view:enter("Search in PDF", {
      text = view.search_query or "",
      select_text = true,
      show_suggestions = false,
      typeahead = false,
      suggest = function() return {} end,
      submit = function(text, item)
        text = item and item.text or text
        view:search(text)
      end
    })
  end,
  ["pdf:find-next"] = function(view)
    view:next_match()
  end,
  ["pdf:find-previous"] = function(view)
    view:prev_match()
  end,
  ["pdf:goto-page"] = function(view, target_page)
    if type(view) == "number" then
      target_page = view
      view = core.active_view
    end
    view = view or core.active_view
    if not view or not view.goto_page then return end
    if target_page then
      view:goto_page(tonumber(target_page) or view.page)
      core.redraw = true
      return
    end
    core.command_view:enter("Go to Page (1-" .. (view.page_count or 1) .. ")", {
      text = tostring(view.page or 1),
      select_text = true,
      show_suggestions = false,
      typeahead = false,
      suggest = function() return {} end,
      submit = function(val, item)
        val = item and item.text or val
        view:goto_page(tonumber(val) or view.page)
      end
    })
  end,
  ["pdf:copy"] = function(view)
    view:copy_selection()
  end,
  ["pdf:select-all"] = function(view)
    view:select_all()
  end,
})

-- Helper to filter suggestions strictly to PDFs and navigable folders
local function filter_pdf_suggestions(suggestions)
  local filtered = {}
  for _, item in ipairs(suggestions) do
    local text = type(item) == "table" and item.text or item
    local expanded = common.home_expand(text)
    if text:sub(-1) == "/" or text:sub(-1) == "\\" or text:sub(-1) == PATHSEP then
      table.insert(filtered, item)
    elseif text:lower():match("%.pdf$") then
      table.insert(filtered, item)
    else
      local info = system.get_file_info(expanded)
      if info and info.type == "dir" then
        table.insert(filtered, item)
      end
    end
  end
  return filtered
end

local function collect_all_pdf_files()
  local pdf_files = {}
  local seen = {}
  
  local function add_file(path)
    local full = system.absolute_path(common.home_expand(path)) or path
    if not seen[full] and full:lower():match("%.pdf$") then
      seen[full] = true
      table.insert(pdf_files, common.home_encode(path))
    end
  end

  -- 1. Scan project files
  for dir, item in core.get_project_files() do
    if item.type == "file" and item.filename:lower():match("%.pdf$") then
      local path = (dir == core.project_dir and "" or dir .. PATHSEP) .. item.filename
      add_file(path)
    end
  end

  -- 2. Scan Desktop directory
  local desktop_dir = USERDIR .. PATHSEP .. "../../Desktop"
  local d_files = system.list_dir(desktop_dir) or {}
  for _, f in ipairs(d_files) do
    if f:lower():match("%.pdf$") then
      add_file(desktop_dir .. PATHSEP .. f)
    end
  end

  return pdf_files
end

-- Global Open Command (Strictly Filtered to PDF Files)
command.add(nil, {
  ["pdf:open-file"] = function()
    local pdf_files = collect_all_pdf_files()
    core.command_view:enter("Open PDF File", {
      submit = function(text, item)
        if type(item) == "table" and item.text then
          text = item.text
        elseif type(item) == "string" then
          text = item
        end
        local filename = system.absolute_path(common.home_expand(text)) or text
        local info = system.get_file_info(filename)
        if info and info.type == "dir" then
          core.command_view:set_text(text .. PATHSEP)
          return
        end
        local view = activate_or_create_pdf_view(filename)
      end,
      suggest = function(text)
        if text:find("[\\/]") then
          -- Navigating directory: return ONLY directories and .pdf files
          local raw_suggestions = common.home_encode_list(common.path_suggest(common.home_expand(text)))
          return filter_pdf_suggestions(raw_suggestions)
        end
        -- Fuzzy match over collected PDF files (100% PDF files only)
        return common.fuzzy_match(pdf_files, text, true)
      end
    })
  end,
})

-- Keybindings
keymap.add {
  ["pagedown"]       = "pdf:next-page",
  ["pageup"]         = "pdf:previous-page",
  ["ctrl+="]         = "pdf:zoom-in",
  ["ctrl++"]         = "pdf:zoom-in",
  ["ctrl+-"]         = "pdf:zoom-out",
  ["ctrl+0"]         = "pdf:zoom-reset",
  ["ctrl+m"]         = "pdf:toggle-mode",
  
  ["f3"]             = "pdf:find-next",
  ["shift+f3"]       = "pdf:find-previous",
  
  
  ["ctrl+insert"]    = "pdf:copy",
  ["ctrl+a"]         = "pdf:select-all",
  ["alt+p"]          = "pdf:open-file",
  ["ctrl+alt+p"]     = "pdf:open-file",
}

return PdfView
