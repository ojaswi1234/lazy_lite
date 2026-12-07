-- mod-version:3
local core = require "core"

-- [AUTO-GENERATED CACHED COLORS FOR GC OPTIMIZATION]
local _COLOR_CACHE_0 = {0,0,0,0}
local style = require "core.style"
local Node = require "core.node"
local DocView = require "core.docview"
-- Helper to check if a node contains an editor (DocView) and NOT a terminal or treeview
local function is_editor_leaf(node)
  if node.type ~= "leaf" then return false end
  local has_doc = false
  for _, view in ipairs(node.views) do
    if view:is(DocView) then has_doc = true end
    if view.get_name then
      local name = view:get_name()
      if name == "Terminal" or name == "Antigravity" or name == "Tree" then return false end
    end
  end
  return has_doc
end

local function check_boundary_leaves_editor(node, split_type, side)
  if node.type == "leaf" then return is_editor_leaf(node) end
  if node.type == split_type then
    if side == "left" or side == "top" then
      return check_boundary_leaves_editor(node.a, split_type, side)
    else
      return check_boundary_leaves_editor(node.b, split_type, side)
    end
  else
    return check_boundary_leaves_editor(node.a, split_type, side) and check_boundary_leaves_editor(node.b, split_type, side)
  end
end

local function is_editor_split_boundary(node)
  if node.type == "leaf" then return false end
  local split_type = node.type
  local is_a_editor = check_boundary_leaves_editor(node.a, split_type, split_type == "hsplit" and "right" or "bottom")
  if not is_a_editor then return false end
  return check_boundary_leaves_editor(node.b, split_type, split_type == "hsplit" and "left"  or "top")
end

local GAP_SIZE = 12
local BASE_DIVIDER_SIZE = style.divider_size or 1

local function get_cached_editor_split(node)
  if not node or node.type == "leaf" then return false end
  local a_av = node.a and node.a.active_view
  local b_av = node.b and node.b.active_view
  local sig_a = node.a and (tostring(node.a) .. ":" .. tostring(a_av) .. ":" .. tostring(node.a.views and #node.a.views or 0)) or ""
  local sig_b = node.b and (tostring(node.b) .. ":" .. tostring(b_av) .. ":" .. tostring(node.b.views and #node.b.views or 0)) or ""
  local sig = node.type .. "|" .. sig_a .. "|" .. sig_b
  if node._split_sig == sig and node._is_editor_split ~= nil then
    return node._is_editor_split
  end
  node._split_sig = sig
  node._is_editor_split = is_editor_split_boundary(node)
  return node._is_editor_split
end

local old_update_layout = Node.update_layout
function Node:update_layout(...)
  if self.type == "leaf" then
    return old_update_layout(self, ...)
  end

  local is_editor_split = get_cached_editor_split(self)

  local old_size = style.divider_size
  -- style.divider_size is already pre-scaled by SCALE in core.style
  style.divider_size = is_editor_split and (GAP_SIZE * SCALE) or BASE_DIVIDER_SIZE

  old_update_layout(self, ...)

  style.divider_size = old_size
end

local old_get_divider_rect = Node.get_divider_rect
function Node:get_divider_rect(...)
  local is_editor_split = (self.type ~= "leaf") and get_cached_editor_split(self) or false

  local old_size = style.divider_size
  if is_editor_split then
    style.divider_size = GAP_SIZE * SCALE
  end

  local x, y, w, h = old_get_divider_rect(self, ...)

  style.divider_size = old_size
  return x, y, w, h
end

local old_draw = Node.draw
function Node:draw(...)
  if self.type ~= "leaf" and get_cached_editor_split(self) then
    -- Draw clean gap with subtle centered 1px hairline WITHOUT overriding style.divider during propagate()
    -- so split panes preserve their tab bar dividers and active tab outlines cleanly.
    local x, y, w, h = self:get_divider_rect()
    renderer.draw_rect(x, y, w, h, style.background or _COLOR_CACHE_0)
    local hairline = (style.mossy and style.mossy.border) or style.divider or _COLOR_CACHE_0
    local thick = math.max(1, math.floor(1 * SCALE))
    if self.type == "hsplit" then
      renderer.draw_rect(x + math.floor((w - thick) * 0.5), y, thick, h, hairline)
    else
      renderer.draw_rect(x, y + math.floor((h - thick) * 0.5), w, thick, hairline)
    end
    return self:propagate("draw")
  end
  return old_draw(self, ...)
end
