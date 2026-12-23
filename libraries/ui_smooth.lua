-- Shared lightweight UI smoothness, geometry, and UTF-8 text helpers.
local core = require "core"
local style = require "core.style"
local renderer = require "renderer"

local M = {}

local _TRUNC_CACHE = setmetatable({}, { __mode = "k" })

--- Exponential dt-independent smoothing step; snaps within snap_eps (default 0.25) so idle redraws stop.
function M.lerp(cur, target, dt, speed, snap_eps)
  if cur == nil then return target or 0 end
  if target == nil then return cur end
  local diff = target - cur
  if math.abs(diff) <= (snap_eps or 0.25) then
    return target, false
  end
  local clamped_dt = math.min(math.max(dt or 0.016, 0.001), 0.05)
  local alpha = 1 - math.exp(-(speed or 18) * clamped_dt)
  return cur + diff * alpha, true
end

--- Draw crisp 1px (or thickness) rectangle outline without filling the interior.
function M.draw_outline(x, y, w, h, color, thickness)
  if not color or w <= 0 or h <= 0 then return end
  local t = thickness or math.max(1, math.floor(1 * (SCALE or 1)))
  renderer.draw_rect(x, y, w, t, color)
  renderer.draw_rect(x, y + h - t, w, t, color)
  renderer.draw_rect(x, y + t, t, math.max(0, h - t * 2), color)
  renderer.draw_rect(x + w - t, y + t, t, math.max(0, h - t * 2), color)
end

--- UTF-8-safe binary-search string truncation with memoization by (font, text, max_w).
--- Accepts (font, text, max_w) as well as legacy swapped (text, font, max_w).
function M.truncate_utf8(font, text, max_w)
  if type(font) == "string" and type(text) ~= "string" and text ~= nil then
    font, text = text, font
  end
  if not text or text == "" then return "" end
  text = tostring(text)
  if not font or type(font) == "string" or not max_w or max_w <= 0 then return "" end
  local fcache = _TRUNC_CACHE[font]
  if not fcache then
    fcache = { _count = 0 }
    _TRUNC_CACHE[font] = fcache
  end
  local mw = math.floor(max_w)
  local key = text .. "\0" .. tostring(mw)
  local hit = fcache[key]
  if hit ~= nil then return hit end

  if font:get_width(text) <= max_w then
    if fcache._count > 800 then
      fcache = { _count = 0 }
      _TRUNC_CACHE[font] = fcache
    end
    fcache[key] = text
    fcache._count = fcache._count + 1
    return text
  end

  local ell = "..."
  local ew = font:get_width(ell)
  local avail = max_w - ew
  if avail <= 0 then return ell end

  -- Collect UTF-8 byte offsets so we never split mid-codepoint
  local offsets = { 0 }
  local i, len = 1, #text
  while i <= len do
    local b = text:byte(i)
    local step = 1
    if b >= 240 then step = 4
    elseif b >= 224 then step = 3
    elseif b >= 192 then step = 2 end
    i = math.min(len + 1, i + step)
    offsets[#offsets + 1] = i - 1
  end

  local lo, hi, best = 1, #offsets, 1
  while lo <= hi do
    local mid = math.floor((lo + hi) / 2)
    local sub = text:sub(1, offsets[mid])
    if font:get_width(sub) <= avail then
      best = mid
      lo = mid + 1
    else
      hi = mid - 1
    end
  end
  local res = text:sub(1, offsets[best]):gsub("%s+$", "") .. ell
  if fcache._count > 800 then
    fcache = { _count = 0 }
    _TRUNC_CACHE[font] = fcache
  end
  fcache[key] = res
  fcache._count = fcache._count + 1
  return res
end

--- Update cached blended RGBA table in-place (zero allocation when base colors unchanged).
function M.fill_alpha(dst, base, alpha)
  local b = base or style.text
  dst[1] = b[1] or 200
  dst[2] = b[2] or 200
  dst[3] = b[3] or 200
  dst[4] = alpha or 255
  return dst
end

return M
