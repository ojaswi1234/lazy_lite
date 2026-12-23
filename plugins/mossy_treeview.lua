
-- [AUTO-GENERATED CACHED COLORS FOR GC OPTIMIZATION]
local _COLOR_CACHE_0 = { 100, 220, 100, 255 }
local _COLOR_CACHE_1 = {255, 255, 255, 180}
local _COLOR_CACHE_2 = { 220, 180, 80, 255 }
local _COLOR_CACHE_3 = { 220, 100, 100, 255 }
-- mod-version:3
-- Mossy green styled tree view with Nerd Font file icons

local core     = require "core"
local system = require "system"
local config   = require "core.config"
local style    = require "core.style"
local command  = require "core.command"
local keymap   = require "core.keymap"
local common   = require "core.common"
local icons    = nil
if config.plugins.mossy_icons ~= false then
  local ok_ic, ic_mod = pcall(require, "plugins.mossy_icons")
  if ok_ic then icons = ic_mod end
end
local ui_s     = require "libraries.ui_smooth"
if config.plugins.treeview == false then return end
local TreeView = require "plugins.treeview"
local TreeViewClass = getmetatable(TreeView)

local _CONFLICT_COLOR = { 255, 110, 90, 255 }
local _DRAG_BG_COLOR  = { 35, 42, 40, 235 }
local _ICON_CACHE     = {}
local _ICON_CACHE_N   = 0
local _TRUNC_CACHE    = {}
local _TRUNC_CACHE_N  = 0
local _TRUNC_FONT_REF = nil
local _DIM_DOT_COL    = { 150, 150, 150, 130 }
local _tv_instance    = nil
local HDR_H_BASE      = 28

local function utf8_prefixes(str)
  local cuts = { 0 }
  local i, len = 1, #str
  while i <= len do
    local b = string.byte(str, i)
    local step = (b < 0x80 and 1) or (b < 0xE0 and 2) or (b < 0xF0 and 3) or 4
    i = math.min(len + 1, i + step)
    cuts[#cuts + 1] = i - 1
  end
  return cuts
end

local function fit_prefix_len(font, str, budget_w)
  if budget_w <= 0 or str == "" then return 0 end
  local cuts = utf8_prefixes(str)
  local lo, hi, best = 1, #cuts, 1
  while lo <= hi do
    local mid = math.floor((lo + hi) / 2)
    local sub = str:sub(1, cuts[mid])
    if font:get_width(sub) <= budget_w then
      best = mid
      lo = mid + 1
    else
      hi = mid - 1
    end
  end
  return cuts[best]
end

local function split_filename_for_width(font, name, is_dir, max_w)
  if not name or name == "" or max_w <= 0 then
    return name or "", nil, nil
  end
  if font:get_width(name) <= max_w then
    return name, nil, nil
  end
  if _TRUNC_FONT_REF ~= font then
    _TRUNC_FONT_REF = font
    _TRUNC_CACHE = {}
    _TRUNC_CACHE_N = 0
  end
  local bucket = math.floor(max_w)
  local ckey = (is_dir and "D:" or "F:") .. bucket .. ":" .. name
  local hit = _TRUNC_CACHE[ckey]
  if hit then
    return hit[1], hit[2], hit[3]
  end

  local dots = "..."
  local dots_w = font:get_width(dots)
  local prefix, suffix = "", nil

  local stem, ext
  if not is_dir then
    stem, ext = name:match("^(.+)(%.[^%.]+)$")
  end

  if stem and ext and #stem > 0 then
    local ext_w = font:get_width(ext)
    if dots_w + ext_w <= max_w then
      local p_len = fit_prefix_len(font, stem, max_w - dots_w - ext_w)
      if p_len > 0 or dots_w + ext_w <= max_w then
        prefix = stem:sub(1, p_len)
        suffix = ext
      end
    end
  end

  if not suffix then
    if dots_w >= max_w then
      prefix = ""
      dots = "..."
    else
      local p_len = fit_prefix_len(font, name, max_w - dots_w)
      prefix = name:sub(1, p_len)
    end
  end

  if _TRUNC_CACHE_N > 1500 then
    _TRUNC_CACHE = {}
    _TRUNC_CACHE_N = 0
  end
  _TRUNC_CACHE[ckey] = { prefix, dots, suffix }
  _TRUNC_CACHE_N = _TRUNC_CACHE_N + 1
  return prefix, dots, suffix
end

local function get_dim_dot_color(base_col)
  local col = base_col or style.text
  _DIM_DOT_COL[1] = col[1] or 180
  _DIM_DOT_COL[2] = col[2] or 180
  _DIM_DOT_COL[3] = col[3] or 180
  _DIM_DOT_COL[4] = math.max(95, math.floor((col[4] or 255) * 0.52))
  return _DIM_DOT_COL
end

local function get_cached_icon(name, is_dir, expanded)
  local k = (is_dir and (expanded and "DO:" or "DC:") or "F:") .. tostring(name)
  local hit = _ICON_CACHE[k]
  if hit then return hit end
  local v = icons and icons.get and icons.get(name, is_dir, expanded) or ""
  if _ICON_CACHE_N > 1500 then
    _ICON_CACHE = {}
    _ICON_CACHE_N = 0
  end
  _ICON_CACHE[k] = v
  _ICON_CACHE_N = _ICON_CACHE_N + 1
  return v
end

local function is_treeview(v)
  return v == TreeView or (TreeViewClass ~= nil and type(v) == "table" and v.is and v:is(TreeViewClass))
end

config.treeview_size = 240 * SCALE

local function get_contrast_bg(bg)
  if type(bg) ~= "table" then return bg end
  local r, g, b, a = bg[1], bg[2], bg[3], bg[4] or 255
  local lum = (r * 0.299 + g * 0.587 + b * 0.114)
  if lum > 128 then
    -- Light theme: darken by 8%
    return { math.max(0, math.floor(r * 0.92)), math.max(0, math.floor(g * 0.92)), math.max(0, math.floor(b * 0.92)), a }
  else
    -- Dark theme: lighten by 8%
    return { math.min(255, math.floor(r + (255 - r) * 0.08)), math.min(255, math.floor(g + (255 - g) * 0.08)), math.min(255, math.floor(b + (255 - b) * 0.08)), a }
  end
end

local _GIT_ADD_LIGHT = { 22, 128, 55, 255 }
local _GIT_DEL_LIGHT = { 185, 35, 35, 255 }
local _GIT_MOD_LIGHT = { 165, 102, 8, 255 }
local _GIT_CNF_LIGHT = { 195, 45, 25, 255 }

local function sidebar_is_light()
  local sbg = (style.mossy and style.mossy.sidebar_bg) or style.background2 or style.background
  if type(sbg) ~= "table" then return false end
  return (0.299 * (sbg[1] or 0) + 0.587 * (sbg[2] or 0) + 0.114 * (sbg[3] or 0)) > 128
end

local function git_status_color(kind)
  local light = sidebar_is_light()
  if kind == "added" then return light and _GIT_ADD_LIGHT or _COLOR_CACHE_0
  elseif kind == "deleted" then return light and _GIT_DEL_LIGHT or _COLOR_CACHE_3
  elseif kind == "modified" then return light and _GIT_MOD_LIGHT or _COLOR_CACHE_2
  elseif kind == "conflict" then return light and _GIT_CNF_LIGHT or _CONFLICT_COLOR
  end
  return style.text
end

-- ── Item draw override ────────────────────────────────────────────────────────
local orig_draw_item = TreeView.draw_item

function TreeView:draw_item(item, active, hovered, x, y, w, h)
  if not item or not item.name then
    return orig_draw_item(self, item, active, hovered, x, y, w, h)
  end

  local is_selected = active or (self.selected_items and item.abs_filename and self.selected_items[item.abs_filename] ~= nil)

  -- Row background
  if is_selected then
    renderer.draw_rect(x, y, w, h, (style.mossy and style.mossy.active_row) or style.selection)
  elseif hovered then
    renderer.draw_rect(x, y, w, h, (style.mossy and style.mossy.hover_row) or style.line_highlight)
  end

  -- Indent guides (pixel-snapped, subtle theme indent_guide)
  local depth = item.depth or 0
  local step  = 20 * SCALE
  local guide_w = math.max(1, math.floor(1 * SCALE))
  local guide_col = (style.mossy and (style.mossy.indent_guide or style.mossy.border)) or style.divider
  for d = 1, depth do
    local gx = x + (d - 1) * step + 8 * SCALE
    renderer.draw_rect(gx, y, guide_w, h, guide_col)
  end

  -- Icon (cached by filename + state)
  local ifont      = style.icon_font or style.font
  local icon_str   = get_cached_icon(item.name, item.type == "dir", item.expanded)

  local base_text  = (style.mossy and style.mossy.sidebar_text)  or style.text
  local base_dim   = (style.mossy and style.mossy.sidebar_muted) or style.dim
  local active_txt = (style.mossy and style.mossy.active_row_text) or base_text

  local is_dir = (item.type == "dir")
  local is_open_dir = is_dir and item.expanded

  local open_accent = (style.mossy and style.mossy.activity_icon_hl) or style.accent or base_text
  local icon_color
  if is_selected or hovered then
    icon_color = active_txt
  elseif is_open_dir then
    icon_color = open_accent
  else
    icon_color = base_dim
  end
  local text_color = (is_selected or hovered) and active_txt or base_text

  local badge_x = x + depth * step + 6 * SCALE
  local badge_offset = 0

  if item.git_status then
    local badge = ""
    local badge_color = git_status_color(item.git_status)
    if item.git_status == "added" then
      badge = "A"
    elseif item.git_status == "deleted" then
      badge = "D"
    elseif item.git_status == "modified" then
      badge = "M"
    elseif item.git_status == "conflict" then
      badge = "!"
    end

    if badge ~= "" then
      local badge_font = style.font
      local bw = badge_font:get_width(badge)
      renderer.draw_text(
        badge_font, badge,
        badge_x,
        y + math.floor((h - badge_font:get_height()) / 2),
        badge_color
      )
      badge_offset = bw + 6 * SCALE
    end
  end

  local icon_x = badge_x + badge_offset
  -- Crisp 2px open-folder indicator bar beside expanded directory icons (no '>' arrows)
  if is_open_dir then
    local bar_w = math.max(2, math.floor(2 * SCALE))
    local bar_h = math.max(6, h - 10 * SCALE)
    local bar_x = math.max(x + 1, icon_x - 4 * SCALE)
    local bar_y = y + math.floor((h - bar_h) / 2)
    renderer.draw_rect(bar_x, bar_y, bar_w, bar_h, open_accent)
  end
  renderer.draw_text(
    ifont, icon_str,
    icon_x,
    y + math.floor((h - ifont:get_height()) / 2),
    icon_color
  )

  -- Filename with tight icon gap, dynamic width ellipsis ("abc....py"), & clipping
  -- During toggle slide animation, keep truncation width locked at target_size so cache hits every frame
  local eff_w      = (self._toggle_anim and self.target_size and self.target_size > self.size.x) and self.target_size or self.size.x
  local extra_gap  = (icon_str:sub(-1) == " ") and 0 or (4 * SCALE)
  local name_x     = icon_x + ifont:get_width(icon_str) + extra_gap
  local max_name_w = math.max(0, self.position.x + eff_w - name_x - 8 * SCALE)
  local clip_w     = math.max(0, math.min(max_name_w, self.position.x + self.size.x - name_x))

  if item.git_status == "added" or item.git_status == "deleted" or item.git_status == "modified" or item.git_status == "conflict" then
    text_color = git_status_color(item.git_status)
  end

  local prefix, dots, suffix = split_filename_for_width(style.font, item.name, item.type == "dir", max_name_w)
  local text_y = y + math.floor((h - style.font:get_height()) / 2)

  core.push_clip_rect(name_x, y, clip_w, h)
  if not dots then
    renderer.draw_text(style.font, prefix, name_x, text_y, text_color)
  else
    local cx = name_x
    if prefix ~= "" then
      cx = renderer.draw_text(style.font, prefix, cx, text_y, text_color)
    end
    cx = renderer.draw_text(style.font, dots, cx, text_y, get_dim_dot_color(text_color))
    if suffix and suffix ~= "" then
      renderer.draw_text(style.font, suffix, cx, text_y, text_color)
    end
  end
  core.pop_clip_rect()
end

-- Offset content by header height so top project directory never gets painted over
local orig_get_content_offset = TreeView.get_content_offset
function TreeView:get_content_offset()
  local ox, oy = orig_get_content_offset(self)
  return ox, oy + HDR_H_BASE * SCALE
end

local orig_get_scrollable_size = TreeView.get_scrollable_size
function TreeView:get_scrollable_size()
  return (orig_get_scrollable_size and orig_get_scrollable_size(self) or 0) + HDR_H_BASE * SCALE
end

local function draw_drag_pill_deferred(icon_str2, label)
  local ifont2 = style.icon_font or style.font
  local mx2, my2 = core.root_view.mouse.x, core.root_view.mouse.y
  local icon_w2 = ifont2:get_width(icon_str2)
  local text_w2 = style.font:get_width(label)
  local pad_x, pad_y = 8 * SCALE, 4 * SCALE
  local box_w = icon_w2 + 6 * SCALE + text_w2 + pad_x * 2
  local box_h = math.max(ifont2:get_height(), style.font:get_height()) + pad_y * 2
  local bx, by = mx2 + 12 * SCALE, my2 + 12 * SCALE
  local bg_pill = (style.mossy and style.mossy.active_row) or style.background2 or _DRAG_BG_COLOR
  local bd_pill = style.accent or _COLOR_CACHE_0
  ui_s.fill_alpha(_DRAG_BG_COLOR, bg_pill, 235)
  renderer.draw_rect(bx, by, box_w, box_h, _DRAG_BG_COLOR)
  ui_s.draw_outline(bx, by, box_w, box_h, bd_pill)
  renderer.draw_text(ifont2, icon_str2, bx + pad_x, by + math.floor((box_h - ifont2:get_height()) / 2), bd_pill)
  local pill_fg = (style.mossy and style.mossy.active_row_text) or (style.mossy and style.mossy.sidebar_text) or style.text or _COLOR_CACHE_1
  renderer.draw_text(style.font, label, bx + pad_x + icon_w2 + 6 * SCALE, by + math.floor((box_h - style.font:get_height()) / 2), pill_fg)
end

-- ── Sidebar background + EXPLORER header ─────────────────────────────────────
local orig_draw = TreeView.draw

function TreeView:draw()
  _tv_instance = self
  if self.size.x <= 1 then return end

  local old_bg2 = style.background2
  local old_bg3 = style.background3
  local old_text = style.text
  local old_dim = style.dim
  if style.mossy then
    style.background2 = style.mossy.sidebar_bg or style.background2
    style.background3 = style.mossy.activity_bg or style.background3
    style.text = style.mossy.sidebar_text or style.text
    style.dim = style.mossy.sidebar_muted or style.dim
  end
  local ok_d, err_d = pcall(orig_draw, self)
  style.background2 = old_bg2
  style.background3 = old_bg3
  style.text = old_text
  style.dim = old_dim
  if not ok_d then error(err_d) end

  -- "EXPLORER" header band (tree rows offset cleanly below via get_content_offset)
  core.push_clip_rect(self.position.x, self.position.y, self.size.x, self.size.y)
  local hdr_h = HDR_H_BASE * SCALE
  renderer.draw_rect(
    self.position.x, self.position.y,
    self.size.x, hdr_h,
    (style.mossy and style.mossy.activity_bg) or style.background3 or style.selection
  )
  renderer.draw_rect(
    self.position.x, self.position.y + hdr_h - math.max(1, math.floor(1 * SCALE)),
    self.size.x, math.max(1, math.floor(1 * SCALE)),
    (style.mossy and style.mossy.border) or style.divider
  )
  renderer.draw_text(
    style.font, "EXPLORER",
    self.position.x + 12 * SCALE,
    self.position.y + math.floor((hdr_h - style.font:get_height()) / 2),
    (style.mossy and style.mossy.sidebar_text) or style.text
  )

  -- Draw "Refresh" and "Open Folder" header icon buttons
  local btn_w = 24 * SCALE
  local btn_x = self.position.x + self.size.x - btn_w - 4 * SCALE
  local ref_x = btn_x - btn_w - 2 * SCALE
  local ifont = style.icon_font or style.font
  local icon = ""
  local ref_icon = "\u{f021}"

  local mx, my = core.root_view.mouse.x, core.root_view.mouse.y
  local in_hdr = (my >= self.position.y and my <= self.position.y + hdr_h and mx >= self.position.x and mx < self.position.x + self.size.x)
  local hovered = in_hdr and (mx >= btn_x and mx <= btn_x + btn_w)
  local ref_hovered = in_hdr and (mx >= ref_x and mx <= ref_x + btn_w)

  local hdr_fg_active = (style.mossy and style.mossy.sidebar_text) or style.text
  local hdr_fg_muted  = (style.mossy and style.mossy.sidebar_muted) or style.dim

  if ref_hovered then
    renderer.draw_rect(ref_x, self.position.y + 2 * SCALE, btn_w, hdr_h - 4 * SCALE, (style.mossy and style.mossy.hover_row) or style.line_highlight)
  end
  local riw = ifont:get_width(ref_icon)
  local ref_draw_icon = (riw > 0) and ref_icon or "R"
  local ref_draw_font = (riw > 0) and ifont or style.font
  local ref_draw_w = ref_draw_font:get_width(ref_draw_icon)
  renderer.draw_text(
    ref_draw_font, ref_draw_icon,
    ref_x + (btn_w - ref_draw_w) / 2,
    self.position.y + math.floor((hdr_h - ref_draw_font:get_height()) / 2),
    ref_hovered and hdr_fg_active or hdr_fg_muted
  )

  if hovered then
    renderer.draw_rect(btn_x, self.position.y + 2 * SCALE, btn_w, hdr_h - 4 * SCALE, (style.mossy and style.mossy.hover_row) or style.line_highlight)
  end

  local iw = ifont:get_width(icon)
  renderer.draw_text(
    ifont, icon,
    btn_x + (btn_w - iw) / 2,
    self.position.y + math.floor((hdr_h - ifont:get_height()) / 2),
    hovered and hdr_fg_active or hdr_fg_muted
  )
  core.pop_clip_rect()

  if self.is_dragging and self.dnd_item then
    local drag_item = self.dnd_item
    local multi_cnt = 0
    if self.selected_items and drag_item.abs_filename and self.selected_items[drag_item.abs_filename] then
      for _ in pairs(self.selected_items) do multi_cnt = multi_cnt + 1 end
    end
    local label = drag_item.name .. (drag_item.type == "dir" and "/" or "")
    if multi_cnt > 1 then
      label = label .. string.format(" (+%d)", multi_cnt - 1)
    end
    local icon_str2 = get_cached_icon(drag_item.name, drag_item.type == "dir", false)
    core.root_view:defer_draw(draw_drag_pill_deferred, icon_str2, label)
  end
end
local orig_on_mouse_pressed = TreeView.on_mouse_pressed

function TreeView:on_mouse_pressed(button, x, y, clicks)
  if not self.visible or self.size.x <= 1 then return false end
  if x < self.position.x or x > self.position.x + self.size.x or y < self.position.y or y > self.position.y + self.size.y then
    return false
  end
  local hdr_h = HDR_H_BASE * SCALE
  if y >= self.position.y and y <= self.position.y + hdr_h then
    local btn_w = 24 * SCALE
    local btn_x = self.position.x + self.size.x - btn_w - 4 * SCALE
    local ref_x = btn_x - btn_w - 2 * SCALE
    if button == "left" and x >= btn_x and x <= btn_x + btn_w then
      command.perform("core:change-project-folder")
      return true
    elseif button == "left" and x >= ref_x and x <= ref_x + btn_w then
      command.perform("treeview:refresh")
      return true
    end
    return true
  end

  local handled = orig_on_mouse_pressed and orig_on_mouse_pressed(self, button, x, y, clicks)
  if handled then
    return true
  end

  if button == "left" then
    if (keymap.modkeys["ctrl"] or keymap.modkeys["cmd"]) and keymap.modkeys["shift"] then
      command.perform("treeview:toggle-selection")
      return true
    end
    self.dnd_start_x = x
    self.dnd_start_y = y
    self.dnd_item = self.hovered_item
    self.is_dragging = false
    self.mouse_held = true   -- track that button is physically down
  end
  return handled
end

local orig_on_mouse_moved = TreeView.on_mouse_moved
function TreeView:on_mouse_moved(x, y, dx, dy)
  if not self.visible or self.size.x <= 1 then
    self.dnd_item = nil
    self.is_dragging = false
    return
  end
  local hdr_h = HDR_H_BASE * SCALE
  if y >= self.position.y and y <= self.position.y + hdr_h then
    local btn_w = 24 * SCALE
    local btn_x = self.position.x + self.size.x - btn_w - 4 * SCALE
    local ref_x = btn_x - btn_w - 2 * SCALE
    if (x >= btn_x and x <= btn_x + btn_w) or (x >= ref_x and x <= ref_x + btn_w) then
      core.request_cursor("hand")
    else
      core.request_cursor("arrow")
    end
  end
  local res = orig_on_mouse_moved and orig_on_mouse_moved(self, x, y, dx, dy)
  
  -- Only allow drag state while the left mouse button is physically held down.
  -- If mouse_held is false (button was released or never pressed), kill any
  -- stale drag state immediately so no ghost appears during normal hover.
  if not self.mouse_held then
    self.dnd_item = nil
    self.is_dragging = false
    return res
  end

  if self.dnd_item then
    if not self.is_dragging then
      -- Only start dragging after a meaningful movement threshold
      if math.abs(x - self.dnd_start_x) > 5 or math.abs(y - self.dnd_start_y) > 5 then
        self.is_dragging = true
        core.redraw = true
      end
    else
      core.redraw = true
    end
  else
    self.dnd_item = nil
    self.is_dragging = false
  end
  
  return res
end

local orig_on_mouse_released = TreeView.on_mouse_released
function TreeView:on_mouse_released(button, x, y)
  if button == "left" then
    self.mouse_held = false   -- button is no longer down
  end
  if button == "left" and self.is_dragging and self.dnd_item then
    local target = self.hovered_item
    if target and target ~= self.dnd_item then
      -- Compute destination path
      local dest_dir = target.abs_filename
      if target.type ~= "dir" then
        dest_dir = common.dirname(target.abs_filename)
      end
      
      -- Avoid moving a directory inside itself or its children
      local src_abs = self.dnd_item.abs_filename
      local src_prefix = src_abs .. PATHSEP
      if dest_dir ~= src_abs and dest_dir:sub(1, #src_prefix) ~= src_prefix then
        local dest_path = dest_dir .. PATHSEP .. self.dnd_item.name
        if dest_path ~= src_abs then
          local ok, err = os.rename(src_abs, dest_path)
          if ok then
            core.log("Moved %s to %s", self.dnd_item.name, dest_path)
            if core.update_project_files then core.update_project_files() end
            -- update open docs if moved
            for _, doc in ipairs(core.docs) do
              if doc.abs_filename then
                if doc.abs_filename == src_abs or doc.abs_filename:sub(1, #src_prefix) == src_prefix then
                  local new_doc_path = dest_path .. doc.abs_filename:sub(#src_abs + 1)
                  -- For the relative filename, we let Lite XL re-normalize it by passing nil or a new name
                  -- but using doc.filename might be invalid. We can just use the basename or nil.
                  doc:set_filename(nil, new_doc_path)
                end
              end
            end
          else
            core.log("Failed to move %s: %s", self.dnd_item.name, err)
          end
        end
      end
    end
    self.dnd_item = nil
    self.is_dragging = false
  end
  
  if orig_on_mouse_released then
    return orig_on_mouse_released(self, button, x, y)
  end
end

-- ── Commands ──────────────────────────────────────────────────────────────────
-- NOTE: treeview:toggle is already defined by the built-in treeview plugin
-- (it sets view.visible). We only need to override treeview:focus here.
-- Redefining treeview:toggle would conflict — so we leave it to the built-in.

command.add(nil, {
  ["treeview:focus"] = function()
    -- get_children() recursively collects all views in the node tree
    local views = core.root_view.root_node:get_children()
    for _, view in ipairs(views) do
      if is_treeview(view) then
        core.set_active_view(view)
        return
      end
    end
  end,
})

-- ── Context Menu: Open Folder ─────────────────────────────────────────────────
local function get_sidebar_item()
  return TreeView.hovered_item or TreeView.selected_item
end

local function get_hovered_dir()
  local item = get_sidebar_item()
  if item and item.type == "dir" and item.abs_filename ~= core.project_dir then
    return item
  end
  return nil
end

command.add(
  function()
    local item = get_hovered_dir()
    return item ~= nil and (core.active_view == TreeView or (TreeView.contextmenu and TreeView.contextmenu.show_context_menu)), item
  end, {
  ["treeview:open-folder"] = function(item)
    core.confirm_close_docs(core.docs, function(dirpath)
      core.open_folder_project(dirpath)
    end, item.abs_filename)
  end,
})

if TreeView.contextmenu then
  TreeView.contextmenu:register(
    function()
      return core.active_view == TreeView and get_hovered_dir() ~= nil
    end, {
      { text = "Open Folder", command = "treeview:open-folder" }
    }
  )
  -- Reorder menu itemset so "Open Folder" appears at the top (index 1)
  local last = table.remove(TreeView.contextmenu.itemset)
  table.insert(TreeView.contextmenu.itemset, 1, last)
end


command.add(
  function()
    local item = TreeView.hovered_item or TreeView.selected_item
    return item ~= nil and (core.active_view == TreeView or (TreeView.contextmenu and TreeView.contextmenu.show_context_menu)), item
  end, {
  ["treeview:move-to-any-folder"] = function(item)
    local common = require 'core.common'
    core.command_view:enter("Move to folder (target path)", {
      text = item.dir_name,
      submit = function(target_dir)
        local abs_dir = target_dir
        if not common.is_absolute_path(target_dir) then
          abs_dir = core.project_dir .. PATHSEP .. target_dir
        end
        local new_abs_filename = abs_dir .. PATHSEP .. item.name
        
        local stat = system.get_file_info(abs_dir)
        if not stat then
          common.mkdirp(abs_dir)
        end

        local res, err = os.rename(item.abs_filename, new_abs_filename)
        if res then
          core.log("Moved %s to %s", item.name, abs_dir)
          if core.update_project_files then core.update_project_files() end
        else
          core.error("Failed to move %s: %s", item.name, err)
        end
      end
    })
  end,
  ["treeview:go-into-its-folder"] = function(item)
    core.confirm_close_docs(core.docs, function(dirpath)
      core.open_folder_project(dirpath)
    end, item.dir_name)
  end,
})

if TreeView.contextmenu then
  TreeView.contextmenu:register(
    function()
      return core.active_view == TreeView and (TreeView.hovered_item or TreeView.selected_item) ~= nil
    end, {
      { text = "Move to any folder", command = "treeview:move-to-any-folder" },
      { text = "Go into any folder", command = "treeview:go-into-its-folder" }
    }
  )
end

-- "?"? Multi-Selection Override "?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?
local orig_set_selection = TreeView.set_selection
function TreeView:set_selection(selection, selection_y)
  orig_set_selection(self, selection, selection_y)
  self.selected_items = selection and { [selection.abs_filename] = selection } or {}
end

local orig_draw_item_bg = TreeView.draw_item_background
function TreeView:draw_item_background(item, active, hovered, x, y, w, h)
  local is_selected = self.selected_items and self.selected_items[item.abs_filename] ~= nil
  orig_draw_item_bg(self, item, active or is_selected, hovered, x, y, w, h)
end

  command.add(
    function()
      return TreeView.hovered_item ~= nil
    end, {
  ["treeview:toggle-selection"] = function()
    local item = TreeView.hovered_item
    if not item then return end
    
    TreeView.selected_items = TreeView.selected_items or {}
    
    if TreeView.selected_items[item.abs_filename] then
      TreeView.selected_items[item.abs_filename] = nil
      if TreeView.selected_item == item then
        TreeView.selected_item = nil
        local any = next(TreeView.selected_items)
        if any then
          TreeView.selected_item = TreeView.selected_items[any]
        end
      end
    else
      TreeView.selected_items[item.abs_filename] = item
      TreeView.selected_item = item
    end
    core.redraw = true
  end
})

  keymap.add {
    ["ctrl+shift+lclick"] = "treeview:toggle-selection"
  }


-- "?"? Multi-Select Commands "?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?"?
local function get_all_selected()
  if not TreeView.selected_items or not next(TreeView.selected_items) then
    local item = TreeView.hovered_item or TreeView.selected_item
    return item and {item} or {}
  end
  local res = {}
  for _, it in pairs(TreeView.selected_items) do table.insert(res, it) end
  return res
end

-- Override treeview:delete
local orig_delete = command.map["treeview:delete"] and command.map["treeview:delete"].perform
if orig_delete then
  command.map["treeview:delete"].perform = function(item)
    local items = get_all_selected()
    if #items <= 1 then
      return orig_delete(items[1] or item)
    end
    
    local opt = {
      { text = "Yes", default_yes = true },
      { text = "No", default_no = true }
    }
    core.nag_view:show(
      "Delete Multiple Items",
      string.format("Are you sure you want to delete %d items?", #items),
      opt,
      function(item_opt)
        if item_opt.text == "Yes" then
          for _, it in ipairs(items) do
            local file_info = system.get_file_info(it.abs_filename)
            if file_info then
              local err
              if file_info.type == "dir" then
                local common = require "core.common"
                err = common.rmdir(it.abs_filename, true)
              else
                local res
                res, err = os.remove(it.abs_filename)
              end
              if err then core.error("Failed to delete %s: %s", it.name, err) end
            end
          end
          TreeView.selected_items = {}
          TreeView.selected_item = nil
          core.update_project_files()
        end
      end
    )
  end
end

-- "?"? Global Mouse Release Hook for Drag & Drop Safety "?"?"?"?"?"?"?"?"?
local RootView = require "core.rootview"
local orig_root_mousereleased = RootView.on_mouse_released
function RootView:on_mouse_released(button, x, y, clicks)
  local view = _tv_instance
  if button == "left" and view and is_treeview(view) and view.is_dragging and view.dnd_item then
    local ag = rawget(_G, "AG_INSTANCE") or rawget(_G, "_ag_instance")
    if ag and ag.accept_treeview_drop then
      local drop_items = {}
      if view.selected_items and view.dnd_item.abs_filename and view.selected_items[view.dnd_item.abs_filename] then
        for _, it in pairs(view.selected_items) do
          table.insert(drop_items, it)
        end
      end
      if #drop_items == 0 then
        table.insert(drop_items, view.dnd_item)
      end
      if ag:accept_treeview_drop(drop_items, x, y) then
        view.mouse_held = false
        view.dnd_item = nil
        view.is_dragging = false
        return true
      end
    end
  end
  local res
  if orig_root_mousereleased then
    res = orig_root_mousereleased(self, button, x, y, clicks)
  end
  if button == "left" and view and is_treeview(view) then
    view.mouse_held = false
    view.dnd_item = nil
    view.is_dragging = false
  end
  return res
end

local orig_root_mouseleft = RootView.on_mouse_left
function RootView:on_mouse_left()
  if orig_root_mouseleft then orig_root_mouseleft(self) end
  local view = _tv_instance
  if view and is_treeview(view) then
    view.mouse_held = false
    view.dnd_item = nil
    view.is_dragging = false
    view.hovered_item = nil
  end
end

-- ── Realtime File Explorer Reconciler & Fallback Sync ───────────────────────
do
  local function norm_sep(p)
    return (p or ""):gsub("[/\\]+$", "")
  end

  local function compile_ignore_patterns()
    local ipatterns = config.ignore_files
    local compiled = {}
    if type(ipatterns) ~= "table" then ipatterns = { ipatterns } end
    for _, pattern in ipairs(ipatterns) do
      if type(pattern) == "string" and pcall(string.match, "a", pattern) then
        table.insert(compiled, {
          use_path = pattern:match("/[^/$]"),
          match_dir = pattern:match(".+/%$?$"),
          pattern = pattern,
        })
      end
    end
    return compiled
  end

  local function entry_allowed(info, ignore_compiled)
    if not info or not info.type then return false end
    if info.type ~= "dir" and (info.size or 0) >= (config.file_size_limit or 10) * 1e6 then
      return false
    end
    local basename = common.basename(info.filename)
    local fullname = "/" .. info.filename:gsub("\\", "/")
    for _, c in ipairs(ignore_compiled) do
      local test = c.use_path and fullname or basename
      if c.match_dir then
        if info.type == "dir" and string.match(test .. "/", c.pattern) then return false end
      else
        if string.match(test, c.pattern) then return false end
      end
    end
    return true
  end

  local function compare_file_entries(a, b)
    return system.path_compare(a.filename, a.type, b.filename, b.type)
  end

  local function reconcile_dir_rel(topdir, rel_dir, ignore_compiled, recurse_new)
    if not topdir or not topdir.name or not topdir.files then return false end
    rel_dir = rel_dir or ""
    local abs_dir = (rel_dir == "") and topdir.name or (topdir.name .. PATHSEP .. rel_dir)
    local entries = system.list_dir(abs_dir)
    if not entries then return false end

    ignore_compiled = ignore_compiled or compile_ignore_patterns()
    local prefix = (rel_dir == "") and "" or (rel_dir .. PATHSEP)
    local prefix_len = #prefix

    local disk_map = {}
    for _, fname in ipairs(entries) do
      local rel = prefix .. fname
      local info = system.get_file_info(abs_dir .. PATHSEP .. fname)
      if info and info.type then
        info.filename = rel
        if entry_allowed(info, ignore_compiled) then
          disk_map[rel] = info
        end
      end
    end

    local changed = false
    local removed_dirs = {}
    local existing_direct = {}

    for i = #topdir.files, 1, -1 do
      local it = topdir.files[i]
      if not it.is_ghost then
        local fn = it.filename or ""
        local is_direct = false
        if prefix_len == 0 then
          is_direct = (not fn:find("[/\\]"))
        elseif fn:sub(1, prefix_len) == prefix then
          local rem = fn:sub(prefix_len + 1)
          is_direct = (rem ~= "" and not rem:find("[/\\]"))
        end
        if is_direct then
          local d_info = disk_map[fn]
          if not d_info or d_info.type ~= it.type then
            changed = true
            if it.type == "dir" then
              table.insert(removed_dirs, fn .. PATHSEP)
              if topdir.watch and topdir.watch.unwatch then
                pcall(topdir.watch.unwatch, topdir.watch, topdir.name .. PATHSEP .. fn)
              end
            end
            table.remove(topdir.files, i)
          else
            existing_direct[fn] = true
          end
        end
      end
    end

    if #removed_dirs > 0 then
      for i = #topdir.files, 1, -1 do
        local fn = topdir.files[i].filename or ""
        for _, rp in ipairs(removed_dirs) do
          if fn:sub(1, #rp) == rp then
            if topdir.files[i].type == "dir" and topdir.watch and topdir.watch.unwatch then
              pcall(topdir.watch.unwatch, topdir.watch, topdir.name .. PATHSEP .. fn)
            end
            table.remove(topdir.files, i)
            break
          end
        end
      end
    end

    local new_dirs = {}
    for rel, d_info in pairs(disk_map) do
      if not existing_direct[rel] then
        table.insert(topdir.files, d_info)
        changed = true
        if d_info.type == "dir" then
          table.insert(new_dirs, rel)
          if topdir.watch and topdir.watch.watch then
            pcall(topdir.watch.watch, topdir.watch, topdir.name .. PATHSEP .. rel)
          end
        end
      end
    end

    if #new_dirs > 0 and (recurse_new ~= false) then
      local tv_cache = TreeView and TreeView.cache and TreeView.cache[topdir.name]
      for _, nd_rel in ipairs(new_dirs) do
        local cached = tv_cache and tv_cache[nd_rel]
        if (not topdir.files_limit) or (cached and cached.expanded) or (topdir.shown_subdir and topdir.shown_subdir[nd_rel]) then
          reconcile_dir_rel(topdir, nd_rel, ignore_compiled, true)
        end
      end
    end

    if changed then
      table.sort(topdir.files, compare_file_entries)
      topdir.is_dirty = true
      topdir._rt_gen = (topdir._rt_gen or 0) + 1
      if core.project_directories[1] == topdir then
        core.project_files = topdir.files
      end
      core.redraw = true
    end
    return changed
  end

  local function collect_targets_for_dir(topdir)
    local seen = { [""] = true }
    local targets = { "" }
    local tv_cache = TreeView and TreeView.cache and TreeView.cache[topdir.name]
    if tv_cache then
      for _, cached in pairs(tv_cache) do
        if cached.type == "dir" and cached.expanded and (cached.depth or 0) > 0 and cached.filename and not seen[cached.filename] then
          seen[cached.filename] = true
          table.insert(targets, cached.filename)
        end
      end
    end
    return targets
  end

  local function sync_project_directories(force_scan, target_abs_dir)
    local ignore_compiled = compile_ignore_patterns()
    local any_changed = false
    local norm_target = target_abs_dir and norm_sep(target_abs_dir):lower() or nil

    for _, topdir in ipairs(core.project_directories or {}) do
      if topdir.files then
        topdir._rt_mtimes = topdir._rt_mtimes or {}
        if norm_target then
          local top_low = norm_sep(topdir.name):lower()
          if norm_target == top_low then
            if reconcile_dir_rel(topdir, "", ignore_compiled, true) then any_changed = true end
          elseif norm_target:sub(1, #top_low + 1) == (top_low .. PATHSEP:lower()) then
            local rel = norm_sep(target_abs_dir):sub(#top_low + 2)
            if reconcile_dir_rel(topdir, rel, ignore_compiled, true) then any_changed = true end
          end
        else
          local targets = collect_targets_for_dir(topdir)
          local scan_all = force_scan or (#targets <= 12)
          if not scan_all then
            topdir._rt_rr_idx = ((topdir._rt_rr_idx or 0) % #targets) + 1
          end
          for idx, rel in ipairs(targets) do
            local abs_d = (rel == "") and topdir.name or (topdir.name .. PATHSEP .. rel)
            local info = system.get_file_info(abs_d)
            local mtime = info and info.modified
            local prev_m = topdir._rt_mtimes[abs_d]
            local periodic_rr = (not scan_all) and (idx == topdir._rt_rr_idx)
            if scan_all or prev_m == nil or prev_m ~= mtime or periodic_rr then
              topdir._rt_mtimes[abs_d] = mtime
              if reconcile_dir_rel(topdir, rel, ignore_compiled, true) then
                any_changed = true
              end
            end
          end
        end
      end
    end
    return any_changed
  end

  function core.update_project_files(target_abs_dir)
    return sync_project_directories(target_abs_dir == nil, target_abs_dir)
  end

  -- Reconcile any folder as soon as the user expands it, even outside files_limit mode
  local orig_toggle_expand = TreeView.toggle_expand
  function TreeView:toggle_expand(toggle)
    if orig_toggle_expand then
      orig_toggle_expand(self, toggle)
    end
    local item = self.selected_item
    if item and item.type == "dir" and item.expanded then
      local hovered_dir = core.project_dir_by_name and core.project_dir_by_name(item.dir_name)
      if hovered_dir and hovered_dir.files then
        local rel = (item.depth == 0) and "" or item.filename
        reconcile_dir_rel(hovered_dir, rel, nil, true)
      end
    end
  end

  -- Refresh explorer on Doc:save (new files saved inside project or Save As)
  local Doc = require "core.doc"
  local orig_doc_save = Doc.save
  function Doc:save(...)
    local res = { orig_doc_save(self, ...) }
    if self.abs_filename and core.update_project_files then
      core.update_project_files(common.dirname(self.abs_filename))
    end
    return table.unpack(res)
  end

  command.add(nil, {
    ["treeview:refresh"] = function()
      local changed = sync_project_directories(true, nil)
      core.redraw = true
      core.log_quiet(changed and "[Explorer] Refreshed file tree (changes found)." or "[Explorer] Refreshed file tree.")
    end,
  })

  -- Register gentle background wakeup when TreeView is visible & window not minimized
  core._notif_idle_monitors = core._notif_idle_monitors or {}
  local idle_fn = function()
    if TreeView and TreeView.visible and (not system.get_window_mode or system.get_window_mode() ~= "minimized") then
      return 0.85
    end
    return nil
  end
  if core.notifications and core.notifications.register_slow_monitor then
    core.notifications.register_slow_monitor(idle_fn)
  else
    table.insert(core._notif_idle_monitors, idle_fn)
  end

  -- Background reconciliation thread + immediate refresh on focus regain
  core.add_thread(function()
    local was_focused = system.window_has_focus and system.window_has_focus()
    while true do
      local focused = system.window_has_focus and system.window_has_focus()
      local regained = (focused == true and was_focused == false)
      was_focused = focused
      local minimized = system.get_window_mode and system.get_window_mode() == "minimized"
      if regained or (not minimized and TreeView and TreeView.visible) then
        pcall(sync_project_directories, regained, nil)
        coroutine.yield(focused and 0.6 or 0.9)
      else
        coroutine.yield(1.5)
      end
    end
  end)
end


