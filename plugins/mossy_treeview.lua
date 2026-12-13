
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
local icons    = require "plugins.mossy_icons"
local ui_s     = require "libraries.ui_smooth"
local TreeView = require "plugins.treeview"
local TreeViewClass = getmetatable(TreeView)

local _CONFLICT_COLOR = { 255, 110, 90, 255 }
local _DRAG_BG_COLOR  = { 35, 42, 40, 235 }
local _ICON_CACHE     = {}
local _ICON_CACHE_N   = 0
local _tv_instance    = nil
local HDR_H_BASE      = 28

local function get_cached_icon(name, is_dir, expanded)
  local k = (is_dir and (expanded and "DO:" or "DC:") or "F:") .. tostring(name)
  local hit = _ICON_CACHE[k]
  if hit then return hit end
  local v = icons.get(name, is_dir, expanded)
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

  local icon_color = (is_selected or hovered) and active_txt or base_dim
  local text_color = (is_selected or hovered) and active_txt or base_text

  local badge_x = x + depth * step + 6 * SCALE
  local badge_offset = 0

  if item.git_status then
    local badge = ""
    local badge_color = style.text
    if item.git_status == "added" then
      badge = "A"
      badge_color = _COLOR_CACHE_0
    elseif item.git_status == "deleted" then
      badge = "D"
      badge_color = _COLOR_CACHE_3
    elseif item.git_status == "modified" then
      badge = "M"
      badge_color = _COLOR_CACHE_2
    elseif item.git_status == "conflict" then
      badge = "!"
      badge_color = _CONFLICT_COLOR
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
  renderer.draw_text(
    ifont, icon_str,
    icon_x,
    y + math.floor((h - ifont:get_height()) / 2),
    icon_color
  )

  -- Filename with tight icon gap & boundary clipping
  local extra_gap = (icon_str:sub(-1) == " ") and 0 or (4 * SCALE)
  local name_x     = icon_x + ifont:get_width(icon_str) + extra_gap
  local max_name_w = math.max(0, self.position.x + self.size.x - name_x - 6 * SCALE)

  if item.git_status == "added" then
    text_color = _COLOR_CACHE_0
  elseif item.git_status == "deleted" then
    text_color = _COLOR_CACHE_3
  elseif item.git_status == "modified" then
    text_color = _COLOR_CACHE_2
  elseif item.git_status == "conflict" then
    text_color = _CONFLICT_COLOR
  end

  core.push_clip_rect(name_x, y, max_name_w, h)
  renderer.draw_text(
    style.font, item.name,
    name_x,
    y + math.floor((h - style.font:get_height()) / 2),
    text_color
  )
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
  renderer.draw_text(style.font, label, bx + pad_x + icon_w2 + 6 * SCALE, by + math.floor((box_h - style.font:get_height()) / 2), style.text or _COLOR_CACHE_1)
end

-- ── Sidebar background + EXPLORER header ─────────────────────────────────────
local orig_draw = TreeView.draw

function TreeView:draw()
  _tv_instance = self
  if not self.visible or self.size.x <= 1 then return end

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

  -- Draw "Open Folder" button icon
  local btn_w = 24 * SCALE
  local btn_x = self.position.x + self.size.x - btn_w - 4 * SCALE
  local ifont = style.icon_font or style.font
  local icon = ""

  local mx, my = core.root_view.mouse.x, core.root_view.mouse.y
  local hovered = (mx >= btn_x and mx <= btn_x + btn_w and my >= self.position.y and my <= self.position.y + hdr_h and mx >= self.position.x and mx < self.position.x + self.size.x)

  if hovered then
    renderer.draw_rect(btn_x, self.position.y + 2 * SCALE, btn_w, hdr_h - 4 * SCALE, (style.mossy and style.mossy.hover_row) or style.line_highlight)
  end

  local iw = ifont:get_width(icon)
  renderer.draw_text(
    ifont, icon,
    btn_x + (btn_w - iw) / 2,
    self.position.y + math.floor((hdr_h - ifont:get_height()) / 2),
    hovered and style.text or style.dim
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
    if button == "left" and x >= btn_x and x <= btn_x + btn_w then
      command.perform("core:change-project-folder")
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
    if x >= btn_x and x <= btn_x + btn_w then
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


