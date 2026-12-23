-- mod-version:3
-- Optional Theme FX UI polish for futuristic Stark HUD & Mythic Norse themes.
-- Driven purely by `style.theme_fx` metadata defined in themes; zero idle loops or bloat.

local core      = require "core"
local config    = require "core.config"
local common    = require "core.common"
local command   = require "core.command"
local style     = require "core.style"
local DocView   = require "core.docview"
local EmptyView = require "core.emptyview"

config.plugins.theme_fx = common.merge({
  enabled = true,
  config_spec = {
    name = "Theme FX",
    {
      label       = "Enable Futuristic / Mythic UI Accents",
      description = "Draws sleek HUD corner reticles, Norse chiseled inlays, and theme badge for themed palettes.",
      path        = "enabled",
      type        = "toggle",
      default     = true,
    }
  }
}, config.plugins.theme_fx)

local _COL_CACHE = {}
local _SUB_FONT_CACHE = setmetatable({}, { __mode = "v" })
local function with_alpha(col, a)
  if type(col) ~= "table" then return nil end
  local r, g, b = col[1] or 255, col[2] or 255, col[3] or 255
  local k = r .. ":" .. g .. ":" .. b .. ":" .. a
  local cached = _COL_CACHE[k]
  if not cached then
    cached = { r, g, b, a }
    _COL_CACHE[k] = cached
  end
  return cached
end

local function draw_corner_arm(cx, cy, sx, sy, len, t, arm_col, vertex_col)
  local kx = (sx > 0) and cx or (cx - t)
  local ky = (sy > 0) and cy or (cy - t)
  renderer.draw_rect(kx, ky, t, t, vertex_col or arm_col)

  local hlen = math.max(1, len - t)
  local hx = (sx > 0) and (cx + t) or (cx - len)
  renderer.draw_rect(hx, ky, hlen, t, arm_col)

  local vlen = math.max(1, len - t)
  local vy = (sy > 0) and (cy + t) or (cy - len)
  renderer.draw_rect(kx, vy, t, vlen, arm_col)
end

local function draw_corner_hud(x, y, w, h, fx)
  if w < 140 * SCALE or h < 90 * SCALE then return end
  local t     = math.max(2, math.floor(2 * SCALE))
  local t_in  = math.max(1, math.floor(1 * SCALE))
  local L     = math.floor(18 * SCALE)
  local off   = t + math.floor(3 * SCALE)
  local L_in  = math.floor(9 * SCALE)
  local m     = math.floor(3 * SCALE)
  local pip   = math.floor(4 * SCALE)
  local gap   = math.floor(4 * SCALE)

  local c1    = with_alpha(fx.primary or style.accent, fx.variant == "light" and 165 or 155)
  local c2    = with_alpha(fx.secondary or style.caret, fx.variant == "light" and 155 or 140)
  local c3    = with_alpha(fx.tertiary or fx.primary, fx.variant == "light" and 145 or 135)
  local c_dim = with_alpha(fx.primary or style.accent, fx.variant == "light" and 85 or 75)
  if not c1 or not c2 then return end

  local corners = {
    { cx = x + m,     cy = y + m,     sx =  1, sy =  1 }, -- TL
    { cx = x + w - m, cy = y + m,     sx = -1, sy =  1 }, -- TR
    { cx = x + m,     cy = y + h - m, sx =  1, sy = -1 }, -- BL
    { cx = x + w - m, cy = y + h - m, sx = -1, sy = -1 }, -- BR
  }

  if fx.family == "ironman" then
    for _, cn in ipairs(corners) do
      -- Outer Stark L-frame with gold corner lock + cleanly spaced inner HUD hairline
      draw_corner_arm(cn.cx, cn.cy, cn.sx, cn.sy, L, t, c1, c2)
      draw_corner_arm(cn.cx + cn.sx * off, cn.cy + cn.sy * off, cn.sx, cn.sy, L_in, t_in, c2, c1)
    end

    -- Top-left Stark targeting telemetry pips (strictly outside L + gap)
    renderer.draw_rect(x + m + L + gap, y + m, pip + 2 * SCALE, t, c2)
    renderer.draw_rect(x + m + L + gap * 2 + pip + 2 * SCALE, y + m, math.max(2, math.floor(2 * SCALE)), t, c3 or c1)

    -- Top-right descending Arc telemetry meter (3 cleanly separated bars)
    local tr_bx = x + w - m - L - gap
    renderer.draw_rect(tr_bx - 5 * SCALE,  y + m, 5 * SCALE, t, c1)
    renderer.draw_rect(tr_bx - 11 * SCALE, y + m, 4 * SCALE, t, c2)
    renderer.draw_rect(tr_bx - 16 * SCALE, y + m, 3 * SCALE, t, c3 or c_dim)

    -- Bottom-left micro scan-tick & Bottom-right status duo pips
    renderer.draw_rect(x + m + L + gap, y + h - m - t, pip, t, c2)
    renderer.draw_rect(x + w - m - L - gap - pip, y + h - m - t, pip, t, c2)
    renderer.draw_rect(x + w - m - L - gap * 2 - pip * 2, y + h - m - t, pip, t, c3 or c1)
  elseif fx.family == "norse" then
    for _, cn in ipairs(corners) do
      -- Carved Nordic corner frame with Bifrost keystone + stepped inner rune inlay
      draw_corner_arm(cn.cx, cn.cy, cn.sx, cn.sy, L, t, c2, c3 or c1)
      draw_corner_arm(cn.cx + cn.sx * off, cn.cy + cn.sy * off, cn.sx, cn.sy, L_in, t_in, c1, c2)
    end

    -- Top-left twin rune pips
    renderer.draw_rect(x + m + L + gap, y + m, pip, t, c1)
    renderer.draw_rect(x + m + L + gap * 2 + pip, y + m, math.max(2, math.floor(2 * SCALE)), t, c3 or c2)

    -- Top-right 4-step Bifrost spectrum bar
    local bf_cols = { c1, c2, c3 or c1, c_dim }
    local step_w = pip + math.floor(3 * SCALE)
    for i, bcol in ipairs(bf_cols) do
      local bx = x + w - m - L - gap - (i - 1) * step_w - pip
      renderer.draw_rect(bx, y + m, pip, t, bcol)
    end

    -- Bottom-left & Bottom-right symmetrical rune inlays
    renderer.draw_rect(x + m + L + gap, y + h - m - t, pip, t, c3 or c1)
    renderer.draw_rect(x + w - m - L - gap - pip, y + h - m - t, pip, t, c1)
  end
end

-- Active pane sleek HUD / Rune corner accents
local old_docview_draw = DocView.draw
function DocView:draw(...)
  old_docview_draw(self, ...)
  if config.plugins.theme_fx.enabled == false then return end
  local fx = style.theme_fx
  if not fx or core.active_view ~= self then return end
  core.push_clip_rect(self.position.x, self.position.y, self.size.x, self.size.y)
  draw_corner_hud(self.position.x, self.position.y, self.size.x, self.size.y, fx)
  core.pop_clip_rect()
end

-- Thematic header badge & geometric emblem on EmptyView
local old_empty_draw = EmptyView.draw
function EmptyView:draw(...)
  old_empty_draw(self, ...)
  if config.plugins.theme_fx.enabled == false then return end
  local fx = style.theme_fx
  if not fx or not self.size or self.size.y < 180 * SCALE then return end

  local sa_cfg = config.plugins and config.plugins.splash_art
  local borderless = sa_cfg and sa_cfg.border_style == "borderless"

  core.push_clip_rect(self.position.x, self.position.y, self.size.x, self.size.y)
  if not borderless then
    draw_corner_hud(self.position.x, self.position.y, self.size.x, self.size.y, fx)
  end

  local sub = fx.subtitle
  if sub and sub ~= "" then
    local f = style.font
    local tw = f:get_width(sub)
    local tx = self.position.x + math.floor((self.size.x - tw) / 2)
    local ty = self.position.y + math.floor(16 * SCALE)
    local c1 = with_alpha(fx.primary or style.accent, fx.variant == "light" and 190 or 180)
    local c2 = with_alpha(fx.secondary or style.text, fx.variant == "light" and 180 or 165)
    local c3 = with_alpha(fx.tertiary or fx.primary or style.dim, fx.variant == "light" and 115 or 100)

    -- Left & right stepped segmented ornamental pips around thematic header (skipped in borderless mode)
    if not borderless then
      local space = math.floor((self.size.x - tw) * 0.25)
      if space > 18 * SCALE then
        local t = math.max(1, math.floor(1.5 * SCALE))
        local gap = math.floor(5 * SCALE)
        local ly = ty + math.floor(f:get_height() / 2)
        local s1 = math.min(18 * SCALE, math.floor(space * 0.42))
        local s2 = math.max(3 * SCALE, math.floor(s1 * 0.48))
        local pip = math.max(2, math.floor(3 * SCALE))
        -- Left wing (tapered inward toward text)
        local lx = tx - math.floor(10 * SCALE)
        renderer.draw_rect(lx - s1, ly, s1, t, c1)
        renderer.draw_rect(lx - s1 - gap - s2, ly, s2, t, c2)
        renderer.draw_rect(lx - s1 - gap * 2 - s2 - pip, ly, pip, t, c3 or c1)
        -- Right wing
        local rx = tx + tw + math.floor(10 * SCALE)
        renderer.draw_rect(rx, ly, s1, t, c1)
        renderer.draw_rect(rx + s1 + gap, ly, s2, t, c2)
        renderer.draw_rect(rx + s1 + gap * 2 + s2, ly, pip, t, c3 or c1)
      end
    end
    renderer.draw_text(f, sub, tx, ty, c2)
  end
  core.pop_clip_rect()
end

command.add(nil, {
  ["theme-fx:toggle"] = function()
    config.plugins.theme_fx.enabled = not (config.plugins.theme_fx.enabled ~= false)
    core.log("Theme FX visual accents: %s", config.plugins.theme_fx.enabled and "ENABLED" or "DISABLED")
    core.redraw = true
  end,
})

return {
  draw_corner_hud = draw_corner_hud,
}
