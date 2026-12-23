-- mod-version:3
-- cursor_blink_animations.lua — Selectable cursor blink animation styles
-- Integrated into Settings -> Core -> User Interface ("Cursor Blink Animation").

local core = require "core"
local renderer = require "renderer"
local config = require "core.config"
local style = require "core.style"
local command = require "core.command"
local common = require "core.common"
local ime = require "core.ime"
local DocView = require "core.docview"

local ANIM_OPTIONS = {
  { "Classic (Snap On / Off)",       "classic" },
  { "Smooth Fade (Sine Wave)",       "smooth" },
  { "Smooth Step (Soft Dwell)",      "soft_dwell" },
  { "Expand / Shrink (Vertical)",    "expand" },
  { "Phase Wipe (Top to Bottom)",    "phase" },
  { "Neon Pulse (Glow Halo)",        "pulse" },
  { "Heartbeat (Double Flash)",      "heartbeat" },
  { "Width Breathe (Slim to Wide)",  "width_breathe" },
  { "Comet Decay (Afterglow)",       "comet" },
  { "Cyber Flicker (HUD)",           "glitch" },
}

local VALID_MODES = {}
for _, opt in ipairs(ANIM_OPTIONS) do
  VALID_MODES[opt[2]] = opt[1]
end

if config.cursor_blink_animation == nil then
  config.cursor_blink_animation = "classic"
end

-- Pre-allocated RGBA buffers to avoid per-frame GC churn while animating
local _COL_MAIN = { 255, 255, 255, 255 }
local _COL_HALO = { 255, 255, 255, 64 }

local function copy_col_alpha(dst, src, alpha_mul)
  local c = src or style.caret or style.accent or style.text
  local base_a = c[4] or 255
  dst[1] = c[1] or 255
  dst[2] = c[2] or 255
  dst[3] = c[3] or 255
  dst[4] = math.max(0, math.min(255, math.floor(base_a * common.clamp(alpha_mul, 0, 1) + 0.5)))
  return dst
end

local function tri_wave(u)
  return (u < 0.5) and (1 - u * 2) or ((u - 0.5) * 2)
end

local function ease_in_out(t)
  return t * t * (3 - 2 * t)
end

-- Mode renderers keyed by config.cursor_blink_animation
local MODE_DRAW = {
  smooth = function(x, y, cw, lh, u, base_col)
    local f = 0.5 + 0.5 * math.cos(u * math.pi * 2)
    renderer.draw_rect(x, y, cw, lh, copy_col_alpha(_COL_MAIN, base_col, f))
  end,

  soft_dwell = function(x, y, cw, lh, u, base_col)
    -- Holds crisp visibility briefly at peak/valley with smooth transitions between
    local f
    if u < 0.25 then
      f = 1.0
    elseif u < 0.5 then
      f = 1.0 - ease_in_out((u - 0.25) / 0.25)
    elseif u < 0.7 then
      f = 0.08
    else
      f = 0.08 + 0.92 * ease_in_out((u - 0.7) / 0.3)
    end
    renderer.draw_rect(x, y, cw, lh, copy_col_alpha(_COL_MAIN, base_col, f))
  end,

  expand = function(x, y, cw, lh, u, base_col)
    local f = ease_in_out(tri_wave(u))
    local h = math.max(0, math.floor(lh * f + 0.5))
    if h >= 1 then
      local cy = y + math.floor((lh - h) * 0.5)
      renderer.draw_rect(x, cy, cw, h, copy_col_alpha(_COL_MAIN, base_col, 0.35 + 0.65 * f))
    end
  end,

  phase = function(x, y, cw, lh, u, base_col)
    if u < 0.5 then
      local t = ease_in_out(u * 2)
      local h = math.max(0, math.floor(lh * (1 - t) + 0.5))
      if h >= 1 then
        renderer.draw_rect(x, y + (lh - h), cw, h, copy_col_alpha(_COL_MAIN, base_col, 1 - 0.45 * t))
      end
    else
      local t = ease_in_out((u - 0.5) * 2)
      local h = math.max(0, math.floor(lh * t + 0.5))
      if h >= 1 then
        renderer.draw_rect(x, y, cw, h, copy_col_alpha(_COL_MAIN, base_col, 0.55 + 0.45 * t))
      end
    end
  end,

  pulse = function(x, y, cw, lh, u, base_col)
    local f = 0.5 + 0.5 * math.cos(u * math.pi * 2)
    local pad_x = math.max(1, math.floor((1 + 2.5 * f) * SCALE + 0.5))
    local pad_y = math.max(1, math.floor(2 * f * SCALE + 0.5))
    if f > 0.05 then
      renderer.draw_rect(x - pad_x, y - pad_y, cw + pad_x * 2, lh + pad_y * 2,
        copy_col_alpha(_COL_HALO, base_col, 0.24 * f))
    end
    renderer.draw_rect(x, y, cw, lh, copy_col_alpha(_COL_MAIN, base_col, 0.22 + 0.78 * f))
  end,

  heartbeat = function(x, y, cw, lh, u, base_col)
    local d1 = math.min(u, 1 - u)
    local d2 = math.abs(u - 0.24)
    local beat1 = math.exp(-(d1 * d1) / 0.0045)
    local beat2 = 0.85 * math.exp(-(d2 * d2) / 0.0038)
    local f = math.max(0.12, math.min(1.0, math.max(beat1, beat2)))
    if f > 0.5 then
      local bloom = (f - 0.5) * 2
      local px = math.max(1, math.floor(2 * bloom * SCALE + 0.5))
      renderer.draw_rect(x - px, y, cw + px * 2, lh, copy_col_alpha(_COL_HALO, base_col, 0.22 * bloom))
    end
    renderer.draw_rect(x, y, cw, lh, copy_col_alpha(_COL_MAIN, base_col, f))
  end,

  width_breathe = function(x, y, cw, lh, u, base_col)
    local f = 0.5 + 0.5 * math.cos(u * math.pi * 2)
    local min_w = math.max(1, cw)
    local max_w = math.max(min_w + 2 * SCALE, min_w * 3.2)
    local w = math.floor(min_w + (max_w - min_w) * (1 - f) + 0.5)
    -- Soft translucent fill as caret widens, crisp edge when slim
    renderer.draw_rect(x, y, w, lh, copy_col_alpha(_COL_MAIN, base_col, 0.35 + 0.65 * f))
    if w > min_w then
      renderer.draw_rect(x, y, min_w, lh, copy_col_alpha(_COL_HALO, base_col, 0.90))
    end
  end,

  comet = function(x, y, cw, lh, u, base_col)
    local f
    if u < 0.08 then
      f = ease_in_out(u / 0.08)
    else
      f = math.exp(-3.6 * (u - 0.08))
    end
    f = math.max(0.06, math.min(1.0, f))
    renderer.draw_rect(x, y, cw, lh, copy_col_alpha(_COL_MAIN, base_col, f))
  end,

  glitch = function(x, y, cw, lh, u, base_col)
    -- Crisp solid rest, followed by brief deterministic HUD micro-shimmer
    local off_x = 0
    local alpha = 1.0
    if u >= 0.42 and u < 0.48 then
      alpha = 0.20
      off_x = -math.max(1, math.floor(1.5 * SCALE))
    elseif u >= 0.48 and u < 0.54 then
      alpha = 0.95
      off_x = math.max(1, math.floor(1.5 * SCALE))
    elseif u >= 0.54 and u < 0.62 then
      alpha = 0.12
    elseif u >= 0.62 and u < 0.68 then
      alpha = 0.85
    elseif u >= 0.68 and u < 0.78 then
      alpha = 0.08
    end
    if off_x ~= 0 then
      renderer.draw_rect(x + off_x, y, cw, lh, copy_col_alpha(_COL_HALO, base_col, 0.28))
    end
    renderer.draw_rect(x, y, cw, lh, copy_col_alpha(_COL_MAIN, base_col, alpha))
  end,
}

local function get_active_mode()
  local m = config.cursor_blink_animation or "classic"
  if not VALID_MODES[m] then return "classic" end
  return m
end

local orig_update = DocView.update
function DocView:update(...)
  orig_update(self, ...)
  if self == core.active_view and not self.mouse_selecting and not config.disable_blink then
    local mode = get_active_mode()
    if mode ~= "classic" and system.window_has_focus() then
      core.blink_timer = system.get_time()
      core.redraw = true
    end
  end
end

local orig_draw_overlay = DocView.draw_overlay
function DocView:draw_overlay(...)
  local mode = get_active_mode()
  if config.disable_blink or mode == "classic" or not MODE_DRAW[mode] then
    return orig_draw_overlay(self, ...)
  end

  if core.active_view == self and system.window_has_focus() then
    local minline, maxline = self:get_visible_line_range()
    local T = math.max(0.1, config.blink_period or 0.8)
    local u = ((core.blink_timer - core.blink_start) % T) / T
    local lh = self:get_line_height()
    local cw = style.caret_width or math.max(1, math.floor(2 * SCALE))
    local draw_fn = MODE_DRAW[mode]

    for _, line1, col1, line2, col2 in self.doc:get_selections() do
      if line1 >= minline and line1 <= maxline then
        if ime.editing then
          self:draw_ime_decoration(line1, col1, line2, col2)
        else
          local x, y = self:get_line_screen_position(line1, col1)
          draw_fn(x, y, cw, lh, u, style.caret)
        end
      end
    end
  end
end

-- Register dropdown in Settings -> Core -> User Interface
local ok_s, settings = pcall(require, "plugins.settings")
if ok_s and type(settings) == "table" and settings.add then
  settings.add("User Interface", {
    {
      label = "Cursor Blink Animation",
      description = "Choose blink animation style for the editor cursor (turn OFF 'Disable Cursor Blinking' above to animate).",
      path = "cursor_blink_animation",
      type = settings.type.SELECTION,
      default = "classic",
      values = ANIM_OPTIONS,
      on_apply = function(value)
        if not VALID_MODES[value] then
          config.cursor_blink_animation = "classic"
        end
        core.blink_reset()
        core.redraw = true
        if settings.ui and config.cursor_blink_animation ~= "classic" and config.disable_blink then
          core.log("Cursor Blink Animation set to '%s' — turn OFF 'Disable Cursor Blinking' in User Interface to activate.", VALID_MODES[config.cursor_blink_animation] or config.cursor_blink_animation)
        end
      end,
    },
  })
end

command.add(nil, {
  ["cursor-blink:next-animation"] = function()
    local cur = get_active_mode()
    local next_idx = 1
    for i, opt in ipairs(ANIM_OPTIONS) do
      if opt[2] == cur then
        next_idx = (i % #ANIM_OPTIONS) + 1
        break
      end
    end
    local chosen = ANIM_OPTIONS[next_idx]
    config.cursor_blink_animation = chosen[2]
    core.blink_reset()
    core.redraw = true
    core.log("Cursor Blink Animation: %s%s", chosen[1], config.disable_blink and " (disable_blink is ON)" or "")
  end,
})
