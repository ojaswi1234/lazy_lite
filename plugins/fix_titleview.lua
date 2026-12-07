-- mod-version:3
-- Fixes Lite-XL native titleview control buttons having dead-zones,
-- prevents button hitbox collisions, and guarantees zero text overlap
-- across window title, resource monitor charts, and window controls.

local TitleView = require "core.titleview"
local core = require "core"
local style = require "core.style"
local command = require "core.command"
local config = require "core.config"
local system = require "system"

-- 1. Precision hit-testing for window control buttons (no dead-zones, zero boundary theft)
function TitleView:on_mouse_moved(px, py, ...)
  if not self.visible or self.size.y == 0 then
    self.hovered_item = nil
    return
  end
  TitleView.super.on_mouse_moved(self, px, py, ...)
  local prev = self.hovered_item
  self.hovered_item = nil
  for item, x, y, w, h in self:each_control_item() do
    -- Accurately partition spacing so each button owns [x - w*0.5, x + w*1.5)
    if px >= x - w * 0.5 and px < x + w * 1.5 and py >= self.position.y and py <= self.position.y + self.size.y then
      self.hovered_item = item
      core.request_cursor("arrow")
      break
    end
  end
  if self.hovered_item ~= prev then
    core.redraw = true
  end
end

function TitleView:on_mouse_pressed(button, x, y, clicks)
  if not self.visible or self.size.y == 0 then return false end
  local caught = TitleView.super.on_mouse_pressed(self, button, x, y, clicks)
  if caught then return true end
  if button == "left" then
    for item, bx, by, bw, bh in self:each_control_item() do
      if x >= bx - bw * 0.5 and x < bx + bw * 1.5 and y >= self.position.y and y <= self.position.y + self.size.y then
        item.action()
        return true
      end
    end
    if clicks == 2 then
      local mode = system.get_window_mode()
      if mode == "maximized" then
        system.set_window_mode("normal")
      else
        system.set_window_mode("maximized")
      end
      return true
    end
  end
  return true
end

-- Clear hover state immediately when mouse exits title view to prevent stuck hover or accidental clicks
function TitleView:on_mouse_left()
  local had_hover = (self.hovered_item ~= nil)
  TitleView.super.on_mouse_left(self)
  self.hovered_item = nil
  if had_hover then
    core.redraw = true
  end
end

-- 2. Prevent window title text from overlapping resource monitor and window control buttons
local old_draw_window_title = TitleView.draw_window_title
function TitleView:draw_window_title()
  local icon_w = style.icon_font:get_width("_")
  local controls_width = (icon_w + icon_w) * 3 + icon_w
  local res_mon_w = 0
  if package.loaded["plugins.resource_monitor"] then
    res_mon_w = (core.active_codespace ~= nil) and (360 * SCALE) or (240 * SCALE)
  end
  local max_title_w = math.max(60 * SCALE, self.size.x - controls_width - res_mon_w - style.padding.x * 2)

  local ox, oy = self:get_content_offset()
  local x, y = ox + style.padding.x, oy + style.padding.y

  core.push_clip_rect(x, oy, max_title_w, self.size.y)
  old_draw_window_title(self)
  core.pop_clip_rect()
end

-- 3. Override fullscreen toggle to keep the title bar visible
command.add(nil, {
  ["core:toggle-fullscreen"] = function()
    local is_fullscreen = (core.window_mode == "fullscreen" or system.get_window_mode() == "fullscreen")
    if is_fullscreen then
      system.set_window_mode("normal")
      core.show_title_bar(config.borderless)
      core.title_view:configure_hit_test(config.borderless)
    else
      system.set_window_mode("fullscreen")
      -- Keep the title bar visible instead of hiding it!
      core.show_title_bar(true)
      core.title_view:configure_hit_test(true)
    end
  end
})
