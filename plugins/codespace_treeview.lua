-- mod-version:3
-- Virtual Treeview for GitHub Codespaces
-- Uses VFS to display remote files without local shadow directories

local core = require "core"
local common = require "core.common"
local config = require "core.config"
local style = require "core.style"
local command = require "core.command"
local keymap = require "core.keymap"
local View = require "core.view"

-- Lazy load VFS to avoid circular dependency
local VFS = nil
local function get_vfs()
  if not VFS then
    local ok, vfs = pcall(require, "plugins.virtual_codespace_fs")
    if ok then
      VFS = vfs
    end
  end
  return VFS
end

local TreeView = View:extend()

function TreeView:new()
  TreeView.super.new(self)
  self.name = "codespace_treeview"
  self.cache = {}
  self.root = nil
  self.expanded = {}
  self.selected = {}
end

-- Lazy load directory contents
local function get_directory_contents(path)
  local vfs = get_vfs()
  if not vfs or not vfs.active then return {} end
  
  -- Check VFS cache first
  local cached = vfs.cache.directories[path]
  if cached and cached.entries then
    return cached.entries
  end
  
  -- Request from VFS (this will cache it)
  local entries = vfs.readdir(path)
  if entries then
    return entries
  end
  
  return {}
end

-- Toggle directory expansion
function TreeView:toggle(path)
  if not path then return end
  
  self.expanded[path] = not self.expanded[path]
  
  if self.expanded[path] then
    -- Pre-fetch contents when expanding
    core.add_thread(function()
      get_directory_contents(path)
      core.redraw = true
    end)
  end
  
  core.redraw = true
end

-- Draw a single tree item (NEVER invoke network/disk readdir from draw)
local function draw_item(self, path, depth, x, y, w, h, is_dir)
  local vfs = get_vfs()
  if not vfs or not vfs.active then return false end

  -- Convert path to relative cleanly without pattern-escaping pitfalls
  local rel_path = path
  if vfs.local_dir and path:sub(1, #vfs.local_dir) == vfs.local_dir then
    rel_path = path:sub(#vfs.local_dir + 1)
  end
  local name = rel_path:match("[^/\\]+$") or rel_path

  -- Draw selection indicator behind text
  if self.selected and self.selected[path] then
    renderer.draw_rect(x, y, w, h, style.selection)
  end

  -- Draw expand/collapse icon (use caller's entry.type instead of readdir during draw!)
  local icon = is_dir and (self.expanded[path] and "▼" or "▶") or " "
  renderer.draw_text(style.code_font, icon, x + depth * 20 * SCALE, y, style.dim)

  -- Draw file name
  local name_x = x + (depth + 1) * 20 * SCALE
  renderer.draw_text(style.code_font, name, name_x, y, style.text)

  return true
end

-- Draw the entire tree
function TreeView:draw()
  local vfs = get_vfs()
  if not vfs or not vfs.active then return end

  self:draw_background(style.background2)
  local x, y = self.position.x, self.position.y
  local w, h = self.size.x, self.size.y
  local y_bot = y + h
  core.push_clip_rect(x, y, w, h)

  local line_h = style.code_font:get_height()
  local current_y = y - (self.scroll and self.scroll.y or 0)

  -- Draw root
  if current_y + line_h >= y and current_y < y_bot then
    draw_item(self, vfs.local_dir, 0, x, current_y, w, line_h, true)
  end
  current_y = current_y + line_h

  -- Recursively draw expanded directories using cache only
  local function draw_recursive(path, depth)
    if current_y >= y_bot then return end

    local cached = vfs.cache and vfs.cache.directories and vfs.cache.directories[path]
    local entries = cached and cached.entries
    if not entries then return end

    for _, entry in ipairs(entries) do
      if current_y >= y_bot then break end
      local child_path = path .. PATHSEP .. entry.name
      local entry_is_dir = (entry.type == "dir")
      if current_y + line_h >= y then
        draw_item(self, child_path, depth + 1, x, current_y, w, line_h, entry_is_dir)
      end
      current_y = current_y + line_h
      if entry_is_dir and self.expanded[child_path] then
        draw_recursive(child_path, depth + 1)
      end
    end
  end

  if self.expanded[vfs.local_dir] then
    draw_recursive(vfs.local_dir, 0)
  end

  core.pop_clip_rect()
end

-- Handle mouse clicks
function TreeView:on_mouse_pressed(button, x, y, clicks)
  local vfs = get_vfs()
  if not vfs or not vfs.active then return false end
  if x < self.position.x or x >= self.position.x + self.size.x
     or y < self.position.y or y >= self.position.y + self.size.y then
    return false
  end
  local caught = TreeView.super.on_mouse_pressed(self, button, x, y, clicks)
  if caught then return true end
  
  if button == "left" and clicks == 1 then
    -- Find which item was clicked
    local line_h = style.code_font:get_height()
    local current_y = self.position.y - (self.scroll and self.scroll.y or 0)
    
    -- Root hit detection
    if y >= current_y and y < current_y + line_h then
      self:toggle(vfs.local_dir)
      return true
    end
    current_y = current_y + line_h
    
    -- Recursively check children
    local function check_recursive(path, depth, cy)
      local entries = get_directory_contents(path)
      if not entries then return cy, false end
      
      for _, entry in ipairs(entries) do
        local child_path = path .. PATHSEP .. entry.name
        if y >= cy and y < cy + line_h then
          self:toggle(child_path)
          return cy + line_h, true
        end
        cy = cy + line_h
        
        if entry.type == "dir" and self.expanded[child_path] then
          local found
          cy, found = check_recursive(child_path, depth + 1, cy)
          if found then return cy, true end
        end
      end
      
      return cy, false
    end
    
    if self.expanded[vfs.local_dir] then
      local _, found = check_recursive(vfs.local_dir, 0, current_y)
      if found then return true end
    end
  end
  
  return true
end

-- Handle keyboard navigation
function TreeView:on_keypressed(key)
  local vfs = get_vfs()
  if not vfs or not vfs.active then return false end
  
  if key == "up" or key == "down" then
    -- Navigate through items (simplified)
    return true
  elseif key == "return" or key == "enter" then
    -- Open selected file
    for path, selected in pairs(self.selected) do
      if selected then
        command.perform("core:open-file", path)
        break
      end
    end
    return true
  end
  
  return false
end

-- Create the treeview widget
local function new_treeview()
  local treeview = TreeView()
  treeview.size.x = 200 * SCALE
  return treeview
end

-- Register command to show codespace treeview
command.add(nil, {
  ["codespaces:show-treeview"] = function()
    local vfs = get_vfs()
    if not vfs or not vfs.active then
      core.log_quiet("No active codespace connection")
      return
    end
    
    local treeview = new_treeview()
    core.root_view:get_active_node():add_view(treeview)
  end
})

return TreeView