-- mod-version:3
-- VS Code style Activity Bar for Lite XL
local core = require "core"

-- [AUTO-GENERATED CACHED COLORS FOR GC OPTIMIZATION]
local _COLOR_CACHE_0 = {100, 180, 255, 255}
local _COLOR_CACHE_1 = { 255, 255, 255, 15 }
local _COLOR_CACHE_2 = { 255, 255, 255, 30 }
local _COLOR_CACHE_3 = {255, 255, 255, 255}
local config = require "core.config"
local command = require "core.command"
local keymap = require "core.keymap"
local style = require "core.style"
local system = require "system"
local View = require "core.view"
local ok_reg, AI_TOOLS = pcall(require, "plugins.ai_tool_registry")
if not ok_reg then AI_TOOLS = nil end

-- Cached AGY account helper to completely eliminate synchronous disk I/O at 144 FPS
local _cached_agy_email = nil
local _cached_agy_initial = "A"
local _cached_is_authed = nil
local _last_agy_check = 0

local function get_agy_account_info()
  local now = system.get_time()
  if now - _last_agy_check < 10 and _cached_agy_email ~= nil then
    return _cached_agy_email, _cached_agy_initial, _cached_is_authed
  end
  _last_agy_check = now
  local home = os.getenv("USERPROFILE") or os.getenv("HOME") or ""
  local sep = PLATFORM == "Windows" and "\\" or "/"
  local base_dir = home .. sep .. ".gemini" .. sep .. "antigravity-cli"
  local state_path = base_dir .. sep .. "jetski_state.pbtxt"
  local ag_state = base_dir .. sep .. "antigravity_state.pbtxt"
  local settings_path = base_dir .. sep .. "settings.json"

  local uname = os.getenv("USER") or os.getenv("USERNAME") or "User"
  _cached_agy_email = uname
  _cached_agy_initial = uname:sub(1, 1):upper()
  _cached_is_authed = false

  local f = io.open(state_path, "r") or io.open(ag_state, "r") or io.open(settings_path, "r")
  if f then
    local content = f:read("*a")
    f:close()
    local email = content:match('email:%s*"([^"]+)"') or content:match("email:%s*'([^']+)'")
    if email then
      _cached_agy_email = email
      local name = email:match("^([^@]+)") or email
      _cached_agy_initial = (#name > 0) and name:sub(1, 1):upper() or "A"
    end
    if content:find("installation_uuid") or content:find("trustedWorkspaces") or content:find("completed_steps") then
      _cached_is_authed = true
    end
  else
    if system.get_file_info(base_dir) then
      _cached_is_authed = true
    end
  end
  return _cached_agy_email, _cached_agy_initial, _cached_is_authed
end

local ActivityBar = View:extend()

local function is_sidebar_view(view)
  if not view then return false end
  local name = view.name or (view.get_name and view:get_name())
  if not name then return false end
  return name == "AI Plugins"
      or name == "Docker"
      or name == "Podman"
      or name == "Podman Manager"
      or name == "LeetCode"
      or name:find("^LeetCode") ~= nil
      or name == "MongoDB Explorer"
      or name == "MongoDB"
      or name == "Antigravity"
      or name == "Aether"
      or name == "YouTube Player"
      or name == "AI Project Visualizer"
      or name == "System Visualizer"
      or name == "Terraform Visualizer"
      or name == "Terraform"
end

function ActivityBar:new()
  ActivityBar.super.new(self)
  self.name = "ActivityBar"
  self.size = { x = 48 * SCALE, y = 0 }
  
  self.items = {
    { id = "ai_plugin",  icon = "\u{f0e7}", command = "ai-plugin-gen:toggle",         tooltip = "AI Plugins" },
    { id = "visualizer", icon = "\u{f0e8}", command = "ai_project_visualizer:toggle", tooltip = "System Visualizer" },
    { id = "terraform",  icon = "\u{f1b3}", command = "terraform_visualizer:toggle",  tooltip = "Terraform Visualizer" },
    { id = "podman",     icon = "\u{f308}", command = "podman:toggle",                tooltip = "Podman" },
    { id = "leetcode",   icon = "\u{e653}", command = "leetcode:toggle",               tooltip = "LeetCode" },
    { id = "mongodb",    icon = "\u{e7a4}", command = "mongodb_explorer:toggle",      tooltip = "MongoDB" },
    { id = "yt_player",  icon = "\u{f167}", command = "youtube-player:toggle",        tooltip = "YouTube Audio" },
  }
  -- Bottom-anchored auth button
  self.auth_item = { id = "auth", icon = "\u{f084}", command = "antigravity:toggle", tooltip = "Aether AI / Toggle" }
  self.active_id = nil
  self.target_size = 48 * SCALE
  self.visible = false -- Start hidden; slides open along with the AI sidebar and sidebar views
  self.size = { x = 0, y = 0 }
end

function ActivityBar:get_name() return self.name end

function ActivityBar:update()
  ActivityBar.super.update(self)
  
  -- Dynamically check if the AI sidebar is active and has views
  local sidebar = _G.get_sidebar_node and _G.get_sidebar_node(true)
  local has_views = false
  if sidebar and sidebar.views then
    for _, v in ipairs(sidebar.views) do
      if is_sidebar_view(v) and v.visible ~= false then
        has_views = true
        break
      end
    end
  end
  
  -- If sidebar is closed/empty, hide the Activity Bar so it "slides along with it"
  if has_views and not self.visible then
    self.visible = true
  elseif not has_views and self.visible then
    self.visible = false
  end

  -- Track the active item in the activity bar based on sidebar's active view
  if sidebar and sidebar.active_view and has_views then
    local vname = sidebar.active_view.name or (sidebar.active_view.get_name and sidebar.active_view:get_name()) or ""
    if vname == "AI Plugins" then
      self.active_id = "ai_plugin"
    elseif vname == "AI Project Visualizer" or vname == "System Visualizer" then
      self.active_id = "visualizer"
    elseif vname == "Terraform Visualizer" or vname == "Terraform" then
      self.active_id = "terraform"
    elseif vname == "Docker" or vname == "Podman" or vname == "Podman Manager" then
      self.active_id = "podman"
    elseif vname == "LeetCode" or vname:find("^LeetCode") then
      self.active_id = "leetcode"
    elseif vname == "MongoDB Explorer" or vname == "MongoDB" then
      self.active_id = "mongodb"
    elseif vname == "YouTube Player" then
      self.active_id = "yt_player"
    elseif vname == "Antigravity" or vname == "Aether" then
      self.active_id = "auth"
    else
      self.active_id = nil
    end
  else
    self.active_id = nil
  end
  
  local dest = self.visible and self.target_size or 0
  self:move_towards(self.size, "x", dest)
end

function ActivityBar:get_auth_label()
  -- Read auth info from the global AGView instance if available
  local inst = rawget(_G, "_ag_instance")
  local cur_tool = config.ai_sidebar and config.ai_sidebar.active_tool or "agy"
  local tdef = AI_TOOLS and AI_TOOLS.get(cur_tool)
  local tname = (tdef and tdef.short) or "AGY"

  if cur_tool == "cloud_api" then return "API Key Manager" end
  local email, _, is_cli_authed = get_agy_account_info()
  local is_authed = (inst and inst.auth_status == "logged_in") or is_cli_authed

  if is_authed then
    if cur_tool == "agy" and email then
      return email:match("^([^@]+)") or email
    end
    return os.getenv("USER") or os.getenv("USERNAME") or tname
  elseif inst and inst.auth_status == "auth_error" then
    return tname .. " Auth Error!"
  end
  return tname .. " Auth"
end

function ActivityBar:draw()
  if not self.visible and self.size.x <= 1 then return end
  self:draw_background(style.background3 or style.background)
  local x, y = self.position.x, self.position.y
  local cell = 48 * SCALE
  
  -- Suppress active highlight when the AI sidebar is the active view
  local sidebar = _G.get_sidebar_node and _G.get_sidebar_node(true)
  local ag_inst = rawget(_G, "_ag_instance")
  local ai_is_open = ag_inst and sidebar and (sidebar.active_view == ag_inst)

  -- Draw top regular items
  local item_y = y
  for _, item in ipairs(self.items) do
    local is_active = (not ai_is_open) and (self.active_id == item.id)
    local hovered = self.mouse_x and self.mouse_x >= x and self.mouse_x < x + self.size.x and self.mouse_y and self.mouse_y >= item_y and self.mouse_y < item_y + cell
    local color = (is_active or hovered) and style.text or style.dim

    if is_active then
      renderer.draw_rect(x, item_y, 2 * SCALE, cell, style.accent)
    end
    if hovered then
      renderer.draw_rect(x, item_y, self.size.x, cell, _COLOR_CACHE_1)
      if item.tooltip and item.tooltip ~= "" then
        local text = item.tooltip
        local tw = style.font:get_width(text) + 16 * SCALE
        local th = style.font:get_height() + 8 * SCALE
        local tx = x + self.size.x + 6 * SCALE
        local root_w = (core.root_view and core.root_view.size and core.root_view.size.x) or (x + self.size.x)
        if tx + tw > root_w then
          tx = math.max(4 * SCALE, x - tw - 6 * SCALE)
        end
        local ty = item_y + (cell - th) / 2
        core.root_view:defer_draw(function()
          renderer.draw_rect(tx, ty, tw, th, style.background3 or style.background)
          renderer.draw_rect(tx, ty, tw, 1, style.divider)
          renderer.draw_rect(tx, ty + th - 1, tw, 1, style.divider)
          renderer.draw_rect(tx, ty, 1, th, style.divider)
          renderer.draw_rect(tx + tw - 1, ty, 1, th, style.divider)
          renderer.draw_text(style.font, text, tx + 8 * SCALE, ty + 4 * SCALE, style.text)
        end)
      end
    end
    
    local icon_w = style.icon_font:get_width(item.icon)
    local icon_h = style.icon_font:get_height()
    local hx = x + (self.size.x - icon_w) / 2
    local hy = item_y + (cell - icon_h) / 2
    renderer.draw_text(style.icon_font, item.icon, hx, hy, color)
    item_y = item_y + cell
  end
  
  -- Draw bottom-anchored AGY Auth button
  local auth = self.auth_item
  local auth_y = y + self.size.y - cell
  if auth_y > item_y then -- only draw if it doesn't overlap items
    local inst = rawget(_G, "_ag_instance")
    local email, ini, is_cli_authed = get_agy_account_info()
    local is_authed = (inst and inst.auth_status == "logged_in") or is_cli_authed
    local hovered = self.mouse_x and self.mouse_x >= x and self.mouse_x < x + self.size.x and self.mouse_y and self.mouse_y >= auth_y and self.mouse_y < auth_y + cell

    -- Subtle separator line above auth button
    renderer.draw_rect(x + 8 * SCALE, auth_y, self.size.x - 16 * SCALE, math.max(1, SCALE), _COLOR_CACHE_2)

    if hovered then
      renderer.draw_rect(x, auth_y, self.size.x, cell, _COLOR_CACHE_1)
      local text = self:get_auth_label() or "AGY Auth"
      local tw = style.font:get_width(text) + 16 * SCALE
      local th = style.font:get_height() + 8 * SCALE
      local tx = x + self.size.x + 6 * SCALE
      local root_w = (core.root_view and core.root_view.size and core.root_view.size.x) or (x + self.size.x)
      if tx + tw > root_w then
        tx = math.max(4 * SCALE, x - tw - 6 * SCALE)
      end
      local ty = auth_y + (cell - th) / 2
      core.root_view:defer_draw(function()
        renderer.draw_rect(tx, ty, tw, th, style.background3 or style.background)
        renderer.draw_rect(tx, ty, tw, 1, style.divider)
        renderer.draw_rect(tx, ty + th - 1, tw, 1, style.divider)
        renderer.draw_rect(tx, ty, 1, th, style.divider)
        renderer.draw_rect(tx + tw - 1, ty, 1, th, style.divider)
        renderer.draw_text(style.font, text, tx + 8 * SCALE, ty + 4 * SCALE, style.text)
      end)
    end

    local cur_tool = config.ai_sidebar and config.ai_sidebar.active_tool or "agy"
    if cur_tool == "cloud_api" then
      local auth_color = hovered and style.text or style.dim
      local icon_w = style.icon_font:get_width("\u{f084}") -- key icon
      local icon_h = style.icon_font:get_height()
      local hx = x + (self.size.x - icon_w) / 2
      local hy = auth_y + (cell - icon_h) / 2
      renderer.draw_text(style.icon_font, "\u{f084}", hx, hy, auth_color)
    elseif is_authed then
      local initial = "A"
      local cur_tool = config.ai_sidebar and config.ai_sidebar.active_tool or "agy"
      
      if cur_tool == "agy" then
        local _, ini = get_agy_account_info()
        initial = ini or "A"
      end
      if initial == "A" then
        if cur_tool == "agy" then
          local uname = os.getenv("USER") or os.getenv("USERNAME") or "A"
          initial = uname:sub(1,1):upper()
        else
          local tdef = AI_TOOLS and AI_TOOLS.get(cur_tool)
          local short = tdef and tdef.short or "AI"
          initial = short:sub(1,1):upper()
        end
      end

      -- Draw filled avatar circle (approximated with a square + corner clips)
      local avatar_size = 28 * SCALE
      local ax = x + (self.size.x - avatar_size) / 2
      local ay = auth_y + (cell - avatar_size) / 2
      local r = 6 * SCALE  -- corner clip radius
      local accent = style.accent or _COLOR_CACHE_0

      -- Main filled square
      renderer.draw_rect(ax, ay, avatar_size, avatar_size, accent)
      -- Clip corners with background color to fake circle
      local bg = style.background3 or style.background
      renderer.draw_rect(ax,                   ay,                   r, r, bg)
      renderer.draw_rect(ax + avatar_size - r, ay,                   r, r, bg)
      renderer.draw_rect(ax,                   ay + avatar_size - r, r, r, bg)
      renderer.draw_rect(ax + avatar_size - r, ay + avatar_size - r, r, r, bg)

      -- Draw the initial letter centered in the avatar
      local fw = style.font:get_width(initial)
      local fh = style.font:get_height()
      local lx = ax + (avatar_size - fw) / 2
      local ly = ay + (avatar_size - fh) / 2
      renderer.draw_text(style.font, initial, lx, ly, _COLOR_CACHE_3)
    else
      -- Not logged in: show key icon
      local auth_color = hovered and style.text or style.dim
      local icon = auth.icon
      local icon_w = style.icon_font:get_width(icon)
      local icon_h = style.icon_font:get_height()
      local hx = x + (self.size.x - icon_w) / 2
      local hy = auth_y + (cell - icon_h) / 2
      renderer.draw_text(style.icon_font, icon, hx, hy, auth_color)
    end
  end
end

function ActivityBar:on_mouse_moved(x, y)
  if not self.visible or self.size.x <= 1
     or x < self.position.x or x >= self.position.x + self.size.x
     or y < self.position.y or y >= self.position.y + self.size.y then
    if self.mouse_x or self.mouse_y or self._hover_target then
      self.mouse_x = nil
      self.mouse_y = nil
      self._hover_target = nil
      core.redraw = true
    end
    return
  end

  self.mouse_x = x
  self.mouse_y = y

  local cell = 48 * SCALE
  local auth_y_top = self.position.y + self.size.y - cell
  local items_bottom_y = self.position.y + (#self.items * cell)
  local new_hover = nil
  if y >= auth_y_top and y < self.position.y + self.size.y and auth_y_top > items_bottom_y then
    new_hover = "auth"
    core.request_cursor("hand")
  else
    local rel_y = y - self.position.y
    if y < items_bottom_y then
      local idx = math.floor(rel_y / cell) + 1
      if self.items[idx] then
        new_hover = idx
        core.request_cursor("hand")
      else
        core.request_cursor("arrow")
      end
    else
      core.request_cursor("arrow")
    end
  end
  if new_hover ~= self._hover_target then
    self._hover_target = new_hover
    core.redraw = true
  end
  return true
end

function ActivityBar:on_mouse_left()
  self.mouse_x = nil
  self.mouse_y = nil
  core.request_cursor("arrow")
  core.redraw = true
end

function ActivityBar:on_mouse_pressed(button, x, y, clicks)
  if not self.visible or self.size.x <= 1
     or x < self.position.x or x >= self.position.x + self.size.x
     or y < self.position.y or y >= self.position.y + self.size.y then
    return false
  end
  if button ~= "left" then return true end

  local cell = 48 * SCALE
  -- Auth button is drawn at the bottom: from (position.y + size.y - cell) to (position.y + size.y)
  local auth_y_top = self.position.y + self.size.y - cell
  local items_bottom_y = self.position.y + (#self.items * cell)
  if y >= auth_y_top and y < self.position.y + self.size.y and auth_y_top > items_bottom_y then
    local inst = rawget(_G, "_ag_instance")
    local email, ini, is_cli_authed = get_agy_account_info()
    local is_authed = (inst and inst.auth_status == "logged_in") or is_cli_authed
    
    local cur_tool = config.ai_sidebar and config.ai_sidebar.active_tool or "agy"
    if cur_tool == "cloud_api" then
      if inst then
        local sidebar = _G.get_sidebar_node and _G.get_sidebar_node(true)
        if not sidebar or sidebar.active_view ~= inst then
          command.perform("antigravity:toggle")
        end
        inst:submit("/api")
      end
    elseif not is_authed then
      command.perform("antigravity:auth")
    else
      command.perform("antigravity:toggle")
    end
    return true
  end
  
  -- Check regular items (drawn top-down from position.y)
  local rel_y = y - self.position.y
  if y < self.position.y + (#self.items * cell) then
    local idx = math.floor(rel_y / cell) + 1
    if self.items[idx] then
      local item = self.items[idx]
      command.perform(item.command)
      return true
    end
  end
  return true
end

local activity_bar = nil
local sidebar_node = nil

local function is_node_in_tree(root, target)
  if not root then return false end
  if root == target then return true end
  if root.type == "leaf" then return false end
  return is_node_in_tree(root.a, target) or is_node_in_tree(root.b, target)
end

local function find_sidebar_node_recursive(node)
  if not node then return nil end
  if node.type == "leaf" then
    if node.views then
      for _, view in ipairs(node.views) do
        if is_sidebar_view(view) then return node end
      end
    end
    return nil
  end
  return find_sidebar_node_recursive(node.a) or find_sidebar_node_recursive(node.b)
end

local _last_sidebar_miss_t = 0
rawset(_G, "get_sidebar_node", function(dont_create)
  if not activity_bar then return nil end
  if dont_create and not sidebar_node and not rawget(_G, "_ag_sidebar_node") then
    local now_s = system.get_time()
    if (now_s - _last_sidebar_miss_t) < 0.25 then return nil end
  end
  local ab_node = core.root_view.root_node:get_node_for_view(activity_bar)
  if not ab_node then return nil end
  
  local function apply_monkey_patch(node)
    if not node._ab_patched then
      local old_add_view = node.add_view
      node.add_view = function(self, view)
        local l = self.locked
        self.locked = nil
        old_add_view(self, view)
        self.locked = l
      end
      node._ab_patched = true
    end
    -- Ensure the active_view always has set_target_size to prevent node.lua:682 crash
    -- when user drags the resize divider on a node whose view doesn't implement it.
    if node.active_view and not node.active_view.set_target_size then
      node.active_view.set_target_size = function(self, axis, value) return true end
    end
    return node
  end
  
  if sidebar_node and is_node_in_tree(core.root_view.root_node, sidebar_node) and sidebar_node.type == "leaf" then
    return apply_monkey_patch(sidebar_node)
  end
  
  -- Also check if toggle registered a node directly
  local ag_node = rawget(_G, "_ag_sidebar_node")
  if ag_node and is_node_in_tree(core.root_view.root_node, ag_node) and ag_node.type == "leaf" then
    sidebar_node = ag_node
    return apply_monkey_patch(sidebar_node)
  end
  
  -- Zero-allocation recursive search for any existing custom sidebar node in the tree
  local found_sidebar = find_sidebar_node_recursive(core.root_view.root_node)
  
  if found_sidebar then
    sidebar_node = found_sidebar
    sidebar_node.should_show_tabs = function() return false end
    return apply_monkey_patch(sidebar_node)
  end
  
  _last_sidebar_miss_t = system.get_time()
  if dont_create then return nil end
  return nil
end)

local function init_activity_bar()
  local target_node = nil
  
  -- Find any existing custom sidebar if it is already open
  for _, view in ipairs(core.root_view.root_node:get_children()) do
    if is_sidebar_view(view) then
      target_node = core.root_view.root_node:get_node_for_view(view)
      break
    end
  end
  
  -- If no sidebar exists, safely attach directly to the primary editor node
  -- This prevents the Activity Bar from getting trapped in top/bottom/side Resource Monitors!
  if not target_node then
    target_node = core.root_view:get_primary_node()
  end
  if not target_node then return end
  
  -- Create the Activity Bar
  activity_bar = ActivityBar()
  
  -- Split the target node to place Activity Bar on its extreme RIGHT edge
  local ab_node = target_node:split("right", activity_bar, {x = true}, false)
  
  -- Because target_node was split, it was converted into an hsplit.
  -- The original contents (Editor or old sidebar) are now in target_node.a
  local sibling_node = target_node.a
  
  -- Check if the sibling node is actually a custom sidebar panel (and not the editor)
  local is_sidebar = false
  if sibling_node and sibling_node.views then
    for _, view in ipairs(sibling_node.views) do
      if is_sidebar_view(view) then
        is_sidebar = true
        break
      end
    end
  end
  
  if is_sidebar then
    sidebar_node = sibling_node
    sidebar_node.should_show_tabs = function() return false end
  else
    sidebar_node = nil
  end
end

core.add_thread(function()
  -- Wait a bit for treeview and other plugins to initialize
  while not core.root_view or not core.root_view.root_node do coroutine.yield(0.1) end
  coroutine.yield(0.1)
  init_activity_bar()
end)











-- Monkey-patch Node to fix dragging dividers when a locked, non-resizable view (like ActivityBar) is next to a resizable view (like TreeView)
local Node = require "core.node"
if not Node._ab_is_resizable_patched then
  local orig_is_resizable = Node.is_resizable
  function Node:is_resizable(axis)
    if self.type == 'leaf' then
      return orig_is_resizable(self, axis)
    else
      local a_resizable = self.a:is_resizable(axis)
      local b_resizable = self.b:is_resizable(axis)
      return a_resizable or b_resizable
    end
  end
  
  local orig_is_locked_resizable = Node.is_locked_resizable
  function Node:is_locked_resizable(axis)
    if self.type == 'leaf' then
      return orig_is_locked_resizable(self, axis)
    else
      local a_res = self.a:is_locked_resizable(axis)
      local b_res = self.b:is_locked_resizable(axis)
      return a_res or b_res
    end
  end
  
  local orig_resize = Node.resize
  function Node:resize(axis, value)
    value = math.floor(value)
    if self.type == (axis == "x" and "hsplit" or "vsplit") then
      local a_res = self.a:is_locked_resizable(axis)
      local b_res = self.b:is_locked_resizable(axis)
      if a_res or b_res then
        if a_res and b_res then
          return self.a:resize(axis, value) or self.b:resize(axis, self.size[axis] - value)
        elseif a_res then
          -- b is locked and not resizable, so subtract its size and pass to a
          local sx, sy = self.b:get_locked_size()
          local b_size = (axis == "x" and sx or sy) or self.b.size[axis]
          local ds = style.divider_size
          return self.a:resize(axis, value - (b_size or 0) - ds)
        elseif b_res then
          -- a is locked and not resizable, so subtract its size and pass to b
          local sx, sy = self.a:get_locked_size()
          local a_size = (axis == "x" and sx or sy) or self.a.size[axis]
          local ds = style.divider_size
          return self.b:resize(axis, value - (a_size or 0) - ds)
        end
      end
    end
    return orig_resize(self, axis, value)
  end
  Node._ab_is_resizable_patched = true
end
