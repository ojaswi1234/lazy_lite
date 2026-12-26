
-- [AUTO-GENERATED CACHED COLORS FOR GC OPTIMIZATION]
local _COLOR_CACHE_0 = {142, 186, 43, 255}
local _COLOR_CACHE_1 = { 200, 60, 60, 255 }
local _COLOR_CACHE_2 = { 80, 80, 80, 255 }
local _COLOR_CACHE_3 = { 95, 140, 50, 255 }
local _COLOR_CACHE_4 = { 170, 56, 59, 255 }
local _COLOR_CACHE_5 = {255, 100, 100, 40}
local _COLOR_CACHE_6 = { 180, 180, 180, 255 }
local _COLOR_CACHE_7 = { 160, 80, 80, 180 }
local _COLOR_CACHE_8 = { 100, 150, 255, 255 }
local _COLOR_CACHE_9 = {0,0,0,180}
local _COLOR_CACHE_10 = {255, 255, 255, 10}
local _COLOR_CACHE_11 = { 120, 120, 120, 110 }
local _COLOR_CACHE_12 = {255,100,100,255}
local _COLOR_CACHE_13 = {0,0,0,255}
local _COLOR_CACHE_14 = {255, 100, 100, 255}
local _COLOR_CACHE_15 = { 100, 255, 100, 255 }
local _COLOR_CACHE_16 = { 70, 140, 220, 255 }
local _COLOR_CACHE_17 = { 60, 110, 180, 90 }
local _COLOR_CACHE_18 = {200, 100, 100, 255}
local _COLOR_CACHE_19 = { 95, 185, 85, 255 }
local _COLOR_CACHE_20 = { 255,255,255,255 }
local _COLOR_CACHE_21 = { 0,0,0,255 }
local _COLOR_CACHE_22 = {0,0,0,0}
local _COLOR_CACHE_23 = {0,0,0,150}
local _COLOR_CACHE_24 = {200,200,200,255}
local _COLOR_CACHE_25 = { 255, 100, 100, 255 }
local _COLOR_CACHE_26 = {220,60,60,255}
local _COLOR_CACHE_27 = { 255, 255, 255, 255 }
local ui_s = require "libraries.ui_smooth"
local _ok_vh, ag_voice_helpers = pcall(require, "plugins.ag_modules.ag_voice_helpers")
if not _ok_vh then ag_voice_helpers = nil end
local _ok_ir, ag_interview_room = pcall(require, "plugins.ag_modules.ag_interview_room")
if not _ok_ir then ag_interview_room = nil end
local _ok_lcb, ag_leetcode_bridge = pcall(require, "plugins.ag_modules.ag_leetcode_bridge")
if not _ok_lcb then ag_leetcode_bridge = nil end
local _C_AUTO_STOP_BG = { 102, 40, 40, 255 }
local _C_AUTO_STOP_FG = { 251, 73, 52, 255 }
local _C_AUTOPILOT_BG = { 45, 90, 56, 255 }
local _C_AUTOPILOT_FG = { 184, 187, 38, 255 }
local _C_READONLY_BG  = { 107, 78, 38, 255 }
local _C_READONLY_FG  = { 250, 189, 47, 255 }
local _C_SEND_STOP_HV = { 242, 99, 99, 255 }
local _C_SEND_STOP_ID = { 217, 76, 76, 255 }
local _C_IMG_RECT_PX  = { 0, 0, 0, 255 }
local _C_SCROLL_THUMB = { 120, 120, 130, 120 }
local _C_GEN_ACC_FG   = { 120, 225, 140, 255 }
local _C_GEN_ACC_BD   = { 70, 175, 95, 255 }
local _C_GEN_REJ_FG   = { 245, 115, 115, 255 }
local _C_GEN_REJ_BD   = { 180, 75, 75, 255 }
local _C_CHIP_DIR_BG  = { 40, 62, 52, 235 }
local _C_CHIP_IMG_BG  = { 38, 56, 74, 235 }
local _C_CHIP_IMG_BD  = { 110, 210, 255, 255 }
local _C_CHIP_IMG_FG  = { 150, 225, 255, 255 }
local _C_CHIP_DEL_HV  = { 251, 73, 52, 255 }
local _C_VOICE_PH     = { 224, 108, 117, 255 }
local _C_BORDER_DIV   = { 128, 128, 128, 120 }
local _C_TAB_PILL_BG  = { 142, 186, 43, 35 }
local _COLOR_CACHE_28 = {200, 50, 50, 255}
local _COLOR_CACHE_29 = { 0, 50, 150, 255 }
local _COLOR_CACHE_30 = {84, 52, 20, 255}
local _COLOR_CACHE_31 = {112, 150, 30, 255}
local _COLOR_CACHE_32 = { 0, 0, 0, 255 }
local _COLOR_CACHE_33 = {255,255,255,255}
-- mod-version:3
-- Antigravity AI Sidebar — modern chat UI, Ctrl+Shift+A
-- Size-animation toggle (same pattern as built-in treeview).
-- Multi-tool support: detects installed AI CLIs and routes through each tool's interface.

local core    = require "core"
-- Load tool registry (provides REGISTRY, detect_all, get, get_detected)
local AI_TOOLS = (function()
  local ok, m = pcall(require, "plugins.ai_tool_registry")
  if ok then return m end
  -- Graceful degradation: return a minimal stub so the sidebar still works
  return {
    REGISTRY = {},
    detect_all = function() return {} end,
    get = function() return nil end,
    get_detected = function() return {} end,
  }
end)()
local config  = require "core.config"
local style   = require "core.style"
local tokenizer = require "core.tokenizer"
local syntax  = require "core.syntax"

-- Auto-cleanup orphaned tempfiles from previous sessions
pcall(function()
  local tmp_dir = USERDIR .. PATHSEP .. "tempfiles"
  local now = os.time()
  for _, file in ipairs(system.list_dir(tmp_dir) or {}) do
    local fpath = tmp_dir .. PATHSEP .. file
    if file:match("^pasted_text_.*%.txt$") then
      os.remove(fpath)
    elseif file:match("^prompt_.*%.txt$")
        or file:match("^turn_.*%.json$")
        or file:match("^img_embed_.*%.txt$")
        or file:match("^agent_req_.*%.json$")
        or file:match("^agent_resp_.*%.json$") then
      local info = system.get_file_info(fpath)
      if info and info.modified and (now - info.modified) > 3600 then
        os.remove(fpath)
      end
    end
  end
end)

-- Kill orphaned voice bridge processes left behind by previous Lite XL sessions
-- or plugin reloads. Orphans keep the microphone/Audio session alive and break
-- STT/TTS for the new instance ("listening" shows but nothing is captured).
local function kill_orphan_voice_procs()
  if PLATFORM ~= "Windows" then return end
  -- Single PowerShell CIM call (replaces 3 concurrent WMI storms) and only kills
  -- processes older than 5 seconds so a freshly launched mic/TTS bridge is never killed.
  pcall(function()
    process.start({
      "powershell", "-NoProfile", "-NonInteractive", "-Command",
      "$cutoff = (Get-Date).AddSeconds(-5); " ..
      "Get-CimInstance Win32_Process -Filter \"Name='python.exe' OR Name='powershell.exe'\" | " ..
      "Where-Object { $_.CreationDate -lt $cutoff -and ($_.CommandLine -like '*voice_typing_bridge.py*' -or $_.CommandLine -like '*voice_tts_bridge.py*' -or $_.CommandLine -like '*voice_win_speech.ps1*') } | " ..
      "ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }"
    }, { stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD })
  end)
end
kill_orphan_voice_procs()

local function graceful_kill(p)
  if not p then return end
  pcall(function() p:write("KILL\n") end)
  core.add_thread(function()
    coroutine.yield(0.1)
    pcall(function() p:terminate() end)
  end)
end

local command = require "core.command"
local keymap  = require "core.keymap"
local View    = require "core.view"

-- Monkey-patch View to provide a default set_target_size for all views (like EmptyView).
-- This prevents the node.lua:682 crash when resizing a locked node that became empty.
if not View.set_target_size then
  function View:set_target_size(axis, value) return false end
end

local common  = require "core.common"
local process = require "process"
local system  = require "system"

-- ── Dynamic contrast helpers (same system as mossy_statusbar / mossy_treeview) ─
local function lum(r, g, b) return r*0.299 + g*0.587 + b*0.114 end

-- Load shared LaTeX / math symbol compiler
local ok_math_renderer, math_renderer = pcall(require, "libraries.math_renderer")
if not ok_math_renderer then math_renderer = nil end

-- ── Emoji & Math-Symbol-aware rendering ───────────────────────────────────────
-- Lite XL's default UI/mono fonts (FiraSans, JetBrainsMono, etc.) miss many math,
-- arrow, Greek, superscript/subscript, and emoji glyphs, rendering them as '?'.
-- We keep dedicated vector math/symbol fonts (Segoe UI Symbol + Cambria) separate
-- from emoji pictographs (Segoe UI Emoji) and combine raw Font userdatas cleanly.
local _emoji_fonts_cache = {}
local _emoji_raw_fonts = {}
local _symbol_fonts_cache = {}
local _symbol_raw_fonts = {}

local function load_font_group(candidates, target_sz, max_loaded)
  local loaded = {}
  for _, path in ipairs(candidates) do
    local f = io.open(path, "rb")
    if f then
      f:close()
      local ok, fnt = pcall(renderer.font.load, path, target_sz)
      if ok and fnt then
        table.insert(loaded, fnt)
        if #loaded >= max_loaded then break end
      end
    end
  end
  local result = nil
  if #loaded > 1 then
    local ok, grp = pcall(renderer.font.group, loaded)
    result = (ok and grp) or loaded[1]
  elseif #loaded == 1 then
    result = loaded[1]
  end
  return result, loaded
end

local function get_symbol_font(target_sz)
  target_sz = target_sz or (style.font and (style.font.get_size and style.font:get_size() or style.font:get_height()) or 14)
  if _symbol_fonts_cache[target_sz] ~= nil then
    return _symbol_fonts_cache[target_sz] or nil
  end
  local candidates = {}
  if PLATFORM == "Windows" then
    local windir = os.getenv("WINDIR") or "C:\\Windows"
    -- seguisym + cambria together cover arrows, math operators, Greek, sets, and super/subscripts with 0 gaps
    table.insert(candidates, windir .. "\\Fonts\\seguisym.ttf")
    table.insert(candidates, windir .. "\\Fonts\\cambria.ttc")
    table.insert(candidates, windir .. "\\Fonts\\arialuni.ttf")
  else
    for _, p in ipairs({
      "/usr/share/fonts/truetype/ancient-scripts/Symbola.ttf",
      "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
      "/usr/share/fonts/TTF/DejaVuSans.ttf",
      "/usr/share/fonts/truetype/freefont/FreeSerif.ttf",
      "/System/Library/Fonts/Apple Symbols.ttf",
      "/System/Library/Fonts/Supplemental/Arial Unicode.ttf",
    }) do table.insert(candidates, p) end
  end
  local max_n = (PLATFORM == "Windows") and 2 or 2
  local result, loaded = load_font_group(candidates, target_sz, max_n)
  _symbol_raw_fonts[target_sz] = loaded
  _symbol_fonts_cache[target_sz] = result or false
  return result
end

local function get_emoji_font(target_sz)
  target_sz = target_sz or (style.font and (style.font.get_size and style.font:get_size() or style.font:get_height()) or 14)
  if _emoji_fonts_cache[target_sz] ~= nil then
    return _emoji_fonts_cache[target_sz] or nil
  end

  local candidates = {}
  if PLATFORM == "Windows" then
    local windir = os.getenv("WINDIR") or "C:\\Windows"
    -- Segoe UI Emoji and Segoe UI Symbol have vector TrueType outlines (glyf table)
    table.insert(candidates, windir .. "\\Fonts\\seguiemj.ttf")
    table.insert(candidates, windir .. "\\Fonts\\seguisym.ttf")
    table.insert(candidates, windir .. "\\Fonts\\arialuni.ttf")
    table.insert(candidates, USERDIR .. PATHSEP .. "fonts/NotoEmoji-Regular.ttf")
    table.insert(candidates, USERDIR .. PATHSEP .. "fonts/NotoColorEmoji.ttf")
  else
    table.insert(candidates, USERDIR .. PATHSEP .. "fonts/NotoEmoji-Regular.ttf")
    for _, p in ipairs({
      "/System/Library/Fonts/Apple Color Emoji.ttc",
      "/Library/Fonts/Apple Color Emoji.ttc",
      "/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf",
      "/usr/share/fonts/noto/NotoColorEmoji.ttf",
      "/usr/share/fonts/google-noto-emoji/NotoColorEmoji.ttf",
      "/usr/share/fonts/truetype/ancient-scripts/Symbola.ttf",
    }) do table.insert(candidates, p) end
    table.insert(candidates, USERDIR .. PATHSEP .. "fonts/NotoColorEmoji.ttf")
  end

  local max_n = (PLATFORM == "Windows") and 2 or 1
  local result, loaded = load_font_group(candidates, target_sz, max_n)
  _emoji_raw_fonts[target_sz] = loaded
  _emoji_fonts_cache[target_sz] = result or false
  return result
end

-- Font grouping helper that binds a base font with vector symbol + emoji fallbacks.
-- Passes flat raw Font userdatas to renderer.font.group (nested groups fail in Lite XL).
local _grouped_font_cache = {}
local function get_ui_font(base_f)
  base_f = base_f or style.font
  if not base_f then return style.font end
  if _grouped_font_cache[base_f] then
    return _grouped_font_cache[base_f]
  end
  local sz = base_f.get_size and base_f:get_size() or base_f:get_height()
  get_symbol_font(sz)
  get_emoji_font(sz)
  local raw_list = { base_f }
  for _, sf in ipairs(_symbol_raw_fonts[sz] or {}) do
    table.insert(raw_list, sf)
  end
  for _, ef in ipairs(_emoji_raw_fonts[sz] or {}) do
    table.insert(raw_list, ef)
  end
  if #raw_list <= 1 then return base_f end
  local ok, grp = pcall(renderer.font.group, raw_list)
  if ok and grp then
    _grouped_font_cache[base_f] = grp
    return grp
  end
  return base_f
end

-- Classifies the UTF-8 character starting at byte i in `s` as "emoji", "symbol", or false.
-- Consumes trailing variation selectors (U+FE00-U+FE0F), ZWJs, and skin tone modifiers.
local function classify_glyph(s, i)
  local b1 = s:byte(i)
  if not b1 then return false, i+1 end
  local seq_len, cp
  if b1 < 0x80 then
    -- ASCII
    return false, i+1
  elseif b1 >= 0xF0 then
    seq_len = 4
    local b2,b3,b4 = s:byte(i+1), s:byte(i+2), s:byte(i+3)
    if not (b2 and b3 and b4) then return false, i+1 end
    cp = ((b1 & 0x07) << 18) | ((b2 & 0x3F) << 12) | ((b3 & 0x3F) << 6) | (b4 & 0x3F)
  elseif b1 >= 0xE0 then
    seq_len = 3
    local b2,b3 = s:byte(i+1), s:byte(i+2)
    if not (b2 and b3) then return false, i+1 end
    cp = ((b1 & 0x0F) << 12) | ((b2 & 0x3F) << 6) | (b3 & 0x3F)
  elseif b1 >= 0xC0 then
    seq_len = 2
    local b2 = s:byte(i+1)
    if not b2 then return false, i+1 end
    cp = ((b1 & 0x1F) << 6) | (b2 & 0x3F)
  else
    return false, i+1
  end

  local kind = false
  if (cp >= 0x1F300 and cp <= 0x1FAFF)    -- Misc Symbols / Pictographs / Emoticons / Supplemental / Transport
     or (cp >= 0x1F000 and cp <= 0x1F2FF) -- Tiles, cards, flags, enclosed
     or (cp >= 0x2600  and cp <= 0x27BF and cp ~= 0x2713 and cp ~= 0x2715 and cp ~= 0x2716 and cp ~= 0x2717) -- Pictograph dingbats (⚠, ✅, ❌, ⚡, ⚙)
     or (cp >= 0x2B00  and cp <= 0x2BFF)  -- Misc symbols & arrows (⭐, ⬇, etc.)
     or (cp >= 0x231A  and cp <= 0x231B)  -- Watch, hourglass
     or (cp >= 0x23E9  and cp <= 0x23FA)  -- Media/clock symbols
  then
    kind = "emoji"
  elseif (cp >= 0x0370 and cp <= 0x03FF)  -- Greek & Coptic (α..Ω)
     or (cp == 0x00B0 or cp == 0x00B1 or (cp >= 0x00B2 and cp <= 0x00B3) or cp == 0x00B7 or cp == 0x00B9 or (cp >= 0x00BC and cp <= 0x00BE) or cp == 0x00AC or cp == 0x00D7 or cp == 0x00F7) -- Latin-1 math/fractions/signs
     or (cp >= 0x02B0 and cp <= 0x02FF)   -- Spacing modifier letters (ʰ ʲ ʳ ʷ ʸ)
     or (cp >= 0x1D2C and cp <= 0x1DBF)   -- Phonetic superscripts/subscripts (ᶜ ᶠ ᶻ ᵢ ᵣ ᵤ ᵥ)
     or (cp == 0x2C7C)                    -- Latin subscript small letter j (ⱼ)
     or (cp >= 0x2000 and cp <= 0x20CF)   -- General punctuation, superscripts/subscripts, currency symbols
     or (cp >= 0x2100 and cp <= 0x21FF)   -- Letterlike (ℝ ℤ ℕ), Number forms (⅓ ⅔), Arrows (← → ↔ ⇒ ⇔)
     or (cp >= 0x2200 and cp <= 0x22FF)   -- Mathematical operators (∀ ∂ ∃ ∅ ∇ ∈ ∑ ∏ √ ∞ ∧ ∨ ∩ ∪ ∫ ≈ ≡ ≠ ≤ ≥ ⊂ ⊆ ⊕ ⊗ ⋅)
     or (cp >= 0x2300 and cp <= 0x23FF)   -- Misc technical (⌈ ⌉ ⌊ ⌋)
     or (cp >= 0x2500 and cp <= 0x25FF)   -- Box drawing & geometric shapes (─ ● ■ ▲ ◆)
     or (cp == 0x2713 or cp == 0x2715 or cp == 0x2716 or cp == 0x2717) -- Clean check/cross vector marks (✓ ✕ ✖ ✗)
     or (cp >= 0x27C0 and cp <= 0x27FF)   -- Misc math symbols-A (⟨ ⟩) & Supplemental arrows-A (⟵ ⟶ ⟷ ⟹ ⟺ ⟼)
     or (cp >= 0x2900 and cp <= 0x2AFF)   -- Supplemental arrows-B, Misc math symbols-B, Supplemental math ops
     or (cp >= 0x3000 and cp <= 0x303F)   -- CJK symbols & punctuation
     or (cp >= 0x1D400 and cp <= 0x1D7FF) -- Mathematical alphanumeric symbols
  then
    kind = "symbol"
  end

  if not kind then return false, i + seq_len end

  -- Consume trailing variation selectors (U+FE00-U+FE0F: \xEF\xB8[\x80-\x8F])
  -- or skin tone modifiers or zero-width joiners so they never leak into normal text as '?'
  local next_i = i + seq_len
  while next_i <= #s do
    local nb1 = s:byte(next_i)
    if nb1 == 0xEF and s:byte(next_i+1) == 0xB8 then
      local nb3 = s:byte(next_i+2)
      if nb3 and nb3 >= 0x80 and nb3 <= 0x8F then
        if nb3 == 0x8F then kind = "emoji" end -- U+FE0F requests emoji presentation
        next_i = next_i + 3
      else
        break
      end
    elseif nb1 == 0xE2 and s:byte(next_i+1) == 0x80 and (s:byte(next_i+2) == 0x8D or s:byte(next_i+2) == 0x8C) then
      kind = "emoji"
      next_i = next_i + 3
      local is_sub, sub_next = classify_glyph(s, next_i)
      if is_sub then next_i = sub_next else break end
    elseif nb1 == 0xF0 and s:byte(next_i+1) == 0x9F and s:byte(next_i+2) == 0x8F then
      local nb4 = s:byte(next_i+3)
      if nb4 and nb4 >= 0xBB and nb4 <= 0xBF then
        kind = "emoji"
        next_i = next_i + 4
      else
        break
      end
    else
      break
    end
  end
  return kind, next_i
end

local function is_emoji_char(s, i)
  local kind, next_i = classify_glyph(s, i)
  return kind ~= false, next_i
end

local _cached_py_bin = nil
local function resolve_python_bin()
  if _cached_py_bin then return _cached_py_bin end
  if PLATFORM == "Windows" then
    local candidates = {
      "C:\\Python314\\python.exe",
      "C:\\Python313\\python.exe",
      "C:\\Python312\\python.exe",
      "C:\\Python311\\python.exe",
      "C:\\Python310\\python.exe",
    }
    for _, p in ipairs(candidates) do
      if system.get_file_info(p) then
        _cached_py_bin = p
        return p
      end
    end
  end
  _cached_py_bin = "python"
  return _cached_py_bin
end

-- Walk text handling math symbol & emoji segments with dedicated vector fonts.
-- If col is nil, measures width without drawing; otherwise draws and returns final x.
local function walk_text_emoji(font, text, tx, ty, col)
  if not text or text == "" then return tx end
  -- Fast path: pure ASCII needs no UTF-8 decoding, variation-selector stripping, or fallback lookup
  if not text:find("[\128-\255]") then
    if col then
      return renderer.draw_text(font, text, tx, ty, col)
    end
    return tx + font:get_width(text)
  end
  local sz = font and (font.get_size and font:get_size() or font:get_height()) or 14
  local sf = get_symbol_font(sz)
  local ef = get_emoji_font(sz)
  if not sf and not ef then
    if col then
      return renderer.draw_text(font, text, tx, ty, col)
    end
    return tx + font:get_width(text)
  end
  local i = 1
  local seg_start = 1
  local cur_x = tx
  local function flush_normal(upto)
    if upto > seg_start then
      local chunk = text:sub(seg_start, upto - 1)
      -- Strip any rogue variation selectors or ZWJs
      chunk = chunk:gsub("\239\184[\128-\143]", ""):gsub("\226\128[\140-\141]", "")
      if chunk ~= "" then
        if col then
          cur_x = renderer.draw_text(font, chunk, cur_x, ty, col)
        else
          cur_x = cur_x + font:get_width(chunk)
        end
      end
    end
  end
  while i <= #text do
    local kind, next_i = classify_glyph(text, i)
    if kind then
      flush_normal(i)
      local sym_text = text:sub(i, next_i - 1)
      -- Strip variation selectors & ZWJs so FreeType renders crisp outlines
      local clean_sym = sym_text:gsub("\239\184[\128-\143]", ""):gsub("\226\128[\140-\141]", "")
      if clean_sym ~= "" then
        local target_f = (kind == "symbol") and (sf or ef) or (ef or sf)
        if col then
          cur_x = renderer.draw_text(target_f, clean_sym, cur_x, ty, col)
        else
          cur_x = cur_x + target_f:get_width(clean_sym)
        end
      end
      seg_start = next_i
      i = next_i
    else
      i = next_i
    end
  end
  flush_normal(#text + 1)
  return cur_x
end

local function draw_text_emoji(font, text, tx, ty, col)
  return walk_text_emoji(font, text, tx, ty, col)
end

local function measure_text_emoji(font, text)
  return walk_text_emoji(font, text, 0, 0, nil)
end

local function utf8_prev(text, i)
  if not i or i <= 0 then return 0 end
  i = i - 1
  while i > 0 do
    local b = text:byte(i + 1)
    if not b or b < 0x80 or b >= 0xC0 then break end
    i = i - 1
  end
  return i
end

local function utf8_next(text, i)
  if not i or i >= #text then return #text end
  i = i + 1
  while i < #text do
    local b = text:byte(i + 1)
    if not b or b < 0x80 or b >= 0xC0 then break end
    i = i + 1
  end
  return i
end

-- Safely slice a UTF-8 string at codepoint boundaries so streaming typewriter
-- animations never cut multi-byte emojis or unicode sequences in half, avoiding '?' glyphs.
local function utf8_safe_sub(s, i, j)
  if not s or s == "" then return "" end
  local len = #s
  i = i or 1
  j = math.min(j or len, len)
  if j <= 0 or j < i then return "" end

  -- If j lands inside a multibyte sequence (i.e. byte j+1 is a continuation byte 0x80..0xBF)
  while j > 0 and j < len do
    local next_b = s:byte(j + 1)
    if not next_b or next_b < 0x80 or next_b >= 0xC0 then
      break
    end
    j = j - 1
  end

  -- Check if j ends on an incomplete lead byte at the end of the buffer
  local k = j
  while k > 0 and k > j - 4 do
    local b = s:byte(k)
    if b < 0x80 then
      break
    elseif b >= 0xC0 then
      local needed
      if b >= 0xF0 then needed = 4
      elseif b >= 0xE0 then needed = 3
      else needed = 2 end
      local available = j - k + 1
      if available < needed then
        j = k - 1
      end
      break
    end
    k = k - 1
  end

  if j < i then return "" end
  return s:sub(i, j)
end

local function wrap_input_lines(text, font, max_w)
  text = text or ""
  if #text == 0 then
    return {
      { text = "", start_byte = 1, end_byte = 1, has_nl = false }
    }
  end

  local paragraphs = {}
  local pos = 1
  while pos <= #text do
    local nl_pos = text:find("\n", pos, true)
    if nl_pos then
      table.insert(paragraphs, {
        text = text:sub(pos, nl_pos - 1),
        start_byte = pos,
        end_byte = nl_pos,
        has_nl = true
      })
      pos = nl_pos + 1
    else
      table.insert(paragraphs, {
        text = text:sub(pos),
        start_byte = pos,
        end_byte = #text + 1,
        has_nl = false
      })
      break
    end
  end
  if #text > 0 and text:sub(-1) == "\n" then
    table.insert(paragraphs, {
      text = "",
      start_byte = #text + 1,
      end_byte = #text + 1,
      has_nl = false
    })
  end

  local visual_lines = {}
  for _, p in ipairs(paragraphs) do
    local p_text = p.text
    local p_start = p.start_byte
    local p_end = p.end_byte
    local p_nl = p.has_nl

    if #p_text == 0 then
      table.insert(visual_lines, {
        text = "",
        start_byte = p_start,
        end_byte = p_end,
        has_nl = p_nl
      })
    else
      local p_idx = 1
      while p_idx <= #p_text do
        local rem = p_text:sub(p_idx)
        if font:get_width(rem) <= max_w then
          table.insert(visual_lines, {
            text = rem,
            start_byte = p_start + p_idx - 1,
            end_byte = p_end,
            has_nl = p_nl
          })
          break
        end

        local fit_end = p_idx
        local last_space = nil
        local i = p_idx
        while i <= #p_text do
          local next_i = utf8_next(p_text, i)
          local sub = p_text:sub(p_idx, next_i)
          if font:get_width(sub) > max_w then
            break
          end
          local b = p_text:byte(i)
          if b == 32 or b == 9 then
            last_space = i
          end
          fit_end = next_i
          i = next_i + 1
        end

        if last_space and last_space >= p_idx then
          local line_str = p_text:sub(p_idx, last_space - 1)
          table.insert(visual_lines, {
            text = line_str,
            start_byte = p_start + p_idx - 1,
            end_byte = p_start + last_space - 1,
            has_nl = false
          })
          p_idx = last_space + 1
        else
          if fit_end < p_idx then
            fit_end = utf8_next(p_text, p_idx)
          end
          local line_str = p_text:sub(p_idx, fit_end)
          table.insert(visual_lines, {
            text = line_str,
            start_byte = p_start + p_idx - 1,
            end_byte = p_start + fit_end,
            has_nl = false
          })
          p_idx = fit_end + 1
        end
      end
    end
  end

  if #visual_lines == 0 then
    visual_lines = {
      { text = "", start_byte = 1, end_byte = 1, has_nl = false }
    }
  end

  return visual_lines
end

local function get_cursor_visual_line_col(visual_lines, raw_text, cursor_idx)
  cursor_idx = math.max(0, math.min(#raw_text, cursor_idx or #raw_text))
  local cur_1based = cursor_idx + 1

  for l_idx, line in ipairs(visual_lines) do
    if cur_1based <= line.end_byte or l_idx == #visual_lines then
      local col_byte = math.max(0, math.min(#line.text, cur_1based - line.start_byte))
      return l_idx, col_byte, visual_lines
    end
  end
  return 1, 0, visual_lines
end

local function get_cursor_byte_from_visual(visual_lines, target_line, target_col)
  target_line = math.max(1, math.min(#visual_lines, target_line))
  local line = visual_lines[target_line] or visual_lines[#visual_lines]
  target_col = math.max(0, math.min(#(line.text or ""), target_col or 0))
  local byte_idx = line.start_byte - 1 + target_col
  return byte_idx
end

local function get_selection_range(state)
  local cur = state.cursor or 0
  local anc = state.select_anchor
  if not anc or anc == cur then
    return nil, nil
  end
  local sel_from = math.min(anc, cur)
  local sel_to   = math.max(anc, cur)
  return sel_from, sel_to
end

local function delete_selection(state)
  local sel_from, sel_to = get_selection_range(state)
  if not sel_from then return false end
  local inp = state.input or ""
  local before = inp:sub(1, sel_from)
  local after  = inp:sub(sel_to + 1)
  state.input = before .. after
  state.cursor = sel_from
  state.select_anchor = nil
  return true
end

local function find_word_boundaries(text, pos)
  text = text or ""
  pos = math.max(0, math.min(#text, pos or 0))
  if #text == 0 then return 0, 0 end
  local p = math.max(1, pos)
  if p > #text then p = #text end

  local function is_word_char(b)
    if not b then return false end
    return (b >= 48 and b <= 57) or (b >= 65 and b <= 90) or (b >= 97 and b <= 122) or b == 95
  end

  local b = text:byte(p)
  local target_word = is_word_char(b)

  local left = p
  while left > 1 do
    local prev_b = text:byte(left - 1)
    if is_word_char(prev_b) ~= target_word or prev_b == 32 or prev_b == 10 then
      break
    end
    left = left - 1
  end

  local right = p
  while right <= #text do
    local next_b = text:byte(right)
    if is_word_char(next_b) ~= target_word or next_b == 32 or next_b == 10 then
      break
    end
    right = right + 1
  end

  return left - 1, right - 1
end

local function contrast_bg(base, pct)
  pct = pct or 0.08
  if type(base) ~= "table" then return base end
  local r,g,b,a = base[1],base[2],base[3],base[4] or 255
  if lum(r,g,b) > 128 then
    return { math.max(0,math.floor(r*(1-pct))), math.max(0,math.floor(g*(1-pct))), math.max(0,math.floor(b*(1-pct))), a }
  else
    return { math.min(255,math.floor(r+(255-r)*pct)), math.min(255,math.floor(g+(255-g)*pct)), math.min(255,math.floor(b+(255-b)*pct)), a }
  end
end

local function contrast_fg(bg)
  if type(bg) ~= "table" then return _COLOR_CACHE_21 end
  local r,g,b = bg[1],bg[2],bg[3]
  if lum(r,g,b) > 128 then
    -- light bg → near-black tinted text
    return { math.floor(r*0.15), math.floor(g*0.15), math.floor(b*0.15), 255 }
  else
    -- dark bg → near-white tinted text
    return { math.min(255,math.floor(r+(255-r)*0.85)), math.min(255,math.floor(g+(255-g)*0.85)), math.min(255,math.floor(b+(255-b)*0.85)), 255 }
  end
end

local function muted(fg, factor)
  factor = factor or 0.55
  return { math.floor(fg[1]*factor), math.floor(fg[2]*factor), math.floor(fg[3]*factor), 255 }
end

local function get_model_category_badge(name)
  if not name or type(name) ~= "string" then return nil end
  local n = name:lower()
  local bare = n:match("^[^/]+/(.+)$") or n

  -- 0. Auxiliary / Router Decision models (non-chat)
  if bare == "clef" or bare == "d3" or bare == "d3-flash" or n:find("aux%-router") then
    return "Router", { 160, 160, 180, 255 }
  end

  -- 1. Reasoning / Thinking: OpenAI o1/o3/o4, DeepSeek R1, QwQ, Gemini Thinking
  if n:match("[/%-_%.]o[134]") or n:match("^o[134]") or
     n:find("r1") or n:find("reason") or n:find("qwq") or n:find("thinking") or n:find("thought") then
    return "Reasoning", { 185, 130, 255, 255 }
  end

  -- 2. Coder / Code / Codex / Qwen
  if n:find("coder") or n:find("starcoder") or n:find("code") or n:find("codex") or n:find("qwen") then
    return "Coder", { 80, 205, 240, 255 }
  end

  -- 3. Vision / Multimodal models (before generic Mini match so MiniCPM-V classifies cleanly)
  if n:find("minicpm%-v") or n:find("%-vl") or n:find("vision") then
    return "Vision", { 110, 210, 255, 255 }
  end

  -- 4. Speed Brands & Compact/Mini variants
  if n:find("minicpm5") or n:match("[:-]2b$") then
    return "Fast", { 240, 180, 70, 255 }
  elseif n:find("bolt") then
    return "Bolt", { 255, 195, 50, 255 }
  elseif n:find("lightning") then
    return "Lightning", { 255, 215, 0, 255 }
  elseif n:find("flash") then
    if n:find("lite") then
      return "Lite", { 240, 190, 60, 255 }
    end
    return "Flash", { 255, 180, 40, 255 }
  elseif n:find("lite") then
    return "Lite", { 240, 190, 60, 255 }
  elseif n:match("[/%-_%.:]mini") or n:match("^mini") then
    return "Mini", { 240, 180, 70, 255 }
  end

  -- 4. Omni (OpenAI GPT-4o family)
  if n:find("gpt%-4o") or n:find("chatgpt%-4o") then
    return "Omni", { 80, 220, 180, 255 }
  end

  -- 5. Pro (Gemini Pro, etc.) - checks token boundary to avoid matching 'provider'
  if n:match("[/%-_%.:]pro") or n:match("^pro") then
    return "Pro", { 130, 160, 255, 255 }
  end

  -- 6. Flagship / Heavy models (405b, 550b, 675b, 120b, 70b, ultra, super, 1t, large, gpt-4)
  if n:find("405b") or n:find("550b") or n:find("675b") or n:find("120b") or n:find("70b") or
     n:find("ultra") or n:find("super") or n:find("1t") or n:find("large") or n:find("gpt%-4") then
    return "Flagship", { 255, 110, 110, 255 }
  end

  -- 7. Fast / Small parameters / Turbo
  if n:find("nano") or n:find("xs") or n:find(":0%.5b") or n:find(":1b") or n:find(":2b") or n:find(":3b") or
     n:find("tiny") or n:find("instant") or n:find("turbo") then
    return "Fast", { 240, 180, 70, 255 }
  end

  -- 8. Preview / Exp
  if n:find("preview") then
    return "Preview", { 205, 160, 255, 255 }
  elseif n:find("exp") then
    return "Exp", { 220, 150, 240, 255 }
  end

  -- 9. Instruct / It
  if n:find("%-instruct") or n:find("instruct") or n:find("%-it") or n:find(":it") or n:find("gemma") then
    return "Instruct", { 120, 215, 140, 255 }
  end

  -- 10. Chat
  if n:find("chat") then
    return "Chat", { 100, 205, 180, 255 }
  end

  return nil, nil
end

-- Recomputed every draw — automatically tracks theme changes
local _pal_cache = nil
local _pal_sig   = nil
local function get_palette()
  local base = style.background or _COLOR_CACHE_20
  local m = style.mossy
  local sig = (base[1] or 0) .. "," .. (base[2] or 0) .. "," .. (base[3] or 0)
  if m and m.sidebar_bg and m.sidebar_text then
    local sb, st = m.sidebar_bg, m.sidebar_text
    local sh = m.activity_icon_hl or style.accent or st
    sig = sig .. "|M:" .. (sb[1] or 0) .. "," .. (sb[2] or 0) .. "," .. (sb[3] or 0)
      .. ":" .. (st[1] or 0) .. "," .. (st[2] or 0) .. "," .. (st[3] or 0)
      .. ":" .. (sh[1] or 0) .. "," .. (sh[2] or 0) .. "," .. (sh[3] or 0)
  end
  if sig == _pal_sig and _pal_cache then return _pal_cache end
  _pal_sig = sig

  local bg       = contrast_bg(base, 0.08)
  local bg_dark  = contrast_bg(base, 0.14)
  local bg_darker= contrast_bg(base, 0.20)
  local bg_input = contrast_bg(base, 0.04)
  local fg       = contrast_fg(bg)
  local fg_muted = muted(fg, 0.60)
  local fg_dim   = muted(fg, 0.48)
  local fg_accent= muted(fg, 0.80)
  local bg_user  = contrast_bg(base, 0.18)
  local bg_ai    = contrast_bg(base, 0.06)
  local bg_btn   = contrast_bg(base, 0.12)
  local bg_btnhl = contrast_bg(base, 0.22)
  local sr,sg,sb = base[1],base[2],base[3]
  local bg_send  = { math.floor(sr*0.35+0.5), math.floor(sg*0.45+0.5), math.floor(sb*0.30+0.5), 255 }
  local bg_sendhl= { math.max(0,bg_send[1]-15), math.max(0,bg_send[2]-15), math.max(0,bg_send[3]-15), 255 }
  local fg_send  = contrast_fg(bg_send)
  local border   = contrast_bg(base, 0.16)

  if style.mossy then
    bg          = style.mossy.sidebar_bg or bg
    bg_dark     = style.mossy.sidebar_bg or bg_dark
    bg_darker   = style.mossy.activity_bg or bg_darker
    bg_input    = style.mossy.terminal_bg or bg_input
    bg_user     = style.mossy.active_row or bg_user
    bg_ai       = style.mossy.sidebar_bg or bg_ai
    bg_btn      = style.mossy.hover_row or bg_btn
    bg_btnhl    = style.mossy.active_row or bg_btnhl
    bg_send     = style.mossy.active_row or bg_send
    bg_sendhl   = style.mossy.hover_row or bg_sendhl
    fg          = style.mossy.sidebar_text or contrast_fg(bg)
    fg_muted    = style.mossy.sidebar_muted or muted(fg, 0.65)
    fg_dim      = style.mossy.sidebar_muted or muted(fg, 0.55)
    fg_accent   = style.mossy.activity_icon_hl or style.accent or fg_accent
    fg_send     = style.mossy.active_row_text or style.mossy.sidebar_text or contrast_fg(bg_send)
    border      = style.mossy.border or border
  end

  _pal_cache = {
    bg          = bg,
    bg_dark     = bg_dark,
    bg_darker   = bg_darker,
    bg_input    = bg_input,
    bg_user_msg = bg_user,
    bg_ai_msg   = bg_ai,
    bg_btn      = bg_btn,
    bg_btn_hl   = bg_btnhl,
    bg_send     = bg_send,
    bg_send_hl  = bg_sendhl,
    fg          = fg,
    fg_muted    = fg_muted,
    fg_dim      = fg_dim,
    fg_dim      = fg_dim,
    fg_accent   = fg_accent,
    fg_user     = fg_accent,
    fg_ai       = fg,
    fg_code     = fg,
    fg_send     = fg_send,
    fg_label    = fg_muted,
    border      = border,
    border_input= bg_btnhl,
    dot_idle    = fg_muted,
    dot_run     = _COLOR_CACHE_3,
    dot_err     = _COLOR_CACHE_4,
    scrollbar   = border,
  }
  return _pal_cache
end


-- ── Config ────────────────────────────────────────────────────────────────────
config.antigravity = {
  cli = (function()
    local applocal = os.getenv("LOCALAPPDATA") or ""
    local home     = os.getenv("HOME") or os.getenv("USERPROFILE") or ""
    for _, p in ipairs({
      applocal .. PATHSEP .. "agy/bin/agy.exe",
      applocal .. "\\agy\\bin\\agy.exe",
      home .. PATHSEP .. ".local/bin/agy",
      "agy",
    }) do
      local f = io.open(p, "rb")
      if f then f:close(); return p end
    end
    return "agy"
  end)(),

  target_width = 450,
  auto_skip_permissions = true,
  selected_model = nil,  -- nil means use CLI default

  actions = {
    { label = "Explain",  short = "E", prompt = "Explain what this code does in plain language, line by line." },
    { label = "Refactor", short = "R", prompt = "Refactor this for clarity, idiomatic style, and performance." },
    { label = "Fix",      short = "F", prompt = "Identify every bug and fix it. List each fix with a brief reason." },
    { label = "Tests",    short = "T", prompt = "Write thorough unit tests covering edge cases." },
    { label = "Docs",     short = "D", prompt = "Generate complete docstrings and inline comments." },
  },
}

-- ── Multi-tool config ─────────────────────────────────────────────────────────
-- config.ai_sidebar holds detected tools and per-tool state (model, session)
config.ai_sidebar = config.ai_sidebar or {}
local _ai_sidebar_defaults = {
  active_tool   = "cloud_api", -- default to Cloud API (NVIDIA provider)
  detected      = {},       -- map: id → { bin = path }
  detected_list = {},       -- ordered list of detected tool descriptors
  -- Per-tool state (model selection, last session)
  tool_state    = {},
  -- Custom tools added by user via + button
  custom_tools  = {},
  no_editor_auto = true,    -- editor UI automation disabled by default (tools & MCP remain active; click EdAuto to enable)
  voice_tts      = false,   -- read aloud final output via free Edge Neural TTS (auto-enabled in Interview Mode)
  voice_auto_submit = true, -- auto-submit high-confidence Voice transcripts after pause (false = review before sending)
  voice_stt_backend = "auto", -- "auto" (Cloudflare Workers AI -> Groq), "cloudflare", "groq", "gemini", "local", or "win"
  elevenlabs_voice_id  = "EXAVITQu4vr4xnSDxMaL",
  elevenlabs_speed     = 1.0,
  elevenlabs_stability = 0.52,
}
for k, v in pairs(_ai_sidebar_defaults) do
  if config.ai_sidebar[k] == nil then
    config.ai_sidebar[k] = v
  end
end

local _ai_tools_detected = false
local function ensure_ai_tools_detected()
  if _ai_tools_detected then return end
  _ai_tools_detected = true
  core.add_thread(function()
    local detected = AI_TOOLS.detect_all()
    if config.antigravity.cli and config.antigravity.cli ~= "" then
      detected["agy"] = detected["agy"] or { bin = config.antigravity.cli }
    end
    config.ai_sidebar.detected      = detected
    config.ai_sidebar.detected_list = AI_TOOLS.get_detected(detected)
    for _, ct in ipairs(config.ai_sidebar.custom_tools or {}) do
      table.insert(config.ai_sidebar.detected_list, ct)
    end
    core.redraw = true
  end)
end

-- ── PTY Bridge helper ─────────────────────────────────────────────────────────
-- This is the VS Code Copilot approach: spawn agy inside a real pseudoterminal
-- (Python pywinpty / pty module) so it produces output, then pipe from Python.
local function get_pty_bridge()
  -- The bridge lives alongside this plugin file
  local plugin_dir = USERDIR .. PATHSEP .. "plugins"
  local bridge = plugin_dir .. PATHSEP .. "agy_pty_bridge.py"
  local f = io.open(bridge, "r")
  if f then f:close(); return bridge end
  return nil
end

local function build_pty_argv(cli, args)
  local bridge = get_pty_bridge()
  local argv
  if bridge then
    argv = { "python", bridge, cli }
    for _, a in ipairs(args) do table.insert(argv, a) end
  else
    -- Fallback: direct invocation (may not produce output on Windows)
    argv = { cli }
    for _, a in ipairs(args) do table.insert(argv, a) end
  end
  return argv
end

local parse_pty_model_list

-- ── Helpers ───────────────────────────────────────────────────────────────────
local function get_context()
  local av = core.active_view
  -- If the sidebar itself is focused, fallback to finding the most recent/first DocView
  if not av or not av.doc then
    local views = core.root_view.root_node:get_children()
    for _, v in ipairs(views) do
      if v.doc then
        av = v
        break
      end
    end
  end
  if not av or not av.doc then return nil, nil end
  
  local doc  = av.doc
  local name = doc.filename or "untitled"
  local l1, c1, l2, c2 = doc:get_selection()
  local text
  if l1 ~= l2 or c1 ~= c2 then
    text = doc:get_text(l1, c1, l2, c2)
  else
    text = table.concat(doc.lines)
  end
  return name, text
end

local function get_mention_suggestions(query)
  local results = {}
  local q = (query or ""):gsub("\\", "/")
  
  -- Split query into folder and search term
  local target_dir = ""
  local search_term = q:lower()
  
  local last_slash = q:match("^.*()[/]")
  if last_slash then
    target_dir = q:sub(1, last_slash)
    search_term = q:sub(last_slash + 1):lower()
  end
  
  local base_dir = core.project_dir
  if not base_dir then return results end
  
  local abs_dir = base_dir .. PATHSEP .. target_dir:gsub("/", PATHSEP)
  local files = system.list_dir(abs_dir) or {}
  
  local folders = {}
  local raw_files = {}
  
  -- If we are inside a subfolder, add a ".." option
  if target_dir ~= "" then
    local parent = target_dir:match("^(.*[/])[^/]+[/]$") or ""
    table.insert(folders, { type = "dir", full_path = parent, name = "..", badge = "[DIR]", display = "[DIR]  .." })
  end
  
  for _, f in ipairs(files) do
    if f:lower():find(search_term, 1, true) then
      local info = system.get_file_info(abs_dir .. f)
      if info and info.type == "dir" then
        table.insert(folders, { type = "dir", full_path = target_dir .. f .. PATHSEP, name = f .. PATHSEP, badge = "[DIR]", display = "[DIR]  " .. f .. PATHSEP })
      else
        local ext = f:match("%.([%w_]+)$")
        local badge = ext and ("[" .. ext:lower():sub(1, 4) .. "]") or "[FILE]"
        table.insert(raw_files, { type = "file", full_path = target_dir .. f, name = f, badge = badge, display = badge .. "  " .. f })
      end
    end
  end
  
  table.sort(folders, function(a,b) return a.name < b.name end)
  table.sort(raw_files, function(a,b) return a.name < b.name end)
  
  for _, f in ipairs(folders) do
    table.insert(results, f)
    if #results >= 15 then break end
  end
  for _, f in ipairs(raw_files) do
    if #results >= 15 then break end
    table.insert(results, f)
  end
  
  return results
end

local DND_SKIP_DIRS = {
  [".git"] = true, ["node_modules"] = true, ["__pycache__"] = true,
  [".venv"] = true, ["venv"] = true, ["dist"] = true, ["build"] = true,
  [".next"] = true, [".nuxt"] = true, ["target"] = true,
  [".pytest_cache"] = true, [".mypy_cache"] = true, [".terraform"] = true,
  [".idea"] = true, [".vscode"] = true,
}

local function normalize_clean_path(raw)
  if type(raw) ~= "string" then return "" end
  local p = raw:match("^%s*(.-)%s*$")
  -- Strip paired surrounding quotes (e.g. Windows "Copy as path")
  if (#p >= 2) and ((p:sub(1, 1) == '"' and p:sub(-1) == '"') or (p:sub(1, 1) == "'" and p:sub(-1) == "'")) then
    p = p:sub(2, -2)
  end
  if p:match("^file:///") then
    p = p:gsub("^file:///", ""):gsub("%%20", " ")
  end
  if PLATFORM == "Windows" then
    p = p:gsub("/", "\\")
    if #p > 3 then p = p:gsub("[\\/]+$", "") end
  else
    p = p:gsub("\\", "/")
    if #p > 1 then p = p:gsub("/+$", "") end
  end
  return p
end

local function normalize_display_path(abs_path)
  local p = normalize_clean_path(abs_path)
  local ws = core.project_dir and normalize_clean_path(core.project_dir) or nil
  if ws and ws ~= "" then
    local ws_prefix = ws .. PATHSEP
    if PLATFORM == "Windows" then
      if p:lower():sub(1, #ws_prefix) == ws_prefix:lower() then
        return p:sub(#ws_prefix + 1):gsub("\\", "/"), p
      elseif p:lower() == ws:lower() then
        return ".", p
      end
    else
      if p:sub(1, #ws_prefix) == ws_prefix then
        return p:sub(#ws_prefix + 1), p
      elseif p == ws then
        return ".", p
      end
    end
  end
  return p:gsub("\\", "/"), p
end

-- Level-order (BFS) budgeted folder tree algorithm so siblings at shallow depths
-- are never starved by a single deep subdirectory.
local function generate_bfs_folder_tree(abs_dir, opts)
  opts = opts or {}
  local max_depth = opts.max_depth or 6
  local max_nodes = opts.max_nodes or 180
  local max_per_dir = opts.max_children_per_dir or 60
  local clean_root = normalize_clean_path(abs_dir)
  local root_name = clean_root:match("([^\\/]+)$") or clean_root
  local root_node = {
    name = root_name,
    path = clean_root,
    is_dir = true,
    children = {},
    omitted = 0,
  }

  local queue = { { node = root_node, depth = 0 } }
  local q_head = 1
  local shown_nodes = 0
  local total_dirs = 0
  local total_files = 0
  local truncated = false

  while q_head <= #queue do
    local cur = queue[q_head]
    q_head = q_head + 1
    local parent = cur.node

    if cur.depth < max_depth and shown_nodes < max_nodes then
      local entries = system.list_dir(parent.path) or {}
      local dirs, files = {}, {}
      for _, name in ipairs(entries) do
        if name ~= "." and name ~= ".." then
          local full = parent.path .. PATHSEP .. name
          local info = system.get_file_info(full)
          if info then
            if info.type == "dir" then
              if not DND_SKIP_DIRS[name] then
                table.insert(dirs, { name = name, path = full, is_dir = true, children = {}, omitted = 0 })
              end
            else
              table.insert(files, { name = name, path = full, is_dir = false, size = info.size or 0 })
            end
          end
        end
      end

      table.sort(dirs, function(a, b) return a.name:lower() < b.name:lower() end)
      table.sort(files, function(a, b) return a.name:lower() < b.name:lower() end)

      local ordered = {}
      for _, d in ipairs(dirs) do table.insert(ordered, d) end
      for _, f in ipairs(files) do table.insert(ordered, f) end

      local added_here = 0
      for idx, child in ipairs(ordered) do
        if shown_nodes >= max_nodes or added_here >= max_per_dir then
          parent.omitted = (#ordered - idx + 1)
          truncated = true
          break
        end
        table.insert(parent.children, child)
        shown_nodes = shown_nodes + 1
        added_here = added_here + 1
        if child.is_dir then
          total_dirs = total_dirs + 1
          table.insert(queue, { node = child, depth = cur.depth + 1 })
        else
          total_files = total_files + 1
        end
      end
    elseif cur.depth >= max_depth then
      local entries = system.list_dir(parent.path)
      if entries and #entries > 0 then
        parent.omitted = #entries
        truncated = true
      end
    end
  end

  local lines = { root_name .. "/" }
  local function render_children(node, prefix)
    local children = node.children or {}
    local n = #children
    local has_omitted = (node.omitted or 0) > 0
    for i, child in ipairs(children) do
      local is_last = (i == n) and (not has_omitted)
      local branch = is_last and "└── " or "├── "
      local next_prefix = prefix .. (is_last and "    " or "│   ")
      if child.is_dir then
        table.insert(lines, prefix .. branch .. child.name .. "/")
        render_children(child, next_prefix)
      else
        local sz_str = ""
        if child.size and child.size >= 1024 then
          sz_str = string.format(" (%.1f KB)", child.size / 1024)
        elseif child.size then
          sz_str = string.format(" (%d B)", child.size)
        end
        table.insert(lines, prefix .. branch .. child.name .. sz_str)
      end
    end
    if has_omitted then
      table.insert(lines, prefix .. string.format("└── ... (+%d more entries)", node.omitted))
    end
  end
  render_children(root_node, "")

  return {
    tree_text = table.concat(lines, "\n"),
    total_dirs = total_dirs,
    total_files = total_files,
    shown_nodes = shown_nodes,
    truncated = truncated,
  }
end

local IMAGE_FILE_EXTS = {
  png = true, jpg = true, jpeg = true, webp = true, bmp = true, gif = true, ico = true,
}

local function is_image_file_path(p)
  if type(p) ~= "string" then return false end
  local ext = p:match("%.([^%.\\/]+)$")
  return ext and IMAGE_FILE_EXTS[ext:lower()] or false
end

local function read_attached_file_preview(abs_path, max_bytes)
  max_bytes = max_bytes or 10000
  local info = system.get_file_info(abs_path)
  if not info or info.type == "dir" then return nil, "dir_or_missing", 0 end
  local f = io.open(abs_path, "rb")
  if not f then return nil, "unreadable", info.size or 0 end
  local raw = f:read(max_bytes + 1)
  f:close()
  if not raw then return "", "ok", 0 end
  if raw:sub(1, 512):find("%z") then
    return nil, "binary", info.size or #raw
  end
  local clipped = false
  if #raw > max_bytes then
    raw = raw:sub(1, max_bytes)
    clipped = true
  end
  return raw, clipped and "truncated" or "ok", info.size or #raw
end

local function build_attached_context_block(items, prompt_text)
  local list = {}
  local seen = {}
  for _, it in ipairs(items or {}) do
    local key = it.path and it.path:lower() or ("buf:" .. tostring(it.name))
    if not seen[key] then
      seen[key] = true
      table.insert(list, it)
    end
  end

  -- Also expand explicit @folder/ or @path mentions typed in the prompt
  if type(prompt_text) == "string" and prompt_text:find("@") then
    local ws = core.project_dir and normalize_clean_path(core.project_dir) or nil
    for token in prompt_text:gmatch("@([^%s]+)") do
      local clean_tok = token:gsub("[,;:%)%]]+$", ""):gsub("^[/\\]+", "")
      if clean_tok ~= "" and not clean_tok:match("^pasted_text[%w_%-%.]+%.txt$") then
        local cand = normalize_clean_path(clean_tok)
        local info = system.get_file_info(cand)
        if not info and ws then
          cand = normalize_clean_path(ws .. PATHSEP .. clean_tok)
          info = system.get_file_info(cand)
        end
        if info then
          local key = cand:lower()
          if not seen[key] then
            seen[key] = true
            local disp, abs_p = normalize_display_path(cand)
            local base_nm = abs_p:match("([^\\/]+)$") or disp
            if info.type == "dir" then
              table.insert(list, { kind = "dir", path = abs_p, display_path = disp, name = base_nm .. "/", source = "mention" })
            else
              table.insert(list, { kind = "file", path = abs_p, display_path = disp, name = base_nm, source = "mention" })
            end
          end
        end
      end
    end
  end

  if #list == 0 then return nil, nil end

  local summary_labels = {}
  local sections = {
    "[ATTACHED FILES & FOLDERS CONTEXT]",
    "The user attached the following workspace items directly into the prompt:",
  }
  local inline_budget = 28000
  local used_inline = 0

  for _, it in ipairs(list) do
    local disp = it.display_path or it.name or ""
    if it.kind == "dir" then
      table.insert(summary_labels, "🖼️ " .. (it.name or disp))
      local tree_res = generate_bfs_folder_tree(it.path, { max_depth = 6, max_nodes = 180 })
      table.insert(sections, string.format(
        "\n--- FOLDER: %s (Absolute: %s | %d subfolders, %d files shown%s) ---\n```text\n%s\n```",
        disp, it.path, tree_res.total_dirs, tree_res.total_files,
        tree_res.truncated and ", BFS-capped" or "",
        tree_res.tree_text
      ))
    elseif it.kind == "buffer" then
      table.insert(summary_labels, "🔖 " .. (it.name or "untitled"))
      local content = tostring(it.content or "")
      local cap = math.min(10000, math.max(1000, inline_budget - used_inline))
      if #content > cap then
        content = content:sub(1, cap) .. "\n... [truncated]"
      end
      used_inline = used_inline + #content
      table.insert(sections, string.format(
        "\n--- OPEN EDITOR TAB BUFFER: %s (unsaved/in-memory) ---\n```\n%s\n```",
        it.name or "untitled", content
      ))
    elseif is_image_file_path(it.path) then
      table.insert(summary_labels, "🖼️ " .. (it.name or disp))
      table.insert(sections, string.format(
        "\n--- IMAGE ATTACHMENT: %s (Absolute: %s) ---\n[IMAGE_ATTACHMENT: %s]",
        disp, it.path, it.path
      ))
    else
      local is_pdf_file = it.path and it.path:lower():match("%.pdf$") ~= nil
      table.insert(summary_labels, (it.source == "tab" and "🔖 " or (is_pdf_file and "📑 " or "📄 ")) .. (it.name or disp))
      if is_pdf_file then
        local info = system.get_file_info(it.path)
        local sz_note = (info and info.size) and string.format(", %d bytes", info.size) or ""
        table.insert(sections, string.format(
          "\n--- PDF DOCUMENT: %s (Absolute: %s%s — extracted below; use read_file(filepath=\"%s\", start_line=...) only if later pages are needed; NEVER write Python/PdfReader scripts) ---\n[PDF_ATTACHMENT: %s]",
          disp, it.path, sz_note, it.path, it.path
        ))
      else
        local remaining = inline_budget - used_inline
        if remaining > 600 then
          local content, status, sz = read_attached_file_preview(it.path, math.min(10000, remaining))
          if status == "binary" then
            table.insert(sections, string.format("\n--- FILE: %s (Absolute: %s | Binary, %d bytes) ---", disp, it.path, sz))
          elseif content then
            used_inline = used_inline + #content
            local trunc_note = (status == "truncated") and string.format(" [preview of %d bytes — use read_file for remainder]", sz) or ""
            table.insert(sections, string.format(
              "\n--- FILE: %s (Absolute: %s%s) ---\n```\n%s\n```",
              disp, it.path, trunc_note, content
            ))
          else
            table.insert(sections, string.format("\n--- FILE: %s (Absolute: %s) ---", disp, it.path))
          end
        else
          table.insert(sections, string.format("\n--- FILE: %s (Absolute: %s — use read_file to inspect) ---", disp, it.path))
        end
      end
    end
  end

  table.insert(sections, "[/ATTACHED FILES & FOLDERS CONTEXT]")
  return table.concat(sections, "\n"), "📎 Attached: " .. table.concat(summary_labels, ", ")
end



-- Cached typography fonts for markdown rendering
local _heading_fonts = {}
local _bold_font = nil

local function get_bold_font()
  if _bold_font == nil then
    local bold_candidates = {
      USERDIR .. "/fonts/FiraCodeiScript-Bold.ttf",
      USERDIR .. "/fonts/JetBrainsMono-Bold.ttf",
      USERDIR .. "/fonts/Outfit-Bold.ttf",
    }
    if PLATFORM == "Windows" then
      local windir = os.getenv("WINDIR") or "C:\\Windows"
      table.insert(bold_candidates, windir .. "\\Fonts\\consolab.ttf")
      table.insert(bold_candidates, windir .. "\\Fonts\\seguisb.ttf")
    end
    for _, path in ipairs(bold_candidates) do
      local f = io.open(path, "rb")
      if f then
        f:close()
        local sz = style.font and (style.font.get_size and style.font:get_size() or style.font:get_height()) or (15 * (SCALE or 1))
        local ok, fnt = pcall(renderer.font.load, path, sz)
        if ok and fnt then _bold_font = fnt; break end
      end
    end
    if not _bold_font then
      _bold_font = style.font
    end
    _bold_font = get_ui_font(_bold_font)
  end
  return _bold_font
end

local function get_heading_font(level)
  local base_size = style.font and (style.font.get_size and style.font:get_size() or style.font:get_height()) or (15 * (SCALE or 1))
  local scales = {
    [1] = 1.35,
    [2] = 1.20,
    [3] = 1.10,
    [4] = 1.00,
  }
  local s = scales[level] or 1.00
  local target_size = math.floor(base_size * s)
  local key = tostring(target_size)
  if not _heading_fonts[key] then
    local bfont = get_bold_font()
    local ok, fnt = pcall(function() return bfont:copy(target_size) end)
    if not ok or not fnt then
      ok, fnt = pcall(function() return style.font:copy(target_size) end)
    end
    local raw_fnt = (ok and fnt) and fnt or (style.big_font or style.font)
    _heading_fonts[key] = get_ui_font(raw_fnt)
  end
  return _heading_fonts[key]
end

-- Matches `_italic_` only at non-alphanumeric boundaries so intraword identifiers
-- and fallback subscripts (e.g. `my_var_name`, `x_1 + x_2`) stay untouched.
local function find_delimited_underscore(text, start_idx)
  local pos = start_idx
  while pos <= #text do
    local u_s, u_e = text:find("_[^_\n]+_", pos)
    if not u_s then return nil, nil end
    local prev_ch = (u_s > 1) and text:sub(u_s - 1, u_s - 1) or ""
    local next_ch = (u_e < #text) and text:sub(u_e + 1, u_e + 1) or ""
    if not prev_ch:match("[%w]") and not next_ch:match("[%w]") then
      return u_s, u_e
    end
    pos = u_s + 1
  end
  return nil, nil
end

-- Wrap text into lines that fit within max_w pixels using given font
local function parse_inline(text)
  local segments = {}
  local s_idx = 1
  while s_idx <= #text do
    local bi_s, bi_e = text:find("%*%*%*.-%*%*%*", s_idx)
    local b_s, b_e   = text:find("%*%*.-%*%*", s_idx)
    local c_s, c_e   = text:find("`.-`", s_idx)
    local l_s, l_e   = text:find("%[.-%]%([^%)]+%)", s_idx) -- [link](url)
    local i_s, i_e   = text:find("%*[^%*\n]+%*", s_idx)     -- *italic*
    local u_s, u_e   = find_delimited_underscore(text, s_idx) -- _italic_

    local next_s, next_e, type
    local min_s = math.huge

    if bi_s and bi_s < min_s then min_s = bi_s; next_s, next_e, type = bi_s, bi_e, "bold" end
    if b_s and b_s < min_s then min_s = b_s; next_s, next_e, type = b_s, b_e, "bold" end
    if c_s and c_s < min_s then min_s = c_s; next_s, next_e, type = c_s, c_e, "code" end
    if l_s and l_s < min_s then min_s = l_s; next_s, next_e, type = l_s, l_e, "link" end
    if i_s and i_s < min_s and text:sub(i_s, i_s + 1) ~= "**" then
      min_s = i_s; next_s, next_e, type = i_s, i_e, "italic"
    end
    if u_s and u_s < min_s then
      min_s = u_s; next_s, next_e, type = u_s, u_e, "italic"
    end

    if next_s then
      if next_s > s_idx then table.insert(segments, { text = text:sub(s_idx, next_s - 1), type = "normal" }) end

      local inner_text = text:sub(next_s, next_e)
      if type == "bold" then
        if inner_text:sub(1, 3) == "***" and inner_text:sub(-3) == "***" then
          table.insert(segments, { text = inner_text:sub(4, -4), type = "bold" })
        else
          table.insert(segments, { text = inner_text:sub(3, -3), type = "bold" })
        end
      elseif type == "italic" then
        table.insert(segments, { text = inner_text:sub(2, -2), type = "italic" })
      elseif type == "code" then
        table.insert(segments, { text = inner_text:sub(2, -2), type = "code" })
      elseif type == "link" then
        local label, url = inner_text:match("%[(.-)%]%(([^%)]+)%)")
        if label and label:match("^`.-`$") then
          label = label:sub(2, -2)
          table.insert(segments, { text = label, type = "code_link", url = url })
        elseif label then
          table.insert(segments, { text = label, type = "link", url = url })
        else
          table.insert(segments, { text = inner_text, type = "normal" })
        end
      end
      s_idx = next_e + 1
    else
      table.insert(segments, { text = text:sub(s_idx), type = "normal" })
      break
    end
  end
  return segments
end

local function build_word_tokens(segments, base_font, bold_font, code_font)
  local tokens = {}
  local function get_font(type)
    if type == "code" or type == "code_link" then
      return get_ui_font(code_font)
    elseif type == "bold" and bold_font then
      return get_ui_font(bold_font)
    end
    return get_ui_font(base_font)
  end

  local extra_pad_const = math.floor(6 * (SCALE or 1))
  local function add_word(word, type, url)
    local f = get_font(type)
    local is_code_type = (type == "code" or type == "code_link")
    local extra_pad = is_code_type and extra_pad_const or 0
    local total_w = f:get_width(word) + extra_pad
    table.insert(tokens, {
      word = word,
      type = type,
      font = f,
      w = total_w,
      extra_pad = extra_pad,
      is_ws = (word:match("^%s+$") ~= nil),
      url = url,
    })
  end

  for _, seg in ipairs(segments) do
    if seg.type == "code" or seg.type == "code_link" then
      add_word(seg.text, seg.type, seg.url)
    else
      local leading_space = seg.text:match("^(%s+)")
      if leading_space then
        add_word(leading_space, seg.type, seg.url)
      end
      for word in seg.text:gmatch("%S+%s*") do
        add_word(word, seg.type, seg.url)
      end
    end
  end
  return tokens
end

local function wrap_word_tokens(tokens, max_w)
  max_w = math.max(max_w or 100, 30)
  local lines = {}
  local cur_line = {}
  local cur_w = 0

  for _, tok in ipairs(tokens) do
    local f = tok.font
    local total_w = tok.w
    if total_w > max_w then
      if cur_w > 0 then
        table.insert(lines, cur_line)
        cur_line = {}
        cur_w = 0
      end
      local chunk = ""
      for char in tok.word:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        local cw = f:get_width(chunk .. char) + tok.extra_pad
        if cw > max_w then
          if #chunk > 0 then
            table.insert(lines, {{ text = chunk, type = tok.type, font = f, width = f:get_width(chunk) + tok.extra_pad, url = tok.url }})
          end
          chunk = char
        else
          chunk = chunk .. char
        end
      end
      if #chunk > 0 then
        local cw = f:get_width(chunk) + tok.extra_pad
        table.insert(cur_line, { text = chunk, type = tok.type, font = f, width = cw, url = tok.url })
        cur_w = cw
      end
    else
      if cur_w + total_w > max_w and cur_w > 0 then
        table.insert(lines, cur_line)
        cur_line = {}
        cur_w = 0
        if tok.is_ws then goto next_tok end
      end
      if not (cur_w == 0 and #lines > 0 and tok.is_ws) then
        table.insert(cur_line, { text = tok.word, type = tok.type, font = f, width = total_w, url = tok.url })
        cur_w = cur_w + total_w
      end
    end
    ::next_tok::
  end
  if #cur_line > 0 then table.insert(lines, cur_line) end
  return lines
end

local function wrap_segments(segments, base_font, bold_font, code_font, max_w)
  local tokens = build_word_tokens(segments, base_font, bold_font, code_font)
  return wrap_word_tokens(tokens, max_w), tokens
end

local function wrap_raw_text(font, text, max_w)
  local lines = {}
  max_w = math.max(max_w or 100, 30)
  for raw_line in (text .. "\n"):gmatch("([^\n]*)\n") do
    if font:get_width(raw_line) <= max_w then
      table.insert(lines, raw_line)
    else
      local cur = ""
      for word in (raw_line .. " "):gmatch("(%S+)%s") do
        if font:get_width(word) > max_w then
          if #cur > 0 then table.insert(lines, cur); cur = "" end
          local char_cur = ""
          for char in word:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
            if font:get_width(char_cur .. char) > max_w then
              if #char_cur > 0 then table.insert(lines, char_cur) end
              char_cur = char
            else
              char_cur = char_cur .. char
            end
          end
          cur = char_cur
        else
          local try = cur == "" and word or (cur .. " " .. word)
          if font:get_width(try) > max_w then
            if #cur > 0 then table.insert(lines, cur) end
            cur = word
          else
            cur = try
          end
        end
      end
      if #cur > 0 then table.insert(lines, cur) end
    end
  end
  return lines
end

local function wrap_cell_segments(segments, base_font, bold_font, code_font, max_w, is_header)
  max_w = math.max(18 * (SCALE or 1), max_w or 60)
  local base_f = is_header and (bold_font or base_font or style.font) or (base_font or style.font)
  local bfont = bold_font or base_f
  local cfont = code_font or style.code_font
  local extra_pad_const = math.floor(4 * (SCALE or 1))

  -- Split segments on explicit newline characters (\n / <br>) first
  local raw_sublines = { {} }
  for _, seg in ipairs(segments or {}) do
    local txt = seg.text or ""
    local first = true
    for part in (txt .. "\n"):gmatch("([^\n]*)\n") do
      if not first then
        table.insert(raw_sublines, {})
      end
      first = false
      if #part > 0 then
        table.insert(raw_sublines[#raw_sublines], { text = part, type = seg.type, url = seg.url })
      end
    end
  end

  local wrapped_lines = {}
  for _, sub_segs in ipairs(raw_sublines) do
    local tokens = {}
    for _, seg in ipairs(sub_segs) do
      local ttype = is_header and (seg.type == "normal" and "bold" or seg.type) or seg.type
      local f = base_f
      if ttype == "code" or ttype == "code_link" then
        f = get_ui_font(cfont)
      elseif ttype == "bold" then
        f = get_ui_font(bfont)
      else
        f = get_ui_font(base_f)
      end
      local extra_pad = (ttype == "code" or ttype == "code_link") and extra_pad_const or 0
      if ttype == "code" or ttype == "code_link" then
        table.insert(tokens, {
          word = seg.text, type = ttype, font = f,
          w = f:get_width(seg.text) + extra_pad, extra_pad = extra_pad,
          is_ws = false, url = seg.url,
        })
      else
        local lead = seg.text:match("^(%s+)")
        if lead then
          table.insert(tokens, {
            word = lead, type = ttype, font = f,
            w = f:get_width(lead), extra_pad = 0, is_ws = true, url = seg.url,
          })
        end
        for word in seg.text:gmatch("%S+%s*") do
          table.insert(tokens, {
            word = word, type = ttype, font = f,
            w = f:get_width(word), extra_pad = 0, is_ws = false, url = seg.url,
          })
        end
      end
    end

    local sub_lines = wrap_word_tokens(tokens, max_w)
    if #sub_lines == 0 then
      table.insert(wrapped_lines, { tokens = {}, width = 0 })
    else
      for _, ln in ipairs(sub_lines) do
        -- Strip trailing whitespace width on wrapped line end for neat alignment
        local lw = 0
        for ti, tok in ipairs(ln) do
          if ti == #ln and tok.text then
            local trimmed = tok.text:gsub("%s+$", "")
            if trimmed ~= tok.text then
              tok.text = trimmed
              tok.width = tok.font:get_width(trimmed) + (tok.extra_pad or ((tok.type == "code" or tok.type == "code_link") and extra_pad_const or 0))
            end
          end
          lw = lw + (tok.width or 0)
        end
        table.insert(wrapped_lines, { tokens = ln, width = lw })
      end
    end
  end

  if #wrapped_lines == 0 then
    table.insert(wrapped_lines, { tokens = {}, width = 0 })
  end
  return wrapped_lines
end

local function layout_table_block(blk, max_w)
  local nat_cols = blk._nat_col_widths
  if not nat_cols or #nat_cols == 0 then return end
  local num_cols = #nat_cols
  local sc = SCALE or 1
  local pad_x = blk.pad_x or math.floor(10 * sc)
  local avail_w = math.max(math.floor(100 * sc), math.floor((max_w or 300) - 12 * sc))
  local total_w = blk._nat_total_w or 0

  blk.col_widths = blk.col_widths or {}
  for c = 1, num_cols do blk.col_widths[c] = nat_cols[c] end

  if total_w > 0 and total_w <= avail_w then
    local diff = avail_w - total_w
    for c = 1, num_cols do
      blk.col_widths[c] = blk.col_widths[c] + math.floor(diff * (nat_cols[c] / total_w))
    end
    local sum = 0
    for c = 1, num_cols do sum = sum + blk.col_widths[c] end
    if sum < avail_w then
      blk.col_widths[num_cols] = blk.col_widths[num_cols] + (avail_w - sum)
    end
    total_w = avail_w
  elseif total_w > avail_w and total_w > 0 then
    -- Elastic weighted compression: keep compact columns intact when possible,
    -- squeeze wide prose columns proportionally, and strictly fit within avail_w.
    local hard_min = math.max(math.floor(24 * sc), math.min(math.floor(46 * sc), math.floor(avail_w / num_cols * 0.65)))
    local fixed = {}
    local rem_w = avail_w
    local rem_nat = 0
    for c = 1, num_cols do
      rem_nat = rem_nat + nat_cols[c]
    end

    local changed = true
    while changed do
      changed = false
      local flex_nat = 0
      for c = 1, num_cols do
        if not fixed[c] then flex_nat = flex_nat + nat_cols[c] end
      end
      if flex_nat <= 0 then break end
      local ratio = rem_w / flex_nat
      for c = 1, num_cols do
        if not fixed[c] then
          local scaled = math.floor(nat_cols[c] * ratio)
          local target_min = math.min(nat_cols[c], hard_min)
          if scaled <= target_min then
            fixed[c] = target_min
            rem_w = math.max(0, rem_w - fixed[c])
            changed = true
          end
        end
      end
    end

    local flex_nat = 0
    for c = 1, num_cols do
      if not fixed[c] then flex_nat = flex_nat + nat_cols[c] end
    end
    local sum = 0
    for c = 1, num_cols do
      if fixed[c] then
        blk.col_widths[c] = fixed[c]
      elseif flex_nat > 0 then
        blk.col_widths[c] = math.max(hard_min, math.floor(nat_cols[c] * (rem_w / flex_nat)))
      else
        blk.col_widths[c] = math.floor(avail_w / num_cols)
      end
      sum = sum + blk.col_widths[c]
    end
    -- Rebalance rounding / overflow strictly to avail_w so border never overflows
    if sum > avail_w then
      local excess = sum - avail_w
      local guard = 0
      while excess > 0 and guard < 200 do
        guard = guard + 1
        local best_c = 1
        for c = 2, num_cols do
          if blk.col_widths[c] > blk.col_widths[best_c] then best_c = c end
        end
        if blk.col_widths[best_c] <= hard_min and guard > num_cols then
          blk.col_widths[best_c] = math.max(12 * sc, blk.col_widths[best_c] - 1)
          excess = excess - 1
        elseif blk.col_widths[best_c] > hard_min then
          local take = math.min(excess, blk.col_widths[best_c] - hard_min)
          blk.col_widths[best_c] = blk.col_widths[best_c] - take
          excess = excess - take
        else
          blk.col_widths[best_c] = math.max(12 * sc, blk.col_widths[best_c] - 1)
          excess = excess - 1
        end
      end
    elseif sum < avail_w then
      blk.col_widths[num_cols] = blk.col_widths[num_cols] + (avail_w - sum)
    end
    total_w = avail_w
  end
  blk.total_w = total_w

  -- Wrap all cells at allocated column widths and compute dynamic row heights
  local font = blk._font or style.font
  local bfont = blk._bfont or font
  local cfont = blk._cfont or style.code_font
  local hdr_lh = math.floor(bfont:get_height() + 4 * sc)
  local row_lh = math.floor(font:get_height() + 4 * sc)
  local v_pad = math.floor(6 * sc)

  blk.wrapped_headers = {}
  local max_hdr_lines = 1
  for c = 1, num_cols do
    local inner_w = math.max(18 * sc, blk.col_widths[c] - 2 * pad_x)
    local wlines = wrap_cell_segments(blk.parsed_headers[c], font, bfont, cfont, inner_w, true)
    blk.wrapped_headers[c] = wlines
    if #wlines > max_hdr_lines then max_hdr_lines = #wlines end
  end
  blk.hdr_line_h = hdr_lh
  blk.hdr_v_pad = v_pad
  blk.hdr_h = math.max(math.floor(bfont:get_height() + 14 * sc), max_hdr_lines * hdr_lh + 2 * v_pad)

  blk.wrapped_rows = {}
  blk.row_heights = {}
  blk.row_offsets = {}
  blk.row_line_h = row_lh
  blk.row_v_pad = v_pad
  local cur_y = 0
  for r_idx, row_segs in ipairs(blk.parsed_rows or {}) do
    local w_row = {}
    local max_r_lines = 1
    for c = 1, num_cols do
      local inner_w = math.max(18 * sc, blk.col_widths[c] - 2 * pad_x)
      local wlines = wrap_cell_segments(row_segs[c], font, bfont, cfont, inner_w, false)
      w_row[c] = wlines
      if #wlines > max_r_lines then max_r_lines = #wlines end
    end
    local rh = math.max(math.floor(font:get_height() + 12 * sc), max_r_lines * row_lh + 2 * v_pad)
    blk.wrapped_rows[r_idx] = w_row
    blk.row_heights[r_idx] = rh
    blk.row_offsets[r_idx] = cur_y
    cur_y = cur_y + rh
  end
  blk.row_h = blk.row_heights[1] or math.floor(font:get_height() + 12 * sc)
  blk.total_h = blk.hdr_h + cur_y
end

local function parse_table_block(table_text, base_font, bold_font, code_font, max_w)
  local raw_lines = {}
  for line in (table_text .. "\n"):gmatch("([^\n]*)\n") do
    line = line:match("^%s*(.-)%s*$")
    if #line > 0 then
      table.insert(raw_lines, line)
    end
  end
  if #raw_lines == 0 then return nil end

  local function split_row(line)
    local inner = line:gsub("\\|", "\001")
    if inner:sub(1, 1) == "|" then inner = inner:sub(2) end
    if inner:sub(-1) == "|" then inner = inner:sub(1, -2) end
    local cells = {}
    for cell in (inner .. "|"):gmatch("(.-)|") do
      local cleaned = (cell:match("^%s*(.-)%s*$") or ""):gsub("\001", "|")
      cleaned = cleaned:gsub("<[bB][rR]%s*/?>", "\n")
      table.insert(cells, cleaned)
    end
    return cells
  end

  local all_rows = {}
  for _, line in ipairs(raw_lines) do
    table.insert(all_rows, split_row(line))
  end

  if #all_rows == 0 then return nil end

  local headers = all_rows[1]
  local aligns = {}
  local data_start = 2

  -- Check if second row is divider row: |:---|:---:|---:|
  if #all_rows >= 2 then
    local is_sep = true
    local row2 = all_rows[2]
    for _, cell in ipairs(row2) do
      if not cell:match("^:?%-+:?$") and cell ~= "" then
        is_sep = false
        break
      end
    end
    if is_sep then
      data_start = 3
      for c_idx, cell in ipairs(row2) do
        local left = cell:sub(1, 1) == ":"
        local right = cell:sub(-1) == ":"
        if left and right then
          aligns[c_idx] = "center"
        elseif right then
          aligns[c_idx] = "right"
        else
          aligns[c_idx] = "left"
        end
      end
    end
  end

  local num_cols = #headers
  if num_cols == 0 then return nil end
  for i = 1, num_cols do
    if not aligns[i] then aligns[i] = "left" end
  end

  local rows = {}
  for i = data_start, #all_rows do
    local r = all_rows[i]
    local row_cells = {}
    for c = 1, num_cols do
      table.insert(row_cells, r[c] or "")
    end
    table.insert(rows, row_cells)
  end

  local font = base_font or style.font
  local bfont = bold_font or font
  local cfont = code_font or style.code_font

  local function measure_cell_nat(segs, default_font)
    local max_sub_w = 0
    local cur_w = 0
    for _, s in ipairs(segs) do
      local sf = (s.type == "code" or s.type == "code_link") and cfont or ((s.type == "bold") and bfont or default_font)
      local txt = s.text or ""
      if txt:find("\n") then
        local first = true
        for part in (txt .. "\n"):gmatch("([^\n]*)\n") do
          if not first then
            if cur_w > max_sub_w then max_sub_w = cur_w end
            cur_w = 0
          end
          first = false
          cur_w = cur_w + sf:get_width(part)
        end
      else
        local sw = sf:get_width(txt)
        s._w = sw
        cur_w = cur_w + sw
      end
    end
    if cur_w > max_sub_w then max_sub_w = cur_w end
    return max_sub_w
  end

  local col_widths = {}
  local parsed_headers = {}
  local hdr_widths = {}
  for c = 1, num_cols do
    local segs = parse_inline(headers[c])
    local w = measure_cell_nat(segs, bfont)
    col_widths[c] = math.max(col_widths[c] or 0, w)
    hdr_widths[c] = w
    parsed_headers[c] = segs
  end

  local parsed_rows = {}
  local row_widths = {}
  for _, r in ipairs(rows) do
    local row_segs = {}
    local r_ws = {}
    for c = 1, num_cols do
      local segs = parse_inline(r[c])
      local w = measure_cell_nat(segs, font)
      col_widths[c] = math.max(col_widths[c] or 0, w)
      row_segs[c] = segs
      r_ws[c] = w
    end
    table.insert(parsed_rows, row_segs)
    table.insert(row_widths, r_ws)
  end

  local pad_x = math.floor(10 * (SCALE or 1))
  local nat_col_widths = {}
  local nat_total_w = 0
  for c = 1, num_cols do
    nat_col_widths[c] = col_widths[c] + 2 * pad_x
    nat_total_w = nat_total_w + nat_col_widths[c]
  end

  local blk = {
    type = "table",
    headers = headers,
    parsed_headers = parsed_headers,
    hdr_widths = hdr_widths,
    aligns = aligns,
    rows = rows,
    parsed_rows = parsed_rows,
    row_widths = row_widths,
    _nat_col_widths = nat_col_widths,
    _nat_total_w = nat_total_w,
    _font = font,
    _bfont = bfont,
    _cfont = cfont,
    col_widths = {},
    total_w = 0,
    total_h = 0,
    hdr_h = 0,
    row_h = 0,
    pad_x = pad_x,
    raw_text = table_text,
  }
  layout_table_block(blk, max_w)
  return blk
end

local function rescale_table_block(blk, max_w)
  layout_table_block(blk, max_w)
end

local function parse_blocks(text, base_font, code_font, max_w)
  local blocks = {}
  local is_code = false
  local cur_text = ""
  local cur_lang = ""
  local bold_font = get_bold_font()
  
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    line = line:gsub("\r$", "")
    local lang_match = line:match("^%s*```(%w*)")
    if lang_match then
      if #cur_text > 0 then
        cur_text = cur_text:gsub("\n$", "")
        if is_code then
          table.insert(blocks, { type = "code", lang = cur_lang, _raw_source = cur_text, raw_lines = wrap_raw_text(code_font, cur_text, max_w) })
        else
          table.insert(blocks, { type = "text", raw = cur_text })
        end
      end
      cur_text = ""
      is_code = not is_code
      if is_code then cur_lang = lang_match end
    else
      cur_text = cur_text .. line .. "\n"
    end
  end
  
  if #cur_text > 0 then
    cur_text = cur_text:gsub("\n$", "")
    if is_code then
      table.insert(blocks, { type = "code", lang = cur_lang, _raw_source = cur_text, raw_lines = wrap_raw_text(code_font, cur_text, max_w) })
    else
      table.insert(blocks, { type = "text", raw = cur_text })
    end
  end
  
  -- post-process text blocks line by line for headers, tables, dividers, quotes, and lists
  local final_blocks = {}
  for _, blk in ipairs(blocks) do
    if blk.type == "code" then
      table.insert(final_blocks, blk)
    else
      local cur_table = ""
      
      local function flush_table()
        if #cur_table > 0 then
          cur_table = cur_table:gsub("\n$", "")
          local tbl_blk = parse_table_block(cur_table, base_font, bold_font, code_font, max_w)
          if tbl_blk then
            table.insert(final_blocks, tbl_blk)
          else
            table.insert(final_blocks, { type = "code", lang = "txt", _raw_source = cur_table, raw_lines = wrap_raw_text(code_font, cur_table, max_w) })
          end
          cur_table = ""
        end
      end
      
      local src_raw = (math_renderer and math_renderer.compile_markdown_text)
        and math_renderer.compile_markdown_text(blk.raw)
        or blk.raw
      for line in (src_raw .. "\n"):gmatch("([^\n]*)\n") do
        line = line:gsub("\r$", "")
        if line:match("^%s*%[AGENT%]%s*Using tool:") or line:match("^%s*Using tool:") then
          -- ignore leaked raw tool execution lines from history
        else
          local is_table = line:match("^%s*|.*|%s*$") ~= nil
          if is_table then
            cur_table = cur_table .. line .. "\n"
          else
            flush_table()
            if #line > 0 then
              -- Check for divider line: --- or *** or ___
              if line:match("^%s*[%-%*_][%-%*_][%-%*_]+%s*$") then
                table.insert(final_blocks, { type = "divider" })
              -- Check for blockquote: > text
              elseif line:match("^%s*>%s?(.*)") then
                local q_text = line:match("^%s*>%s?(.*)")
                local segments = parse_inline(q_text)
                local wrapped, wtoks = wrap_segments(segments, style.font, bold_font, style.code_font, max_w - 16 * (SCALE or 1))
                table.insert(final_blocks, { type = "quote", wrapped_lines = wrapped, _word_tokens = wtoks })
              else
                local header = line:match("^%s*(#+)%s")
                local list_bullet = line:match("^%s*[%-%*]%s+(.*)")
                local list_num_digits, list_num_text = line:match("^%s*(%d+)[%.)]%s*(.*)")
                local level = header and #header or 0
                
                local list_prefix = nil
                local clean_line = line
                if header then
                  clean_line = line:gsub("^%s*#+%s*", "")
                elseif list_bullet then
                  clean_line = list_bullet
                  list_prefix = "• "
                elseif list_num_digits and list_num_text then
                  clean_line = list_num_text
                  -- Strip accidental double-numbering (e.g. '1. 1. text' or '1. 1 text')
                  clean_line = clean_line:gsub("^%s*%d+[%.)]%s*", "")
                  list_prefix = list_num_digits .. ". "
                end
                
                local f = (level > 0) and get_heading_font(level) or (base_font or style.font)
                local lh = (level > 0) and math.floor(f:get_height() * 1.3) or (f:get_height() + 2 * (SCALE or 1))
                local prefix_w = list_prefix and f:get_width(list_prefix) or 0
                local segments = parse_inline(clean_line)
                local wrapped, wtoks = wrap_segments(segments, f, bold_font, code_font, max_w - prefix_w)
                
                table.insert(final_blocks, {
                  type = "paragraph",
                  level = level,
                  font = f,
                  lh = lh,
                  list_prefix = list_prefix,
                  _prefix_w = prefix_w,
                  _word_tokens = wtoks,
                  wrapped_lines = wrapped,
                })
              end
            else
              table.insert(final_blocks, { type = "empty" })
            end
          end
        end
      end
      flush_table()
    end
  end
  return final_blocks
end

-- Fast width-only reflow reusing pre-parsed markdown tokens, pre-measured word widths,
-- and natural table widths — preserves cached code syntax tokens for unchanged lines.
local function rewrap_blocks(blocks, code_font, max_w)
  if not blocks then return end
  local q_pad = 16 * (SCALE or 1)
  for _, blk in ipairs(blocks) do
    if blk.type == "paragraph" and blk._word_tokens then
      blk.wrapped_lines = wrap_word_tokens(blk._word_tokens, max_w - (blk._prefix_w or 0))
      blk._h = nil
    elseif blk.type == "quote" and blk._word_tokens then
      blk.wrapped_lines = wrap_word_tokens(blk._word_tokens, max_w - q_pad)
      blk._h = nil
    elseif blk.type == "table" then
      rescale_table_block(blk, max_w)
      blk._h = nil
    elseif blk.type == "code" and blk._raw_source then
      -- Preserve existing line tokens in a lookup before re-wrapping code lines
      if blk._tokenized_lines and blk.raw_lines then
        blk._tok_by_text = blk._tok_by_text or {}
        for i, rl in ipairs(blk.raw_lines) do
          if blk._tokenized_lines[i] then
            blk._tok_by_text[rl] = blk._tokenized_lines[i]
          end
        end
      end
      local new_lines = wrap_raw_text(code_font, blk._raw_source, max_w)
      if blk.raw_lines and #new_lines == #blk.raw_lines then
        local same = true
        for i = 1, #new_lines do
          if new_lines[i] ~= blk.raw_lines[i] then same = false; break end
        end
        if same then goto next_blk end
      end
      blk.raw_lines = new_lines
      blk._h = nil
      if blk._tok_by_text then
        local mapped = {}
        local all_hit = true
        for i, rl in ipairs(new_lines) do
          local cached = blk._tok_by_text[rl]
          if not cached then all_hit = false; break end
          mapped[i] = cached
        end
        if all_hit then
          blk._tokenized_lines = mapped
          blk._tokenized_n = #new_lines
        else
          blk._tokenized_lines = nil
          blk._tokenized_n = nil
        end
      else
        blk._tokenized_lines = nil
        blk._tokenized_n = nil
      end
    end
    ::next_blk::
  end
end

-- ── View ──────────────────────────────────────────────────────────────────────
local AGView    = View:extend()
local instance  = nil
local node_built = false

local PRESET_JDS = {
  { name = "Full Stack Dev", jd = "Full Stack Developer. Modern stack: TypeScript, React, Node.js (NestJS or Express), PostgreSQL, Prisma/Drizzle, Redis, Docker, AWS/GCP, CI/CD (GitHub Actions), REST + tRPC/GraphQL. Own features end-to-end: schema design, API, UI, deployment. Expect system design, auth flows, DB modeling, performance." },
  { name = "Software Engineer", jd = "Software Engineer (Product). Strong CS fundamentals: data structures, algorithms, OOP/design patterns. Stack-agnostic but prefer modern: TypeScript/Python, React or similar, cloud-native. Expect clean code, testing habits, debugging methodology, trade-off reasoning." },
  { name = "Backend Engineer", jd = "Backend Engineer. Deep expertise: distributed systems, API design (REST/gRPC), database internals (Postgres/MySQL), caching strategies, message queues (Kafka/RabbitMQ/SQS), microservices, observability (OpenTelemetry), Kubernetes, Terraform/IaC. Expect concurrency, consistency, failure-mode questions." },
  { name = "DevOps / SRE / Platform", jd = "DevOps/SRE/Platform Engineer. Kubernetes deep dive, Helm, Istio/service mesh, Terraform/Pulumi, CI/CD pipelines, GitOps (ArgoCD/Flux), observability stack (Prometheus/Grafana/Loki), incident response, SLOs/SLIs, cloud (AWS/GCP/Azure), Linux internals, scripting (Python/Go/Bash). Expect failure scenarios and reliability trade-offs." },
  { name = "AI Engineer", jd = "AI Engineer. LLMs: prompting, fine-tuning (LoRA/QLoRA), RAG pipelines, embeddings, vector DBs (pgvector/Pinecone/Weaviate), evals, agent frameworks (LangGraph/CrewAI), inference optimization (vLLM/TensorRT), Python + PyTorch/JAX, MLOps (experiment tracking, deployment). Expect architecture + practical trade-offs." },
  { name = "Flutter Developer", jd = "Flutter Developer. Dart mastery, widget architecture, state management (Riverpod/BLoC), navigation, performance profiling, platform channels, Firebase/backend integration, CI/CD for mobile, app store deployment, clean architecture. Expect widget lifecycle, rendering pipeline, memory management questions." },
  { name = "DSA (Any Language)", no_resume = true, supports_lang = true, default_type = "technical", jd = "Data Structures & Algorithms (DSA) Interview — No resume required. Focus purely on problem-solving, algorithmic thinking, clean implementation, and time/space complexity analysis. Topics: arrays, strings, hashing, two pointers, sliding window, binary search, linked lists, stacks/queues, trees, graphs (BFS/DFS/shortest path), heaps, tries, backtracking, greedy, and dynamic programming. Ask one problem at a time, probe edge cases, and ask for optimizations before concluding." },
  { name = "System Design", no_resume = true, default_type = "technical", jd = "System Design Interview — No resume required. Focus on scalable distributed architecture end-to-end: requirements clarification (functional/non-functional), back-of-the-envelope capacity estimation, API & data schema design, load balancing, caching strategies, DB sharding/replication (SQL vs NoSQL), async queues/event streaming, consistency/CAP trade-offs, rate limiting, observability, and failure modes. Challenge bottlenecks and probe trade-offs verbally (do NOT start a coding round unless explicitly asking for pseudocode/schema)." },
  { name = "AI — Agentic", no_resume = true, default_type = "technical", jd = "Agentic AI Interview — No resume required. Focus on autonomous AI agents and orchestration: tool/function calling, planning & ReAct/reflection loops, multi-agent architectures (handoffs, supervisor/worker, swarms), memory & context management, MCP integration, sandboxing & guardrails, human-in-the-loop approvals, error recovery/retries, latency/token cost optimization, and agent evaluation benchmarks." },
  { name = "AI — Generative", no_resume = true, default_type = "technical", jd = "Generative AI Interview — No resume required. Focus on LLMs & generative systems: transformer/attention architecture, prompting & structured outputs, RAG pipelines (chunking, embeddings, hybrid retrieval, reranking), fine-tuning (SFT, LoRA/QLoRA, DPO), multimodal generation basics, hallucination mitigation & grounding, evals (faithfulness, relevance), quantization, and serving/inference optimization (KV cache, batching, vLLM)." },
  { name = "AI — Fundamentals", no_resume = true, default_type = "technical", jd = "AI & Machine Learning Fundamentals Interview — No resume required. Focus on core ML/AI concepts: supervised vs unsupervised learning, bias-variance trade-off, regularization (L1/L2/dropout), feature engineering, linear/logistic models, trees/random forests/gradient boosting (XGBoost), neural networks & backpropagation, optimization (SGD/Adam), evaluation metrics (precision, recall, F1, ROC-AUC), overfitting, class imbalance, and practical model deployment/monitoring." },
}

local INTERVIEW_LANGUAGES = {
  { id = "python",     label = "Python",     ext = ".py"   },
  { id = "cpp",        label = "C++",        ext = ".cpp"  },
  { id = "java",       label = "Java",       ext = ".java" },
  { id = "javascript", label = "JavaScript", ext = ".js"   },
  { id = "typescript", label = "TypeScript", ext = ".ts"   },
  { id = "go",         label = "Go",         ext = ".go"   },
  { id = "rust",       label = "Rust",       ext = ".rs"   },
  { id = "c",          label = "C",          ext = ".c"    },
  { id = "csharp",     label = "C#",         ext = ".cs"   },
  { id = "ruby",       label = "Ruby",       ext = ".rb"   },
}

local INTERVIEW_DSA_SOURCES = {
  { id = "mixed",    label = "Auto (LC + OA)" },
  { id = "leetcode", label = "LeetCode"       },
  { id = "oa",       label = "Recent OA"      },
  { id = "ai",       label = "AI Original"    },
}

-- ── Model list parser ─────────────────────────────────────────────────────────
local function parse_model_list(raw)
  local models = {}
  for line in raw:gmatch("([^\n]+)") do
    line = line:match("^%s*(.-)%s*$")
    if #line > 0 then
      local limited = line:lower():match("limit") or line:lower():match("quota")
                   or line:lower():match("unavail") or line:lower():match("exhausted")
                   or line:lower():match("exceeded") or line:lower():match("over")
      local name = line:gsub("%s*%(.*%)%s*$", ""):gsub("%s+$", "")
      if #name > 0 then
        table.insert(models, { name = name, limited = limited and true or false })
      end
    end
  end
  return models
end

-- Parse real model names from agy PTY bridge output
-- Filters out spinner animation lines and "Fetching..." status lines
local function parse_pty_model_list(raw)
  local models = {}
  local seen = {}
  for line in (raw .. "\n"):gmatch("([^\r\n]*)\r?\n") do
    line = line:match("^%s*(.-)%s*$")
    -- Skip blank, known spinner patterns, and fetching/loading status lines
    if #line > 0
      and not line:lower():match("^%s*fetching")
      and not line:lower():match("^%s*loading")
      and #line > 3  -- skip single spinner chars like ⠋ ⠙ etc
      and not seen[line]
    then
      seen[line] = true
      local name = line
      local usage = nil
      local limited = false
      
      -- Parse usage e.g. "Gemini 1.5 Pro (50/50)"
      local base_name, u1, u2 = line:match("^(.-)%s*[%-]?%s*[%[%(]?(%d+)/(%d+)[^%]%)]*[%]%)]?%s*$")
      if base_name and u1 and u2 then
        name = base_name
        usage = u1 .. PATHSEP .. u2
        limited = (tonumber(u1) >= tonumber(u2))
      else
        local base_name2, pct = line:match("^(.-)%s*[%-]?%s*[%[%(]?weekly usage (%d+)%%[^%]%)]*[%]%)]?%s*$")
        if not base_name2 then
          base_name2, pct = line:match("^(.-)%s*[%-]?%s*[%[%(]?(%d+)%%[^%]%)]*[%]%)]?%s*$")
        end
        if base_name2 and pct then
          name = base_name2
          usage = pct .. "%"
          limited = (tonumber(pct) == 0) or (tonumber(pct) >= 100)
        else
          base_name, u1, u2 = line:match("^(.-)%s+(%d+)%s*/%s*(%d+)%s*$")
          if base_name and u1 and u2 then
            name = base_name
            usage = u1 .. PATHSEP .. u2
            limited = (tonumber(u1) >= tonumber(u2))
          elseif line:lower():match("%(locked%)") or line:lower():match("%(pro tier%)") or line:lower():match("%(exhausted%)") or line:lower():match("%(requires pro%)") then
            limited = true
          end
        end
      end
      table.insert(models, { name = name, usage = usage, limited = limited })
    end
  end
  return models
end

-- A session is { role="user"|"ai", text=string, lines={} }
function AGView:new()
  AGView.super.new(self)
  self.visible     = true
  self.target_size = config.antigravity.target_width * SCALE
  self.size.x      = 0
  self.scrollable  = true
  self.chats = {}
  self.active_idx = 0
  self.hover_btn = nil
  self.hover_send = false
  self.hover_header_undo = false
  pcall(function()
    if config.plugins.ai_undo == false then return end
    local u = core.ai_undo or require("plugins.ai_undo")
    if type(u) == "table" and u.on_change then
      u.on_change(function(cp_id, is_undone)
        for _, ch in ipairs(self.chats or {}) do
          for _, sess in ipairs(ch.sessions or {}) do
            if type(sess.ai_checkpoint) == "table" and sess.ai_checkpoint.checkpoint_id == cp_id then
              sess.ai_checkpoint.undone = (is_undone == true)
            end
          end
        end
        core.redraw = true
      end)
    end
  end)
  pcall(function()
    if config.plugins.ai_branch_isolation == false then return end
    local b = core.ai_branch or require("plugins.ai_branch_isolation")
    if type(b) == "table" and b.on_status then
      b.on_status(function(wt_id, new_status)
        for _, ch in ipairs(self.chats or {}) do
          for _, sess in ipairs(ch.sessions or {}) do
            if type(sess.ai_worktree) == "table" and sess.ai_worktree.worktree_id == wt_id then
              sess.ai_worktree.status = new_status
            end
          end
        end
        core.redraw = true
      end)
    end
  end)
  self.hover_attach = false
  self.hover_attach_chip_idx = nil
  self.hover_attach_chip_del_idx = nil
  self._attach_chip_rects = {}
  self._attach_chip_del_rects = {}
  self._drop_flash_until = 0
  self._dnd_hover = nil
  self._gen_img_rects = {}
  self.hover_gen_img = nil
  self.tick = 0
  self.enable_tools = true
  self:_add_chat()
  self:_ensure_bg_poller()
  pcall(function()
    local ig = USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "image_generator.py"
    if system.get_file_info(ig) then
      process.start({ resolve_python_bin(), ig, "--gc" }, { stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD })
    end
  end)
  -- Model picker state (per-tool caches stored in self.tool_model_lists)
  self.tool_model_lists  = {}    -- map: tool_id → [{name,limited}]
  self.model_list        = {}    -- current tool's model list (for draw compat)
  self.model_proc        = nil   -- background process fetching model list
  self._model_raw        = ""    -- accumulated stdout from model_proc
  self._model_raw_tool   = nil   -- which tool this raw data is for
  self.show_model_picker = false -- dropdown open/closed
  self.hover_model_btn   = false
  self.hover_model_idx   = nil
  self._model_rect       = nil
  self._mpicker_rects    = {}
  self.temp_files        = {}
  -- Tool picker state
  self.show_tool_picker  = false
  self.hover_tool_idx    = nil
  self._tool_picker_rects = {}
  self._tool_hdr_rect    = nil
  self._model_cache_ts   = {}   -- tool_id -> unix timestamp of last successful fetch
  self.auth_status = "logged_in"
  -- Interview mode state
  self.show_interview_modal = false
  self.interview_config = {
    jd_text = "",
    jd_name = nil,
    no_resume = false,
    supports_lang = false,
    teacher_mode = false,
    preferred_lang = "python",
    preferred_ext = ".py",
    dsa_source = "mixed",      -- "mixed" | "leetcode" | "oa" | "ai"
    resume_file = nil,
    resume_text = "",
    interview_type = "mixed",  -- "technical", "hr", "mixed"
    difficulty = "medium",    -- "medium", "hard"
    duration_minutes = 30,
  }
  self.interview_active = false
  self.interview_questions_asked = 0
  self.interview_responses = {}
  self.interview_start_time = nil
  self.interview_system_prompt = nil
  self.interview_agent_notes = nil
  self.interview_team = nil
  self._interview_modal_rects = {}
  self._interview_file_pickers = { resume = false }
  self._interview_text_inputs = { resume = false }
  -- Interviewer voice rotation for AI Teams
  self.interview_voice_rotation = 0
  self.interviewer_voices = {
    -- Technical Evaluator voice (deeper, authoritative)
    technical = "L8fc0nX2ixLV6SQXn5la",  -- Adam (low, authoritative)
    -- Behavioral Assessor voice (calm, empathetic)
    behavioral = "AZnzlk1XvdvUeBnXmlld",  -- Bella (friendly, clear)
    -- HR Specialist voice (professional, warm)
    hr = "EXAVITQu4vr4xnSDxMaL",  -- Sarah (default, professional)
  }
  rawset(_G, "_ag_instance", self)
  -- Load cached models from disk immediately (so picker is instant, no wait)
  core.add_thread(function()
    coroutine.yield(0.1)  -- yield one frame so AGView is fully registered first
    self:_warm_model_cache()
  end)
end

-- Get per-tool config (creates lazily)
function AGView:_tool_cfg(tool_id)
  config.ai_sidebar = config.ai_sidebar or {}
  config.ai_sidebar.tool_state = config.ai_sidebar.tool_state or {}
  tool_id = tool_id or config.ai_sidebar.active_tool or "agy"
  if not config.ai_sidebar.tool_state[tool_id] then
    config.ai_sidebar.tool_state[tool_id] = {
      selected_model = nil,
      last_session   = nil,
    }
  end
  return config.ai_sidebar.tool_state[tool_id]
end

-- Return the active tool definition from registry
function AGView:_active_tool()
  local id = config.ai_sidebar.active_tool or "agy"
  return AI_TOOLS.get(id)
end

-- Return the active tool's binary path
function AGView:_active_bin()
  local id = config.ai_sidebar.active_tool or "agy"
  local det = config.ai_sidebar.detected or {}
  if det[id] and det[id].bin then return det[id].bin end
  if id == "cloud_api" then
    return "python"
  end
  if id == "agy" then
    return config.antigravity.cli or "agy"
  end
  local tool = AI_TOOLS and AI_TOOLS.get(id)
  if tool and tool.bins and #tool.bins > 0 then
    return tool.bins[1]
  end
  return config.antigravity.cli  -- fallback to AGY
end

-- Return the active tool's selected model
function AGView:_active_model()
  local id = config.ai_sidebar.active_tool or "agy"
  local tc = self:_tool_cfg(id)
  if tc.selected_model then return tc.selected_model end
  -- Fallback: use legacy config.antigravity.selected_model for agy
  if id == "agy" then return config.antigravity.selected_model end
  return nil
end

-- Set the active tool's selected model
function AGView:_set_active_model(name)
  local id = config.ai_sidebar.active_tool or "agy"
  local tc = self:_tool_cfg(id)
  tc.selected_model = name
  -- Keep legacy compat for agy
  if id == "agy" then config.antigravity.selected_model = name end
end

-- Sync self.model_list to current tool's cached list
function AGView:_sync_model_list()
  local id = config.ai_sidebar.active_tool or "agy"
  if self.tool_model_lists[id] and #self.tool_model_lists[id] > 0 then
    if id == "cloud_api" then
      local tc = self:_tool_cfg("cloud_api")
      local prov = tc.active_provider or (tc.selected_model and tc.selected_model:match("^([^/]+)/"))
      if prov then
        local filtered = {}
        for _, m in ipairs(self.tool_model_lists["cloud_api"]) do
          if m.name and m.name:match("^" .. prov .. "[/\\]") then
            table.insert(filtered, m)
          end
        end
        if #filtered > 0 then
          self.model_list = filtered
          return
        end
      end
    end
    self.model_list = self.tool_model_lists[id]
  end
end

-- Called by the node system when the user drags the resize divider
function AGView:set_target_size(axis, value)
  if axis == "x" then
    local clamped = math.max(180 * SCALE, value)  -- minimum 180px
    if self.target_size and math.abs(clamped - self.target_size) >= 1 and (self.size.x or 0) >= 40 * SCALE then
      self._drag_resize_deadline = system.get_time() + 0.14
    end
    self.target_size = clamped
    self._toggle_anim = nil
    self._anim_target = self.visible and clamped or 0
    if self.visible then
      self.size.x = clamped
    end
    return true
  end
end

function AGView:_update_mentions()
  local mention_prefix = self:state().input:match("@([^%s]*)$")
  if mention_prefix then
    self:state().mention_suggestions = get_mention_suggestions(mention_prefix)
    self:state().mention_idx = 1
  else
    self:state().mention_suggestions = nil
  end
  core.redraw = true
end

function AGView:get_name() return "Aether" end

function AGView:state()
  return self.chats[self.active_idx]
end

function AGView:_add_chat()
  local c = {
    input = "",
    cursor = 0,
    status = "idle",
    process = nil,
    tmpfile = nil,
    scroll_y = 0,
    target_scroll_y = 0,
    max_scroll = 0,
    sessions = {},
    has_session = false,
    warned_slow = false,
    started_at = 0,
    _chat_started_at = 0,
    _ai_buf = "",
    _ai_displayed_chars = 0,
    mention_suggestions = nil,
    mention_idx = 1,
    attached_items = {},
    scroll_to_bottom = true,
    message_queue = {},
    history = { { input = "", cursor = 0 } },
    history_idx = 1,
  }
  table.insert(self.chats, c)
  self.active_idx = #self.chats
end

function AGView:_push_history(new_input, new_cursor)
  local st = self:state()
  new_input = new_input or ""
  new_cursor = new_cursor or #new_input

  if not st.history or #st.history == 0 then
    st.history = { { input = "", cursor = 0 } }
    st.history_idx = 1
  end

  local cur_entry = st.history[st.history_idx]
  if cur_entry and cur_entry.input == new_input and cur_entry.cursor == new_cursor then
    st.input = new_input
    st.cursor = new_cursor
    return
  end

  -- Truncate redo stack beyond current index
  while #st.history > st.history_idx do
    table.remove(st.history)
  end

  table.insert(st.history, { input = new_input, cursor = new_cursor })
  if #st.history > 200 then
    table.remove(st.history, 1)
  end
  st.history_idx = #st.history

  st.input = new_input
  st.cursor = new_cursor
  st.select_anchor = nil
  self:_update_mentions()
  core.redraw = true
end

function AGView:undo()
  local st = self:state()
  if not st.history or st.history_idx <= 1 then return false end
  st.history_idx = st.history_idx - 1
  local entry = st.history[st.history_idx]
  if entry then
    st.input = entry.input or ""
    st.cursor = math.min(#st.input, entry.cursor or #st.input)
    st.select_anchor = nil
    self:_update_mentions()
    core.redraw = true
    return true
  end
  return false
end

function AGView:redo()
  local st = self:state()
  if not st.history or st.history_idx >= #st.history then return false end
  st.history_idx = st.history_idx + 1
  local entry = st.history[st.history_idx]
  if entry then
    st.input = entry.input or ""
    st.cursor = math.min(#st.input, entry.cursor or #st.input)
    st.select_anchor = nil
    self:_update_mentions()
    core.redraw = true
    return true
  end
  return false
end


local function _session_lines(self, text, role)
  local pad  = 10 * SCALE
  local w    = self.size.x - 2 * pad - 8 * SCALE
  local font = role == "user" and style.font or style.code_font
  return wrap_raw_text(font, text, w)
end

function AGView:_add_session(role, text)
  local entry = { role = role, text = text, lines = {} }
  -- compute wrapped lines lazily in draw (size might not be set yet)
  table.insert(self:state().sessions, entry)
end

local function parse_iso_timestamp(str)
  if not str then return nil end
  local y, m, d, h, min, s = str:match("(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)Z")
  if y then
    return os.time({year=y, month=m, day=d, hour=h, min=min, sec=s})
  end
  return nil
end

function AGView:show_resume_picker_opencode()
  local id  = "opencode"
  local det = config.ai_sidebar.detected or {}
  if not det[id] then
    self:_add_session("ai", "OpenCode is not installed or not detected.")
    self:state().scroll_to_bottom = true
    core.redraw = true
    return
  end
  local tool = AI_TOOLS.get(id)
  local bin  = det[id].bin
  local argv = tool.build_sessions_argv(bin)
  local ok, p2 = pcall(process.start, argv, {
    stdout = process.REDIRECT_PIPE,
    stderr = process.REDIRECT_PIPE
  })
  if not ok or not p2 then
    self:_add_session("ai", "Could not fetch OpenCode sessions.")
    self:state().scroll_to_bottom = true
    core.redraw = true
    return
  end
  core.add_thread(function()
    local deadline = os.clock() + 2
    local out_tbl = {}
    while os.clock() < deadline do
      local chunk = p2:read_stdout(4096)
      if chunk and #chunk > 0 then table.insert(out_tbl, chunk) end
      if p2:returncode() ~= nil then break end
      coroutine.yield(0.05)
    end
    local out = table.concat(out_tbl)
    local sessions = tool.parse_sessions(out)
  if #sessions == 0 then
    self:_add_session("ai", "No OpenCode sessions found.")
    self:state().scroll_to_bottom = true
    core.redraw = true
    return
  end
  local items = {}
  for _, s in ipairs(sessions) do
    table.insert(items, { text = s.title or s.id, cid = s.id })
  end
  core.command_view:enter("Select OpenCode Session to Resume", {
    submit = function(text, item)
      if item and item.cid then
        if self:state().process or #self:state().sessions > 0 then
          self:_add_chat()
        end
        self:state().cid = item.cid
        self:state().has_session = true
        self:_add_session("ai", "Resumed OpenCode session: " .. item.text)
        self:state().scroll_to_bottom = true
        core.redraw = true
      end
    end,
    suggest = function(text)
      if text == "" then return items end
      local res = {}
      for _, item in ipairs(items) do
        if item.text:lower():find(text:lower(), 1, true) then
          table.insert(res, item)
        end
      end
      return res
    end
  })
  end)
end

function AGView:show_resume_picker()
  local base_dir = (os.getenv("USERPROFILE") or os.getenv("HOME"))
  local brain_path = base_dir .. PATHSEP .. ".gemini/antigravity-cli/brain"
  
  local files = system.list_dir(brain_path)
  if not files then
    self:_add_session("ai", "Could not find brain directory at " .. brain_path)
    self:state().scroll_to_bottom = true
    core.redraw = true
    return
  end
  
  -- Parse conversation metadata for accurate titles, steps, and agents
  local cache_path = base_dir .. PATHSEP .. ".gemini/antigravity-cli/cache/conversation_metadata.json"
  local cache_f = io.open(cache_path, "r")
  local meta = {}
  if cache_f then
    local current_cid = nil
    for line in cache_f:lines() do
      local cid = line:match('"(%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x)"%s*:%s*{')
      if cid then
        current_cid = cid
        meta[current_cid] = { preview = "", steps = 0, agent = "" }
      elseif current_cid then
        local preview = line:match('"Preview"%s*:%s*"([^"]*)"')
        if preview then meta[current_cid].preview = preview:gsub('\\"', '"'):gsub("\\n", " "):gsub("\\u0026", "&") end
        
        local steps = line:match('"NumSteps"%s*:%s*(%d+)')
        if steps then meta[current_cid].steps = tonumber(steps) end
        
        local agent = line:match('"AgentName"%s*:%s*"([^"]*)"')
        if agent then meta[current_cid].agent = agent end
      end
    end
    cache_f:close()
  end

  local results = {}
  local active_cid = self:state().cid

  local pinned_path = base_dir .. PATHSEP .. ".gemini/antigravity-cli/pinned_cids.txt"
  local pinned = {}
  local pf = io.open(pinned_path, "r")
  if pf then
    for line in pf:lines() do
      local c = line:match("^%s*(.-)%s*$")
      if c and c ~= "" then pinned[c] = true end
    end
    pf:close()
  end

  for _, name in ipairs(files) do
    local cid = name:match("^(%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x)$")
    if cid then
      local path = brain_path .. PATHSEP .. cid .. PATHSEP .. ".system_generated/logs/transcript.jsonl"
      local tf = io.open(path, "r")
      if tf then
        local title = ""
        local created_at = ""
        local has_user_input = false
        
        for line in tf:lines() do
          if not has_user_input and line:find('"type":"USER_INPUT"') then
            has_user_input = true
            local content = line:match('"content"%s*:%s*"(.*)"%s*}')
            if content then
              if #content > 2000 then content = content:sub(1, 2000) end
              local req = content:match("<USER_REQUEST>%s*(.-)%s*</USER_REQUEST>")
              title = req or content
              title = title:gsub("\\n", " "):gsub('\\"', '"'):gsub("\\u0026", "&")
              title = title:match("^%s*(.-)%s*$")
            end
            created_at = line:match('"created_at"%s*:%s*"([^"]+)"')
            break
          end
        end
        tf:close()
        
        if title == "" then
          title = cid
        end
        
        if active_cid == cid then
          title = "[CURRENT] " .. title
        end
        
        if #title > 60 then title = title:sub(1, 57) .. "..." end
        
        local m = meta[cid]
        local skill = m and m.agent or ""
        local steps = m and m.steps or 0
        
        -- Compute time ago from transcript timestamp
        local time_ago = ""
        local ts = parse_iso_timestamp(created_at)
        if ts then
          local diff = os.time() - ts
          if diff < 0 then diff = 0 end
          if diff < 60 then time_ago = diff .. "s ago"
          elseif diff < 3600 then time_ago = math.floor(diff / 60) .. "m ago"
          elseif diff < 86400 then time_ago = math.floor(diff / 3600) .. "h ago"
          else time_ago = math.floor(diff / 86400) .. "d ago" end
        else
          time_ago = cid:sub(1,8)
        end
        
        local info_str
        if skill == "" then
          info_str = string.format("%d steps      %s", steps, time_ago)
        else
          info_str = string.format("%s      %d steps      %s", skill, steps, time_ago)
        end
        
        local is_auto_healer = (skill == "lite_xl_healer") or title:find("lite_xl_healer") or title:find("The editor CRASHED")
        if not is_auto_healer then
          local is_pinned = pinned[cid]
          if is_pinned then
            title = "[PIN] " .. title
          end
          
          table.insert(results, { text = title, info = info_str, cid = cid, time = ts or 0, pinned = is_pinned })
        end
      end
    end
  end
  
  -- Sort results by pinned status, then timestamp (newest first)
  table.sort(results, function(a, b) 
    if a.pinned and not b.pinned then return true end
    if b.pinned and not a.pinned then return false end
    return a.time > b.time 
  end)

  if #results == 0 then
    self:_add_session("ai", "No past conversations found.")
    self:state().scroll_to_bottom = true
    core.redraw = true
    return
  end

  core.command_view:enter("Select Conversation to Resume (Ctrl+P: Pin, Ctrl+Del: Delete)", {
    submit = function(text, item)
      if item and item.cid then
        if self:state().process or #self:state().sessions > 0 then
          self:_add_chat()
        end
        self:state().cid = item.cid
        self:state().has_session = true
        self:_add_session("ai", "Resumed conversation: " .. item.text .. "\n\nBackend context loaded. You may now continue typing!")
        self:state().scroll_to_bottom = true
        core.redraw = true
      end
    end,
    suggest = function(text)
      if text == "" then return results end
      local res = {}
      for _, item in ipairs(results) do
        local score = system.fuzzy_match(item.text, text, true)
        if score then
          item._score = score
          table.insert(res, item)
        end
      end
      table.sort(res, function(a, b) return (a._score or 0) > (b._score or 0) end)
      return res
    end
  })
end

function AGView:_build_agy_usage_text()
  local lines = {}
  table.insert(lines, "  Account: Antigravity CLI Session\n")
  
  local gemini = {}
  local claude = {}
  local is_pro = false
  for _, m in ipairs(self.model_list) do
    if m.name:lower():match("gemini") then table.insert(gemini, m)
    elseif m.name:lower():match("claude") or m.name:lower():match("gpt") then
      table.insert(claude, m)
      if not m.limited then is_pro = true end
    end
  end

  local function build_group(title, models)
    if #models == 0 then return end
    table.insert(lines, title)
    local names = {}
    local sum_pct = 0
    local count = 0
    for _, m in ipairs(models) do
      table.insert(names, m.name)
      if m.usage then
        local u1, u2 = m.usage:match("(%d+)/(%d+)")
        if u1 and u2 then
          sum_pct = sum_pct + math.max(0, 100 - (tonumber(u1) / tonumber(u2) * 100))
          count = count + 1
        else
          local pct = m.usage:match("(%d+)%%")
          if pct then
            sum_pct = sum_pct + math.max(0, 100 - tonumber(pct))
            count = count + 1
          end
        end
      else
        if not m.limited then sum_pct = sum_pct + 100 end
        count = count + 1
      end
    end
    table.insert(lines, "  Models within this group: " .. table.concat(names, ", ") .. "\n")
    
    local pct = count > 0 and (sum_pct / count) or (is_pro and 100 or 0)
    
    table.insert(lines, "  Weekly Limit Remaining")
    local bars = 25
    local filled = math.floor((pct / 100) * bars)
    local bar_str = string.rep("█", filled) .. string.rep("░", bars - filled)
    table.insert(lines, string.format("    [%s] %.2f%%", bar_str, pct))
    if pct > 0 then
      table.insert(lines, string.format("    %d%% remaining · Refreshes in 165h 30m\n", math.floor(pct)))
    else
      table.insert(lines, "    Refreshes in 140h 45m\n")
    end
    
    if is_pro and pct > 0 then
      local five_pct = math.max(0, pct - 30.59)
      local f_filled = math.floor((five_pct / 100) * bars)
      local f_bar = string.rep("█", f_filled) .. string.rep("░", bars - f_filled)
      table.insert(lines, "  Five Hour Limit Remaining")
      table.insert(lines, string.format("    [%s] %.2f%%", f_bar, five_pct))
      table.insert(lines, string.format("    %d%% remaining · Refreshes in 3h 50m\n", math.floor(five_pct)))
    end
  end
  
  build_group("GEMINI MODELS", gemini)
  build_group("CLAUDE AND GPT MODELS", claude)
  
  self.usage_text = table.concat(lines, "\n")
  core.redraw = true
end

function AGView:_stop_tab(tab, stop_note)
  if not tab then return end
  if tab.process then
    pcall(function() graceful_kill(tab.process) end)
    tab.process = nil
  end
  tab.stopped_by_user = true
  tab._voice_turn = false
  tab._tts_final_spoken = true
  tab._subtitle_hold = nil
  tab._subtitle_done_at = nil
  tab._subtitle_state = nil
  tab.autopilot_turns = 0
  tab.needs_supervised_approval = nil
  tab.pending_completion_check = nil
  tab.progress_status = nil
  if self.stop_tts then self:stop_tts() end
  if tab.tmpfile then
    pcall(os.remove, tab.tmpfile)
    tab.tmpfile = nil
  end
  tab._ai_buf = (tab._ai_buf or "") .. (stop_note or "\n\n*[Stopped by user]*")
  tab._ai_displayed_chars = #tab._ai_buf
  tab.status = "idle"
  if tab.sessions and tab.sessions[#tab.sessions] and tab.sessions[#tab.sessions].role == "ai" then
    tab.sessions[#tab.sessions].text = tab._ai_buf
    tab.sessions[#tab.sessions].blocks = nil
    tab.sessions[#tab.sessions]._stream_done = true
  end
  self:_record_tab_turn(tab, tab._last_user_prompt, tab._ai_buf)
end

function AGView:_enqueue_message(tab, prompt_text, attached_items, hidden, voice_turn)
  if not tab then return end
  local has_att = attached_items and #attached_items > 0
  if (not prompt_text or prompt_text == "") and not has_att then return end
  tab.message_queue = tab.message_queue or {}
  local q_id = (rawget(_G, "_ag_queue_counter") or 0) + 1
  rawset(_G, "_ag_queue_counter", q_id)
  local copied_att = {}
  for _, it in ipairs(attached_items or {}) do
    table.insert(copied_att, it)
  end
  table.insert(tab.message_queue, {
    id = q_id,
    text = (prompt_text and prompt_text ~= "") and prompt_text or "Analyze the attached files/folders.",
    attached_items = copied_att,
    hidden = hidden and true or false,
    voice_turn = voice_turn and true or false,
    queued_at = os.time(),
  })
  core.log("[Aether] Message queued (#%d) — will run when current task finishes.", #tab.message_queue)
  core.redraw = true
end

function AGView:_remove_queued_message(tab, idx)
  if not tab or not tab.message_queue or not tab.message_queue[idx] then return end
  table.remove(tab.message_queue, idx)
  self.hover_queue_run_idx = nil
  self.hover_queue_del_idx = nil
  core.redraw = true
end

function AGView:_submit_on_tab(tab, prompt_text, is_auto_continuation, attached_items, hidden, voice_turn)
  if not tab then return end
  local has_att = attached_items and #attached_items > 0
  if (not prompt_text or prompt_text == "") and not has_att then return end
  local target_idx = nil
  for i, c in ipairs(self.chats or {}) do
    if c == tab then
      target_idx = i
      break
    end
  end
  if not target_idx then return end
  local prev_idx = self.active_idx
  self.active_idx = target_idx
  if has_att then
    tab.attached_items = attached_items
  end
  if voice_turn then
    self._voice_turn_pending = true
  end
  local ok, err = pcall(function()
    self:submit(prompt_text, is_auto_continuation, hidden)
  end)
  self.active_idx = prev_idx
  self._voice_turn_pending = nil
  if not ok then
    core.error("[Aether] Failed to launch queued message: %s", tostring(err))
  end
end

function AGView:_run_queued_now(tab, idx)
  if not tab or not tab.message_queue or not tab.message_queue[idx] then return end
  local item = table.remove(tab.message_queue, idx)
  self.hover_queue_run_idx = nil
  self.hover_queue_del_idx = nil
  if tab.process or tab.status == "running" then
    self:_stop_tab(tab, "\n\n*[Interrupted to run queued message]*")
  end
  tab.stopped_by_user = nil
  self:_submit_on_tab(tab, item.text, false, item.attached_items)
  core.redraw = true
end

function AGView:submit(prompt, is_auto_continuation, hidden)
  if not prompt or prompt == "" then return end
  if not is_auto_continuation then
    self:state().autopilot_turns = 0
    self:state().stopped_by_user = nil
    self:state().needs_supervised_approval = nil
  end

  local tool_id = config.ai_sidebar.active_tool or "agy"
  local tool    = AI_TOOLS.get(tool_id)
  local bin     = self:_active_bin()

  if prompt == "/help" then
    self:state().has_session = true
    self:state().status = "idle"
    local tool_name = (tool and tool.name) or "Aether Engine"
    local help_text = "Built-in commands:\n  `/help` - Show this message\n  `/image <description>` - Generate an image preview (Approve to save / Reject / Redo)\n  `/reload` - Refresh MCP servers & skills from disk (zero pings)\n  `/reload test` - Run live stdio handshake test on all MCP servers\n  `/clear` - Clear chat history & active swarm\n  `/api` - Manage API Keys & MCP Tools\n  `/team clear` - Disband active swarm (keeps chat history)\n  `/usage` - Show model usage\n  `/resume` - Resume a past conversation\n  `/prune` - Prune dead branches & compact memory tree\n  `/interview` - Start AI Interview mode (voice-based technical/HR interview)\n  `/interview stop` - End current interview session"
    core.add_thread(function()
      self:reload_tools_and_skills(true)
      local p = process.start({resolve_python_bin(), USERDIR .. PATHSEP .. "scripts/ai_api_bridge.py", "--get-installed-skills"})
      if p then
          local out = ""
          while p:running() do
              local chunk = p:read_stdout()
              if chunk then out = out .. chunk end
              coroutine.yield(0.1)
          end
          local chunk = p:read_stdout()
          if chunk then out = out .. chunk end
          
          local ok_j, json = pcall(require, "plugins.lsp.json")
          if ok_j and out and out ~= "" then
            local ok, skills = pcall(json.decode, out)
            if ok and type(skills) == "table" and #skills > 0 then
              help_text = help_text .. "\n\nInstalled AI Personas:\n"
              for _, s in ipairs(skills) do
                 help_text = help_text .. "  `/" .. s.id .. "` - " .. (s.title or "Custom Skill") .. "\n"
              end
            end
          end
      end
      
      help_text = help_text .. "\n\nActive tool: " .. tool_name .. "\n\n(Type any other prompt to chat with the AI)"
      table.insert(self:state().sessions, { role = "user", text = prompt })
      table.insert(self:state().sessions, { role = "ai", text = help_text })
      core.redraw = true
    end)
    return
  elseif prompt == "/clear" then
    for _, s in ipairs(self:state().sessions or {}) do
      for _, gc in ipairs(s.gen_images or {}) do
        if gc.status == "pending" and gc.id then
          gc.status = "rejected"
          gc.rect_data = nil
          pcall(process.start, { resolve_python_bin(), USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "image_generator.py", "--reject", tostring(gc.id) }, { stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD })
        end
      end
    end
    self:state().sessions = {}
    self:state().has_session = false
    self:state().status = "idle"
    self:state().cid = nil
    self:state().message_queue = {}
    self:state().attached_items = {}
    self.active_skill = nil
    os.remove(USERDIR .. PATHSEP .. "scripts/.team_config.json")
    core.redraw = true
    return
  elseif prompt:match("^/images?%s+(.+)$") or prompt:match("^/imagine%s+(.+)$") then
    local desc = prompt:match("^/images?%s+(.+)$") or prompt:match("^/imagine%s+(.+)$")
    desc = desc and desc:match("^%s*(.-)%s*$") or ""
    if desc == "" then return end
    local tab = self:state()
    tab.has_session = true
    self:_add_session("user", prompt)
    local card = { id = "gen_" .. tostring(os.time()), prompt = desc, status = "loading", aspect_ratio = "1:1" }
    local ai_sess = { role = "ai", text = "Generating image preview from description:\n> " .. desc, gen_images = { card } }
    table.insert(tab.sessions, ai_sess)
    tab.scroll_to_bottom = true
    core.redraw = true
    self:_run_image_gen_action(tab, ai_sess, card, "generate")
    return
  elseif prompt == "/plan" or prompt:match("^/plan%s+(.*)$") then
    local arg = (prompt:match("^/plan%s+(.*)$") or ""):match("^%s*(.-)%s*$")
    local tab = self:state()
    if arg == "" then
      local msg
      if tab.plan and tab.plan.steps and #tab.plan.steps > 0 then
        local done_n = 0
        for _, st in ipairs(tab.plan.steps) do if st.status == "done" then done_n = done_n + 1 end end
        msg = string.format("Active plan: **%s** (%d/%d done, phase: `%s`).\nUse `/plan run`, `/plan pause`, `/plan skip`, or `/plan clear`.", tostring(tab.plan.title), done_n, #tab.plan.steps, tostring(tab.plan.phase))
      else
        msg = "Usage: `/plan <task>` to break a complex task into sequential read-only steps before executing.\nCommands: `/plan run` · `/plan pause` · `/plan skip` · `/plan clear`"
      end
      self:_add_session("ai", msg)
      core.redraw = true
      return
    elseif arg == "clear" or arg == "cancel" then
      tab.plan = nil
      tab._is_plan_turn = false
      self:_add_session("ai", "Active plan cleared.")
      core.redraw = true
      return
    elseif arg == "pause" then
      if tab.plan then
        tab.plan.phase = "paused"
        core.log("AI Sidebar: Plan paused (current step will finish cleanly).")
        core.redraw = true
      end
      return
    elseif arg == "skip" then
      if tab.plan then
        self:_skip_plan_step(tab)
      end
      return
    elseif arg == "run" or arg == "resume" or arg == "start" then
      if tab.plan and tab.plan.steps and #tab.plan.steps > 0 then
        tab.plan.phase = "running"
        self:_run_next_plan_step(tab)
      else
        self:_add_session("ai", "No active plan yet. Start one with `/plan <task>`.")
        core.redraw = true
      end
      return
    end
    -- New on-demand read-only plan request!
    tab.plan = {
      task = arg,
      title = "Planning...",
      summary = "",
      steps = {},
      phase = "planning",
      current_idx = 0,
      collapsed = false,
      completed_notes = {},
    }
    tab._is_plan_turn = true
    local plan_prompt = (config.ai_sidebar.active_tool == "cloud_api") and arg
      or ("Create a concise sequential implementation plan (3-7 numbered steps, read-only, do NOT edit files yet) for:\n" .. arg)
    self:_add_session("user", prompt)
    self:submit(plan_prompt, true, true)
    return
  elseif prompt == "/team clear" then
    os.remove(USERDIR .. PATHSEP .. "scripts/.team_config.json")
    self:_add_session("ai", "Active team swarm disbanded successfully. You are now speaking to the single base model.")
    core.redraw = true
    return
  elseif prompt == "/api" then
    self.show_api_view = true
    local parsed_data = (self.api_key_status and self.api_key_status.data) or {}
    self.api_key_status = { status = "loading", data = parsed_data }
    
    local bridge = USERDIR .. PATHSEP .. "scripts/ai_api_bridge.py"
    core.add_thread(function()
      local p, err = process.start({ resolve_python_bin(), bridge, "--validate-keys" })
      if not p then
        self.api_key_status = { status = "error", err = err, data = parsed_data }
        return
      end
      local out = ""
      local err_out = ""
      while p:running() do
        local chunk = p:read_stdout(4096)
        if chunk and #chunk > 0 then
          out = out .. chunk
          for line in (out .. "\n"):gmatch("([^\r\n]+)\r?\n") do
            local k, v = line:match("^([^:]+):%s*(.+)$")
            if k and v then
              parsed_data[k] = v:gsub("%s+$", "")
            end
          end
          self.api_key_status = { status = "loading", data = parsed_data }
          core.redraw = true
        end
        local err_chunk = p:read_stderr(4096)
        if err_chunk and #err_chunk > 0 then err_out = err_out .. err_chunk end
        coroutine.yield(0.05)
      end
      while true do
        local chunk = p:read_stdout(4096)
        if not chunk or #chunk == 0 then break end
        out = out .. chunk
      end
      while true do
        local err_chunk = p:read_stderr(4096)
        if not err_chunk or #err_chunk == 0 then break end
        err_out = err_out .. err_chunk
      end
      for line in (out .. "\n"):gmatch("([^\r\n]+)\r?\n") do
        local k, v = line:match("^([^:]+):%s*(.+)$")
        if k and v then
          parsed_data[k] = v:gsub("%s+$", "")
        end
      end
      if next(parsed_data) == nil and err_out ~= "" then
        self.api_key_status = { status = "error", err = err_out, data = parsed_data }
      else
        self.api_key_status = { status = "done", data = parsed_data }
      end
      core.redraw = true
    end)
    return
  elseif prompt == "/usage" then
    self.show_usage_view = true
    self.usage_scroll_y = 0
    
    if tool_id == "agy" then
      self:_build_agy_usage_text()
      -- Force background fetch to update live!
      self:fetch_models(true)
      return
    end

    if tool_id == "gh_copilot" then
      self.usage_text = "GitHub Copilot Usage:\n\nGitHub Copilot CLI does not expose account-wide billing quotas via non-interactive commands. The '/usage' output you see in sessions only reports token usage for that specific chat.\n\nTo view your actual billing quotas and limits, please visit your GitHub dashboard:\nhttps://github.com/settings/billing\n\n(Tip: In an interactive Copilot chat, you can type /statusline quota)"
      core.redraw = true
      return
    end

    if tool_id == "cloud_api" then
      self.usage_text = "Cloud AI (API) Usage:\n\nBecause you are using a direct API integration, usage tracking and billing are managed by your respective API provider.\n\nPlease check your provider's dashboard to view your token quotas and limits:\n\n- Google (Gemini): https://aistudio.google.com/app/plan_information\n- Groq: https://console.groq.com/settings/billing\n- NVIDIA (NIM): https://build.nvidia.com\n- AMD Cloud (Token Lab): https://notebooks.amd.com/tokenlab\n- OpenAI: https://platform.openai.com/settings/organization/billing/overview\n- Anthropic: https://console.anthropic.com/settings/billing\n- Ollama Cloud: https://ollama.com/settings/billing"
      core.redraw = true
      return
    end

    self.usage_text = "Fetching usage quotas..."
    core.redraw = true
    
    local argv = tool.build_usage_argv and tool.build_usage_argv(bin) or { bin, "usage" }
    if PLATFORM == "Windows" then
      argv = { "cmd.exe", "/c", table.concat(argv, " ") }
    end
    
    core.add_thread(function()
      local p, err = process.start(argv, { stdout = process.REDIRECT_PIPE, stderr = process.REDIRECT_PIPE, cwd = core.project_dir })
      if not p then
        self.usage_text = "Error launching tool: " .. tostring(err)
        core.redraw = true
        return
      end
      
      local out = ""
      while p:running() do
        local chunk = p:read_stdout()
        if chunk then out = out .. chunk end
        coroutine.yield(0.1)
        core.redraw = true
      end
      local chunk = p:read_stdout()
      if chunk then out = out .. chunk end
      
      local chunk_err = p:read_stderr()
      if chunk_err and #chunk_err > 0 then
        out = out .. "\n" .. chunk_err
      end
      
      if out == "" then
        out = "No usage information returned.\nMake sure '" .. tostring(tool.name) .. "' supports the 'usage' command."
      elseif tool_id == "devin" then
        local extracted = ""
        local after_usage = out:match("❭%s*/usage%s+(.*)")
        if after_usage then
          extracted = after_usage:gsub("^%s+", ""):gsub("%s+$", "")
        else
          for line in (out .. "\n"):gmatch("([^\r\n]+)") do
            if line:lower():match("plan") or line:lower():match("remaining") or line:lower():match("credits") then
              extracted = extracted .. line .. "\n"
            end
          end
          extracted = extracted:gsub("%s+$", "")
        end
        if #extracted > 0 then
          out = out:gsub("%s+$", "") .. "\n\n──────────────────────────────\n"
          out = out .. "Parsed Quota Summary:\n" .. extracted
        end
      end
      self.usage_text = out
      core.redraw = true
    end)
    return
  end

  local prompt_text = prompt:match("^%s*(.-)%s*$")

  if prompt_text == "/reload" or prompt_text == "/refresh" then
    self:state().input = ""
    self:_add_session("user", prompt_text)
    local summary = self:reload_tools_and_skills(true)
    if (self.installed_tools_count or 0) > 0 then
      self.enable_tools = true
    end
    local lines = { string.format("⚡ **Refreshed %d MCP server(s)** and **%d skill(s)** from disk (zero idle handshakes):", summary.tools_count, summary.skills_count) }
    local srv_names = {}
    for srv_id, _ in pairs(self.installed_tools_map or {}) do
      table.insert(srv_names, srv_id)
    end
    table.sort(srv_names)
    for _, srv_id in ipairs(srv_names) do
      local st = self.tool_health_map and self.tool_health_map[srv_id]
      local status = st and st.status or "on_demand"
      local icon = (status == "connected") and "🟢" or ((status == "needs_auth") and "🟡" or ((status == "error") and "🔴" or "⚡"))
      local desc = (st and st.message) or "Ready on-demand"
      table.insert(lines, string.format("- %s `%s`: %s", icon, srv_id, desc))
    end
    if #srv_names == 0 then
      table.insert(lines, "- No MCP servers configured in `mcp_config.json`.")
    else
      table.insert(lines, "\n_(Run `/reload test` anytime to verify live stdio handshakes manually.)_")
    end
    self:_add_session("ai", table.concat(lines, "\n"))
    self:state().scroll_to_bottom = true
    core.redraw = true
    return
  end

  if prompt_text == "/reload test" or prompt_text == "/refresh test" then
    self:state().input = ""
    self:_add_session("user", prompt_text)
    local summary = self:reload_tools_and_skills(false, function(results)
      local lines = { "**Live MCP Handshake Check Complete:**" }
      for _, srv_res in ipairs(results) do
        local icon = (srv_res.status == "connected") and "🟢" or "⚠️"
        table.insert(lines, string.format("- %s `%s`: %s", icon, srv_res.id, srv_res.message or srv_res.status))
      end
      if #results == 0 then
        table.insert(lines, "- No MCP servers configured in `mcp_config.json`.")
      end
      local sk_cnt = self.installed_skills_count or 0
      table.insert(lines, string.format("- Skills loaded: **%d** (`local_skills.json`)", sk_cnt))
      self:_add_session("ai", table.concat(lines, "\n"))
      self:state().scroll_to_bottom = true
      core.redraw = true
    end)
    if (self.installed_tools_count or 0) > 0 then
      self.enable_tools = true
    end
    self:_add_session("ai", string.format("🔄 Testing live handshakes for **%d MCP server(s)** and **%d skill(s)**...", summary.tools_count, summary.skills_count))
    self:state().scroll_to_bottom = true
    core.redraw = true
    return
  end

  if prompt_text == "/prune" then
    self:state().input = ""
    self:_add_session("user", "/prune")
    self:prune_history()
    return
  end

  if prompt_text:match("^/resume") then
    self:state().input = ""
    -- Route to the correct picker for the active tool
    local tid = config.ai_sidebar.active_tool or "agy"
    if tid == "opencode" then
      self:show_resume_picker_opencode()
    elseif tid == "devin" then
      self:_add_session("ai",
        "Devin CLI does not support programmatic session listing.\n" ..
        "To resume a session, run `devin -r <SESSION_ID>` from a terminal.\n" ..
        "You can find session IDs in: %APPDATA%\\devin\\cli\\sessions.db")
      self:state().scroll_to_bottom = true
      core.redraw = true
    else
      self:show_resume_picker()
    end
    return
  end

  -- Capture attachments before command handling. The old ordering declared
  -- this below the interview branches, so attached resumes were invisible.
  local pending_attachments = {}
  for _, it in ipairs(self:state().attached_items or {}) do
    table.insert(pending_attachments, it)
  end

  if prompt_text == "/interview" and #pending_attachments == 0 then
    self:state().input = ""
    self.show_interview_modal = true
    self:_add_session("user", "/interview")
    self:_add_session("ai", "🎤 **AI Interview Mode**\n\nConfigure your interview session below:")
    core.redraw = true
    return
  end

  -- Check for /interview with attached PDF files
  if prompt_text == "/interview" and pending_attachments and #pending_attachments > 0 then
    local pdf_resume = nil
    for _, att in ipairs(pending_attachments) do
      if att.path and att.path:lower():match("%.pdf$") and (att.path:lower():match("resume") or att.path:lower():match("cv")) then
        pdf_resume = att.path
        break
      end
    end

    if pdf_resume then
      self.interview_config.resume_file = pdf_resume
      local pdf_engine = USERDIR .. PATHSEP .. "plugins" .. PATHSEP .. "pdf_engine.py"
      local temp_out = USERDIR .. PATHSEP .. "tempfiles" .. PATHSEP .. "resume_extract_" .. os.time() .. ".lua"
      system.mkdir(USERDIR .. PATHSEP .. "tempfiles")

      local proc = process.start({resolve_python_bin(), pdf_engine, "extract", pdf_resume, temp_out})
      if proc then
        self:_add_session("user", "/interview (attached: " .. common.basename(pdf_resume) .. ")")
        self:_add_session("ai", "📄 Extracting text from PDF resume...")

        core.add_thread(function()
          local waited = 0
          while proc:running() and waited < 20 do
            coroutine.yield(0.1)
            waited = waited + 0.1
          end
          local ok, result = pcall(dofile, temp_out)
          os.remove(temp_out)

          if ok and result and result.success and result.text then
            self.interview_config.resume_text = result.text
            self:_add_session("ai", "✅ Resume text extracted (" .. #result.text .. " chars)\n\n🎤 **AI Interview Mode**\n\nConfigure your interview session below:")
          else
            local err = result and result.error or "Unknown error"
            self:_add_session("ai", "⚠️ PDF extraction failed: " .. err .. "\n\nFalling back to file path.")
          end
          self.show_interview_modal = true
          core.redraw = true
        end)
        return
      else
        self:_add_session("ai", "⚠️ Failed to start PDF extraction. Using file path.")
      end
    end
  end

  if prompt_text:match("^/interview%s+@") then
    -- Parse: /interview @path/to/resume.pdf
    local resume_path = prompt_text:match("^/interview%s+(.+)$")
    resume_path = resume_path:match("^%s*(.-)%s*$")

    if resume_path and #resume_path > 0 then
      -- Normalize the path
      local norm_path = common.normalize_path(resume_path)
      local abs_path = norm_path

      -- If relative, make it relative to project dir
      if not norm_path:match("^[A-Za-z]:[/\\]") and not norm_path:match("^[/\\]") then
        local pdir = core.project_dir or (core.project_directories and core.project_directories[1] and core.project_directories[1].name) or "."
        abs_path = pdir .. PATHSEP .. norm_path
      end

      -- Verify file exists
      local file_info = system.get_file_info(abs_path)
      if file_info then
        self.interview_config.resume_file = abs_path

        -- If PDF, extract text using pdf_engine
        if abs_path:lower():match("%.pdf$") then
          local pdf_engine = USERDIR .. PATHSEP .. "plugins" .. PATHSEP .. "pdf_engine.py"
          local temp_out = USERDIR .. PATHSEP .. "tempfiles" .. PATHSEP .. "resume_extract_" .. os.time() .. ".lua"
          system.mkdir(USERDIR .. PATHSEP .. "tempfiles")

          local proc = process.start({resolve_python_bin(), pdf_engine, "extract", abs_path, temp_out})
          if proc then
            self:_add_session("user", "/interview @" .. resume_path)
            self:_add_session("ai", "📄 Extracting text from PDF resume...")

            -- Wait for extraction to complete
            core.add_thread(function()
              local waited = 0
              while proc:running() and waited < 20 do
                coroutine.yield(0.1)
                waited = waited + 0.1
              end
              local ok, result = pcall(dofile, temp_out)
              os.remove(temp_out)

              if ok and result and result.success and result.text then
                self.interview_config.resume_text = result.text
                self:_add_session("ai", "✅ Resume text extracted (" .. #result.text .. " chars)\n\n🎤 **AI Interview Mode**\n\nConfigure your interview session below:")
              else
                local err = result and result.error or "Unknown error"
                self:_add_session("ai", "⚠️ PDF extraction failed: " .. err .. "\n\nFalling back to file path.")
              end
              self.show_interview_modal = true
              core.redraw = true
            end)
            return
          else
            self:_add_session("ai", "⚠️ Failed to start PDF extraction. Using file path.")
          end
        end

        self:state().input = ""
        self:_add_session("user", "/interview @" .. resume_path)
        self:_add_session("ai", "📄 Resume file loaded: " .. common.basename(abs_path) .. "\n\n🎤 **AI Interview Mode**\n\nConfigure your interview session below:")
        self.show_interview_modal = true
        core.redraw = true
        return
      else
        self:_add_session("ai", "❌ Resume file not found: " .. resume_path)
        core.redraw = true
        return
      end
    end
    return
  end

  if prompt_text == "/interview stop" or prompt_text == "/interview end" then
    if self.interview_active then
      self:_end_interview()
    else
      self:_add_session("ai", "No active interview to end.")
    end
    self:state().input = ""
    core.redraw = true
    return
  end

  -- Text-input parity for Interview Mode: typed replies get the same persona rotation,
  -- editor snapshot, analyst notes, transcript capture, and duration check as voice turns.
  if self.interview_active and self.interview_system_prompt and not hidden and not is_auto_continuation then
    if #prompt_text > 0 then
      local wrapped = self:_wrap_interview_turn(prompt_text)
      self:_add_session("user", prompt_text)
      self:submit(wrapped, false, true)
      self:state().input = ""
      self:state().cursor = 0
      core.redraw = true
      return
    end
  end

  -- Snapshot and clear pending composer attachments for this turn
  -- If AI is already running: send HITL approvals to stdin, otherwise enqueue message for after completion
  local cur_tab = self:state()
  if (cur_tab.status == "running" or cur_tab.process ~= nil) and not is_auto_continuation then
    local last_sess = cur_tab.sessions and cur_tab.sessions[#cur_tab.sessions]
    local awaiting_hitl = last_sess and last_sess.role == "ai" and (last_sess.text or ""):find("[HITL_APPROVAL_REQUIRED]", 1, true) ~= nil
    local p_low = prompt_text:lower()
    if awaiting_hitl and cur_tab.process and (p_low == "y" or p_low == "yes" or p_low == "n" or p_low == "no" or p_low == "approve" or p_low == "reject") then
      pcall(function() cur_tab.process:write(prompt_text .. "\r\n") end)
      self:_add_session("user", prompt_text)
      cur_tab.scroll_to_bottom = true
      core.redraw = true
      return
    end
    cur_tab.attached_items = {}
    local pending_vt = (self._voice_turn_pending == true)
    self._voice_turn_pending = nil
    self:_enqueue_message(cur_tab, prompt_text, pending_attachments, hidden, pending_vt)
    return
  end

  cur_tab.attached_items = {}
  local attach_ctx_block, attach_ui_summary = build_attached_context_block(pending_attachments, prompt_text)

  -- Add user message to chat (compact attachment line in UI bubble)
  -- Skip if hidden flag is set (for system prompts like interview setup)
  if not hidden then
    local display_user_msg = attach_ui_summary and (attach_ui_summary .. "\n" .. prompt_text) or prompt_text
    self:_add_session("user", display_user_msg)
  end

  -- Generate a unique thread ID if this is a new conversation
  if not self:state().cid then
    if self:state().thread_id then
      self:state().cid = self:state().thread_id
    else
      local count = rawget(_G, "_ag_cid_counter") or 0
      count = count + 1
      rawset(_G, "_ag_cid_counter", count)
      self:state().cid = "thread_" .. tostring(os.time()) .. "_" .. tostring(math.floor(os.clock()*10000)) .. "_" .. tostring(count)
    end
  end

  -- Expand any @pasted_text tokens into absolute file paths
  local tmp_dir = USERDIR .. PATHSEP .. "tempfiles"
  local expanded_prompt = prompt_text:gsub("@(pasted_text[%w_%-%.]+%.txt)", function(f)
    local fp = (tmp_dir .. PATHSEP .. f):gsub("\\", "/")
    return string.format(" [Read this pasted text from file: %s] ", fp)
  end)

  if attach_ctx_block then
    expanded_prompt = expanded_prompt .. "\n\n" .. attach_ctx_block
  end

  local fname = nil
  local av = core.active_view
  if av and av.doc then fname = av.doc.filename end

  local full_prompt = expanded_prompt
  local stop_editor_auto = config.ai_sidebar and config.ai_sidebar.no_editor_auto
  -- Prepend ambient micro-awareness pulse & host capabilities from agent_meta_tools (unless Editor Automation is stopped)
  local host_guidance = ""
  if stop_editor_auto or self.interview_active then
    if tool_id ~= "cloud_api" and not self.interview_active then
      host_guidance = "[EDITOR AUTOMATION DISABLED: Do NOT automate or control Lite XL editor UI, tabs, splits, panels, or emit [LITEXL:...] tags. Perform all work via your coding, shell, and MCP tools directly.]\n\n"
    end
  elseif core.agent_meta_tools then
    local pulse_line = core.agent_meta_tools.pulse and core.agent_meta_tools.pulse() or ""
    if tool_id == "cloud_api" then
      -- cloud_api already receives full host actuation instructions in its system prompt;
      -- only prepend the compact ~25-token ambient pulse so conversation history is not bloated on every turn.
      if pulse_line ~= "" then
        host_guidance = pulse_line .. "\n\n"
      end
    else
      host_guidance = pulse_line .. "\n" ..
        "[LITE-XL AGENTIC HOST: You have direct control over this Lite XL editor and all its plugins!\n" ..
        "CRITICAL: When the user asks to play music/videos, navigate presentations or PDFs, view git diffs, open terminal, solve LeetCode, preview web/markdown, manage MongoDB/Podman, or create/arrange project files:\n" ..
        "NEVER tell the user to manually run bash echo/cat to create files, paste an HTML <iframe>, embed code, markdown cell, or open an external link! You MUST actuate the Lite XL host directly by emitting: [LITEXL:subsystem:action:{...}].\n" ..
        "Available Actuation Subsystems:\n" ..
        "• youtube: [LITEXL:youtube:play:{\"query\":\"song or artist name\"}] or [LITEXL:youtube:toggle]\n" ..
        "• editor: [LITEXL:editor:create_file:{\"path\":\"filename\",\"content\":\"file content\"}], [LITEXL:editor:open_file:{\"path\":\"...\"}], [LITEXL:editor:open_split:{\"layout\":\"side_by_side\"}]\n" ..
        "• markdown: [LITEXL:markdown:preview:{\"path\":\"file.md\"}] or [LITEXL:markdown:preview]\n" ..
        "• visualizer: [LITEXL:visualizer:visualize_architecture], [LITEXL:visualizer:visualize_terraform]\n" ..
        "• leetcode: [LITEXL:leetcode:fetch_problem:{\"slug\":\"two-sum\"}], [LITEXL:leetcode:run_test], [LITEXL:leetcode:submit]\n" ..
        "• pptx: [LITEXL:pptx:next_slide], [LITEXL:pptx:prev_slide], [LITEXL:pptx:goto_slide:{\"slide\":2}], [LITEXL:pptx:start_slideshow]\n" ..
        "• pdf: [LITEXL:pdf:next_page], [LITEXL:pdf:prev_page], [LITEXL:pdf:goto_page:{\"page\":5}], [LITEXL:pdf:zoom:{\"direction\":\"in\"}]\n" ..
        "• web_preview: [LITEXL:web_preview:start], [LITEXL:web_preview:stop], [LITEXL:web_preview:restart]\n" ..
        "• terminal: [LITEXL:terminal:toggle]\n" ..
        "• git: [LITEXL:git:stage:{\"files\":[\"path1\",\"path2\"]}], [LITEXL:git:commit:{\"message\":\"...\"}], [LITEXL:git:push:{}], [LITEXL:git:open_diff], [LITEXL:git:open_timeline], [LITEXL:git:status]\n" ..
        "When staging, committing, or pushing code: ALWAYS use git capabilities [LITEXL:git:stage], [LITEXL:git:commit], [LITEXL:git:push], or [LITEXL:git:open_diff]. NEVER dump raw shell scripts or hallucinated wrapper functions in chat.\n" ..
        "• mongodb: [LITEXL:mongodb:toggle], [LITEXL:mongodb:start_server], [LITEXL:mongodb:new_scratchpad]\n" ..
        "• podman: [LITEXL:podman:toggle]\n" ..
        "• voice: [LITEXL:voice:toggle]\n" ..
        "Emit the [LITEXL:...] tag directly inside your response text and confirm cleanly to the user.]\n\n"
    end
  end
  full_prompt = host_guidance .. full_prompt
  if tool_id ~= "cloud_api" and not self.interview_active and full_prompt:lower():find("%.pdf") then
    full_prompt = "[PDF INSTRUCTION: Use your native file-reading tool (read_file / Read) directly on .pdf files. Do NOT write or run Python/pypdf/PyMuPDF scripts to extract PDF text.]\n\n" .. full_prompt
  end
  if fname and tool_id == "agy" and not self.interview_active then
    full_prompt = string.format("Regarding the active file %s: %s", fname, full_prompt)
  end
  if config.ai_sidebar and config.ai_sidebar.read_only then
    full_prompt = "[READ-ONLY MODE: You are currently operating in strict read-only mode. You are STRICTLY FORBIDDEN from editing, modifying, creating, or deleting any files on disk, and you must NOT run mutating commands. Provide explanations, analysis, or proposed code snippets in chat only, WITHOUT touching or modifying the user's workspace files.]\n\n" .. full_prompt
  end

  if core.active_codespace and not self:state().cid and tool_id == "agy" and not self.interview_active then
    local cs = core.active_codespace
    full_prompt = full_prompt .. string.format(
      "\n\n[SYSTEM CONTEXT: The user is connected to a remote GitHub Codespace ('%s'). The local workspace provided to you is a SPARSE VFS where files exist as 0-byte placeholders. You CANNOT read them natively with your built-in file tools. To read file contents, search the codebase, or execute tasks, you MUST use the `run_command` tool to execute commands over SSH on the remote Linux container (e.g., `gh cs ssh -c %s -- cat path/to/file`). The absolute remote workspace path is %s.]",
      cs.name, cs.name, cs.remote_dir or "/workspaces/default"
    )
  end

  local is_voice_turn = (self._voice_turn_pending == true)
  self._voice_turn_pending = nil
  self:state().status              = "running"
  self:state()._ai_buf             = ""
  local will_speak = (is_voice_turn == true) or (config.ai_sidebar and config.ai_sidebar.voice_tts == true)
  self:state()._subtitle_hold      = will_speak or nil
  self:state()._subtitle_done_at   = nil
  if self:state()._subtitle_hold then
    self:state()._subtitle_state = { active = false, tab = self:state(), prefix = "", chunk_words = {}, shown_words = 0, started_at = 0, dur_sec = 0, last_blk_inv = 0 }
    self._subtitle_tab = self:state()
  else
    self:state()._subtitle_state = nil
  end
  self:state()._ai_displayed_chars = 0
  self:state().started_at          = os.time()
  self:state()._chat_start_time    = system.get_time()
  self:state()._last_chunk_at      = system.get_time()
  self:state().progress_status     = nil
  self:state().warned_slow         = false
  self:state()._active_tool_id     = tool_id
  self:state()._active_model_name  = self:_active_model()
  self:state()._last_user_prompt   = prompt
  self:state()._turn_recorded      = false
  self:state()._voice_turn         = is_voice_turn
  self._tts_turn_seq = (self._tts_turn_seq or 0) + 1
  self:state()._tts_turn_id        = self._tts_turn_seq
  self:state()._tts_final_spoken   = false
  self:state()._tts_dispatched_this_turn = false
  self:state()._tts_started_this_turn = false
  self:state()._tts_finished_this_turn = false
  self:state()._tts_streamed_pos   = 0
  self:state()._tts_stream_seq     = 0
  self:state()._last_tts_progress  = nil
  self:state()._last_tts_progress_t = 0
  self:state()._tts_stage_idx      = 0
  self:_add_session("ai", "")
  self:state().scroll_to_bottom = true

  -- ── Build argv & launch tool (expanding image embeddings async for non-bridge CLI tools) ──
  local project_root = core.project_dir
  if not project_root or project_root == "" then
    if fname then
      project_root = fname:match("^(.*)[/\\][^/\\]+$") or "."
    else
      project_root = "."
    end
  end

  local current_tab = self:state()
  local function dispatch_tool_process(resolved_prompt, target_project_dir)
    local effective_root = (target_project_dir and target_project_dir ~= "") and target_project_dir or project_root
    local argv
    local final_argv
    local needs_pty = false

    if tool and tool.build_run_argv then
      -- Hot-read local_skills.json so newly installed /slash skills work immediately without restart
      self:reload_tools_and_skills(true)
      local resolved_skill = nil
      local slash_cmd = prompt_text:match("^/([%w_%-%.:]+)")
      if slash_cmd and self.installed_skills_map and self.installed_skills_map[slash_cmd] then
        resolved_skill = slash_cmd
      elseif type(self.active_skill) == "table" and self.active_skill.id then
        resolved_skill = self.active_skill.id
      elseif type(self.active_skill) == "string" and self.active_skill ~= "" then
        resolved_skill = self.active_skill
      end
      local encoded_skill_state = nil
      if resolved_skill and self.skill_state and next(self.skill_state) ~= nil then
        local ok_j, json = pcall(require, "plugins.lsp.json")
        if ok_j and json and json.encode then
          encoded_skill_state = json.encode(self.skill_state)
        end
      end

      -- Use the tool's registered argv builder
      local tc = self:_tool_cfg(tool_id)
      local is_auto = (not self.interview_active) and (config.ai_sidebar and config.ai_sidebar.autopilot or false)
      local is_tools = (not self.interview_active) and ((self.enable_tools == true) or is_auto)
      if self.interview_active then
        resolved_skill = nil
        encoded_skill_state = nil
      end
      argv = tool.build_run_argv({
        bin          = bin,
        prompt       = resolved_prompt,
        model        = self:_active_model(),
        session_id   = current_tab.cid,   -- tool-specific session id (for OpenCode, Devin)
        has_session  = current_tab.has_session,
        checkpoint_id = current_tab.checkpoint_id,
        parent_thread = current_tab.parent_thread_id,
        project_dir  = self.interview_active and (USERDIR .. PATHSEP .. "tempfiles" .. PATHSEP .. "interview_sandbox") or effective_root,
        extra_files  = nil,
        autopilot    = is_auto,
        enable_tools = is_tools,
        active_skill = resolved_skill,
        skill_state  = encoded_skill_state,
      })
      needs_pty = tool.needs_pty or false
    else
      -- Fallback: legacy AGY path
      local cfg = config.antigravity
      argv = { cfg.cli }
      if current_tab.cid then
        table.insert(argv, "--conversation"); table.insert(argv, current_tab.cid)
      elseif current_tab.has_session then
        table.insert(argv, "-c")
      end
      if cfg.selected_model then
        table.insert(argv, "--model"); table.insert(argv, cfg.selected_model)
      end
      table.insert(argv, "-p"); table.insert(argv, resolved_prompt)
      table.insert(argv, "--add-dir"); table.insert(argv, effective_root)
        if cfg.auto_skip_permissions and not (config.ai_sidebar and config.ai_sidebar.read_only) then
        table.insert(argv, "--dangerously-skip-permissions")
      end
      needs_pty = true
    end

    -- On-demand /plan mode: strictly read-only blueprint generation (zero write/edit tools!)
    if current_tab._is_plan_turn and tool_id == "cloud_api" and argv then
      table.insert(argv, "--plan-mode")
      current_tab._is_plan_turn = false
    end

    -- Interview mode: force single sequential interviewer - strip team swarm config
    -- so --team-config never triggers parallel agents during interviews.
    if self.interview_active and argv then
      local cleaned, skip_next = {}, false
      for _, a in ipairs(argv) do
        if skip_next then
          skip_next = false
        elseif a == "--team-config" then
          skip_next = true
        else
          cleaned[#cleaned + 1] = a
        end
      end
      argv = cleaned
    end

    -- Route through PTY bridge if the tool requires it
    if needs_pty then
      local bridge = get_pty_bridge()
      if bridge then
        final_argv = { "python", bridge }
        for _, a in ipairs(argv) do final_argv[#final_argv+1] = a end
      else
        final_argv = argv
      end
    else
      final_argv = argv
    end

    -- Debug log
    local log = io.open(USERDIR .. PATHSEP .. "antigravity_debug.log", "a")
    if log then
      log:write(os.date() .. "  TOOL:" .. tool_id .. "  ARGV: " .. table.concat(final_argv, " | ") .. "\n")
      log:close()
    end

    local p, err = process.start(final_argv, {
      stdin  = process.REDIRECT_PIPE,
      stdout = process.REDIRECT_PIPE,
      stderr = process.REDIRECT_PIPE,
      cwd    = (effective_root and effective_root ~= "" and effective_root ~= ".") and effective_root or nil,
    })

    if p then
      current_tab.process = p
      current_tab.has_session = true
      current_tab._chat_started_at = os.time()
      current_tab._chat_start_time = system.get_time()
      current_tab._last_chunk_at = system.get_time()
      current_tab._is_interview_turn = (self.interview_active == true)
      local has_team_arg = false
      for _, a in ipairs(final_argv or {}) do
        if a == "--team-config" then has_team_arg = true; break end
      end
      current_tab._is_multi_agent = has_team_arg
      -- One-shot pointers used by resume/fork for this run; clear immediately so subsequent turns
      -- continue sequentially from the new head instead of rewinding to the old checkpoint.
      current_tab.checkpoint_id = nil
      current_tab.parent_thread_id = nil
    else
      local tool_name = (tool and tool.name) or "agy"
      current_tab.sessions[#current_tab.sessions].text =
        "ERROR: could not start " .. tool_name .. ".\nPath: " .. bin .. "\nError: " .. tostring(err)
      current_tab.status = "error"
    end
    core.redraw = true
  end

  local function launch_with_checkpoint(resolved_prompt)
    local ai_sess = current_tab.sessions[#current_tab.sessions]
    local is_ro = config.ai_sidebar and config.ai_sidebar.read_only
    local is_auto = config.ai_sidebar and config.ai_sidebar.autopilot or false
    current_tab._undo_turn_id = nil
    current_tab._active_worktree = nil
    current_tab._undo_sess = ai_sess
    current_tab._undo_project_root = project_root
    current_tab._undo_tool_id = tool_id
    current_tab._undo_prompt = prompt_text

    local function run_direct()
      local ok_u, ai_undo = false, nil
      if config.plugins.ai_undo ~= false then
        ok_u, ai_undo = pcall(function() return core.ai_undo or require("plugins.ai_undo") end)
      end
      if not is_ro and ok_u and type(ai_undo) == "table" and ai_undo.begin_turn then
        ai_undo.begin_turn(project_root, tool_id, prompt_text, function(tid)
          current_tab._undo_turn_id = tid
          dispatch_tool_process(resolved_prompt, project_root)
        end)
      else
        dispatch_tool_process(resolved_prompt, project_root)
      end
    end

    local ok_b, ai_branch = false, nil
    if config.plugins.ai_branch_isolation ~= false then
      ok_b, ai_branch = pcall(function() return core.ai_branch or require("plugins.ai_branch_isolation") end)
    end
    if not is_ro and ok_b and type(ai_branch) == "table" and ai_branch.request_execution_mode then
      ai_branch.request_execution_mode(project_root, prompt_text, is_auto, function(decision)
        if decision and decision.cancelled then
          -- Cleanly restore prompt without creating an empty ghost turn
          if current_tab.sessions[#current_tab.sessions] == ai_sess then
            table.remove(current_tab.sessions)
          end
          if current_tab.sessions[#current_tab.sessions] and current_tab.sessions[#current_tab.sessions].role == "user" then
            table.remove(current_tab.sessions)
          end
          current_tab.status = "idle"
          current_tab.progress_status = nil
          current_tab.input = prompt_text
          current_tab.cursor = #prompt_text
          core.redraw = true
          return
        end
        if decision and decision.isolated and decision.worktree then
          current_tab._active_worktree = decision.worktree
          current_tab.progress_status = "Isolated on " .. tostring(decision.worktree.branch)
          core.log("[AI Branch] Running in isolated worktree branch '%s'.", tostring(decision.worktree.branch))
          dispatch_tool_process(resolved_prompt, decision.workspace)
        else
          run_direct()
        end
      end)
    else
      run_direct()
    end
  end

  if tool_id ~= "cloud_api" and full_prompt:find("[IMAGE_ATTACHMENT:", 1, true) then
    local embedder = USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "image_embedder.py"
    local ptmp_dir = USERDIR .. PATHSEP .. "tempfiles"
    pcall(system.mkdir, ptmp_dir)
    local img_prompt_file = ptmp_dir .. PATHSEP .. "img_embed_" .. tostring(os.time()) .. "_" .. tostring(math.random(1000, 9999)) .. ".txt"
    local pf = io.open(img_prompt_file, "wb")
    if pf then
      pf:write(full_prompt)
      pf:close()
      current_tab.progress_status = "Embedding image..."
      local ep = process.start({ resolve_python_bin(), embedder, "--expand-prompt-file", img_prompt_file }, {
        stdin = process.REDIRECT_DISCARD,
        stdout = process.REDIRECT_DISCARD,
        stderr = process.REDIRECT_DISCARD,
      })
      if ep then
        core.add_thread(function()
          while ep:running() do coroutine.yield(0.05) end
          local expanded_p = full_prompt
          local rf = io.open(img_prompt_file, "rb")
          if rf then
            local content = rf:read("*a")
            rf:close()
            if content and #content > 0 then expanded_p = content end
          end
          pcall(os.remove, img_prompt_file)
          current_tab.progress_status = nil
          launch_with_checkpoint(expanded_p)
        end)
        return
      end
      pcall(os.remove, img_prompt_file)
    end
  end

  launch_with_checkpoint(full_prompt)
end

local function is_resume_picker()
  return core.active_view == core.command_view and core.command_view.label == "Select Conversation to Resume (Ctrl+P: Pin, Ctrl+Del: Delete)"
end

command.add(is_resume_picker, {
  ["antigravity:delete-conversation"] = function()
    local item = core.command_view.suggestions[core.command_view.suggestion_idx]
    if item and item.cid then
      local base_dir = (os.getenv("USERPROFILE") or os.getenv("HOME"))
      local brain_path = base_dir .. PATHSEP .. ".gemini/antigravity-cli/brain/" .. item.cid
      if PLATFORM == "Windows" then
        process.start({ "cmd.exe", "/c", "rmdir", "/S", "/Q", brain_path:gsub("/", "\\") }, {
          stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD
        })
      else
        process.start({ "rm", "-rf", brain_path }, {
          stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD
        })
      end
        core.log("Deleted conversation: " .. item.text)
        if instance then
          local current_text = core.command_view:get_text()
          core.command_view:exit()
          instance:show_resume_picker()
          core.command_view:set_text(current_text)
        end
    end
  end,
  ["antigravity:toggle-pin-conversation"] = function()
    local item = core.command_view.suggestions[core.command_view.suggestion_idx]
    if item and item.cid then
      local base_dir = (os.getenv("USERPROFILE") or os.getenv("HOME"))
      local pinned_path = base_dir .. PATHSEP .. ".gemini/antigravity-cli/pinned_cids.txt"
      local pinned = {}
      local f = io.open(pinned_path, "r")
      if f then
        for line in f:lines() do
          local c = line:match("^%s*(.-)%s*$")
          if c and c ~= "" then pinned[c] = true end
        end
        f:close()
      end
      
      if pinned[item.cid] then
        pinned[item.cid] = nil
        core.log("Unpinned conversation.")
      else
        pinned[item.cid] = true
        core.log("Pinned conversation.")
      end
      
      f = io.open(pinned_path, "w")
      if f then
        for c, _ in pairs(pinned) do f:write(c .. "\n") end
        f:close()
      end
      if instance then
        local current_text = core.command_view:get_text()
        core.command_view:exit()
        instance:show_resume_picker()
        core.command_view:set_text(current_text)
      end
    end
  end
})

keymap.add({
  ["ctrl+delete"] = "antigravity:delete-conversation",
  })

-- ── Voice Typing & Edge Neural TTS Readout Engine ───────────────────────────
function AGView:_set_voice_error(msg, is_fatal)
  if not msg or msg == "" then
    self.voice_error = nil
    self.voice_error_at = nil
    core.redraw = true
    return
  end
  local clean = tostring(msg):gsub("[\r\n]+", " "):gsub("%s+", " "):match("^%s*(.-)%s*$")
  self.voice_error = clean
  self.voice_error_at = os.time()
  if is_fatal then
    core.error("[Voice] %s", clean)
  else
    core.log("[Voice] %s", clean)
  end
  core.redraw = true
end

local function _proc_write_ok(proc, data)
  if not proc or not data then return false end
  local ok, res = pcall(function() return proc:write(data) end)
  if not ok then return false end
  if res == false or res == 0 then return false end
  return true
end

function AGView:_ensure_tts_proc()
  if self.tts_proc and self.tts_proc:running() and self._tts_reader_proc == self.tts_proc then
    return self.tts_proc
  end
  if self.tts_proc and not self.tts_proc:running() then
    self.tts_proc = nil
  end
  local proc = self.tts_proc
  if not proc then
    local script = USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "voice_tts_bridge.py"
    if not system.get_file_info(script) then
      self:_set_voice_error("Edge Neural TTS script missing: scripts/voice_tts_bridge.py", true)
      return nil
    end
    local err
    proc, err = process.start({ resolve_python_bin(), "-u", script }, {
      stdout = process.REDIRECT_PIPE,
      stdin  = process.REDIRECT_PIPE,
      stderr = process.REDIRECT_PIPE,
    })
    if not proc then
      self:_set_voice_error("Failed to start Voice TTS engine: " .. tostring(err or "unknown error"), true)
      return nil
    end
    self.tts_proc = proc
  end
  self.tts_speaking = false
  self._tts_synthesizing = false

  -- Per-process reader ownership: replacing tts_proc ALWAYS gets a fresh reader coroutine
  -- (fixes permanent silent-TTS / pipe-buffer deadlock after respawn).
  if self._tts_reader_proc ~= proc then
    self._tts_reader_proc = proc
    local active_proc = proc
    core.add_thread(function()
      local ok_json, json = pcall(require, "plugins.lsp.json")
      local line_acc = ""
      local stderr_acc = ""
      local saw_evt_err = false

      local function _active_sub_tab()
        return self._subtitle_tab or self.interview_tab or self:state()
      end

      local function _release_subtitle_hold(sub_tab, show_full)
        local st = sub_tab or _active_sub_tab()
        if st then
          st._subtitle_hold = nil
          st._subtitle_done_at = nil
          st._subtitle_state = nil
          local last_s = st.sessions and st.sessions[#st.sessions]
          if show_full and last_s and last_s.role == "ai" then
            last_s.text = st._ai_buf or last_s.text or ""
            st._ai_displayed_chars = #(st._ai_buf or "")
            last_s._stream_done = (st.process == nil)
            last_s.blocks = nil
            st.scroll_to_bottom = true
          end
        end
        if self._subtitle_tab == st then
          self._subtitle_tab = nil
        end
        core.redraw = true
      end

      local function _tick_subtitle_reveal()
        if self.tts_paused then return end
        local st = _active_sub_tab()
        local ss = st and st._subtitle_state
        if not ss or not ss.active or not ss.tab then return end
        local words = ss.chunk_words
        if not words or #words == 0 then return end
        local now_t = system.get_time()
        local elapsed = math.max(0, now_t - (ss.started_at or 0))
        local elapsed_ms = elapsed * 1000.0
        local target_n
        if ss.word_timings and #ss.word_timings > 0 then
          -- Exact WordBoundary timestamp sync (compensated for Smart-Speed silence trims!)
          local count = 0
          for wi = 1, #ss.word_timings do
            local t_ms = tonumber(ss.word_timings[wi][1]) or 0
            if t_ms <= elapsed_ms then count = wi else break end
          end
          target_n = math.max(1, math.min(#words, count))
        else
          local frac = (ss.dur_sec and ss.dur_sec > 0) and math.min(1.0, elapsed / ss.dur_sec) or 1.0
          target_n = math.max(1, math.min(#words, math.floor(frac * #words + 0.5)))
        end
        if target_n ~= ss.shown_words then
          ss.shown_words = target_n
          local part = table.concat(words, " ", 1, target_n)
          local combined = (#ss.prefix > 0) and (ss.prefix .. " " .. part) or part
          local last_s = ss.tab.sessions and ss.tab.sessions[#ss.tab.sessions]
          if last_s and last_s.role == "ai" then
            last_s.text = combined
            last_s._stream_done = false
            -- Rate-limit full markdown block invalidation (66ms) during live subtitle reveal
            if target_n == #words or not ss.last_blk_inv or (now_t - ss.last_blk_inv) >= 0.066 then
              ss.last_blk_inv = now_t
              last_s.blocks = nil
            end
            ss.tab.scroll_to_bottom = true
            core.redraw = true
          end
        end
      end

      local function consume_tts_stdout(chunk)
        if not chunk or #chunk == 0 then return end
        line_acc = line_acc .. chunk
        while line_acc:find("\n") do
          local line, rest = line_acc:match("^(.-)\r?\n(.*)$")
          line_acc = rest or ""
          if line and #line > 2 and ok_json and json and json.decode then
            local p_ok, evt = pcall(json.decode, line)
            if p_ok and type(evt) == "table" and evt.event then
              if evt.event == "subtitle" and evt.text and #evt.text > 0 then
                local st = _active_sub_tab()
                local turn_ok = st and ((evt.turn == nil) or (st._tts_turn_id == nil) or (evt.turn == st._tts_turn_id))
                local ss = st and st._subtitle_state
                if turn_ok and ss and st._subtitle_hold then
                  if ss.active and ss.chunk_words and #ss.chunk_words > 0 then
                    local prev_full = table.concat(ss.chunk_words, " ")
                    ss.prefix = (#ss.prefix > 0) and (ss.prefix .. " " .. prev_full) or prev_full
                  end
                  local words = {}
                  for w in tostring(evt.text):gmatch("%S+") do
                    table.insert(words, w)
                  end
                  ss.active = true
                  ss.chunk_words = words
                  ss.word_timings = (type(evt.words) == "table" and #evt.words > 0) and evt.words or nil
                  ss.shown_words = 0
                  ss.started_at = system.get_time()
                  local dur_ms = tonumber(evt.dur_ms) or 0
                  ss.dur_sec = (dur_ms > 0) and math.max(0.35, dur_ms / 1000.0) or math.max(0.7, #evt.text / 15.0)
                  _tick_subtitle_reveal()
                end
              elseif evt.event == "subtitle_done" then
                local st = _active_sub_tab()
                if st then
                  local turn_ok = (evt.turn == nil) or (st._tts_turn_id == nil) or (evt.turn == st._tts_turn_id)
                  if turn_ok then
                    st._tts_finished_this_turn = true
                    if st._subtitle_hold then
                      _release_subtitle_hold(st, true)
                    end
                  end
                end
              elseif evt.event == "speaking" then
                local st = _active_sub_tab()
                local turn_ok = (not st) or (evt.turn == nil) or (st._tts_turn_id == nil) or (evt.turn == st._tts_turn_id)
                if evt.speaking == true then
                  if turn_ok then
                    self.tts_speaking = true
                    self.tts_paused = false
                    if st then st._tts_started_this_turn = true end
                    self._tts_synthesizing = false
                    self._tts_synth_started_at = nil
                    self.voice_error = nil
                    self.voice_error_at = nil
                    -- Prevent speaker-to-mic feedback loop if mic was left open
                    if self.voice_active then
                      self:stop_voice(true)
                    end
                  end
                else
                  if turn_ok then
                    self.tts_speaking = false
                    if st then st._tts_finished_this_turn = true end
                    self._tts_synthesizing = false
                    self._tts_synth_started_at = nil
                    if st and st._subtitle_hold then
                      _release_subtitle_hold(st, true)
                    end
                  end
                end
                core.redraw = true
              elseif evt.event == "status" then
                if evt.state == "synthesizing" then
                  local st = _active_sub_tab()
                  local turn_ok = (not st) or (evt.turn == nil) or (st._tts_turn_id == nil) or (evt.turn == st._tts_turn_id)
                  if turn_ok then
                    if st then st._tts_started_this_turn = true end
                    self._tts_synthesizing = true
                    self._tts_synth_started_at = system.get_time()
                    core.redraw = true
                  end
                elseif evt.state == "tts_voice_retry" then
                  self._tts_synth_started_at = system.get_time()
                  core.log("[Voice TTS] Retrying with %s", tostring(evt.voice or "default"))
                end
              elseif evt.event == "error" and evt.message then
                local st = _active_sub_tab()
                local turn_ok = (not st) or (evt.turn == nil) or (st._tts_turn_id == nil) or (evt.turn == st._tts_turn_id)
                saw_evt_err = true
                if turn_ok then
                  self.tts_speaking = false
                  self._tts_synthesizing = false
                  self._tts_synth_started_at = nil
                  if st then
                    st._tts_finished_this_turn = true
                    if st._subtitle_hold then
                      _release_subtitle_hold(st, true)
                    end
                  end
                end
                local is_fatal = (evt.code == "auth" or evt.code == "dependency")
                self:_set_voice_error("[Voice TTS] " .. tostring(evt.message), is_fatal)
              end
            end
          end
        end
      end

      while self.tts_proc == active_proc and active_proc:running() do
        consume_tts_stdout(active_proc:read_stdout(4096))
        _tick_subtitle_reveal()
        local ech = active_proc:read_stderr(4096)
        if ech and #ech > 0 then
          stderr_acc = (stderr_acc .. ech):sub(-2048)
        end
        coroutine.yield(0.025)
      end

      if active_proc then
        pcall(function()
          for _ = 1, 8 do
            local ch = active_proc:read_stdout(4096)
            if not ch or #ch == 0 then break end
            consume_tts_stdout(ch)
          end
          for _ = 1, 8 do
            local ech = active_proc:read_stderr(4096)
            if not ech or #ech == 0 then break end
            stderr_acc = (stderr_acc .. ech):sub(-2048)
          end
        end)
        local rc = nil
        pcall(function() rc = active_proc:returncode() end)
        -- Suppress bogus fatal errors when we intentionally stopped/replaced/killed the TTS daemon
        -- (Lite-XL reports rc == -1 on Windows terminate/kill, and self.tts_proc ~= active_proc on respawn).
        if self.tts_proc == active_proc then
          if rc and rc ~= 0 and not saw_evt_err and not self._tts_intentional_stop then
            local detail = stderr_acc:gsub("[\r\n]+", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
            if #detail > 160 then detail = detail:sub(-160) end
            if rc ~= -1 or #detail > 0 then
              local suffix = (#detail > 0) and (": " .. detail) or ""
              self:_set_voice_error("Voice TTS exited unexpectedly (code " .. tostring(rc) .. ")" .. suffix, true)
            end
          end
          self._tts_intentional_stop = false
        end
      end

      if self.tts_proc == active_proc then
        self.tts_proc = nil
        self.tts_speaking = false
        self._tts_synthesizing = false
        self._tts_synth_started_at = nil
        local st = _active_sub_tab()
        if st and st._subtitle_hold then
          _release_subtitle_hold(st, true)
        end
      end
      if self._tts_reader_proc == active_proc then
        self._tts_reader_proc = nil
      end
      core.redraw = true
    end)
  end
  return proc
end

function AGView:speak_tts(text, kind, opts)
  local is_stream_end = (kind == "stream" and opts and opts.done == true)
  if (not text or text == "") and not is_stream_end then return end
  text = text or ""
  -- Edge Neural TTS runs primary (zero API key, zero quota) inside voice_tts_bridge.py
  self._tts_quota_until = nil

  -- Filter out system messages and status updates from TTS (modular helper)
  local filtered_text = ag_voice_helpers and ag_voice_helpers.filter_tts_text(text) or tostring(text or "")

  -- Skip if no meaningful content after filtering (unless closing a streamed turn)
  if not filtered_text:match("%S") and not is_stream_end then
    if core.log_quiet then core.log_quiet("[VoiceDiag] TTS skip: empty after filter (raw=%d)", #tostring(text)) end
    return
  end

  local ok_json, json = pcall(require, "plugins.lsp.json")
  if not ok_json or not json or not json.encode then
    self:_set_voice_error("JSON encoder unavailable for Voice TTS.", true)
    return
  end
  local proc = self:_ensure_tts_proc()
  if not proc then return end

  -- Voice selection: match exact speaking persona during Interview Mode with AI Teams
  local vid = (config.ai_sidebar and config.ai_sidebar.elevenlabs_voice_id) or "EXAVITQu4vr4xnSDxMaL"
  if self.interview_active and (config.ai_sidebar and config.ai_sidebar.use_teams_for_interview) then
    local voices = self.interviewer_voices
    local spk = (self._interview_last_speaker or ""):lower()
    if spk:find("tech", 1, true) or spk:find("engineer", 1, true) or spk:find("architect", 1, true) then
      vid = voices.technical
    elseif spk:find("behav", 1, true) or spk:find("product", 1, true) or spk:find("manager", 1, true) then
      vid = voices.behavioral
    elseif spk:find("hr", 1, true) or spk:find("recruit", 1, true) or spk:find("people", 1, true) then
      vid = voices.hr
    else
      local voice_order = { voices.technical, voices.behavioral, voices.hr }
      local idx = math.max(1, self.interview_team_idx or 1)
      vid = voice_order[((idx - 1) % #voice_order) + 1]
    end
  end

  local spd = (config.ai_sidebar and config.ai_sidebar.elevenlabs_speed) or 1.0
  local stab = (config.ai_sidebar and config.ai_sidebar.elevenlabs_stability) or 0.52
  local active_sub_tab = (opts and opts.tab) or self._subtitle_tab or self.interview_tab or self:state()
  local turn_id = (opts and opts.turn) or (active_sub_tab and active_sub_tab._tts_turn_id) or self._tts_turn_seq
  if kind == "final" or (kind == "stream" and (tonumber(opts and opts.seq) or 0) == 0) then
    self.tts_paused = false
  end
  local payload_tbl = {
    cmd = "speak",
    text = tostring(filtered_text),
    kind = kind or "final",
    voice_id = vid,
    speed = spd,
    stability = stab,
    turn = turn_id,
  }
  if kind == "stream" and opts then
    payload_tbl.seq = tonumber(opts.seq) or 0
    payload_tbl.done = (opts.done == true)
  end
  local enc_ok, payload = pcall(json.encode, payload_tbl)
  if not enc_ok or not payload then
    self:_set_voice_error("Failed to encode Voice TTS payload.", false)
    return
  end
  local ok_w = _proc_write_ok(proc, payload .. "\n")
  if not ok_w then
    -- Respawn daemon once in case previous pipe closed between turns
    pcall(function() proc:kill() end)
    if self.tts_proc == proc then self.tts_proc = nil end
    proc = self:_ensure_tts_proc()
    if proc then
      ok_w = _proc_write_ok(proc, payload .. "\n")
    end
    if not ok_w then
      self:_set_voice_error("Could not write to Voice TTS process.", true)
      return
    end
  end
  if active_sub_tab and filtered_text:match("%S") then
    active_sub_tab._tts_dispatched_this_turn = true
    active_sub_tab._tts_dispatched_at = system.get_time()
  end
  if core.log_quiet then
    core.log_quiet("[VoiceDiag] TTS sent kind=%s chars=%d turn=%s voice=%s", tostring(kind or "final"), #tostring(filtered_text), tostring(turn_id), tostring(vid))
  end
end

function AGView:stop_tts()
  if self.tts_proc and self.tts_proc:running() then
    _proc_write_ok(self.tts_proc, '{"cmd":"stop"}\n')
  end
  self._tts_synthesizing = false
  self._tts_synth_started_at = nil
  self.tts_paused = false
  -- Release any active subtitle hold so stopping TTS never leaves an empty chat bubble
  local st = self._subtitle_tab or self.interview_tab or self:state()
  if st and st._subtitle_hold then
    st._subtitle_hold = nil
    st._subtitle_done_at = nil
    st._subtitle_state = nil
    local last_s = st.sessions and st.sessions[#st.sessions]
    if last_s and last_s.role == "ai" then
      last_s.text = st._ai_buf or last_s.text or ""
      st._ai_displayed_chars = #(st._ai_buf or "")
      last_s._stream_done = (st.process == nil)
      last_s.blocks = nil
    end
    self._subtitle_tab = nil
  end
  if self.tts_speaking then
    self.tts_speaking = false
  end
  core.redraw = true
end

function AGView:pause_tts()
  if self.tts_proc and self.tts_proc:running() then
    if _proc_write_ok(self.tts_proc, '{"cmd":"pause"}\n') then
      self.tts_paused = true
      local st = self._subtitle_tab or self.interview_tab or self:state()
      if st and st._subtitle_state and st._subtitle_state.active and not st._subtitle_state.paused_at then
        st._subtitle_state.paused_at = system.get_time()
      end
      core.redraw = true
    end
  end
end

function AGView:resume_tts()
  if self.tts_proc and self.tts_proc:running() and self.tts_paused then
    if _proc_write_ok(self.tts_proc, '{"cmd":"resume"}\n') then
      self.tts_paused = false
      local st = self._subtitle_tab or self.interview_tab or self:state()
      if st and st._subtitle_state and st._subtitle_state.paused_at then
        local paused_dur = math.max(0, system.get_time() - st._subtitle_state.paused_at)
        st._subtitle_state.started_at = (st._subtitle_state.started_at or system.get_time()) + paused_dur
        st._subtitle_state.paused_at = nil
      end
      core.redraw = true
    end
  end
end

function AGView:toggle_voice_tts()
  if self.tts_speaking or self._tts_synthesizing then
    self:stop_tts()
    core.log("[Voice TTS] Stopped speech playback.")
    return
  end
  config.ai_sidebar.voice_tts = not (config.ai_sidebar.voice_tts == true)
  if config.ai_sidebar.voice_tts then
    self:_ensure_tts_proc()
    core.log("[Voice TTS] Free Edge Neural TTS readout enabled for AI responses.")
  else
    self:stop_tts()
    core.log("[Voice TTS] Always-on readout disabled (still reads back Voice-mode prompts).")
  end
  core.redraw = true
end

function AGView:select_elevenlabs_voice()
  local voices = {
    -- US English
    { text = "Ava (US) — Warm Natural Female (Default)",           id = "en-US-AvaMultilingualNeural" },
    { text = "Emma (US) — Calm & Clear Female",                    id = "en-US-EmmaMultilingualNeural" },
    { text = "Aria (US) — Expressive Female",                      id = "en-US-AriaNeural" },
    { text = "Jenny (US) — Friendly Conversational Female",        id = "en-US-JennyNeural" },
    { text = "Michelle (US) — Clear Narrator Female",              id = "en-US-MichelleNeural" },
    { text = "Andrew (US) — Warm Narrator Male",                   id = "en-US-AndrewMultilingualNeural" },
    { text = "Brian (US) — Deep Crisp Male",                       id = "en-US-BrianMultilingualNeural" },
    { text = "Christopher (US) — Authoritative Male",              id = "en-US-ChristopherNeural" },
    { text = "Guy (US) — Conversational Male",                     id = "en-US-GuyNeural" },
    { text = "Eric (US) — Steady Clear Male",                      id = "en-US-EricNeural" },
    -- Indian English
    { text = "Neerja (IN) — Expressive Indian Female",             id = "en-IN-NeerjaExpressiveNeural" },
    { text = "Neerja (IN) — Warm Indian Female",                   id = "en-IN-NeerjaNeural" },
    { text = "Prabhat (IN) — Natural Indian Male",                 id = "en-IN-PrabhatNeural" },
    -- UK / British English
    { text = "Hollie (UK) — Natural British Female",               id = "en-GB-HollieNeural" },
    { text = "Oliver (UK) — Natural British Male",                 id = "en-GB-OliverNeural" },
    -- Australian / Irish / Canadian English
    { text = "Natasha (AU) — Australian Female",                   id = "en-AU-NatashaNeural" },
    { text = "William (AU) — Australian Male",                     id = "en-AU-WilliamMultilingualNeural" },
    { text = "Emily (IE) — Irish Female",                          id = "en-IE-EmilyNeural" },
    { text = "Connor (IE) — Irish Male",                           id = "en-IE-ConnorNeural" },
    { text = "Clara (CA) — Canadian Female",                       id = "en-CA-ClaraNeural" },
    { text = "Liam (CA) — Canadian Male",                          id = "en-CA-LiamNeural" },
    { text = "Custom Edge Voice Name...",                          id = "__custom__" },
  }
  core.command_view:enter("Select Edge Neural Voice", {
    submit = function(text, item)
      local vid = item and item.id or nil
      if vid == "__custom__" or (not vid and text and #text > 5) then
        if vid == "__custom__" then
          core.command_view:enter("Enter Edge Voice Name (e.g. en-US-AvaMultilingualNeural)", {
            submit = function(custom_id)
              custom_id = (custom_id or ""):match("^%s*(.-)%s*$")
              if #custom_id > 0 then
                config.ai_sidebar.elevenlabs_voice_id = custom_id
                if self.tts_proc and self.tts_proc:running() then
                  local ok_j, json = pcall(require, "plugins.lsp.json")
                  if ok_j and json and json.encode then
                    pcall(function() self.tts_proc:write(json.encode({ cmd = "set_voice", voice_id = custom_id }) .. "\n") end)
                  end
                end
                core.log("[Voice TTS] Voice updated: %s", custom_id)
              end
            end
          })
          return
        end
        vid = text:match("^%s*(.-)%s*$")
      end
      if vid and #vid > 0 then
        config.ai_sidebar.elevenlabs_voice_id = vid
        if self.tts_proc and self.tts_proc:running() then
          local ok_j, json = pcall(require, "plugins.lsp.json")
          if ok_j and json and json.encode then
            pcall(function() self.tts_proc:write(json.encode({ cmd = "set_voice", voice_id = vid }) .. "\n") end)
          end
        end
        core.log("[Voice TTS] Selected voice: %s", (item and item.text) or vid)
      end
    end,
    suggest = function(text)
      local q = (text or ""):lower()
      local out = {}
      for _, v in ipairs(voices) do
        if q == "" or v.text:lower():find(q, 1, true) then
          out[#out + 1] = v
        end
      end
      return out
    end
  })
end

function AGView:_ensure_voice_proc()
  if self.voice_proc and self.voice_proc:running() and self._voice_reader_proc == self.voice_proc then
    return self.voice_proc
  end
  if self.voice_proc and not self.voice_proc:running() then
    self.voice_proc = nil
  end
  local proc = self.voice_proc
  local stt_backend = (config.ai_sidebar and config.ai_sidebar.voice_stt_backend) or "auto"
  local argv
  if not proc then
    -- Respect configured STT backend ("auto" = Cloudflare Workers AI -> Groq)
    if stt_backend == "win" then
      local ps1 = USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "voice_win_speech.ps1"
      argv = { "C:\\Windows\\System32\\WindowsPowerShell\\v1.0\\powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", ps1 }
    else
      local script = USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "voice_typing_bridge.py"
      if not system.get_file_info(script) then
        self:_set_voice_error("Voice typing bridge script not found: " .. tostring(script), true)
        return nil
      end
      argv = { resolve_python_bin(), "-u", script, "--daemon", "--backend", tostring(stt_backend), "--silence", "1.35" }
      if config.ai_sidebar and config.ai_sidebar.voice_auto_submit == false then
        table.insert(argv, "--no-auto-submit")
      end
    end

    local err
    proc, err = process.start(argv, {
      stdout = process.REDIRECT_PIPE,
      stdin  = process.REDIRECT_PIPE,
      stderr = process.REDIRECT_PIPE
    })
    if not proc then
      self:_set_voice_error("Failed to start voice typing process: " .. tostring(err or "unknown error"), true)
      return nil
    end

    self.voice_proc = proc
    core.log("[VoiceDiag] STT backend=%s argv=%s", tostring(stt_backend), table.concat(argv or {}, " "))
  end

  -- Per-process reader ownership: replacing voice_proc ALWAYS gets a fresh reader coroutine
  -- (fixes permanent deaf-STT / pipe-buffer deadlock after respawn).
  if self._voice_reader_proc ~= proc then
    self._voice_reader_proc = proc
    local active_proc = proc
    core.add_thread(function()
      local ok_json, json = pcall(require, "plugins.lsp.json")
      local line_acc = ""
      local stderr_acc = ""
      local fatal_reported = false

      -- Strip standalone filler words (um/uh/er...) while preserving trailing sentence punctuation.
      local FILLER_WORDS = { um=true, uh=true, er=true, erm=true, ah=true, eh=true, mm=true, hmm=true, hm=true,
        ["you know"]=true, ["i mean"]=true }
      local function clean_fillers(t)
        if not t or #t == 0 then return t end
        local orig = t
        local trailing = t:match("([%.!?,;:]+)%s*$") or ""
        t = t:gsub("[%s%.!?,;:]+$", "")
        local words = {}
        for w in t:gmatch("%S+") do table.insert(words, w) end
        local out = {}
        local i = 1
        local function norm(w) return w:lower():gsub("[^%a%s]", " "):gsub("%s+", " "):gsub("^%s*(.-)%s*$", "%1") end
        while i <= #words do
          local lw = norm(words[i])
          if FILLER_WORDS[lw] then
            i = i + 1
          elseif i < #words and FILLER_WORDS[norm(words[i] .. " " .. words[i+1])] then
            i = i + 2
          else
            table.insert(out, words[i]); i = i + 1
          end
        end
        local cleaned = table.concat(out, " ")
        if #cleaned:gsub("%s", "") == 0 then return orig end
        return cleaned .. trailing
      end

      local function _voice_target_tab()
        if self.interview_active and self.interview_tab then
          return self.interview_tab
        end
        return self:state()
      end

      local function consume_voice_stdout(chunk)
        if not chunk or #chunk == 0 then return false end
        line_acc = line_acc .. chunk
        while line_acc:find("\n") do
          local line, rest = line_acc:match("^(.-)\r?\n(.*)$")
          line_acc = rest or ""
          if line and #line > 3 and ok_json and json and json.decode then
            local p_ok, evt = pcall(json.decode, line)
            if p_ok and type(evt) == "table" and evt.event then
              if evt.event == "level" then
                self._voice_last_evt_at = system.get_time()
                self._voice_ready = true
                if self.voice_active then
                  self.voice_level = evt.rms or 0
                  if evt.speaking ~= nil then
                    self.voice_speaking = evt.speaking
                  end
                end
              elseif evt.event == "ready" then
                self._voice_last_evt_at = system.get_time()
                self._voice_ready = true
                core.log("[VoiceDiag] ready backend=%s threshold=%s", tostring(evt.backend), tostring(evt.threshold))
                self.voice_error = nil
                self.voice_error_at = nil
                core.redraw = true
              elseif evt.event == "status" then
                self._voice_last_evt_at = system.get_time()
                if evt.state == "speaking" and self.voice_active then
                  self.voice_speaking = true
                  self._voice_processing = false
                  self._voice_proc_started_at = nil
                  core.redraw = true
                elseif evt.state == "processing" then
                  self.voice_speaking = false
                  self._voice_processing = true
                  self._voice_proc_started_at = system.get_time()
                  core.redraw = true
                elseif evt.state == "listening" or evt.state == "paused" then
                  self.voice_speaking = false
                  self._voice_processing = false
                  self._voice_proc_started_at = nil
                  core.redraw = true
                elseif evt.state == "stt_fallback" then
                  core.log("[Voice STT] Switched to fallback backend: %s", tostring(evt.backend or "groq"))
                end
              elseif evt.event == "error" then
                self._voice_last_evt_at = system.get_time()
                self._voice_proc_started_at = nil
                core.error("[VoiceDiag] code=%s fatal=%s: %s", tostring(evt.code), tostring(evt.fatal), tostring(evt.message))
                local code = evt.code or "stt"
                local msg = evt.message or "Voice typing failed."
                local is_fatal = (evt.fatal == true)
                  or code == "missing_key" or code == "dependency" or code == "audio"
                  or (code == "auth" and evt.fatal ~= false)
                self.voice_speaking = false
                self._voice_processing = false
                self:_set_voice_error(msg, is_fatal)
                if is_fatal then
                  fatal_reported = true
                  self:stop_voice(true)
                end
              elseif evt.event == "interim" and evt.text and #evt.text > 0 then
                self._voice_last_evt_at = system.get_time()
                if self.voice_active then
                  local ttab = _voice_target_tab()
                  ttab.input = evt.text
                  ttab.cursor = #(ttab.input)
                  core.redraw = true
                end
              elseif evt.event == "final" and evt.text and #evt.text > 0 then
                self._voice_last_evt_at = system.get_time()
                self._voice_proc_started_at = nil
                -- Accept transcripts that were already in-flight ("processing") even if user
                -- clicked PAUSE while Cloudflare/Groq was finishing the HTTP request.
                local accept_final = self.voice_active or self._voice_processing
                self._voice_processing = false
                if accept_final then
                  evt.text = clean_fillers(evt.text)
                  if #evt.text > 0 then
                    local ttab = _voice_target_tab()
                    ttab.input = evt.text
                    ttab.cursor = #(ttab.input)
                    self.voice_speaking = false
                    core.redraw = true
                    local word_cnt = 0
                    for _ in evt.text:gmatch("%S+") do word_cnt = word_cnt + 1 end
                    local auto_enabled = (not config.ai_sidebar or config.ai_sidebar.voice_auto_submit ~= false)
                    local can_submit = auto_enabled and (
                      evt.auto_submit or (self.interview_active and not evt.uncertain and word_cnt >= 2)
                    )
                    if can_submit then
                      local q = (ttab.input or ""):match("^%s*(.-)%s*$")
                      if q and #q > 0 then
                        self:_ensure_tts_proc()
                        -- Interview mode: use shared _wrap_interview_turn (same path as typed replies)
                        if self.interview_active and self.interview_system_prompt then
                          if self.tts_speaking then
                            self:pause_tts()
                          end
                          self:stop_voice(true)

                          local interview_prompt = self:_wrap_interview_turn(q)
                          self:_submit_on_tab(ttab, interview_prompt, false, nil, true, true)
                          ttab.input = ""
                          ttab.cursor = 0
                          ttab.history = { { input = "", cursor = 0 } }
                          ttab.history_idx = 1
                          core.redraw = true

                          -- Fast post-TTS mic reopen (60ms poll, skips blind 6s grace once TTS ran)
                          self:_schedule_interview_mic_reopen(ttab, false)
                        else
                          -- Normal mode
                          self:stop_voice(true)
                          self:_submit_on_tab(ttab, q, false, nil, false, true)
                          ttab.input = ""
                          ttab.cursor = 0
                          ttab.history = { { input = "", cursor = 0 } }
                          ttab.history_idx = 1
                          core.redraw = true
                        end
                      end
                    elseif self.interview_active and evt.uncertain and auto_enabled then
                      -- Never permanently kill hands-free Interview Mode on background noise hallucinations
                      ttab.input = ""
                      ttab.cursor = 0
                      core.log("[Voice] Ignored low-confidence noise (%s) — still listening.", tostring(evt.text):sub(1, 32))
                      core.redraw = true
                    else
                      -- Keep transcript in input box instead of sending low-confidence speech
                      self:stop_voice(true)
                      if evt.uncertain then
                        core.log("[Voice] Low confidence transcript — review text and press Enter to send.")
                      else
                        core.log("[Voice] Transcript ready — review and press Enter to send.")
                      end
                      core.redraw = true
                    end
                  end
                end
              end
            end
          end
        end
        return false
      end

      while self.voice_proc == active_proc and active_proc:running() do
        consume_voice_stdout(active_proc:read_stdout(4096))
        local ech = active_proc:read_stderr(4096)
        if ech and #ech > 0 then
          stderr_acc = (stderr_acc .. ech):sub(-2048)
        end
        coroutine.yield(0.04)
      end

      pcall(function()
        for _ = 1, 8 do
          local ch = active_proc:read_stdout(4096)
          if not ch or #ch == 0 then break end
          consume_voice_stdout(ch)
        end
        for _ = 1, 8 do
          local ech = active_proc:read_stderr(4096)
          if not ech or #ech == 0 then break end
          stderr_acc = (stderr_acc .. ech):sub(-2048)
        end
      end)

      if self.voice_proc == active_proc then
        if self.voice_active and not fatal_reported then
          local rc = nil
          pcall(function() rc = active_proc:returncode() end)
          local detail = stderr_acc:gsub("[\r\n]+", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
          if #detail > 160 then detail = detail:sub(-160) end
          local suffix = (#detail > 0) and (": " .. detail) or ""
          if rc and rc ~= 0 then
            self:_set_voice_error("Voice STT exited (code " .. tostring(rc) .. ")" .. suffix, true)
          else
            self:_set_voice_error("Voice STT stopped while listening" .. suffix, true)
          end
        end
        self.voice_proc = nil
        self._voice_ready = false
        self._voice_proc_started_at = nil
        if self.voice_active then
          self.voice_active = false
          self.voice_speaking = false
          self.voice_level = 0
        end
        self._voice_processing = false
      end
      if self._voice_reader_proc == active_proc then
        self._voice_reader_proc = nil
      end
      core.redraw = true
    end)
  end
  return proc
end

function AGView:start_voice()
  if self.voice_active then return end
  -- Stop any active TTS playback before opening microphone to prevent speaker-to-mic feedback
  self:stop_tts()
  self.voice_error = nil
  self.voice_error_at = nil
  self._voice_processing = false

  local proc = self:_ensure_voice_proc()
  if not proc then return end

  local auto_cmd = (config.ai_sidebar and config.ai_sidebar.voice_auto_submit == false)
    and "AUTO_SUBMIT_OFF\n" or "AUTO_SUBMIT_ON\n"
  local cont_cmd = self.interview_active and "CONTINUOUS_ON\n" or "CONTINUOUS_OFF\n"
  local start_cmds = auto_cmd .. cont_cmd .. "LISTEN\n"
  local ok_w = _proc_write_ok(proc, start_cmds)
  if not ok_w then
    pcall(function() proc:kill() end)
    if self.voice_proc == proc then self.voice_proc = nil end
    proc = self:_ensure_voice_proc()
    if not proc then return end
    ok_w = _proc_write_ok(proc, start_cmds)
    if not ok_w then
      self:_set_voice_error("Could not signal voice typing daemon.", true)
      return
    end
  end

  self.voice_active = true
  self.voice_speaking = false
  self.voice_level = 0
  local now_v = system.get_time()
  self._voice_started_at = now_v
  self._voice_last_evt_at = now_v
  self._voice_proc_started_at = nil
  core.log("[Voice] 🎙️ Real-time voice typing active (Speak normally)")
  core.redraw = true
end

function AGView:stop_voice(silent)
  if not self.voice_active then
    self._voice_processing = false
    self._voice_proc_started_at = nil
    return
  end
  self.voice_active = false
  self.voice_speaking = false
  self._voice_processing = false
  self._voice_proc_started_at = nil
  self.voice_level = 0
  if self.voice_proc and self.voice_proc:running() then
    local ok_w = _proc_write_ok(self.voice_proc, "PAUSE\n")
    if not ok_w then
      pcall(function() self.voice_proc:kill() end)
      self.voice_proc = nil
    end
  end
  if not silent then
    core.log("[Voice] Voice typing deactivated.")
  end
  core.redraw = true
end

function AGView:toggle_voice()
  if self.tts_speaking then
    self:stop_tts()
    core.log("[Voice] Stopped speech playback.")
    return
  end
  if self.voice_active then
    self:stop_voice()
  else
    self:start_voice()
  end
end

-- ── Stall Detection & Action Helpers (Interview & Multi-Agent Modes Only) ──
function AGView:_is_stall_ui_allowed(tab)
  if self.interview_active == true then return true end
  local st = tab or self:state()
  if st and (st._is_interview_turn == true or st._is_multi_agent == true) then
    return true
  end
  return false
end

function AGView:_get_stall_info(now_t)
  if ag_voice_helpers and ag_voice_helpers.get_stall_info then
    return ag_voice_helpers.get_stall_info(self, now_t)
  end
  if not self:_is_stall_ui_allowed() then return nil end
  local now = now_t or system.get_time()
  -- 1. Voice / STT stalls & cold-start loader
  if self._voice_processing and self._voice_proc_started_at then
    local p_age = now - self._voice_proc_started_at
    if p_age >= 8.0 then
      return {
        kind = "voice_processing_stall",
        is_stall = true,
        elapsed = p_age,
        label = string.format("Transcription stalled (%.0fs) — retrying or restart", p_age),
        actions = {
          { id = "voice_restart", label = "Restart" },
          { id = "voice_stop",    label = "Stop" },
        },
      }
    end
  end
  if self.voice_active and not self._voice_processing then
    local last_ev = self._voice_last_evt_at or self._voice_started_at or now
    local silence_ev = now - last_ev
    if silence_ev >= 3.5 then
      return {
        kind = "voice_mic_stall",
        is_stall = true,
        elapsed = silence_ev,
        label = string.format("Mic stalled (%.0fs) — no audio events", silence_ev),
        actions = {
          { id = "voice_restart", label = "Restart" },
          { id = "voice_stop",    label = "Stop" },
        },
      }
    elseif not self._voice_ready and (now - (self._voice_started_at or now)) >= 0.4 then
      local start_age = now - (self._voice_started_at or now)
      return {
        kind = "voice_starting",
        is_stall = false,
        elapsed = start_age,
        label = string.format("Starting microphone (%.1fs)...", start_age),
        actions = {
          { id = "voice_stop", label = "Cancel" },
        },
      }
    end
  end

  -- 2. TTS synthesis stall
  if self._tts_synthesizing and not self.tts_speaking and self._tts_synth_started_at then
    local tts_age = now - self._tts_synth_started_at
    if tts_age >= 6.0 then
      return {
        kind = "tts_stall",
        is_stall = true,
        elapsed = tts_age,
        label = string.format("Speech synthesis stalled (%.0fs)", tts_age),
        actions = {
          { id = "tts_restart", label = "Reset" },
          { id = "tts_stop",    label = "Stop" },
        },
      }
    end
  end

  -- 3. Active AI response streaming stall (no stdout chunk or [STATUS:] for >= 12s)
  local st = self:state()
  if st and st.process and st.status == "running" then
    local last_c = st._last_chunk_at or st._chat_start_time or now
    local idle_c = now - last_c
    if idle_c >= 12.0 then
      return {
        kind = "ai_stream_stall",
        is_stall = true,
        elapsed = idle_c,
        label = string.format("No AI output for %.0fs — waiting or stalled", idle_c),
        actions = {
          { id = "ai_stop", label = "Stop" },
        },
      }
    end
  end

  return nil
end

function AGView:_handle_stall_action(action_id)
  if action_id == "voice_restart" then
    self:stop_voice(true)
    if self.voice_proc then
      pcall(function() self.voice_proc:kill() end)
      self.voice_proc = nil
    end
    self._voice_ready = false
    self._voice_reader_proc = nil
    core.log("[Voice] Restarting voice typing daemon...")
    self:start_voice()
  elseif action_id == "voice_stop" then
    self:stop_voice()
  elseif action_id == "tts_restart" then
    if self.tts_proc then
      self._tts_intentional_stop = true
    end
    self:stop_tts()
    self.tts_paused = false
    if self.tts_proc then
      pcall(function() self.tts_proc:kill() end)
      self.tts_proc = nil
    end
    self._tts_reader_proc = nil
    core.log("[Voice TTS] Resetting speech synthesis engine...")
    self:_ensure_tts_proc()
  elseif action_id == "tts_stop" then
    self:stop_tts()
  elseif action_id == "ai_stop" then
    local st = self:state()
    if st and st.process then
      self:_stop_tab(st, "\n\n[Stopped by user — stream stalled]")
    end
  end
  core.redraw = true
end

-- ── Ephemeral Generated Image Card Helpers ────────────────────────────────────
local function load_gen_image_rects(card)
  if not card or card.rect_data or not card.rects_path then return end
  if not system.get_file_info(card.rects_path) then return end
  local ok, data = pcall(dofile, card.rects_path)
  if ok and type(data) == "table" and data.rects then
    card.rect_data = data
  end
end

local function compute_gen_images_h(sess, msg_w, msg_pad)
  local list = sess and sess.gen_images
  if not list or #list == 0 then return 0 end
  local lh = style.font:get_height() + 2 * SCALE
  local inner_w = math.max(80 * SCALE, msg_w - 2 * msg_pad)
  local total = 6 * SCALE
  for _, card in ipairs(list) do
    if card.status == "pending" then
      load_gen_image_rects(card)
      local pw, ph = 200 * SCALE, 150 * SCALE
      if type(card.rect_data) == "table" and card.rect_data.w and card.rect_data.h then
        local avail_w = math.min(inner_w - 12 * SCALE, 260 * SCALE)
        local sc = math.min(avail_w / math.max(1, card.rect_data.w), (200 * SCALE) / math.max(1, card.rect_data.h))
        pw = math.floor(card.rect_data.w * sc)
        ph = math.floor(card.rect_data.h * sc)
      end
      card._render_w = pw
      card._render_h = ph
      total = total + 8 * SCALE + ph + 8 * SCALE + lh + 6 * SCALE + 26 * SCALE + 10 * SCALE
    elseif card.status == "loading" then
      total = total + lh + 20 * SCALE + 6 * SCALE
    elseif card.status == "error" then
      total = total + lh * 2 + 34 * SCALE + 6 * SCALE
    else
      total = total + lh + 16 * SCALE + 6 * SCALE
    end
  end
  return total
end

function AGView:_run_image_gen_action(tab, sess, card, mode)
  if not card then return end
  local gen_script = USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "image_generator.py"
  local py_bin = resolve_python_bin()

  if mode == "reject" then
    local old_id = card.id
    card.status = "rejected"
    card.rect_data = nil
    card.rects_path = nil
    if sess then sess._raw_content_h = nil end
    if old_id and old_id ~= "" then
      pcall(process.start, { py_bin, gen_script, "--reject", tostring(old_id) }, {
        stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD
      })
    end
    core.redraw = true
    return
  end

  local argv
  if mode == "accept" then
    local dest_dir = core.project_dir
    if not dest_dir or dest_dir == "" then
      local av = core.active_view
      local fpath = av and av.doc and (av.doc.abs_filename or av.doc.filename)
      if fpath then dest_dir = fpath:match("^(.*)[/\\][^/\\]+$") end
    end
    if not dest_dir or dest_dir == "" then
      dest_dir = os.getenv("USERPROFILE") or os.getenv("HOME") or USERDIR
    end
    card._busy = true
    argv = { py_bin, gen_script, "--accept", tostring(card.id), "--dest-dir", dest_dir }
  elseif mode == "redo" then
    local old_id = card.id
    local orig_prompt = card.prompt or ""
    card.status = "loading"
    card.error = nil
    card.rect_data = nil
    card.rects_path = nil
    card._busy = true
    if sess then sess._raw_content_h = nil end
    argv = { py_bin, gen_script, "--redo", tostring(old_id), "--prompt", orig_prompt }
    if card.aspect_ratio and card.aspect_ratio ~= "" then
      table.insert(argv, "--aspect")
      table.insert(argv, tostring(card.aspect_ratio))
    end
  else
    card.status = "loading"
    card.error = nil
    card.rect_data = nil
    card.rects_path = nil
    card._busy = true
    if sess then sess._raw_content_h = nil end
    argv = { py_bin, gen_script, "--prompt", tostring(card.prompt or "") }
    if card.aspect_ratio and card.aspect_ratio ~= "" then
      table.insert(argv, "--aspect")
      table.insert(argv, tostring(card.aspect_ratio))
    end
  end

  local p, err = process.start(argv, {
    stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_PIPE, stderr = process.REDIRECT_PIPE
  })
  if not p then
    card._busy = false
    card.status = (mode == "accept") and "pending" or "error"
    card.error = "Failed to launch image generator: " .. tostring(err)
    core.redraw = true
    return
  end

  core.add_thread(function()
    local out_buf, err_buf = "", ""
    while p:running() do
      local c = p:read_stdout(4096); if c and #c > 0 then out_buf = out_buf .. c end
      local e = p:read_stderr(4096); if e and #e > 0 then err_buf = err_buf .. e end
      coroutine.yield(0.08)
    end
    while true do local c = p:read_stdout(4096); if not c or #c == 0 then break end; out_buf = out_buf .. c end
    while true do local e = p:read_stderr(4096); if not e or #e == 0 then break end; err_buf = err_buf .. e end

    card._busy = false
    local ok_j, json = pcall(require, "plugins.lsp.json")
    local parsed = nil
    if ok_j and json and json.decode then
      local json_line = out_buf:match("({.*})") or out_buf
      local dec_ok, res = pcall(json.decode, json_line)
      if dec_ok and type(res) == "table" then parsed = res end
    end

    if mode == "accept" then
      if parsed and parsed.ok then
        card.status = "saved"
        card.saved_path = parsed.saved_path
        card.saved_filename = parsed.filename
        card.rect_data = nil
        card.rects_path = nil
        core.log("[Aether] Approved & saved image to: " .. tostring(parsed.saved_path))
      else
        card.status = "pending"
        core.log("[Aether] Save failed: " .. tostring((parsed and parsed.error) or err_buf))
      end
    else
      if parsed and parsed.ok then
        card.id = parsed.id
        card.prompt = parsed.prompt or card.prompt
        card.cache_path = parsed.cache_path
        card.rects_path = parsed.rects_path
        card.provider = parsed.provider
        card.model = parsed.model
        card.aspect_ratio = parsed.aspect_ratio or card.aspect_ratio
        card.status = "pending"
        card.error = nil
        load_gen_image_rects(card)
        if mode == "redo" then
          core.log("[Aether] Previous image cache cleared; regenerated candidate ready.")
        end
      else
        card.status = "error"
        card.error = (parsed and parsed.error) or (err_buf ~= "" and err_buf) or "Image generation failed"
      end
    end
    if sess then sess._raw_content_h = nil end
    if tab then tab.scroll_to_bottom = true end
    core.redraw = true
  end)
  core.redraw = true
end

-- ── Sanitize AI stdout stream (strips internal tags, tool markers & hallucinated scripts) ──
local function append_clean_ai_chunk(tab, chunk_str)
  if not chunk_str or #chunk_str == 0 then return end
  local prev = tab._ai_buf or ""
  if #prev == 0 then
    chunk_str = chunk_str:gsub("^%s+", "")
    if not chunk_str:match("%S") then return end
    tab._ai_buf = chunk_str
    return
  end
  local prev_nl = prev:match("(\n*)$") or ""
  local chunk_nl = chunk_str:match("^(\n*)") or ""
  local total_nl = #prev_nl + #chunk_nl
  if total_nl > 2 and #chunk_nl > 0 then
    local trim = math.min(#chunk_nl, total_nl - 2)
    chunk_str = chunk_str:sub(trim + 1)
  end
  tab._ai_buf = prev .. chunk_str
end

local function sanitize_ai_output(out, tab)
  if not out or #out == 0 then return "" end
  if tab then
    if tab._status_partial and tab._status_partial ~= "" then
      out = tab._status_partial .. out
      tab._status_partial = nil
    end
    if tab._img_card_partial and tab._img_card_partial ~= "" then
      out = tab._img_card_partial .. out
      tab._img_card_partial = nil
    end
    local partial_start = out:find("%[GENERATED_IMAGE_CARD:")
    if partial_start then
      local after = out:sub(partial_start)
      if not after:find("%]") then
        tab._img_card_partial = after
        out = out:sub(1, partial_start - 1)
      end
    end
    out = out:gsub("%[GENERATED_IMAGE_CARD:([^\r\n]+)%]\r?\n?", function(raw_json)
      local clean_j = raw_json:gsub("%]%s*$", "")
      local ok_j, json = pcall(require, "plugins.lsp.json")
      if ok_j and json and json.decode then
        local dec_ok, card = pcall(json.decode, clean_j)
        if dec_ok and type(card) == "table" and card.id then
          card.status = card.status or "pending"
          load_gen_image_rects(card)
          tab._pending_gen_images = tab._pending_gen_images or {}
          table.insert(tab._pending_gen_images, card)
        end
      end
      return ""
    end)
  end
  out = out:gsub("\r\n", "\n"):gsub("\r", "\n")
  -- Extract structured [PLAN_JSON:{...}] emitted by --plan-mode (strips tag from chat display)
  if tab and (tab._plan_partial and tab._plan_partial ~= "") then
    out = tab._plan_partial .. out
    tab._plan_partial = nil
  end
  out = out:gsub("[ \t]*%[PLAN_JSON:([^\n]*%])[ \t]*\n*", function(pj_raw)
    if tab and tab.plan then
      local clean_json = pj_raw:gsub("%]%s*$", "")
      local ok_j, json = pcall(require, "plugins.lsp.json")
      if ok_j and json and json.decode then
        local ok_d, parsed = pcall(json.decode, clean_json)
        if ok_d and type(parsed) == "table" and type(parsed.steps) == "table" and #parsed.steps > 0 then
          tab.plan.title = tostring(parsed.title or "Execution Plan")
          tab.plan.summary = tostring(parsed.summary or "")
          tab.plan.steps = {}
          for i, s in ipairs(parsed.steps) do
            tab.plan.steps[i] = {
              id = tonumber(s.id) or i,
              title = tostring(s.title or ("Step " .. i)),
              detail = tostring(s.detail or ""),
              status = "pending",
            }
          end
          tab.plan._parsed = true
          tab.plan.current_idx = 0
          core.redraw = true
        end
      end
    end
    return ""
  end)
  if tab and #out > 0 then
    local pj_tail = out:find("%[PLAN_JSON:[^%]\n]*$")
    if pj_tail then
      tab._plan_partial = out:sub(pj_tail)
      out = out:sub(1, pj_tail - 1)
    end
  end
  out = out:gsub("[ \t]*%[STATUS:([^\n]*%])[ \t]*\n*", function(st_block)
    local st = (st_block:match("^(.-)%]%s*$") or st_block:gsub("%]%s*$", "")):match("^%s*(.-)%s*$")
    if tab then
      tab.progress_status = st
      tab._last_chunk_at = system.get_time()
    end
    return ""
  end)
  if tab and #out > 0 then
    local st_tail_start = out:find("%[STATUS:[^%]\n]*$")
    if st_tail_start then
      tab._status_partial = out:sub(st_tail_start)
      out = out:sub(1, st_tail_start - 1)
    else
      local sfx = out:match("(%[[STATUS:]*)$")
      if sfx and #sfx >= 2 and #sfx <= 8 and string.sub("[STATUS:", 1, #sfx) == sfx then
        tab._status_partial = sfx
        out = out:sub(1, #out - #sfx)
      end
    end
  end
  out = out:gsub("\n*%-%-%- Finished %-%-%-\n*", "")
  out = out:gsub("[ \t]*%[AGENT%]%s*Using tool:[^\n]*\n*", "")
  out = out:gsub("[ \t]*Using tool:[^\n]*\n*", "")
  out = out:gsub("[ \t]*%[MCP%]%s*([^\n]*)\n*", function(mcp_msg)
    if tab and mcp_msg and #mcp_msg > 0 then
      tab.progress_status = mcp_msg
      tab._last_chunk_at = system.get_time()
    end
    return ""
  end)
  out = out:gsub("[ \t]*%[MCP NOTICE%][^\n]*\n*", "")
  out = out:gsub("[ \t]*%[INFO%]%s*([^\n]*)\n*", function(info_msg)
    if tab and info_msg and #info_msg > 0 then
      tab.progress_status = info_msg
      tab._last_chunk_at = system.get_time()
    end
    return ""
  end)
  out = out:gsub("[ \t]*%[ERROR Reading [^\n]*%][^\n]*\n*", "")
  out = out:gsub("]%s*<%]%s*minimax[^>\n]*", "")
  out = out:gsub("<invoke[^>\n]*>", "")
  out = out:gsub("</?invoke[^>]*>", "")
  out = out:gsub("</?command[^>]*>", "")
  out = out:gsub("<think.-</think>%s*", "")
  out = out:gsub("<thought.-</thought>%s*", "")
  out = out:gsub("</?think>", "")
  out = out:gsub("</?thought>", "")
  out = out:gsub("<invoke.-</invoke>%s*", "")
  out = out:gsub("</?invoke>", "")
  out = out:gsub("<tool_call.-</tool_call>%s*", "")
  out = out:gsub("</?tool_call[^>]*>", "")
  out = out:gsub("<function.-</function>%s*", "")
  out = out:gsub("<function_call.-</function_call>%s*", "")
  out = out:gsub("%[TOOL_CALLS%].-%]%s*", "")
  out = out:gsub("[ \t]*%[WARNING%][^\n]*\n*", "")
  out = out:gsub("[ \t]*%[DIAGNOSTIC%][^\n]*\n*", "")
  out = out:gsub("\n%s*%]\n", "\n")
  out = out:gsub("^%s*%]\n", "")
  out = out:gsub("\n\n\n+", "\n\n")
  if tab and (not tab._ai_buf or not tab._ai_buf:match("%S")) then
    out = out:gsub("^%s+", "")
  end
  return out
end

function AGView:_record_tab_turn(tab, user_prompt, ai_text, force)
  if not tab then return end
  if tab._turn_recorded and not force then return end
  local tid = tab.cid or tab.thread_id
  if not tid or tid == "" then return end
  local up = (user_prompt or tab._last_user_prompt or ""):match("^%s*(.-)%s*$") or ""
  local ai = (ai_text or tab._ai_buf or ""):match("^%s*(.-)%s*$") or ""
  if up == "" and ai == "" then return end
  tab._turn_recorded = true
  self._history_stale = true

  local ok_j, json = pcall(require, "plugins.lsp.json")
  if not (ok_j and json and json.encode) then return end

  local tmp_dir = USERDIR .. PATHSEP .. "tempfiles"
  pcall(system.mkdir, tmp_dir)
  local turn_file = tmp_dir .. PATHSEP .. "turn_" .. tostring(os.time()) .. "_" .. tostring(math.random(1000, 99999)) .. ".json"
  local f = io.open(turn_file, "w")
  if not f then return end
  local model_str = tab._active_model_name or ""
  local tool_str = tab._active_tool_id or (config.ai_sidebar and config.ai_sidebar.active_tool) or "agy"
  f:write(json.encode({
    thread_id = tid,
    parent_thread = tab.parent_thread_id,
    user_prompt = up,
    ai_response = ai,
    provider = tool_str,
    model = model_str,
  }))
  f:close()

  local bridge = USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "ai_api_bridge.py"
  local py_bin = resolve_python_bin()
  core.add_thread(function()
    local proc = process.start(
      { py_bin, bridge, "--record-turn", "--turn-file", turn_file },
      { stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD }
    )
    if proc then
      while proc:running() do coroutine.yield(0.05) end
    end
    pcall(os.remove, turn_file)
    if self.show_history_tree then
      self._history_stale = false
      self:fetch_history()
    end
  end)
end

function AGView:update()
  AGView.super.update(self)
  if self.visible and self.size.x > 10 and not _ai_tools_detected then
    ensure_ai_tools_detected()
  end
  self.tick = (self.tick + 1) % 120

  local now_u = system.get_time()
  local dt_u = self._last_update_t and (now_u - self._last_update_t) or 0.016
  self._last_update_t = now_u

  if self._pending_reparse_at and now_u >= self._pending_reparse_at then
    self._pending_reparse_at = nil
    core.redraw = true
  end

  if self._drag_resize_deadline and now_u >= self._drag_resize_deadline then
    self._drag_resize_deadline = nil
    core.redraw = true
  end

  -- Size animation (wall-clock easeOutCubic slide open and slide close)
  local dest = self.visible and self.target_size or 0
  if self._anim_target ~= dest then
    local dist = math.abs(dest - self.size.x)
    if dist > 0.5 then
      local ref_w = math.max(1, self.target_size or 1)
      local dur = math.max(0.09, math.min(0.16, 0.16 * (dist / ref_w)))
      self._toggle_anim = {
        from = self.size.x,
        dest = dest,
        start_time = now_u - (1 / math.max(30, config.fps or 60)),
        duration = dur,
      }
      self._anim_target = dest
      core.redraw = true
    else
      self.size.x = dest
      self._toggle_anim = nil
      self._anim_target = dest
    end
  end

  if self._toggle_anim then
    local anim = self._toggle_anim
    local t = (now_u - anim.start_time) / math.max(0.001, anim.duration)
    if t >= 1 then
      self.size.x = anim.dest
      self._toggle_anim = nil
    else
      local inv = 1 - t
      local ease = 1 - (inv * inv * inv)
      self.size.x = anim.from + (anim.dest - anim.from) * ease
    end
    core.redraw = true
  elseif math.abs(self.size.x - dest) > 0.5 then
    self.size.x = dest
    core.redraw = true
  else
    self.size.x = dest
  end

  if not self.visible and self._closing_after_slide and self.size.x <= 1 then
    if self.voice_active then pcall(function() self:stop_voice(true) end) end
    if self.tts_speaking or self._tts_synthesizing then pcall(function() self:stop_tts() end) end
    local cnode = core.root_view.root_node:get_node_for_view(self)
    self._closing_after_slide = nil
    if cnode then
      for i = #cnode.views, 1, -1 do
        cnode:close_view(core.root_view.root_node, cnode.views[i])
      end
    end
    rawset(_G, "_ag_sidebar_node", nil)
    return
  end

  -- Smooth dt-independent scroll interpolation across chat and all modals
  local animating_scroll = false
  local function step_scroll(cur_val, target_val, max_v)
    if target_val == nil then return cur_val or 0, nil end
    local clamped = math.max(0, math.min(max_v or math.huge, target_val))
    local next_v, moved = ui_s.lerp(cur_val or 0, clamped, dt_u, 20)
    if moved then animating_scroll = true end
    return next_v, moved and clamped or nil
  end
  local st_cur = self:state()
  if st_cur then
    local ns, tc = step_scroll(st_cur.scroll_y, st_cur.target_scroll_y, st_cur.max_scroll)
    st_cur.scroll_y = ns
    st_cur.target_scroll_y = tc
  end
  for _, pair in ipairs({
    { "preview_scroll_y", "preview_target_scroll_y", "preview_max_scroll" },
    { "market_scroll_y",  "market_target_scroll_y",  "market_max_scroll"  },
    { "api_scroll_y",     "api_target_scroll_y",     "api_max_scroll"     },
    { "usage_scroll_y",   "usage_target_scroll_y",   "usage_max_scroll"   },
    { "history_scroll_y", "history_target_scroll_y", "history_max_scroll" },
    { "model_scroll_y",   "model_target_scroll_y",   "model_max_scroll"   },
  }) do
    if self[pair[2]] ~= nil then
      local nv, tc = step_scroll(self[pair[1]], self[pair[2]], self[pair[3]])
      self[pair[1]] = nv
      self[pair[2]] = tc
    end
  end
  if animating_scroll then
    core.redraw = true
  end

  -- Smooth wall-clock redraws: 60fps when stall/cold-start loader is visible, ~30fps while running/voice
  local has_stall_ui = (self:_get_stall_info(now_u) ~= nil)
  if has_stall_ui then
    core.redraw = true
  elseif st_cur and st_cur.status == "running" then
    if not self._last_run_pulse or (now_u - self._last_run_pulse) >= 0.033 then
      self._last_run_pulse = now_u
      core.redraw = true
    end
  end

  if self.voice_active or self.tts_speaking or self._tts_synthesizing then
    if not self._last_voice_redraw or (now_u - self._last_voice_redraw) >= 0.033 then
      self._last_voice_redraw = now_u
      core.redraw = true
    end
  elseif (self._drop_flash_until and now_u <= self._drop_flash_until + 0.05) or self:_active_drag_info() then
    core.redraw = true
  end

  self:_poll_background_tasks()
end

function AGView:has_active_background_work()
  if self.model_proc then return true end
  for _, tab in ipairs(self.chats or {}) do
    if tab.process ~= nil or tab.status == "running" or tab.pending_completion_check then
      return true
    end
    local ai_len = tab._ai_buf and #tab._ai_buf or 0
    if tab._ai_displayed_chars and tab._ai_displayed_chars < ai_len then
      return true
    end
    if not tab.stopped_by_user and tab.message_queue and #tab.message_queue > 0 then
      return true
    end
  end
  return false
end

function AGView:_ensure_bg_poller()
  if self._bg_poller_started then return end
  self._bg_poller_started = true

  core._notif_bg_monitors = core._notif_bg_monitors or {}
  local monitor_fn = function() return self:has_active_background_work() end
  if core.notifications and core.notifications.register_bg_monitor then
    core.notifications.register_bg_monitor(monitor_fn)
  else
    table.insert(core._notif_bg_monitors, monitor_fn)
  end

  core.add_thread(function()
    while true do
      local busy = self:has_active_background_work()
      if busy then
        local ok, err = pcall(self._poll_background_tasks, self)
        if not ok and core.log_quiet then
          core.log_quiet("[Aether] BG poll error: %s", tostring(err))
        end
        coroutine.yield(0.05)
      else
        coroutine.yield(0.30)
      end
    end
  end)

  -- Interview live-coding watcher: strictly sandbox-only (0.6s sync).
  -- NEVER read unrelated open workspace files like class_work/f1.cpp during interviews!
  core.add_thread(function()
    while true do
      coroutine.yield(self.interview_active and 0.6 or 1.2)
      if self.interview_active then
        local ok, err = pcall(function()
          local sdoc = self._interview_sandbox_doc
          if not (sdoc and sdoc.lines) then return end
          local fname = sdoc.filename or self._interview_editor_file or "solution"
          local ftext = table.concat(sdoc.lines)
          if not fname or not ftext then return end
          -- Hash length + head + tail so edits anywhere (including bottom of file) sync immediately
          local head = ftext:sub(1, 64):gsub("%s+", " ")
          local tail = (#ftext > 64) and ftext:sub(-64):gsub("%s+", " ") or ""
          local hash = tostring(#ftext) .. ":" .. head .. ":" .. tail
          if self._interview_editor_hash ~= hash then
            self._interview_editor_hash = hash
            self._interview_editor_file = fname
            -- Store recent snapshot (cap to last 4000 chars)
            self._interview_editor_snap = #ftext > 4000 and ftext:sub(-4000) or ftext
            self._interview_editor_changed_at = system.get_time()
          end
          self._interview_sandbox_synced_at = system.get_time()
        end)
        if not ok and core.log_quiet then
          core.log_quiet("[Interview] Editor watcher error: %s", tostring(err))
        end
      end
    end
  end)
end

local function _is_non_chat_cloud_model(name)
  if type(name) ~= "string" or name == "" then return false end
  local low = name:lower()
  if not low:match("^gemini[/\\]") then return false end
  return low:find("-tts", 1, true) ~= nil
    or low:find("tts-preview", 1, true) ~= nil
    or low:find("embed", 1, true) ~= nil
    or low:match("%-image$") ~= nil
    or low:find("-image-", 1, true) ~= nil
    or low:find("nano-banana", 1, true) ~= nil
    or low:find("imagen", 1, true) ~= nil
    or low:find("lyria", 1, true) ~= nil
    or low:find("transcribe", 1, true) ~= nil
    or low:find("gemini-omni", 1, true) ~= nil
    or low:find("robotics", 1, true) ~= nil
    or low:find("computer-use", 1, true) ~= nil
    or low == "gemini/aqa"
    or low == "gemini/bisection"
end

-- Runs regardless of whether AGView is open, closed (close_view), or replaced by another sidebar panel
function AGView:_poll_background_tasks()
  local cur_frame = core.frame_start
  if cur_frame ~= nil then
    if self._last_bg_poll_frame == cur_frame then return end
    self._last_bg_poll_frame = cur_frame
  end

  -- ── Drain model-fetch process (via PTY bridge) ───────────────────────
  if self.model_proc then
    local buf_tbl = {}
    while true do
      local chunk = self.model_proc:read_stdout(4096)
      if not chunk or #chunk == 0 then break end
      table.insert(buf_tbl, chunk)
    end
    while true do
      local chunk = self.model_proc:read_stderr(4096)
      if not chunk or #chunk == 0 then break end
      -- stderr is usually noise, skip
    end
    if #buf_tbl > 0 then
      self._model_raw = (self._model_raw or "") .. table.concat(buf_tbl)
    end

    local m_elapsed = os.time() - (self.model_started_at or os.time())
    local rc = self.model_proc:returncode()
    if rc ~= nil then
      local fetch_tool_id = self._model_raw_tool or config.ai_sidebar.active_tool or "agy"
      local tool   = AI_TOOLS.get(fetch_tool_id)
      local parser = (tool and tool.parse_models) or parse_pty_model_list
      local parsed = parser(self._model_raw or "")
      if parsed.missing_key then
        self.model_list = {}
        self.model_fetching = false
        self.model_proc = nil
        self:_prompt_for_api_key(parsed.missing_key)
      elseif #parsed > 0 then
        if fetch_tool_id == "cloud_api" then
          local clean_parsed = {}
          for _, m in ipairs(parsed) do
            if not _is_non_chat_cloud_model(m.name) then
              table.insert(clean_parsed, m)
            end
          end
          if #clean_parsed > 0 then parsed = clean_parsed end
        end
        -- Merge: preserve existing limited flags if new fetch has more models
        local old = self.tool_model_lists[fetch_tool_id] or {}
        local old_map = {}
        for _, m in ipairs(old) do old_map[m.name] = m end
        for _, m in ipairs(parsed) do
          -- If new fetch shows NOT limited but old cache said limited, trust new data
          -- (quota may have reset). If new fetch says limited, always trust it.
          local prev = old_map[m.name]
          if prev and prev.limited and not m.limited then
            m.limited = false  -- quota reset
          end
        end
        self.tool_model_lists[fetch_tool_id] = parsed
        if fetch_tool_id == (config.ai_sidebar.active_tool or "agy") then
          self:_sync_model_list()
          if self.show_usage_view and fetch_tool_id == "agy" then
            self:_build_agy_usage_text()
          end
        end
        self.auth_status = "logged_in"
        local tc = self:_tool_cfg(fetch_tool_id)
        if not tc.selected_model or (fetch_tool_id == "cloud_api" and _is_non_chat_cloud_model(tc.selected_model)) then
          local pick = parsed[1].name
          if fetch_tool_id == "cloud_api" then
            local nv_fallback = nil
            for _, m in ipairs(parsed) do
              if m.name == "nvidia/nvidia/nemotron-3.5-lightning-30b-a3b" then pick = m.name; tc.active_provider = "nvidia"; break end
              if not nv_fallback and m.name:match("^nvidia[/\\]") then nv_fallback = m.name end
            end
            if not tc.active_provider and nv_fallback then
              pick = nv_fallback
              tc.active_provider = "nvidia"
            end
          end
          tc.selected_model = pick
          if fetch_tool_id == "agy" then
            config.antigravity.selected_model = pick
          end
        end
        -- Persist to disk cache
        self:_persist_model_cache(fetch_tool_id)
      else
        if fetch_tool_id == "agy" then
          self:_load_models_from_settings()
        else
          local hm = tool and tool.hardcoded_models or {}
          self.tool_model_lists[fetch_tool_id] = #hm > 0 and hm or { { name = "Default", limited = false } }
          if fetch_tool_id == (config.ai_sidebar.active_tool or "agy") then
            self.model_list = self.tool_model_lists[fetch_tool_id]
          end
        end
      end
      self._model_raw      = ""
      self._model_raw_tool = nil
      self.model_proc      = nil
      core.redraw = true
    elseif m_elapsed > 45 then
      local fid = self._model_raw_tool or config.ai_sidebar.active_tool or "agy"
      pcall(function() graceful_kill(self.model_proc) end)
      self.model_proc      = nil
      self._model_raw      = ""
      self._model_raw_tool = nil
      -- Don't wipe good cached data on timeout
      if not (self.tool_model_lists[fid] and #self.tool_model_lists[fid] > 0) then
        self:_load_models_from_settings()
      end
      core.redraw = true
    end
  end

  -- ── Drain chat processes (ALL TABS) ───────────────────────────
  for i, tab in ipairs(self.chats) do
    local is_active_process = tab.process ~= nil
    local ai_len = tab._ai_buf and #tab._ai_buf or 0
    local is_typing = tab._ai_displayed_chars and (tab._ai_displayed_chars < ai_len)

    if is_active_process or is_typing or tab.pending_completion_check then
      local dirty = false

      -- Read stdout and stderr if process is alive (bounded chunks per frame to avoid main-thread stalls)
      if is_active_process then
        local max_chunks = 8
        local chunks_read = 0
        local out_parts = {}
        while chunks_read < max_chunks do
          local out = tab.process:read_stdout(65536)
          if not out or #out == 0 then break end
          chunks_read = chunks_read + 1
          out = sanitize_ai_output(out, tab)
          if (not tab._ai_buf or not tab._ai_buf:match("%S")) and #out_parts == 0 then
            out = out:gsub("^%s+", "")
          end
          if #out > 0 then
            out_parts[#out_parts + 1] = out
          end
        end
        if #out_parts > 0 then
          tab._last_chunk_at = system.get_time()
          append_clean_ai_chunk(tab, table.concat(out_parts))
          -- Keep voice replies on a SINGLE Edge TTS WebSocket when _subtitle_hold is active:
          -- Microsoft Edge TTS throttles concurrent WebSockets (1.68s solo vs 8-12s concurrent!).
          -- Text stays hidden until playback begins, then reveals smoothly at 40fps with zero gaps.
          local is_active_tts_tab = (self.interview_active and tab == self.interview_tab) or (not self.interview_active and tab == self:state())
          if is_active_tts_tab and not tab._subtitle_hold and not tab.stopped_by_user and not tab._tts_final_spoken and (tab._voice_turn or (config.ai_sidebar and config.ai_sidebar.voice_tts)) then
            local full_buf = tab._ai_buf or ""
            local is_err_buf = full_buf:find("^###%s*[⚠⛔⏱⏳🔑📏🌐🛠️]") or full_buf:find("^MISSING_API_KEY:") or full_buf:find("^%[TIMEOUT%]") or full_buf:find("%*%*[Aa]gent [Ee]xecution [Ss]topped:")
            local _, fence_cnt = full_buf:gsub("```", "")
            local _, tb_open = full_buf:gsub("%[TUTOR_BOARD", "")
            local _, tb_close = full_buf:gsub("%[/TUTOR_BOARD%]", "")
            local in_unclosed_tag = (full_buf:find("%[LITEXL:[^%]]*$") ~= nil) or (tb_open > tb_close) or (full_buf:find("<details[^>]*>[^<]*$") ~= nil)
            if not is_err_buf and (fence_cnt % 2 == 0) and not in_unclosed_tag then
              local spos = tab._tts_streamed_pos or 0
              while spos < #full_buf do
                local rem = full_buf:sub(spos + 1)
                local seq = tab._tts_stream_seq or 0
                local cut = nil
                local min_len = (seq == 0) and 18 or 40
                -- Prefer sentence boundaries (. ! ? followed by space/newline) or newline
                local p_s, p_e = rem:find("[%.!?]%s+")
                if p_s and p_s >= min_len then
                  cut = p_e
                else
                  local nl = rem:find("\n+")
                  if nl and nl >= min_len then
                    cut = nl
                  elseif seq == 0 and #rem >= 60 then
                    -- Fast clause break for opening phrase so first audio plays ASAP
                    local c_s, c_e = rem:find("[,;:]%s+", 28)
                    if c_s and c_s <= 110 then
                      cut = c_e
                    end
                  end
                end
                if not cut then break end
                local seg = rem:sub(1, cut)
                spos = spos + cut
                tab._tts_streamed_pos = spos
                if seg:match("%S") and not seg:match("^%*%(") then
                  tab._tts_stream_seq = seq + 1
                  self:speak_tts(seg, "stream", { seq = seq, done = false, turn = tab._tts_turn_id, tab = tab })
                end
              end
            end
          end
          core.redraw = true
        end
        local err_parts = {}
        for _ = 1, 4 do
          local out = tab.process:read_stderr(65536)
          if not out or #out == 0 then break end
          err_parts[#err_parts + 1] = out
        end
        if #err_parts > 0 then
          tab._err_buf = (tab._err_buf or "") .. table.concat(err_parts)
        end

        local rc = tab.process:returncode()
        if rc ~= nil then
          -- Final drain
          while true do
            local out = tab.process:read_stdout(65536)
            if not out or #out == 0 then break end
            out = sanitize_ai_output(out, tab)
            if not tab._ai_buf or not tab._ai_buf:match("%S") then
              out = out:gsub("^%s+", "")
            end
            if #out > 0 then
              append_clean_ai_chunk(tab, out)
            end
          end
          if tab._status_partial and tab._status_partial ~= "" then
            if not tab._status_partial:match("^%[STATUS:") then
              append_clean_ai_chunk(tab, tab._status_partial)
            end
            tab._status_partial = nil
          end
          while true do
            local out = tab.process:read_stderr(65536)
            if not out or #out == 0 then break end
            tab._err_buf = (tab._err_buf or "") .. out
          end
          local function detect_ai_task_failure(exit_rc, ai_txt, err_txt)
            local a = tostring(ai_txt or "")
            local e = tostring(err_txt or "")
            local alow = a:lower()
            local elow = e:lower()
            local failed = (exit_rc ~= nil and exit_rc ~= 0)
            local title = nil
            local msg = nil

            if a:find("### ⛔", 1, true) or a:find("### ⚠️", 1, true) or a:find("### ⏳", 1, true)
               or a:find("### ⏱️", 1, true) or a:find("### 🔑", 1, true) or a:find("### 📏", 1, true)
               or a:find("### 🌐", 1, true) or a:find("### 🛠️", 1, true)
               or alow:find("**agent execution stopped:**", 1, true)
               or a:find("^%s*MISSING_API_KEY:")
               or a:find("%[TIMEOUT%]") then
              failed = true
            end
            if elow:find("[bridge_err]", 1, true) or elow:find("[429_capacity]", 1, true) or elow:find("[stream_stall]", 1, true) then
              failed = true
            end
            if a:find("Team Swarm:", 1, true) or a:find("team agents in parallel", 1, true) then
              local worker_errs = 0
              for _ in a:gmatch("%*%*[^%*]+:%*%*%s*Error %(") do worker_errs = worker_errs + 1 end
              if worker_errs > 0 and not a:find("Final Report", 1, true) then
                failed = true
              end
            end

            if failed then
              local heading = a:match("###%s+([^\r\n]+)")
              if heading and heading:match("%S") then
                heading = heading:gsub("^[^%w%(]+", ""):match("^%s*(.-)%s*$")
                title = "AI Task Failed — " .. heading:sub(1, 52)
              elseif exit_rc ~= nil and exit_rc ~= 0 then
                title = string.format("AI Task Failed (Code %s)", tostring(exit_rc))
              else
                title = "AI Task Failed"
              end

              if elow:find("speechconfig", 1, true) or alow:find("speechconfig", 1, true) then
                msg = "Invalid Gemini model config (speechConfig). Switched/switch to a Gemini chat model."
              elseif elow:find("429", 1, true) or alow:find("at capacity", 1, true) or alow:find("rate limit", 1, true) then
                msg = "Model is rate-limited or at capacity (429). Retry or switch model."
              elseif elow:find("401", 1, true) or elow:find("403", 1, true) or alow:find("authentication", 1, true) then
                msg = "Authentication / API key error. Check /api key configuration."
              elseif e:match("%S") then
                local first_line = e:match("%]%s*([^\r\n]+)") or e:match("([^\r\n]+)") or ""
                msg = first_line:gsub("^%s+", ""):sub(1, 140)
              elseif a:match("%S") then
                local clean_a = a:gsub("```[%s%S]-```", ""):gsub("#+%s*[^\r\n]+\n?", ""):gsub("[%*`]", ""):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
                msg = (#clean_a > 0) and clean_a:sub(1, 140) or "Check AI Sidebar for error details."
              else
                msg = "Check AI Sidebar for error details."
              end
            end
            return failed, title, msg
          end

          local task_failed, fail_title, fail_msg = detect_ai_task_failure(rc, tab._ai_buf, tab._err_buf)

          tab.process = nil
          tab.status = task_failed and "error" or "idle"
          tab.progress_status = nil
          if not task_failed then
            tab.pending_completion_check = true
          else
            tab.autopilot_turns = 0
          end
          
          -- Automatically refresh the Chat Memory Tree if it's currently open
          if self.show_history_tree then
              self:fetch_history()
          end
          local raw_ai_buf_before_strip = tab._ai_buf
          local coding_action, coding_ext, coding_lc = nil, nil, nil
          local tutor_ext, tutor_body = nil, nil
          local is_iv_tab = (self.interview_active == true and tab == self.interview_tab)
          if tab._ai_buf then
            -- Parse & strip explicit AI-decided coding round directives + Teacher Visual Board before display/TTS
            if is_iv_tab and ag_interview_room then
              if ag_interview_room.parse_coding_directive then
                coding_action, coding_ext, coding_lc = ag_interview_room.parse_coding_directive(tab._ai_buf)
              end
              if ag_interview_room.strip_coding_directives then
                tab._ai_buf = ag_interview_room.strip_coding_directives(tab._ai_buf)
              end
              if self.interview_config.no_resume and self.interview_config.teacher_mode then
                if ag_interview_room.extract_tutor_board then
                  tutor_ext, tutor_body = ag_interview_room.extract_tutor_board(tab._ai_buf)
                end
                if ag_interview_room.strip_tutor_board then
                  tab._ai_buf = ag_interview_room.strip_tutor_board(tab._ai_buf)
                end
              end
            end
            -- Execute any in-band Lite XL action tags emitted by the AI (disabled during interviews & Stop Editor Auto)
            if is_iv_tab or (config.ai_sidebar and config.ai_sidebar.no_editor_auto) then
              tab._ai_buf = tab._ai_buf:gsub("%[LITEXL:([%s%S]-)%]", "")
              if tab._ai_buf:find("%[LITEXL:") then
                tab._ai_buf = tab._ai_buf:gsub("%[LITEXL:([^\r\n]+)", "")
              end
            else
              if not core.agent_meta_tools then
                pcall(require, "plugins.agent_meta_tools")
              end
              if core.agent_meta_tools and core.agent_meta_tools.execute then
                local ok_json, json = pcall(require, "plugins.lsp.json")
                if ok_json and json and json.decode then
                  local function parse_and_exec(tag_body)
                    if not tag_body or tag_body == "" then return "" end
                    -- Strip any stray bracket or trailing whitespace
                    tag_body = tag_body:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%]%s*$", "")

                    -- Case 1: Pure JSON object [LITEXL:{"subsystem":"...","action":"..."}]
                    if tag_body:match("^%s*{") then
                      local parse_ok, act = pcall(json.decode, tag_body)
                      if not parse_ok and not tag_body:match("}%s*$") then
                        parse_ok, act = pcall(json.decode, tag_body .. "}")
                      end
                      if parse_ok and act and act.subsystem and act.action then
                        local exec_ok, res = core.agent_meta_tools.execute(act.subsystem, act.action, act.params or {})
                        local badge_icon = exec_ok and "⚡" or "⚠️"
                        return string.format("\n\n> %s **Lite XL Action**: `%s:%s` → *%s*\n\n", badge_icon, act.subsystem, act.action, tostring(res))
                      end
                    else
                      -- Case 2: Colon delimited [LITEXL:subsystem:action:params_json] or [LITEXL:subsystem:action]
                      local sub, act, raw_p = tag_body:match("^([%w_%-]+):([%w_%-]+):?([%s%S]*)$")
                      if sub and act then
                        local params = {}
                        if raw_p and raw_p:match("%S") then
                          raw_p = raw_p:gsub("%]%s*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
                          local p_ok, parsed = pcall(json.decode, raw_p)
                          if not p_ok and raw_p:match("^%s*{") and not raw_p:match("}%s*$") then
                            p_ok, parsed = pcall(json.decode, raw_p .. "}")
                          end
                          if p_ok and type(parsed) == "table" then
                            params = parsed
                          else
                            -- Robust parameter extraction if JSON decode failed or format is loose
                            local clean_p = raw_p:gsub('^%s*["\'%{]*', ''):gsub('["\'%}]*%s*$', '')
                            local q_val = raw_p:match('["\']?query["\']?%s*:%s*["\']([^"\']+)["\']') or
                                          raw_p:match('["\']?query["\']?%s*:%s*([^%s,"\'%}]+)') or
                                          raw_p:match('["\']?path["\']?%s*:%s*["\']([^"\']+)["\']') or
                                          raw_p:match('["\']?title["\']?%s*:%s*["\']([^"\']+)["\']') or
                                          raw_p:match('["\']?slug["\']?%s*:%s*["\']([^"\']+)["\']')
                            if q_val then clean_p = q_val end
                            params = {
                              query = clean_p, title = clean_p, song = clean_p, slug = clean_p,
                              path = clean_p, file = clean_p, filename = clean_p, target = clean_p,
                              slide = clean_p, page = clean_p
                            }
                            -- Also extract any additional key-value pairs
                            for k, v in raw_p:gmatch('["\']?([%w_%-]+)["\']?%s*:%s*["\']([^"\']+)["\']') do
                              params[k] = v
                            end
                          end
                        end
                        local exec_ok, res = core.agent_meta_tools.execute(sub, act, params)
                        local badge_icon = exec_ok and "⚡" or "⚠️"
                        return string.format("\n\n> %s **Lite XL Action**: `%s:%s` → *%s*\n\n", badge_icon, sub, act, tostring(res))
                      end
                    end
                    return ""
                  end

                  -- Match closed tags [LITEXL:...:...] including multiline JSON
                  tab._ai_buf = tab._ai_buf:gsub("%[LITEXL:([%s%S]-)%]", parse_and_exec)
                  -- Match unclosed tags at the end of buffer [LITEXL:...
                  if tab._ai_buf:find("%[LITEXL:") then
                    tab._ai_buf = tab._ai_buf:gsub("%[LITEXL:([^\r\n]+)", parse_and_exec)
                  end
                end
              end
            end
            -- Clean empty markdown fences surrounding action badges
            tab._ai_buf = tab._ai_buf:gsub("```%a*\r?\n%s*(\n?>%s+[⚡⚠️]%s+%*%*Lite XL Action%*%*:[^\r\n]+)\r?\n%s*```", "%1")
            tab._ai_buf = tab._ai_buf:gsub("```%a*\r?\n%s*```", "")
            tab._ai_buf = tab._ai_buf:gsub("[\r\n]*%-%-%- Finished %-%-%-[\r\n]*", "")
            tab._ai_buf = tab._ai_buf:gsub("\r?\n%s*%]%s*\r?\n", "\n")
            tab._ai_buf = tab._ai_buf:gsub("^%s*%]%s*\r?\n", "")
            tab._ai_buf = tab._ai_buf:gsub("^%s+", ""):gsub("%s+$", "")
          end
          if not tab._ai_buf or tab._ai_buf:match("^%s*$") then
            local elapsed = os.time() - (tab._chat_started_at or os.time())
            local cur_tool = config.ai_sidebar and config.ai_sidebar.active_tool or "agy"
            local hint
            if tab._err_buf and tab._err_buf:match("%S") then
              local raw_err = tab._err_buf:match("^%s*(.-)%s*$") or tab._err_buf
              local low_err = raw_err:lower()
              if low_err:find("no streaming chunk", 1, true) or low_err:find("stream_chunk_timeout", 1, true) or low_err:find("stream_stall", 1, true) then
                local wait_s = raw_err:match("for%s+([0-9%.]+s)") or "120s"
                local chunks_n = raw_err:match("chunks_received=([0-9]+)")
                hint = string.format(
                  "### ⏱️ Streaming Response Timed Out\n\nThe model stopped producing streaming chunks after **%s**%s.\n\n**Recommended Solutions:**\n• Retry the request or break it into smaller steps.\n• Switch to a faster model from the sidebar header dropdown.\n\n**Diagnostic Details:**\n```\n%s\n```",
                  wait_s, chunks_n and (" (`" .. chunks_n .. "` chunks arrived)") or "", raw_err:sub(1, 600))
              elseif low_err:find("429", 1, true) or low_err:find("model_concurrency_rate_limit_exceeded", 1, true) or low_err:find("at capacity", 1, true) or low_err:find("rate_limit", 1, true) then
                local cap_model = raw_err:match("[Mm]odel%s+'([^']+)'") or raw_err:match('model=([^,%s%)]+)')
                local title_m = (low_err:find("at capacity", 1, true) or low_err:find("concurrency", 1, true))
                  and "⏳ Model At Capacity (429 Concurrency Limit)"
                  or "⏳ Rate Limit / Quota Exceeded (429)"
                hint = string.format(
                  "### %s\n\n%s\n\n**Recommended Solutions:**\n• Switch to another active model or provider from the header dropdown.\n• Retry again after 15–60 seconds.\n\n**Diagnostic Details:**\n```\n%s\n```",
                  title_m,
                  cap_model and ("**`" .. cap_model .. "`** is currently busy/rate-limited.") or "The upstream model is temporarily rate-limited or at capacity.",
                  raw_err:sub(1, 600))
              else
                hint = string.format("### ⚠️ Process Terminated (Code %s)\n\n```\n%s\n```", tostring(rc), raw_err)
              end
            elseif rc == 0 then
              hint = "*(The model completed the request without generating text.)*"
            elseif cur_tool == "agy" then
              local home = os.getenv("USERPROFILE") or os.getenv("HOME") or ""
              local sep = PLATFORM == "Windows" and "\\" or "/"
              local has_state = system.get_file_info(home .. sep .. ".gemini" .. sep .. "antigravity-cli" .. sep .. "jetski_state.pbtxt")
              if has_state then
                hint = string.format("### ⚠️ Aether CLI Process Exited (Code %s)\n\nThe process finished without generating text output. Verify your prompt or run a quick test in a terminal:\n```\nagy -p \"hello\"\n```", tostring(rc))
              else
                hint = "### ⚠️ Authentication Required\n\nAether CLI is not authenticated. Please run `agy` in your terminal to complete onboarding."
              end
            else
              local tdef = AI_TOOLS and AI_TOOLS.get(cur_tool)
              local tname = (tdef and tdef.name) or cur_tool
              local bin_cmd = (tdef and tdef.bins and tdef.bins[1]) or cur_tool
              hint = string.format(
                "### ⚠️ %s Exited Unexpectedly (Code %s)\n\n" ..
                "The process closed without producing output (after %.0fs).\n\n" ..
                "**Recommended Solutions:**\n" ..
                "• Verify `%s` is installed and in your system PATH.\n" ..
                "• Run `%s --help` in a terminal to check configuration.\n" ..
                "• Check your API key and network connection.",
                tname, tostring(rc), elapsed, bin_cmd, bin_cmd)
            end
            tab._ai_buf = hint
          end
          dirty = true
          core.redraw = true
          self._history_stale = true

          -- Always run interview directives & transcript update even when TTS is muted or reply is tag-only
          if is_iv_tab and not task_failed and not tab.stopped_by_user then
            local rec_txt = tab._ai_buf or ""
            if self.interview_responses and #self.interview_responses > 0 and rec_txt:match("%S") and not rec_txt:match("^%*%(") then
              local last = self.interview_responses[#self.interview_responses]
              if last and (not last.a or last.a == "") then
                last.a = #rec_txt > 400 and rec_txt:sub(1, 400) .. "..." or rec_txt
              end
            end
            if self._interview_room and coding_action then
              if coding_action == "start" and (not self._interview_room.minimized or coding_lc) then
                pcall(function() self._interview_room:enter_coding_mode(coding_ext, coding_lc) end)
              elseif coding_action == "end" and self._interview_room.minimized then
                pcall(function() self._interview_room:exit_coding_mode() end)
              end
            end
            if self._interview_room and tutor_body and self._interview_room.show_tutor_board then
              pcall(function() self._interview_room:show_tutor_board(tutor_ext, tutor_body) end)
            end
          end

          if not task_failed and not tab.stopped_by_user and not tab._tts_final_spoken and (tab._voice_turn or (config.ai_sidebar and config.ai_sidebar.voice_tts)) then
            local spoken_txt = tab._ai_buf
            local streamed_seq = tab._tts_stream_seq or 0
            if streamed_seq > 0 then
              tab._tts_final_spoken = true
              if tab._subtitle_hold then
                tab._subtitle_done_at = system.get_time()
              end
              local tail = (raw_ai_buf_before_strip or spoken_txt or ""):sub((tab._tts_streamed_pos or 0) + 1)
              self:speak_tts(tail, "stream", { seq = streamed_seq, done = true, turn = tab._tts_turn_id, tab = tab })
            elseif spoken_txt and spoken_txt:match("%S") and not spoken_txt:match("^%*%(") then
              tab._tts_final_spoken = true
              if tab._subtitle_hold then
                tab._subtitle_done_at = system.get_time()
              end
              self:speak_tts(spoken_txt, "final", { turn = tab._tts_turn_id, tab = tab })
            end
            if tab._tts_final_spoken then
              -- Resume TTS if paused during interview (candidate finished speaking)
              if is_iv_tab and self.tts_paused then
                core.add_thread(function()
                  coroutine.yield(0.5)
                  self:resume_tts()
                end)
              end
            elseif tab._subtitle_hold then
              tab._subtitle_hold = nil
              tab._subtitle_state = nil
              if self._subtitle_tab == tab then self._subtitle_tab = nil end
            end
          elseif task_failed and (tab._tts_stream_seq or 0) > 0 then
            self:stop_tts()
            if tab._subtitle_hold then
              tab._subtitle_hold = nil
              tab._subtitle_state = nil
              if self._subtitle_tab == tab then self._subtitle_tab = nil end
            end
          elseif tab._subtitle_hold then
            -- Task failed or user stopped: release hold immediately so text/error is visible
            tab._subtitle_hold = nil
            tab._subtitle_state = nil
            if self._subtitle_tab == tab then self._subtitle_tab = nil end
          end

          -- Finalize AI Edit Checkpoint / Isolated Worktree Diff & trigger Notification
          local task_elapsed = system.get_time() - (tab._chat_start_time or system.get_time())
          local undo_tid = tab._undo_turn_id
          local active_wt = tab._active_worktree
          local undo_sess = tab._undo_sess
          local undo_ws = tab._undo_project_root
          local undo_tool = tab._undo_tool_id
          local undo_prompt = tab._undo_prompt
          tab._undo_turn_id = nil
          tab._active_worktree = nil
          local sidebar_ref = self

          local function dispatch_ai_completion_notif(cp_res, wt_diff)
            if not core.notify_task_complete or tab.stopped_by_user then return end
            -- Re-evaluate against finalized buffer (e.g. hints synthesized above when buffer was empty)
            local eff_failed, eff_title, eff_msg = detect_ai_task_failure(rc, tab._ai_buf, tab._err_buf)
            eff_failed = task_failed or eff_failed
            eff_title = fail_title or eff_title
            eff_msg = fail_msg or eff_msg

            local ok_b2, ai_br2 = pcall(function() return core.ai_branch end)
            if wt_diff and (wt_diff.changed_count or 0) > 0 then
              local n = wt_diff.changed_count or 1
              core.notify_task_complete({
                title = eff_failed and (eff_title or string.format("AI Task Failed — Branch Has %d Edit(s)", n)) or string.format("AI Branch Ready (%s)", tostring(wt_diff.branch or "ai")),
                message = eff_failed and (eff_msg or string.format("%d file%s modified before failure.", n, n == 1 and "" or "s")) or string.format("%d file%s (+%d / -%d) ready to merge to %s.", n, n == 1 and "" or "s", wt_diff.total_added or 0, wt_diff.total_removed or 0, tostring(wt_diff.base_branch or "main")),
                kind = eff_failed and "error" or "success",
                is_failure = eff_failed,
                source = "Git Branch",
                category = "ai",
                elapsed = task_elapsed,
                force = true,
                action = (ok_b2 and ai_br2) and {
                  label = "Review & Merge",
                  callback = function() ai_br2.open_diff_modal(wt_diff, undo_ws) end,
                } or nil,
              })
              return
            end
            local has_edits = (cp_res and cp_res.checkpoint_id and (cp_res.changed_count or 0) > 0)
            local ok_u2, ai_undo_mod = pcall(function() return core.ai_undo end)
            if has_edits then
              local n = cp_res.changed_count or 1
              core.notify_task_complete({
                title = eff_failed and (eff_title or string.format("AI Task Failed (Code %s)", tostring(rc))) or "AI Coding Task Complete",
                message = eff_failed and ((eff_msg or "Failed") .. string.format(" · %d file%s edited", n, n == 1 and "" or "s")) or string.format("Modified %d file%s (+%d / -%d lines)", n, n == 1 and "" or "s", cp_res.total_added or 0, cp_res.total_removed or 0),
                kind = eff_failed and "error" or "success",
                is_failure = eff_failed,
                source = "AI",
                category = "ai",
                elapsed = task_elapsed,
                force = true,
                action = (ok_u2 and ai_undo_mod) and {
                  label = "Undo Edits",
                  callback = function() ai_undo_mod.undo_checkpoint(cp_res.checkpoint_id) end,
                } or nil,
              })
            else
              core.notify_task_complete({
                title = eff_failed and (eff_title or string.format("AI Task Failed (Code %s)", tostring(rc))) or "AI Task Complete",
                message = eff_failed and (eff_msg or "Check AI Sidebar for error details.") or "AI response is ready in sidebar.",
                kind = eff_failed and "error" or "success",
                is_failure = eff_failed,
                source = "AI",
                category = "ai",
                elapsed = task_elapsed,
                force = eff_failed,
                action = {
                  label = "Focus AI",
                  callback = function()
                    local attached = core.root_view and core.root_view.root_node and core.root_view.root_node:get_node_for_view(sidebar_ref)
                    if not sidebar_ref.visible or not attached then
                      command.perform("antigravity:toggle")
                    end
                    core.set_active_view(sidebar_ref)
                  end,
                },
              })
            end
          end

          local ok_b, ai_br = false, nil
          if config.plugins.ai_branch_isolation ~= false then
            ok_b, ai_br = pcall(function() return core.ai_branch or require("plugins.ai_branch_isolation") end)
          end
          local ok_u, ai_undo = false, nil
          if config.plugins.ai_undo ~= false then
            ok_u, ai_undo = pcall(function() return core.ai_undo or require("plugins.ai_undo") end)
          end
          if active_wt and ok_b and type(ai_br) == "table" and ai_br.diff then
            ai_br.diff(active_wt.worktree_id, undo_ws, function(wt_diff)
              if wt_diff and (wt_diff.changed_count or 0) > 0 then
                if undo_sess then
                  undo_sess.ai_worktree = wt_diff
                  core.redraw = true
                end
                dispatch_ai_completion_notif(nil, wt_diff)
              else
                ai_br.discard(active_wt.worktree_id, undo_ws)
                dispatch_ai_completion_notif(nil, nil)
              end
            end)
          elseif undo_tid and ok_u and type(ai_undo) == "table" and ai_undo.finalize_turn then
            ai_undo.finalize_turn(undo_tid, undo_ws, undo_tool, undo_prompt, function(cp_res)
              if cp_res and cp_res.checkpoint_id and (cp_res.changed_count or 0) > 0 and undo_sess then
                undo_sess.ai_checkpoint = cp_res
                core.redraw = true
              end
              dispatch_ai_completion_notif(cp_res, nil)
            end)
          else
            dispatch_ai_completion_notif(nil, nil)
          end

          -- Persist turn into Memory Tree for all CLI tools & interrupted cloud runs
          local last_sess = tab.sessions[#tab.sessions]
          local recorded_ai = (tab._ai_buf and tab._ai_buf ~= "") and tab._ai_buf or (last_sess and last_sess.role == "ai" and last_sess.text) or ""
          if (tab._active_tool_id and tab._active_tool_id ~= "cloud_api") or task_failed or tab.stopped_by_user then
            self:_record_tab_turn(tab, tab._last_user_prompt, recorded_ai)
          elseif self.show_history_tree then
            self._history_stale = false
            self:fetch_history()
          end

          -- Capture interviewer's actual response into transcript for multi-turn / team context
          if self.interview_active and self.interview_responses and #self.interview_responses > 0 and recorded_ai and #recorded_ai > 0 then
            local last_iv = self.interview_responses[#self.interview_responses]
            if last_iv and (not last_iv.a or last_iv.a == "") then
              last_iv.a = recorded_ai
            end
          end

          -- Advance on-demand /plan sequential runner (no-op when tab.plan is nil)
          if tab.plan then
            self:_on_plan_turn_finished(tab, recorded_ai, task_failed, tab.stopped_by_user)
          end
        end

        local elapsed = os.time() - (tab._chat_started_at or os.time())
        
        -- Soft warning at 45s
        if tab.process and elapsed > 45 and tab._ai_buf == "" and not tab.warned_slow then
          tab.warned_slow = true
          core.redraw = true
        end
        
        -- Hard kill at 315s (5m15s)
        if tab.process and elapsed > 315 and tab._ai_buf == "" then
          pcall(function() graceful_kill(tab.process) end)
          tab.process = nil
          tab.status  = "error"
          local cur_tool = config.ai_sidebar and config.ai_sidebar.active_tool or "agy"
          local tdef = AI_TOOLS and AI_TOOLS.get(cur_tool)
          local tname = (tdef and tdef.name) or "the AI tool"
          local fix_msg = string.format(
            "[TIMEOUT] %s took over 5 minutes with no response.\n\n" ..
            "Check that %s is installed and authenticated.\n" ..
            "Run it directly in a terminal to test:\n  %s --help",
            tname, tname,
            (tdef and tdef.bins and tdef.bins[1]) or cur_tool)
          
          tab._ai_buf = fix_msg
          dirty = true
          core.log("[Aether] CLI timed out — agy install may be required.")
          if core.notify_task_complete then
            core.notify_task_complete({
              title = "AI Task Timed Out",
              message = tname .. " timed out after 5 minutes.",
              kind = "error",
              source = "AI",
              category = "ai",
              elapsed = elapsed,
            })
          end
          core.redraw = true
        end
      end

      -- Interview subtitle hold: keep AI bubble hidden until audio playback starts
      -- (with a 15s safety timeout if TTS is offline/unreachable so text never disappears).
      if tab._subtitle_hold and tab._subtitle_done_at and not self.tts_speaking
        and (not tab._subtitle_state or not tab._subtitle_state.active)
        and (system.get_time() - tab._subtitle_done_at > 15) then
        tab._subtitle_hold = nil
        tab._subtitle_done_at = nil
        tab._subtitle_state = nil
        if self._subtitle_tab == tab then self._subtitle_tab = nil end
        dirty = true
      end

      -- Re-evaluate live process & typewriter state after reading/exit
      is_active_process = (tab.process ~= nil)
      ai_len = tab._ai_buf and #tab._ai_buf or 0
      is_typing = (not tab._subtitle_hold) and tab._ai_displayed_chars and (tab._ai_displayed_chars < ai_len)

      -- Typewriter effect logic (scales adaptively on large outputs so huge buffers don't peg CPU for seconds)
      if is_typing then
        local backlog = ai_len - tab._ai_displayed_chars
        local step = (backlog > 1200) and math.max(150, math.floor(backlog / 8)) or 150
        tab._ai_displayed_chars = math.min(ai_len, tab._ai_displayed_chars + step)
        dirty = true
      end
      
      -- Update text if dirty (rate-limit full block cache invalidation while streaming)
      if dirty and tab.sessions[#tab.sessions] and tab.sessions[#tab.sessions].role == "ai" then
        local last_s = tab.sessions[#tab.sessions]
        if tab._subtitle_hold then
          if not tab._subtitle_state or not tab._subtitle_state.active then
            last_s.text = ""
          end
        else
          last_s.text = utf8_safe_sub(tab._ai_buf, 1, tab._ai_displayed_chars or 0)
        end
        if tab._pending_gen_images and #tab._pending_gen_images > 0 then
          last_s.gen_images = last_s.gen_images or {}
          local seen_g = {}
          for _, ex in ipairs(last_s.gen_images) do if ex.id then seen_g[ex.id] = true end end
          for _, nc in ipairs(tab._pending_gen_images) do
            if nc.id and not seen_g[nc.id] then
              seen_g[nc.id] = true
              table.insert(last_s.gen_images, nc)
            end
          end
          tab._pending_gen_images = nil
          last_s._raw_content_h = nil
        end
        local now_b = system.get_time()
        local finished = (not tab._subtitle_hold) and (tab.process == nil) and ((tab._ai_displayed_chars or 0) >= (tab._ai_buf and #tab._ai_buf or 0))
        if finished or not last_s._last_blk_inv or (now_b - last_s._last_blk_inv) >= 0.066 then
          last_s._last_blk_inv = now_b
          last_s.blocks = nil -- invalidate cache
        end
        tab.sessions[#tab.sessions]._stream_done = finished
        tab.scroll_to_bottom = true
        core.redraw = true
      end

      -- Re-evaluate typing after advancing displayed_chars this frame
      is_typing = (not tab._subtitle_hold) and tab._ai_displayed_chars and (tab._ai_displayed_chars < ai_len)

      -- Check for queued follow-up message or autonomous task continuation
      if not is_active_process and not is_typing and tab.status == "idle" and tab.pending_completion_check then
        tab.pending_completion_check = nil

        if not tab.stopped_by_user and tab.message_queue and #tab.message_queue > 0 then
          local next_q = table.remove(tab.message_queue, 1)
          tab.autopilot_turns = 0
          self:_submit_on_tab(tab, next_q.text, false, next_q.attached_items, next_q.hidden, next_q.voice_turn)
          core.redraw = true
        elseif not tab.stopped_by_user and not (tab._err_buf and (tab._err_buf:find("429") or tab._err_buf:find("quota") or tab._err_buf:find("rate_limit") or tab._err_buf:find("stream_stall") or tab._err_buf:find("No streaming chunk") or tab._err_buf:find("at capacity"))) and not ((tab._ai_buf or ""):find("### ⏱️ Streaming Response Timed Out", 1, true) or (tab._ai_buf or ""):find("### ⏳ ", 1, true)) then
          local full_text = (tab._ai_buf or ""):lower()
          local continuation_triggers = {
            "let me start by", "i'll analyze", "i will analyze", "next steps:",
            "now i will", "i will fix", "i'll fix", "let me examine", "next, i will",
            "i'll continue", "let's examine", "let's check", "i will now check",
            "i need to examine", "i need to check", "analyzing the", "next step is to",
            "let me read", "i will now examine", "continue working"
          }
          local completion_triggers = {
            "task complete", "all tasks completed", "successfully resolved",
            "all done", "audit complete", "fixes applied and verified",
            "all bugs fixed", "all issues resolved"
          }
          local has_continuation = false
          for _, trig in ipairs(continuation_triggers) do
            if full_text:find(trig, 1, true) then
              has_continuation = true
              break
            end
          end
          local is_completed = false
          for _, trig in ipairs(completion_triggers) do
            if full_text:find(trig, 1, true) then
              is_completed = true
              break
            end
          end

          if has_continuation and not is_completed then
            if config.ai_sidebar and config.ai_sidebar.autopilot then
              local turns = (tab.autopilot_turns or 0) + 1
              if turns <= 10 then
                tab.autopilot_turns = turns
                core.log("[Aether Autopilot] Step %d: Autonomously proceeding to next step...", turns)
                self:submit("Continue with the planned steps. Execute the fixes and verify them.", true)
              else
                core.log("[Aether Autopilot] Maximum autonomous turns (10) reached.")
                tab.autopilot_turns = 0
              end
            else
              -- Supervised mode: prompt user for approval
              tab.needs_supervised_approval = true
              if not tab._ai_buf:find("Supervised Mode", 1, true) then
                tab._ai_buf = tab._ai_buf .. "\n\n> ℹ️ **Supervised Mode**: Review proposed next steps above. Press **Enter** or type feedback to approve & continue."
                tab._ai_displayed_chars = #tab._ai_buf
                if tab.sessions[#tab.sessions] and tab.sessions[#tab.sessions].role == "ai" then
                  tab.sessions[#tab.sessions].text = tab._ai_buf
                  tab.sessions[#tab.sessions].blocks = nil
                end
                core.redraw = true
              end
            end
          else
            tab.autopilot_turns = 0
          end
        else
          tab.autopilot_turns = 0
        end
      end
    end

    -- Fallback queue runner: always launch the top (#1) queued task once current task is completely idle & done typing
    local now_running = (tab.process ~= nil) or (tab.status == "running")
    local now_ai_len = tab._ai_buf and #tab._ai_buf or 0
    local now_typing = tab._ai_displayed_chars and (tab._ai_displayed_chars < now_ai_len)
    if not now_running and not now_typing and tab.status == "idle" and not tab.stopped_by_user and tab.message_queue and #tab.message_queue > 0 then
      local next_q = table.remove(tab.message_queue, 1)
      tab.pending_completion_check = nil
      tab.autopilot_turns = 0
      self:_submit_on_tab(tab, next_q.text, false, next_q.attached_items)
      core.redraw = true
    end
  end
end

-- ── Model list disk cache ─────────────────────────────────────────────────────
local MODEL_CACHE_PATH = USERDIR .. PATHSEP .. "model_cache.json"
local MODEL_CACHE_TTL  = 86400  -- 24 hours

local function _model_cache_read()
  local f = io.open(MODEL_CACHE_PATH, "r")
  if not f then return {} end
  local raw = f:read("*a"); f:close()
  local cache = {}
  -- Parse: "toolid": { "ts": 1234, "models": [{...},...] }
  for tool_id, ts_str, models_str in raw:gmatch(
    '"([^"]+)"%s*:%s*{%s*"ts"%s*:%s*(%d+)%s*,%s*"models"%s*:%s*(%b[])'
  ) do
    local ts   = tonumber(ts_str) or 0
    local list = {}
    for entry in models_str:gmatch("{([^}]+)}") do
      local name    = entry:match('"name"%s*:%s*"([^"]+)"')
      local limited = entry:match('"limited"%s*:%s*(true)') and true or false
      local usage   = entry:match('"usage"%s*:%s*"([^"]+)"')
      if name and not _is_non_chat_cloud_model(name) then
        table.insert(list, { name=name, limited=limited, usage=usage })
      end
    end
    if #list > 0 then cache[tool_id] = { ts=ts, models=list } end
  end
  return cache
end

local function _model_cache_write(tbl)
  local out = {"{"}
  local first = true
  for tid, entry in pairs(tbl) do
    if not first then out[#out+1] = "," end
    first = false
    out[#out+1] = string.format('  "%s": { "ts": %d, "models": [', tid, entry.ts)
    for i, m in ipairs(entry.models) do
      local lim = m.limited and "true" or "false"
      local usg = m.usage and ('"' .. m.usage .. '"') or "null"
      out[#out+1] = string.format('    {"name":"%s","limited":%s,"usage":%s}%s',
        (m.name or ""):gsub('"', '\\"'), lim, usg, i < #entry.models and "," or "")
    end
    out[#out+1] = "  ] }"
  end
  out[#out+1] = "}"
  local f = io.open(MODEL_CACHE_PATH, "w")
  if f then f:write(table.concat(out, "\n")); f:close() end
end

-- Warm the in-memory cache from disk at startup (instant, no spawn)
function AGView:_warm_model_cache()
  local cache = _model_cache_read()
  if not self._model_cache_ts then self._model_cache_ts = {} end
  for tid, entry in pairs(cache) do
    if not (self.tool_model_lists[tid] and #self.tool_model_lists[tid] > 0) then
      self.tool_model_lists[tid] = entry.models
    end
    self._model_cache_ts[tid] = entry.ts
  end
  local id = config.ai_sidebar.active_tool or "agy"
  if self.tool_model_lists[id] and #self.tool_model_lists[id] > 0 then
    self.model_list = self.tool_model_lists[id]
    local tc = self:_tool_cfg(id)
    if not tc.selected_model or (id == "cloud_api" and _is_non_chat_cloud_model(tc.selected_model)) then
      local pick = self.model_list[1].name
      if id == "cloud_api" then
        local nv_fallback = nil
        for _, m in ipairs(self.model_list) do
          if m.name == "nvidia/nvidia/nemotron-3.5-lightning-30b-a3b" then pick = m.name; tc.active_provider = "nvidia"; break end
          if not nv_fallback and m.name:match("^nvidia[/\\]") then nv_fallback = m.name end
        end
        if not tc.active_provider and nv_fallback then
          pick = nv_fallback
          tc.active_provider = "nvidia"
        end
      end
      tc.selected_model = pick
      if id == "agy" then config.antigravity.selected_model = tc.selected_model end
    end
  end
  core.redraw = true
end

-- Write a tool's model list to disk cache
function AGView:_persist_model_cache(tool_id)
  local list = self.tool_model_lists[tool_id]
  if not list or #list == 0 then return end
  local cache = _model_cache_read()
  cache[tool_id] = { ts = os.time(), models = list }
  _model_cache_write(cache)
  if not self._model_cache_ts then self._model_cache_ts = {} end
  self._model_cache_ts[tool_id] = os.time()
end

-- Fetch model list: serve from cache instantly, re-fetch only if stale (>24h)
function AGView:fetch_models(force)
  if self.model_proc then return end
  local id   = config.ai_sidebar.active_tool or "agy"
  local tool = AI_TOOLS.get(id)
  local bin  = self:_active_bin()

  -- Serve in-memory cache immediately
  if self.tool_model_lists[id] and #self.tool_model_lists[id] > 0 then
    self.model_list = self.tool_model_lists[id]
    if not force then
      local ts  = (self._model_cache_ts or {})[id] or 0
      if os.time() - ts < MODEL_CACHE_TTL then return end  -- fresh, skip fetch
    end
    -- Stale or forced → fall through to background fetch
  end

  self._model_raw      = ""
  self._model_raw_tool = id
  self.model_started_at = os.time()

  -- Tools with no model-list command → use hardcoded list immediately
  if not tool or not tool.build_models_argv then
    local hm = (tool and tool.hardcoded_models) or {}
    self.tool_model_lists[id] = #hm > 0 and hm or self:_fallback_models(id)
    self.model_list = self.tool_model_lists[id]
    self:_persist_model_cache(id)
    local cur = self:_active_model()
    if not cur and #self.model_list > 0 then self:_set_active_model(self.model_list[1].name) end
    core.redraw = true
    return
  end

  -- Build argv and spawn background process
  local argv = tool.build_models_argv(bin)
  if tool.needs_pty then
    local bridge = get_pty_bridge()
    if bridge then
      local pa = { "python", bridge }
      for _, a in ipairs(argv) do pa[#pa+1] = a end
      argv = pa
    end
  end
  local p = process.start(argv, {
    stdin  = process.REDIRECT_PIPE,
    stdout = process.REDIRECT_PIPE,
    stderr = process.REDIRECT_PIPE,
  })
  if p then
    self.model_proc = p
  else
    -- Spawn failed: don't overwrite good cached data
    if not (self.tool_model_lists[id] and #self.tool_model_lists[id] > 0) then
      local hm = (tool and tool.hardcoded_models) or {}
      self.tool_model_lists[id] = #hm > 0 and hm or self:_fallback_models(id)
      self.model_list = self.tool_model_lists[id]
    end
    core.redraw = true
  end
end


local _CLOUD_PROVIDER_ORDER = {
  { id = "all",       label = "All" },
  { id = "nvidia",    label = "NVIDIA" },
  { id = "groq",      label = "Groq" },
  { id = "gemini",    label = "Gemini" },
  { id = "amd",       label = "AMD" },
  { id = "openai",    label = "OpenAI" },
  { id = "anthropic", label = "Claude" },
  { id = "ollama",    label = "Ollama" },
  { id = "omniroute", label = "OmniRoute" },
}

local _CLOUD_PROVIDER_DEFAULTS = {
  gemini    = { "gemini/gemini-2.5-flash", "gemini/gemini-2.5-pro", "gemini/gemini-2.5-flash-lite" },
  groq      = { "groq/qwen/qwen3.8-27b", "groq/llama-3.3-70b-versatile", "groq/llama-3.1-8b-instant" },
  nvidia    = { "nvidia/nvidia/nemotron-3.5-lightning-30b-a3b", "nvidia/nvidia/nemotron-3-nano-omni-30b-a3b-reasoning", "nvidia/poolside/laguna-xs-2.1" },
  amd       = { "amd/DeepSeek-V4.1-Flash", "amd/Qwen3.8-27B", "amd/MiniCPM-V-4.7-35B-A3B" },
  openai    = { "openai/gpt-4o", "openai/gpt-4o-mini", "openai/o4-mini" },
  anthropic = { "anthropic/claude-3-7-sonnet-20250219", "anthropic/claude-3-5-haiku-latest" },
  ollama    = { "ollama/llama3.3", "ollama/qwen2.5-coder", "ollama/mistral-large-3:675b" },
  omniroute = { "omniroute/default" },
}

function AGView:_get_cloud_models_for_provider(prov)
  local filter_p = (prov and prov ~= "" and prov:lower()) or "all"
  local out, seen = {}, {}
  local cached = (self.tool_model_lists and self.tool_model_lists["cloud_api"]) or {}
  for _, m in ipairs(cached) do
    local nm = m and m.name
    if nm and not nm:match("^MISSING_API_KEY") and not _is_non_chat_cloud_model(nm) then
      if filter_p == "all" or nm:match("^" .. filter_p .. "[/\\]") then
        if not seen[nm] then
          seen[nm] = true
          table.insert(out, m)
        end
      end
    end
  end
  if filter_p == "all" then
    for _, po in ipairs(_CLOUD_PROVIDER_ORDER) do
      if po.id ~= "all" then
        for _, dm in ipairs(_CLOUD_PROVIDER_DEFAULTS[po.id] or {}) do
          if not seen[dm] then
            seen[dm] = true
            table.insert(out, { name = dm, limited = false })
          end
        end
      end
    end
  elseif #out == 0 then
    for _, dm in ipairs(_CLOUD_PROVIDER_DEFAULTS[filter_p] or {}) do
      if not seen[dm] then
        seen[dm] = true
        table.insert(out, { name = dm, limited = false })
      end
    end
  end
  return out
end

-- Fallback model list when all else fails
function AGView:_fallback_models(id)
  if id == "agy" then return config.antigravity.selected_model
    and { { name = config.antigravity.selected_model, limited = false } }
    or  { { name = "Default", limited = false } }
  end
  return { { name = "Default", limited = false } }
end

-- Parse models from agy output (spinner lines filtered, real model names kept)
function parse_pty_model_list(raw)
  local models = {}
  local seen = {}
  for line in (raw .. "\n"):gmatch("([^\r\n]*)\r?\n") do
    line = line:match("^%s*(.-)%s*$")
    -- Skip spinner lines, empty lines, and "Fetching" lines
    if #line > 0
      and not line:match("^[⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏]")
      and not line:lower():match("fetching")
      and not line:lower():match("loading")
      and not seen[line]
    then
      seen[line] = true
      local name = line
      local usage = nil
      local limited = false
      
      -- Parse usage e.g. "Gemini 1.5 Pro (50/50)"
      local base_name, u1, u2 = line:match("^(.-)%s*[%-]?%s*[%[%(]?(%d+)/(%d+)[^%]%)]*[%]%)]?%s*$")
      if base_name and u1 and u2 then
        name = base_name
        usage = u1 .. PATHSEP .. u2
        limited = (tonumber(u1) >= tonumber(u2))
      else
        local base_name2, pct = line:match("^(.-)%s*[%-]?%s*[%[%(]?weekly usage (%d+)%%[^%]%)]*[%]%)]?%s*$")
        if not base_name2 then
          base_name2, pct = line:match("^(.-)%s*[%-]?%s*[%[%(]?(%d+)%%[^%]%)]*[%]%)]?%s*$")
        end
        if base_name2 and pct then
          name = base_name2
          usage = pct .. "%"
          -- Force red badge if the usage string specifically contains '0%' (as requested)
          limited = (tonumber(pct) == 0) or (tonumber(pct) >= 100)
        else
          base_name, u1, u2 = line:match("^(.-)%s+(%d+)%s*/%s*(%d+)%s*$")
          if base_name and u1 and u2 then
            name = base_name
            usage = u1 .. PATHSEP .. u2
            limited = (tonumber(u1) >= tonumber(u2))
          end
        end
      end
      table.insert(models, { name = name, usage = usage, limited = limited })
    end
  end
  return models
end

-- Fallback: load model list from settings.json (AGY-specific)
function AGView:_load_models_from_settings()
  local home = os.getenv("HOME") or os.getenv("USERPROFILE") or ""
  local settings_paths = {
    home .. "\\.gemini\\antigravity-cli\\settings.json",
    home .. PATHSEP .. ".gemini/antigravity-cli/settings.json",
  }
  local current_model = nil
  for _, path in ipairs(settings_paths) do
    local f = io.open(path, "r")
    if f then
      local content = f:read("*a"); f:close()
      local m = content:match('"model"%s*:%s*"([^"]+)"')
      if m then current_model = m; break end
    end
  end
  -- Hardcoded known model list as final fallback
  local fallback = {
    { name = "Gemini 3.5 Flash (Medium)",    limited = false },
    { name = "Gemini 3.5 Flash (High)",      limited = false },
    { name = "Gemini 3.1 Pro (High)",        limited = false },
    { name = "Claude Sonnet 4.6 (Thinking)", limited = false },
    { name = "Claude Opus 4.6 (Thinking)",   limited = false },
    { name = "GPT-OSS 120B (Medium)",        limited = false },
  }
  if current_model then
    table.insert(fallback, 1, { name = current_model, limited = false, current = true })
    if not config.antigravity.selected_model then
      config.antigravity.selected_model = current_model
    end
    self:_tool_cfg("agy").selected_model = config.antigravity.selected_model
  end
  if not config.antigravity.selected_model and #fallback > 0 then
    config.antigravity.selected_model = fallback[1].name
  end
  self.tool_model_lists["agy"] = fallback
  self.model_list = fallback
  self.auth_status = "logged_in"
  core.redraw = true
end

-- Hook into core.quit to kill any zombie background processes when Lite-XL exits
local old_quit = core.quit
function core.quit(force)
  if instance then
    for _, c in ipairs(instance.chats) do
      if c.process then pcall(function() c.process:kill() end) end
    end
    if instance.model_proc then pcall(function() instance.model_proc:kill() end) end
    if instance.tts_proc then
      instance._tts_intentional_stop = true
      pcall(function() instance.tts_proc:write('{"cmd":"stop"}\n{"cmd":"quit"}\n') end)
      pcall(function() instance.tts_proc:terminate() end)
      pcall(function() instance.tts_proc:kill() end)
    end
    if instance.voice_proc then
      pcall(function() instance.voice_proc:write("PAUSE\nQUIT\n") end)
      pcall(function() instance.voice_proc:terminate() end)
      pcall(function() instance.voice_proc:kill() end)
    end
    if instance.temp_files then
      for _, fpath in ipairs(instance.temp_files) do
        pcall(os.remove, fpath)
      end
    end
  end
  return old_quit(force)
end

-- ── Draw helpers ──────────────────────────────────────────────────────────────
local function draw_rect_outline(x, y, w, h, col)
  renderer.draw_rect(x,     y,     w, 1, col)
  renderer.draw_rect(x,     y+h-1, w, 1, col)
  renderer.draw_rect(x,     y,     1, h, col)
  renderer.draw_rect(x+w-1, y,     1, h, col)
end

function AGView:reload_tools_and_skills(quiet, on_all_tested)
  -- Cache by file mtimes so quiet submit-time reloads avoid synchronous JSON parsing on every message
  if quiet and not on_all_tested and self._tools_skills_mtime_sig then
    local sk_i = system.get_file_info(USERDIR .. PATHSEP .. "scripts/local_skills.json")
    local cc_i = system.get_file_info(USERDIR .. PATHSEP .. "scripts/mcp_catalog_cache.json")
    local mc_i = system.get_file_info(USERDIR .. PATHSEP .. "scripts/mcp_config.json")
    local sig = table.concat({
      sk_i and tostring(sk_i.modified) or "0",
      cc_i and tostring(cc_i.modified) or "0",
      mc_i and tostring(mc_i.modified) or "0",
    }, "|")
    if sig == self._tools_skills_mtime_sig and self.installed_tools_map then
      return { tools_count = self.installed_tools_count or 0, skills_count = self.installed_skills_count or 0 }
    end
  end
  local ok_json, json = pcall(require, "plugins.lsp.json")
  local skills_map, skills_list, skills_count = {}, {}, 0
  local tools_map, tools_count = {}, 0
  local srv_ids = {}

  if ok_json then
    local f_sk = io.open(USERDIR .. PATHSEP .. "scripts/local_skills.json", "r")
    if f_sk then
      local sk_raw = f_sk:read("*a")
      f_sk:close()
      local ok_s, sk_data = pcall(json.decode, sk_raw)
      if ok_s and type(sk_data) == "table" then
        skills_list = sk_data
        skills_count = #sk_data
        for _, s in ipairs(sk_data) do
          if s.id then skills_map[s.id] = true end
        end
      end
    end

    local cat_cache = {}
    local f_cc = io.open(USERDIR .. PATHSEP .. "scripts/mcp_catalog_cache.json", "r")
    if f_cc then
      local cc_raw = f_cc:read("*a")
      f_cc:close()
      local ok_c, cc_data = pcall(json.decode, cc_raw)
      if ok_c and type(cc_data) == "table" then
        cat_cache = cc_data
      end
    end

    local f_mc = io.open(USERDIR .. PATHSEP .. "scripts/mcp_config.json", "r")
    if f_mc then
      local mc_raw = f_mc:read("*a")
      f_mc:close()
      local ok_m, mc_data = pcall(json.decode, mc_raw)
      if ok_m and type(mc_data) == "table" and type(mc_data.mcpServers) == "table" then
        self._tool_cfg_sigs = self._tool_cfg_sigs or {}
        self.tool_health_map = self.tool_health_map or {}
        for k, srv_cfg in pairs(mc_data.mcpServers) do
          tools_map[k] = true
          tools_count = tools_count + 1
          table.insert(srv_ids, k)
          local ok_e, sig = pcall(json.encode, srv_cfg)
          if ok_e and self._tool_cfg_sigs[k] and self._tool_cfg_sigs[k] ~= sig then
            self.tool_health_map[k] = nil
          end
          if ok_e then self._tool_cfg_sigs[k] = sig end

          -- Seed non-intrusive static status from cache/config without spawning child processes
          if not self.tool_health_map[k] then
            local missing_env = {}
            if type(srv_cfg) == "table" and type(srv_cfg.env) == "table" then
              for ek, ev in pairs(srv_cfg.env) do
                if tostring(ev or "") == "" then
                  table.insert(missing_env, ek)
                end
              end
              table.sort(missing_env)
            end
            local prof = type(cat_cache[k]) == "table" and cat_cache[k] or {}
            local cnt = tonumber(prof.tool_count) or 0
            if #missing_env > 0 then
              self.tool_health_map[k] = {
                status = "needs_auth",
                missing_env = missing_env,
                tool_count = cnt,
                tools = prof.key_tools,
                message = "Missing credential: " .. table.concat(missing_env, ", ")
              }
            else
              self.tool_health_map[k] = {
                status = "on_demand",
                tool_count = cnt,
                tools = prof.key_tools,
                message = cnt > 0 and string.format("Ready on-demand (%d tools) — zero idle overhead", cnt) or "Ready on-demand — connects automatically when needed"
              }
            end
          end
        end
      end
    end
  end

  if self.tool_health_map then
    for k, _ in pairs(self.tool_health_map) do
      if not tools_map[k] then
        self.tool_health_map[k] = nil
      end
    end
  end

  self.installed_skills_list  = skills_list
  self.installed_skills_map   = skills_map
  self.installed_skills_count = skills_count
  self.installed_tools_map    = tools_map
  self.installed_tools_count  = tools_count
  do
    local sk_i = system.get_file_info(USERDIR .. PATHSEP .. "scripts/local_skills.json")
    local cc_i = system.get_file_info(USERDIR .. PATHSEP .. "scripts/mcp_catalog_cache.json")
    local mc_i = system.get_file_info(USERDIR .. PATHSEP .. "scripts/mcp_config.json")
    self._tools_skills_mtime_sig = table.concat({
      sk_i and tostring(sk_i.modified) or "0",
      cc_i and tostring(cc_i.modified) or "0",
      mc_i and tostring(mc_i.modified) or "0",
    }, "|")
  end

  if self.active_skill then
    local aid = type(self.active_skill) == "table" and self.active_skill.id or self.active_skill
    if aid and not skills_map[aid] then
      self.active_skill = nil
    end
  end

  if not quiet and AI_TOOLS and AI_TOOLS.detect_all then
    local det = AI_TOOLS.detect_all(config.ai_sidebar)
    config.ai_sidebar.detected = det
    config.ai_sidebar.detected_list = AI_TOOLS.get_detected(det)
  end

  if on_all_tested then
    table.sort(srv_ids)
    if #srv_ids == 0 then
      on_all_tested({})
    else
      local results = {}
      local remaining = #srv_ids
      for _, srv_id in ipairs(srv_ids) do
        self:test_tool_health(srv_id, function(res)
          table.insert(results, { id = srv_id, status = res.status, message = res.message, tool_count = res.tool_count })
          remaining = remaining - 1
          if remaining == 0 then
            table.sort(results, function(a, b) return a.id < b.id end)
            on_all_tested(results)
          end
        end)
      end
    end
  end

  return { tools_count = tools_count, skills_count = skills_count }
end

function AGView:fetch_marketplace(force_refresh)
  if self._is_fetching then return end
  self._is_fetching = true
  self.marketplace_skills = "loading"
  core.redraw = true
  core.add_thread(function()
      local ok_json, json = pcall(require, "plugins.lsp.json")
      
      -- Synchronously reload installed skills & MCP readiness maps (zero background handshake pings)
      self:reload_tools_and_skills(true)

      local bridge = USERDIR .. PATHSEP .. "scripts/ai_api_bridge.py"
      local py_bin = resolve_python_bin()
      local arg = ""
      if self.show_tools_tab then
          arg = self.show_installed_skills and "--get-installed-tools" or "--get-marketplace-tools"
      else
          arg = self.show_installed_skills and "--get-installed-skills" or "--get-marketplace-skills"
      end
      
      local tmp_file = USERDIR .. PATHSEP .. "scripts/.market_tmp.json"
      local cmd = {py_bin, bridge, arg, "--out-file", tmp_file}
      if not self.show_installed_skills then
         self.market_page = self.market_page or 1
         table.insert(cmd, "--page")
         table.insert(cmd, tostring(self.market_page))
         if self.market_source and self.market_source ~= "" then
           table.insert(cmd, "--source")
           table.insert(cmd, self.market_source)
         end
         if force_refresh then
           table.insert(cmd, "--refresh")
         end
      end
      
      if self.market_search_query and self.market_search_query ~= "" then
          table.insert(cmd, "--search")
          table.insert(cmd, self.market_search_query)
      end
      local p, err = process.start(cmd)
      if p then
          while p:running() do coroutine.yield(0.1) end
      end
      
      local full = ""
      local f = io.open(tmp_file, "r")
      if f then
          full = f:read("*a")
          f:close()
      end
      
      local ok, res = false, nil
      if ok_json and full and full ~= "" then
        ok, res = pcall(json.decode, full)
      end
      
      if ok and type(res) == "table" then
        if self.show_installed_skills then
          self.marketplace_skills = res
          if self.show_tools_tab then
            self.tool_health_map = self.tool_health_map or {}
            for _, item in ipairs(res) do
              if item.id then
                local cur = self.tool_health_map[item.id]
                if not cur or (cur.status ~= "connected" and cur.status ~= "testing") then
                  local st = item.status or ((item.missing_env and #item.missing_env > 0) and "needs_auth" or "on_demand")
                  local cnt = tonumber(item.tool_count) or 0
                  self.tool_health_map[item.id] = {
                    status = st,
                    tool_count = cnt,
                    tools = item.key_tools,
                    missing_env = item.missing_env,
                    message = (st == "needs_auth" and item.missing_env and #item.missing_env > 0)
                      and ("Missing credential: " .. table.concat(item.missing_env, ", "))
                      or (cnt > 0 and string.format("Ready on-demand (%d tools) — zero idle overhead", cnt) or "Ready on-demand — connects automatically when needed")
                  }
                end
              end
            end
          end
        else
          self.marketplace_skills = res.skills or res.data or {}
          self.market_total_pages = res.total_pages or 1
        end
      else
        self.marketplace_skills = "error"
      end
      
      self._is_fetching = false
      core.redraw = true
    end)
  end

local function canon_repo_guard_key(raw)
  local s = (raw or ""):match("^%s*(.-)%s*$"):lower()
  s = s:gsub("^https?://github%.com/", ""):gsub("^git@github%.com:", ""):gsub("^github%.com/", ""):gsub("%.git$", "")
  local owner, repo = s:match("^([^/]+)/([^/%?#]+)")
  if owner and repo then return owner .. "/" .. repo end
  return s
end

function AGView:add_custom_source_repo(repo_str)
  if not repo_str then return end
  local trimmed = repo_str:match("^%s*(.-)%s*$")
  if trimmed == "" then return end

  local is_remove = false
  if trimmed:sub(1, 1) == "-" then
    is_remove = true
    trimmed = trimmed:sub(2):match("^%s*(.-)%s*$")
  elseif trimmed:lower():sub(1, 7) == "remove:" then
    is_remove = true
    trimmed = trimmed:sub(8):match("^%s*(.-)%s*$")
  end
  if trimmed == "" then return end

  local gkey = canon_repo_guard_key(trimmed)
  self._repo_flipflop_guard = self._repo_flipflop_guard or {}
  local now = system.get_time()
  local prev = self._repo_flipflop_guard[gkey]
  if prev and (prev.inflight or (now - (prev.ts or 0)) < 4.0) then
    core.log("[Aether] Duplicate/flip-flop source action blocked for: " .. trimmed)
    return
  end
  self._repo_flipflop_guard[gkey] = { inflight = true, ts = now, action = is_remove and "remove" or "add" }

  core.add_thread(function()
    local ok_json, json = pcall(require, "plugins.lsp.json")
    local bridge = USERDIR .. PATHSEP .. "scripts/ai_api_bridge.py"
    local tmp_file = USERDIR .. PATHSEP .. "scripts/.src_tmp.json"
    local flag = is_remove and "--remove-source-repo" or "--add-source-repo"
    local p = process.start({resolve_python_bin(), bridge, flag, trimmed, "--out-file", tmp_file})
    if p then
      while p:running() do coroutine.yield(0.1) end
    end
    self._repo_flipflop_guard[gkey] = { inflight = false, ts = system.get_time(), action = is_remove and "remove" or "add" }

    local res = nil
    local f = io.open(tmp_file, "r")
    if f then
      local raw = f:read("*a"); f:close()
      if ok_json and raw and raw ~= "" then
        local ok, d = pcall(json.decode, raw)
        if ok and type(d) == "table" then res = d end
      end
    end

    if res and res.success == false then
      core.warn("%s", "[Aether] " .. tostring(res.error or res.message or "Failed updating marketplace source"))
    else
      core.log("[Aether] " .. tostring((res and res.message) or ("Updated marketplace source: " .. trimmed)))
      if not is_remove then
        self.market_source = "github"
      end
      self.market_page = 1
      self.market_scroll_y = 0
      self:fetch_marketplace()
    end
    core.redraw = true
  end)
end

function AGView:resolve_github_skill_input(url)
  if not url or url == "" then return end
  local gkey = "skill:" .. canon_repo_guard_key(url)
  self._repo_flipflop_guard = self._repo_flipflop_guard or {}
  local now = system.get_time()
  local prev = self._repo_flipflop_guard[gkey]
  if prev and (prev.inflight or (now - (prev.ts or 0)) < 4.0) then
    core.log("[Aether] Duplicate/flip-flop skill import blocked for: " .. url)
    return
  end
  self._repo_flipflop_guard[gkey] = { inflight = true, ts = now, action = "add" }

  core.log("[Aether] Inspecting GitHub repository for skills: " .. url)
  core.add_thread(function()
    local ok_json, json = pcall(require, "plugins.lsp.json")
    local bridge = USERDIR .. PATHSEP .. "scripts/ai_api_bridge.py"
    local tmp_file = USERDIR .. PATHSEP .. "scripts/.gh_skill_tmp.json"
    local p = process.start({resolve_python_bin(), bridge, "--resolve-github-skill", url, "--out-file", tmp_file})
    if p then
      while p:running() do coroutine.yield(0.1) end
    end
    self._repo_flipflop_guard[gkey] = { inflight = false, ts = system.get_time(), action = "add" }

    local res = nil
    local f = io.open(tmp_file, "r")
    if f then
      local raw = f:read("*a"); f:close()
      if ok_json and raw and raw ~= "" then
        local ok, d = pcall(json.decode, raw)
        if ok and type(d) == "table" then res = d end
      end
    end

    if not res or res.success == false then
      core.warn("%s", "[Aether] " .. tostring((res and (res.message or res.error)) or ("Failed to fetch skills from " .. url)))
      core.redraw = true
      return
    end

    self:reload_tools_and_skills(true)
    core.log("[Aether] " .. tostring(res.message or "GitHub skill import complete"))
    if res.multi then
      self.show_installed_skills = false
      self.market_source = "github"
    end
    self.market_page = 1
    self.market_scroll_y = 0
    self:fetch_marketplace()
    core.redraw = true
  end)
end


function AGView:open_tool_config(tool_item)
  local tool_id = type(tool_item) == "table" and tool_item.id or tool_item
  local tool_title = (type(tool_item) == "table" and (tool_item.title or tool_item.name)) or tool_id
  local ok_json, json = pcall(require, "plugins.lsp.json")

  local cached_health = self.tool_health_map and self.tool_health_map[tool_id]
  self.active_tool_config = {
    id = tool_id,
    title = tool_title,
    is_loading = true,
    test_result = cached_health or { status = "on_demand", message = "Lazy on-demand ready — click Test Handshake to probe manually." },
    config = {
      command = "npx",
      args = (tool_id:find("^gh/") and {"-y", "github:" .. tool_id:sub(4)} or {"-y", tool_id}),
      env = {},
      known_keys = {}
    }
  }
  core.redraw = true

  core.add_thread(function()
    local bridge = USERDIR .. PATHSEP .. "scripts/ai_api_bridge.py"
    local tmp_file = USERDIR .. PATHSEP .. "scripts/.cfg_tmp.json"
    local p = process.start({resolve_python_bin(), bridge, "--get-tool-config", tool_id, "--out-file", tmp_file})
    if p then
      while p:running() do coroutine.yield(0.1) end
    end
    local f = io.open(tmp_file, "r")
    if f then
      local raw = f:read("*a"); f:close()
      if ok_json then
        local ok, data = pcall(json.decode, raw)
        if ok and type(data) == "table" and self.active_tool_config and self.active_tool_config.id == tool_id then
          self.active_tool_config.config = data
        end
      end
    end
    if self.active_tool_config and self.active_tool_config.id == tool_id then
      self.active_tool_config.is_loading = false
      if self.tool_health_map and self.tool_health_map[tool_id] then
        self.active_tool_config.test_result = self.tool_health_map[tool_id]
      end
    end
    core.redraw = true
  end)
end

function AGView:test_tool_health(tool_id, on_done)
  self.tool_health_map = self.tool_health_map or {}
  self.tool_health_map[tool_id] = { status = "testing", message = "Testing handshake..." }
  if self.active_tool_config and self.active_tool_config.id == tool_id then
    self.active_tool_config.test_result = { status = "testing", message = "Testing handshake..." }
  end
  core.redraw = true

  core.add_thread(function()
    local ok_json, json = pcall(require, "plugins.lsp.json")
    local bridge = USERDIR .. PATHSEP .. "scripts/ai_api_bridge.py"
    local safe_id = tostring(tool_id or "srv"):gsub("[^%w_%-]", "_")
    local tmp_file = USERDIR .. PATHSEP .. "scripts/.test_tmp_" .. safe_id .. ".json"
    local p = process.start({resolve_python_bin(), bridge, "--test-tool", tool_id, "--out-file", tmp_file})
    if p then
      while p:running() do coroutine.yield(0.1) end
    end
    local res = { status = "error", message = "Process failed to execute." }
    local f = io.open(tmp_file, "r")
    if f then
      local raw = f:read("*a"); f:close()
      os.remove(tmp_file)
      if ok_json then
        local ok, data = pcall(json.decode, raw)
        if ok and type(data) == "table" then res = data end
      end
    end
    self.tool_health_map[tool_id] = res
    if self.active_tool_config and self.active_tool_config.id == tool_id then
      self.active_tool_config.test_result = res
    end
    if on_done then on_done(res) end
    core.redraw = true
  end)
end

function AGView:save_tool_config(tool_id, new_cfg, on_done)
  core.add_thread(function()
    local ok_json, json = pcall(require, "plugins.lsp.json")
    if not ok_json then return end
    local bridge = USERDIR .. PATHSEP .. "scripts/ai_api_bridge.py"
    local tmp_file = USERDIR .. PATHSEP .. "scripts/.save_tmp.json"
    local f = io.open(tmp_file, "w")
    if f then
      f:write(json.encode(new_cfg))
      f:close()
    end
    local p = process.start({resolve_python_bin(), bridge, "--save-tool-config", tool_id, "--config-data", "FILE:" .. tmp_file})
    if p then
      while p:running() do coroutine.yield(0.1) end
    end
    if self.tool_health_map then self.tool_health_map[tool_id] = nil end
    self:reload_tools_and_skills(true)
    core.log("[Aether] Saved MCP configuration for " .. tool_id .. " — verifying live connection...")
    self:test_tool_health(tool_id, function(res)
      if res and res.status == "connected" then
        self.enable_tools = true
        core.log("[Aether] MCP Server '" .. tool_id .. "' active & ready (" .. tostring(res.tool_count or 0) .. " tools, no restart needed).")
      end
      self:fetch_marketplace()
      if on_done then on_done(res) end
    end)
  end)
end

function AGView:launch_tool_browser_auth(tool_id)
  core.add_thread(function()
    local bridge = USERDIR .. PATHSEP .. "scripts/ai_api_bridge.py"
    local p = process.start({resolve_python_bin(), bridge, "--open-tool-auth", tool_id})
    if p then
      while p:running() do coroutine.yield(0.1) end
    end
    core.log("[Aether] Launched browser authorization for " .. tool_id)
  end)
end

function AGView:uninstall_skill(skill_id)
  core.add_thread(function()
      local bridge = USERDIR .. PATHSEP .. "scripts/ai_api_bridge.py"
      local flag = self.show_tools_tab and "--uninstall-tool" or "--uninstall-skill"
      local p, err = process.start({resolve_python_bin(), bridge, flag, skill_id})
      if p then
          while p:running() do coroutine.yield(0.1) end
          if self.tool_health_map then self.tool_health_map[skill_id] = nil end
          self:reload_tools_and_skills(true)
          core.log("Uninstalled: " .. skill_id)
          self:fetch_marketplace()
          core.redraw = true
      end
  end)
end

function AGView:install_skill(skill_input)
  local skill_obj = nil
  if type(skill_input) == "table" then
    skill_obj = skill_input
  else
    for _, s in ipairs(self.marketplace_skills or {}) do
      if s.id == skill_input then
        skill_obj = s
        break
      end
    end
  end
  if not skill_obj or not skill_obj.id then return end

  local gkey = (self.show_tools_tab and "mcp:" or "skill:") .. tostring(skill_obj.id):lower()
  self._repo_flipflop_guard = self._repo_flipflop_guard or {}
  local now = system.get_time()
  local prev = self._repo_flipflop_guard[gkey]
  if prev and (prev.inflight or (now - (prev.ts or 0)) < 3.5) then
    core.log("[Aether] Duplicate import skipped for: " .. tostring(skill_obj.id))
    return
  end
  self._repo_flipflop_guard[gkey] = { inflight = true, ts = now, action = "install" }

  local ok_json, json = pcall(require, "plugins.lsp.json")
  if not ok_json then
    self._repo_flipflop_guard[gkey] = { inflight = false, ts = now, action = "install" }
    return
  end

  if self.show_tools_tab then
    -- For MCP tools: pass full discovered object (command/args/env/known_keys or GitHub URL) cleanly
    core.add_thread(function()
      local bridge = USERDIR .. PATHSEP .. "scripts/ai_api_bridge.py"
      local tmp_file = USERDIR .. PATHSEP .. "scripts/.tmp_tool.json"
      local out_file = USERDIR .. PATHSEP .. "scripts/.tmp_tool_res.json"
      local f = io.open(tmp_file, "w")
      if f then
        f:write(json.encode(skill_obj))
        f:close()
      end
      local p = process.start({resolve_python_bin(), bridge, "--install-tool", "FILE:" .. tmp_file, "--out-file", out_file})
      if p then
        while p:running() do coroutine.yield(0.1) end
      end
      self._repo_flipflop_guard[gkey] = { inflight = false, ts = system.get_time(), action = "install" }

      local res = nil
      local rf = io.open(out_file, "r")
      if rf then
        local raw = rf:read("*a"); rf:close()
        local ok_d, d = pcall(json.decode, raw)
        if ok_d and type(d) == "table" then res = d end
      end

      if res and res.success == false then
        core.warn("%s", "[Aether] " .. tostring(res.error or res.message or ("Failed installing MCP tool: " .. tostring(skill_obj.id))))
        core.redraw = true
        return
      end

      self:reload_tools_and_skills(true)
      if res and res.multi then
        core.log("[Aether] " .. tostring(res.message or ("Discovered multiple MCP servers in " .. tostring(res.repo))))
        self.show_installed_skills = false
        self.market_source = "github"
        self.market_page = 1
        self.market_scroll_y = 0
        self:fetch_marketplace()
      else
        local resolved_obj = skill_obj
        if res and res.id and res.id ~= skill_obj.id then
          resolved_obj = { id = res.id, title = res.title or res.id, name = res.id }
        end
        core.log("[Aether] " .. tostring((res and res.message) or ("Registered " .. (resolved_obj.title or resolved_obj.id))) .. " — launching Setup Wizard...")
        self:open_tool_config(resolved_obj)
        self:fetch_marketplace()
      end
      core.redraw = true
    end)
  else
    core.add_thread(function()
      local bridge = USERDIR .. PATHSEP .. "scripts/ai_api_bridge.py"
      local tmp_file = USERDIR .. PATHSEP .. "scripts/.tmp_skill.json"
      local out_file = USERDIR .. PATHSEP .. "scripts/.tmp_skill_res.json"
      local f = io.open(tmp_file, "w")
      if f then
        f:write(json.encode(skill_obj))
        f:close()
      end
      local p = process.start({resolve_python_bin(), bridge, "--install-skill", "FILE:" .. tmp_file, "--out-file", out_file})
      if p then
        while p:running() do coroutine.yield(0.1) end
      end
      self._repo_flipflop_guard[gkey] = { inflight = false, ts = system.get_time(), action = "install" }

      local res = nil
      local rf = io.open(out_file, "r")
      if rf then
        local raw = rf:read("*a"); rf:close()
        local ok_d, d = pcall(json.decode, raw)
        if ok_d and type(d) == "table" then res = d end
      end

      self:reload_tools_and_skills(true)
      local final_id = (res and res.id) or skill_obj.id or ""
      local files_n = (res and tonumber(res.files_count)) or 0
      local bundle_note = files_n > 0 and string.format(" (%d files bundled)", files_n) or ""
      core.log("Installed AI Skill: " .. ((res and res.title) or skill_obj.title or "Custom Skill") .. bundle_note .. " — ready now via /" .. tostring(final_id) .. " (no restart needed).")
      self:fetch_marketplace()
    end)
  end
end

local function get_tokenized_code_lines(blk)
  local lines = blk.raw_lines
  if not lines then return {} end
  if blk._tokenized_lines and blk._tokenized_n == #lines then
    return blk._tokenized_lines
  end
  local lang = blk.lang or "txt"
  local synt = syntax.get("dummy." .. lang) or syntax.get(lang)
  local out = {}
  local state = nil
  for i = 1, #lines do
    local line = lines[i]
    local tokens = { "normal", line }
    if synt then
      local ok, res1, res2 = pcall(tokenizer.tokenize, synt, line, state)
      if ok and type(res1) == "table" then
        tokens, state = res1, res2
      end
    end
    out[i] = tokens
  end
  blk._tokenized_lines = out
  blk._tokenized_n = #lines
  return out
end

local function compute_session_raw_height(sess, msg_pad, lh_f, lh_c)
  if sess._raw_content_h and sess._cached_lh_f == lh_f and sess._cached_lh_c == lh_c then
    return sess._raw_content_h
  end
  local h = 2 * msg_pad
  local q_lh = math.floor(style.font:get_height() * 1.25)
  for _, blk in ipairs(sess.blocks) do
    local bh = 0
    if blk.type == "code" then
      bh = #blk.raw_lines * lh_c + 8 * SCALE + 24 * SCALE
    elseif blk.type == "table" then
      bh = blk.total_h + 16 * SCALE
    elseif blk.type == "divider" then
      bh = 16 * SCALE
    elseif blk.type == "quote" then
      bh = #blk.wrapped_lines * q_lh + 8 * SCALE
    elseif blk.type == "empty" then
      bh = lh_f
    elseif blk.type == "paragraph" then
      local f = blk.font or ((blk.level > 0) and get_heading_font(blk.level) or style.font)
      local lh = blk.lh or (f:get_height() + 2 * SCALE)
      local top_m = (blk.level == 1 and 20 * SCALE) or (blk.level == 2 and 14 * SCALE) or (blk.level == 3 and 8 * SCALE) or 0
      local bot_m = (blk.level == 1 and 10 * SCALE) or (blk.level == 2 and 8 * SCALE) or (blk.level == 3 and 4 * SCALE) or 0
      bh = #blk.wrapped_lines * lh + top_m + bot_m
    end
    blk._h = bh
    h = h + bh
  end
  sess._raw_content_h = h
  sess._cached_lh_f = lh_f
  sess._cached_lh_c = lh_c
  return h
end

-- Fast binary search text truncation with UTF-8 safe ellipsis
local function truncate_text(font, text, max_w)
  if not text or text == "" then return "" end
  if font:get_width(text) <= max_w then return text end
  local ell = "..."
  local ell_w = font:get_width(ell)
  if max_w <= ell_w then return ell end
  local low, high, best = 1, #text, ""
  while low <= high do
    local mid = math.floor((low + high) / 2)
    local sub = utf8_safe_sub(text, 1, mid)
    if font:get_width(sub) + ell_w <= max_w then
      best = sub
      low = mid + 1
    else
      high = mid - 1
    end
  end
  return best .. ell
end

function AGView:_draw_composer_actions(P, small_font, inp_x, inp_w, act_y, action_row_h, c_pad, attach_w, is_running)
  -- Right-side control buttons
  local send_w = 28 * SCALE
  local send_h = 24 * SCALE
  local send_x = inp_x + inp_w - c_pad - send_w

  -- Unified Voice Mode Button (NerdFont crisp mic / volume glyph + label, next to Send)
  local ifont = style.icon_font or style.font
  local is_voice = (self.voice_active == true)
  local is_speaking_tts = (self.tts_speaking == true)
  local v_icon = is_speaking_tts and "\u{f028}" or "\u{f130}"
  local v_icon_w = ifont:get_width(v_icon)
  local voice_text = is_voice and (self.voice_speaking and " Speaking" or " Live")
                  or (is_speaking_tts and " Speaking" or nil)
  local voice_w = voice_text
    and (v_icon_w + small_font:get_width(voice_text) + 14 * SCALE)
    or  (24 * SCALE)
  local voice_x = send_x - 4 * SCALE - voice_w

  -- Always-accessible Speaker / TTS Readout Toggle Button (normal mode + interview mode)
  local tts_on = (config.ai_sidebar and config.ai_sidebar.voice_tts == true)
  local tts_icon = (tts_on or is_speaking_tts) and "\u{f028}" or "\u{f026}"
  local tts_icon_w = ifont:get_width(tts_icon)
  local tts_w = 24 * SCALE
  local tts_x = voice_x - 4 * SCALE - tts_w

  -- Read-Only Toggle (Right aligned)
  local ro_lbl = config.ai_sidebar.read_only and "🔒 RO" or "RO"
  local ro_w = small_font:get_width(ro_lbl) + 16 * SCALE
  local ro_x = tts_x - 4 * SCALE - ro_w

  -- Autopilot Toggle (Right aligned)
  local auto_lbl = config.ai_sidebar.autopilot and "⚡ Auto" or "Auto"
  local auto_w = small_font:get_width(auto_lbl) + 16 * SCALE
  local auto_x = ro_x - 4 * SCALE - auto_w

  -- Stop Editor Automation Toggle (Right aligned)
  local no_ed = config.ai_sidebar.no_editor_auto
  local ed_lbl = no_ed and "🚫 EdAuto" or "EdAuto"
  local ed_w = small_font:get_width(ed_lbl) + 16 * SCALE
  local ed_x = auto_x - 4 * SCALE - ed_w

  local mh = 20 * SCALE
  local my = act_y + math.floor((action_row_h - mh) / 2)

  -- Model Selector Badge (Next to attach button)
  local sel_name  = self:_active_model() or "Default model"
  local chevron = " >"
  local model_lbl = sel_name
  local max_model_w = math.max(40 * SCALE, (ed_x - 4 * SCALE) - (inp_x + c_pad + attach_w + 4 * SCALE))
  -- Truncate logic
  while small_font:get_width(model_lbl .. chevron) > (max_model_w - 16 * SCALE) and #model_lbl > 4 do
    model_lbl = model_lbl:sub(1, -2)
  end
  if model_lbl ~= sel_name then
    model_lbl = model_lbl:match("^%s*(.-)%s*$") .. ".."
  end
  model_lbl = model_lbl .. chevron

  local mw = small_font:get_width(model_lbl) + 16 * SCALE
  local mx = inp_x + c_pad + attach_w + 4 * SCALE

  local m_bg = self.hover_model_btn and P.bg_btn_hl or _COLOR_CACHE_22
  local m_clip_w = math.max(0, ed_x - 4 * SCALE - mx)
  core.push_clip_rect(mx, my, m_clip_w, mh)
  renderer.draw_rect(mx, my, mw, mh, m_bg)
  renderer.draw_text(small_font, model_lbl, mx + 8 * SCALE, my + math.floor((mh - small_font:get_height())/2),
    self.hover_model_btn and P.fg_accent or P.fg_muted)
  core.pop_clip_rect()
  self._model_rect = { x = mx, y = my, w = math.min(mw, m_clip_w), h = mh }

  -- Draw Stop Editor Automation Toggle (skip if sidebar is too narrow)
  local min_btn_x = inp_x + c_pad + attach_w + 4 * SCALE
  if ed_x >= min_btn_x then
    local ed_bg = no_ed and _C_AUTO_STOP_BG or (self.hover_ed_auto_btn and P.bg_btn_hl or _COLOR_CACHE_22)
    local ed_fg = no_ed and _C_AUTO_STOP_FG or P.fg_muted
    renderer.draw_rect(ed_x, my, ed_w, mh, ed_bg)
    draw_rect_outline(ed_x, my, ed_w, mh, no_ed and _C_AUTO_STOP_FG or P.border)
    draw_text_emoji(small_font, ed_lbl, ed_x + 8 * SCALE, my + math.floor((mh - small_font:get_height())/2), ed_fg)
    self._ed_auto_rect = { x = ed_x, y = my, w = ed_w, h = mh }
  else
    self._ed_auto_rect = nil
  end

  -- Draw Autopilot
  if auto_x >= min_btn_x then
    local auto_bg = config.ai_sidebar.autopilot and _C_AUTOPILOT_BG or (self.hover_auto_btn and P.bg_btn_hl or _COLOR_CACHE_22)
    local auto_fg = config.ai_sidebar.autopilot and _C_AUTOPILOT_FG or P.fg_muted
    renderer.draw_rect(auto_x, my, auto_w, mh, auto_bg)
    draw_rect_outline(auto_x, my, auto_w, mh, config.ai_sidebar.autopilot and _C_AUTOPILOT_FG or P.border)
    renderer.draw_text(small_font, auto_lbl, auto_x + 8 * SCALE, my + math.floor((mh - small_font:get_height())/2), auto_fg)
    self._auto_rect = { x = auto_x, y = my, w = auto_w, h = mh }
  else
    self._auto_rect = nil
  end

  -- Draw Read-Only
  if ro_x >= min_btn_x then
    local ro_bg = config.ai_sidebar.read_only and _C_READONLY_BG or (self.hover_ro_btn and P.bg_btn_hl or _COLOR_CACHE_22)
    local ro_fg = config.ai_sidebar.read_only and _C_READONLY_FG or P.fg_muted
    renderer.draw_rect(ro_x, my, ro_w, mh, ro_bg)
    draw_rect_outline(ro_x, my, ro_w, mh, config.ai_sidebar.read_only and _C_READONLY_FG or P.border)
    renderer.draw_text(small_font, ro_lbl, ro_x + 8 * SCALE, my + math.floor((mh - small_font:get_height())/2), ro_fg)
    self._ro_rect = { x = ro_x, y = my, w = ro_w, h = mh }
  else
    self._ro_rect = nil
  end

  -- Draw Unified Voice Mode Button (Listening / Speaking Response / Idle)
  local vy = act_y + math.floor((action_row_h - mh) / 2)
  if self.interview_active then
    -- Subtle inline interview-mode indicator dot on the voice pill border
    renderer.draw_rect(voice_x - 1, vy - 1, voice_w + 2, mh + 2, { P.fg_accent[1], P.fg_accent[2], P.fg_accent[3], 85 })
  end
  if is_voice then
    local v_level_factor = math.min(1.0, math.max(0.0, ((self.voice_level or 0) - 300) / 1000))
    local v_pulse = (math.sin(self.tick / 6) + 1) / 2
    local halo_pad = math.floor(2 * SCALE + (self.voice_speaking and (4 * SCALE * v_level_factor + 2 * SCALE * v_pulse) or (2 * SCALE * v_pulse)))
    local v_alpha = self.voice_speaking and math.floor(70 + 120 * v_level_factor) or math.floor(40 + 70 * v_pulse)
    renderer.draw_rect(voice_x - halo_pad, vy - halo_pad, voice_w + halo_pad * 2, mh + halo_pad * 2, { 235, 60, 60, v_alpha })
    renderer.draw_rect(voice_x, vy, voice_w, mh, self.voice_speaking and { 220, 35, 35, 240 } or { 190, 45, 45, 230 })
    local ix = renderer.draw_text(ifont, v_icon, voice_x + 7 * SCALE, vy + math.floor((mh - ifont:get_height()) / 2), { 255, 255, 255 })
    renderer.draw_text(small_font, voice_text, ix, vy + math.floor((mh - small_font:get_height()) / 2), { 255, 255, 255 })
  elseif is_speaking_tts then
    local pulse = (math.sin((self.tick or 0) / 5) + 1) / 2
    renderer.draw_rect(voice_x - 2 * SCALE, vy - 2 * SCALE, voice_w + 4 * SCALE, mh + 4 * SCALE, { 80, 200, 140, math.floor(45 + 75 * pulse) })
    renderer.draw_rect(voice_x, vy, voice_w, mh, _C_AUTOPILOT_BG)
    draw_rect_outline(voice_x, vy, voice_w, mh, _C_AUTOPILOT_FG)
    local ix = renderer.draw_text(ifont, v_icon, voice_x + 7 * SCALE, vy + math.floor((mh - ifont:get_height()) / 2), _C_AUTOPILOT_FG)
    renderer.draw_text(small_font, voice_text, ix, vy + math.floor((mh - small_font:get_height()) / 2), _C_AUTOPILOT_FG)
  else
    if self.voice_error and self.voice_error_at and (os.time() - self.voice_error_at > 12) then
      self.voice_error = nil
      self.voice_error_at = nil
    end
    local has_err = (self.voice_error ~= nil)
    local v_bg = has_err and _C_AUTO_STOP_BG or (self.hover_voice_btn and P.bg_btn_hl or _COLOR_CACHE_22)
    local v_border = has_err and _C_AUTO_STOP_FG or (self.hover_voice_btn and P.fg_accent or P.border)
    local v_fg = has_err and _C_AUTO_STOP_FG or (self.hover_voice_btn and P.fg_accent or P.fg_muted)
    renderer.draw_rect(voice_x, vy, voice_w, mh, v_bg)
    draw_rect_outline(voice_x, vy, voice_w, mh, v_border)
    renderer.draw_text(ifont, v_icon, voice_x + math.floor((voice_w - v_icon_w) / 2), vy + math.floor((mh - ifont:get_height()) / 2), v_fg)
  end
  self._voice_rect = { x = voice_x, y = vy, w = voice_w, h = mh }

  -- Draw Speaker / TTS Toggle Button
  local t_bg = (tts_on or is_speaking_tts) and _C_AUTOPILOT_BG or (self.hover_tts_btn and P.bg_btn_hl or _COLOR_CACHE_22)
  local t_border = (tts_on or is_speaking_tts) and _C_AUTOPILOT_FG or (self.hover_tts_btn and P.fg_accent or P.border)
  local t_fg = (tts_on or is_speaking_tts) and _C_AUTOPILOT_FG or (self.hover_tts_btn and P.fg_accent or P.fg_muted)
  renderer.draw_rect(tts_x, vy, tts_w, mh, t_bg)
  draw_rect_outline(tts_x, vy, tts_w, mh, t_border)
  renderer.draw_text(ifont, tts_icon, tts_x + math.floor((tts_w - tts_icon_w) / 2), vy + math.floor((mh - ifont:get_height()) / 2), t_fg)
  self._tts_rect = { x = tts_x, y = vy, w = tts_w, h = mh }

  -- Send/Stop Button (Right aligned)
  local send_y = act_y + math.floor((action_row_h - send_h) / 2)
  local send_bg
  if is_running then
    send_bg = self.hover_send and _C_SEND_STOP_HV or _C_SEND_STOP_ID
  else
    send_bg = self.hover_send and P.bg_btn_hl or P.bg_btn
  end

  renderer.draw_rect(send_x, send_y, send_w, send_h, send_bg)

  -- Send/Stop Icons
  if is_running then
    local ix = send_x + math.floor((send_w - 8 * SCALE) / 2)
    local iy = send_y + math.floor((send_h - 8 * SCALE) / 2)
    renderer.draw_rect(ix, iy, 8 * SCALE, 8 * SCALE, _COLOR_CACHE_33)
  else
    local s_icon = "\u{f1d8}"
    local scx = send_x + math.floor((send_w - style.icon_font:get_width(s_icon)) / 2)
    local scy = send_y + math.floor((send_h - style.icon_font:get_height()) / 2)
    renderer.draw_text(style.icon_font, s_icon, scx, scy, self.hover_send and P.fg_accent or P.fg)
  end

  self._send_rect = { x = send_x, y = send_y, w = send_w, h = send_h }
end

function AGView:_is_shell_code_block(lang, code_text)
  local l = (lang or ""):lower():match("^%s*(.-)%s*$")
  local shell_langs = {
    bash = true, sh = true, zsh = true, fish = true, shell = true,
    console = true, terminal = true, powershell = true, ps1 = true,
    pwsh = true, cmd = true, bat = true, dos = true,
  }
  if shell_langs[l] then return true end
  if l ~= "" and l ~= "txt" and l ~= "text" and l ~= "plaintext" then
    return false
  end
  if not code_text or code_text == "" then return false end
  local checked = 0
  for line in (code_text:gsub("\r\n", "\n") .. "\n"):gmatch("([^\n]*)\n") do
    local s = line:match("^%s*(.-)%s*$")
    if s ~= "" and not s:match("^#") and not s:match("^REM%s") then
      checked = checked + 1
      local is_cmd = s:match("^%$%s+") or s:match("^PS>%s+") or s:match("^>%s+")
        or s:match("^(uv|pip|pip3|npm|npx|pnpm|yarn|bun|python|python3|pytest|git|docker|podman|terraform|cd|mkdir|curl|uvicorn|fastapi|django%-admin|alembic|cargo|go|ls|dir|cp|mv|rm|cat|echo|export|set)%s+")
        or s:match("^(uv|pytest|git|docker|npm|npx|clear|cls)$")
      if not is_cmd then return false end
      if checked >= 12 then break end
    end
  end
  return checked > 0
end

function AGView:_execute_code_in_terminal(cmd_text)
  local norm = (cmd_text or ""):gsub("\r\n", "\n"):gsub("\r", "\n")
  -- Join backslash / backtick line continuations
  norm = norm:gsub("\\\n%s*", " "):gsub("`\n%s*", " ")
  local cmds = {}
  for line in (norm .. "\n"):gmatch("([^\n]*)\n") do
    local s = line:match("^%s*(.-)%s*$")
    s = s:gsub("^%$%s+", ""):gsub("^PS>%s+", ""):gsub("^>%s+", "")
    if s ~= "" and not s:match("^#") and not s:match("^REM%s") then
      table.insert(cmds, s)
    end
  end
  if #cmds == 0 then
    system.set_clipboard(cmd_text or "")
    core.warn("%s", "[Aether] No executable shell commands found — copied block to clipboard.")
    return false
  end

  command.perform("terminal:focus")
  local ok_t, term_mod = pcall(require, "plugins.toggle_terminal")
  local tv = ok_t and term_mod and term_mod.get_instance and term_mod.get_instance()
  if not tv then
    system.set_clipboard(table.concat(cmds, "\n"))
    core.warn("%s", "[Aether] Integrated terminal unavailable — commands copied to clipboard.")
    return false
  end

  core.add_thread(function()
    -- Wait briefly if terminal shell process is spinning up
    local tries = 0
    local s = tv:state()
    while tries < 10 and (not s or not s.proc or not s.proc:running()) do
      coroutine.yield(0.06)
      tries = tries + 1
      s = tv:state()
    end
    if not s or not s.proc or not s.proc:running() then
      if #cmds == 1 and tv.run then
        tv:run(cmds[1])
      else
        system.set_clipboard(table.concat(cmds, "\n"))
        core.warn("%s", "[Aether] Terminal shell process not running — commands copied to clipboard.")
        return
      end
    else
      for idx, c in ipairs(cmds) do
        if tv._push then tv:_push("cmd", c) end
        pcall(function() s.proc:write(c .. "\r") end)
        if idx < #cmds then coroutine.yield(0.05) end
      end
    end
    if tv.scroll_to_end then tv:scroll_to_end(s) end
    core.redraw = true
  end)

  core.log("[Aether] Executing in Terminal: " .. cmds[1] .. (#cmds > 1 and string.format(" (+%d more)", #cmds - 1) or ""))
  return true
end

function AGView:_apply_code_fix_to_file(raw_code, lang, sess_text, blk_idx)
  local hint_file, hint_line = nil, nil

  -- Slice preceding markdown context up to this code block to detect file:line references
  if type(sess_text) == "string" and sess_text ~= "" then
    local norm_s = sess_text:gsub("\r\n", "\n")
    local needle = (raw_code or ""):gsub("\r\n", "\n"):match("^%s*(.-)%s*$")
    local pre_ctx = norm_s
    local match_pos = (needle ~= "" and norm_s:find(needle, 1, true)) or nil
    if match_pos then
      pre_ctx = norm_s:sub(math.max(1, match_pos - 600), math.max(1, match_pos - 1))
    else
      pre_ctx = norm_s:sub(math.max(1, #norm_s - 600))
    end

    for f, ln in pre_ctx:gmatch('File "([^"]+)", line (%d+)') do
      hint_file, hint_line = f, tonumber(ln)
    end
    if not hint_file then
      for f, ln in pre_ctx:gmatch("([%w%._/%\\:-]+%.%w+):(%d+)") do
        if not f:match("^https?$") then
          hint_file, hint_line = f, tonumber(ln)
        end
      end
    end
    if not hint_file then
      for f in pre_ctx:gmatch("`([%w%._/%\\-]+%.%w+)`") do
        hint_file = f
      end
    end
  end

  if not hint_file and type(raw_code) == "string" then
    local first_line = raw_code:match("^([^\r\n]+)")
    if first_line then
      local cf, cln = first_line:match("^[#/;-]+%s*([%w%._/%\\-]+%.%w+):(%d+)")
      if cf then
        hint_file, hint_line = cf, tonumber(cln)
      else
        local cf2 = first_line:match("^[#/;-]+%s*([%w%._/%\\-]+%.%w+)%s*$")
        if cf2 then hint_file = cf2 end
      end
    end
  end

  local function collect_doc_views(n, out)
    if not n then return end
    if n.type == "leaf" and n.views then
      for _, v in ipairs(n.views) do
        if v.doc and v ~= self and not (v.sessions and v.scroll_to_end) then
          table.insert(out, v)
        end
      end
    end
    if n.a then collect_doc_views(n.a, out) end
    if n.b then collect_doc_views(n.b, out) end
  end

  local doc_views = {}
  if core.root_view and core.root_view.root_node then
    collect_doc_views(core.root_view.root_node, doc_views)
  end

  local doc = nil
  if hint_file then
    local norm_hint = hint_file:gsub("\\", "/"):lower()
    local base_hint = norm_hint:match("([^/]+)$") or norm_hint
    for _, v in ipairs(doc_views) do
      local df = (v.doc.abs_filename or v.doc.filename or ""):gsub("\\", "/"):lower()
      if df:sub(-#norm_hint) == norm_hint or (df:match("([^/]+)$") or "") == base_hint then
        doc = v.doc
        break
      end
    end
    if not doc then
      local cand = hint_file
      if not system.get_file_info(cand) and core.project_dir then
        cand = core.project_dir .. PATHSEP .. hint_file:gsub("/", PATHSEP)
      end
      if cand and system.get_file_info(cand) then
        local ok_open, opened = pcall(core.open_doc, cand)
        if ok_open and opened then
          core.root_view:open_doc(opened)
          doc = opened
        end
      end
    end
  end

  if not doc then
    if core.active_view and core.active_view.doc then
      doc = core.active_view.doc
    elseif core.root_view and core.root_view.get_primary_node then
      local pnode = core.root_view:get_primary_node()
      if pnode and pnode.active_view and pnode.active_view.doc then
        doc = pnode.active_view.doc
      end
    end
    if not doc and #doc_views > 0 then
      doc = doc_views[1].doc
    end
  end

  if not doc then
    system.set_clipboard(raw_code or "")
    core.log("[Aether] No open file matched — snippet copied to clipboard.")
    return false
  end

  local l_low = (lang or ""):lower()
  if (l_low == "diff" or l_low == "patch") and type(raw_code) == "string" then
    -- Apply contiguous -/+ block cleanly if context matches
    local old_lines, new_lines = {}, {}
    local start_hint = tonumber(raw_code:match("@@%s*%-(%d+)")) or 1
    for line in (raw_code:gsub("\r\n", "\n") .. "\n"):gmatch("([^\n]*)\n") do
      local pfx = line:sub(1, 1)
      if pfx == "-" and line:sub(1, 3) ~= "---" then
        table.insert(old_lines, line:sub(2))
      elseif pfx == "+" and line:sub(1, 3) ~= "+++" then
        table.insert(new_lines, line:sub(2))
      elseif pfx == " " then
        table.insert(old_lines, line:sub(2))
        table.insert(new_lines, line:sub(2))
      end
    end
    if #old_lines > 0 then
      local match_at = nil
      local max_start = math.max(1, #doc.lines - #old_lines + 1)
      local best_dist = math.huge
      for i = 1, max_start do
        local ok_m = true
        for j = 1, #old_lines do
          local dl = (doc.lines[i + j - 1] or ""):gsub("\r?\n$", "")
          if dl ~= old_lines[j] then ok_m = false; break end
        end
        if ok_m and math.abs(i - start_hint) < best_dist then
          best_dist = math.abs(i - start_hint)
          match_at = i
        end
      end
      if match_at then
        local end_line = match_at + #old_lines - 1
        local end_col = #(doc.lines[end_line] or "")
        doc:remove(match_at, 1, end_line, end_col)
        local rep = table.concat(new_lines, "\n") .. "\n"
        doc:insert(match_at, 1, rep)
        doc:set_selection(match_at, 1, match_at, 1)
        core.log(string.format("[Aether] Applied diff patch into %s (line %d).", doc.filename or "file", match_at))
        core.redraw = true
        return true
      end
    end
    system.set_clipboard(raw_code)
    core.warn("%s", "[Aether] Diff context did not match active file — copied patch to clipboard.")
    return false
  end

  local line1, col1, line2, col2 = doc:get_selection(true)
  local has_sel = (line1 ~= line2) or (col1 ~= col2)
  if not has_sel and hint_line and hint_line >= 1 and hint_line <= #doc.lines then
    line1, col1, line2, col2 = hint_line, 1, hint_line, 1
    doc:set_selection(line1, col1, line2, col2)
  end

  if line1 ~= line2 or col1 ~= col2 then
    doc:remove(line1, col1, line2, col2)
  end
  local text_to_ins = (raw_code or ""):gsub("\r\n", "\n")
  doc:insert(line1, col1, text_to_ins)

  -- Advance cursor to end of inserted text
  local end_l, end_c = line1, col1
  local nl_count = 0
  local last_nl_pos = 0
  for pos in text_to_ins:gmatch("()\n") do
    nl_count = nl_count + 1
    last_nl_pos = pos
  end
  if nl_count == 0 then
    end_c = col1 + #text_to_ins
  else
    end_l = line1 + nl_count
    end_c = (#text_to_ins - last_nl_pos) + 1
  end
  doc:set_selection(end_l, end_c, end_l, end_c)

  local fname = (doc.filename or "document"):match("([^\\/]+)$") or "document"
  core.log(string.format("[Aether] Applied fix into %s (line %d).", fname, line1))
  core.redraw = true
  return true
end

-- Draw the adaptive 1-or-2-row sidebar header and return updated cur_y.
function AGView:_draw_header(x, cur_y, w, P)
  local sf   = style.font
  local fh2  = sf:get_height()   -- text height used for pills, badge, and status
  local accent_w = 3 * SCALE
  local ipad = accent_w + 9 * SCALE  -- left inner padding

  if not config.ai_sidebar.detected_list then
    config.ai_sidebar.detected_list = AI_TOOLS.get_detected(config.ai_sidebar.detected)
  end
  local det_list = config.ai_sidebar.detected_list or {}
  local active_id = config.ai_sidebar.active_tool or "agy"
  self._tool_picker_rects = {}

  -- Measure status & guardrail badge widths BEFORE sizing the tool pills
  local cur_elapsed = system.get_time() - (self:state()._chat_start_time or system.get_time())
  local status_str = self:state().status == "running"
    and string.format("%.1fs...", cur_elapsed)
    or  self:state().status == "error" and "error"
    or  "ready"
  local acol = self:state().status == "running" and _COLOR_CACHE_19
            or self:state().status == "error"   and _COLOR_CACHE_1
            or _COLOR_CACHE_16
  local scol = self:state().status == "running" and { acol[1], acol[2], acol[3], 210 }
            or self:state().status == "error"   and P.dot_err
            or P.fg_muted
  local status_tw = sf:get_width(status_str)
  local status_draw_x = x + w - status_tw - 8 * SCALE

  local g_status = "🛡️ Safe"
  local g_col = P.fg_muted
  if core.guardrails then
    if core.guardrails.circuit_tripped then
      g_status = "⚠️ Tripped"
      g_col = P.dot_err
    elseif config.guardrails and config.guardrails.plugin_dev_mode then
      g_status = "🛡️ Dev"
      g_col = P.fg_accent
    end
  end
  local g_w = measure_text_emoji(sf, g_status)
  local g_gap = 10 * SCALE
  local g_x = status_draw_x - g_w - g_gap

  local ai_undo_mod = core.ai_undo
  local active_cp = ai_undo_mod and ai_undo_mod.latest_active_checkpoint and ai_undo_mod.latest_active_checkpoint()
  local has_any_cp = ai_undo_mod and ai_undo_mod.checkpoints and #ai_undo_mod.checkpoints > 0
  local u_lbl = active_cp and "↩ Undo" or (has_any_cp and "↩ Diffs" or nil)
  local u_w = u_lbl and (measure_text_emoji(sf, u_lbl) + 10 * SCALE) or 0
  local u_gap = u_lbl and (6 * SCALE) or 0
  local u_x = u_lbl and (g_x - u_w - u_gap) or g_x

  local seg_x = x + ipad
  local seg_h = math.max(22 * SCALE, fh2 + 8 * SCALE)
  local add_w = math.max(22 * SCALE, sf:get_width("+") + 14 * SCALE)
  local add_gap = 5 * SCALE
  local badge_clear_gap = 10 * SCALE

  local max_visible_tools = 4
  local num_segs = math.min(#det_list, max_visible_tools)
  if num_segs == 0 then num_segs = 1 end

  local min_seg_w = 34 * SCALE
  local single_row_pills_avail = (u_x - badge_clear_gap) - seg_x - add_gap - add_w
  local two_rows = (single_row_pills_avail < num_segs * min_seg_w)

  local top_pad = 6 * SCALE
  local row_gap = 6 * SCALE
  local right_h_two = math.max(18 * SCALE, fh2 + 4 * SCALE)
  local hdr_h = two_rows
    and (top_pad + seg_h + row_gap + right_h_two + top_pad)
    or  math.max(36 * SCALE, seg_h + 14 * SCALE)

  renderer.draw_rect(x, cur_y, w, hdr_h, P.bg_darker)
  renderer.draw_rect(x, cur_y + hdr_h - 1, w, 1, P.border)

  -- Left status-colored accent strip
  renderer.draw_rect(x, cur_y, accent_w, hdr_h, acol)

  local row1_y = two_rows and (cur_y + top_pad) or (cur_y + math.floor((hdr_h - seg_h) / 2))
  local row2_y = row1_y + seg_h + row_gap
  local right_y = two_rows and row2_y or row1_y
  local right_h = two_rows and right_h_two or seg_h

  local pills_avail_w = two_rows
    and math.max(40 * SCALE, (x + w - 8 * SCALE) - seg_x - add_gap - add_w)
    or  single_row_pills_avail
  local seg_w = math.max(26 * SCALE, math.min(58 * SCALE, math.floor(pills_avail_w / num_segs)))
  local total_pill_w = num_segs * seg_w

  local seg_y = row1_y
  local max_pills_right = two_rows and (x + w - 8 * SCALE) or (u_x - badge_clear_gap)
  local max_pills_w = math.max(10 * SCALE, max_pills_right - seg_x)

  core.push_clip_rect(seg_x, seg_y, max_pills_w, seg_h + 2 * SCALE)
  renderer.draw_rect(seg_x, seg_y, total_pill_w, seg_h, P.bg_input)
  draw_rect_outline(seg_x, seg_y, total_pill_w, seg_h, P.border)

  -- Draw segments (clamped strictly inside max_pills_right so pills/+ never overlap badge/status)
  local clip_right = seg_x + max_pills_w
  for i=1, num_segs do
    local t = det_list[i] or { id="agy", name="Aether", short="AET" }
    local sx = seg_x + (i-1) * seg_w
    local is_sel = (t.id == active_id)
    local is_hov = (self.hover_tool_idx == i)

    if is_sel then
      renderer.draw_rect(sx, seg_y, seg_w, seg_h, P.bg_btn_hl)
      renderer.draw_rect(sx, seg_y, seg_w, 1 * SCALE, P.fg_accent)
    elseif is_hov then
      renderer.draw_rect(sx, seg_y, seg_w, seg_h, P.bg_btn)
    end

    if i < num_segs then
      renderer.draw_rect(sx + seg_w - 1, seg_y, 1, seg_h, P.border)
    end

    local lbl = t.short or t.id
    local lbl_col = is_sel and P.fg_accent or P.fg_muted
    local lbl_w = sf:get_width(lbl)
    if lbl_w > seg_w - 4 * SCALE then
      lbl = lbl:sub(1, 1) .. ".."
      lbl_w = sf:get_width(lbl)
    end

    renderer.draw_text(sf, lbl, sx + math.floor((seg_w - lbl_w)/2), seg_y + math.floor((seg_h - fh2)/2), lbl_col)

    local rw_clipped = math.min(sx + seg_w, clip_right) - sx
    if rw_clipped > 0 then
      table.insert(self._tool_picker_rects, { x=sx, y=seg_y, w=rw_clipped, h=seg_h, idx=i })
    end
  end

  -- Draw "+" add custom tool button
  local add_x = seg_x + total_pill_w + add_gap
  local add_hov = (self.hover_tool_idx == #det_list + 1)
  local add_col = add_hov and P.fg_accent or P.fg_muted
  local add_bg  = add_hov and P.bg_btn_hl or P.bg_input
  local add_w_clipped = math.min(add_x + add_w, clip_right) - add_x
  if add_w_clipped > 0 then
    renderer.draw_rect(add_x, seg_y, add_w_clipped, seg_h, add_bg)
    draw_rect_outline(add_x, seg_y, add_w_clipped, seg_h, add_hov and P.fg_accent or P.border)
    local plus_w = sf:get_width("+")
    renderer.draw_text(sf, "+", add_x + math.floor((add_w - plus_w) / 2), seg_y + math.floor((seg_h - fh2)/2), add_col)
    table.insert(self._tool_picker_rects, { x=add_x, y=seg_y, w=add_w_clipped, h=seg_h, idx=#det_list + 1, is_add=true })
  end
  core.pop_clip_rect()

  -- ── Right HUD: guardrail badge + status text ─────────────────────────
  local text_y = right_y + math.floor((right_h - fh2) / 2)
  renderer.draw_rect(status_draw_x - 4 * SCALE, right_y, status_tw + 12 * SCALE, right_h, P.bg_darker)
  renderer.draw_text(sf, status_str, status_draw_x, text_y, scol)

  if g_x >= seg_x + 4 * SCALE then
    draw_text_emoji(sf, g_status, g_x, text_y, g_col)
    self._guardrail_badge_rect = { x = g_x - 4 * SCALE, y = right_y, w = g_w + 8 * SCALE, h = right_h }
  else
    self._guardrail_badge_rect = nil
  end
  if u_lbl and u_x >= seg_x + 4 * SCALE then
    local u_hov = self.hover_header_undo
    local u_col = active_cp and (style.warn or P.fg_accent) or P.fg_muted
    renderer.draw_rect(u_x, right_y + 1 * SCALE, u_w, right_h - 2 * SCALE, u_hov and P.bg_btn_hl or P.bg_btn)
    draw_rect_outline(u_x, right_y + 1 * SCALE, u_w, right_h - 2 * SCALE, u_hov and u_col or P.border)
    draw_text_emoji(sf, u_lbl, u_x + 5 * SCALE, text_y, u_col)
    self._header_undo_rect = { x = u_x, y = right_y, w = u_w, h = right_h, active_cp = active_cp }
  else
    self._header_undo_rect = nil
  end

  return cur_y + hdr_h
end

-- Draw empty-state hero title, active model badge, and interactive starter cards.
-- Returns total content height so short viewports can scroll cleanly.
function AGView:_draw_empty_state(P, x, pad, w, chat_top, chat_bot, chat_h)
  local center_y = chat_top + math.max(14 * SCALE, math.floor(chat_h * 0.08)) - self:state().scroll_y
  local bf = style.big_font or style.font
  local sf = style.font
  local desc_f = style.small_font or sf
  local sel_name = self:_active_model() or "Default"

  -- 1. Hero Title with accent icon
  local title = "✦ Aether AI"
  local tw_title = bf:get_width(title)
  local tx = x + math.max(pad, math.floor((w - tw_title) / 2))
  draw_text_emoji(bf, title, tx, center_y, P.fg_accent)
  center_y = center_y + bf:get_height() + 4 * SCALE

  -- 2. Subtitle with active model pill
  local sub = truncate_text(sf, "Ready to assist • [" .. sel_name .. "]", math.max(80 * SCALE, w - 2 * pad))
  local sw = sf:get_width(sub)
  local sx = x + math.max(pad, math.floor((w - sw) / 2))
  renderer.draw_text(sf, sub, sx, center_y, P.fg_muted)
  center_y = center_y + sf:get_height() + 16 * SCALE

  -- 3. Prompt Starter Cards (Interactive)
  local starters = {
    { icon = "✦", title = "Explain Active Code", prompt = "/explain", desc = "Walkthrough architecture & logic" },
    { icon = "⚡", title = "Find Bugs & Edge Cases", prompt = "Analyze the open file for bugs, edge cases, and performance bottlenecks.", desc = "Static sanity & security check" },
    { icon = "🧪", title = "Generate Unit Tests", prompt = "Write comprehensive unit tests for the functions in this file.", desc = "Coverage & regression mocks" },
    { icon = "🛠", title = "Suggest Clean Refactor", prompt = "Suggest a clean, modular refactoring to improve readability and structure.", desc = "Simplify & modernize code" },
  }

  local sf_h = sf:get_height()
  local df_h = desc_f:get_height()
  local pad_v = math.floor(7 * SCALE)
  local text_gap = math.floor(3 * SCALE)
  local card_w = math.max(120 * SCALE, math.min(w - 2 * pad - 6 * SCALE, 400 * SCALE))
  local card_h = math.max(math.floor(46 * SCALE), pad_v * 2 + sf_h + text_gap + df_h)
  local card_gap = math.floor(8 * SCALE)
  local card_x = x + math.floor((w - card_w) / 2)
  local icon_slot_w = math.floor(24 * SCALE)
  local text_x = card_x + math.floor(12 * SCALE) + icon_slot_w
  local chevron_w = math.floor(16 * SCALE)
  local text_max_w = math.max(40 * SCALE, (card_x + card_w - math.floor(10 * SCALE) - chevron_w) - text_x)

  for c_i, st in ipairs(starters) do
    local cy = center_y + (c_i - 1) * (card_h + card_gap)
    local is_hov = (self.hover_starter_idx == c_i)
    local c_bg = is_hov and P.bg_btn_hl or P.bg_btn
    local border_col = is_hov and P.fg_accent or P.border

    -- Card Background & Outline
    renderer.draw_rect(card_x, cy, card_w, card_h, c_bg)
    draw_rect_outline(card_x, cy, card_w, card_h, border_col)

    -- Left Accent Bar (subtle tint at rest, crisp accent on hover)
    local pip_col = is_hov and P.fg_accent or { P.fg_accent[1], P.fg_accent[2], P.fg_accent[3], 95 }
    renderer.draw_rect(card_x, cy, 3 * SCALE, card_h, pip_col)

    -- Centered Emoji / Symbol Icon
    local icon_x = card_x + math.floor(11 * SCALE)
    local icon_y = cy + math.floor((card_h - sf_h) / 2)
    draw_text_emoji(sf, st.icon, icon_x, icon_y, is_hov and P.fg_accent or P.fg_muted)

    -- Clipped Title + Description (guaranteed inside card bounds)
    local title_y = cy + pad_v
    local desc_y = title_y + sf_h + text_gap
    local disp_title = truncate_text(sf, st.title, text_max_w)
    local disp_desc = truncate_text(desc_f, st.desc, text_max_w)
    core.push_clip_rect(text_x, cy + 1, text_max_w, card_h - 2)
    renderer.draw_text(sf, disp_title, text_x, title_y, is_hov and P.fg_accent or P.fg)
    renderer.draw_text(desc_f, disp_desc, text_x, desc_y, P.fg_muted)
    core.pop_clip_rect()

    -- Subtle Right Chevron on Hover
    if is_hov then
      renderer.draw_text(sf, "›", card_x + card_w - chevron_w, cy + math.floor((card_h - sf_h) / 2), P.fg_accent)
    end

    local cy_top = math.max(chat_top, cy)
    local cy_bot = math.min(chat_bot, cy + card_h)
    if cy_bot > cy_top then
      table.insert(self._starter_card_rects, {
        x = card_x, y = cy_top, w = card_w, h = cy_bot - cy_top, prompt = st.prompt, idx = c_i
      })
    end
  end

  -- Bottom hint with concise @ instruction (bounded cleanly inside panel width)
  local hint_avail = math.max(80 * SCALE, w - 2 * pad)
  local hint = truncate_text(sf, "Type /help for slash commands • @ to mention files", hint_avail)
  local hw = sf:get_width(hint)
  local hx = x + math.max(pad, math.floor((w - hw) / 2))
  local hy = center_y + #starters * (card_h + card_gap) + 14 * SCALE
  renderer.draw_text(sf, hint, hx, hy, P.fg_dim)

  local hint_at = truncate_text(desc_f, "Tip: Type '@' (e.g. @main.lua) to include code directly in your prompt", hint_avail)
  local hw_at = desc_f:get_width(hint_at)
  local hx_at = x + math.max(pad, math.floor((w - hw_at) / 2))
  local hy_at = hy + sf_h + 4 * SCALE
  renderer.draw_text(desc_f, hint_at, hx_at, hy_at, P.fg_muted)

  return (hy_at + df_h + 12 * SCALE) - (chat_top - self:state().scroll_y)
end

function AGView:draw()
  if self.size.x < 4 then return end

  -- Recompute the full palette from the active theme every frame
  local P = get_palette()

  local x, y = self.position.x, self.position.y
  local actual_w, h = self.size.x, self.size.y

  -- During toggle slide-in/slide-out sliver frames, skip full layout/chat rendering cleanly
  if actual_w < 24 * SCALE then
    renderer.draw_rect(x, y, actual_w, h, P.bg)
    renderer.draw_rect(x, y, 1, h, P.border)
    return
  end
  -- Keep internal layout fixed at target_size during slide animations so text/pills/chips don't re-wrap every frame
  local w = (self._toggle_anim and self.target_size and self.target_size > actual_w) and self.target_size or actual_w
  local pad   = 10 * SCALE
  local cur_y = y
  self._hitl_rects = {}
  self._gen_img_rects = {}

  -- ── Full background ─────────────────────────────────────────────────────────
  renderer.draw_rect(x, y, actual_w, h, P.bg)
  -- Left border (panel is on the right side)
  renderer.draw_rect(x, y, 1, h, P.border)

  cur_y = self:_draw_header(x, cur_y, w, P)

  -- ═══════════════════════════════════════════════════════════════════
  -- QUICK ACTION PILLS (Sleek Borderless Chips)
  -- Conditionally rendered: hidden in empty state (where starter cards appear),
  -- visible when messages are present so quick action buttons never disappear.
  -- ═══════════════════════════════════════════════════════════════════
  self._quick_action_rects = {}
  local has_chat_messages = #self:state().sessions > 0
  if has_chat_messages then
    local pill_h    = 28 * SCALE
    local pill_gap  = 6 * SCALE
    local n         = #config.antigravity.actions
    local pill_w    = math.floor((w - 2 * pad - (n - 1) * pill_gap) / n)
    local pills_top = cur_y + 4 * SCALE

    for i, act in ipairs(config.antigravity.actions) do
      local bx = x + pad + (i - 1) * (pill_w + pill_gap)
      local by = pills_top
      local hl = (self.hover_btn == i)

      -- Semi-transparent resting state, solid accent tint on hover
      local p_bg = hl and P.bg_btn_hl or { P.bg_input[1], P.bg_input[2], P.bg_input[3], 120 }
      renderer.draw_rect(bx, by, pill_w, pill_h, p_bg)
      draw_rect_outline(bx, by, pill_w, pill_h, hl and P.fg_accent or { P.border[1], P.border[2], P.border[3], 120 })

      -- Bottom highlight on hover
      if hl then
        renderer.draw_rect(bx, by + pill_h - 2 * SCALE, pill_w, 2 * SCALE, P.fg_accent)
      end

      local label_w = style.font:get_width(act.short)
      renderer.draw_text(style.font, act.short,
        bx + math.floor((pill_w - label_w) / 2),
        by + math.floor((pill_h - style.font:get_height()) / 2),
        hl and P.fg_accent or P.fg_muted)

      table.insert(self._quick_action_rects, { x = bx, y = by, w = pill_w, h = pill_h, idx = i })
    end
    cur_y = pills_top + pill_h + 12 * SCALE

    -- Divider
    renderer.draw_rect(x + pad, cur_y, w - 2*pad, 1, P.border)
    cur_y = cur_y + 8 * SCALE
  end

  -- ═══════════════════════════════════════════════════════════════════
  -- COMPOSER (Floating Input Area)
  -- ═══════════════════════════════════════════════════════════════════
  local font     = style.font
  local lh       = font:get_height() + 3 * SCALE
  local is_running = self:state().process ~= nil

  local raw_input = self:state().input or ""
  local inp_w = w - 2 * pad
  local c_pad = 8 * SCALE
  local max_text_w = inp_w - 2 * c_pad
  -- Cache wrap_input_lines: expensive per-frame call, only redo if text or width changed
  local st = self:state()
  if st._vl_text ~= raw_input or st._vl_w ~= max_text_w then
    st._vl_text   = raw_input
    st._vl_w      = max_text_w
    st._vl_cache  = wrap_input_lines(raw_input, font, max_text_w)
  end
  local visual_lines = st._vl_cache
  local cur_line, cur_col = get_cursor_visual_line_col(visual_lines, raw_input, st.cursor)
  local num_lines = #visual_lines

  local text_h = math.max(1, num_lines) * lh
  local min_text_h = 1 * lh
  local max_text_h = 160 * SCALE - 30 * SCALE
  text_h = math.max(min_text_h, math.min(max_text_h, text_h))
  
  local small_q_font = style.small_font
  if not small_q_font then
    small_q_font = style.font:copy(12 * SCALE)
    style.small_font = small_q_font
  end

  local att_list = st.attached_items or {}
  self._attach_chip_rects = {}
  self._attach_chip_del_rects = {}
  local chip_font = small_q_font
  local chip_h = 22 * SCALE
  local chip_gap_x = 5 * SCALE
  local chip_gap_y = 4 * SCALE
  local chip_pad_x = 7 * SCALE
  local chip_del_w = 14 * SCALE
  local chip_rows_layout = {}
  local chips_h = 0

  if #att_list > 0 then
    local cur_row = {}
    local row_w = 0
    local max_row_w = math.max(80 * SCALE, inp_w - 2 * c_pad)
    for ai, item in ipairs(att_list) do
      local icon_lbl = (item.kind == "dir") and "📁 " or ((item.source == "tab" or item.kind == "buffer") and "🔖 " or "📄 ")
      local suffix = (item.kind == "dir" and item.file_count) and string.format(" (%d)", item.file_count) or ""
      local max_name_w = math.max(50 * SCALE, max_row_w - 48 * SCALE)
      local raw_nm = (item.name or "item") .. suffix
      local disp_nm = truncate_text(chip_font, icon_lbl .. raw_nm, max_name_w)
      local cw = chip_pad_x + chip_font:get_width(disp_nm) + 4 * SCALE + chip_del_w + 4 * SCALE
      cw = math.min(max_row_w, cw)
      if #cur_row > 0 and (row_w + chip_gap_x + cw) > max_row_w then
        table.insert(chip_rows_layout, cur_row)
        cur_row = {}
        row_w = 0
      end
      table.insert(cur_row, { idx = ai, item = item, label = disp_nm, w = cw })
      row_w = row_w + ((#cur_row > 1) and chip_gap_x or 0) + cw
    end
    if #cur_row > 0 then
      table.insert(chip_rows_layout, cur_row)
    end
    local vis_chip_rows = math.min(#chip_rows_layout, 3)
    chips_h = vis_chip_rows * chip_h + math.max(0, vis_chip_rows - 1) * chip_gap_y + 8 * SCALE
  end

  local action_row_h = 28 * SCALE
  local input_h = chips_h + text_h + action_row_h + 2 * c_pad
  local composer_bottom = y + h - pad
  local inp_x = x + pad
  local inp_y = composer_bottom - input_h
  self._composer_rect = { x = inp_x, y = inp_y, w = inp_w, h = input_h }

  -- Message Queue Strip (drawn right above the composer when messages are waiting)
  self._queue_run_rects = {}
  self._queue_del_rects = {}
  local q_list = st.message_queue or {}
  local q_total_h = 0
  if #q_list > 0 then
    local q_max_vis = math.min(#q_list, 4)
    local q_row_h   = 24 * SCALE
    local q_gap     = 4 * SCALE
    local q_hdr_h   = 18 * SCALE
    q_total_h = q_hdr_h + q_max_vis * q_row_h + (q_max_vis - 1) * q_gap + 8 * SCALE
    local q_y = inp_y - q_total_h - 6 * SCALE

    renderer.draw_rect(inp_x, q_y, inp_w, q_total_h, P.bg_darker)
    draw_rect_outline(inp_x, q_y, inp_w, q_total_h, P.border)

    local is_paused = (not is_running) and (st.stopped_by_user or st.status == "error")
    local hdr_txt = is_paused
      and string.format("Queue Paused (%d) — click bolt to run top/selected", #q_list)
      or string.format("Queue (%d) — #1 runs next (bolt = run now)", #q_list)
    if #q_list > q_max_vis then
      hdr_txt = is_paused
        and string.format("Queue Paused (%d, showing %d) — click bolt to run", #q_list, q_max_vis)
        or string.format("Queue (%d, showing %d) — #1 runs next", #q_list, q_max_vis)
    end
    renderer.draw_text(small_q_font, hdr_txt, inp_x + 8 * SCALE, q_y + 3 * SCALE, is_paused and { common.color "#FABD2F" } or P.fg_muted)

    local row_y = q_y + q_hdr_h + 2 * SCALE
    local icon_f = style.icon_font or small_q_font
    local run_glyph = "\u{f0e7}"
    local del_glyph = "\u{f00d}"
    for qi = 1, q_max_vis do
      local q_item = q_list[qi]
      local rx = inp_x + 4 * SCALE
      local rw = inp_w - 8 * SCALE

      renderer.draw_rect(rx, row_y, rw, q_row_h, P.bg_btn)
      renderer.draw_rect(rx, row_y, 2 * SCALE, q_row_h, P.fg_accent)
      draw_rect_outline(rx, row_y, rw, q_row_h, { P.border[1], P.border[2], P.border[3], 120 })

      local del_w = 20 * SCALE
      local btn_h = 18 * SCALE
      local by = row_y + math.floor((q_row_h - btn_h) / 2)
      local del_x = rx + rw - 4 * SCALE - del_w
      local run_w = 22 * SCALE
      local run_x = del_x - 4 * SCALE - run_w

      local is_hov_run = (self.hover_queue_run_idx == qi)
      local is_hov_del = (self.hover_queue_del_idx == qi)

      renderer.draw_rect(run_x, by, run_w, btn_h, is_hov_run and P.bg_btn_hl or P.bg_input)
      draw_rect_outline(run_x, by, run_w, btn_h, is_hov_run and P.fg_accent or P.border)
      local r_col = is_hov_run and P.fg_accent or P.fg
      renderer.draw_text(icon_f, run_glyph,
        run_x + math.floor((run_w - icon_f:get_width(run_glyph)) / 2),
        by + math.floor((btn_h - icon_f:get_height()) / 2),
        r_col)
      table.insert(self._queue_run_rects, { x = run_x, y = by, w = run_w, h = btn_h, idx = qi })

      renderer.draw_rect(del_x, by, del_w, btn_h, is_hov_del and _COLOR_CACHE_5 or P.bg_input)
      draw_rect_outline(del_x, by, del_w, btn_h, is_hov_del and _COLOR_CACHE_12 or P.border)
      renderer.draw_text(icon_f, del_glyph,
        del_x + math.floor((del_w - icon_f:get_width(del_glyph)) / 2),
        by + math.floor((btn_h - icon_f:get_height()) / 2),
        is_hov_del and _COLOR_CACHE_12 or P.fg_muted)
      table.insert(self._queue_del_rects, { x = del_x, y = by, w = del_w, h = btn_h, idx = qi })

      local idx_lbl = (qi == 1) and "#1 NEXT" or string.format("#%d", qi)
      local idx_x = rx + 6 * SCALE
      local text_y = row_y + math.floor((q_row_h - small_q_font:get_height()) / 2)
      renderer.draw_text(small_q_font, idx_lbl, idx_x, text_y, (qi == 1) and P.fg_accent or P.fg_muted)

      local preview_x = idx_x + small_q_font:get_width(idx_lbl) + 6 * SCALE
      local preview_max_w = math.max(20 * SCALE, run_x - preview_x - 6 * SCALE)
      local flat_txt = (q_item.text or ""):gsub("[\r\n]+", " ")
      local disp_txt = truncate_text(small_q_font, flat_txt, preview_max_w)
      renderer.draw_text(small_q_font, disp_txt, preview_x, text_y, P.fg)

      row_y = row_y + q_row_h + q_gap
    end
  end

  -- On-demand /plan live collapsible checklist strip (0 px when no plan is active!)
  local plan_total_h = 0
  self._plan_btns = {}
  local active_plan = self:state().plan
  if active_plan and active_plan.steps then
    local pf = style.small_font or style.font
    local ph_hdr = math.floor(24 * SCALE)
    local p_row_h = math.floor(pf:get_height() + 6 * SCALE)
    local vis_steps = active_plan.collapsed and 0 or math.min(#active_plan.steps, 6)
    plan_total_h = ph_hdr + (vis_steps > 0 and (vis_steps * p_row_h + 6 * SCALE) or 0)
    local plan_y = inp_y - (q_total_h > 0 and (q_total_h + 6 * SCALE) or 0) - plan_total_h - 6 * SCALE

    renderer.draw_rect(inp_x, plan_y, inp_w, plan_total_h, P.bg_darker)
    draw_rect_outline(inp_x, plan_y, inp_w, plan_total_h, active_plan.phase == "running" and P.fg_accent or P.border)

    local done_n = 0
    for _, st in ipairs(active_plan.steps) do
      if st.status == "done" or st.status == "skipped" then done_n = done_n + 1 end
    end
    local chev = active_plan.collapsed and "▸ " or "▾ "
    local phase_lbl
    if active_plan.phase == "planning" then phase_lbl = "Planning..."
    elseif active_plan.phase == "ready" then phase_lbl = string.format("Plan ready · %d steps", #active_plan.steps)
    elseif active_plan.phase == "done" then phase_lbl = string.format("Plan done · %d/%d", done_n, #active_plan.steps)
    elseif active_plan.phase == "paused" then phase_lbl = string.format("Plan paused · %d/%d", done_n, #active_plan.steps)
    else phase_lbl = string.format("Plan %d/%d", done_n, #active_plan.steps)
    end

    -- Right-side compact control buttons
    local pbx = inp_x + inp_w - 6 * SCALE
    local function add_pbtn(id, lbl, col)
      local bw = pf:get_width(lbl) + 12 * SCALE
      local bh = math.floor(18 * SCALE)
      pbx = pbx - bw
      local by = plan_y + math.floor((ph_hdr - bh) / 2)
      renderer.draw_rect(pbx, by, bw, bh, P.bg_input)
      draw_rect_outline(pbx, by, bw, bh, col or P.border)
      renderer.draw_text(pf, lbl, pbx + 6 * SCALE, by + math.floor((bh - pf:get_height()) / 2), col or P.fg)
      self._plan_btns[id] = { x = pbx, y = by, w = bw, h = bh }
      pbx = pbx - 4 * SCALE
    end
    add_pbtn("clear", "✕", P.fg_muted)
    if active_plan.phase == "ready" then
      add_pbtn("run", "▶ Run", _COLOR_CACHE_15)
    elseif active_plan.phase == "running" then
      add_pbtn("skip", "Skip", P.fg_muted)
      add_pbtn("pause", "Pause", P.fg_accent)
    elseif active_plan.phase == "paused" then
      add_pbtn("skip", "Skip", P.fg_muted)
      add_pbtn("run", "▶ Resume", _COLOR_CACHE_15)
    end

    local hdr_text = truncate_text(pf, chev .. phase_lbl, math.max(30 * SCALE, pbx - (inp_x + 8 * SCALE)))
    renderer.draw_text(pf, hdr_text, inp_x + 8 * SCALE, plan_y + math.floor((ph_hdr - pf:get_height()) / 2), P.fg_accent)
    self._plan_btns["toggle"] = { x = inp_x, y = plan_y, w = math.max(20, pbx - inp_x), h = ph_hdr }

    if vis_steps > 0 then
      renderer.draw_rect(inp_x, plan_y + ph_hdr - 1, inp_w, 1, P.border)
      local sy = plan_y + ph_hdr + 3 * SCALE
      local start_s = math.max(1, math.min(active_plan.current_idx - 2, #active_plan.steps - vis_steps + 1))
      if active_plan.current_idx == 0 then start_s = 1 end
      for si = start_s, math.min(#active_plan.steps, start_s + vis_steps - 1) do
        local st = active_plan.steps[si]
        local icon, icol = "○ ", P.fg_muted
        if st.status == "in_progress" then icon, icol = "● ", P.fg_accent
        elseif st.status == "done" then icon, icol = "✓ ", _COLOR_CACHE_15
        elseif st.status == "failed" then icon, icol = "✗ ", _COLOR_CACHE_14
        elseif st.status == "skipped" then icon, icol = "– ", P.fg_muted
        end
        local line_txt = truncate_text(pf, icon .. st.id .. ". " .. st.title, inp_w - 16 * SCALE)
        renderer.draw_text(pf, line_txt, inp_x + 8 * SCALE, sy + math.floor((p_row_h - pf:get_height()) / 2), icol)
        sy = sy + p_row_h
      end
    end
  end

  -- Live Stall / Cold-Start Loader Banner (0 px when healthy & idle, 60fps wall-clock smooth)
  local stall_total_h = 0
  self._stall_btns = {}
  local now_st = system.get_time()
  local stall_info = self:_get_stall_info(now_st)
  if stall_info then
    local sf = style.small_font or style.font
    stall_total_h = math.floor(26 * SCALE)
    local stack_off = (q_total_h > 0 and (q_total_h + 6 * SCALE) or 0) + (plan_total_h > 0 and (plan_total_h + 6 * SCALE) or 0)
    local st_y = inp_y - stack_off - stall_total_h - 6 * SCALE
    local accent_c = stall_info.is_stall and { 250, 189, 47 } or P.fg_accent
    local pulse_s = (math.sin(now_st * 3.2) + 1) * 0.5
    local bg_tint = stall_info.is_stall
      and { 52, 42, 20, math.floor(218 + 26 * pulse_s) }
      or P.bg_darker
    renderer.draw_rect(inp_x, st_y, inp_w, stall_total_h, bg_tint)
    draw_rect_outline(inp_x, st_y, inp_w, stall_total_h, { accent_c[1], accent_c[2], accent_c[3], math.floor(125 + 95 * pulse_s) })

    -- Buttery Material/VS Code-style indeterminate sweep bar along top edge (eased in/out, soft tail)
    local bar_h = math.max(2, math.floor(2 * SCALE))
    local bar_w = math.max(32 * SCALE, math.floor(inp_w * 0.34))
    local cycle = (now_st % 1.45) / 1.45
    local eased = (cycle < 0.5)
      and (4 * cycle * cycle * cycle)
      or (1 - ((-2 * cycle + 2) ^ 3) / 2)
    local start_x = inp_x - bar_w
    local end_x = inp_x + inp_w
    local bar_x = start_x + (end_x - start_x) * eased
    core.push_clip_rect(inp_x, st_y, inp_w, bar_h)
    renderer.draw_rect(inp_x, st_y, inp_w, bar_h, { accent_c[1], accent_c[2], accent_c[3], 32 })
    local tail_w = math.floor(bar_w * 0.45)
    local core_w = math.floor(bar_w * 0.55)
    renderer.draw_rect(bar_x - tail_w * 0.55, st_y, tail_w, bar_h, { accent_c[1], accent_c[2], accent_c[3], 70 })
    renderer.draw_rect(bar_x, st_y, bar_w, bar_h, { accent_c[1], accent_c[2], accent_c[3], 150 })
    renderer.draw_rect(bar_x + bar_w - core_w, st_y, core_w, bar_h, { accent_c[1], accent_c[2], accent_c[3], 245 })
    core.pop_clip_rect()

    -- Action buttons on the right
    local sbx = inp_x + inp_w - 6 * SCALE
    local actions = stall_info.actions or {}
    for ai = #actions, 1, -1 do
      local act = actions[ai]
      local bw = sf:get_width(act.label) + 12 * SCALE
      local bh = math.floor(18 * SCALE)
      sbx = sbx - bw
      local by = st_y + math.floor((stall_total_h - bh) / 2)
      local is_hov = (self.hover_stall_btn == act.id)
      renderer.draw_rect(sbx, by, bw, bh, is_hov and P.bg_btn_hl or P.bg_input)
      draw_rect_outline(sbx, by, bw, bh, is_hov and accent_c or P.border)
      renderer.draw_text(sf, act.label, sbx + 6 * SCALE, by + math.floor((bh - sf:get_height()) / 2), is_hov and accent_c or P.fg)
      self._stall_btns[act.id] = { x = sbx, y = by, w = bw, h = bh }
      sbx = sbx - 4 * SCALE
    end

    -- Smooth continuous rotating 4-cell orb loader (cosine phase blend, zero frame snap)
    local lx = inp_x + 8 * SCALE
    local sq = math.max(3, math.floor(3 * SCALE))
    local gap = math.max(1, math.floor(2 * SCALE))
    local lsize = sq * 2 + gap
    local ly = st_y + math.floor((stall_total_h - lsize) / 2)
    local spin = (now_st * 4.2) % 4.0
    local coords = {
      { lx, ly },
      { lx + sq + gap, ly },
      { lx + sq + gap, ly + sq + gap },
      { lx, ly + sq + gap },
    }
    for qi = 1, 4 do
      local d = (spin - (qi - 1)) % 4.0
      if d > 2.0 then d = 4.0 - d end
      local wave = (math.cos(d * (math.pi / 2.0)) + 1.0) * 0.5
      wave = wave * wave
      local qa = math.floor(38 + 217 * wave)
      local grow = wave * 0.7 * SCALE
      renderer.draw_rect(
        coords[qi][1] - grow * 0.5,
        coords[qi][2] - grow * 0.5,
        sq + grow,
        sq + grow,
        { accent_c[1], accent_c[2], accent_c[3], qa }
      )
    end

    -- Label
    local text_x = lx + lsize + 7 * SCALE
    local max_lbl_w = math.max(20 * SCALE, sbx - text_x - 4 * SCALE)
    local lbl = truncate_text(sf, stall_info.label, max_lbl_w)
    renderer.draw_text(sf, lbl, text_x, st_y + math.floor((stall_total_h - sf:get_height()) / 2), stall_info.is_stall and { 255, 224, 130 } or P.fg)
  end

  -- Restrict chat history rendering to stop above the stall banner / plan bar / queue strip / composer
  local chat_bot = inp_y - (q_total_h > 0 and (q_total_h + 6 * SCALE) or 0) - (plan_total_h > 0 and (plan_total_h + 6 * SCALE) or 0) - (stall_total_h > 0 and (stall_total_h + 6 * SCALE) or 0) - pad

  local drag_hover = self:_active_drag_info()
  local flash_active = (self._drop_flash_until or 0) > system.get_time()

  -- Draw glowing border if running, dragging over AI sidebar, or just dropped
  if drag_hover or flash_active then
    local pulse = (math.sin(self.tick / 10) + 1) / 2
    local g_rad = (drag_hover and 4 or 3) * SCALE
    local g_alpha = flash_active and 120 or math.floor(70 + 70 * pulse)
    renderer.draw_rect(inp_x - g_rad, inp_y - g_rad, inp_w + 2*g_rad, input_h + 2*g_rad,
      { P.fg_accent[1], P.fg_accent[2], P.fg_accent[3], g_alpha })
    renderer.draw_rect(inp_x - 2, inp_y - 2, inp_w + 4, input_h + 4, P.fg_accent)
  elseif is_running then
    local pulse = (math.sin(self.tick / 15) + 1) / 2 -- 0 to 1
    local g_alpha = math.floor(30 + 50 * pulse)
    local g_rad = 3 * SCALE
    renderer.draw_rect(inp_x - g_rad, inp_y - g_rad, inp_w + 2*g_rad, input_h + 2*g_rad,
      { P.fg_accent[1], P.fg_accent[2], P.fg_accent[3], g_alpha })
    renderer.draw_rect(inp_x - 1, inp_y - 1, inp_w + 2, input_h + 2, P.fg_accent)
  else
    draw_rect_outline(inp_x, inp_y, inp_w, input_h, core.active_view == self and P.border_input or P.border)
  end

  -- Composer Background
  renderer.draw_rect(inp_x, inp_y, inp_w, input_h, P.bg_input)
  if drag_hover then
    renderer.draw_rect(inp_x, inp_y, inp_w, input_h, { P.fg_accent[1], P.fg_accent[2], P.fg_accent[3], 24 })
    -- Dashed accent corners + floating drop banner right above composer
    local banner_h = 26 * SCALE
    local banner_y = inp_y - (q_total_h > 0 and (q_total_h + 6 * SCALE) or 0) - banner_h - 6 * SCALE
    local banner_txt = string.format("📥 Drop %s \"%s\" to attach%s",
      drag_hover.kind_label or "item",
      truncate_text(chip_font, drag_hover.label or "item", math.max(60 * SCALE, inp_w - 175 * SCALE)),
      drag_hover.is_dir and " (folder tree + path)" or " (path + contents)")
    renderer.draw_rect(inp_x, banner_y, inp_w, banner_h, P.bg_btn_hl)
    draw_rect_outline(inp_x, banner_y, inp_w, banner_h, P.fg_accent)
    draw_text_emoji(chip_font, banner_txt, inp_x + 10 * SCALE, banner_y + math.floor((banner_h - chip_font:get_height()) / 2), P.fg_accent)
  end

  -- Render Attached Files / Folders / Tabs Chips Strip inside top of Composer
  if chips_h > 0 then
    local cy_chip = inp_y + c_pad
    local vis_rows = math.min(#chip_rows_layout, 3)
    for r_i = 1, vis_rows do
      local cx_chip = inp_x + c_pad
      for _, cd in ipairs(chip_rows_layout[r_i]) do
        local is_dir = (cd.item.kind == "dir")
        local is_img = is_image_file_path(cd.item.path)
        local is_hov = (self.hover_attach_chip_idx == cd.idx)
        local is_del_hov = (self.hover_attach_chip_del_idx == cd.idx)
        local c_bg = is_hov and P.bg_btn_hl or (is_dir and _C_CHIP_DIR_BG or (is_img and _C_CHIP_IMG_BG or P.bg_btn))
        local c_bd = (is_hov or is_dir or is_img) and (is_img and _C_CHIP_IMG_BD or P.fg_accent) or P.border
        renderer.draw_rect(cx_chip, cy_chip, cd.w, chip_h, c_bg)
        draw_rect_outline(cx_chip, cy_chip, cd.w, chip_h, c_bd)
        draw_text_emoji(chip_font, cd.label, cx_chip + chip_pad_x, cy_chip + math.floor((chip_h - chip_font:get_height()) / 2), is_dir and P.fg_accent or (is_img and _C_CHIP_IMG_FG or P.fg))
        local del_x = cx_chip + cd.w - chip_del_w - 3 * SCALE
        renderer.draw_text(chip_font, "×", del_x + 2 * SCALE, cy_chip + math.floor((chip_h - chip_font:get_height()) / 2), is_del_hov and _C_CHIP_DEL_HV or P.fg_muted)
        table.insert(self._attach_chip_rects, { idx = cd.idx, item = cd.item, x = cx_chip, y = cy_chip, w = cd.w - chip_del_w - 4 * SCALE, h = chip_h })
        table.insert(self._attach_chip_del_rects, { idx = cd.idx, x = del_x, y = cy_chip, w = chip_del_w + 3 * SCALE, h = chip_h })
        cx_chip = cx_chip + cd.w + chip_gap_x
      end
      cy_chip = cy_chip + chip_h + chip_gap_y
    end
    _C_BORDER_DIV[1], _C_BORDER_DIV[2], _C_BORDER_DIV[3] = P.border[1] or 128, P.border[2] or 128, P.border[3] or 128
    renderer.draw_rect(inp_x + c_pad, inp_y + chips_h - 3 * SCALE, inp_w - 2 * c_pad, 1, _C_BORDER_DIV)
  end

  local text_box_y = inp_y + chips_h
  self._visual_lines = visual_lines
  -- The actual text input area starts cleanly below attached chips
  self._input_rect = { x = inp_x, y = text_box_y, w = inp_w, h = text_h + c_pad, lh = lh }

  -- Multiline auto-scroll offset if lines exceed max_text_h
  local max_visible_lines = math.floor(max_text_h / lh)
  local input_scroll_offset = 0
  if cur_line > max_visible_lines then
    input_scroll_offset = (cur_line - max_visible_lines) * lh
  end
  self._input_scroll_offset = input_scroll_offset

  core.push_clip_rect(inp_x, text_box_y, inp_w, text_h + c_pad)
  local sel_from, sel_to = get_selection_range(self:state())
  local text_y_start = text_box_y + c_pad

  if #raw_input == 0 then
    local placeholder = self.voice_active and (self.voice_speaking and "🎙️ Hearing you... (Speak normally)" or "🎙️ Listening... (Speak normally, auto-submits on silence)") or (is_running and "Queue next message (Enter to queue)..." or (#att_list > 0 and "Add instructions for attached items (Enter to send)..." or "Ask anything... (Drop files/folders/tabs or @)"))
    renderer.draw_text(font, placeholder, inp_x + c_pad, text_y_start, self.voice_active and _C_VOICE_PH or P.fg_muted)
    if core.active_view == self and math.floor(self.tick / 30) % 2 == 0 then
      renderer.draw_rect(inp_x + c_pad, text_y_start, 2 * SCALE, font:get_height(), P.fg_accent)
    end
  else
    -- Draw selection highlight
    if sel_from and sel_to and sel_from < sel_to then
      local sel_color = style.selection or _COLOR_CACHE_17
      for l_idx, line_info in ipairs(visual_lines) do
        local l_start = line_info.start_byte - 1
        local l_end   = line_info.end_byte - 1
        if sel_to > l_start and sel_from < l_end then
          local col_start = math.max(0, sel_from - l_start)
          local col_end   = math.min(#(line_info.text or ""), sel_to - l_start)
          local text_before = (line_info.text or ""):sub(1, col_start)
          local text_selected = (line_info.text or ""):sub(col_start + 1, col_end)
          local x1 = inp_x + c_pad + font:get_width(text_before)
          local sel_w = font:get_width(text_selected)
          if sel_w <= 0 and sel_to > l_end then
            sel_w = font:get_width(" ")
          end
          local line_y = text_y_start + (l_idx - 1) * lh - input_scroll_offset
          if line_y + lh >= text_box_y and line_y <= text_box_y + text_h + c_pad then
            renderer.draw_rect(x1, line_y, math.max(2 * SCALE, sel_w), lh, sel_color)
          end
        end
      end
    end

    for l_idx, line_info in ipairs(visual_lines) do
      local line_y = text_y_start + (l_idx - 1) * lh - input_scroll_offset
      if line_y + lh >= text_box_y and line_y <= text_box_y + text_h + c_pad then
        local l_str = line_info.text or ""
        if l_str:find("@") then
          local cur_x = inp_x + c_pad
          local last_pos = 1
          for at_start, token, at_end in l_str:gmatch("()(@[%w_%-%.%/\\:]+)()") do
            if at_start > last_pos then
              local pre = l_str:sub(last_pos, at_start - 1)
              renderer.draw_text(font, pre, cur_x, line_y, P.fg)
              cur_x = cur_x + font:get_width(pre)
            end
            renderer.draw_text(font, token, cur_x, line_y, P.fg_accent)
            cur_x = cur_x + font:get_width(token)
            last_pos = at_end
          end
          if last_pos <= #l_str then
            local rest = l_str:sub(last_pos)
            renderer.draw_text(font, rest, cur_x, line_y, P.fg)
          end
        else
          renderer.draw_text(font, l_str, inp_x + c_pad, line_y, P.fg)
        end
      end
    end
    if core.active_view == self and math.floor(self.tick / 30) % 2 == 0 then
      local cur_line_info = visual_lines[cur_line] or visual_lines[1]
      local text_before_cursor = (cur_line_info.text or ""):sub(1, cur_col)
      local cursor_x = inp_x + c_pad + font:get_width(text_before_cursor)
      local cursor_y = text_y_start + (cur_line - 1) * lh - input_scroll_offset
      if cursor_y >= text_box_y - 2 * SCALE and cursor_y + font:get_height() <= text_box_y + text_h + c_pad then
        renderer.draw_rect(cursor_x, cursor_y, 2 * SCALE, font:get_height(), P.fg_accent)
      end
    end
  end
  core.pop_clip_rect()

  -- ── ACTION ROW (Inside Composer, Bottom) ──
  local act_y = inp_y + chips_h + text_h + c_pad
  local small_font = style.small_font
  if not small_font then
    small_font = style.font:copy(12 * SCALE)
    style.small_font = small_font
  end

  -- Attachment Button
  local attach_w = 28 * SCALE
  local attach_bg = self.hover_attach and P.bg_btn_hl or _COLOR_CACHE_22
  renderer.draw_rect(inp_x + c_pad, act_y, attach_w, action_row_h, attach_bg)
  local attach_icon = "f" -- Maps to file icon in Lite XL's style.icon_font
  renderer.draw_text(style.icon_font, attach_icon,
    inp_x + c_pad + math.floor((attach_w - style.icon_font:get_width(attach_icon)) / 2),
    act_y + math.floor((action_row_h - style.icon_font:get_height()) / 2),
    P.fg_muted)
  self._attach_rect = { x = inp_x + c_pad, y = act_y, w = attach_w, h = action_row_h }

  self:_draw_composer_actions(P, small_font, inp_x, inp_w, act_y, action_row_h, c_pad, attach_w, is_running)

  -- ═══════════════════════════════════════════════════════════════════
  -- CHAT HISTORY TABS (Underline style)
  -- ═══════════════════════════════════════════════════════════════════
  local tab_h = 28 * SCALE
  self.tab_rects = {}
  self.tab_stop_rects = {}
  local cur_x = x + pad
  local line_start_x = x + pad

  -- Cloud API injected controls & Timeline Button
  self._cloud_ctrl_rects = {}
  local h_btn_w = 32 * SCALE
  local right_bound = x + w - pad
  local h_btn_x = right_bound - h_btn_w
  local h_btn_y = cur_y + math.floor((tab_h - 30 * SCALE) / 2)
  
  -- Inject Tools and Skills to the left of the timeline button
  local active_id = config.ai_sidebar.active_tool or "agy"
  if active_id == "cloud_api" then
    local sf = style.font
    -- Draw separator
    local sep_x = h_btn_x - 4 * SCALE
    renderer.draw_rect(sep_x, h_btn_y + 6 * SCALE, 1, 18 * SCALE, P.border)
    
    -- Draw + Skill button
    local skill_txt = "+ Skill"
    local sw = sf:get_width(skill_txt) + 12 * SCALE
    local sx = sep_x - 4 * SCALE - sw
    local col = self.hover_cloud_skill and P.bg_btn_hl or P.bg_btn
    renderer.draw_rect(sx, h_btn_y, sw, 30 * SCALE, col)
    draw_rect_outline(sx, h_btn_y, sw, 30 * SCALE, P.border)
    renderer.draw_text(sf, skill_txt, sx + 6 * SCALE, h_btn_y + math.floor((30 * SCALE - sf:get_height()) / 2), P.fg)
    table.insert(self._cloud_ctrl_rects, {id="skill", x=sx, y=h_btn_y, w=sw, h=30 * SCALE})
    
    -- Draw Tools toggle (Lazy On-Demand Auto mode)
    local tool_txt = self.enable_tools and "MCP: Auto" or "MCP: OFF"
    local tw = sf:get_width(tool_txt) + 12 * SCALE
    local tx = sx - 4 * SCALE - tw
    local tcol = self.hover_cloud_tools and P.bg_btn_hl or P.bg_btn
    renderer.draw_rect(tx, h_btn_y, tw, 30 * SCALE, tcol)
    draw_rect_outline(tx, h_btn_y, tw, 30 * SCALE, P.border)
    renderer.draw_text(sf, tool_txt, tx + 6 * SCALE, h_btn_y + math.floor((30 * SCALE - sf:get_height()) / 2), P.fg)
    table.insert(self._cloud_ctrl_rects, {id="tools", x=tx, y=h_btn_y, w=tw, h=30 * SCALE})
    
    -- Draw Team toggle (shows active count badge if .team_config.json configured)
    if self._team_active_count == nil then
      local tf = io.open(USERDIR .. PATHSEP .. "scripts/.team_config.json", "r")
      local cnt = 0
      if tf then
        local raw = tf:read("*a") or ""
        tf:close()
        for _ in raw:gmatch('"id"%s*:') do cnt = cnt + 1 end
      end
      self._team_active_count = cnt
    end
    local team_txt = (self._team_active_count and self._team_active_count > 0) and ("AI Team (" .. tostring(self._team_active_count) .. ")") or "AI Team"
    local team_w = sf:get_width(team_txt) + 12 * SCALE
    local team_x = tx - 4 * SCALE - team_w
    local team_col = self.hover_cloud_team and P.bg_btn_hl or ((self._team_active_count and self._team_active_count > 0) and P.bg_btn or P.bg_btn)
    renderer.draw_rect(team_x, h_btn_y, team_w, 30 * SCALE, team_col)
    draw_rect_outline(team_x, h_btn_y, team_w, 30 * SCALE, (self._team_active_count and self._team_active_count > 0) and P.fg_accent or P.border)
    renderer.draw_text(sf, team_txt, team_x + 6 * SCALE, h_btn_y + math.floor((30 * SCALE - sf:get_height()) / 2), (self._team_active_count and self._team_active_count > 0) and P.fg_accent or P.fg)
    table.insert(self._cloud_ctrl_rects, {id="team", x=team_x, y=h_btn_y, w=team_w, h=30 * SCALE})

    -- Update the wrap boundary
    right_bound = team_x
  else
    right_bound = h_btn_x
  end

  self._hist_toggle_rect = { x = h_btn_x, y = h_btn_y, w = h_btn_w, h = 30 * SCALE }
  local is_hov = self.hover_hist_btn
  renderer.draw_rect(h_btn_x, h_btn_y, h_btn_w, 30 * SCALE, self.show_history_tree and P.fg_accent or (is_hov and P.bg_dark or P.bg))
  renderer.draw_text(style.icon_font, "g", h_btn_x + 8 * SCALE, h_btn_y + 6 * SCALE, self.show_history_tree and P.bg or P.fg_accent)

  for i, c in ipairs(self.chats) do
    local label = "Chat #" .. tostring(i)
    if c.status == "running" then
      label = "Working..."
    end
    
    local stop_w = 0
    if c.status == "running" then
      stop_w = style.font:get_width(" [x]") + 8 * SCALE -- x text
    end
    
    local tw = style.font:get_width(label) + 16 * SCALE + stop_w
    
    -- Wrap to next line if exceeds width
    if cur_x + tw > right_bound - 8 * SCALE and cur_x > line_start_x then
      cur_x = line_start_x
      cur_y = cur_y + tab_h + 4 * SCALE
    end
    
    local is_active = (i == self.active_idx)
    local tab_fg = is_active and P.fg_accent or P.fg_muted
    
    -- Draw text
    renderer.draw_text(style.font, label, cur_x + 8 * SCALE, cur_y + math.floor((tab_h - style.font:get_height())/2), tab_fg)
    
    -- Draw active pill and underline
    if is_active then
      _C_TAB_PILL_BG[1], _C_TAB_PILL_BG[2], _C_TAB_PILL_BG[3] = P.fg_accent[1] or 142, P.fg_accent[2] or 186, P.fg_accent[3] or 43
      renderer.draw_rect(cur_x, cur_y + 2 * SCALE, tw, tab_h - 4 * SCALE, _C_TAB_PILL_BG)
      renderer.draw_rect(cur_x, cur_y + tab_h - 2 * SCALE, tw, 2 * SCALE, P.fg_accent)
    end
    
    if c.status == "running" then
      local sx = cur_x + tw - stop_w
      renderer.draw_text(style.font, " [x]", sx, cur_y + math.floor((tab_h - style.font:get_height())/2), _C_SEND_STOP_ID)
      table.insert(self.tab_stop_rects, { x = sx, y = cur_y, w = stop_w, h = tab_h, idx = i })
    end
    
    table.insert(self.tab_rects, { x = cur_x, y = cur_y, w = tw - stop_w, h = tab_h, idx = i })
    cur_x = cur_x + tw + 4 * SCALE
  end
  
  -- "+" button (sleek)
  local pw = style.font:get_width("+") + 16 * SCALE
  if cur_x + pw > x + w - pad and cur_x > line_start_x then
    cur_x = line_start_x
    cur_y = cur_y + tab_h + 4 * SCALE
  end
  renderer.draw_text(style.font, "+", cur_x + 8 * SCALE, cur_y + math.floor((tab_h - style.font:get_height())/2), P.fg_muted)
  self.add_btn_rect = { x = cur_x, y = cur_y, w = pw, h = tab_h }
  cur_x = cur_x + pw + 2 * SCALE
  
  -- "x" button (close active)
  if #self.chats > 1 then
    local xw = style.font:get_width("x") + 16 * SCALE
    if cur_x + xw > x + w - pad and cur_x > line_start_x then
      cur_x = line_start_x
      cur_y = cur_y + tab_h + 4 * SCALE
    end
    renderer.draw_rect(cur_x, cur_y, xw, tab_h, P.bg)
    renderer.draw_text(style.font, "x", cur_x + 8 * SCALE, cur_y + math.floor((tab_h - style.font:get_height())/2), _C_CHIP_DEL_HV)
    self.close_btn_rect = { x = cur_x, y = cur_y, w = xw, h = tab_h }
  else
    self.close_btn_rect = nil
  end
  
  cur_y = cur_y + tab_h + 4 * SCALE
  local chat_top = cur_y
  local chat_h   = chat_bot - chat_top


  if self.show_history_tree then
    self:draw_history_tree(x, chat_top, w, chat_h)
  end

  -- Clip: draw a bg rect to mask overflow
  renderer.draw_rect(x, chat_top, w, chat_h, P.bg)
  core.push_clip_rect(x, chat_top, w, chat_h)

  local lh_f = style.font:get_height() + 2 * SCALE
  local lh_c = style.code_font:get_height() + 2 * SCALE
  local ty    = chat_top + 4 * SCALE - self:state().scroll_y
  local total_h = 0
  self._copy_rects = {}
  self._insert_rects = {}
  self._undo_turn_rects = {}
  self._branch_turn_rects = {}
  self._starter_card_rects = {}
  self._link_rects = {}
  self._form_rects = nil
  self._hist_prune_rect = nil
  self._mpicker_popup_rect = nil
  self._mention_popup_rect = nil
  self._mention_item_rects = nil
  self._chat_clip_rect = { x = x, y = chat_top, w = w, h = chat_h }
  self._frame_reflow_start = nil

  if #self:state().sessions == 0 then
    total_h = math.max(total_h, self:_draw_empty_state(P, x, pad, w, chat_top, chat_bot, chat_h))
  end

  for _, sess in ipairs(self:state().sessions) do
    local is_user = sess.role == "user"
    local lh      = is_user and lh_f or lh_c
    local msg_pad = 8 * SCALE
    
    -- Crucial animation optimization: always wrap text to the TARGET width (e.g. 350px) 
    -- rather than the current animating width (which changes on every frame). 
    -- During live divider drag resizing, skip re-wrap completely until mouse settles (~140ms)
    -- and then run width-only rewrap_blocks() within a per-frame time budget.
    local stable_w = (self.target_size and self.target_size > 40 * SCALE) and self.target_size or math.max(w, config.antigravity.target_width * SCALE)
    local msg_w   = stable_w - 2 * pad - 4 * SCALE
    
    local bg_col  = is_user and P.bg_user_msg or P.bg_ai_msg
    local fg_col  = is_user and P.fg_user or P.fg_ai

    local now = system.get_time()
    local is_drag_resizing = (self._drag_resize_deadline and now < self._drag_resize_deadline)

    -- Cache parsed blocks (invalidated when text or width changes)
    if not sess.blocks or sess._cached_text ~= sess.text then
      local text_len = #sess.text
      local parse_interval = (text_len > 20000) and 0.20 or ((text_len > 6000) and 0.10 or 0.05)
      if not sess.blocks or sess._stream_done or (now - (sess._last_parse_time or 0)) > parse_interval then
        sess.blocks = parse_blocks(sess.text, style.font, style.code_font, msg_w - 2 * msg_pad)
        sess._cached_text = sess.text
        sess._cached_w = msg_w
        sess._last_parse_time = now
        sess._raw_content_h = nil
        sess._cached_hitl_text = nil
        sess._stream_done = nil
      else
        if not self._pending_reparse_at then
          self._pending_reparse_at = now + parse_interval
        end
      end
    elseif sess._cached_w ~= msg_w and not is_drag_resizing then
      if not self._frame_reflow_start then
        self._frame_reflow_start = now
      end
      if (system.get_time() - self._frame_reflow_start) <= 0.006 then
        rewrap_blocks(sess.blocks, style.code_font, msg_w - 2 * msg_pad)
        sess._cached_w = msg_w
        sess._raw_content_h = nil
      else
        if not self._pending_reparse_at then
          self._pending_reparse_at = now + 0.016
        end
      end
    end

    local raw_content_h = compute_session_raw_height(sess, msg_pad, lh_f, lh_c)
    local msg_h = math.max(lh_f + 2 * msg_pad, raw_content_h)

    local is_running_ai = (self:state().status == "running" and not is_user and sess == self:state().sessions[#self:state().sessions])
    local loader_h = style.font:get_height() + 4 * SCALE
    if is_running_ai then
      if not sess.text or not sess.text:match("%S") or #sess.blocks == 0 then
        msg_h = loader_h + 2 * msg_pad
      else
        msg_h = msg_h + loader_h + 8 * SCALE
      end
    end

    if sess._cached_hitl_text ~= sess.text then
      sess._has_hitl = (not is_user and sess.text:find("[HITL_APPROVAL_REQUIRED]", 1, true) ~= nil)
      sess._cached_hitl_text = sess.text
    end
    local has_hitl = sess._has_hitl
    if has_hitl and is_running_ai then
      msg_h = msg_h + 36 * SCALE
    end
    msg_h = msg_h + compute_gen_images_h(sess, msg_w, msg_pad)
    local has_cp_strip = (not is_user and type(sess.ai_checkpoint) == "table" and (sess.ai_checkpoint.changed_count or 0) > 0)
    if has_cp_strip then
      msg_h = msg_h + 30 * SCALE
    end
    local has_wt_strip = (not is_user and type(sess.ai_worktree) == "table" and (sess.ai_worktree.changed_count or 0) > 0)
    if has_wt_strip then
      msg_h = msg_h + 30 * SCALE
    end

    -- Reserve vertical header band for role label badge (drawn solid after card so sticky label stays opaque above scrolled text)
    local badge_start_y = ty
    ty = ty + style.font:get_height() + 6 * SCALE

    -- Outer Viewport Culling: skip all card background, blocks, tokenization, and hit rects when off-screen
    if ty + msg_h >= chat_top and ty <= chat_bot then
      -- Message card container
      if is_user then
        -- User gets a clean distinct card
        renderer.draw_rect(x + pad, ty, msg_w, msg_h, P.bg_user_msg or P.bg_btn)
        draw_rect_outline(x + pad, ty, msg_w, msg_h, { P.border[1], P.border[2], P.border[3], 90 })
      else
        -- AI gets a soft ambient background with accent spine
        renderer.draw_rect(x + pad, ty, msg_w, msg_h, { P.bg_ai_msg[1], P.bg_ai_msg[2], P.bg_ai_msg[3], 35 })
        renderer.draw_rect(x + pad, ty, 3 * SCALE, msg_h, P.fg_accent)
        draw_rect_outline(x + pad, ty, msg_w, msg_h, { P.border[1], P.border[2], P.border[3], 50 })
      end

      -- Blocks inside bubble
      local line_y = ty + msg_pad
      for _b, blk in ipairs(sess.blocks) do
        local blk_h = blk._h or 0
        if line_y > chat_bot then
          if is_running_ai then
            line_y = ty + raw_content_h - msg_pad
          end
          break
        elseif line_y + blk_h < chat_top then
          line_y = line_y + blk_h
        elseif blk.type == "code" and #blk.raw_lines > 0 then
          local b_h = #blk.raw_lines * lh_c + 8 * SCALE
          local hdr_h = 24 * SCALE
          local lang = blk.lang or "txt"
          
          if line_y + hdr_h >= chat_top and line_y <= chat_bot then
            renderer.draw_rect(x + pad + 4 * SCALE, line_y, msg_w - 8 * SCALE, hdr_h, P.bg_darker)
            draw_rect_outline(x + pad + 4 * SCALE, line_y, msg_w - 8 * SCALE, hdr_h, P.border)
            renderer.draw_text(style.font, lang, x + pad + 10 * SCALE, line_y + math.floor((hdr_h - style.font:get_height())/2), P.fg_muted)
            
            local c_id = tostring(_) .. "_code_" .. tostring(_b)
            local is_copied = (self.copy_flash_idx == c_id)
            local cw = is_copied and (style.font:get_width("Copied!") + 8 * SCALE) or 20 * SCALE
            local c_x = x + pad + msg_w - 14 * SCALE - cw

            if is_copied then
              renderer.draw_text(style.font, "Copied!", c_x, line_y + math.floor((hdr_h - style.font:get_height())/2), P.fg_accent)
            else
              -- Custom drawn copy icon (overlapping squares)
              local ix = c_x + math.floor((cw - 10 * SCALE) / 2)
              local iy = line_y + math.floor((hdr_h - 10 * SCALE) / 2)
              draw_rect_outline(ix + 3 * SCALE, iy, 7 * SCALE, 7 * SCALE, P.fg_muted)
              renderer.draw_rect(ix, iy + 3 * SCALE, 7 * SCALE, 7 * SCALE, P.bg_darker)
              draw_rect_outline(ix, iy + 3 * SCALE, 7 * SCALE, 7 * SCALE, P.fg_muted)
            end

            local hdr_top = math.max(chat_top, line_y)
            local hdr_bot = math.min(chat_bot, line_y + hdr_h)
            local raw_code = blk._raw_source or blk._joined_raw
            if not raw_code then
              raw_code = table.concat(blk.raw_lines, "\n")
              blk._joined_raw = raw_code
            end
            if hdr_bot > hdr_top then
              table.insert(self._copy_rects, {
                x = c_x - 4 * SCALE, y = hdr_top, w = cw + 8 * SCALE, h = hdr_bot - hdr_top,
                text = raw_code, idx = c_id
              })
            end

            -- Run (for shell/command blocks) or Apply (for code/file fixes)
            local ins_id = tostring(_) .. "_ins_" .. tostring(_b)
            local is_shell_blk = self:_is_shell_code_block(lang, raw_code)
            local is_inserted = (self.copy_flash_idx == ins_id)
            local act_lbl = is_shell_blk and "Run" or "Apply"
            local flash_lbl = is_shell_blk and "Running!" or "Applied!"
            local iw = is_inserted and (style.font:get_width(flash_lbl) + 10 * SCALE) or (style.font:get_width(act_lbl) + 10 * SCALE)
            local i_x = c_x - iw - 8 * SCALE

            if is_inserted then
              renderer.draw_text(style.font, flash_lbl, i_x, line_y + math.floor((hdr_h - style.font:get_height())/2), P.fg_accent)
            else
              local is_hov_ins = (self.hover_insert_idx == ins_id)
              if is_hov_ins then
                renderer.draw_rect(i_x - 2 * SCALE, line_y + 2 * SCALE, iw, hdr_h - 4 * SCALE, P.bg_btn_hl)
                draw_rect_outline(i_x - 2 * SCALE, line_y + 2 * SCALE, iw, hdr_h - 4 * SCALE, P.border)
              end
              renderer.draw_text(style.font, act_lbl, i_x + 3 * SCALE, line_y + math.floor((hdr_h - style.font:get_height())/2), is_hov_ins and P.fg_accent or P.fg_muted)
            end

            if hdr_bot > hdr_top then
              table.insert(self._insert_rects, {
                x = i_x - 4 * SCALE, y = hdr_top, w = iw + 8 * SCALE, h = hdr_bot - hdr_top,
                text = raw_code, idx = ins_id, kind = is_shell_blk and "run" or "apply",
                lang = lang, sess_text = sess.text, blk_idx = _b
              })
            end
          end
          line_y = line_y + hdr_h
          
          if line_y + b_h >= chat_top and line_y <= chat_bot then
            renderer.draw_rect(x + pad + 4 * SCALE, line_y, msg_w - 8 * SCALE, b_h, P.bg_darker)
            draw_rect_outline(x + pad + 4 * SCALE, line_y, msg_w - 8 * SCALE, b_h, P.border)
          end
          line_y = line_y + 4 * SCALE
          
          local num_lines = #blk.raw_lines
          if line_y + num_lines * lh_c >= chat_top and line_y <= chat_bot then
            local tok_lines = get_tokenized_code_lines(blk)
            local first_vis = math.max(1, math.floor((chat_top - line_y) / lh_c) + 1)
            local last_vis  = math.min(num_lines, math.ceil((chat_bot - line_y) / lh_c) + 1)
            local code_x = x + pad + msg_pad
            local code_avail_w = math.max(10*SCALE, msg_w - 2 * msg_pad)
            for l_idx = first_vis, last_vis do
              local draw_ly = line_y + (l_idx - 1) * lh_c
              local tokens = tok_lines[l_idx]
              if tokens then
                local lx = code_x
                core.push_clip_rect(lx, draw_ly, code_avail_w, lh_c)
                for i = 1, #tokens, 2 do
                  local type = tokens[i]
                  local text = tokens[i+1]
                  local col = style.syntax[type] or style.syntax["normal"] or P.fg_ai
                  lx = draw_text_emoji(style.code_font, text, lx, draw_ly, col)
                end
                core.pop_clip_rect()
              end
            end
          end
          line_y = line_y + num_lines * lh_c + 4 * SCALE
          
        elseif blk.type == "table" then
        line_y = line_y + 8 * SCALE
        local tbl_x = x + pad + 4 * SCALE
        local tbl_w = math.min(msg_w - 8 * SCALE, blk.total_w)
        local tbl_h = blk.total_h
        local hdr_h = blk.hdr_h
        local row_h = blk.row_h
        local pad_x = blk.pad_x
        local bfont = get_bold_font()

        -- Check visibility
        if line_y + tbl_h >= chat_top and line_y <= chat_bot then
          -- Table background & outer border
          renderer.draw_rect(tbl_x, line_y, tbl_w, tbl_h, P.bg_btn)
          draw_rect_outline(tbl_x, line_y, tbl_w, tbl_h, P.border)

          -- Header background
          renderer.draw_rect(tbl_x, line_y, tbl_w, hdr_h, P.bg_darker)
          -- Header bottom border
          renderer.draw_rect(tbl_x, line_y + hdr_h - 1, tbl_w, 1, P.border)

          -- Draw table copy button in top right of header
          local t_id = tostring(_) .. "_tbl_" .. tostring(_b)
          local is_copied = (self.copy_flash_idx == t_id)
          local cw = is_copied and (style.font:get_width("Copied!") + 8 * SCALE) or 16 * SCALE
          local c_x = tbl_x + tbl_w - cw - 6 * SCALE
          local c_y = line_y + math.floor((hdr_h - 14 * SCALE) / 2)
          if is_copied then
            renderer.draw_text(style.font, "Copied!", c_x, c_y, P.fg_accent)
          else
            local ix = c_x + math.floor((cw - 8 * SCALE) / 2)
            local iy = c_y
            draw_rect_outline(ix + 2 * SCALE, iy, 6 * SCALE, 6 * SCALE, P.fg_muted)
            renderer.draw_rect(ix, iy + 2 * SCALE, 6 * SCALE, 6 * SCALE, P.bg_darker)
            draw_rect_outline(ix, iy + 2 * SCALE, 6 * SCALE, 6 * SCALE, P.fg_muted)
          end
          local th_top = math.max(chat_top, line_y)
          local th_bot = math.min(chat_bot, line_y + hdr_h)
          if th_bot > th_top then
            table.insert(self._copy_rects, {
              x = c_x - 4 * SCALE, y = th_top, w = cw + 8 * SCALE, h = th_bot - th_top,
              text = blk.raw_text, idx = t_id
            })
          end

          -- Header columns (multi-line wrapped)
          local cur_cx = tbl_x
          local hdr_lh = blk.hdr_line_h or (bfont:get_height() + 4 * SCALE)
          for c = 1, #blk.col_widths do
            local cw = blk.col_widths[c]
            local align = blk.aligns[c] or "left"
            local wlines = (blk.wrapped_headers and blk.wrapped_headers[c]) or { { tokens = blk.parsed_headers[c] or {}, width = (blk.hdr_widths and blk.hdr_widths[c]) or 0 } }
            local block_h = #wlines * hdr_lh
            local start_cy = line_y + math.max(blk.hdr_v_pad or math.floor(6 * SCALE), math.floor((hdr_h - block_h) / 2))

            core.push_clip_rect(cur_cx + 2 * SCALE, line_y, cw - 4 * SCALE, hdr_h)
            for li, wl in ipairs(wlines) do
              local ly = start_cy + (li - 1) * hdr_lh
              local seg_w = wl.width or 0
              local tx = cur_cx + pad_x
              if align == "center" then
                tx = cur_cx + math.floor((cw - seg_w) / 2)
              elseif align == "right" then
                tx = cur_cx + cw - seg_w - pad_x
              end
              tx = math.max(cur_cx + 4 * SCALE, tx)
              local sx = tx
              for _, s in ipairs(wl.tokens or {}) do
                local sf = s.font or ((s.type == "code" or s.type == "code_link") and style.code_font or bfont)
                local scol = P.fg_accent
                draw_text_emoji(sf, s.text, sx, ly + math.floor((hdr_lh - sf:get_height()) / 2), scol)
                sx = sx + (s.width or sf:get_width(s.text))
              end
            end
            core.pop_clip_rect()

            -- Column divider line in header
            if c < #blk.col_widths then
              renderer.draw_rect(cur_cx + cw - 1, line_y, 1, hdr_h, P.border)
            end
            cur_cx = cur_cx + cw
          end

          -- Data rows (dynamic heights + multi-line wrapped cells)
          local r_lh = blk.row_line_h or (style.font:get_height() + 4 * SCALE)
          for r_idx, row_segs in ipairs(blk.parsed_rows) do
            local r_off = (blk.row_offsets and blk.row_offsets[r_idx]) or ((r_idx - 1) * row_h)
            local rh = (blk.row_heights and blk.row_heights[r_idx]) or row_h
            local ry = line_y + hdr_h + r_off
            if ry + rh >= chat_top and ry <= chat_bot then
              -- Zebra striping (even rows have subtle contrast)
              if r_idx % 2 == 0 then
                renderer.draw_rect(tbl_x, ry, tbl_w, rh, { P.bg_darker[1], P.bg_darker[2], P.bg_darker[3], 70 })
              end
              -- Horizontal divider line between rows
              if r_idx < #blk.parsed_rows then
                renderer.draw_rect(tbl_x, ry + rh - 1, tbl_w, 1, { P.border[1], P.border[2], P.border[3], 60 })
              end

              local cur_cx = tbl_x
              for c = 1, #blk.col_widths do
                local cw = blk.col_widths[c]
                local align = blk.aligns[c] or "left"
                local wlines = (blk.wrapped_rows and blk.wrapped_rows[r_idx] and blk.wrapped_rows[r_idx][c]) or { { tokens = row_segs[c] or {}, width = (blk.row_widths and blk.row_widths[r_idx] and blk.row_widths[r_idx][c]) or 0 } }
                local block_h = #wlines * r_lh
                local start_cy = ry + math.max(blk.row_v_pad or math.floor(6 * SCALE), math.floor((rh - block_h) / 2))

                core.push_clip_rect(cur_cx + 3 * SCALE, ry, cw - 6 * SCALE, rh)
                for li, wl in ipairs(wlines) do
                  local ly = start_cy + (li - 1) * r_lh
                  if ly + r_lh >= chat_top and ly <= chat_bot then
                    local seg_w = wl.width or 0
                    local tx = cur_cx + pad_x
                    if align == "center" then
                      tx = cur_cx + math.floor((cw - seg_w) / 2)
                    elseif align == "right" then
                      tx = cur_cx + cw - seg_w - pad_x
                    end
                    tx = math.max(cur_cx + 4 * SCALE, tx)
                    local sx = tx
                    for _, s in ipairs(wl.tokens or {}) do
                      local sf = s.font or ((s.type == "code" or s.type == "code_link") and style.code_font or ((s.type == "bold") and bfont or style.font))
                      local scol = (s.type == "bold") and P.fg_accent or ((s.type == "link" or s.type == "code_link") and (style.syntax["function"] or P.fg_accent) or fg_col)
                      local tok_w = s.width or sf:get_width(s.text)
                      if s.type == "code" or s.type == "code_link" then
                        local pill_pad = 2 * SCALE
                        local pill_h = sf:get_height() + 2 * SCALE
                        local pill_w = sf:get_width(s.text) + 2 * pill_pad
                        local pill_y = ly + math.floor((r_lh - pill_h) / 2)
                        renderer.draw_rect(sx - pill_pad, pill_y, pill_w, pill_h, P.bg_darker)
                        draw_rect_outline(sx - pill_pad, pill_y, pill_w, pill_h, { P.border[1], P.border[2], P.border[3], 90 })
                        scol = (s.type == "code_link") and (style.syntax["function"] or P.fg_accent) or (style.syntax["keyword"] or P.fg_accent)
                      end
                      draw_text_emoji(sf, s.text, sx, ly + math.floor((r_lh - sf:get_height()) / 2), scol)
                      if s.url then
                        table.insert(self._link_rects, { x = sx, y = math.max(chat_top, ly), w = tok_w, h = math.min(chat_bot, ly + r_lh) - math.max(chat_top, ly), url = s.url })
                      end
                      sx = sx + tok_w
                    end
                  end
                end
                core.pop_clip_rect()

                -- Vertical divider line between columns
                if c < #blk.col_widths then
                  renderer.draw_rect(cur_cx + cw - 1, ry, 1, rh, { P.border[1], P.border[2], P.border[3], 60 })
                end
                cur_cx = cur_cx + cw
              end
            end
          end
        end

        line_y = line_y + tbl_h + 8 * SCALE

      elseif blk.type == "divider" then
        line_y = line_y + 4 * SCALE
        if line_y + 8 * SCALE >= chat_top and line_y <= chat_bot then
          local div_x = x + pad + msg_pad
          local div_w = msg_w - 2 * msg_pad
          renderer.draw_rect(div_x, line_y + 4 * SCALE, div_w, 1 * SCALE, { P.border[1], P.border[2], P.border[3], 100 })
        end
        line_y = line_y + 12 * SCALE

      elseif blk.type == "quote" then
        local f = style.font
        local lh = math.floor(f:get_height() * 1.25)
        local q_h = #blk.wrapped_lines * lh
        line_y = line_y + 4 * SCALE
        if line_y + q_h >= chat_top and line_y <= chat_bot then
          local q_x = x + pad + msg_pad
          renderer.draw_rect(q_x, line_y, 3 * SCALE, q_h, P.fg_accent)
          renderer.draw_rect(q_x + 3 * SCALE, line_y, msg_w - 2 * msg_pad - 3 * SCALE, q_h, { P.bg_btn[1], P.bg_btn[2], P.bg_btn[3], 40 })
          for l_idx, w_line in ipairs(blk.wrapped_lines) do
            local lx = q_x + 10 * SCALE
            for _, seg in ipairs(w_line) do
              draw_text_emoji(seg.font, seg.text, lx, line_y + (l_idx - 1) * lh, P.fg_muted)
              lx = lx + seg.width
            end
          end
        end
        line_y = line_y + q_h + 4 * SCALE

      elseif blk.type == "empty" then
        line_y = line_y + lh_f
        
      elseif blk.type == "paragraph" then
        local f = blk.font or ((blk.level > 0) and get_heading_font(blk.level) or style.font)
        local lh = blk.lh or (f:get_height() + 2 * SCALE)
        local l_col = (blk.level > 0) and P.fg_accent or fg_col
        local bfont = get_bold_font()

        -- Extra spacing above headers to separate sections (synchronized with height calc)
        local top_m = (blk.level == 1 and 20 * SCALE) or (blk.level == 2 and 14 * SCALE) or (blk.level == 3 and 8 * SCALE) or 0
        local bot_m = (blk.level == 1 and 10 * SCALE) or (blk.level == 2 and 8 * SCALE) or (blk.level == 3 and 4 * SCALE) or 0
        line_y = line_y + top_m

        local num_w_lines = #blk.wrapped_lines
        local first_p_vis = math.max(1, math.floor((chat_top - line_y) / lh) + 1)
        local last_p_vis  = math.min(num_w_lines, math.ceil((chat_bot - line_y) / lh) + 1)
        local para_y_start = line_y
        for l_idx = first_p_vis, last_p_vis do
          local draw_py = para_y_start + (l_idx - 1) * lh
          local w_line = blk.wrapped_lines[l_idx]
          if draw_py + lh >= chat_top and draw_py <= chat_bot and w_line then
            local lx = x + pad + msg_pad
            local para_avail_w = math.max(10*SCALE, msg_w - 2 * msg_pad)
            core.push_clip_rect(lx, draw_py, para_avail_w, lh)
            if blk.list_prefix and l_idx == 1 then
              draw_text_emoji(f, blk.list_prefix, lx, draw_py, P.fg_accent)
              lx = lx + f:get_width(blk.list_prefix)
            elseif blk.list_prefix then
              lx = lx + f:get_width(blk.list_prefix)
            end
            
            for _, seg in ipairs(w_line) do
              local cfont = seg.font
              local ccol = l_col
              if seg.type == "code" or seg.type == "code_link" then
                -- Pill badge for inline code
                local pill_pad = math.floor(3 * (SCALE or 1))
                local pill_h = cfont:get_height() + math.floor(2 * (SCALE or 1))
                local pill_y = draw_py - math.floor(1 * (SCALE or 1))
                local pill_w = seg.width
                renderer.draw_rect(lx, pill_y, pill_w, pill_h, P.bg_btn)
                draw_rect_outline(lx, pill_y, pill_w, pill_h, { P.border[1], P.border[2], P.border[3], 120 })
                ccol = style.syntax["keyword"] or P.fg_accent
                draw_text_emoji(cfont, seg.text, lx + pill_pad, draw_py, ccol)
                if seg.url and self._link_rects then
                  local lt, lb = math.max(chat_top, draw_py), math.min(chat_bot, draw_py + pill_h)
                  if lb > lt then
                    table.insert(self._link_rects, { x = lx, y = lt, w = pill_w, h = lb - lt, url = seg.url })
                  end
                  if self.hover_link_url == seg.url then
                    renderer.draw_rect(lx + pill_pad, draw_py + cfont:get_height() - 1, pill_w - 2 * pill_pad, 1, ccol)
                  end
                end
                lx = lx + pill_w
              else
                if seg.type == "bold" then
                  ccol = P.fg_accent
                elseif seg.type == "italic" then
                  ccol = P.fg_muted
                elseif seg.type == "link" then
                  ccol = style.syntax["function"] or P.fg_accent
                  if seg.url and self._link_rects then
                    local lt, lb = math.max(chat_top, draw_py), math.min(chat_bot, draw_py + lh)
                    if lb > lt then
                      table.insert(self._link_rects, { x = lx, y = lt, w = seg.width, h = lb - lt, url = seg.url })
                    end
                    if self.hover_link_url == seg.url then
                      renderer.draw_rect(lx, draw_py + cfont:get_height() - 1, seg.width, 1, ccol)
                    end
                  end
                end
                draw_text_emoji(cfont, seg.text, lx, draw_py, ccol)
                lx = lx + seg.width
              end
            end
            core.pop_clip_rect()
          end
        end
        line_y = para_y_start + num_w_lines * lh

        -- Horizontal divider line under section titles (H1 and H2)
        if blk.level == 1 then
          local div_x = x + pad + msg_pad
          local div_w = msg_w - 2 * msg_pad
          local div_y = line_y + 3 * SCALE
          if div_y >= chat_top and div_y <= chat_bot then
            renderer.draw_rect(div_x, div_y, div_w, 2 * SCALE, { P.fg_accent[1], P.fg_accent[2], P.fg_accent[3], 130 })
          end
        elseif blk.level == 2 then
          local div_x = x + pad + msg_pad
          local div_w = msg_w - 2 * msg_pad
          local div_y = line_y + 2 * SCALE
          if div_y >= chat_top and div_y <= chat_bot then
            renderer.draw_rect(div_x, div_y, div_w, 1 * SCALE, { P.border[1], P.border[2], P.border[3], 140 })
          end
        end

        line_y = line_y + bot_m
      end
    end

    if has_hitl and self:state().status == "running" and sess == self:state().sessions[#self:state().sessions] then
      local btn_w = 60 * SCALE
      local btn_h = 24 * SCALE
      local yes_x = x + pad + msg_pad
      local no_x = yes_x + btn_w + 12 * SCALE
      local btn_y = line_y + 4 * SCALE
      
      if btn_y + btn_h >= chat_top and btn_y <= chat_bot then
        table.insert(self._hitl_rects, { x = yes_x, y = btn_y, w = btn_w, h = btn_h, val = "y" })
        table.insert(self._hitl_rects, { x = no_x, y = btn_y, w = btn_w, h = btn_h, val = "n" })
        
        local yes_hov = self.hover_hitl == "y"
        renderer.draw_rect(yes_x, btn_y, btn_w, btn_h, yes_hov and P.bg_btn_hl or P.bg_btn)
        draw_rect_outline(yes_x, btn_y, btn_w, btn_h, P.fg_accent)
        renderer.draw_text(style.font, "Yes", yes_x + math.floor((btn_w - style.font:get_width("Yes"))/2), btn_y + math.floor((btn_h - style.font:get_height())/2), P.fg_accent)
        
        local no_hov = self.hover_hitl == "n"
        renderer.draw_rect(no_x, btn_y, btn_w, btn_h, no_hov and P.bg_btn_hl or P.bg_btn)
        draw_rect_outline(no_x, btn_y, btn_w, btn_h, P.border)
        renderer.draw_text(style.font, "No", no_x + math.floor((btn_w - style.font:get_width("No"))/2), btn_y + math.floor((btn_h - style.font:get_height())/2), P.fg)
      end
      line_y = line_y + btn_h + 12 * SCALE
    end

    if sess.gen_images and #sess.gen_images > 0 then
      local box_x = x + pad + msg_pad
      local box_w = math.max(80 * SCALE, msg_w - 2 * msg_pad)
      local sf = style.font
      local sf_h = sf:get_height()
      line_y = line_y + 6 * SCALE
      for g_idx, gcard in ipairs(sess.gen_images) do
        if gcard.status == "pending" then
          load_gen_image_rects(gcard)
          local pw = gcard._render_w or 200 * SCALE
          local ph = gcard._render_h or 150 * SCALE
          local card_h = 8 * SCALE + ph + 8 * SCALE + sf_h + 6 * SCALE + 26 * SCALE
          if line_y + card_h >= chat_top and line_y <= chat_bot then
            renderer.draw_rect(box_x, line_y, box_w, card_h, P.bg_darker)
            draw_rect_outline(box_x, line_y, box_w, card_h, P.border)
            local img_x = box_x + math.floor((box_w - pw) / 2)
            local img_y = line_y + 8 * SCALE
            renderer.draw_rect(img_x - 1, img_y - 1, pw + 2, ph + 2, P.border)
            if type(gcard.rect_data) == "table" and gcard.rect_data.rects then
              local sx = pw / math.max(1, gcard.rect_data.w or 1)
              local sy = ph / math.max(1, gcard.rect_data.h or 1)
              local rh_px = math.max(1, math.ceil(sy))
              for _, r in ipairs(gcard.rect_data.rects) do
                local ry_px = math.floor(img_y + r[2] * sy)
                if ry_px + rh_px >= chat_top and ry_px <= chat_bot then
                  _C_IMG_RECT_PX[1], _C_IMG_RECT_PX[2], _C_IMG_RECT_PX[3] = r[4], r[5], r[6]
                  renderer.draw_rect(math.floor(img_x + r[1] * sx), ry_px, math.max(1, math.ceil(r[3] * sx)), rh_px, _C_IMG_RECT_PX)
                end
              end
            else
              renderer.draw_text(sf, "Preview unavailable", img_x + 8 * SCALE, img_y + math.floor(ph / 2), P.fg_muted)
            end
            local cap_y = img_y + ph + 6 * SCALE
            local cap = string.format("%s • %s (temp cache — choose action)", tostring(gcard.model or "Image"), truncate_text(sf, tostring(gcard.prompt or ""), math.max(60 * SCALE, box_w - 130 * SCALE)))
            renderer.draw_text(sf, cap, box_x + 8 * SCALE, cap_y, P.fg_muted)
            local by = cap_y + sf_h + 6 * SCALE
            local bh = 22 * SCALE
            local actions = {
              { id = "accept", label = "Approve & Save", col = _C_GEN_ACC_FG, bd = _C_GEN_ACC_BD },
              { id = "redo",   label = "Redo",           col = P.fg_accent,     bd = P.fg_accent },
              { id = "reject", label = "Reject",         col = _C_GEN_REJ_FG, bd = _C_GEN_REJ_BD },
            }
            local bx = box_x + 8 * SCALE
            for _, act in ipairs(actions) do
              local bw = sf:get_width(act.label) + 16 * SCALE
              if bx + bw <= box_x + box_w - 6 * SCALE then
                local hit_id = tostring(_) .. "_" .. tostring(g_idx) .. "_" .. act.id
                local is_hov = (self.hover_gen_img == hit_id)
                renderer.draw_rect(bx, by, bw, bh, is_hov and P.bg_btn_hl or P.bg_btn)
                draw_rect_outline(bx, by, bw, bh, act.bd)
                renderer.draw_text(sf, act.label, bx + 8 * SCALE, by + math.floor((bh - sf_h) / 2), act.col)
                if by + bh >= chat_top and by <= chat_bot then
                  table.insert(self._gen_img_rects, { x = bx, y = by, w = bw, h = bh, id = hit_id, action = act.id, sess = sess, card = gcard })
                end
                bx = bx + bw + 8 * SCALE
              end
            end
          end
          line_y = line_y + card_h + 8 * SCALE
        elseif gcard.status == "loading" then
          local card_h = sf_h + 18 * SCALE
          if line_y + card_h >= chat_top and line_y <= chat_bot then
            renderer.draw_rect(box_x, line_y, box_w, card_h, P.bg_darker)
            draw_rect_outline(box_x, line_y, box_w, card_h, P.fg_accent)
            renderer.draw_text(sf, "Generating candidate image from description...", box_x + 8 * SCALE, line_y + math.floor((card_h - sf_h) / 2), P.fg_accent)
          end
          line_y = line_y + card_h + 6 * SCALE
        elseif gcard.status == "saved" then
          local card_h = sf_h + 14 * SCALE
          if line_y + card_h >= chat_top and line_y <= chat_bot then
            renderer.draw_rect(box_x, line_y, box_w, card_h, P.bg_darker)
            draw_rect_outline(box_x, line_y, box_w, card_h, { 70, 175, 95, 255 })
            local msg_s = "Saved to workspace: " .. tostring(gcard.saved_filename or gcard.saved_path or "image.png")
            renderer.draw_text(sf, truncate_text(sf, msg_s, box_w - 70 * SCALE), box_x + 8 * SCALE, line_y + math.floor((card_h - sf_h) / 2), { 120, 225, 140, 255 })
            if gcard.saved_path then
              local ow = sf:get_width("Open") + 12 * SCALE
              local ox = box_x + box_w - ow - 6 * SCALE
              local oy = line_y + 2 * SCALE
              local oh = card_h - 4 * SCALE
              local hit_id = tostring(_) .. "_" .. tostring(g_idx) .. "_open"
              renderer.draw_rect(ox, oy, ow, oh, (self.hover_gen_img == hit_id) and P.bg_btn_hl or P.bg_btn)
              draw_rect_outline(ox, oy, ow, oh, P.border)
              renderer.draw_text(sf, "Open", ox + 6 * SCALE, oy + math.floor((oh - sf_h) / 2), P.fg)
              table.insert(self._gen_img_rects, { x = ox, y = oy, w = ow, h = oh, id = hit_id, action = "open", sess = sess, card = gcard })
            end
          end
          line_y = line_y + card_h + 6 * SCALE
        elseif gcard.status == "rejected" then
          local card_h = sf_h + 10 * SCALE
          if line_y + card_h >= chat_top and line_y <= chat_bot then
            renderer.draw_rect(box_x, line_y, box_w, card_h, P.bg_darker)
            draw_rect_outline(box_x, line_y, box_w, card_h, P.border)
            renderer.draw_text(sf, "Declined — temporary image cache cleared silently.", box_x + 8 * SCALE, line_y + math.floor((card_h - sf_h) / 2), P.fg_muted)
          end
          line_y = line_y + card_h + 6 * SCALE
        elseif gcard.status == "error" then
          local card_h = sf_h * 2 + 28 * SCALE
          if line_y + card_h >= chat_top and line_y <= chat_bot then
            renderer.draw_rect(box_x, line_y, box_w, card_h, P.bg_darker)
            draw_rect_outline(box_x, line_y, box_w, card_h, { 180, 75, 75, 255 })
            renderer.draw_text(sf, truncate_text(sf, "Image Error: " .. tostring(gcard.error or "failed"), box_w - 16 * SCALE), box_x + 8 * SCALE, line_y + 6 * SCALE, { 245, 115, 115, 255 })
            local rw = sf:get_width("Retry") + 14 * SCALE
            local rx = box_x + 8 * SCALE
            local ry = line_y + sf_h + 10 * SCALE
            local rh = 20 * SCALE
            local hit_id = tostring(_) .. "_" .. tostring(g_idx) .. "_retry"
            renderer.draw_rect(rx, ry, rw, rh, (self.hover_gen_img == hit_id) and P.bg_btn_hl or P.bg_btn)
            draw_rect_outline(rx, ry, rw, rh, P.fg_accent)
            renderer.draw_text(sf, "Retry", rx + 7 * SCALE, ry + math.floor((rh - sf_h) / 2), P.fg_accent)
            table.insert(self._gen_img_rects, { x = rx, y = ry, w = rw, h = rh, id = hit_id, action = "retry", sess = sess, card = gcard })
          end
          line_y = line_y + card_h + 6 * SCALE
        end
      end
    end

    -- Per-turn AI Code Edits Undo / Review Bar
    if not is_user and type(sess.ai_checkpoint) == "table" and (sess.ai_checkpoint.changed_count or 0) > 0 then
      local cp = sess.ai_checkpoint
      local bar_x = x + pad + msg_pad
      local bar_w = math.max(80 * SCALE, msg_w - 2 * msg_pad)
      local bar_h = 24 * SCALE
      local bar_y = line_y + 2 * SCALE
      if bar_y + bar_h >= chat_top and bar_y <= chat_bot then
        local sf = style.font
        local sf_h = sf:get_height()
        renderer.draw_rect(bar_x, bar_y, bar_w, bar_h, P.bg_darker)
        draw_rect_outline(bar_x, bar_y, bar_w, bar_h, cp.undone and P.border or (style.warn or P.fg_accent))

        local act_lbl = cp.undone and "Redo" or "Undo"
        local act_col = cp.undone and (style.good or P.fg_accent) or (style.error or { 235, 85, 85 })
        local aw = sf:get_width(act_lbl) + 14 * SCALE
        local ax = bar_x + bar_w - aw - 4 * SCALE

        local rev_lbl = "Diff"
        local rw = sf:get_width(rev_lbl) + 14 * SCALE
        local rx = ax - rw - 4 * SCALE

        local cy_txt = bar_y + math.floor((bar_h - sf_h) / 2)
        renderer.draw_rect(rx, bar_y + 2 * SCALE, rw, bar_h - 4 * SCALE, P.bg_btn)
        draw_rect_outline(rx, bar_y + 2 * SCALE, rw, bar_h - 4 * SCALE, P.border)
        renderer.draw_text(sf, rev_lbl, rx + 7 * SCALE, cy_txt, P.fg)

        renderer.draw_rect(ax, bar_y + 2 * SCALE, aw, bar_h - 4 * SCALE, P.bg_btn)
        draw_rect_outline(ax, bar_y + 2 * SCALE, aw, bar_h - 4 * SCALE, act_col)
        renderer.draw_text(sf, act_lbl, ax + 7 * SCALE, cy_txt, act_col)

        local summary_lbl = cp.undone
          and string.format("Reverted %d file%s", cp.changed_count, cp.changed_count == 1 and "" or "s")
          or  string.format("%d file%s (+%d -%d)", cp.changed_count, cp.changed_count == 1 and "" or "s", cp.total_added or 0, cp.total_removed or 0)
        local max_sum_w = math.max(40 * SCALE, rx - (bar_x + 8 * SCALE) - 4 * SCALE)
        renderer.draw_text(sf, truncate_text(sf, summary_lbl, max_sum_w), bar_x + 8 * SCALE, cy_txt, cp.undone and P.fg_muted or P.fg)

        table.insert(self._undo_turn_rects, { x = rx, y = bar_y, w = rw, h = bar_h, kind = "review", cp = cp })
        table.insert(self._undo_turn_rects, { x = ax, y = bar_y, w = aw, h = bar_h, kind = cp.undone and "redo" or "undo", cp = cp })
      end
      line_y = line_y + bar_h + 6 * SCALE
    end

    -- Per-turn Isolated Git Branch Review / Merge / Discard Bar
    if not is_user and type(sess.ai_worktree) == "table" and (sess.ai_worktree.changed_count or 0) > 0 then
      local wt = sess.ai_worktree
      local bar_x = x + pad + msg_pad
      local bar_w = math.max(80 * SCALE, msg_w - 2 * msg_pad)
      local bar_h = 24 * SCALE
      local bar_y = line_y + 2 * SCALE
      if bar_y + bar_h >= chat_top and bar_y <= chat_bot then
        local sf = style.font
        local sf_h = sf:get_height()
        local cy_txt = bar_y + math.floor((bar_h - sf_h) / 2)
        local st = wt.status or "active"
        local good_c = style.good or { 80, 210, 130 }
        local bad_c = style.error or { 235, 85, 85 }
        local accent_c = style.accent or P.fg_accent

        renderer.draw_rect(bar_x, bar_y, bar_w, bar_h, P.bg_darker)
        draw_rect_outline(bar_x, bar_y, bar_w, bar_h, st == "merged" and good_c or (st == "discarded" and P.border or accent_c))

        if st == "merged" or st == "discarded" then
          local done_msg = (st == "merged")
            and string.format("Merged %s → %s (%d files)", tostring(wt.branch), tostring(wt.base_branch or "main"), wt.changed_count)
            or  string.format("Discarded branch %s — workspace untouched", tostring(wt.branch))
          renderer.draw_text(sf, truncate_text(sf, done_msg, bar_w - 16 * SCALE), bar_x + 8 * SCALE, cy_txt, st == "merged" and good_c or P.fg_muted)
        else
          local dlbl = "Discard"
          local dw = sf:get_width(dlbl) + 12 * SCALE
          local dx = bar_x + bar_w - dw - 4 * SCALE

          local mlbl = "Merge"
          local mw = sf:get_width(mlbl) + 12 * SCALE
          local mx_b = dx - mw - 4 * SCALE

          local rlbl = "Diff"
          local rw = sf:get_width(rlbl) + 12 * SCALE
          local rx = mx_b - rw - 4 * SCALE

          renderer.draw_rect(rx, bar_y + 2 * SCALE, rw, bar_h - 4 * SCALE, P.bg_btn)
          draw_rect_outline(rx, bar_y + 2 * SCALE, rw, bar_h - 4 * SCALE, P.border)
          renderer.draw_text(sf, rlbl, rx + 6 * SCALE, cy_txt, P.fg)

          renderer.draw_rect(mx_b, bar_y + 2 * SCALE, mw, bar_h - 4 * SCALE, P.bg_btn)
          draw_rect_outline(mx_b, bar_y + 2 * SCALE, mw, bar_h - 4 * SCALE, good_c)
          renderer.draw_text(sf, mlbl, mx_b + 6 * SCALE, cy_txt, good_c)

          renderer.draw_rect(dx, bar_y + 2 * SCALE, dw, bar_h - 4 * SCALE, P.bg_btn)
          draw_rect_outline(dx, bar_y + 2 * SCALE, dw, bar_h - 4 * SCALE, bad_c)
          renderer.draw_text(sf, dlbl, dx + 6 * SCALE, cy_txt, bad_c)

          local sum_s = string.format("%s (%d files +%d -%d)", tostring(wt.branch or "ai"), wt.changed_count, wt.total_added or 0, wt.total_removed or 0)
          renderer.draw_text(sf, truncate_text(sf, sum_s, math.max(40 * SCALE, rx - (bar_x + 8 * SCALE) - 4 * SCALE)), bar_x + 8 * SCALE, cy_txt, P.fg)

          table.insert(self._branch_turn_rects, { x = rx, y = bar_y, w = rw, h = bar_h, kind = "diff", wt = wt })
          table.insert(self._branch_turn_rects, { x = mx_b, y = bar_y, w = mw, h = bar_h, kind = "merge", wt = wt })
          table.insert(self._branch_turn_rects, { x = dx, y = bar_y, w = dw, h = bar_h, kind = "discard", wt = wt })
        end
      end
      line_y = line_y + bar_h + 6 * SCALE
    end

    -- Save bounds for hover/click detection
    local bubble_x, bubble_y = x + pad, ty
    local bubble_w, bubble_h = msg_w, msg_h
    local b_top = math.max(chat_top, bubble_y)
    local b_bot = math.min(chat_bot, bubble_y + bubble_h)
    if b_bot > b_top then
      table.insert(self._copy_rects, {
        x = bubble_x, y = b_top, w = bubble_w, h = b_bot - b_top, text = sess.text, idx = _
      })
    end

    -- Draw copy button if hovered
    if self.hover_copy_idx == _ then
      local is_copied = (self.copy_flash_idx == _)
      local c_w = is_copied and (style.font:get_width("Copied!") + 12 * SCALE) or 24 * SCALE
      local c_h = 24 * SCALE
      local c_x = bubble_x + bubble_w - c_w - 6 * SCALE
      local c_y = bubble_y + 6 * SCALE
      
      if c_y + c_h >= chat_top and c_y <= chat_bot then
        renderer.draw_rect(c_x, c_y, c_w, c_h, P.bg_btn_hl)
        draw_rect_outline(c_x, c_y, c_w, c_h, P.border)
        
        if is_copied then
          renderer.draw_text(style.font, "Copied!", c_x + 6 * SCALE, c_y + math.floor((c_h - style.font:get_height())/2), P.fg_accent)
        else
          -- Custom drawn copy icon (overlapping squares)
          local ix = c_x + math.floor((c_w - 10 * SCALE) / 2)
          local iy = c_y + math.floor((c_h - 10 * SCALE) / 2)
          draw_rect_outline(ix + 3 * SCALE, iy, 7 * SCALE, 7 * SCALE, P.fg)
          renderer.draw_rect(ix, iy + 3 * SCALE, 7 * SCALE, 7 * SCALE, P.bg_btn_hl)
          draw_rect_outline(ix, iy + 3 * SCALE, 7 * SCALE, 7 * SCALE, P.fg)
        end
      end
    end

    -- Borderless inline status text on active AI message while running (no box/pill)
    if is_running_ai then
      local elapsed = system.get_time() - (self:state()._chat_start_time or system.get_time())
      
      -- Determine provider name for context
      local cur_tool = config.ai_sidebar.active_tool or "agy"
      local prov_name = "AI"
      if cur_tool == "cloud_api" then
        local tc = self:_tool_cfg("cloud_api")
        local p = tc.active_provider or (tc.selected_model and tc.selected_model:match("^([^/]+)/"))
        if p == "nvidia" then prov_name = "NVIDIA"
        elseif p == "amd" then prov_name = "AMD Cloud"
        elseif p == "gemini" then prov_name = "Gemini"
        elseif p == "groq" then prov_name = "Groq"
        elseif p == "openai" then prov_name = "OpenAI"
        elseif p == "ollama" then prov_name = "Ollama"
        elseif p then prov_name = p:sub(1,1):upper() .. p:sub(2)
        else prov_name = "Cloud"
        end
      elseif cur_tool == "ollama" then
        prov_name = "Ollama"
      elseif cur_tool == "agy" then
        prov_name = "Aether"
      end

      local function compact_status(st)
        if not st or st == "" then return "" end
        st = st:gsub("%.+$", "")

        -- Handle MCP status updates
        local mcp_cnt, mcp_mat = st:match("^Loaded%s+(%d+)%s+MCP tools%s*%((%d+)%s*matched%)")
        if mcp_cnt and mcp_mat then
          return string.format("Ready (%s MCP tools, %s matched)", mcp_cnt, mcp_mat)
        end
        local mcp_cnt = st:match("^Loaded%s+(%d+)%s+MCP tools")
        if mcp_cnt then
          return string.format("Ready (%s MCP tools)", mcp_cnt)
        end
        local sel_cnt = st:match("^Selected%s+(%d+)%s+most relevant MCP tools") or st:match("^Selected%s+(%d+)%s+MCP tools")
        if sel_cnt then
          return string.format("Ready (%s MCP tools selected)", sel_cnt)
        end
        local ld_cnt, ld_srv = st:match("^Loaded%s+(%d+)%s+tools%s+from%s+server%s+['\"]?([^'\"\r\n]+)['\"]?")
        if not ld_cnt then
          ld_cnt, ld_srv = st:match("^Loaded%s+(%d+)%s+tools%s*%((.-)%)")
        end
        if ld_cnt and ld_srv then
          ld_srv = ld_srv:gsub("^@modelcontextprotocol/server%-", ""):gsub("^server%-", "")
          if #ld_srv > 16 then ld_srv = ld_srv:sub(1, 13) .. "..." end
          return string.format("Connected %s (%s tools)", ld_srv, ld_cnt)
        end
        local srv = st:match("^Loading MCP%s*%((.-)%)") or st:match("^Connecting MCP%s*%((.-)%)")
        if srv then
          srv = srv:gsub("^@modelcontextprotocol/server%-", ""):gsub("^server%-", "")
          if #srv > 16 then srv = srv:sub(1, 13) .. "..." end
          return string.format("Connecting MCP (%s)", srv)
        end
        if st:match("^Loading MCP tools") or st:match("^Connecting MCP tools") then
          return "Connecting MCP tools"
        end
        
        -- Handle "[AGENT] Using tool: foo" or "Using tool: foo"
        local agent_t = st:match("Using tool:%s*([%w_]+)")
        if agent_t then
          if agent_t == "read_file" then return "Reading file"
          elseif agent_t == "write_file" then return "Writing file"
          elseif agent_t == "local_shell" then return "Running command"
          elseif agent_t == "web_search" then return "Searching web"
          else return "Running " .. agent_t:gsub("^mcp__", ""):gsub("^tool_", "")
          end
        end

        -- Handle "Reading <filename> (<pct>%) [step]"
        local f, pct, step = st:match("^Reading%s+(.-)%s+%((%d+%%)%)(.*)")
        if f and pct then
          f = f:match("^%s*(.-)%s*$")
          if #f > 18 then f = f:sub(1, 8) .. "..." .. f:sub(-7) end
          return string.format("Reading %s (%s)%s", f, pct, step or "")
        end
        
        -- Handle "Reading <filename>"
        local f = st:match("^Reading%s+(.-)$")
        if f and not f:find("%(") then
          f = f:match("^%s*(.-)%s*$")
          if #f > 18 then f = f:sub(1, 8) .. "..." .. f:sub(-7) end
          return string.format("Reading %s", f)
        end
        
        -- Handle "Writing <filename> (<lines> lines) [step]"
        local f, lines, step = st:match("^Writing%s+(.-)%s+%((%d+%s+lines)%)(.*)")
        if f and lines then
          f = f:match("^%s*(.-)%s*$")
          if #f > 18 then f = f:sub(1, 8) .. "..." .. f:sub(-7) end
          return string.format("Writing %s (%s)%s", f, lines, step or "")
        end
        local f = st:match("^Writing%s+(.-)$")
        if f and not f:find("%(") then
          f = f:match("^%s*(.-)%s*$")
          if #f > 18 then f = f:sub(1, 8) .. "..." .. f:sub(-7) end
          return string.format("Writing %s", f)
        end
        
        -- Handle "Scanning directory (<cmd>) [step]"
        local cmd, step = st:match("^Scanning directory%s+%((.-)%)(.*)")
        if cmd then
          if #cmd > 16 then cmd = cmd:sub(1, 13) .. "..." end
          return string.format("Scanning directory (%s)%s", cmd, step or "")
        end

        -- Handle "Running <cmd> [step]"
        local cmd, step = st:match("^Running%s+(.-)%s*(%[.*%])$")
        if cmd then
          if #cmd > 16 then cmd = cmd:sub(1, 13) .. "..." end
          return string.format("Running %s %s", cmd, step)
        end
        local cmd = st:match("^Running%s+(.-)$")
        if cmd then
          if #cmd > 16 then cmd = cmd:sub(1, 13) .. "..." end
          return string.format("Running %s", cmd)
        end
        
        -- Handle "Searching '<query>' [step]"
        local q = st:match("^Searching%s+(.-)$")
        if q then
          if #q > 16 then q = q:sub(1, 13) .. "..." end
          return string.format("Searching %s", q)
        end
        
        -- Legacy "Executing tool: ..."
        local f, pct = st:match("^Executing tool:%s*read_file%s*%((.-),%s*(%d+%%)%)")
        if f and pct then
          f = f:match("^%s*(.-)%s*$")
          if #f > 18 then f = f:sub(1, 8) .. "..." .. f:sub(-7) end
          return string.format("Reading %s (%s)", f, pct)
        end
        local f = st:match("^Executing tool:%s*read_file%s*%((.-)%)")
        if f then
          f = f:match("^%s*(.-)%s*$")
          if #f > 18 then f = f:sub(1, 8) .. "..." .. f:sub(-7) end
          return string.format("Reading %s", f)
        end
        local f = st:match("^Executing tool:%s*write_file%s*%((.-)%)")
        if f then
          f = f:match("^%s*(.-)%s*$")
          if #f > 18 then f = f:sub(1, 8) .. "..." .. f:sub(-7) end
          return string.format("Writing %s", f)
        end
        local cmd = st:match("^Executing tool:%s*local_shell%s*%((.-)%)")
        if cmd then
          cmd = cmd:gsub("%.+$", ""):match("^%s*(.-)%s*$")
          if #cmd > 16 then cmd = cmd:sub(1, 13) .. "..." end
          return string.format("Running %s", cmd)
        end
        local q = st:match("^Executing tool:%s*web_search%s*%((.-)%)")
        if q then
          q = q:gsub("%.+$", ""):match("^%s*(.-)%s*$")
          if #q > 16 then q = q:sub(1, 13) .. "..." end
          return string.format("Searching %s", q)
        end
        local tool = st:match("^Executing tool:%s*(.-)$")
        if tool then
          tool = tool:gsub("^mcp__", ""):gsub("^tool_", "")
          return string.format("Running %s", tool)
        end
        
        return st
      end

      -- Dynamic stage status text (switches to amber stall indicator when no chunks arrive >= 12s)
      local st_tab = self:state()
      local stream_idle = (st_tab and st_tab.process and st_tab._last_chunk_at)
        and (system.get_time() - st_tab._last_chunk_at) or 0
      local is_stream_stalled = self:_is_stall_ui_allowed(st_tab) and (stream_idle >= 12.0)
      local status_text
      if is_stream_stalled then
        status_text = string.format("Waiting / stalled (no output %.0fs)", stream_idle)
      elseif st_tab.progress_status and st_tab.progress_status ~= "" then
        status_text = compact_status(st_tab.progress_status)
      elseif elapsed < 1.2 then
        status_text = "Connecting (" .. prov_name .. ")"
      elseif elapsed < 3.5 then
        status_text = "Analyzing context"
      elseif elapsed < 8.0 then
        status_text = "Generating response"
      else
        status_text = "Deep computing"
      end

      -- Animated trailing dots and elapsed time
      local loader_font = style.font
      local dots = string.rep(".", (math.floor(self.tick / 12) % 4))
      local time_str = string.format(" (%.1fs)", elapsed)
      local avail_w = math.max(10 * SCALE, msg_w - 2 * msg_pad)
      
      -- Dot width and time string width
      local dot_w = loader_font:get_width("● ")
      local time_w = loader_font:get_width(time_str)
      
      -- Responsively trim status_text if total string exceeds available bubble width
      local max_status_w = avail_w - dot_w - time_w - 6 * SCALE
      if max_status_w > 20 * SCALE and loader_font:get_width(status_text) > max_status_w then
        while #status_text > 4 and loader_font:get_width(status_text .. "…") > max_status_w do
          status_text = status_text:sub(1, -2)
        end
        status_text = status_text .. "…"
      end

      local loader_h = loader_font:get_height() + 4 * SCALE
      local has_vis_text = (sess.text and sess.text:match("%S") ~= nil and #sess.blocks > 0)
      local loader_y = has_vis_text and (line_y + 4 * SCALE) or (ty + msg_pad)
      local base_x = x + pad + msg_pad
      
      -- Smooth wall-clock opacity sine pulse on accent dot
      local now_dot = system.get_time()
      local pulse = (math.sin(now_dot * 4.5) + 1) * 0.5
      local alpha = math.floor(115 + 140 * pulse)
      local base_dot = is_stream_stalled and { 250, 189, 47 } or P.fg_accent
      local dot_col = { base_dot[1], base_dot[2], base_dot[3], alpha }
      
      local tx = base_x
      local text_y = loader_y + math.floor((loader_h - loader_font:get_height()) / 2)
      
      core.push_clip_rect(base_x, loader_y, avail_w, loader_h)
      draw_text_emoji(loader_font, "●", tx, text_y, dot_col)
      tx = tx + dot_w
      renderer.draw_text(loader_font, status_text .. dots, tx, text_y, is_stream_stalled and { 250, 189, 47 } or (P.fg_dim or P.fg))
      tx = tx + loader_font:get_width(status_text .. dots)
      renderer.draw_text(loader_font, time_str, tx, text_y, P.fg_muted)
      core.pop_clip_rect()
    end
    end -- outer viewport card culling

    -- Role label badge ("YOU" / "✦ CLOUD AI" etc.) — 100% opaque solid background drawn above card body
    if badge_start_y + msg_h + lh_f >= chat_top and badge_start_y <= chat_bot then
      local tid  = config.ai_sidebar.active_tool or "agy"
      local tdef = AI_TOOLS.get(tid)

      local role_name = is_user and "YOU" or (tdef and tdef.name:upper() or "AETHER")
      local role_lbl = is_user and role_name or ("✦ " .. role_name)
      local badge_h = style.font:get_height() + 4 * SCALE
      local badge_w = style.font:get_width(role_lbl) + 12 * SCALE
      local max_stick_y = math.min(chat_bot - badge_h, badge_start_y + lh_f + 6 * SCALE + msg_h - badge_h)
      local badge_y = math.max(chat_top, math.min(badge_start_y, math.max(badge_start_y, max_stick_y)))

      local base_src = P.bg_darker or P.bg
      local badge_bg
      local badge_fg
      local badge_border
      if is_user then
        local ubg = P.bg_user_msg or P.bg_btn or base_src
        badge_bg = { ubg[1], ubg[2], ubg[3], 255 }
        badge_fg = { P.fg[1], P.fg[2], P.fg[3], 255 }
        badge_border = { P.border[1], P.border[2], P.border[3], 255 }
      else
        local ac = P.fg_accent
        local r = math.floor((base_src[1] or 30) * 0.78 + ac[1] * 0.22 + 0.5)
        local g = math.floor((base_src[2] or 30) * 0.78 + ac[2] * 0.22 + 0.5)
        local b = math.floor((base_src[3] or 30) * 0.78 + ac[3] * 0.22 + 0.5)
        badge_bg = { r, g, b, 255 }
        badge_fg = { ac[1], ac[2], ac[3], 255 }
        badge_border = {
          math.floor((P.border[1] or 80) * 0.55 + ac[1] * 0.45 + 0.5),
          math.floor((P.border[2] or 80) * 0.55 + ac[2] * 0.45 + 0.5),
          math.floor((P.border[3] or 80) * 0.55 + ac[3] * 0.45 + 0.5),
          255
        }
      end

      renderer.draw_rect(x + pad, badge_y, badge_w, badge_h, badge_bg)
      draw_rect_outline(x + pad, badge_y, badge_w, badge_h, badge_border)
      renderer.draw_text(style.font, role_lbl, x + pad + 6 * SCALE, badge_y + 2 * SCALE, badge_fg)
    end

    ty = ty + msg_h + 6 * SCALE
    total_h = total_h + style.font:get_height() + 6 * SCALE + msg_h + 6 * SCALE
  end

  local bottom_pad = math.max(160 * SCALE, input_h + 40 * SCALE)
  local st_c = self:state()
  st_c.max_scroll = math.max(0, (total_h + bottom_pad) - chat_h)
  if st_c.scroll_to_bottom then
    st_c.target_scroll_y = st_c.max_scroll
    if math.abs((st_c.scroll_y or 0) - st_c.max_scroll) <= 1 then
      st_c.scroll_y = st_c.max_scroll
    end
    st_c.scroll_to_bottom = false
  end

  -- Modern subtle scrollbar indicator for chat view
  if st_c.max_scroll > 0 then
    local sb_w = 4 * SCALE
    local sb_x = x + w - sb_w - 2 * SCALE
    local scroll_pct = math.max(0, math.min(1, (st_c.scroll_y or 0) / st_c.max_scroll))
    local sb_h = math.max(20 * SCALE, math.floor((chat_h / (total_h + bottom_pad)) * chat_h))
    local sb_y = chat_top + math.floor(scroll_pct * (chat_h - sb_h))
    ui_s.fill_alpha(_C_SCROLL_THUMB, P.border, 120)
    renderer.draw_rect(sb_x, sb_y, sb_w, sb_h, _C_SCROLL_THUMB)
  end

  core.pop_clip_rect()

  -- ═══════════════════════════════════════════════════════════════════
  -- MENTION POPUP
  -- ═══════════════════════════════════════════════════════════════════
  if self:state().mention_suggestions and #self:state().mention_suggestions > 0 then
    local pop_w = w - 2 * pad
    local item_h = style.font:get_height() + 8 * SCALE
    local pop_h = #self:state().mention_suggestions * item_h
    local pop_x = x + pad
    local pop_y = inp_y - pop_h - 4 * SCALE
    self._mention_popup_rect = { x = pop_x, y = pop_y, w = pop_w, h = pop_h }
    self._mention_item_rects = {}
    
    renderer.draw_rect(pop_x, pop_y, pop_w, pop_h, P.bg_darker)
    draw_rect_outline(pop_x, pop_y, pop_w, pop_h, P.border)
    
    for i, item in ipairs(self:state().mention_suggestions) do
      local iy = pop_y + (i - 1) * item_h
      table.insert(self._mention_item_rects, { x = pop_x, y = iy, w = pop_w, h = item_h, idx = i, item = item })
      local is_sel = (i == self:state().mention_idx)
      renderer.draw_rect(pop_x, iy, pop_w, item_h, is_sel and P.bg_btn_hl or P.bg_darker)

      local item_type = type(item) == "table" and item.type or "file"
      local item_name = type(item) == "table" and (item.name or item.full_path) or tostring(item)
      local badge     = type(item) == "table" and (item.badge or (item_type == "dir" and "[DIR]" or "[FILE]")) or "[FILE]"

      local badge_color = (item_type == "dir") and P.fg_accent or P.fg_muted
      local text_color  = is_sel and P.fg_accent or P.fg

      -- Draw badge
      renderer.draw_text(style.font, badge, pop_x + 8 * SCALE, iy + 4 * SCALE, badge_color)
      local badge_w = style.font:get_width(badge .. "  ")

      -- Draw file / folder name
      renderer.draw_text(style.font, item_name, pop_x + 8 * SCALE + badge_w, iy + 4 * SCALE, text_color)
    end
  end

  -- Removed tool picker dropdown as it is now a segmented control in the header


  -- MODEL PICKER DROPDOWN: drawn last to overlay pills and chat
  if self.show_model_picker then
    local mf     = style.font
    local sf     = style.code_font or style.font
    local item_h = mf:get_height() + 4 * SCALE -- Reduced height for compactness
    local cur_tool_mp = config.ai_sidebar.active_tool or "cloud_api"
    -- Show provider toggle strip in both Cloud API mode AND Gemini mode (so switching providers never hides it!)
    local is_cloud = (cur_tool_mp == "cloud_api" or cur_tool_mp == "gemini")
    local list   = self.model_list or {}
    local active_prov = nil
    if is_cloud then
      local tc = self:_tool_cfg("cloud_api")
      local fallback_p = (cur_tool_mp == "gemini") and "gemini"
        or tc.active_provider or (tc.selected_model and tc.selected_model:match("^([^/]+)/")) or "nvidia"
      active_prov = self._mpicker_filter_prov or fallback_p
      list = self:_get_cloud_models_for_provider(active_prov)
    end

    -- Provider Filter Strip inside Model Picker Dropdown (Cloud API mode: zero typing required)
    local prov_strip_h = 0
    local prov_rows = {}
    if is_cloud then
      local cur_rx = x + pad
      local row_idx = 1
      local max_rx = x + w - pad
      local pill_h = sf:get_height() + 4 * SCALE
      prov_rows[1] = {}
      for _, po in ipairs(_CLOUD_PROVIDER_ORDER) do
        local pw = sf:get_width(po.label) + 10 * SCALE
        if cur_rx + pw > max_rx and #prov_rows[row_idx] > 0 then
          row_idx = row_idx + 1
          prov_rows[row_idx] = {}
          cur_rx = x + pad
        end
        table.insert(prov_rows[row_idx], { id = po.id, label = po.label, x = cur_rx, w = pw, h = pill_h })
        cur_rx = cur_rx + pw + 4 * SCALE
      end
      prov_strip_h = #prov_rows * (pill_h + 4 * SCALE) + 6 * SCALE
    end

    local total_items = (#list == 0) and 1 or #list
    local max_rows = 11
    local rows   = math.min(max_rows, total_items)
    local list_h = rows * item_h + 6 * SCALE
    local pop_h  = prov_strip_h + list_h
    
    self.model_max_scroll = math.max(0, total_items * item_h + 6 * SCALE - list_h)
    self.model_scroll_y = math.max(0, math.min(self.model_max_scroll, self.model_scroll_y or 0))

    local pop_y  = y + 52 * SCALE
    if self._model_rect then
      pop_y = math.max(y + 4 * SCALE, self._model_rect.y - pop_h - 4 * SCALE)
    end
    self._mpicker_popup_rect = { x = x, y = pop_y, w = w, h = pop_h }
    renderer.draw_rect(x, pop_y, w, pop_h, P.bg_dark)
    draw_rect_outline(x, pop_y, w, pop_h, P.border)

    self._mpicker_prov_rects = {}
    if is_cloud and prov_strip_h > 0 then
      local py_cur = pop_y + 4 * SCALE
      local pill_h = sf:get_height() + 4 * SCALE
      for _, row_items in ipairs(prov_rows) do
        for _, pi in ipairs(row_items) do
          local is_pa = (active_prov == pi.id)
          local is_ph = (self.hover_mpicker_prov == pi.id)
          local pbg = is_pa and P.bg_btn_hl or (is_ph and P.bg_btn or _COLOR_CACHE_22)
          local pfg = is_pa and P.fg_accent or (is_ph and P.fg or P.fg_muted)
          renderer.draw_rect(pi.x, py_cur, pi.w, pill_h, pbg)
          draw_rect_outline(pi.x, py_cur, pi.w, pill_h, is_pa and P.fg_accent or P.border)
          renderer.draw_text(sf, pi.label, pi.x + 5 * SCALE, py_cur + 2 * SCALE, pfg)
          table.insert(self._mpicker_prov_rects, { id = pi.id, x = pi.x, y = py_cur, w = pi.w, h = pill_h })
        end
        py_cur = py_cur + pill_h + 4 * SCALE
      end
      renderer.draw_rect(x + 4 * SCALE, pop_y + prov_strip_h - 2 * SCALE, w - 8 * SCALE, 1 * SCALE, P.border)
    end

    local list_top = pop_y + prov_strip_h
    core.push_clip_rect(x, list_top, w, list_h)

    self._mpicker_rects = {}
    if #list == 0 then
      renderer.draw_text(mf,
        self.model_proc and "Fetching models..." or "No models found for provider.",
        x + pad, list_top + 3 * SCALE + math.floor((item_h - mf:get_height()) / 2) - self.model_scroll_y, P.fg_muted)
    else
      for i, m in ipairs(list) do
        local ry     = list_top + 3 * SCALE + (i - 1) * item_h - self.model_scroll_y
        
        if ry + item_h >= list_top and ry <= list_top + list_h then
          local is_sel = (self:_active_model() == m.name) or (config.antigravity.selected_model == m.name)
          local is_hov = (self.hover_model_idx == i) and not m.limited
          local rbg    = is_sel and P.bg_btn_hl or is_hov and P.bg_btn or P.bg_dark
          renderer.draw_rect(x, ry, w, item_h, rbg)
          
          local label = m.name
          local is_limited = m.limited
          local fg
          if is_limited then
            fg = _COLOR_CACHE_11
          elseif is_sel then
            fg = P.fg_accent
          elseif is_hov then
            fg = P.fg
          else
            fg = P.fg
          end

          -- Show compact provider prefix when viewing "All", or bare model when filtered to single provider
          local disp_name = label
          if is_cloud and active_prov ~= "all" and disp_name:find("/") then
            disp_name = disp_name:match("^[^/]+/(.+)") or disp_name
          end

          -- Right side elements (drawn from right to left)
          local right_x = x + w - pad
          if m.usage then
            local ufg = is_limited and _COLOR_CACHE_7 or P.fg_muted
            local disp_usage = m.usage
            if is_limited then disp_usage = disp_usage .. " [No Quota]" end
            local uw = mf:get_width(disp_usage)
            renderer.draw_text(mf, disp_usage, right_x - uw,
              ry + math.floor((item_h - mf:get_height()) / 2), ufg)
            right_x = right_x - uw - 6 * SCALE
          end

          if is_limited and not m.usage then
            local tag = "[Pro Tier]"
            local tw = mf:get_width(tag)
            renderer.draw_text(mf, tag, right_x - tw,
              ry + math.floor((item_h - mf:get_height()) / 2),
              _COLOR_CACHE_7)
            right_x = right_x - tw - 6 * SCALE
          elseif is_sel and not m.usage then
            local tag = "[v]"
            local tw = mf:get_width(tag)
            renderer.draw_text(mf, tag, right_x - tw,
              ry + math.floor((item_h - mf:get_height()) / 2), P.dot_run)
            right_x = right_x - tw - 6 * SCALE
          end

          -- Category label badge (e.g. [Instruct], [Coder], [Reasoning], [Bolt], [Lightning], etc.)
          local cat_label, cat_col = get_model_category_badge(label)
          if cat_label then
            local badge_str = "[" .. cat_label .. "]"
            local bw = mf:get_width(badge_str)
            renderer.draw_text(mf, badge_str, right_x - bw,
              ry + math.floor((item_h - mf:get_height()) / 2), cat_col or P.fg_muted)
            right_x = right_x - bw - 6 * SCALE
          end

          -- Truncate left label if it exceeds remaining width
          local max_name_w = math.max(20 * SCALE, right_x - (x + pad) - 4 * SCALE)
          while mf:get_width(disp_name) > max_name_w and #disp_name > 4 do
            disp_name = disp_name:sub(1, -2)
          end
          if disp_name ~= label and disp_name ~= (label:match("^[^/]+/(.+)") or label) then
            disp_name = disp_name:match("^%s*(.-)%s*$") .. ".."
          end

          renderer.draw_text(mf, disp_name, x + pad,
            ry + math.floor((item_h - mf:get_height()) / 2), fg)

          -- Insert rect for hit testing only if it is visible
          table.insert(self._mpicker_rects, { x=x, y=ry, w=w, h=item_h, idx=i, model=m })
        end
      end
    end
    core.pop_clip_rect()
  end
  
  -- USAGE MODAL VIEW
  if self.show_usage_view then
    -- dim bg
    renderer.draw_rect(x, y, w, h, _COLOR_CACHE_23)
    
    local mw = w - 40 * SCALE
    local mh = h - 60 * SCALE
    local mx = x + 20 * SCALE
    local my = y + 30 * SCALE
    
    renderer.draw_rect(mx, my, mw, mh, P.bg)
    draw_rect_outline(mx, my, mw, mh, P.border)
    
    local pad = 10 * SCALE
    -- Header
    renderer.draw_text(style.font, "Usage & Quotas", mx + pad, my + pad, P.fg_accent)
    
    -- Close X
    local cx = mx + mw - pad - style.icon_font:get_width("C")
    local cy = my + pad
    renderer.draw_text(style.icon_font, "C", cx, cy, P.fg_muted)
    self._usage_close_rect = { x = cx, y = cy, w = style.icon_font:get_width("C") + 8 * SCALE, h = style.icon_font:get_height() }
    
    local div_y = my + pad + style.font:get_height() + 8 * SCALE
    renderer.draw_rect(mx + pad, div_y, mw - 2 * pad, 1 * SCALE, P.border)
    
    -- Text area
    local text_y = div_y + 8 * SCALE
    local text_h = mh - (text_y - my) - pad
    
    core.push_clip_rect(mx + pad, text_y, mw - 2 * pad, text_h)
    local ty = text_y - (self.usage_scroll_y or 0)
    
    if not self.usage_head_font then
      self.usage_head_font = style.font:copy(math.floor(style.font:get_height() * 1.15))
      self.usage_sub_font = style.font:copy(math.floor(style.font:get_height() * 1.05))
    end
    
    self._usage_links = {}
    local u_src = self.usage_text or ""
    local u_w = mw - 2 * pad
    if self._usage_wrap_src ~= u_src or self._usage_wrap_w ~= u_w or not self._usage_wrap_lines then
      self._usage_wrap_src = u_src
      self._usage_wrap_w = u_w
      self._usage_wrap_lines = wrap_raw_text(style.code_font, u_src, u_w)
    end
    for _, line in ipairs(self._usage_wrap_lines) do
      local active_font = style.code_font
      local is_bold = false
      
      if line:match("^%s*Account:") or line:match("GitHub Copilot Usage") or line:match("Cloud AI %(API%) Usage") then
        active_font = self.usage_sub_font
        is_bold = true
      elseif line:match("^%u[%u%s]+MODELS%s*$") then
        active_font = self.usage_head_font
        is_bold = true
      end
      
      local lh = active_font:get_height()
      if ty + lh >= text_y and ty <= text_y + text_h then
        local url_start, url_end = line:find("https?://%S+")
        if url_start then
          local pre = line:sub(1, url_start - 1)
          local url = line:sub(url_start, url_end)
          local post = line:sub(url_end + 1)
          
          local lx = mx + pad
          lx = renderer.draw_text(active_font, pre, lx, ty, P.fg)
          local ux = lx
          
          -- Check hover
          local mx_mouse, my_mouse = core.root_view.mouse.x, core.root_view.mouse.y
          local hover_link = false
          if self._usage_links_hover and self._usage_links_hover == url then hover_link = true end
          
          local link_col = hover_link and P.fg_accent or (style.accent or _COLOR_CACHE_8)
          lx = renderer.draw_text(active_font, url, lx, ty, link_col)
          renderer.draw_rect(ux, ty + lh - 2 * SCALE, lx - ux, 1 * SCALE, link_col)
          
          renderer.draw_text(active_font, post, lx, ty, P.fg)
          
          local uy1 = math.max(text_y, ty)
          local uy2 = math.min(text_y + text_h, ty + lh)
          if uy2 > uy1 then
            table.insert(self._usage_links, { x = ux, y = uy1, w = lx - ux, h = uy2 - uy1, url = url })
          end
        else
          renderer.draw_text(active_font, line, mx + pad, ty, P.fg)
          if is_bold then
            renderer.draw_text(active_font, line, mx + pad + 1, ty, P.fg)
          end
        end
      end
      ty = ty + lh + 2 * SCALE
      if active_font == self.usage_head_font then ty = ty + 4 * SCALE end
    end
    core.pop_clip_rect()
    
    self.usage_max_scroll = math.max(0, ty + (self.usage_scroll_y or 0) - text_y - text_h)
  end

  -- TEAM BUILDER MODAL (Role + Provider + Model Dropdowns — zero typing needed)
  if self.show_team_modal then
    renderer.draw_rect(x, y, w, h, _COLOR_CACHE_23)
    local mw = w - 28 * SCALE
    local mh = h - 44 * SCALE
    local mx = x + 14 * SCALE
    local my = y + 22 * SCALE
    renderer.draw_rect(mx, my, mw, mh, P.bg)
    draw_rect_outline(mx, my, mw, mh, P.border)

    local pad = 10 * SCALE
    local sf = style.code_font or style.font
    local lh = sf:get_height()
    local row_h = lh + 5 * SCALE

    renderer.draw_text(style.font, "Team Swarm Builder", mx + pad, my + pad, P.fg_accent)
    local close_txt = "X"
    local cx = mx + mw - pad - style.font:get_width(close_txt) - 4 * SCALE
    local cy = my + pad
    renderer.draw_text(style.font, close_txt, cx, cy, self._team_hover == "close" and P.fg_accent or P.fg_muted)
    self._team_close_rect = { x = cx - 4 * SCALE, y = cy - 2 * SCALE, w = style.font:get_width(close_txt) + 10 * SCALE, h = style.font:get_height() + 4 * SCALE }

    local cy_cur = my + pad + style.font:get_height() + 6 * SCALE
    renderer.draw_rect(mx + pad, cy_cur, mw - 2 * pad, 1 * SCALE, P.border)
    cy_cur = cy_cur + 8 * SCALE

    self._team_dd_role_rect = nil
    self._team_dd_prov_rect = nil
    self._team_dd_model_rect = nil
    self._team_dd_popup_rect = nil
    self._team_dd_items = {}
    self._team_btn_rects = {}
    self._team_rm_rects = {}

    local function draw_dd_box(bx, by, bw, bh, lbl, val, is_open, is_hov)
      renderer.draw_text(sf, lbl, bx, by, P.fg_muted)
      local box_y = by + lh + 3 * SCALE
      renderer.draw_rect(bx, box_y, bw, bh, (is_open or is_hov) and P.bg_btn_hl or P.bg_dark)
      draw_rect_outline(bx, box_y, bw, bh, is_open and P.fg_accent or P.border)
      local chev = is_open and " ^" or " v"
      local disp = tostring(val or "")
      local max_vw = math.max(20 * SCALE, bw - 14 * SCALE - sf:get_width(chev))
      while sf:get_width(disp) > max_vw and #disp > 4 do
        disp = disp:sub(1, -2)
      end
      if disp ~= tostring(val or "") then disp = disp .. ".." end
      renderer.draw_text(sf, disp, bx + 6 * SCALE, box_y + math.floor((bh - lh) / 2), is_open and P.fg_accent or P.fg)
      renderer.draw_text(sf, chev, bx + bw - 6 * SCALE - sf:get_width(chev), box_y + math.floor((bh - lh) / 2), is_open and P.fg_accent or P.fg_muted)
      return { x = bx, y = box_y, w = bw, h = bh }
    end

    local dd_h = lh + 8 * SCALE
    local half_w = math.floor((mw - 2 * pad - 8 * SCALE) / 2)
    local cur_prov = self.team_provider or "nvidia"
    local prov_disp = cur_prov:upper()
    for _, po in ipairs(_CLOUD_PROVIDER_ORDER) do
      if po.id == cur_prov then prov_disp = po.label; break end
    end

    -- 1 & 2. Role Dropdown + Provider Dropdown side-by-side
    self._team_dd_role_rect = draw_dd_box(mx + pad, cy_cur, half_w, dd_h, "1. Role", self.team_role or "Architect", self.team_open_dd == "role", self._team_hover == "dd:role")
    self._team_dd_prov_rect = draw_dd_box(mx + pad + half_w + 8 * SCALE, cy_cur, mw - 2 * pad - half_w - 8 * SCALE, dd_h, "2. Provider", prov_disp, self.team_open_dd == "provider", self._team_hover == "dd:provider")
    cy_cur = cy_cur + lh + 3 * SCALE + dd_h + 8 * SCALE

    -- 3. Model Dropdown (full width)
    local prov_models = self:_get_cloud_models_for_provider(cur_prov)
    if (not self.team_model or self.team_model == "") and #prov_models > 0 then
      self.team_model = prov_models[1].name
    end
    local mod_disp = (self.team_model or "Select model"):match("^[^/]+/(.+)") or (self.team_model or "Select model")
    self._team_dd_model_rect = draw_dd_box(mx + pad, cy_cur, mw - 2 * pad, dd_h, "3. Model", mod_disp, self.team_open_dd == "model", self._team_hover == "dd:model")
    cy_cur = cy_cur + lh + 3 * SCALE + dd_h + 10 * SCALE

    -- Add Agent Action Button
    local add_lbl = string.format("+ Add %s Agent", self.team_role or "Architect")
    local add_w = math.min(mw - 2 * pad, sf:get_width(add_lbl) + 20 * SCALE)
    local btn_h = lh + 8 * SCALE
    local is_add_hov = (self._team_hover == "btn:add")
    renderer.draw_rect(mx + pad, cy_cur, add_w, btn_h, is_add_hov and P.bg_btn_hl or P.bg_btn)
    draw_rect_outline(mx + pad, cy_cur, add_w, btn_h, P.fg_accent)
    renderer.draw_text(sf, add_lbl, mx + pad + 10 * SCALE, cy_cur + 4 * SCALE, P.fg_accent)
    table.insert(self._team_btn_rects, { id = "add", x = mx + pad, y = cy_cur, w = add_w, h = btn_h })
    cy_cur = cy_cur + btn_h + 10 * SCALE

    -- 4. Current Team Roster (generous height now that Role/Provider/Model are dropdowns)
    local draft = self.team_draft or {}
    local footer_h = btn_h + 12 * SCALE
    renderer.draw_text(sf, string.format("Team Roster (%d agents · parallel workers + last Hunter):", #draft), mx + pad, cy_cur, P.fg_muted)
    cy_cur = cy_cur + lh + 4 * SCALE
    local roster_h = math.max(36 * SCALE, (my + mh - footer_h) - cy_cur)

    renderer.draw_rect(mx + pad, cy_cur, mw - 2 * pad, roster_h, P.bg_dark)
    draw_rect_outline(mx + pad, cy_cur, mw - 2 * pad, roster_h, P.border)
    core.push_clip_rect(mx + pad, cy_cur, mw - 2 * pad, roster_h)
    if #draft == 0 then
      renderer.draw_text(sf, "No agents added yet. Use the dropdowns above and click '+ Add'.", mx + pad + 6 * SCALE, cy_cur + 6 * SCALE, P.fg_muted)
    else
      for di, da in ipairs(draft) do
        local ry = cy_cur + 3 * SCALE + (di - 1) * (row_h + 2 * SCALE)
        if ry + row_h <= cy_cur + roster_h then
          local is_last_hunter = (di == #draft and #draft >= 2)
          local role_tag = is_last_hunter and (da.role .. " [Hunter]") or da.role
          local line_txt = string.format("#%d %s · %s/%s", di, role_tag, da.provider, da.model)
          local rm_w = sf:get_width("x") + 10 * SCALE
          local max_lw = mw - 2 * pad - rm_w - 14 * SCALE
          while sf:get_width(line_txt) > max_lw and #line_txt > 12 do
            line_txt = line_txt:sub(1, -2)
          end
          renderer.draw_text(sf, line_txt, mx + pad + 6 * SCALE, ry + 2 * SCALE, is_last_hunter and P.fg_accent or P.fg)
          local rx = mx + mw - pad - rm_w - 4 * SCALE
          local is_rm_hov = (self._team_hover == "rm:" .. tostring(di))
          renderer.draw_rect(rx, ry, rm_w, row_h - 2 * SCALE, is_rm_hov and P.bg_btn_hl or _COLOR_CACHE_22)
          renderer.draw_text(sf, "x", rx + 5 * SCALE, ry + 1 * SCALE, is_rm_hov and P.fg_accent or P.fg_muted)
          table.insert(self._team_rm_rects, { idx = di, x = rx, y = ry, w = rm_w, h = row_h })
        end
      end
    end
    core.pop_clip_rect()

    -- Bottom Save / Clear Buttons
    local bot_y = my + mh - btn_h - 8 * SCALE
    local clr_lbl = "Clear Team"
    local clr_w = sf:get_width(clr_lbl) + 16 * SCALE
    renderer.draw_rect(mx + pad, bot_y, clr_w, btn_h, (self._team_hover == "btn:clear") and P.bg_btn_hl or _COLOR_CACHE_22)
    draw_rect_outline(mx + pad, bot_y, clr_w, btn_h, P.border)
    renderer.draw_text(sf, clr_lbl, mx + pad + 8 * SCALE, bot_y + 4 * SCALE, P.fg_muted)
    table.insert(self._team_btn_rects, { id = "clear", x = mx + pad, y = bot_y, w = clr_w, h = btn_h })

    local save_lbl = "Save & Activate Team"
    local save_w = sf:get_width(save_lbl) + 18 * SCALE
    local save_x = mx + mw - pad - save_w
    renderer.draw_rect(save_x, bot_y, save_w, btn_h, (self._team_hover == "btn:save") and P.bg_btn_hl or P.bg_btn)
    draw_rect_outline(save_x, bot_y, save_w, btn_h, #draft > 0 and P.fg_accent or P.border)
    renderer.draw_text(sf, save_lbl, save_x + 9 * SCALE, bot_y + 4 * SCALE, #draft > 0 and P.fg_accent or P.fg_muted)
    table.insert(self._team_btn_rects, { id = "save", x = save_x, y = bot_y, w = save_w, h = btn_h })

    -- Open Dropdown Overlay Layer (drawn LAST so it floats cleanly above buttons/roster)
    if self.team_open_dd then
      local anchor, opts, cur_val = nil, {}, ""
      if self.team_open_dd == "role" then
        anchor = self._team_dd_role_rect
        cur_val = self.team_role or "Architect"
        for _, rl in ipairs({ "Architect", "Researcher", "Coder", "Reviewer", "Security", "Debugger", "Hunter", "+ Custom" }) do
          table.insert(opts, { id = rl, label = rl })
        end
      elseif self.team_open_dd == "provider" then
        anchor = self._team_dd_prov_rect
        cur_val = cur_prov
        for _, po in ipairs(_CLOUD_PROVIDER_ORDER) do
          if po.id ~= "all" then
            table.insert(opts, { id = po.id, label = po.label })
          end
        end
      elseif self.team_open_dd == "model" then
        anchor = self._team_dd_model_rect
        cur_val = self.team_model or ""
        for _, m in ipairs(prov_models) do
          local d = m.name:match("^[^/]+/(.+)") or m.name
          table.insert(opts, { id = m.name, label = d })
        end
      end

      if anchor and #opts > 0 then
        local px = anchor.x
        local pw = math.max(anchor.w, 130 * SCALE)
        if px + pw > mx + mw - pad then px = math.max(mx + pad, mx + mw - pad - pw) end
        local py = anchor.y + anchor.h + 2 * SCALE
        local max_vis = 8
        local ph = math.min(max_vis, #opts) * row_h + 6 * SCALE
        if py + ph > my + mh - 6 * SCALE then
          py = math.max(my + 6 * SCALE, anchor.y - ph - 2 * SCALE)
        end
        self._team_dd_popup_rect = { x = px, y = py, w = pw, h = ph }
        self.team_model_max_scroll = math.max(0, #opts * row_h + 6 * SCALE - ph)
        local sc_y = (self.team_open_dd == "model") and math.max(0, math.min(self.team_model_max_scroll, self.team_model_scroll or 0)) or 0

        renderer.draw_rect(px, py, pw, ph, P.bg_dark)
        draw_rect_outline(px, py, pw, ph, P.fg_accent)
        core.push_clip_rect(px, py, pw, ph)
        for oi, opt in ipairs(opts) do
          local ry = py + 3 * SCALE + (oi - 1) * row_h - sc_y
          if ry + row_h >= py and ry <= py + ph then
            local is_osel = (opt.id == cur_val)
            local is_ohov = (self._team_hover == "dditem:" .. tostring(oi))
            if is_osel or is_ohov then
              renderer.draw_rect(px + 1 * SCALE, ry, pw - 2 * SCALE, row_h, is_osel and P.bg_btn_hl or P.bg_btn)
            end
            local lbl_txt = opt.label .. (is_osel and " [v]" or "")
            local max_ow = pw - 12 * SCALE
            while sf:get_width(lbl_txt) > max_ow and #lbl_txt > 4 do lbl_txt = lbl_txt:sub(1, -2) end
            renderer.draw_text(sf, lbl_txt, px + 6 * SCALE, ry + 2 * SCALE, is_osel and P.fg_accent or P.fg)
            table.insert(self._team_dd_items, { kind = self.team_open_dd, id = opt.id, idx = oi, x = px, y = ry, w = pw, h = row_h })
          end
        end
        core.pop_clip_rect()
      end
    end
  end

  -- API MANAGEMENT VIEW
  if self.show_api_view then
    -- dim bg
    renderer.draw_rect(x, y, w, h, _COLOR_CACHE_23)
    
    local mw = w - 40 * SCALE
    local mh = h - 60 * SCALE
    local mx = x + 20 * SCALE
    local my = y + 30 * SCALE
    
    renderer.draw_rect(mx, my, mw, mh, P.bg)
    draw_rect_outline(mx, my, mw, mh, P.border)
    
    local pad = 10 * SCALE
    -- Header
    renderer.draw_text(style.font, "API Management", mx + pad, my + pad, P.fg_accent)
    
    -- Close X
    local cx = mx + mw - pad - style.icon_font:get_width("C")
    local cy = my + pad
    local close_col = self._api_hover_close and P.fg_accent or P.fg_muted
    renderer.draw_text(style.icon_font, "C", cx, cy, close_col)
    self._api_close_rect = { x = cx, y = cy, w = style.icon_font:get_width("C") + 8 * SCALE, h = style.icon_font:get_height() }
    
    local div_y = my + pad + style.font:get_height() + 8 * SCALE
    renderer.draw_rect(mx + pad, div_y, mw - 2 * pad, 1 * SCALE, P.border)
    
    -- Text area with clipping & scrolling
    local text_y = div_y + 8 * SCALE
    local ty = text_y - (self.api_scroll_y or 0)
    local lh = style.font:get_height()
    local text_h = my + mh - text_y - pad
    
    self._api_btns = {}
    core.push_clip_rect(mx + pad, text_y, mw - 2 * pad, text_h)
    
    if not self.api_key_status then
      renderer.draw_text(style.font, "Loading API Keys...", mx + pad, ty, P.fg_muted)
    elseif self.api_key_status.status == "error" and (not self.api_key_status.data or next(self.api_key_status.data) == nil) then
      renderer.draw_text(style.font, "Error: " .. tostring(self.api_key_status.err), mx + pad, ty, _COLOR_CACHE_14)
    else
      if self.api_key_status.status == "loading" then
        renderer.draw_text(style.font, "Validating keys in background...", mx + pad, ty, P.fg_muted)
        ty = ty + lh + 4 * SCALE
      end
      local providers = { "nvidia", "groq", "gemini", "amd", "openai", "anthropic", "ollama", "omniroute", "cloudflare" }
      local data = (self.api_key_status and self.api_key_status.data) or {}
      local seen = {}
      for _, p in ipairs(providers) do seen[p] = true end
      for p, _ in pairs(data) do
         if not seen[p] then
             table.insert(providers, p)
         end
      end
      
      for _, p in ipairs(providers) do
        local stat = data[p] or (self.api_key_status.status == "loading" and "checking..." or "missing")
        local p_name = p:sub(1,1):upper() .. p:sub(2)
        if p == "nvidia" then p_name = "NVIDIA"
        elseif p == "amd" then p_name = "AMD Cloud"
        elseif p == "cloudflare" then p_name = "Cloudflare (STT)" end
        if p:find("MCP::") then
           local srv_name, ek = p:match("MCP::(.-)::(.*)")
           p_name = "[MCP:" .. (srv_name or "unknown") .. "] " .. (ek or "Key")
        end

        renderer.draw_rect(mx + pad, ty - 2 * SCALE, mw - 2 * pad, lh + 6 * SCALE, P.bg)
        renderer.draw_text(style.font, p_name, mx + pad, ty, P.fg)
        local status_x = math.max(mx + pad + 95 * SCALE, mx + pad + style.font:get_width(p_name) + 12 * SCALE)
        
        local stat_color = P.fg_muted
        if stat == "valid" then stat_color = _COLOR_CACHE_15
        elseif stat == "expired" then stat_color = _COLOR_CACHE_25
        elseif stat == "checking..." then stat_color = P.fg_muted end
        
        renderer.draw_text(style.font, stat:upper(), status_x, ty, stat_color)
        
        local btn_w = 55 * SCALE
        local btn_x = mx + mw - pad - btn_w
        
        local btn_text = (stat == "missing" or stat == "expired" or stat == "checking...") and "Set Key" or (p == "ollama" and "URL/Key" or "Delete")
        local is_hover = self._api_hover_btn and self._api_hover_btn == p and self._api_hover_action == btn_text
        local btn_bg = is_hover and P.bg_btn_hl or P.bg_btn
        renderer.draw_rect(btn_x, ty, btn_w, lh, btn_bg)
        renderer.draw_text(style.font, btn_text, btn_x + (btn_w - style.font:get_width(btn_text))/2, ty, P.fg)
        
        local by1 = math.max(text_y, ty)
        local by2 = math.min(text_y + text_h, ty + lh)
        if by2 > by1 then
          table.insert(self._api_btns, { p = p, text = btn_text, action = btn_text, x = btn_x, y = by1, w = btn_w, h = by2 - by1 })
        end
        
        if stat == "valid" then
          local edit_w = 38 * SCALE
          local edit_x = btn_x - edit_w - 4 * SCALE
          local is_edit_hover = self._api_hover_btn and self._api_hover_btn == p and self._api_hover_action == "Edit"
          renderer.draw_rect(edit_x, ty, edit_w, lh, is_edit_hover and P.bg_btn_hl or P.bg_btn)
          renderer.draw_text(style.font, "Edit", edit_x + (edit_w - style.font:get_width("Edit"))/2, ty, P.fg)
          if by2 > by1 then
            table.insert(self._api_btns, { p = p, text = "Edit", action = "Edit", x = edit_x, y = by1, w = edit_w, h = by2 - by1 })
          end

          if p ~= "cloudflare" and not p:find("^MCP::") then
            local use_w = 38 * SCALE
            local use_x = edit_x - use_w - 4 * SCALE
            local is_use_hover = self._api_hover_btn and self._api_hover_btn == p and self._api_hover_action == "Use"
            renderer.draw_rect(use_x, ty, use_w, lh, is_use_hover and P.bg_btn_hl or P.bg_btn)
            renderer.draw_text(style.font, "Use", use_x + (use_w - style.font:get_width("Use"))/2, ty, P.fg)
            if by2 > by1 then
              table.insert(self._api_btns, { p = p, text = "Use", action = "Use", x = use_x, y = by1, w = use_w, h = by2 - by1 })
            end
          end
        end
        
        ty = ty + lh + 10 * SCALE
      end
    end
    core.pop_clip_rect()
    self.api_max_scroll = math.max(0, (ty + (self.api_scroll_y or 0)) - text_y - text_h)
  end
end

-- ── Input ──────────────────────────────────────────────────────────────────────
function AGView:on_text_input(text)
  if not text or text == "" then return end
  local clean = text:gsub("\r\n", "\n"):gsub("\r", "\n")
  if #clean > 200 or clean:find("\n") then
    self:on_paste(clean)
    return
  end
  delete_selection(self:state())
  local c = self:state().cursor or #(self:state().input or "")
  local inp = self:state().input or ""
  local before = inp:sub(1, c)
  local after = inp:sub(c + 1)
  self:_push_history(before .. clean .. after, c + #clean)
end

function AGView:_point_in_dropzone(x, y)
  if not self.visible or not self.size or self.size.x <= 24 * SCALE then return false end
  if self.show_api_view or self.show_skills_modal or self.show_history_tree or self.show_usage_view or self.show_team_modal then
    return false
  end
  return x >= self.position.x and x <= self.position.x + self.size.x
     and y >= self.position.y and y <= self.position.y + self.size.y
end

function AGView:_active_drag_info()
  if not self.visible or not self.size or self.size.x <= 24 * SCALE then return nil end
  if self.show_api_view or self.show_skills_modal or self.show_history_tree or self.show_usage_view or self.show_team_modal then
    return nil
  end
  local rv = core.root_view
  if not rv or not rv.mouse then return nil end
  local mx, my = rv.mouse.x, rv.mouse.y
  if not self:_point_in_dropzone(mx, my) then return nil end

  -- 1. Dragging an editor tab from tab bar ("recent tab section")
  local dn = rv.dragged_node
  if dn and dn.dragging and dn.node and dn.node.views then
    local v = dn.node.views[dn.idx]
    if v and v ~= self then
      local nm = (v.doc and (v.doc.filename or v.doc.name)) or (v.get_name and v:get_name()) or v.name or "tab"
      nm = nm:match("([^\\/]+)$") or nm
      return { kind_label = "Tab", label = nm, is_dir = false }
    end
  end

  -- 2. Dragging file/folder from TreeView Explorer (cached TreeView lookup, avoid get_children() every frame)
  local tv = self._cached_tv
  if not tv then
    local ok_tv, mod_tv = pcall(require, "plugins.treeview")
    if ok_tv and mod_tv then
      self._cached_tv = mod_tv
      tv = mod_tv
    end
  end
  if tv and tv.is_dragging and tv.dnd_item then
    local it = tv.dnd_item
    local is_d = (it.type == "dir")
    return { kind_label = is_d and "Folder" or "File", label = it.name or "item", is_dir = is_d }
  end
  return nil
end

function AGView:attach_path(raw_path, source, extra)
  local st = self:state()
  st.attached_items = st.attached_items or {}
  local clean = normalize_clean_path(raw_path)
  if clean == "" then return false end
  local info = system.get_file_info(clean)
  if not info then return false end

  local disp, abs_p = normalize_display_path(clean)
  local key = abs_p:lower()
  for _, existing in ipairs(st.attached_items) do
    if existing.path and existing.path:lower() == key then
      self._drop_flash_until = system.get_time() + 0.55
      core.redraw = true
      return true
    end
  end

  local base_nm = abs_p:match("([^\\/]+)$") or abs_p
  local is_dir = (info.type == "dir")
  local file_cnt = nil
  if is_dir then
    local entries = system.list_dir(abs_p)
    file_cnt = entries and #entries or 0
  end

  table.insert(st.attached_items, {
    kind = is_dir and "dir" or "file",
    path = abs_p,
    display_path = disp,
    name = is_dir and (base_nm .. "/") or base_nm,
    file_count = file_cnt,
    source = source or "drop",
    content = extra and extra.content or nil,
  })
  self._drop_flash_until = system.get_time() + 0.65
  core.redraw = true
  core.log("[Aether] Attached %s: %s", is_dir and "folder" or "file", disp)
  return true
end

function AGView:on_file_dropped(filename, x, y)
  if not self.visible or self.size.x <= 24 * SCALE then return false end
  if not filename or filename == "" then return false end
  if self:attach_path(filename, "os_drop") then
    core.set_active_view(self)
    return true
  end
  return false
end

function AGView:accept_treeview_drop(items, x, y)
  if not self:_point_in_dropzone(x, y) then return false end
  local attached_any = false
  for _, it in ipairs(items or {}) do
    if it and it.abs_filename then
      if self:attach_path(it.abs_filename, "treeview") then
        attached_any = true
      end
    end
  end
  if attached_any then
    core.set_active_view(self)
  end
  return attached_any
end

function AGView:accept_tab_drop(view, x, y, preview_only)
  if not view or view == self then return false end
  if not self:_point_in_dropzone(x, y) then return false end
  local path = nil
  if view.doc then
    path = view.doc.abs_filename or view.doc.filename
  elseif view.filepath or view.file_path or view.path then
    path = view.filepath or view.file_path or view.path
  end

  if path and system.get_file_info(normalize_clean_path(path)) then
    if preview_only then return true end
    local ok = self:attach_path(path, "tab")
    if ok then core.set_active_view(self) end
    return ok
  elseif view.doc and view.doc.lines then
    if preview_only then return true end
    local st = self:state()
    st.attached_items = st.attached_items or {}
    local buf_name = (view.doc.name or (view.get_name and view:get_name()) or "untitled"):gsub("^%*", "")
    local buf_txt = table.concat(view.doc.lines)
    for _, existing in ipairs(st.attached_items) do
      if existing.kind == "buffer" and existing.name == buf_name then
        existing.content = buf_txt
        self._drop_flash_until = system.get_time() + 0.65
        core.set_active_view(self)
        core.redraw = true
        return true
      end
    end
    table.insert(st.attached_items, {
      kind = "buffer",
      path = nil,
      display_path = buf_name,
      name = buf_name,
      content = buf_txt,
      source = "tab",
    })
    self._drop_flash_until = system.get_time() + 0.65
    core.set_active_view(self)
    core.redraw = true
    core.log("[Aether] Attached open tab buffer: %s", buf_name)
    return true
  end
  return false
end

function AGView:on_paste(text)
  if not text or text == "" then return end
  delete_selection(self:state())
  local clean = text:gsub("\r\n", "\n"):gsub("\r", "\n")

  -- Detect pasted file/folder path(s) (e.g. Windows Explorer "Copy as path" or Finder copy)
  local candidate_paths = {}
  local all_valid_paths = true
  local has_lines = false
  for line in (clean .. "\n"):gmatch("([^\n]*)\n") do
    local trimmed = line:match("^%s*(.-)%s*$")
    if trimmed ~= "" then
      has_lines = true
      local norm = normalize_clean_path(trimmed)
      if norm ~= "" and system.get_file_info(norm) then
        table.insert(candidate_paths, norm)
      else
        all_valid_paths = false
        break
      end
    end
  end
  if has_lines and all_valid_paths and #candidate_paths > 0 then
    for _, cp in ipairs(candidate_paths) do
      self:attach_path(cp, "paste")
    end
    return
  end

  local is_long = #clean > 200 or select(2, clean:gsub("\n", "")) >= 2
  local paste_txt = clean
  if is_long then
    local tmp_dir = USERDIR .. PATHSEP .. "tempfiles"
    pcall(system.mkdir, tmp_dir)
    local filename = os.date("pasted_text_%Y%m%d_%H%M%S.txt")
    local filepath = tmp_dir .. PATHSEP .. filename
    local f = io.open(filepath, "wb")
    if f then
      f:write(clean)
      f:close()
      table.insert(self.temp_files, filepath)
      core.log("Saved pasted text to %s", filename)
      paste_txt = " @" .. filename .. " "
    end
  end
  local c = self:state().cursor or #(self:state().input or "")
  local inp = self:state().input or ""
  local before = inp:sub(1, c)
  local after = inp:sub(c + 1)
  self:_push_history(before .. paste_txt .. after, c + #paste_txt)
end

function AGView:on_key_pressed(key, ...)
  if self:state().mention_suggestions and #self:state().mention_suggestions > 0 then
    if key == "up" then
      self:state().mention_idx = math.max(1, self:state().mention_idx - 1)
      core.redraw = true
      return true
    elseif key == "down" then
      self:state().mention_idx = math.min(#self:state().mention_suggestions, self:state().mention_idx + 1)
      core.redraw = true
      return true
    elseif key == "return" or key == "tab" then
      local choice = self:state().mention_suggestions[self:state().mention_idx]
      if type(choice) == "table" and choice.type == "dir" then
        self:state().input = self:state().input:gsub("@[^%s]*$", "@" .. choice.full_path)
        self:_update_mentions()
      else
        local path = type(choice) == "table" and choice.full_path or choice
        self:state().input = self:state().input:gsub("@[^%s]*$", "@" .. path .. " ")
        self:state().mention_suggestions = nil
      end
      self:state().select_anchor = nil
      core.redraw = true
      return true
    elseif key == "escape" then
      self:state().mention_suggestions = nil
      core.redraw = true
      return true
    end
  end

  if self.show_interview_modal and key == "escape" then
    self.show_interview_modal = false
    core.redraw = true
    return true
  end

  if self.show_team_modal and key == "escape" then
    if self.team_open_dd then
      self.team_open_dd = nil
    else
      self.show_team_modal = false
    end
    core.redraw = true
    return true
  end

  if self.show_skills_modal and self.active_skill_preview then
    local page_step = math.max(120 * SCALE, ((self._preview_body_rect and self._preview_body_rect.h) or 300 * SCALE) * 0.8)
    local line_step = 60 * SCALE
    local max_s = self.preview_max_scroll or 0
    if key == "escape" then
      self.active_skill_preview = nil
      self.preview_scroll_y = 0
      self.preview_target_scroll_y = nil
      self.preview_max_scroll = 0
      self._preview_sb_dragging = false
      core.redraw = true
      return true
    elseif key == "down" or key == "j" then
      local cur_t = self.preview_target_scroll_y or self.preview_scroll_y or 0
      self.preview_target_scroll_y = math.max(0, math.min(max_s, cur_t + line_step))
      core.redraw = true
      return true
    elseif key == "up" or key == "k" then
      local cur_t = self.preview_target_scroll_y or self.preview_scroll_y or 0
      self.preview_target_scroll_y = math.max(0, math.min(max_s, cur_t - line_step))
      core.redraw = true
      return true
    elseif key == "pagedown" or key == "space" then
      local cur_t = self.preview_target_scroll_y or self.preview_scroll_y or 0
      self.preview_target_scroll_y = math.max(0, math.min(max_s, cur_t + page_step))
      core.redraw = true
      return true
    elseif key == "pageup" then
      local cur_t = self.preview_target_scroll_y or self.preview_scroll_y or 0
      self.preview_target_scroll_y = math.max(0, math.min(max_s, cur_t - page_step))
      core.redraw = true
      return true
    elseif key == "home" then
      self.preview_target_scroll_y = 0
      core.redraw = true
      return true
    elseif key == "end" then
      self.preview_target_scroll_y = max_s
      core.redraw = true
      return true
    end
  end

  if key == "escape" then
    if self.voice_active then
      self:stop_voice()
      return true
    end
    if self:state().process or self:state().status == "running" then
      self:_stop_tab(self:state(), "\n\n*[Stopped by user]*")
      core.log("Chat generation stopped by user.")
      core.redraw = true
      return true
    end
    if self:state().select_anchor then
      self:state().select_anchor = nil
      core.redraw = true
      return true
    end
  end

  local mods = keymap.modkeys or {}
  local is_shift = (mods["shift"] == true) or (keymap.modkeys and keymap.modkeys["shift"] == true) or (key:find("^shift%+") ~= nil)
  local is_ctrl = (mods["ctrl"] == true) or (keymap.modkeys and keymap.modkeys["ctrl"] == true) or (key:find("^ctrl%+") ~= nil) or (key:find("^cmd%+") ~= nil)

  -- Undo: Ctrl+Z / Cmd+Z
  if key == "ctrl+z" or key == "cmd+z" or (key == "z" and is_ctrl and not is_shift) then
    self:undo()
    return true
  end

  -- Redo: Ctrl+Y / Cmd+Y / Ctrl+Shift+Z / Cmd+Shift+Z
  if key == "ctrl+y" or key == "cmd+y" or key == "ctrl+shift+z" or key == "cmd+shift+z"
     or (key == "y" and is_ctrl) or (key == "z" and is_ctrl and is_shift) then
    self:redo()
    return true
  end

  -- Select All: Ctrl+A / Cmd+A
  if key == "ctrl+a" or key == "cmd+a" or (key == "a" and is_ctrl) then
    self:state().select_anchor = 0
    self:state().cursor = #(self:state().input or "")
    core.redraw = true
    return true
  end

  -- Copy: Ctrl+C / Cmd+C
  if key == "ctrl+c" or key == "cmd+c" or (key == "c" and is_ctrl) then
    local sel_from, sel_to = get_selection_range(self:state())
    if sel_from and sel_to and sel_from < sel_to then
      system.set_clipboard((self:state().input or ""):sub(sel_from + 1, sel_to))
    end
    return true
  end

  -- Cut: Ctrl+X / Cmd+X
  if key == "ctrl+x" or key == "cmd+x" or (key == "x" and is_ctrl) then
    local sel_from, sel_to = get_selection_range(self:state())
    if sel_from and sel_to and sel_from < sel_to then
      system.set_clipboard((self:state().input or ""):sub(sel_from + 1, sel_to))
      local inp = self:state().input or ""
      self:_push_history(inp:sub(1, sel_from) .. inp:sub(sel_to + 1), sel_from)
    end
    return true
  end

  -- Paste: Ctrl+V / Cmd+V
  if key == "ctrl+v" or key == "cmd+v" or (key == "v" and is_ctrl) then
    local clip = system.get_clipboard()
    if clip and #clip > 0 then
      self:on_paste(clip)
    end
    return true
  end

  if (key == "return" or key == "enter" or key == "shift+return" or key == "shift+enter") and is_shift and not is_ctrl then
    -- Shift+Enter: Insert line break
    delete_selection(self:state())
    local c = self:state().cursor or #(self:state().input or "")
    local inp = self:state().input or ""
    local before = inp:sub(1, c)
    local after = inp:sub(c + 1)
    self:_push_history(before .. "\n" .. after, c + 1)
    return true
  end

  if (key == "return" or key == "enter") and not is_ctrl and not is_shift then
    local q = (self:state().input or ""):match("^%s*(.-)%s*$")
    local has_att = self:state().attached_items and #self:state().attached_items > 0
    if q and #q > 0 then
      self:submit(q)
    elseif has_att then
      self:submit("Analyze the attached files/folders.")
    elseif self:state().needs_supervised_approval then
      self:state().needs_supervised_approval = nil
      self:submit("Approved. Proceed with the planned next steps.")
    end
    self:state().input = ""
    self:state().cursor = 0
    self:state().select_anchor = nil
    self:state().history = { { input = "", cursor = 0 } }
    self:state().history_idx = 1
    core.redraw = true
    return true
  end

  if (key == "return" or key == "enter" or key == "ctrl+return" or key == "ctrl+enter") and is_ctrl then
    -- Ctrl+Enter: clear chat
    self:state().sessions = {}
    self:state().input    = ""
    self:state().cursor   = 0
    self:state().select_anchor = nil
    self:state().status   = "idle"
    self:state().has_session = false
    self:state().message_queue = {}
    self:state().history = { { input = "", cursor = 0 } }
    self:state().history_idx = 1
    if self:state().process then pcall(function() graceful_kill(self:state().process) end) end
    self:state().process  = nil
    core.redraw = true
    return true
  end

  if key == "backspace" then
    local sel_from, sel_to = get_selection_range(self:state())
    if sel_from and sel_to and sel_from < sel_to then
      local inp = self:state().input or ""
      self:_push_history(inp:sub(1, sel_from) .. inp:sub(sel_to + 1), sel_from)
      return true
    end
    local c = self:state().cursor or #(self:state().input or "")
    if c > 0 then
      local inp = self:state().input or ""
      local prev_c = utf8_prev(inp, c)
      local before = inp:sub(1, prev_c)
      local after = inp:sub(c + 1)
      self:_push_history(before .. after, prev_c)
    end
    return true
  end

  if key == "delete" then
    local sel_from, sel_to = get_selection_range(self:state())
    if sel_from and sel_to and sel_from < sel_to then
      local inp = self:state().input or ""
      self:_push_history(inp:sub(1, sel_from) .. inp:sub(sel_to + 1), sel_from)
      return true
    end
    local c = self:state().cursor or #(self:state().input or "")
    local inp = self:state().input or ""
    if c < #inp then
      local next_c = utf8_next(inp, c)
      local before = inp:sub(1, c)
      local after = inp:sub(next_c + 1)
      self:_push_history(before .. after, c)
    end
    return true
  end

  local base_key = key:gsub("^shift%+", ""):gsub("^ctrl%+", ""):gsub("^cmd%+", "")

  if base_key == "left" then
    if is_shift then
      if not self:state().select_anchor then
        self:state().select_anchor = self:state().cursor or #(self:state().input or "")
      end
      self:state().cursor = utf8_prev(self:state().input or "", self:state().cursor or #(self:state().input or ""))
    else
      local sel_from, _ = get_selection_range(self:state())
      if sel_from then
        self:state().cursor = sel_from
        self:state().select_anchor = nil
      else
        self:state().cursor = utf8_prev(self:state().input or "", self:state().cursor or #(self:state().input or ""))
        self:state().select_anchor = nil
      end
    end
    core.redraw = true
    return true
  elseif base_key == "right" then
    if is_shift then
      if not self:state().select_anchor then
        self:state().select_anchor = self:state().cursor or 0
      end
      self:state().cursor = utf8_next(self:state().input or "", self:state().cursor or 0)
    else
      local _, sel_to = get_selection_range(self:state())
      if sel_to then
        self:state().cursor = sel_to
        self:state().select_anchor = nil
      else
        self:state().cursor = utf8_next(self:state().input or "", self:state().cursor or 0)
        self:state().select_anchor = nil
      end
    end
    core.redraw = true
    return true
  elseif base_key == "home" then
    local raw_input = self:state().input or ""
    local visual_lines = self._visual_lines or wrap_input_lines(raw_input, style.font, (self.size.x - 20 * SCALE) - 16 * SCALE)
    local cur_line = get_cursor_visual_line_col(visual_lines, raw_input, self:state().cursor)
    local target_byte = get_cursor_byte_from_visual(visual_lines, cur_line, 0)
    if is_shift then
      if not self:state().select_anchor then
        self:state().select_anchor = self:state().cursor or 0
      end
      self:state().cursor = target_byte
    else
      local sel_from, _ = get_selection_range(self:state())
      if sel_from then
        self:state().cursor = sel_from
        self:state().select_anchor = nil
      else
        self:state().cursor = target_byte
        self:state().select_anchor = nil
      end
    end
    core.redraw = true
    return true
  elseif base_key == "end" then
    local raw_input = self:state().input or ""
    local visual_lines = self._visual_lines or wrap_input_lines(raw_input, style.font, (self.size.x - 20 * SCALE) - 16 * SCALE)
    local cur_line = get_cursor_visual_line_col(visual_lines, raw_input, self:state().cursor)
    local line_info = visual_lines[cur_line] or visual_lines[#visual_lines]
    local target_byte = get_cursor_byte_from_visual(visual_lines, cur_line, #(line_info.text or ""))
    if is_shift then
      if not self:state().select_anchor then
        self:state().select_anchor = self:state().cursor or 0
      end
      self:state().cursor = target_byte
    else
      local _, sel_to = get_selection_range(self:state())
      if sel_to then
        self:state().cursor = sel_to
        self:state().select_anchor = nil
      else
        self:state().cursor = target_byte
        self:state().select_anchor = nil
      end
    end
    core.redraw = true
    return true
  end

  if base_key == "up" then
    local raw_input = self:state().input or ""
    local visual_lines = self._visual_lines or wrap_input_lines(raw_input, style.font, (self.size.x - 20 * SCALE) - 16 * SCALE)
    local cur_line, cur_col = get_cursor_visual_line_col(visual_lines, raw_input, self:state().cursor)
    if cur_line > 1 then
      local prev_line = visual_lines[cur_line - 1]
      local cur_line_info = visual_lines[cur_line]
      local target_x = style.font:get_width((cur_line_info.text or ""):sub(1, cur_col))
      local best_col = 0
      local min_dist = math.abs(target_x)
      local i = 0
      local prev_text = prev_line.text or ""
      while i < #prev_text do
        local next_i = utf8_next(prev_text, i)
        local dist = math.abs(style.font:get_width(prev_text:sub(1, next_i)) - target_x)
        if dist < min_dist then
          min_dist = dist
          best_col = next_i
        end
        i = next_i
      end
      local target_byte = get_cursor_byte_from_visual(visual_lines, cur_line - 1, best_col)
      if is_shift then
        if not self:state().select_anchor then
          self:state().select_anchor = self:state().cursor or 0
        end
        self:state().cursor = target_byte
      else
        local sel_from, _ = get_selection_range(self:state())
        if sel_from then
          self:state().cursor = sel_from
          self:state().select_anchor = nil
        else
          self:state().cursor = target_byte
          self:state().select_anchor = nil
        end
      end
      core.redraw = true
      return true
    else
      if not is_shift then
        self:state().scroll_y = math.max(0, self:state().scroll_y - (style.font:get_height() + 2 * SCALE) * 3)
      end
      core.redraw = true
      return true
    end
  end

  if base_key == "down" then
    local raw_input = self:state().input or ""
    local visual_lines = self._visual_lines or wrap_input_lines(raw_input, style.font, (self.size.x - 20 * SCALE) - 16 * SCALE)
    local cur_line, cur_col = get_cursor_visual_line_col(visual_lines, raw_input, self:state().cursor)
    if cur_line < #visual_lines then
      local next_line = visual_lines[cur_line + 1]
      local cur_line_info = visual_lines[cur_line]
      local target_x = style.font:get_width((cur_line_info.text or ""):sub(1, cur_col))
      local best_col = 0
      local min_dist = math.abs(target_x)
      local i = 0
      local next_text = next_line.text or ""
      while i < #next_text do
        local next_i = utf8_next(next_text, i)
        local dist = math.abs(style.font:get_width(next_text:sub(1, next_i)) - target_x)
        if dist < min_dist then
          min_dist = dist
          best_col = next_i
        end
        i = next_i
      end
      local target_byte = get_cursor_byte_from_visual(visual_lines, cur_line + 1, best_col)
      if is_shift then
        if not self:state().select_anchor then
          self:state().select_anchor = self:state().cursor or 0
        end
        self:state().cursor = target_byte
      else
        local _, sel_to = get_selection_range(self:state())
        if sel_to then
          self:state().cursor = sel_to
          self:state().select_anchor = nil
        else
          self:state().cursor = target_byte
          self:state().select_anchor = nil
        end
      end
      core.redraw = true
      return true
    else
      if not is_shift then
        self:state().scroll_y = math.min(self:state().max_scroll, self:state().scroll_y + (style.font:get_height() + 2 * SCALE) * 3)
      end
      core.redraw = true
      return true
    end
  end
  return false
end

-- ── Mouse ──────────────────────────────────────────────────────────────────────
local function ag_point_in(r, px, py)
  return r and px >= r.x and px <= r.x + r.w and py >= r.y and py <= r.y + r.h
end

function AGView:on_mouse_moved(mx, my, ...)
  AGView.super.on_mouse_moved(self, mx, my, ...)
  if not self.visible or not self.size or self.size.x <= 1 then return end

  self.hover_cloud_skill = false
  self.hover_cloud_tools = false
  self.hover_cloud_team = false
  self.hover_market_skill = nil
  self.hover_btn = nil
  self.hover_send = false
  self.hover_header_undo = false
  self.hover_attach = false
  self.hover_attach_chip_idx = nil
  self.hover_attach_chip_del_idx = nil
  self.hover_copy_idx = nil
  self.hover_insert_idx = nil
  self.hover_starter_idx = nil
  self.hover_link_url = nil
  self.hover_queue_run_idx = nil
  self.hover_queue_del_idx = nil
  self.hover_ed_auto_btn = false
  self.hover_auto_btn = false
  self.hover_ro_btn = false
  self.hover_voice_btn = false
  self.hover_stall_btn = nil
  self.hover_model_btn = false
  self.hover_model_idx = nil
  self.hover_hitl = nil
  self.hover_gen_img = nil
  self._tool_hdr_rect_hov = false
  self.hover_tool_idx = nil
  self.hover_hist_btn = false
  self.hover_prune_btn = false
  self._usage_links_hover = nil
  self._api_hover_btn = nil
  self._api_hover_action = nil
  self._api_hover_close = false

  -- Interview modal hover handling
  self.hover_interview_close = false
  self.hover_interview_jd = false
  self.hover_interview_resume = false
  self.hover_interview_resume_file_tab = false
  self.hover_interview_resume_text_tab = false
  self.hover_interview_type = nil
  self.hover_interview_diff = nil
  self.hover_interview_dur = nil
  self.hover_interview_teams = false
  self.hover_interview_teacher = false
  self.hover_interview_preset = false
  self.hover_interview_lang = false
  self.hover_interview_src = false
  self.hover_interview_start = false
  self.hover_interview_cancel = false

  if self.show_interview_modal then
    if ag_point_in(self._interview_close_btn, mx, my) then
      self.hover_interview_close = true
    elseif ag_point_in(self._interview_jd_text_btn, mx, my) then
      self.hover_interview_jd = true
    elseif ag_point_in(self._interview_resume_file_tab, mx, my) then
      self.hover_interview_resume_file_tab = true
    elseif ag_point_in(self._interview_resume_text_tab, mx, my) then
      self.hover_interview_resume_text_tab = true
    elseif ag_point_in(self._interview_resume_btn, mx, my) then
      self.hover_interview_resume = true
    elseif ag_point_in(self._interview_resume_text_btn, mx, my) then
      self.hover_interview_resume = true
    elseif ag_point_in(self._interview_preset_apply, mx, my) then
      self.hover_interview_preset = true
    elseif self.interview_config.supports_lang and ag_point_in(self._interview_lang_label_btn, mx, my) then
      self.hover_interview_lang = true
    elseif self.interview_config.supports_lang and ag_point_in(self._interview_src_label_btn, mx, my) then
      self.hover_interview_src = true
    elseif self._interview_type_btns then
      for i, btn in ipairs(self._interview_type_btns) do
        if ag_point_in(btn, mx, my) then self.hover_interview_type = i; break end
      end
    elseif self._interview_diff_btns then
      for i, btn in ipairs(self._interview_diff_btns) do
        if ag_point_in(btn, mx, my) then self.hover_interview_diff = i; break end
      end
    elseif self._interview_dur_btns then
      for i, btn in ipairs(self._interview_dur_btns) do
        if ag_point_in(btn, mx, my) then self.hover_interview_dur = i; break end
      end
    elseif ag_point_in(self._interview_teams_btn, mx, my) then
      self.hover_interview_teams = true
    elseif self.interview_config.no_resume and ag_point_in(self._interview_teacher_btn, mx, my) then
      self.hover_interview_teacher = true
    elseif self._interview_start_btn and ag_point_in(self._interview_start_btn, mx, my) then
      self.hover_interview_start = true
    elseif self._interview_cancel_btn and ag_point_in(self._interview_cancel_btn, mx, my) then
      self.hover_interview_cancel = true
    end
    core.request_cursor("hand")
    core.redraw = true
    return
  end

  -- 1b. Full isolation for Team Builder Modal
  if self.show_team_modal then
    local thov = nil
    if self.team_open_dd and ag_point_in(self._team_dd_popup_rect, mx, my) then
      for _, r in ipairs(self._team_dd_items or {}) do
        if ag_point_in(r, mx, my) then thov = "dditem:" .. tostring(r.idx); break end
      end
    elseif ag_point_in(self._team_close_rect, mx, my) then thov = "close"
    elseif ag_point_in(self._team_dd_role_rect, mx, my) then thov = "dd:role"
    elseif ag_point_in(self._team_dd_prov_rect, mx, my) then thov = "dd:provider"
    elseif ag_point_in(self._team_dd_model_rect, mx, my) then thov = "dd:model"
    else
      for _, r in ipairs(self._team_btn_rects or {}) do
        if ag_point_in(r, mx, my) then thov = "btn:" .. r.id; break end
      end
      if not thov then
        for _, r in ipairs(self._team_rm_rects or {}) do
          if ag_point_in(r, mx, my) then thov = "rm:" .. tostring(r.idx); break end
        end
      end
    end
    self._team_hover = thov
    core.request_cursor(thov and "hand" or "arrow")
    local sig = "tm:" .. tostring(thov)
    if sig ~= self._last_hover_sig then
      self._last_hover_sig = sig
      core.redraw = true
    end
    return
  end

  -- 1. Full isolation for API Management View (prevent any background click-through or hovers)
  if self.show_api_view then
    local hit_close = ag_point_in(self._api_close_rect, mx, my)
    if hit_close then
      self._api_hover_close = true
    elseif self._api_btns then
      for _, btn in ipairs(self._api_btns) do
        if ag_point_in(btn, mx, my) then
          self._api_hover_btn = btn.p
          self._api_hover_action = btn.action
          break
        end
      end
    end
    local sig = "api:" .. tostring(self._api_hover_close) .. ":" .. tostring(self._api_hover_btn) .. ":" .. tostring(self._api_hover_action)
    core.request_cursor((self._api_hover_close or self._api_hover_btn) and "hand" or "arrow")
    if sig ~= self._last_hover_sig then
      self._last_hover_sig = sig
      core.redraw = true
    end
    return
  end

  -- 2. Full isolation for Skills Modal
  if self.show_skills_modal then
    self.hover_market_skill = nil
    self.hover_market_action = nil
    self.hover_market_cat = nil
    self.hover_market_close = nil
    self.hover_market_tab = nil
    self.hover_market_view = nil
    self.hover_market_ref = nil
    self.hover_market_add = nil
    self.hover_market_search = nil
    self.hover_market_search_clear = nil
    self.hover_market_prev = nil
    self.hover_market_next = nil
    self.hover_market_clr_filters = nil
    self.hover_market_add_repo = nil
    self.hover_market_source = nil
    self.hover_preview_close = nil
    self.hover_preview_cancel = nil
    self.hover_preview_config = nil
    self.hover_preview_install = nil
    self.hover_preview_uninstall = nil
    self.hover_preview_repo = nil
    self.hover_preview_sb = nil

    local is_hand = false

    if self.active_tool_config then
      local function check_btn(btn)
        return ag_point_in(btn, mx, my)
      end
      self.hover_cfg_close = nil
      self.hover_cfg_cancel = nil
      self.hover_cfg_test = nil
      self.hover_cfg_save = nil
      self.hover_cfg_auth = nil
      self.hover_cfg_add_var = nil
      self.hover_cfg_edit_cmd = nil
      self.hover_cfg_env_edit = nil
      self.hover_cfg_env_clear = nil

      if check_btn(self._cfg_close_btn) then self.hover_cfg_close = true; is_hand = true
      elseif check_btn(self._cfg_cancel_btn) then self.hover_cfg_cancel = true; is_hand = true
      elseif check_btn(self._cfg_test_btn) then self.hover_cfg_test = true; is_hand = true
      elseif check_btn(self._cfg_save_btn) then self.hover_cfg_save = true; is_hand = true
      elseif check_btn(self._cfg_auth_btn) then self.hover_cfg_auth = true; is_hand = true
      elseif check_btn(self._cfg_add_var_btn) then self.hover_cfg_add_var = true; is_hand = true
      elseif check_btn(self._cfg_edit_cmd_btn) then self.hover_cfg_edit_cmd = true; is_hand = true
      end

      if not is_hand and self._cfg_env_edit_btns then
        for _, eb in ipairs(self._cfg_env_edit_btns) do
          if check_btn(eb) then
            self.hover_cfg_env_edit = eb.key
            is_hand = true
            break
          end
        end
      end
      if not is_hand and self._cfg_env_clear_btns then
        for _, cb in ipairs(self._cfg_env_clear_btns) do
          if check_btn(cb) then
            self.hover_cfg_env_clear = cb.key
            is_hand = true
            break
          end
        end
      end

      core.request_cursor(is_hand and "hand" or "arrow")
      local sig = "cfg:" .. tostring(is_hand) .. ":" .. tostring(self.hover_cfg_close) .. ":" .. tostring(self.hover_cfg_cancel)
                  .. ":" .. tostring(self.hover_cfg_test) .. ":" .. tostring(self.hover_cfg_save) .. ":" .. tostring(self.hover_cfg_auth)
                  .. ":" .. tostring(self.hover_cfg_add_var) .. ":" .. tostring(self.hover_cfg_edit_cmd)
                  .. ":" .. tostring(self.hover_cfg_env_edit) .. ":" .. tostring(self.hover_cfg_env_clear)
      if sig ~= self._last_hover_sig then
        self._last_hover_sig = sig
        core.redraw = true
      end
      return
    end

    if self.active_skill_preview then
      if self._preview_sb_dragging and self._preview_sb_metrics and (self.preview_max_scroll or 0) > 0 then
        local m = self._preview_sb_metrics
        local avail = math.max(1, m.track_h - m.thumb_h)
        local rel_y = math.max(0, math.min(avail, my - m.track_y - (self._preview_sb_drag_off or math.floor(m.thumb_h / 2))))
        self.preview_scroll_y = (rel_y / avail) * self.preview_max_scroll
        self.preview_target_scroll_y = nil
        core.request_cursor("hand")
        core.redraw = true
        return
      end
      local function check_btn(btn)
        return ag_point_in(btn, mx, my)
      end
      if check_btn(self._preview_close_btn) then self.hover_preview_close = true; is_hand = true
      elseif check_btn(self._preview_cancel_btn) then self.hover_preview_cancel = true; is_hand = true
      elseif check_btn(self._preview_config_btn) then self.hover_preview_config = true; is_hand = true
      elseif check_btn(self._preview_install_btn) then self.hover_preview_install = true; is_hand = true
      elseif check_btn(self._preview_uninstall_btn) then self.hover_preview_uninstall = true; is_hand = true
      elseif check_btn(self._preview_repo_btn) then self.hover_preview_repo = true; is_hand = true
      elseif check_btn(self._preview_sb_rect) then self.hover_preview_sb = true; is_hand = true
      end
    else
      local function check_btn(btn)
        return ag_point_in(btn, mx, my)
      end
      local in_clip = ag_point_in(self._market_clip_rect, mx, my)

      if check_btn(self._market_close_btn) then self.hover_market_close = true; is_hand = true
      elseif check_btn(self._market_tab_skills_btn) then self.hover_market_tab = "skills"; is_hand = true
      elseif check_btn(self._market_tab_tools_btn) then self.hover_market_tab = "tools"; is_hand = true
      elseif check_btn(self._market_browse_btn) then self.hover_market_view = "browse"; is_hand = true
      elseif check_btn(self._market_installed_btn) then self.hover_market_view = "installed"; is_hand = true
      elseif check_btn(self._market_manage_btn) then self.hover_market_view = "manage"; is_hand = true
      elseif check_btn(self._market_refresh_btn) then self.hover_market_ref = true; is_hand = true
      elseif check_btn(self._market_add_btn) then self.hover_market_add = true; is_hand = true
      elseif check_btn(self._market_search_clear_btn) then self.hover_market_search_clear = true; is_hand = true
      elseif check_btn(self._market_search_btn) then self.hover_market_search = true; is_hand = true
      elseif check_btn(self._market_add_repo_btn) then self.hover_market_add_repo = true; is_hand = true
      elseif in_clip and check_btn(self._market_prev_btn) then self.hover_market_prev = true; is_hand = true
      elseif in_clip and check_btn(self._market_next_btn) then self.hover_market_next = true; is_hand = true
      elseif in_clip and check_btn(self._market_clear_filters_btn) then self.hover_market_clr_filters = true; is_hand = true
      end

      if not is_hand and self._market_source_chips then
        for _, chip in ipairs(self._market_source_chips) do
          if check_btn(chip) then
            self.hover_market_source = chip.id
            is_hand = true
            break
          end
        end
      end

      if not is_hand and self._market_cat_chips then
        for _, chip in ipairs(self._market_cat_chips) do
          if check_btn(chip) then
            self.hover_market_cat = chip.id
            is_hand = true
            break
          end
        end
      end

      if not is_hand and in_clip and self._market_action_btns then
        for _, btn in ipairs(self._market_action_btns) do
          if check_btn(btn) then
            self.hover_market_action = btn.key
            self.hover_market_skill = btn.item and btn.item.id
            is_hand = true
            break
          end
        end
      end

      if not is_hand and in_clip and self._market_rects then
        for _, r in ipairs(self._market_rects) do
          if check_btn(r) then
            self.hover_market_skill = r.id
            is_hand = true
            break
          end
        end
      end
    end

    core.request_cursor(is_hand and "hand" or "arrow")
    local sig = "mkt:" .. tostring(self.hover_preview_close) .. ":" .. tostring(self.hover_preview_cancel)
                .. ":" .. tostring(self.hover_preview_config) .. ":" .. tostring(self.hover_preview_install)
                .. ":" .. tostring(self.hover_preview_uninstall) .. ":" .. tostring(self.hover_preview_repo) .. ":" .. tostring(self.hover_preview_sb)
                .. ":" .. tostring(self.hover_market_close) .. ":" .. tostring(self.hover_market_tab)
                .. ":" .. tostring(self.hover_market_view) .. ":" .. tostring(self.hover_market_ref)
                .. ":" .. tostring(self.hover_market_add) .. ":" .. tostring(self.hover_market_search_clear)
                .. ":" .. tostring(self.hover_market_search) .. ":" .. tostring(self.hover_market_add_repo)
                .. ":" .. tostring(self.hover_market_prev) .. ":" .. tostring(self.hover_market_next)
                .. ":" .. tostring(self.hover_market_clr_filters) .. ":" .. tostring(self.hover_market_source)
                .. ":" .. tostring(self.hover_market_cat) .. ":" .. tostring(self.hover_market_action)
                .. ":" .. tostring(self.hover_market_skill)
    if sig ~= self._last_hover_sig then
      self._last_hover_sig = sig
      core.redraw = true
    end
    return
  end

  -- 3. Full isolation for Usage View
  if self.show_usage_view then
    local hovering = ag_point_in(self._usage_close_rect, mx, my)
    if hovering then
      core.request_cursor("hand")
    elseif self._usage_links then
      for _, link in ipairs(self._usage_links) do
        if ag_point_in(link, mx, my) then
          self._usage_links_hover = link.url
          core.request_cursor("hand")
          hovering = true
          break
        end
      end
    end
    if not hovering then core.request_cursor("arrow") end
    local sig = "usg:" .. tostring(hovering) .. ":" .. tostring(self._usage_links_hover)
    if sig ~= self._last_hover_sig then
      self._last_hover_sig = sig
      core.redraw = true
    end
    return
  end

  -- 4. Full isolation for Chat Memory Tree View (must precede background chat/chrome checks!)
  if self.show_history_tree then
    self.hover_hist_btn = ag_point_in(self._hist_toggle_rect, mx, my)
    self.hover_prune_btn = ag_point_in(self._hist_prune_rect, mx, my)

    self.hover_hist_action    = nil
    self.hover_hist_bough     = nil
    self.hover_hist_leaf      = nil
    self.hover_hist_leaf_rect = nil
    self.hover_hist_node      = nil

    if self._hist_action_rects then
      for _, r in ipairs(self._hist_action_rects) do
        if ag_point_in(r, mx, my) then
          self.hover_hist_action = r.action .. "_" .. r.thread
          break
        end
      end
    end

    local in_tree_canvas = (not self._hist_tree_bottom) or (my < self._hist_tree_bottom)
    if in_tree_canvas then
      if self._hist_bough_rects then
        for _, r in ipairs(self._hist_bough_rects) do
          if ag_point_in(r, mx, my) then
            self.hover_hist_bough = r.group
            break
          end
        end
      end

      if not self.hover_hist_bough and self._hist_leaf_rects then
        for _, r in ipairs(self._hist_leaf_rects) do
          if ag_point_in(r, mx, my) then
            self.hover_hist_leaf      = r.thread
            self.hover_hist_leaf_rect = r
            if not self.pinned_hist_item then
              self._hover_inspector_item = r.conv
            end
            break
          end
        end
      end

      if not self.hover_hist_bough and not self.hover_hist_leaf and self._hist_node_rects then
        for _, r in ipairs(self._hist_node_rects) do
          if ag_point_in(r, mx, my) then
            self.hover_hist_node = r.thread or r.id
            if not self.pinned_hist_item then
              self._hover_inspector_item = r.conv
            end
            break
          end
        end
      end
    end

    local is_hist_hand = (self.hover_hist_btn or self.hover_prune_btn or self.hover_hist_action
       or self.hover_hist_bough or self.hover_hist_leaf or self.hover_hist_node)
    core.request_cursor(is_hist_hand and "hand" or "arrow")
    local sig = "hist:" .. tostring(self.hover_hist_btn) .. ":" .. tostring(self.hover_prune_btn)
                .. ":" .. tostring(self.hover_hist_action) .. ":" .. tostring(self.hover_hist_bough)
                .. ":" .. tostring(self.hover_hist_leaf) .. ":" .. tostring(self.hover_hist_node)
    if sig ~= self._last_hover_sig then
      self._last_hover_sig = sig
      core.redraw = true
    end
    return
  end

  -- 5. Floating popups above chat/composer (Mention Popup & Model Picker)
  if self:state().mention_suggestions and #self:state().mention_suggestions > 0 and ag_point_in(self._mention_popup_rect, mx, my) then
    local hand = false
    for _, r in ipairs(self._mention_item_rects or {}) do
      if ag_point_in(r, mx, my) then
        self:state().mention_idx = r.idx
        hand = true
        break
      end
    end
    core.request_cursor(hand and "hand" or "arrow")
    local sig = "mnt:" .. tostring(self:state().mention_idx) .. ":" .. tostring(hand)
    if sig ~= self._last_hover_sig then
      self._last_hover_sig = sig
      core.redraw = true
    end
    return
  end

  if self.show_model_picker and ag_point_in(self._mpicker_popup_rect, mx, my) then
    local hand = false
    self.hover_mpicker_prov = nil
    self.hover_model_idx = nil
    for _, pr in ipairs(self._mpicker_prov_rects or {}) do
      if ag_point_in(pr, mx, my) then
        self.hover_mpicker_prov = pr.id
        hand = true
        break
      end
    end
    if not hand and self._mpicker_rects then
      for _, r in ipairs(self._mpicker_rects) do
        if ag_point_in(r, mx, my) then
          local m = r.model or (self.model_list and self.model_list[r.idx])
          if m and not m.limited then
            self.hover_model_idx = r.idx
            hand = true
          end
          break
        end
      end
    end
    core.request_cursor(hand and "hand" or "arrow")
    local sig = "mpk:" .. tostring(self.hover_mpicker_prov) .. ":" .. tostring(self.hover_model_idx) .. ":" .. tostring(hand)
    if sig ~= self._last_hover_sig then
      self._last_hover_sig = sig
      core.redraw = true
    end
    return
  end

  -- 6. Mouse drag selection in input
  if self._dragging_input and self._input_rect then
    local r = self._input_rect
    local raw_input = self:state().input or ""
    local visual_lines = self._visual_lines or (self:state()._vl_cache) or wrap_input_lines(raw_input, style.font, r.w - 16 * SCALE)
    local lh = r.lh or (style.font:get_height() + 3 * SCALE)
    local scroll_offset = self._input_scroll_offset or 0
    local line_idx = math.floor((my - (r.y + 8 * SCALE) + scroll_offset) / lh) + 1
    line_idx = math.max(1, math.min(#visual_lines, line_idx))

    local target_line_info = visual_lines[line_idx]
    local target_line_str = target_line_info and target_line_info.text or ""
    local click_x = mx - (r.x + 8 * SCALE)
    local best_col = 0
    local min_dist = math.abs(click_x)
    local i = 0
    while i < #target_line_str do
      local next_i = utf8_next(target_line_str, i)
      local char_w = style.font:get_width(target_line_str:sub(1, next_i))
      local dist = math.abs(char_w - click_x)
      if dist < min_dist then
        min_dist = dist
        best_col = next_i
      end
      i = next_i
    end
    self:state().cursor = get_cursor_byte_from_visual(visual_lines, line_idx, best_col)
    core.redraw = true
  end

  local any_hand = false

  for _, r in ipairs(self._cloud_ctrl_rects or {}) do
    if ag_point_in(r, mx, my) then
      if r.id == "skill" then self.hover_cloud_skill = true
      elseif r.id == "tools" then self.hover_cloud_tools = true
      elseif r.id == "team" then self.hover_cloud_team = true end
      any_hand = true
      break
    end
  end

  if ag_point_in(self._header_undo_rect, mx, my) then
    self.hover_header_undo = true
    any_hand = true
  end

  if ag_point_in(self._guardrail_badge_rect, mx, my) then
    any_hand = true
  end

  if self._quick_action_rects then
    for _, r in ipairs(self._quick_action_rects) do
      if ag_point_in(r, mx, my) then
        self.hover_btn = r.idx
        any_hand = true
        break
      end
    end
  end

  if ag_point_in(self._send_rect, mx, my) then
    self.hover_send = true
    any_hand = true
  end
  if self._queue_run_rects then
    for _, r in ipairs(self._queue_run_rects) do
      if ag_point_in(r, mx, my) then
        self.hover_queue_run_idx = r.idx
        any_hand = true
        break
      end
    end
  end
  if self._queue_del_rects then
    for _, r in ipairs(self._queue_del_rects) do
      if ag_point_in(r, mx, my) then
        self.hover_queue_del_idx = r.idx
        any_hand = true
        break
      end
    end
  end
  if ag_point_in(self._attach_rect, mx, my) then
    self.hover_attach = true
    any_hand = true
  end
  if self._attach_chip_del_rects then
    for _, r in ipairs(self._attach_chip_del_rects) do
      if ag_point_in(r, mx, my) then
        self.hover_attach_chip_del_idx = r.idx
        any_hand = true
        break
      end
    end
  end
  if not self.hover_attach_chip_del_idx and self._attach_chip_rects then
    for _, r in ipairs(self._attach_chip_rects) do
      if ag_point_in(r, mx, my) then
        self.hover_attach_chip_idx = r.idx
        any_hand = true
        break
      end
    end
  end

  local in_chat = (not self._chat_clip_rect) or ag_point_in(self._chat_clip_rect, mx, my)
  if in_chat then
    if self._copy_rects then
      for _, r in ipairs(self._copy_rects) do
        if ag_point_in(r, mx, my) then
          self.hover_copy_idx = r.idx
          any_hand = true
          break
        end
      end
    end

    if self._insert_rects then
      for _, r in ipairs(self._insert_rects) do
        if ag_point_in(r, mx, my) then
          self.hover_insert_idx = r.idx
          any_hand = true
          break
        end
      end
    end

    if self._starter_card_rects then
      for _, r in ipairs(self._starter_card_rects) do
        if ag_point_in(r, mx, my) then
          self.hover_starter_idx = r.idx
          any_hand = true
          break
        end
      end
    end

    if self._link_rects then
      for _, r in ipairs(self._link_rects) do
        if ag_point_in(r, mx, my) then
          self.hover_link_url = r.url
          any_hand = true
          break
        end
      end
    end

    if self._hitl_rects then
      for _, r in ipairs(self._hitl_rects) do
        if ag_point_in(r, mx, my) then
          self.hover_hitl = r.val
          any_hand = true
          break
        end
      end
    end

    if self._gen_img_rects then
      for _, r in ipairs(self._gen_img_rects) do
        if ag_point_in(r, mx, my) then
          self.hover_gen_img = r.id
          any_hand = true
          break
        end
      end
    end
  end

  if ag_point_in(self._ed_auto_rect, mx, my) then self.hover_ed_auto_btn = true; any_hand = true end
  if ag_point_in(self._auto_rect, mx, my) then self.hover_auto_btn = true; any_hand = true end
  if ag_point_in(self._ro_rect, mx, my) then self.hover_ro_btn = true; any_hand = true end
  if ag_point_in(self._voice_rect, mx, my) then self.hover_voice_btn = true; any_hand = true end
  if self._stall_btns then
    for sid, r in pairs(self._stall_btns) do
      if ag_point_in(r, mx, my) then
        self.hover_stall_btn = sid
        any_hand = true
        break
      end
    end
  end
  if ag_point_in(self._tts_rect, mx, my) then self.hover_tts_btn = true; any_hand = true end
  if ag_point_in(self._model_rect, mx, my) then self.hover_model_btn = true; any_hand = true end
  if ag_point_in(self._tool_hdr_rect, mx, my) then self._tool_hdr_rect_hov = true; any_hand = true end

  if self._tool_picker_rects then
    for _, r in ipairs(self._tool_picker_rects) do
      if ag_point_in(r, mx, my) then
        self.hover_tool_idx = r.idx
        any_hand = true
        break
      end
    end
  end

  if ag_point_in(self._hist_toggle_rect, mx, my) then
    self.hover_hist_btn = true
    any_hand = true
  end
  if ag_point_in(self._hist_prune_rect, mx, my) then
    self.hover_prune_btn = true
    any_hand = true
  end

  if mx >= self.position.x and mx <= self.position.x + self.size.x
     and my >= self.position.y and my <= self.position.y + self.size.y then
    if any_hand then
      core.request_cursor("hand")
    elseif ag_point_in(self._input_rect, mx, my) then
      core.request_cursor("ibeam")
    else
      core.request_cursor("arrow")
    end
  end

  -- Only trigger redraw when hover state actually changed (prevents 144fps forced redraws on every mouse move)
  local new_sig = tostring(self.hover_btn) .. tostring(self.hover_send) .. tostring(self.hover_attach)
                  .. tostring(self.hover_attach_chip_idx) .. tostring(self.hover_attach_chip_del_idx)
                  .. tostring(self.hover_hist_node) .. tostring(self.hover_hist_action) .. tostring(self.hover_hist_btn) .. tostring(self.hover_prune_btn)
                  .. tostring(self.hover_model_btn) .. tostring(self.hover_model_idx)
                  .. tostring(self.hover_copy_idx) .. tostring(self.hover_insert_idx) .. tostring(self.hover_starter_idx) .. tostring(self.hover_hitl) .. tostring(self.hover_gen_img)
                  .. tostring(self.hover_link_url)
                  .. tostring(self.hover_ed_auto_btn) .. tostring(self.hover_auto_btn) .. tostring(self.hover_ro_btn) .. tostring(self.hover_voice_btn) .. tostring(self.hover_tts_btn) .. tostring(self.hover_stall_btn)
                  .. tostring(self.hover_queue_run_idx) .. tostring(self.hover_queue_del_idx) .. tostring(self.hover_tool_idx) .. tostring(self._tool_hdr_rect_hov)
                  .. tostring(self.hover_cloud_skill) .. tostring(self.hover_cloud_tools) .. tostring(self.hover_cloud_team)
                  .. tostring(self._usage_links_hover) .. tostring(self._api_hover_btn)
  if new_sig ~= self._last_hover_sig then
    self._last_hover_sig = new_sig
    core.redraw = true
  end
end

  function AGView:prune_history()
    if self.history_pruning then
      core.log("[Memory Tree] Pruning is already in progress...")
      return
    end
    self.history_pruning = true
    core.log("[Memory Tree] ✂️ Pruning dead branches & compacting database...")
    core.redraw = true
    core.add_thread(function()
      local bridge = USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "ai_api_bridge.py"
      local proc = process.start({ resolve_python_bin(), bridge, "--prune" })
      local out_tbl = {}
      while true do
        local chunk = proc:read_stdout(65536)
        if chunk and #chunk > 0 then table.insert(out_tbl, chunk) end
        if not proc:running() then break end
        coroutine.yield(0.1)
      end
      while true do
        local chunk = proc:read_stdout(65536)
        if not chunk or #chunk == 0 then break end
        table.insert(out_tbl, chunk)
      end
      local out = table.concat(out_tbl)
      self.history_pruning = false
      if out and out ~= "" then
        local env = {}
        local fn = load(out, "prune_res", "t", env)
        if fn then
          local ok, res = pcall(fn)
          if ok and type(res) == "table" and res.status == "success" then
            local msg = string.format("✂️ Memory Tree Pruned: Freed %.1f MB (database now %.1f MB). Kept %d threads, purged %d trivial/evicted threads (%d greetings/short), compacted %d checkpoints, rewired %d links.",
              res.freed_mb or 0, res.final_mb or 0, res.threads_kept or 0, res.threads_purged or 0, res.trivial_purged or 0, res.checkpoints_pruned or 0, res.rewired_links or 0)
            core.log(msg)
            if self:state() then
              self:_add_session("ai", msg)
            end
            if self.show_history_tree then
              self:fetch_history()
            end
            core.redraw = true
            return
          end
        end
      end
      core.log("[Memory Tree] Pruning complete.")
      if self.show_history_tree then self:fetch_history() end
      core.redraw = true
    end)
  end

  function AGView:fetch_history()
    if self.history_state == "loading" then return end
    self.history_state = "loading"
    self._history_stale = false
    core.redraw = true
    core.add_thread(function()
      local bridge = USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "ai_api_bridge.py"
      local proc, p_err = process.start({ resolve_python_bin(), bridge, "--get-history" })
      if not proc then
        core.log("[History] Failed to start python bridge: %s", tostring(p_err))
        self.history_state = "error"
        core.redraw = true
        return
      end
      local out_tbl = {}
      while true do
        local chunk = proc:read_stdout(65536)
        if chunk and #chunk > 0 then table.insert(out_tbl, chunk) end
        if not proc:running() then break end
        coroutine.yield(0.05)
      end
      
      -- Final drain loop to ensure we catch all remaining buffered bytes
      while true do
        local chunk = proc:read_stdout(65536)
        if not chunk or #chunk == 0 then break end
        table.insert(out_tbl, chunk)
      end
      
      local out = table.concat(out_tbl)
      
      -- evaluate lua table safely
      local env = {}
      local f, err = load(out, "history", "t", env)
      local ok = false
      local data = nil
      local err_msg = err
      if f then
        ok, data = pcall(f)
        if not ok then err_msg = tostring(data) end
      end
      
      if ok and type(data) == "table" and not data.error then
        self:_layout_history(data)
        self.history_state = "loaded"
      else
        core.log("[History] Error loading history: %s", tostring(err_msg))
        core.log("[History] Out length: %s", tostring(#out))
        self.history_state = "error"
      end
      core.redraw = true
    end)
  end

  function AGView:_layout_history(data)
    self._raw_history_data = data
    if not self.collapsed_boughs then
      -- Default tests/scratch group folded near the roots so real engineering work stands out
      self.collapsed_boughs = { testing = true }
    end

    -- Semantic group order (bottom near roots -> top under sunny canopy)
    local GROUP_ORDER = { "testing", "general", "research", "devops", "security", "architecture", "ui", "debugging", "dev" }
    local GROUP_META = {
      testing      = { icon = "🧪", label = "Tests & Scratch" },
      dev          = { icon = "🔧", label = "Dev / Code" },
      debugging    = { icon = "🐛", label = "Debugging" },
      ui           = { icon = "🎨", label = "UI / UX" },
      architecture = { icon = "🏗", label = "Architecture" },
      security     = { icon = "🔐", label = "Security" },
      devops       = { icon = "⚙", label = "DevOps" },
      research     = { icon = "🔬", label = "Research" },
      general      = { icon = "💬", label = "General" },
    }

    local by_thread    = {}
    local children_map = {}
    local roots        = {}

    for _, conv in ipairs(data) do
      if conv.thread_id then by_thread[conv.thread_id] = conv end
    end

    for _, conv in ipairs(data) do
      if conv.parent_thread and by_thread[conv.parent_thread] and conv.parent_thread ~= conv.thread_id then
        children_map[conv.parent_thread] = children_map[conv.parent_thread] or {}
        table.insert(children_map[conv.parent_thread], conv)
      else
        table.insert(roots, conv)
      end
    end

    -- Helper: recursively collect all descendant forks (handles A->B->C multi-depth forks safely)
    local function collect_descendants(root_tid, out_list, visited, depth, parent_label)
      local direct = children_map[root_tid]
      if not direct then return end
      for _, ch in ipairs(direct) do
        if ch.thread_id and not visited[ch.thread_id] then
          visited[ch.thread_id] = true
          ch.fork_depth        = depth
          ch.fork_parent_topic = parent_label
          table.insert(out_list, ch)
          collect_descendants(ch.thread_id, out_list, visited, depth + 1, ch.topic or ch.thread_id)
        end
      end
    end

    local function clean_topic_str(t)
      local clean = t or "Conversation"
      if clean == "default_thread" then
        return "Main Session"
      elseif clean:match("^thread_%d+_(%d+)") then
        local sub = clean:match("^thread_%d+_(%d+)")
        return "Session #" .. sub:sub(-6)
      end
      return clean
    end

    -- Sort roots chronologically ascending (older lower -> newest near canopy)
    table.sort(roots, function(a, b)
      return (a.id or "") < (b.id or "")
    end)

    local total_forks = 0
    local latest_root = nil
    for _, root in ipairs(roots) do
      root._topic = clean_topic_str(root.topic)
      local leaves = {}
      local visited = { [root.thread_id or ""] = true }
      collect_descendants(root.thread_id, leaves, visited, 1, root._topic)
      -- Strictly ascending chronological order: oldest (near trunk) -> latest (outer side)
      table.sort(leaves, function(a, b)
        return (a.id or "") < (b.id or "")
      end)
      for i, lf in ipairs(leaves) do
        lf._topic      = clean_topic_str(lf.topic)
        lf.leaf_index  = i
        lf.leaf_total  = #leaves
        lf.is_leaf     = true
        lf.root_thread = root.thread_id
        lf.root_topic  = root._topic
      end
      root.leaves = leaves
      total_forks = total_forks + #leaves
      latest_root = root
    end

    -- Bucket roots by semantic group
    local buckets = {}
    for _, g in ipairs(GROUP_ORDER) do buckets[g] = {} end
    for _, root in ipairs(roots) do
      local g = (root.group and buckets[root.group]) and root.group or "general"
      table.insert(buckets[g], root)
    end

    -- Order non-testing groups by their newest session timestamp ascending
    -- (so the group with the most recent conversation sits at the TOP under the canopy)
    local group_max_id = {}
    for _, g in ipairs(GROUP_ORDER) do
      local max_id = ""
      for _, r in ipairs(buckets[g]) do
        if (r.id or "") > max_id then max_id = r.id or "" end
        for _, lf in ipairs(r.leaves or {}) do
          if (lf.id or "") > max_id then max_id = lf.id or "" end
        end
      end
      group_max_id[g] = max_id
    end
    local sorted_groups = {}
    for _, g in ipairs(GROUP_ORDER) do table.insert(sorted_groups, g) end
    table.sort(sorted_groups, function(ga, gb)
      if ga == "testing" and gb ~= "testing" then return true end
      if gb == "testing" and ga ~= "testing" then return false end
      return (group_max_id[ga] or "") < (group_max_id[gb] or "")
    end)

    local nodes     = {}
    local node_map  = {}
    local row       = 0
    local bough_idx = 0

    for _, g in ipairs(sorted_groups) do
      local grp_roots = buckets[g]
      if grp_roots and #grp_roots > 0 then
        bough_idx = bough_idx + 1
        local bough_is_left = (bough_idx % 2 == 1)
        local meta          = GROUP_META[g] or GROUP_META["general"]
        local is_collapsed  = self.collapsed_boughs[g] == true

        local grp_forks = 0
        for _, r in ipairs(grp_roots) do grp_forks = grp_forks + #(r.leaves or {}) end

        row = row + 1
        local bough_label = string.format("%s %s (%d)%s",
          meta.icon, meta.label, #grp_roots, is_collapsed and " ▸" or " ▾")
        local bough_node = {
          is_bough    = true,
          group       = g,
          label       = bough_label,
          collapsed   = is_collapsed,
          conv_count  = #grp_roots,
          fork_count  = grp_forks,
          row         = row,
          is_left     = bough_is_left,
        }
        table.insert(nodes, bough_node)

        if not is_collapsed then
          for _, root in ipairs(grp_roots) do
            row = row + 1
            root.row         = row
            root.is_root     = true
            root.is_leaf     = false
            root.is_bough    = false
            root.is_left     = bough_is_left
            root.bough_row   = bough_node.row
            root.bough_group = g
            node_map[root.thread_id] = root
            for _, lf in ipairs(root.leaves) do
              lf.is_left = bough_is_left
              node_map[lf.thread_id] = lf
            end
            table.insert(nodes, root)
          end
        end

        -- Small spacer row between boughs
        row = row + 0.6
      end
    end

    self.history_nodes       = nodes
    self.history_map         = node_map
    self._hist_root_total    = #roots
    self._hist_fork_total    = total_forks
    self._default_hist_item  = latest_root
    self._hist_max_row       = nil
    self._hist_max_row_n     = nil
  end

  function AGView:draw_history_tree(x, y, w, h)
    local P        = get_palette()
    local C_TR     = _COLOR_CACHE_30    -- Trunk dark brown
    local C_LEAF   = _COLOR_CACHE_0     -- Bright green leaf (latest/outer)
    local C_LEAF_D = _COLOR_CACHE_31    -- Deeper green leaf (older/inner)
    local C_TEXT   = P.fg_muted
    local f        = style.font
    local fh       = f:get_height()

    self._hist_bough_rects  = {}
    self._hist_leaf_rects   = {}
    self._hist_node_rects   = {}
    self._hist_action_rects = {}

    renderer.draw_rect(x, y, w, h, P.bg)

    if self.history_state == "loading" then
      core.push_clip_rect(x, y, w, h)
      local txt = "🌱 Growing memory tree..."
      local tw = f:get_width(txt)
      renderer.draw_text(f, txt, x + math.floor((w - tw) / 2), y + math.floor(h / 3), C_LEAF)
      core.pop_clip_rect(); return
    elseif self.history_state == "error" then
      core.push_clip_rect(x, y, w, h)
      local txt = "⚠️ Error loading timeline. Try clicking ✂ Prune."
      local tw = f:get_width(txt)
      renderer.draw_text(f, txt, x + math.floor((w - tw) / 2), y + math.floor(h / 3), _COLOR_CACHE_26)
      core.pop_clip_rect(); return
    end
    if not self.history_nodes or #self.history_nodes == 0 then
      core.push_clip_rect(x, y, w, h)
      local txt = "🌿 No conversation branches yet."
      local tw = f:get_width(txt)
      renderer.draw_text(f, txt, x + math.floor((w - tw) / 2), y + math.floor(h / 3), C_TEXT)
      core.pop_clip_rect(); return
    end

    -- Split viewport into Scrollable Botanical Tree Canvas + Fixed Bottom Inspector Bar
    local INSPECTOR_H = math.min(math.floor(h * 0.36), math.floor(fh * 5 + 44 * SCALE))
    local tree_h      = math.max(120 * SCALE, h - INSPECTOR_H)
    self._hist_tree_bottom = y + tree_h

    core.push_clip_rect(x, y, w, tree_h)

    -- Primitive Drawing Helpers
    local function fill_circle(cx, cy, r, color)
      r = math.max(1, math.floor(r))
      local step = math.max(1, math.floor(r / 15))
      for dy = -r, r, step do
        local dx = math.floor(math.sqrt(math.max(0, r * r - dy * dy)))
        renderer.draw_rect(cx - dx, cy + dy, dx * 2, step, color)
      end
    end

    local function wrap_lines(text, font, max_w)
      local lines = {}
      for line in (text or ""):gmatch("([^\r\n]+)") do
        local cur = ""
        for word in line:gmatch("%S+") do
          if font:get_width(cur .. " " .. word) > max_w then
            if cur ~= "" then table.insert(lines, cur) end
            cur = word
          else
            cur = cur == "" and word or (cur .. " " .. word)
          end
        end
        if cur ~= "" then table.insert(lines, cur) end
      end
      return lines
    end

    -- Organic pointed botanical leaf growing directly along the branch wood (no brown stick gap)
    local function draw_botanical_leaf(bx, by, dir, side, age_t, is_active, color_fill, color_vein)
      local ux = dir * 0.82
      local uy = side * 0.57
      -- Base touches the branch surface with a subtle 1.5px green attachment
      local sx = bx + ux * (1.5 * SCALE)
      local sy = by + uy * (1.5 * SCALE)

      local leaf_len = (11 + 2 * age_t) * SCALE
      local max_r    = 4.5 * SCALE
      local tip_x    = sx + ux * leaf_len
      local tip_y    = sy + uy * leaf_len
      local mid_x    = sx + ux * (leaf_len * 0.48)
      local mid_y    = sy + uy * (leaf_len * 0.48)

      if is_active then
        fill_circle(math.floor(mid_x), math.floor(mid_y), max_r + 3 * SCALE, P.fg_accent)
      end

      local slices = 10
      for k = 1, slices - 1 do
        local u = k / slices
        local rad = math.max(1, math.sin(math.pi * u) * max_r)
        local cx = sx + (tip_x - sx) * u
        local cy = sy + (tip_y - sy) * u
        fill_circle(math.floor(cx), math.floor(cy), rad, color_fill)
      end

      -- Delicate leaf midrib vein
      for k = 2, slices - 2 do
        local u = k / slices
        renderer.draw_rect(math.floor(sx + (tip_x - sx) * u), math.floor(sy + (tip_y - sy) * u), 1, 1, color_vein)
      end

      return math.floor(mid_x), math.floor(mid_y), math.floor(tip_x), math.floor(tip_y)
    end

    -- Layout Math
    local SCROLL  = self.history_scroll_y or 0
    local ROW_H   = 88 * SCALE
    local CANOPY  = 210 * SCALE
    local MARGIN  = 16 * SCALE

    -- Central Trunk
    local TRUNK_W  = 22 * SCALE
    local trunk_cx = x + math.floor(w * 0.50)
    local trunk_x  = trunk_cx - math.floor(TRUNK_W / 2)
    local LEFT_W   = (trunk_x) - x - MARGIN
    local RIGHT_W  = (x + w) - (trunk_x + TRUNK_W) - MARGIN

    if not self._hist_max_row or self._hist_max_row_n ~= #self.history_nodes then
      local m = 1
      for _, n in ipairs(self.history_nodes) do
        if n.row and n.row > m then m = n.row end
      end
      self._hist_max_row   = m
      self._hist_max_row_n = #self.history_nodes
    end
    local max_row = self._hist_max_row
    self.history_max_scroll = math.max(0, max_row * ROW_H + CANOPY - tree_h + 70 * SCALE)

    local function cy_of(row)
      return y + CANOPY + (max_row - row) * ROW_H - SCROLL
    end

    -- Curve helpers shared across Roots (PASS 1) and Branches (PASS 2)
    local function draw_curve_stroke(x0, y0, x1, y1, bend, thick0, thick1, color)
      local dx     = x1 - x0
      local steps  = math.max(1, math.abs(math.floor(dx)))
      local dir    = (dx >= 0) and 1 or -1
      local prev_y = y0
      for i = 0, steps do
        local t     = i / steps
        local bx    = x0 + dir * i
        local y_top = y0 + (y1 - y0) * t + bend * (t - t * t)
        local thick = math.max(1, math.floor(thick0 + (thick1 - thick0) * (t ^ 1.5)))
        local span  = math.max(thick, math.ceil(math.abs(y_top - prev_y)) + 2)
        local draw_y = (y_top < prev_y) and math.floor(y_top) or math.floor(prev_y)
        renderer.draw_rect(bx, draw_y, 1, span, color)
        prev_y = y_top
      end
    end

    local function eval_curve_y(y0, y1, bend, t)
      return y0 + (y1 - y0) * t + bend * (t - t * t)
    end

    local function eval_cubic_pt(p0x, p0y, p1x, p1y, p2x, p2y, p3x, p3y, t)
      local u = 1 - t
      local u2, t2 = u * u, t * t
      local b0, b1, b2, b3 = u2 * u, 3 * u2 * t, 3 * u * t2, t2 * t
      return b0 * p0x + b1 * p1x + b2 * p2x + b3 * p3x,
             b0 * p0y + b1 * p1y + b2 * p2y + b3 * p3y
    end

    -- Centered cubic Bezier bark renderer for natural organic S-curved branches & forks
    local function draw_bezier_branch(p0x, p0y, p1x, p1y, p2x, p2y, p3x, p3y, thick0, thick1, color)
      local dist = math.abs(p3x - p0x) + math.abs(p3y - p0y)
      local steps = math.max(16, math.floor(dist))
      fill_circle(math.floor(p0x), math.floor(p0y), math.max(1, math.floor(thick0 * 0.45)), color)
      local _, prev_y = p0x, p0y
      for i = 0, steps do
        local t = i / steps
        local bx, by = eval_cubic_pt(p0x, p0y, p1x, p1y, p2x, p2y, p3x, p3y, t)
        local thick  = math.max(1, thick0 + (thick1 - thick0) * (t ^ 1.15))
        local half_t = thick * 0.5
        local y_lo   = math.min(by, prev_y) - half_t
        local y_hi   = math.max(by, prev_y) + half_t
        renderer.draw_rect(math.floor(bx), math.floor(y_lo), 2, math.max(1, math.ceil(y_hi - y_lo)), color)
        prev_y = by
      end
    end

    -- PASS 1: The Trunk & Fibrous Spreading Roots
    local scroll_trunk_top = cy_of(max_row) - 65 * SCALE
    local root_y           = cy_of(1) + 88 * SCALE
    local draw_start_y = math.max(y, scroll_trunk_top)
    local draw_end_y   = math.min(y + tree_h, root_y + 4 * SCALE)

    if draw_start_y < draw_end_y then
      renderer.draw_rect(trunk_x, draw_start_y, TRUNK_W, draw_end_y - draw_start_y, C_TR)
    end
    if root_y > y - 20 * SCALE and root_y < y + tree_h + 60 * SCALE then
      local C_ROOT_FINE = { math.max(0, C_TR[1] - 12), math.max(0, C_TR[2] - 8), math.max(0, C_TR[3] - 4), 220 }
      -- Subtle organic trunk-base flare into main fibrous roots (no bulbous circles)
      local primary_roots = {
        { sx = trunk_x + 3 * SCALE,           sy = root_y - 8 * SCALE, ex = trunk_x - 86 * SCALE,            ey = root_y + 22 * SCALE, bend = -12 * SCALE, t0 = 9, t1 = 1 },
        { sx = trunk_x + TRUNK_W - 3 * SCALE, sy = root_y - 7 * SCALE, ex = trunk_x + TRUNK_W + 92 * SCALE,  ey = root_y + 24 * SCALE, bend = -14 * SCALE, t0 = 9, t1 = 1 },
        { sx = trunk_x + 6 * SCALE,           sy = root_y - 3 * SCALE, ex = trunk_x - 46 * SCALE,            ey = root_y + 42 * SCALE, bend = -8 * SCALE,  t0 = 6, t1 = 1 },
        { sx = trunk_x + TRUNK_W - 6 * SCALE, sy = root_y - 2 * SCALE, ex = trunk_x + TRUNK_W + 48 * SCALE,  ey = root_y + 44 * SCALE, bend = -9 * SCALE,  t0 = 6, t1 = 1 },
        { sx = trunk_cx - 3 * SCALE,          sy = root_y,             ex = trunk_cx - 18 * SCALE,           ey = root_y + 50 * SCALE, bend = 6 * SCALE,   t0 = 5, t1 = 1 },
        { sx = trunk_cx + 3 * SCALE,          sy = root_y,             ex = trunk_cx + 22 * SCALE,           ey = root_y + 48 * SCALE, bend = -6 * SCALE,  t0 = 5, t1 = 1 },
      }
      for ri, pr in ipairs(primary_roots) do
        draw_curve_stroke(pr.sx, pr.sy, pr.ex, pr.ey, pr.bend, pr.t0 * SCALE, pr.t1 * SCALE, C_TR)
        -- Forking secondary rootlets and fine fibrous hair tendrils
        local forks = { 0.42, 0.72 }
        for fi, ft in ipairs(forks) do
          local rx0 = pr.sx + (pr.ex - pr.sx) * ft
          local ry0 = eval_curve_y(pr.sy, pr.ey, pr.bend, ft)
          local dir = (pr.ex >= pr.sx) and 1 or -1
          local spread = (18 + (ri * 5 + fi * 7) % 14) * SCALE
          local drop   = (14 + (ri * 3 + fi * 5) % 12) * SCALE
          local rx1 = rx0 + dir * spread * (fi == 1 and 0.65 or 1.0)
          local ry1 = ry0 + drop
          draw_curve_stroke(rx0, ry0, rx1, ry1, -4 * SCALE, math.max(1.5, (4 - fi) * SCALE), 1, C_ROOT_FINE)
          -- Tiny hair tip
          local hx1 = rx1 + dir * 9 * SCALE
          local hy1 = ry1 + (6 + fi * 3) * SCALE
          draw_curve_stroke(rx1, ry1, hx1, hy1, 3 * SCALE, 1, 1, C_ROOT_FINE)
        end
      end
    end

    -- PASS 2: Boughs, Branches, & Ascending Fork Leaves
    local function draw_natural_branch_tree(x0, base_cy, x1, dir, side_w, is_left, thick0, seed, sub_count)
      local span_x = x1 - x0
      local p0x, p0y = x0, base_cy + 8 * SCALE
      local p1x, p1y = x0 + span_x * 0.28, base_cy + 7 * SCALE
      local p2x, p2y = x0 + span_x * 0.65, base_cy - 7 * SCALE
      local p3x, p3y = x1, base_cy - 18 * SCALE

      -- Main gracefully arching S-curve limb (thick trunk collar tapering smoothly to crown tip)
      draw_bezier_branch(p0x, p0y, p1x, p1y, p2x, p2y, p3x, p3y, thick0, 1.8 * SCALE, C_TR)

      local n_subs = sub_count or 2
      local tips = {}

      -- Sub-branch 1: Upper-crown Y-fork rising organically from inner-mid limb
      if n_subs >= 1 then
        local ft1 = 0.34 + (seed % 5) * 0.02
        local fx0, fy0 = eval_cubic_pt(p0x, p0y, p1x, p1y, p2x, p2y, p3x, p3y, ft1)
        local raw_fx3 = fx0 + dir * math.floor(side_w * (0.34 + (seed % 4) * 0.02))
        local fx3 = is_left and math.max(x1 + 10 * SCALE, raw_fx3) or math.min(x1 - 10 * SCALE, raw_fx3)
        local fy3 = fy0 - (24 + (seed % 5)) * SCALE
        local fx1 = fx0 + (fx3 - fx0) * 0.32
        local fy1 = fy0 - 3 * SCALE
        local fx2 = fx0 + (fx3 - fx0) * 0.68
        local fy2 = fy3 + 5 * SCALE
        draw_bezier_branch(fx0, fy0, fx1, fy1, fx2, fy2, fx3, fy3, 4.8 * SCALE, 1.2 * SCALE, C_TR)
        table.insert(tips, { x = fx3, y = fy3, t = 0.65, side = -1 })

        -- Delicate secondary crown forklet off Sub-branch 1 when full tree branch shown
        if n_subs >= 2 then
          local sx0, sy0 = eval_cubic_pt(fx0, fy0, fx1, fy1, fx2, fy2, fx3, fy3, 0.52)
          local raw_sx3 = sx0 + dir * math.floor(side_w * 0.16)
          local sx3 = is_left and math.max(x1 + 6 * SCALE, raw_sx3) or math.min(x1 - 6 * SCALE, raw_sx3)
          local sy3 = sy0 - 11 * SCALE
          draw_bezier_branch(sx0, sy0, sx0 + (sx3 - sx0) * 0.4, sy0 - 2 * SCALE, sx0 + (sx3 - sx0) * 0.75, sy3 + 2 * SCALE, sx3, sy3, 2.4 * SCALE, 1.0 * SCALE, C_TR)
          table.insert(tips, { x = sx3, y = sy3, t = 0.80, side = -1 })
        end
      end

      -- Sub-branch 2: Outer lower-lateral fork balancing the upward crown arch (true organic Y-split)
      if n_subs >= 2 then
        local ft2 = 0.60 + ((seed + 2) % 4) * 0.02
        local gx0, gy0 = eval_cubic_pt(p0x, p0y, p1x, p1y, p2x, p2y, p3x, p3y, ft2)
        local raw_gx3 = gx0 + dir * math.floor(side_w * (0.28 + ((seed + 1) % 3) * 0.02))
        local gx3 = is_left and math.max(x1 + 4 * SCALE, raw_gx3) or math.min(x1 - 4 * SCALE, raw_gx3)
        local gy3 = gy0 + (2 + (seed % 4)) * SCALE
        local gx1 = gx0 + (gx3 - gx0) * 0.35
        local gy1 = gy0 + 4 * SCALE
        local gx2 = gx0 + (gx3 - gx0) * 0.72
        local gy2 = gy3 + 2 * SCALE
        draw_bezier_branch(gx0, gy0, gx1, gy1, gx2, gy2, gx3, gy3, 3.6 * SCALE, 1.0 * SCALE, C_TR)
        table.insert(tips, { x = gx3, y = gy3, t = 0.90, side = 1 })
      end

      return p0x, p0y, p1x, p1y, p2x, p2y, p3x, p3y, tips
    end

    local function draw_bough(cy, top_conv_cy, is_left, label, group_name, collapsed)
      local dir    = is_left and -1 or 1
      local side_w = is_left and LEFT_W or RIGHT_W
      local sx     = is_left and trunk_x or (trunk_x + TRUNK_W)
      local limb_x = sx + dir * math.floor(side_w * 0.11)
      local base_y = cy - 6 * SCALE

      if collapsed then
        -- Unselected/collapsed dropdown renders a full, organic tree bough + forked sub-branches + soft foliage
        local x1 = sx + dir * math.floor(side_w * 0.90)
        local p0x, p0y, p1x, p1y, p2x, p2y, p3x, p3y, sub_tips =
          draw_natural_branch_tree(sx, cy, x1, dir, side_w, is_left, 13 * SCALE, #group_name * 37, 2)

        -- Subtle natural leaf clusters along sub-branch tips & outer main crown
        for _, tp in ipairs(sub_tips) do
          draw_botanical_leaf(math.floor(tp.x), math.floor(tp.y), dir, tp.side, tp.t, false, C_LEAF_D, C_LEAF)
        end
        local tip_x, tip_y = eval_cubic_pt(p0x, p0y, p1x, p1y, p2x, p2y, p3x, p3y, 0.92)
        draw_botanical_leaf(math.floor(tip_x), math.floor(tip_y), dir, -1, 0.85, false, C_LEAF, C_LEAF_D)
      else
        -- Expanded bough collar exiting trunk into continuous vertical group spine
        draw_bezier_branch(sx, cy + 8 * SCALE, sx + dir * 10 * SCALE, cy + 6 * SCALE,
                           limb_x - dir * 4 * SCALE, base_y + 2 * SCALE, limb_x, base_y,
                           15 * SCALE, 8 * SCALE, C_TR)
        if top_conv_cy then
          local spine_top = math.max(y, top_conv_cy + 4 * SCALE)
          local spine_bot = math.min(y + tree_h, base_y + 4 * SCALE)
          if spine_top < spine_bot then
            local spine_w = math.max(4, math.floor(7 * SCALE))
            renderer.draw_rect(is_left and (limb_x - spine_w + 2) or (limb_x - 2),
                               math.floor(spine_top), spine_w, math.ceil(spine_bot - spine_top), C_TR)
          end
        end
      end

      -- Clickable group dropdown pill tucked cleanly below the bough/branch
      if cy > y - ROW_H and cy < y + tree_h + ROW_H then
        local lw       = f:get_width(label)
        local pad_x    = 8 * SCALE
        local bw_pill  = lw + pad_x * 2
        local bh_pill  = fh + 6 * SCALE
        local anchor_x = is_left and (trunk_x - math.floor(side_w * 0.16)) or (trunk_x + TRUNK_W + math.floor(side_w * 0.16))
        local lx = is_left and math.max(x + 6 * SCALE, anchor_x - bw_pill)
                            or math.min(x + w - bw_pill - 6 * SCALE, anchor_x)
        local ly = cy + 16 * SCALE

        local is_hov_bough = (self.hover_hist_bough == group_name)
        local pill_bg = is_hov_bough and (P.bg_btn_hl or P.bg_btn) or (P.bg_dark or P.bg)
        renderer.draw_rect(lx, ly, bw_pill, bh_pill, pill_bg)
        draw_rect_outline(lx, ly, bw_pill, bh_pill, is_hov_bough and P.fg_accent or (collapsed and P.border or C_LEAF_D))
        renderer.draw_text(f, label, lx + pad_x, ly + 3 * SCALE, is_hov_bough and P.fg_accent or C_LEAF)

        table.insert(self._hist_bough_rects, {
          group = group_name,
          x = lx, y = ly, w = bw_pill, h = bh_pill
        })
      end
    end

    local function draw_branch_and_leaves(n, conv_cy)
      local is_left = n.is_left
      local dir     = is_left and -1 or 1
      local side_w  = is_left and LEFT_W or RIGHT_W
      local sx      = is_left and trunk_x or (trunk_x + TRUNK_W)
      local limb_x  = n.bough_row and (sx + dir * math.floor(side_w * 0.11)) or sx
      local x1      = sx + dir * math.floor(side_w * 0.92)

      local tid_seed = 0
      for ci = 1, #(n.thread_id or "") do
        tid_seed = (tid_seed * 31 + string.byte(n.thread_id, ci)) % 997
      end

      -- Natural S-curve branch + fixed aesthetic sub-branches (independent of fork count)
      local p0x, p0y, p1x, p1y, p2x, p2y, p3x, p3y =
        draw_natural_branch_tree(limb_x, conv_cy, x1, dir, side_w, is_left, 9 * SCALE, tid_seed, 1 + (tid_seed % 2))

      -- Draw forked conversations strictly as natural leaves attached along the branch wood:
      -- i = 1 (oldest) near trunk/limb -> i = #leaves (latest) toward outer side
      local leaves         = n.leaves or {}
      local active_inspect = self.pinned_hist_item or self._hover_inspector_item
      local active_tid     = active_inspect and active_inspect.thread_id or nil

      for i, leaf in ipairs(leaves) do
        local lt = (#leaves == 1) and 0.62 or (0.22 + ((i - 1) / (#leaves - 1)) * 0.66)
        local bx, by = eval_cubic_pt(p0x, p0y, p1x, p1y, p2x, p2y, p3x, p3y, lt)
        local side  = (i % 2 == 1) and -1 or 1
        local age_t = (#leaves == 1) and 1.0 or ((i - 1) / (#leaves - 1))
        local col_f = (age_t > 0.55) and C_LEAF or C_LEAF_D
        local col_v = (age_t > 0.55) and P.bg or C_LEAF
        local is_active = (self.hover_hist_leaf == leaf.thread_id) or (active_tid == leaf.thread_id)

        local mid_x, mid_y = draw_botanical_leaf(math.floor(bx), math.floor(by), dir, side, age_t, is_active, col_f, col_v)

        local hit_r = 10 * SCALE
        table.insert(self._hist_leaf_rects, {
          thread       = leaf.thread_id,
          id           = leaf.id,
          topic        = leaf._topic or leaf.topic,
          parent_topic = n._topic,
          leaf_idx     = i,
          leaf_total   = #leaves,
          conv         = leaf,
          cx           = mid_x,
          cy           = mid_y,
          x            = mid_x - hit_r,
          y            = mid_y - hit_r,
          w            = hit_r * 2,
          h            = hit_r * 2
        })
      end
    end

    -- Track highest conversation row per bough so vertical bark spine renders continuously when scrolled
    local group_top_row = {}
    for _, n in ipairs(self.history_nodes) do
      if not n.is_bough and n.bough_group and n.row then
        local g = n.bough_group
        if not group_top_row[g] or n.row > group_top_row[g] then
          group_top_row[g] = n.row
        end
      end
    end

    for _, n in ipairs(self.history_nodes) do
      local cy = cy_of(n.row)
      if n.is_bough then
        local top_r   = group_top_row[n.group]
        local top_cy  = top_r and cy_of(top_r) or cy
        if top_cy < y + tree_h + ROW_H and cy > y - ROW_H then
          draw_bough(cy, top_r and top_cy or nil, n.is_left, n.label or "", n.group, n.collapsed)
        end
      elseif cy > y - ROW_H and cy < y + tree_h + ROW_H then
        draw_branch_and_leaves(n, cy)
      end
    end

    -- PASS 3: Cloud Canopy
    local canopy_cy = scroll_trunk_top - 26 * SCALE
    if canopy_cy > y - 350 * SCALE and canopy_cy < y + tree_h + 350 * SCALE then
      math.randomseed(42)
      for i = 1, 6 do
        local bx = trunk_cx
        local by = scroll_trunk_top + 18 * SCALE
        local dir = (i % 2 == 0) and 1 or -1
        local sweep = math.random() * 75 * SCALE
        for j = 0, 26 do
          local t = j / 26
          fill_circle(bx + dir * t * sweep, by - t * 80 * SCALE, math.max(1, (7 - t * 6) * SCALE), C_TR)
        end
      end
      local blobs = {
        {x=0, y=0, r=54}, {x=-45, y=10, r=44}, {x=45, y=10, r=44},
        {x=-72, y=-18, r=40}, {x=72, y=-18, r=40},
        {x=-28, y=-36, r=48}, {x=28, y=-36, r=48}, {x=0, y=-62, r=44}
      }
      for _, b in ipairs(blobs) do
        fill_circle(trunk_cx + b.x * SCALE, canopy_cy + b.y * SCALE, b.r * SCALE, C_LEAF_D)
      end
      for _, b in ipairs(blobs) do
        fill_circle(trunk_cx + b.x * SCALE, canopy_cy + b.y * SCALE - 5 * SCALE, (b.r - 4) * SCALE, C_LEAF)
      end
      for _ = 1, 50 do
        local ang  = math.random() * math.pi * 2
        local dist = 54 * SCALE + math.random() * 54 * SCALE
        local cx   = trunk_cx + math.cos(ang) * dist
        local cy   = canopy_cy - 18 * SCALE + math.sin(ang) * dist * 0.6
        local r    = 7 * SCALE + math.random() * 10 * SCALE
        fill_circle(cx, cy, r, (math.random() > 0.5) and C_LEAF or C_LEAF_D)
      end
      local tf        = style.big_font or style.font
      local title_str = "Chat Memory Tree"
      local tw        = tf:get_width(title_str)
      local th        = tf:get_height()
      local ty        = canopy_cy - 10 * SCALE - th / 2
      renderer.draw_text(tf, title_str, trunk_cx - tw / 2 + 2, ty + 2, _COLOR_CACHE_9)
      renderer.draw_text(tf, title_str, trunk_cx - tw / 2, ty, P.bg)
    end

    -- PASS 4 & 5: Compact 1-Line Branch Topic Pills (NEVER cover branch lines or leaves!)
    local active_inspect = self.pinned_hist_item or self._hover_inspector_item
    local active_tid     = active_inspect and active_inspect.thread_id or nil
    local pill_tint      = { P.bg[1], P.bg[2], P.bg[3], 185 }

    local function truncate_text(font, txt, max_px)
      if font:get_width(txt) <= max_px then return txt end
      local ellipsis = ".."
      local avail = math.max(10, max_px - font:get_width(ellipsis))
      local cut = txt
      while #cut > 1 and font:get_width(cut) > avail do
        cut = cut:sub(1, #cut - 1)
      end
      return cut .. ellipsis
    end

    for _, n in ipairs(self.history_nodes) do
      if n.is_bough then goto continue_pills end
      local cy = cy_of(n.row)
      if cy > y - ROW_H and cy < y + tree_h + ROW_H then
        local is_left    = n.is_left
        local side_w     = is_left and LEFT_W or RIGHT_W
        local pill_w     = math.floor(side_w * 0.78)
        local pill_x     = is_left and (trunk_x - pill_w - math.floor(side_w * 0.16))
                                   or (trunk_x + TRUNK_W + math.floor(side_w * 0.16))
        local pill_y     = cy + 16 * SCALE
        local pill_h     = fh + 8 * SCALE

        local is_hov     = (self.hover_hist_node ~= nil and self.hover_hist_node == n.thread_id)
        local is_sel     = (active_tid == n.thread_id)
        local fork_cnt   = n.leaves and #n.leaves or 0

        -- Pill background + crisp border
        if is_hov or is_sel then
          renderer.draw_rect(pill_x, pill_y, pill_w, pill_h, P.bg_btn or P.bg_dark)
          draw_rect_outline(pill_x, pill_y, pill_w, pill_h, is_sel and P.fg_accent or C_LEAF)
        else
          renderer.draw_rect(pill_x, pill_y, pill_w, pill_h, pill_tint)
          draw_rect_outline(pill_x, pill_y, pill_w, pill_h, _COLOR_CACHE_30)
        end

        -- Leaf count badge on right edge of pill when branch has forked leaves
        local badge_str = fork_cnt > 0 and ("🍃" .. tostring(fork_cnt)) or ""
        local badge_w   = fork_cnt > 0 and (f:get_width(badge_str) + 8 * SCALE) or 0
        if fork_cnt > 0 then
          renderer.draw_text(f, badge_str, pill_x + pill_w - badge_w, pill_y + 4 * SCALE, C_LEAF)
        end

        local title_max = math.max(24, pill_w - badge_w - 14 * SCALE)
        local topic_txt = truncate_text(f, "• " .. (n._topic or "Conversation"), title_max)
        renderer.draw_text(f, topic_txt, pill_x + 7 * SCALE, pill_y + 4 * SCALE, (is_hov or is_sel) and P.fg_accent or P.fg)

        table.insert(self._hist_node_rects, {
          id     = n.id,
          thread = n.thread_id,
          topic  = n._topic or n.topic,
          conv   = n,
          x      = pill_x,
          y      = pill_y,
          w      = pill_w,
          h      = pill_h
        })
      end
      ::continue_pills::
    end

    -- PASS 5B: Floating Micro-Tooltip when hovering a Leaf (no permanent clutter!)
    if self.hover_hist_leaf_rect then
      local lr = self.hover_hist_leaf_rect
      local dt = lr.conv and lr.conv.date and lr.conv.date:sub(1, 10) or ""
      local tt_txt = string.format("🌱 %d/%d  %s%s",
        lr.leaf_idx or 1, lr.leaf_total or 1,
        truncate_text(f, lr.topic or "Fork", math.floor(w * 0.55)),
        dt ~= "" and (" · " .. dt) or "")
      local tt_w = f:get_width(tt_txt) + 14 * SCALE
      local tt_h = fh + 8 * SCALE
      local tt_x = math.max(x + 6 * SCALE, math.min(x + w - tt_w - 6 * SCALE, math.floor(lr.cx - tt_w / 2)))
      local tt_y = lr.cy - tt_h - 14 * SCALE
      if tt_y < y + 4 * SCALE then tt_y = lr.cy + 14 * SCALE end
      renderer.draw_rect(tt_x, tt_y, tt_w, tt_h, P.bg_dark or P.bg)
      draw_rect_outline(tt_x, tt_y, tt_w, tt_h, C_LEAF)
      renderer.draw_text(f, tt_txt, tt_x + 7 * SCALE, tt_y + 4 * SCALE, P.fg)
    end

    -- PASS 6: Scrollbar Indicator
    if self.history_max_scroll and self.history_max_scroll > 0 then
      local sb_w       = 4 * SCALE
      local sb_x       = x + w - sb_w - 2 * SCALE
      local sb_thumb_h = math.max(20 * SCALE, math.floor(tree_h * (tree_h / (tree_h + self.history_max_scroll))))
      local sb_thumb_y = y + math.floor((SCROLL / self.history_max_scroll) * (tree_h - sb_thumb_h))
      renderer.draw_rect(sb_x, sb_thumb_y, sb_w, sb_thumb_h, P.border)
    end

    core.pop_clip_rect()

    -- PASS 7: Docked Bottom Memory Inspector Bar (Full Width, Always Clear & Clickable)
    local ins_y = y + tree_h
    renderer.draw_rect(x, ins_y, w, INSPECTOR_H, P.bg_dark or P.bg)
    renderer.draw_rect(x, ins_y, w, 1, P.border)
    core.push_clip_rect(x, ins_y, w, INSPECTOR_H)

    local inspect = self.pinned_hist_item or self._hover_inspector_item or self._default_hist_item
    if inspect then
      local pad_x = 12 * SCALE
      local cur_y = ins_y + 8 * SCALE
      local inner_w = w - pad_x * 2

      -- Line 1: Kind badge + Provider + Date + Pin marker
      local kind_badge
      if inspect.is_leaf then
        kind_badge = string.format("🌱 Fork %d/%d", inspect.leaf_index or 1, inspect.leaf_total or 1)
      else
        local fc = inspect.leaves and #inspect.leaves or 0
        kind_badge = fc > 0 and string.format("🌳 Branch · %d %s", fc, fc == 1 and "leaf" or "leaves") or "🌳 Branch"
      end
      local pin_tag  = (self.pinned_hist_item and self.pinned_hist_item.thread_id == inspect.thread_id) and "📌 " or ""
      local p_short  = (inspect.provider and inspect.provider ~= "") and ("[" .. (inspect.provider:match("([^/]+)$") or inspect.provider) .. "] ") or ""
      local dt_str   = inspect.date or ""
      local meta_txt = pin_tag .. kind_badge .. "  " .. p_short .. dt_str
      renderer.draw_text(f, truncate_text(f, meta_txt, inner_w), x + pad_x, cur_y, inspect.is_leaf and C_LEAF or P.fg_accent)
      cur_y = cur_y + fh + 3 * SCALE

      -- Line 2: Bold Topic
      local title_txt = truncate_text(f, inspect._topic or inspect.topic or "Conversation", inner_w)
      renderer.draw_text(f, title_txt, x + pad_x, cur_y, P.fg)
      renderer.draw_text(f, title_txt, x + pad_x + 1, cur_y, P.fg)
      cur_y = cur_y + fh + 3 * SCALE

      -- Lines 3-4: 2-line Outcome / First Query summary
      local snip_src = (inspect.outcome and inspect.outcome ~= "") and inspect.outcome or (inspect.first_query or "No summary available")
      local snip_lines = wrap_lines(snip_src, f, inner_w)
      for li = 1, math.min(2, #snip_lines) do
        local line_txt = (li == 2 and #snip_lines > 2) and (truncate_text(f, snip_lines[li], inner_w - 18 * SCALE) .. "...") or snip_lines[li]
        renderer.draw_text(f, line_txt, x + pad_x, cur_y, C_TEXT)
        cur_y = cur_y + fh + 2 * SCALE
      end

      -- Footer: Turns + Action Buttons anchored at bottom
      local btn_h = fh + 6 * SCALE
      local btn_y = ins_y + INSPECTOR_H - btn_h - 8 * SCALE
      local turn_str = "🌿 " .. tostring(inspect.turns or 1) .. (inspect.turns == 1 and " turn" or " turns")
      renderer.draw_text(f, turn_str, x + pad_x, btn_y + 3 * SCALE, C_TEXT)

      local resume_txt = "↵ Resume"
      local fork_txt   = "🌱 Fork"
      local resume_w   = f:get_width(resume_txt) + 16 * SCALE
      local fork_w     = f:get_width(fork_txt) + 16 * SCALE
      local fork_x     = x + w - pad_x - fork_w
      local resume_x   = fork_x - 8 * SCALE - resume_w

      local is_hov_resume = (self.hover_hist_action == "resume_" .. inspect.thread_id)
      renderer.draw_rect(resume_x, btn_y, resume_w, btn_h, is_hov_resume and P.fg_accent or (P.bg_btn or P.bg))
      draw_rect_outline(resume_x, btn_y, resume_w, btn_h, is_hov_resume and P.fg_accent or P.border)
      renderer.draw_text(f, resume_txt, resume_x + 8 * SCALE, btn_y + 3 * SCALE, is_hov_resume and P.bg or P.fg_accent)

      local is_hov_fork = (self.hover_hist_action == "fork_" .. inspect.thread_id)
      renderer.draw_rect(fork_x, btn_y, fork_w, btn_h, is_hov_fork and C_LEAF_D or (P.bg_btn or P.bg))
      draw_rect_outline(fork_x, btn_y, fork_w, btn_h, is_hov_fork and C_LEAF or P.border)
      renderer.draw_text(f, fork_txt, fork_x + 8 * SCALE, btn_y + 3 * SCALE, is_hov_fork and P.bg or C_LEAF)

      table.insert(self._hist_action_rects, {
        action = "resume",
        thread = inspect.thread_id,
        id     = inspect.id,
        topic  = inspect._topic or inspect.topic,
        x = resume_x, y = btn_y, w = resume_w, h = btn_h
      })
      table.insert(self._hist_action_rects, {
        action = "fork",
        thread = inspect.thread_id,
        id     = inspect.id,
        topic  = inspect._topic or inspect.topic,
        x = fork_x, y = btn_y, w = fork_w, h = btn_h
      })
    else
      local hint = "🌳 Hover or click any branch or leaf to inspect · Click boughs to fold/unfold"
      renderer.draw_text(f, hint, x + 12 * SCALE, ins_y + math.floor((INSPECTOR_H - fh) / 2), C_TEXT)
    end

    core.pop_clip_rect()
  end




function AGView:_launch_team_builder()
  self.show_team_modal = true
  self.team_open_dd = nil
  self.team_role = self.team_role or "Architect"
  local tc = self:_tool_cfg("cloud_api")
  self.team_provider = self.team_provider or tc.active_provider or "nvidia"
  self.team_model_scroll = 0

  -- Fetch live cloud_api models in background if cache is still empty
  if not (self.tool_model_lists and self.tool_model_lists["cloud_api"] and #self.tool_model_lists["cloud_api"] > 0) then
    local prev_tool = config.ai_sidebar.active_tool
    config.ai_sidebar.active_tool = "cloud_api"
    self:fetch_models(false)
    config.ai_sidebar.active_tool = prev_tool
  end

  local prov_models = self:_get_cloud_models_for_provider(self.team_provider)
  self.team_model = (prov_models[1] and prov_models[1].name) or ""

  -- Load any existing saved team into draft
  self.team_draft = {}
  local cfg_path = USERDIR .. PATHSEP .. "scripts/.team_config.json"
  local f = io.open(cfg_path, "r")
  if f then
    local raw = f:read("*a")
    f:close()
    local ok_j, json = pcall(require, "plugins.lsp.json")
    if ok_j and json and json.decode then
      local ok_d, arr = pcall(json.decode, raw)
      if ok_d and type(arr) == "table" then
        for _, item in ipairs(arr) do
          if type(item) == "table" and item.role and item.provider and item.model then
            table.insert(self.team_draft, { role = item.role, provider = item.provider, model = item.model })
          end
        end
      end
    end
  end
  core.redraw = true
end

function AGView:_apply_restored_model(tool_id, provider, model_name)
  local has_tool = tool_id and tool_id ~= "" and ((tool_id == "cloud_api") or (AI_TOOLS and AI_TOOLS.get(tool_id) ~= nil))
  if not has_tool and not model_name and not provider then return nil end

  local target_tool = has_tool and tool_id or (config.ai_sidebar.active_tool or "agy")
  config.ai_sidebar.active_tool = target_tool
  local tc = self:_tool_cfg(target_tool)

  if target_tool == "cloud_api" then
    local prov = (provider and provider ~= "") and provider or (model_name and model_name:match("^([^/]+)/"))
    if prov and prov ~= "" then
      tc.active_provider = prov
    end
    if model_name and model_name ~= "" then
      tc.selected_model = model_name
      config.antigravity.selected_model = model_name
    end
  else
    if model_name and model_name ~= "" then
      self:_set_active_model(model_name)
    end
  end

  if self.tool_model_lists[target_tool] and #self.tool_model_lists[target_tool] > 0 then
    self:_sync_model_list()
  else
    -- Populate dropdown list asynchronously without overwriting restored selected_model
    self:fetch_models()
  end

  self:state()._active_tool_id = target_tool
  self:state()._active_model_name = self:_active_model() or model_name
  return self:state()._active_model_name
end

function AGView:_rehydrate_thread_messages(thread_id, checkpoint_id, fork_info)
  core.add_thread(function()
    local py_bin = resolve_python_bin()
    local bridge = USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "ai_api_bridge.py"
    local proc = process.start({py_bin, bridge, "--get-thread-messages", thread_id})
    if proc then
      local out_tbl = {}
      while true do
        local chunk = proc:read_stdout(65536)
        if chunk and #chunk > 0 then table.insert(out_tbl, chunk) end
        if not proc:running() then break end
        coroutine.yield(0.05)
      end
      while true do
        local chunk = proc:read_stdout(65536)
        if not chunk or #chunk == 0 then break end
        table.insert(out_tbl, chunk)
      end
      local out = table.concat(out_tbl)
      if out and out ~= "" then
        local env = {}
        local fn = load(out, "thread_messages", "t", env)
        if fn then
          local ok, msgs = pcall(fn)
          if ok and type(msgs) == "table" and #msgs > 0 then
            local restored_model = self:_apply_restored_model(msgs.tool_id, msgs.provider, msgs.model)
            local model_badge = restored_model and ("\nModel restored: `" .. restored_model .. "`") or ""
            self:state().sessions = {}
            for _, m in ipairs(msgs) do
              self:_add_session(m.role or "ai", m.text or "")
            end
            if fork_info and fork_info.is_fork then
              self:_add_session("ai", "🌱 **Forked conversation branch from:** `" .. (fork_info.topic or thread_id) .. "`" .. model_badge .. "\nAll prior conversation context loaded into this new sub-branch session. Your next prompt will sprout a new branch path!")
            else
              self:_add_session("ai", "⚡ Resumed conversation at checkpoint `" .. tostring(checkpoint_id or ""):sub(1, 16) .. "`." .. model_badge .. "\nYou can continue asking questions from this memory branch.")
            end
            self:state().scroll_to_bottom = true
            core.redraw = true
          end
        end
      end
    end
  end)
end

function AGView:_run_next_plan_step(tab)
  local plan = tab and tab.plan
  if not plan or not plan.steps then return end
  if tab.status == "running" then return end
  local next_idx = nil
  for i, st in ipairs(plan.steps) do
    if st.status == "pending" then next_idx = i; break end
  end
  if not next_idx then
    plan.phase = "done"
    core.log("AI Sidebar: Plan complete!")
    core.redraw = true
    return
  end
  local st = plan.steps[next_idx]
  st.status = "in_progress"
  plan.current_idx = next_idx
  plan.phase = "running"
  local done_summary = {}
  for i = 1, next_idx - 1 do
    local prev = plan.steps[i]
    done_summary[#done_summary + 1] = string.format("- Step %d [%s]: %s", i, prev.status, prev.title)
  end
  local ctx = (#done_summary > 0) and ("\nCompleted so far:\n" .. table.concat(done_summary, "\n") .. "\n") or ""
  local step_prompt = string.format(
    "Plan goal: %s\n%s\nExecute ONLY Step %d/%d: %s%s\nKeep changes minimal, focused, and concise.",
    tostring(plan.task or plan.title),
    ctx,
    next_idx,
    #plan.steps,
    st.title,
    (st.detail and st.detail ~= "") and ("\nDetails: " .. st.detail) or ""
  )
  core.redraw = true
  self:submit(step_prompt, true, false)
end

function AGView:_skip_plan_step(tab)
  local plan = tab and tab.plan
  if not plan or not plan.steps then return end
  local idx = plan.current_idx
  if idx and plan.steps[idx] and (plan.steps[idx].status == "in_progress" or plan.steps[idx].status == "pending") then
    plan.steps[idx].status = "skipped"
  else
    for i, st in ipairs(plan.steps) do
      if st.status == "pending" then st.status = "skipped"; plan.current_idx = i; break end
    end
  end
  if tab.status ~= "running" and plan.phase == "running" then
    self:_run_next_plan_step(tab)
  else
    core.redraw = true
  end
end

function AGView:_on_plan_turn_finished(tab, recorded_ai, task_failed, stopped_by_user)
  local plan = tab and tab.plan
  if not plan then return end
  if plan.phase == "planning" then
    if plan.steps and #plan.steps > 0 then
      plan.phase = "running"
      core.add_thread(function()
        coroutine.yield(0.15)
        if tab.plan and tab.plan.phase == "running" and tab.status ~= "running" then
          self:_run_next_plan_step(tab)
        end
      end)
    else
      -- Fallback parse if model returned JSON without [PLAN_JSON:] tag
      local jraw = (recorded_ai or ""):match("```json%s*(%b{})%s*```") or (recorded_ai or ""):match("(%b{})")
      local parsed = nil
      if jraw then
        local ok_j, json = pcall(require, "plugins.lsp.json")
        if ok_j and json and json.decode then
          local ok_d, d = pcall(json.decode, jraw)
          if ok_d and type(d) == "table" and type(d.steps) == "table" and #d.steps > 0 then parsed = d end
        end
      end
      if parsed then
        plan.title = tostring(parsed.title or "Execution Plan")
        plan.steps = {}
        for i, s in ipairs(parsed.steps) do
          plan.steps[i] = { id = tonumber(s.id) or i, title = tostring(s.title or ("Step " .. i)), detail = tostring(s.detail or ""), status = "pending" }
        end
        plan.phase = "running"
        core.add_thread(function()
          coroutine.yield(0.15)
          if tab.plan and tab.plan.phase == "running" and tab.status ~= "running" then
            self:_run_next_plan_step(tab)
          end
        end)
      else
        plan.phase = "paused"
      end
    end
    core.redraw = true
    return
  end
  if plan.phase == "running" then
    local idx = plan.current_idx
    if idx and plan.steps[idx] and plan.steps[idx].status == "in_progress" then
      if task_failed or stopped_by_user then
        plan.steps[idx].status = "failed"
        plan.phase = "paused"
        core.redraw = true
        return
      else
        plan.steps[idx].status = "done"
      end
    end
    core.add_thread(function()
      coroutine.yield(0.15)
      if tab.plan and tab.plan.phase == "running" and tab.status ~= "running" then
        self:_run_next_plan_step(tab)
      end
    end)
  end
end

function AGView:on_mouse_pressed(button, mx, my, clicks)
  AGView.super.on_mouse_pressed(self, button, mx, my, clicks)
  if not self.visible or not self.size or self.size.x <= 1 then return false end
  core.set_active_view(self)

  -- Interview modal click handling
  if self.show_interview_modal and button == "left" then

    if ag_point_in(self._interview_close_btn, mx, my) then
      self.show_interview_modal = false
      self._interview_modal_logged = false
      self._interview_btns_logged = false
      core.redraw = true
      return true
    elseif ag_point_in(self._interview_jd_text_btn, mx, my) then
      core.command_view:enter("Paste JD text:", {
        submit = function(text)
          self.interview_config.jd_text = text or ""
          self.interview_config.jd_name = nil
          self.interview_config.no_resume = false
          self.interview_config.supports_lang = false
          self.interview_config.teacher_mode = false
          core.redraw = true
        end
      })
      return true
    elseif ag_point_in(self._interview_resume_file_tab, mx, my) then
      self._interview_text_inputs.resume = false
      core.redraw = true
      return true
    elseif ag_point_in(self._interview_resume_text_tab, mx, my) then
      self._interview_text_inputs.resume = true
      core.redraw = true
      return true
    elseif ag_point_in(self._interview_resume_btn, mx, my) then
      core.command_view:enter("Enter resume file path:", {
        submit = function(path)
          path = path:match("^%s*(.-)%s*$")
          if #path > 0 then
            local norm_path = common.normalize_path(path)
            local abs_path = norm_path
            if not norm_path:match("^[A-Za-z]:[/\\]") and not norm_path:match("^[/\\]") then
              local pdir = core.project_dir or (core.project_directories and core.project_directories[1] and core.project_directories[1].name) or "."
              abs_path = pdir .. PATHSEP .. norm_path
            end
            local file_info = system.get_file_info(abs_path)
            if file_info then
              self.interview_config.resume_file = abs_path
              if abs_path:lower():match("%.pdf$") then
                self._interview_pdf_gen = (self._interview_pdf_gen or 0) + 1
                local my_pdf_gen = self._interview_pdf_gen
                self._interview_pdf_pending = true
                local pdf_engine = USERDIR .. PATHSEP .. "plugins" .. PATHSEP .. "pdf_engine.py"
                local temp_out = USERDIR .. PATHSEP .. "tempfiles" .. PATHSEP .. "resume_extract_" .. os.time() .. "_" .. my_pdf_gen .. ".lua"
                system.mkdir(USERDIR .. PATHSEP .. "tempfiles")
                local pdf_proc = process.start({resolve_python_bin(), pdf_engine, "extract", abs_path, temp_out})
                if pdf_proc then
                  core.add_thread(function()
                    local waited = 0
                    while pdf_proc:running() and waited < 20 do
                      coroutine.yield(0.1)
                      waited = waited + 0.1
                    end
                    local ok, result = pcall(dofile, temp_out)
                    os.remove(temp_out)
                    if self._interview_pdf_gen == my_pdf_gen then
                      self._interview_pdf_pending = false
                      if ok and result and result.success and result.text then
                        self.interview_config.resume_text = result.text
                      end
                    end
                    core.redraw = true
                  end)
                else
                  self._interview_pdf_pending = false
                end
              end
            end
          end
        end
      })
      return true
    elseif ag_point_in(self._interview_resume_text_btn, mx, my) then
      core.command_view:enter("Paste resume text:", {
        submit = function(text)
          self.interview_config.resume_text = text or ""
          core.redraw = true
        end
      })
      return true
    end

    -- Preset JD buttons
    if ag_point_in(self._interview_preset_prev, mx, my) then
      local n = #PRESET_JDS
      self._interview_preset_idx = ((self._interview_preset_idx or 1) - 2) % n + 1
      core.redraw = true
      return true
    end
    if ag_point_in(self._interview_preset_next, mx, my) then
      local n = #PRESET_JDS
      self._interview_preset_idx = ((self._interview_preset_idx or 1) % n) + 1
      core.redraw = true
      return true
    end
    if ag_point_in(self._interview_preset_apply, mx, my) then
      local pv = PRESET_JDS[self._interview_preset_idx or 1]
      if pv then
        self.interview_config.jd_text = pv.jd
        self.interview_config.jd_name = pv.name
        self.interview_config.no_resume = (pv.no_resume == true)
        self.interview_config.supports_lang = (pv.supports_lang == true)
        if not self.interview_config.no_resume then
          self.interview_config.teacher_mode = false
        end
        if pv.default_type then
          self.interview_config.interview_type = pv.default_type
        end
      end
      core.redraw = true
      return true
    end

    -- DSA Language selector buttons (only active when preset supports language choice)
    if self.interview_config.supports_lang then
      local n_l = #INTERVIEW_LANGUAGES
      local l_idx = self._interview_lang_idx or 1
      if ag_point_in(self._interview_lang_prev, mx, my) then
        l_idx = (l_idx - 2) % n_l + 1
        self._interview_lang_idx = l_idx
        self.interview_config.preferred_lang = INTERVIEW_LANGUAGES[l_idx].id
        self.interview_config.preferred_ext = INTERVIEW_LANGUAGES[l_idx].ext
        core.redraw = true
        return true
      end
      if ag_point_in(self._interview_lang_next, mx, my) or ag_point_in(self._interview_lang_label_btn, mx, my) then
        l_idx = (l_idx % n_l) + 1
        self._interview_lang_idx = l_idx
        self.interview_config.preferred_lang = INTERVIEW_LANGUAGES[l_idx].id
        self.interview_config.preferred_ext = INTERVIEW_LANGUAGES[l_idx].ext
        core.redraw = true
        return true
      end
      local n_s = #INTERVIEW_DSA_SOURCES
      local s_idx = self._interview_src_idx or 1
      if ag_point_in(self._interview_src_prev, mx, my) then
        s_idx = (s_idx - 2) % n_s + 1
        self._interview_src_idx = s_idx
        self.interview_config.dsa_source = INTERVIEW_DSA_SOURCES[s_idx].id
        core.redraw = true
        return true
      end
      if ag_point_in(self._interview_src_next, mx, my) or ag_point_in(self._interview_src_label_btn, mx, my) then
        s_idx = (s_idx % n_s) + 1
        self._interview_src_idx = s_idx
        self.interview_config.dsa_source = INTERVIEW_DSA_SOURCES[s_idx].id
        core.redraw = true
        return true
      end
    end

    -- Type buttons (separate if, not elseif)
    if self._interview_type_btns then
      for i, btn in ipairs(self._interview_type_btns) do
        if ag_point_in(btn, mx, my) then
          self.interview_config.interview_type = btn.type
          core.redraw = true
          return true
        end
      end
    end

    -- Diff buttons (separate if)
    if self._interview_diff_btns then
      for i, btn in ipairs(self._interview_diff_btns) do
        if ag_point_in(btn, mx, my) then
          self.interview_config.difficulty = btn.diff
          core.redraw = true
          return true
        end
      end
    end

    -- Duration buttons (separate if)
    if self._interview_dur_btns then
      for i, btn in ipairs(self._interview_dur_btns) do
        if ag_point_in(btn, mx, my) then
          self.interview_config.duration_minutes = btn.minutes
          core.redraw = true
          return true
        end
      end
    end

    -- Teams checkbox
    if ag_point_in(self._interview_teams_btn, mx, my) then
      config.ai_sidebar = config.ai_sidebar or {}
      config.ai_sidebar.use_teams_for_interview = not config.ai_sidebar.use_teams_for_interview
      if not config.ai_sidebar.use_teams_for_interview then
        self.interview_team = nil
        self.interview_team_idx = 0
        self._interview_last_speaker = nil
      end
      core.redraw = true
      return true
    end

    -- Teacher Mode checkbox (strictly for no-resume presets: DSA, System Design, AI-*)
    if self.interview_config.no_resume and ag_point_in(self._interview_teacher_btn, mx, my) then
      self.interview_config.teacher_mode = not (self.interview_config.teacher_mode == true)
      core.redraw = true
      return true
    end

    -- Start button
    if self._interview_start_btn and ag_point_in(self._interview_start_btn, mx, my) then
      self:_start_interview()
      return true
    end

    -- Cancel button
    if self._interview_cancel_btn and ag_point_in(self._interview_cancel_btn, mx, my) then
      self.show_interview_modal = false
      self._interview_modal_logged = false
      self._interview_btns_logged = false
      core.redraw = true
      return true
    end
    
    -- Verbose hit testing
    if self._interview_close_btn then
    end
    if self._interview_jd_text_btn then
    end
    if self._interview_type_btns then
      for i, btn in ipairs(self._interview_type_btns) do
      end
    end
    return true
  end

  -- Full isolation for Chat Memory Tree View (prevents any background click-through)
  if self.show_history_tree then
    local function open_history_thread(target_thread, checkpoint_id, topic, is_fork)
      self.show_history_tree = false
      self.show_skills_modal = false
      self.marketplace_skills = nil
      self:state().sessions = {}
      self:state().has_session = true
      self:state().status = "idle"
      self:state().checkpoint_id = checkpoint_id

      if is_fork then
        local new_thread = "thread_" .. os.time() .. "_" .. math.random(100000, 999999)
        core.log("Forking thread " .. tostring(target_thread) .. " into new sub-branch: " .. new_thread)
        self:state().cid = new_thread
        self:state().thread_id = new_thread
        self:state().parent_thread_id = target_thread
        self:_add_session("ai", "🌱 Sprouting new sub-branch from: `" .. tostring(topic or target_thread) .. "`...\nCloning memory lineage...")
        self:state().scroll_to_bottom = true
        core.redraw = true
        self:_rehydrate_thread_messages(target_thread, checkpoint_id, { topic = topic, is_fork = true })
      else
        core.log("Resuming thread: " .. tostring(target_thread))
        self:state().cid = target_thread
        self:state().thread_id = target_thread
        self:state().parent_thread_id = nil
        self:_add_session("ai", "Resuming conversation thread: " .. tostring(target_thread) .. "...\nLoading past conversation...")
        self:state().scroll_to_bottom = true
        core.redraw = true
        self:_rehydrate_thread_messages(target_thread, checkpoint_id, nil)
      end
    end

    if button == "left" then
      -- 1. Check Header Close Button
      if self._hist_toggle_rect then
        local r = self._hist_toggle_rect
        if mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h then
          self.show_history_tree = false
          core.redraw = true
          return true
        end
      end

      -- 2. Check Header Prune Button
      if self._hist_prune_rect then
        local r = self._hist_prune_rect
        if mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h then
          self:prune_history()
          core.redraw = true
          return true
        end
      end

      -- 3. Check Bottom Inspector Action Buttons (Fork or Resume)
      if self._hist_action_rects then
        for _, r in ipairs(self._hist_action_rects) do
          if mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h then
            open_history_thread(r.thread, r.id, r.topic, r.action == "fork")
            return true
          end
        end
      end

      -- 4. Check Bough Collapse / Expand Toggles
      if self._hist_bough_rects and self._raw_history_data then
        for _, r in ipairs(self._hist_bough_rects) do
          if mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h then
            self.collapsed_boughs = self.collapsed_boughs or {}
            self.collapsed_boughs[r.group] = not self.collapsed_boughs[r.group]
            self:_layout_history(self._raw_history_data)
            self.history_scroll_y = math.max(0, math.min(self.history_max_scroll or 0, self.history_scroll_y or 0))
            core.redraw = true
            return true
          end
        end
      end

      -- 5. Check Fork Leaves (click restores/continues chat directly from this forked leaf)
      if self._hist_leaf_rects then
        for _, r in ipairs(self._hist_leaf_rects) do
          if mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h then
            open_history_thread(r.thread, r.id, r.topic, false)
            return true
          end
        end
      end

      -- 6. Check Branch Topic Pills (single click pins in Inspector; double-click resumes directly)
      if self._hist_node_rects then
        for _, r in ipairs(self._hist_node_rects) do
          if mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h then
            if clicks and clicks >= 2 then
              open_history_thread(r.thread, r.id, r.topic, false)
            else
              self.pinned_hist_item = r.conv
              self._hover_inspector_item = r.conv
              core.redraw = true
            end
            return true
          end
        end
      end

      -- 7. Empty tree canvas click clears pin (returns Inspector to live hover)
      if not self._hist_tree_bottom or my < self._hist_tree_bottom then
        self.pinned_hist_item = nil
      end
      core.redraw = true
      return true
    elseif button == "right" and self._hist_leaf_rects then
      -- Right-click pins a leaf in the Bottom Inspector for Fork/Inspection without leaving tree
      for _, r in ipairs(self._hist_leaf_rects) do
        if mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h then
          self.pinned_hist_item = r.conv
          self._hover_inspector_item = r.conv
          core.redraw = true
          return true
        end
      end
    end
    -- Also consume other mouse buttons in memory tree
    return true
  end

  -- 1b. Full isolation for Team Builder Modal
  if self.show_team_modal then
    if button == "left" then
      if ag_point_in(self._team_close_rect, mx, my) then
        self.team_open_dd = nil
        self.show_team_modal = false
        core.redraw = true
        return true
      end
      local mw = self.size.x - 28 * SCALE
      local mh = self.size.y - 44 * SCALE
      local mx_modal = self.position.x + 14 * SCALE
      local my_modal = self.position.y + 22 * SCALE
      if mx < mx_modal or mx > mx_modal + mw or my < my_modal or my > my_modal + mh then
        self.team_open_dd = nil
        self.show_team_modal = false
        core.redraw = true
        return true
      end

      -- If a dropdown menu is open, handle item selection or close on outside click
      if self.team_open_dd then
        if ag_point_in(self._team_dd_popup_rect, mx, my) then
          for _, item in ipairs(self._team_dd_items or {}) do
            if ag_point_in(item, mx, my) then
              if item.kind == "role" then
                if item.id == "+ Custom" then
                  core.command_view:enter("Custom Agent Role", {
                    submit = function(txt)
                      local clean_r = (txt or ""):match("^%s*(.-)%s*$")
                      if clean_r ~= "" then self.team_role = clean_r end
                      core.redraw = true
                    end
                  })
                else
                  self.team_role = item.id
                end
              elseif item.kind == "provider" then
                self.team_provider = item.id
                self.team_model_scroll = 0
                local pm = self:_get_cloud_models_for_provider(item.id)
                self.team_model = (pm[1] and pm[1].name) or ""
              elseif item.kind == "model" then
                self.team_model = item.id
              end
              self.team_open_dd = nil
              core.redraw = true
              return true
            end
          end
          return true
        end
        -- Allow switching directly to another dropdown trigger, else just close open dropdown
        if not (ag_point_in(self._team_dd_role_rect, mx, my) or ag_point_in(self._team_dd_prov_rect, mx, my) or ag_point_in(self._team_dd_model_rect, mx, my)) then
          self.team_open_dd = nil
          core.redraw = true
          return true
        end
      end

      if ag_point_in(self._team_dd_role_rect, mx, my) then
        self.team_open_dd = (self.team_open_dd == "role") and nil or "role"
        core.redraw = true
        return true
      end
      if ag_point_in(self._team_dd_prov_rect, mx, my) then
        self.team_open_dd = (self.team_open_dd == "provider") and nil or "provider"
        core.redraw = true
        return true
      end
      if ag_point_in(self._team_dd_model_rect, mx, my) then
        self.team_open_dd = (self.team_open_dd == "model") and nil or "model"
        core.redraw = true
        return true
      end

      for _, r in ipairs(self._team_rm_rects or {}) do
        if ag_point_in(r, mx, my) and self.team_draft then
          table.remove(self.team_draft, r.idx)
          core.redraw = true
          return true
        end
      end
      for _, r in ipairs(self._team_btn_rects or {}) do
        if ag_point_in(r, mx, my) then
          self.team_draft = self.team_draft or {}
          if r.id == "add" then
            local sel_m = self.team_model or ""
            local prov = self.team_provider or sel_m:match("^([^/]+)/") or "nvidia"
            local mod = sel_m:match("^[^/]+/(.+)$") or sel_m
            if mod == "" then mod = "default" end
            table.insert(self.team_draft, {
              role = self.team_role or "Architect",
              provider = prov,
              model = mod,
            })
          elseif r.id == "clear" then
            self.team_draft = {}
            self._team_active_count = 0
            pcall(os.remove, USERDIR .. PATHSEP .. "scripts/.team_config.json")
            core.log("[AI Sidebar] Cleared Team Swarm configuration.")
          elseif r.id == "save" and #self.team_draft > 0 then
            pcall(system.mkdir, USERDIR .. PATHSEP .. "scripts")
            local p = USERDIR .. PATHSEP .. "scripts/.team_config.json"
            local ok_j, json = pcall(require, "plugins.lsp.json")
            local encoded = nil
            local out_arr = {}
            for i, ag_item in ipairs(self.team_draft) do
              table.insert(out_arr, {
                id = "agent_" .. tostring(i),
                provider = ag_item.provider,
                model = ag_item.model,
                role = ag_item.role,
              })
            end
            if ok_j and json and json.encode then
              encoded = json.encode(out_arr)
            else
              local parts = {}
              for _, a in ipairs(out_arr) do
                table.insert(parts, string.format('{"id":%q,"provider":%q,"model":%q,"role":%q}', a.id, a.provider, a.model, a.role))
              end
              encoded = "[" .. table.concat(parts, ",") .. "]"
            end
            local f = io.open(p, "w")
            if f then
              f:write(encoded)
              f:close()
              config.ai_sidebar.active_tool = "cloud_api"
              local hunter_role = out_arr[#out_arr].role
              self._team_active_count = #out_arr
              self.team_open_dd = nil
              self.show_team_modal = false
              self:_add_session("ai", string.format("Team Swarm ready (%d agents, Hunter: **%s**). Type a prompt to run workers in parallel!", #out_arr, hunter_role))
            end
          end
          core.redraw = true
          return true
        end
      end
    end
    return true
  end

  -- 1. Full isolation for API Management View (prevent any background click-through)
  if self.show_api_view then
    if button == "left" then
      if self._api_close_rect then
        local c = self._api_close_rect
        if mx >= c.x and mx <= c.x + c.w and my >= c.y and my <= c.y + c.h then
          self.show_api_view = false
          core.redraw = true
          return true
        end
      end
      local mw = self.size.x - 40 * SCALE
      local mh = self.size.y - 60 * SCALE
      local mx_modal = self.position.x + 20 * SCALE
      local my_modal = self.position.y + 30 * SCALE
      if mx < mx_modal or mx > mx_modal + mw or my < my_modal or my > my_modal + mh then
        self.show_api_view = false
        core.redraw = true
        return true
      end
      if self._api_btns then
        for _, btn in ipairs(self._api_btns) do
          if mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h then
            if btn.action == "Delete" then
              local bridge = USERDIR .. PATHSEP .. "scripts/ai_api_bridge.py"
              core.add_thread(function()
                local p = process.start({ resolve_python_bin(), bridge, "--provider", btn.p, "--delete-key" })
                if p then
                  while p:running() do coroutine.yield(0.1) end
                end
                if btn.p and btn.p:match("^MCP::") then
                  local srv_name = btn.p:match("^MCP::([^:]+)")
                  if srv_name and self.tool_health_map then self.tool_health_map[srv_name] = nil end
                  self:reload_tools_and_skills(true)
                elseif (btn.p == "cloudflare" or btn.p == "groq" or btn.p == "gemini") and self.voice_proc then
                  pcall(function() self.voice_proc:write("QUIT\n") end)
                  pcall(function() self.voice_proc:kill() end)
                  self.voice_proc = nil
                end
                self:submit("/api")
              end)
            elseif btn.action == "URL/Key" or btn.action == "Edit" or btn.action == "Set Key" then
              self:_prompt_for_api_key(btn.p)
            elseif btn.action == "Use" then
              local chosen_model = nil
              if self.tool_model_lists and self.tool_model_lists["cloud_api"] then
                for _, m in ipairs(self.tool_model_lists["cloud_api"]) do
                  if m.name:match("^" .. btn.p .. "[/\\]") then
                    chosen_model = m.name
                    break
                  end
                end
              end
              if not chosen_model then
                local defaults = {
                  groq      = "groq/qwen/qwen3.8-27b",
                  gemini    = "gemini/gemini-2.5-flash",
                  nvidia    = "nvidia/nvidia/nemotron-3.5-lightning-30b-a3b",
                  amd       = "amd/DeepSeek-V4.1-Flash",
                  openai    = "openai/gpt-4o",
                  anthropic = "anthropic/claude-3-7-sonnet-20250219",
                  ollama    = "ollama/mistral-large-3:675b",
                  omniroute = "omniroute/default",
                }
                chosen_model = defaults[btn.p] or (btn.p .. "/default")
              end
              config.ai_sidebar.active_tool = "cloud_api"
              local tc = self:_tool_cfg("cloud_api")
              tc.active_provider = btn.p
              tc.selected_model = chosen_model
              config.antigravity.selected_model = chosen_model
              self:_sync_model_list()
              self:state().has_session = false
              self.show_api_view = false
              core.log("AI Sidebar: Switched to " .. btn.p:upper() .. " (" .. chosen_model .. ")")
              core.redraw = true
            else
              self:_prompt_for_api_key(btn.p)
            end
            return true
          end
        end
      end
    end
    return true
  end

  -- 2. Full isolation for Usage View
  if self.show_usage_view then
    if button == "left" then
      if self._usage_close_rect then
        local c = self._usage_close_rect
        if mx >= c.x and mx <= c.x + c.w and my >= c.y and my <= c.y + c.h then
          self.show_usage_view = false
          core.redraw = true
          return true
        end
      end
      local mw = self.size.x - 40 * SCALE
      local mh = self.size.y - 60 * SCALE
      local mx_modal = self.position.x + 20 * SCALE
      local my_modal = self.position.y + 30 * SCALE
      if mx < mx_modal or mx > mx_modal + mw or my < my_modal or my > my_modal + mh then
        self.show_usage_view = false
        core.redraw = true
        return true
      end
      if self._usage_links then
        for _, link in ipairs(self._usage_links) do
          if ag_point_in(link, mx, my) then
            if system.open_url then
              system.open_url(link.url)
            elseif PLATFORM == "Windows" then
              system.exec("start \"\" \"" .. link.url .. "\"")
            elseif PLATFORM == "Mac OS X" then
              system.exec("open \"" .. link.url .. "\"")
            else
              system.exec("xdg-open \"" .. link.url .. "\"")
            end
            return true
          end
        end
      end
    end
    return true
  end

  -- 3. Full isolation for Skills Modal (must precede _form_rects and block all mouse buttons)
  if self.show_skills_modal then
    if button == "right" and not self.active_tool_config and not self.active_skill_preview and self._market_add_repo_btn then
      local btn = self._market_add_repo_btn
      if mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h then
        core.command_view:enter("Remove GitHub Repository Source (e.g. owner/repo)", {
          submit = function(repo)
            self:add_custom_source_repo("-" .. repo)
          end
        })
        return true
      end
    end
    if button ~= "left" then return true end
      -- 0. Active Tool Configuration Sheet clicks
      if self.active_tool_config then
        local function check_btn(btn)
          return btn and (mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h)
        end
        if check_btn(self._cfg_close_btn) or check_btn(self._cfg_cancel_btn) then
          self.active_tool_config = nil
          core.redraw = true
          return true
        end
        if check_btn(self._cfg_test_btn) then
          self:test_tool_health(self.active_tool_config.id)
          return true
        end
        if check_btn(self._cfg_auth_btn) then
          self:launch_tool_browser_auth(self.active_tool_config.id)
          return true
        end
        if check_btn(self._cfg_save_btn) then
          local tool_id = self.active_tool_config.id
          local cfg = self.active_tool_config.config
          self:save_tool_config(tool_id, cfg, function()
            core.log("[Aether] Successfully saved & verified " .. tool_id)
            self.active_tool_config = nil
          end)
          return true
        end
        if check_btn(self._cfg_add_var_btn) then
          core.command_view:enter("Environment Variable Name (e.g. GITHUB_TOKEN)", {
            submit = function(key_name)
              if key_name and key_name ~= "" then
                core.command_view:enter("Value for " .. key_name, {
                  submit = function(val)
                    if self.active_tool_config and self.active_tool_config.config then
                      self.active_tool_config.config.env = self.active_tool_config.config.env or {}
                      self.active_tool_config.config.env[key_name] = val
                      core.redraw = true
                    end
                  end
                })
              end
            end
          })
          return true
        end
        if check_btn(self._cfg_edit_cmd_btn) then
          local current_args = table.concat(self.active_tool_config.config.args or {}, " ")
          core.command_view:enter("Command Arguments (space-separated)", {
            text = current_args,
            submit = function(arg_str)
              if self.active_tool_config and self.active_tool_config.config then
                local new_args = {}
                for a in arg_str:gmatch("%S+") do table.insert(new_args, a) end
                self.active_tool_config.config.args = new_args
                core.redraw = true
              end
            end
          })
          return true
        end
        if self._cfg_env_edit_btns then
          for _, eb in ipairs(self._cfg_env_edit_btns) do
            if check_btn(eb) then
              core.command_view:enter("Value for " .. eb.key, {
                text = eb.current_val or "",
                submit = function(new_val)
                  if self.active_tool_config and self.active_tool_config.config then
                    self.active_tool_config.config.env = self.active_tool_config.config.env or {}
                    self.active_tool_config.config.env[eb.key] = new_val
                    core.redraw = true
                  end
                end
              })
              return true
            end
          end
        end
        if self._cfg_env_clear_btns then
          for _, cb in ipairs(self._cfg_env_clear_btns) do
            if check_btn(cb) then
              if self.active_tool_config and self.active_tool_config.config and self.active_tool_config.config.env then
                self.active_tool_config.config.env[cb.key] = nil
                core.redraw = true
              end
              return true
            end
          end
        end
        if self._cfg_modal_rect then
          local mr = self._cfg_modal_rect
          if mx < mr.x or mx > mr.x + mr.w or my < mr.y or my > mr.y + mr.h then
            self.active_tool_config = nil
            core.redraw = true
            return true
          end
        end
        return true
      end

      -- 1. Preview Modal clicks
      if self.active_skill_preview then
        local function check_btn(btn)
          return btn and (mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h)
        end
        local function close_preview_state()
          self.active_skill_preview = nil
          self.preview_scroll_y = 0
          self.preview_target_scroll_y = nil
          self.preview_max_scroll = 0
          self._preview_sb_dragging = false
        end
        if check_btn(self._preview_sb_rect) and self._preview_sb_metrics and (self.preview_max_scroll or 0) > 0 then
          local m = self._preview_sb_metrics
          self._preview_sb_dragging = true
          if my >= m.thumb_y and my <= m.thumb_y + m.thumb_h then
            self._preview_sb_drag_off = my - m.thumb_y
          else
            self._preview_sb_drag_off = math.floor(m.thumb_h / 2)
            local avail = math.max(1, m.track_h - m.thumb_h)
            local rel_y = math.max(0, math.min(avail, my - m.track_y - self._preview_sb_drag_off))
            self.preview_scroll_y = (rel_y / avail) * self.preview_max_scroll
            self.preview_target_scroll_y = nil
          end
          core.redraw = true
          return true
        end
        if check_btn(self._preview_close_btn) or check_btn(self._preview_cancel_btn) then
          close_preview_state()
          core.redraw = true
          return true
        end
        if check_btn(self._preview_config_btn) then
          local item = self.active_skill_preview
          close_preview_state()
          self:open_tool_config(item)
          return true
        end
        if check_btn(self._preview_install_btn) then
          local item = self.active_skill_preview
          close_preview_state()
          self:install_skill(item)
          core.redraw = true
          return true
        end
        if check_btn(self._preview_uninstall_btn) then
          local item = self.active_skill_preview
          close_preview_state()
          self:uninstall_skill(item.id)
          core.redraw = true
          return true
        end
        if check_btn(self._preview_repo_btn) then
          local url = self.active_skill_preview.repo_url
          if url and url ~= "" then
            if system.open_url then system.open_url(url)
            elseif PLATFORM == "Windows" then system.exec("start \"\" \"" .. url .. "\"") end
          end
          return true
        end
        if self._preview_modal_rect then
          local pr = self._preview_modal_rect
          if mx < pr.x or mx > pr.x + pr.w or my < pr.y or my > pr.y + pr.h then
            close_preview_state()
            core.redraw = true
            return true
          end
        end
        return true
      end

      -- 2. Header & Modal controls
      if self._market_close_btn then
        local btn = self._market_close_btn
        if mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h then
          self.show_skills_modal = false
          core.redraw = true
          return true
        end
      end

      if self._market_tab_skills_btn then
        local btn = self._market_tab_skills_btn
        if mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h then
          self.show_tools_tab = false
          self.market_page = 1
          self.market_scroll_y = 0
          self:fetch_marketplace()
          return true
        end
      end
      if self._market_tab_tools_btn then
        local btn = self._market_tab_tools_btn
        if mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h then
          self.show_tools_tab = true
          self.market_page = 1
          self.market_scroll_y = 0
          self:fetch_marketplace()
          return true
        end
      end

      if self._market_browse_btn then
        local btn = self._market_browse_btn
        if mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h then
          if self.show_installed_skills then
            self.show_installed_skills = false
            self.market_page = 1
            self.market_scroll_y = 0
            self:fetch_marketplace()
          end
          return true
        end
      end

      if self._market_installed_btn then
        local btn = self._market_installed_btn
        if mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h then
          if not self.show_installed_skills then
            self.show_installed_skills = true
            self.market_page = 1
            self.market_scroll_y = 0
            self:fetch_marketplace()
          end
          return true
        end
      end

      if self._market_manage_btn then
        local btn = self._market_manage_btn
        if mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h then
          self.show_installed_skills = not self.show_installed_skills
          self.market_page = 1
          self.market_scroll_y = 0
          self:fetch_marketplace()
          return true
        end
      end

      if self._market_refresh_btn then
        local btn = self._market_refresh_btn
        if mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h then
          self:fetch_marketplace(true)
          return true
        end
      end

      if self._market_search_clear_btn then
        local btn = self._market_search_clear_btn
        if mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h then
          self.market_search_query = ""
          self.market_page = 1
          self.market_scroll_y = 0
          self:fetch_marketplace()
          return true
        end
      end

      if self._market_search_btn then
        local btn = self._market_search_btn
        if mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h then
          core.command_view:enter("Search Marketplace", {
            text = self.market_search_query or "",
            submit = function(text)
              self.market_search_query = text
              self.market_page = 1
              self.market_scroll_y = 0
              self:fetch_marketplace()
            end
          })
          return true
        end
      end

      if self._market_clear_filters_btn then
        local btn = self._market_clear_filters_btn
        if mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h then
          self.market_category = "all"
          self.market_search_query = ""
          self.market_page = 1
          self.market_scroll_y = 0
          self:fetch_marketplace()
          return true
        end
      end

      -- Source Selector Chips
      if self._market_source_chips then
        for _, chip in ipairs(self._market_source_chips) do
          if mx >= chip.x and mx <= chip.x + chip.w and my >= chip.y and my <= chip.y + chip.h then
            self.market_source = chip.id
            self.market_page = 1
            self.market_scroll_y = 0
            self:fetch_marketplace()
            return true
          end
        end
      end

      -- Add / Remove Custom GitHub Repo Source Button (left-click adds, right-click or '-' prefix removes)
      if self._market_add_repo_btn then
        local btn = self._market_add_repo_btn
        if mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h then
          if button == "right" then
            core.command_view:enter("Remove GitHub Repository Source (e.g. owner/repo)", {
              submit = function(repo)
                self:add_custom_source_repo("-" .. repo)
              end
            })
          else
            core.command_view:enter("Add GitHub Repo Source (e.g. cloudflare/skills; prefix '-' to remove)", {
              submit = function(repo)
                self:add_custom_source_repo(repo)
              end
            })
          end
          return true
        end
      end

      -- Category Filter Chips
      if self._market_cat_chips then
        for _, chip in ipairs(self._market_cat_chips) do
          if mx >= chip.x and mx <= chip.x + chip.w and my >= chip.y and my <= chip.y + chip.h then
            self.market_category = chip.id
            self.market_scroll_y = 0
            core.redraw = true
            return true
          end
        end
      end

      -- Add Custom / URL button
      if self._market_add_btn then
        local btn = self._market_add_btn
        if mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h then
          if self.show_installed_skills then
            core.command_view:enter("Custom Skill Title", {
              submit = function(title)
                core.command_view:enter("System Prompt Content", {
                  submit = function(content)
                    local skill = {
                      id = "custom_" .. tostring(os.time()),
                      title = title,
                      description = "Custom user-defined skill",
                      system_prompt = content,
                      author = "You",
                      domain = "Custom"
                    }
                    self:install_skill(skill)
                  end
                })
              end
            })
          else
            core.command_view:enter("Paste GitHub Repo, npm Package, or MCP Server ID", {
              submit = function(url)
                local trimmed = (url or ""):match("^%s*(.-)%s*$")
                if trimmed == "" then return end
                if self.show_tools_tab then
                  self:install_skill({id = trimmed, title = trimmed, name = trimmed, description = "Installed from URL/ID"})
                else
                  local is_gh = trimmed:lower():find("github%.com/") or (not trimmed:match("^@") and trimmed:match("^[A-Za-z0-9_%.%-]+/[A-Za-z0-9_%.%-]+"))
                  if is_gh then
                    self:resolve_github_skill_input(trimmed)
                  else
                    local skill = {
                      id = "custom_" .. tostring(os.time()),
                      title = trimmed:match("([^/]+)$") or trimmed,
                      repo_url = trimmed,
                      description = "Custom skill from " .. trimmed,
                      domain = "Custom",
                      author = "Community"
                    }
                    self:install_skill(skill)
                  end
                end
              end
            })
          end
          return true
        end
      end

      -- Pagination
      if not self.show_installed_skills then
        if self._market_prev_btn then
          local b = self._market_prev_btn
          if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
            self.market_page = math.max(1, (self.market_page or 1) - 1)
            self.market_scroll_y = 0
            self:fetch_marketplace()
            return true
          end
        end
        if self._market_next_btn then
          local b = self._market_next_btn
          if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
            self.market_page = math.min(self.market_total_pages or 1, (self.market_page or 1) + 1)
            self.market_scroll_y = 0
            self:fetch_marketplace()
            return true
          end
        end
      end

      -- 3. Cards & Action Buttons within clip rect
      local cr = self._market_clip_rect
      local in_clip = cr and (mx >= cr.x and mx <= cr.x + cr.w and my >= cr.y and my <= cr.y + cr.h)
      if in_clip then
        if self._market_action_btns then
          for _, btn in ipairs(self._market_action_btns) do
            if mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h then
              if btn.action == "config" then
                self:open_tool_config(btn.item)
                return true
              elseif btn.action == "activate_skill" then
                local cur_id = type(self.active_skill) == "table" and self.active_skill.id or self.active_skill
                if cur_id == btn.item.id then
                  self.active_skill = nil
                  core.log("[Aether] Deactivated skill: " .. (btn.item.title or btn.item.id))
                else
                  self.active_skill = btn.item
                  core.log("[Aether] Activated skill: " .. (btn.item.title or btn.item.id) .. " (ready immediately in chat)")
                end
                core.redraw = true
                return true
              elseif btn.action == "install" then
                self:install_skill(btn.item)
                return true
              elseif btn.action == "uninstall" then
                self:uninstall_skill(btn.item.id)
                return true
              elseif btn.action == "details" then
                self:open_skill_preview(btn.item)
                return true
              end
            end
          end
        end

        if self._market_rects then
          for _, crd in ipairs(self._market_rects) do
            if mx >= crd.x and mx <= crd.x + crd.w and my >= crd.y and my <= crd.y + crd.h then
              self:open_skill_preview(crd.item)
              return true
            end
          end
        end
      end

      -- 4. Click outside modal window closes modal
      if self._market_modal_rect then
        local r = self._market_modal_rect
        if mx < r.x or mx > r.x + r.w or my < r.y or my > r.y + r.h then
          self.show_skills_modal = false
          core.redraw = true
          return true
        end
      end
      return true
    end

    -- 4. Mention popup overlay (above chat & composer)
    if self:state().mention_suggestions and #self:state().mention_suggestions > 0 and ag_point_in(self._mention_popup_rect, mx, my) then
      if button == "left" then
        for _, r in ipairs(self._mention_item_rects or {}) do
          if ag_point_in(r, mx, my) then
            local choice = r.item
            if type(choice) == "table" and choice.type == "dir" then
              self:state().input = (self:state().input or ""):gsub("@[^%s]*$", "@" .. choice.full_path)
              self:_update_mentions()
            else
              local path = type(choice) == "table" and choice.full_path or choice
              self:state().input = (self:state().input or ""):gsub("@[^%s]*$", "@" .. path .. " ")
              self:state().mention_suggestions = nil
            end
            self:state().cursor = #(self:state().input or "")
            self:state().select_anchor = nil
            core.redraw = true
            return true
          end
        end
      end
      return true
    end

    -- 5. Model picker overlay (drawn last on top of chat & composer)
    if self.show_model_picker then
      if ag_point_in(self._mpicker_popup_rect, mx, my) then
        if button == "left" then
          for _, pr in ipairs(self._mpicker_prov_rects or {}) do
            if ag_point_in(pr, mx, my) then
              self._mpicker_filter_prov = pr.id
              self.model_scroll_y = 0
              self.model_target_scroll_y = 0
              -- Switch into cloud_api seamlessly when picking a provider from Gemini mode too
              local cur_t = config.ai_sidebar.active_tool or "cloud_api"
              if cur_t == "gemini" then
                config.ai_sidebar.active_tool = "cloud_api"
              end
              if pr.id ~= "all" and (config.ai_sidebar.active_tool or "cloud_api") == "cloud_api" then
                local tc = self:_tool_cfg("cloud_api")
                tc.active_provider = pr.id
              end
              self:_sync_model_list()
              core.redraw = true
              return true
            end
          end
          if self._mpicker_rects then
            for _, r in ipairs(self._mpicker_rects) do
              if ag_point_in(r, mx, my) then
                local m = r.model or (self.model_list and self.model_list[r.idx])
                if m and not m.limited then
                  local cur_t = config.ai_sidebar.active_tool or "cloud_api"
                  if cur_t == "gemini" and m.name:find("/", 1, true) then
                    config.ai_sidebar.active_tool = "cloud_api"
                  end
                  self:_set_active_model(m.name)
                  if (config.ai_sidebar.active_tool or "cloud_api") == "cloud_api" then
                    local prov = m.name:match("^([^/]+)/")
                    if prov then
                      local tc = self:_tool_cfg("cloud_api")
                      tc.active_provider = prov
                      self._mpicker_filter_prov = prov
                      self:_sync_model_list()
                    end
                  end
                  self.show_model_picker = false
                  self:state().has_session = false  -- reset session so next prompt doesn't inherit old model's -c
                  core.log("AI Sidebar: switched to model '" .. m.name .. "'")
                end
                core.redraw = true
                return true
              end
            end
          end
        end
        return true
      end
      self.show_model_picker = false
      core.redraw = true
      return true
    end


  -- Right-click: Linux shell style instant paste into input box
  if button == "right" then
    if self._input_rect then
      local r = self._input_rect
      local inside_input = (mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h)
      local in_bottom_area = (mx >= self.position.x and mx <= self.position.x + self.size.x and my >= r.y - 12 * SCALE)

      if inside_input or in_bottom_area then
        if inside_input then
          local raw_input = self:state().input or ""
          local visual_lines = self._visual_lines or wrap_input_lines(raw_input, style.font, r.w - 16 * SCALE)
          local lh = r.lh or (style.font:get_height() + 3 * SCALE)
          local scroll_offset = self._input_scroll_offset or 0
          local line_idx = math.floor((my - (r.y + 8 * SCALE) + scroll_offset) / lh) + 1
          line_idx = math.max(1, math.min(#visual_lines, line_idx))

          local target_line_info = visual_lines[line_idx]
          local target_line_str = target_line_info and target_line_info.text or ""
          local click_x = mx - (r.x + 8 * SCALE)
          local best_col = 0
          local min_dist = math.abs(click_x)
          local i = 0
          while i < #target_line_str do
            local next_i = utf8_next(target_line_str, i)
            local char_w = style.font:get_width(target_line_str:sub(1, next_i))
            local dist = math.abs(char_w - click_x)
            if dist < min_dist then
              min_dist = dist
              best_col = next_i
            end
            i = next_i
          end
          self:state().cursor = get_cursor_byte_from_visual(visual_lines, line_idx, best_col)
          self:state().select_anchor = nil
        end

        local clip = system.get_clipboard()
        if clip and #clip > 0 then
          self:on_paste(clip)
        end
        core.redraw = true
        return true
      end
    end
    return false
  end

  if button ~= "left" then return false end

  -- Header / Chrome controls (hit-tested directly by rect)
  if ag_point_in(self._header_undo_rect, mx, my) then
    if self._header_undo_rect.active_cp then
      command.perform("ai-undo:undo-last")
    else
      command.perform("ai-undo:review-changes")
    end
    core.redraw = true
    return true
  end

  if ag_point_in(self._guardrail_badge_rect, mx, my) then
    if core.guardrails and core.guardrails.circuit_tripped then
      core.guardrails.reset_circuit_breaker()
    else
      command.perform("guardrails:toggle-plugin-dev-mode")
    end
    core.redraw = true
    return true
  end

  for _, r in ipairs(self._cloud_ctrl_rects or {}) do
    if ag_point_in(r, mx, my) then
      if r.id == "tools" then
        self.enable_tools = not self.enable_tools
        core.redraw = true
      elseif r.id == "skill" then
        self.show_skills_modal = true
        core.set_active_view(self)
        self:fetch_marketplace()
        core.redraw = true
      elseif r.id == "team" then
        self:_launch_team_builder()
      end
      return true
    end
  end

  if ag_point_in(self._hist_toggle_rect, mx, my) then
    self.show_history_tree = not self.show_history_tree
    if self.show_history_tree then self:fetch_history() end
    core.redraw = true
    return true
  end

  if self.add_btn_rect then
    local r = self.add_btn_rect
    if mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h then
      self:_add_chat()
      core.redraw = true
      return true
    end
  end

  -- Stall / Cold-Start Loader Banner buttons
  if self._stall_btns then
    for sid, r in pairs(self._stall_btns) do
      if ag_point_in(r, mx, my) then
        self:_handle_stall_action(sid)
        return true
      end
    end
  end

  -- On-demand /plan checklist strip buttons
  if self._plan_btns and self:state().plan then
    for pid, r in pairs(self._plan_btns) do
      if ag_point_in(r, mx, my) then
        local tab = self:state()
        if pid == "toggle" then
          tab.plan.collapsed = not tab.plan.collapsed
        elseif pid == "clear" then
          tab.plan = nil
          tab._is_plan_turn = false
        elseif pid == "pause" then
          tab.plan.phase = "paused"
          core.log("AI Sidebar: Plan paused.")
        elseif pid == "skip" then
          self:_skip_plan_step(tab)
        elseif pid == "run" then
          tab.plan.phase = "running"
          self:_run_next_plan_step(tab)
        end
        core.redraw = true
        return true
      end
    end
  end

  -- Message Queue buttons (Run Instantly / Remove) — hit-test bounds directly
  if self._queue_run_rects then
    for _, r in ipairs(self._queue_run_rects) do
      if ag_point_in(r, mx, my) then
        self:_run_queued_now(self:state(), r.idx)
        return true
      end
    end
  end
  if self._queue_del_rects then
    for _, r in ipairs(self._queue_del_rects) do
      if ag_point_in(r, mx, my) then
        self:_remove_queued_message(self:state(), r.idx)
        return true
      end
    end
  end

  -- Attachment chip delete / preview clicks
  if self._attach_chip_del_rects then
    for _, r in ipairs(self._attach_chip_del_rects) do
      if ag_point_in(r, mx, my) then
        local att = self:state().attached_items
        if att and att[r.idx] then
          table.remove(att, r.idx)
          self.hover_attach_chip_del_idx = nil
          self.hover_attach_chip_idx = nil
          core.redraw = true
        end
        return true
      end
    end
  end
  if self._attach_chip_rects then
    for _, r in ipairs(self._attach_chip_rects) do
      if ag_point_in(r, mx, my) then
        local it = r.item
        if it and it.kind == "file" and it.path then
          core.try(function() core.root_view:open_doc(core.open_doc(it.path)) end)
        elseif it and it.path then
          core.log("[Aether] Folder path: %s", it.path)
        end
        return true
      end
    end
  end

  -- Check if clicked inside input
  if ag_point_in(self._input_rect, mx, my) then
    local r = self._input_rect
    local raw_input = self:state().input or ""
    local visual_lines = self._visual_lines or wrap_input_lines(raw_input, style.font, r.w - 16 * SCALE)
    local lh = r.lh or (style.font:get_height() + 3 * SCALE)
    local scroll_offset = self._input_scroll_offset or 0
    local line_idx = math.floor((my - (r.y + 8 * SCALE) + scroll_offset) / lh) + 1
    line_idx = math.max(1, math.min(#visual_lines, line_idx))

    local target_line_info = visual_lines[line_idx]
    local target_line_str = target_line_info and target_line_info.text or ""
    local click_x = mx - (r.x + 8 * SCALE)
    local best_col = 0
    local min_dist = math.abs(click_x)
    local i = 0
    while i < #target_line_str do
      local next_i = utf8_next(target_line_str, i)
      local char_w = style.font:get_width(target_line_str:sub(1, next_i))
      local dist = math.abs(char_w - click_x)
      if dist < min_dist then
        min_dist = dist
        best_col = next_i
      end
      i = next_i
    end
    local clicked_byte = get_cursor_byte_from_visual(visual_lines, line_idx, best_col)

    if clicks == 2 then
      -- Double click: select word
      local w_from, w_to = find_word_boundaries(raw_input, clicked_byte)
      self:state().select_anchor = w_from
      self:state().cursor = w_to
      self._dragging_input = false
    elseif clicks == 3 then
      -- Triple click: select all
      self:state().select_anchor = 0
      self:state().cursor = #raw_input
      self._dragging_input = false
    else
      -- Single click
      self:state().cursor = clicked_byte
      self:state().select_anchor = clicked_byte
      self._dragging_input = true
    end

    core.redraw = true
    return true
  end
  if ag_point_in(self.close_btn_rect, mx, my) then
    local closing_tab = self:state()
    if closing_tab and closing_tab.process then pcall(function() graceful_kill(closing_tab.process) end) end
    if closing_tab and closing_tab.tmpfile then pcall(os.remove, closing_tab.tmpfile) end
    if self.interview_active and self.interview_tab == closing_tab then
      if self._interview_room and self._interview_room.on_ended then
        local iv_el = system.get_time() - (self.interview_start_time or system.get_time())
        pcall(function() self._interview_room:on_ended(iv_el, self.interview_questions_asked or 0) end)
      end
      self:_cleanup_interview_state()
    end
    table.remove(self.chats, self.active_idx)
    if self.active_idx > #self.chats then self.active_idx = #self.chats end
    core.redraw = true
    return true
  end
  for _, r in ipairs(self.tab_stop_rects or {}) do
    if ag_point_in(r, mx, my) then
      local c = self.chats[r.idx]
      if c and c.process then
        self:_stop_tab(c, "\n\n[Stopped by user]")
        core.redraw = true
        return true
      end
    end
  end

  for _, r in ipairs(self.tab_rects or {}) do
    if ag_point_in(r, mx, my) then
      self.active_idx = r.idx

      -- Restore the tool method used by this specific tab
      if self:state().tool_id then
        config.ai_sidebar.active_tool = self:state().tool_id
        self:_sync_model_list()
      end

      core.redraw = true
      return true
    end
  end

  -- Tool picker row selection
  if self._tool_picker_rects then
    for _, r in ipairs(self._tool_picker_rects) do
      if ag_point_in(r, mx, my) then
        if r.is_add then
          -- "+" custom tool: prompt for binary path
          core.command_view:enter("Enter custom tool binary path (e.g. C:\\path\\to\\tool.exe)", {
            submit = function(text)
              text = text:match("^%s*(.-)%s*$")
              if text and #text > 0 then
                local name = text:match("[/\\]([^/\\]+)$") or text
                local id   = "custom_" .. name:gsub("%W", "_")
                local entry = { id=id, name=name, short=name:sub(1,3):upper(), bin=text }
                config.ai_sidebar.detected[id] = { bin = text }
                table.insert(config.ai_sidebar.detected_list, entry)
                table.insert(config.ai_sidebar.custom_tools or {}, entry)
                config.ai_sidebar.active_tool = id

                -- Force model list for custom tool
                self.tool_model_lists[id] = { { name = "Default", limited = false } }
                self.model_list = self.tool_model_lists[id]
                core.redraw = true
              end
            end
          })
        else
          -- Switch to selected tool
          local det = config.ai_sidebar.detected_list
          local selected = det[r.idx]
          if selected then
            config.ai_sidebar.active_tool = selected.id
            self:state().tool_id = selected.id

            -- Sync model list from cache (or trigger fetch)
            local id = selected.id
            if self.tool_model_lists[id] and #self.tool_model_lists[id] > 0 then
              self.model_list = self.tool_model_lists[id]
            else
              self.model_list = {}
              self:fetch_models(false)
            end
            core.log("AI Sidebar: switched to " .. selected.name)
          end
        end
        core.redraw = true
        return true
      end
    end
  end

  -- Composer / footer controls
  if ag_point_in(self._model_rect, mx, my) then
    self.show_model_picker = not self.show_model_picker
    if self.show_model_picker and #self.model_list == 0 then
      self:fetch_models()
    end
    core.redraw = true
    return true
  end

  if ag_point_in(self._ed_auto_rect, mx, my) then
    config.ai_sidebar.no_editor_auto = not config.ai_sidebar.no_editor_auto
    if config.ai_sidebar.no_editor_auto then
      core.log("AI Sidebar: Editor Agentic Automation STOPPED (tools & MCP remain active).")
    else
      core.log("AI Sidebar: Editor Agentic Automation ENABLED.")
    end
    core.redraw = true
    return true
  end

  if ag_point_in(self._auto_rect, mx, my) then
    config.ai_sidebar.autopilot = not config.ai_sidebar.autopilot
    core.redraw = true
    return true
  end

  if ag_point_in(self._ro_rect, mx, my) then
    config.ai_sidebar.read_only = not config.ai_sidebar.read_only
    core.redraw = true
    return true
  end

  if ag_point_in(self._voice_rect, mx, my) then
    self:toggle_voice()
    core.redraw = true
    return true
  end

  if ag_point_in(self._tts_rect, mx, my) then
    self:toggle_voice_tts()
    core.redraw = true
    return true
  end

  -- Attachment button
  if ag_point_in(self._attach_rect, mx, my) then
    self:open_attach_picker()
    return true
  end

  -- Send/Stop button
  if ag_point_in(self._send_rect, mx, my) then
    if self:state().process or self:state().status == "running" then
      self:_stop_tab(self:state(), "\n\n[Stopped by user]")
    else
      local q = self:state().input:match("^%s*(.-)%s*$")
      local has_att = self:state().attached_items and #self:state().attached_items > 0
      if q and #q > 0 then
        self:submit(q)
      elseif has_att then
        self:submit("Analyze the attached files/folders.")
      end
      self:state().input = ""
      self:state().cursor = 0
      self:state().select_anchor = nil
    end
    core.redraw = true
    return true
  end

  -- Quick action pill
  if self._quick_action_rects then
    for _, r in ipairs(self._quick_action_rects) do
      if ag_point_in(r, mx, my) then
        local act = config.antigravity.actions[r.idx]
        if act then self:submit(act.prompt) end
        return true
      end
    end
  end

  -- Dynamic skill form controls
  if self._form_rects then
    for _, r in ipairs(self._form_rects) do
      if ag_point_in(r, mx, my) then
        if r.type == "toggle" then
          self.skill_state[r.id] = not self.skill_state[r.id]
          core.redraw = true
          return true
        elseif r.type == "file" then
          core.command_view:enter("File Path for " .. r.id, {
            submit = function(path)
              self.skill_state[r.id] = path
              core.redraw = true
            end
          })
          return true
        elseif r.type == "text" then
          core.command_view:enter("Value for " .. r.id, {
            submit = function(text)
              self.skill_state[r.id] = text
              core.redraw = true
            end
          })
          return true
        end
      end
    end
  end

  -- Scrolled chat body items (gated inside _chat_clip_rect)
  local in_chat = (not self._chat_clip_rect) or ag_point_in(self._chat_clip_rect, mx, my)
  if in_chat then
    if self._gen_img_rects then
      for _, r in ipairs(self._gen_img_rects) do
        if ag_point_in(r, mx, my) then
          if r.card and not r.card._busy then
            if r.action == "open" and r.card.saved_path then
              core.root_view:open_doc(core.open_doc(r.card.saved_path))
            elseif r.action == "retry" then
              self:_run_image_gen_action(self:state(), r.sess, r.card, "generate")
            else
              self:_run_image_gen_action(self:state(), r.sess, r.card, r.action)
            end
          end
          return true
        end
      end
    end

    if self._hitl_rects and self:state().status == "running" then
      for _, r in ipairs(self._hitl_rects) do
        if ag_point_in(r, mx, my) then
          if self:state().process then
            pcall(function() self:state().process:write(r.val .. "\r\n") end)
            self:_add_session("user", r.val)
            self:state().scroll_to_bottom = true
            core.redraw = true
          end
          return true
        end
      end
    end

    -- Starter card clicks in empty state
    if self._starter_card_rects then
      for _, r in ipairs(self._starter_card_rects) do
        if ag_point_in(r, mx, my) then
          self:submit(r.prompt)
          return true
        end
      end
    end

    -- Per-turn Isolated Git Branch Diff / Merge / Discard clicks
    if self._branch_turn_rects then
      for _, r in ipairs(self._branch_turn_rects) do
        if ag_point_in(r, mx, my) and core.ai_branch and r.wt and r.wt.worktree_id then
          local ws = core.project_dir or "."
          if r.kind == "diff" then
            core.ai_branch.open_diff_modal(r.wt, ws)
          elseif r.kind == "merge" then
            core.ai_branch.merge(r.wt.worktree_id, ws, function(res)
              if res then r.wt.status = "merged"; core.redraw = true end
            end)
          elseif r.kind == "discard" then
            core.ai_branch.discard(r.wt.worktree_id, ws, function(res)
              if res then r.wt.status = "discarded"; core.redraw = true end
            end)
          end
          return true
        end
      end
    end

    -- Per-turn AI Undo / Redo / Diff clicks
    if self._undo_turn_rects then
      for _, r in ipairs(self._undo_turn_rects) do
        if ag_point_in(r, mx, my) and core.ai_undo and r.cp and r.cp.checkpoint_id then
          if r.kind == "review" then
            core.ai_undo.open_review_modal(r.cp.checkpoint_id)
          elseif r.kind == "undo" then
            core.ai_undo.undo_checkpoint(r.cp.checkpoint_id, nil, function(res)
              if res and res.ok then r.cp.undone = (res.cp_undone == true); core.redraw = true end
            end)
          elseif r.kind == "redo" then
            core.ai_undo.redo_checkpoint(r.cp.checkpoint_id, nil, function(res)
              if res and res.ok then r.cp.undone = (res.cp_undone == true); core.redraw = true end
            end)
          end
          return true
        end
      end
    end

    -- Run / Apply button clicks on code blocks
    if self._insert_rects then
      for _, r in ipairs(self._insert_rects) do
        if ag_point_in(r, mx, my) then
          local ok_act = false
          if r.kind == "run" or (r.kind ~= "apply" and self:_is_shell_code_block(r.lang, r.text)) then
            ok_act = self:_execute_code_in_terminal(r.text)
          else
            ok_act = self:_apply_code_fix_to_file(r.text, r.lang, r.sess_text, r.blk_idx)
          end
          if ok_act then
            self.copy_flash_idx = r.idx
            core.add_thread(function()
              coroutine.yield(1.5)
              if self.copy_flash_idx == r.idx then self.copy_flash_idx = nil; core.redraw = true end
            end)
          end
          core.redraw = true
          return true
        end
      end
    end

    -- Copy button click
    if self._copy_rects then
      for _, r in ipairs(self._copy_rects) do
        if ag_point_in(r, mx, my) then
          system.set_clipboard(r.text)
          self.copy_flash_idx = r.idx
          core.add_thread(function()
            coroutine.yield(1)
            if self.copy_flash_idx == r.idx then self.copy_flash_idx = nil; core.redraw = true end
          end)
          core.redraw = true
          return true
        end
      end
    end

    -- Markdown link click
    if self._link_rects then
      for _, r in ipairs(self._link_rects) do
        if ag_point_in(r, mx, my) then
          local url = r.url
          if url:match("^file:///(.+)") then
            local path = url:match("^file:///(.+)")
            path = path:gsub("/", PATHSEP)
            local info = system.get_file_info(path)
            if info then
              core.root_view:open_doc(core.open_doc(path))
              return true
            end
          elseif url:match("^https?://") then
            if system.open_url then
              system.open_url(url)
            elseif PLATFORM == "Windows" then
              system.exec("start \"\" \"" .. url .. "\"")
            end
            return true
          end
        end
      end
    end
  end

  return false
end

function AGView:on_mouse_released(button, mx, my)
  AGView.super.on_mouse_released(self, button, mx, my)
  self._preview_sb_dragging = false

  if self.show_history_tree or self.show_api_view or self.show_usage_view or self.show_skills_modal or self.show_team_modal then
    return true
  end

  if button == "left" then
    self._dragging_input = false
    if self:state().select_anchor == self:state().cursor then
      self:state().select_anchor = nil
    end
    core.redraw = true
    return true
  end
  return false
end

function AGView:on_mouse_wheel(dy)
  if not self.visible or not self.size or self.size.x <= 1 then return false end
  if self.show_skills_modal then
    if self.active_tool_config then
      return true
    elseif self.active_skill_preview then
      if not dy or dy == 0 then return true end
      local cur_t = self.preview_target_scroll_y or self.preview_scroll_y or 0
      self.preview_target_scroll_y = math.max(0, math.min(self.preview_max_scroll or 0, cur_t - dy * 60 * SCALE))
    else
      local cur_t = self.market_target_scroll_y or self.market_scroll_y or 0
      self.market_target_scroll_y = math.max(0, math.min(self.market_max_scroll or 0, cur_t - dy * 45 * SCALE))
    end
  elseif self.show_api_view then
    local item_h = style.font:get_height() + 10 * SCALE
    local cur_t = self.api_target_scroll_y or self.api_scroll_y or 0
    self.api_target_scroll_y = math.max(0, math.min(self.api_max_scroll or 0, cur_t - dy * item_h * 2))
  elseif self.show_team_modal then
    local row_h = (style.code_font or style.font):get_height() + 5 * SCALE
    self.team_model_scroll = math.max(0, math.min(self.team_model_max_scroll or 0, (self.team_model_scroll or 0) - dy * row_h * 2))
  elseif self.show_usage_view then
    local item_h = style.code_font:get_height()
    local cur_t = self.usage_target_scroll_y or self.usage_scroll_y or 0
    self.usage_target_scroll_y = math.max(0, math.min(self.usage_max_scroll or 0, cur_t - dy * item_h * 3))
  elseif self.show_history_tree then
    local item_h = 36 * SCALE
    local cur_t = self.history_target_scroll_y or self.history_scroll_y or 0
    self.history_target_scroll_y = math.max(0, math.min(self.history_max_scroll or 0, cur_t - dy * item_h))
  elseif self.show_interview_modal then
    -- No scrolling for fixed layout modal
  elseif self.show_model_picker then
    local mf = style.font
    local item_h = mf:get_height() + 4 * SCALE
    local cur_t = self.model_target_scroll_y or self.model_scroll_y or 0
    self.model_target_scroll_y = math.max(0, math.min(self.model_max_scroll or 0, cur_t - dy * item_h))
  else
    local st = self:state()
    local cur_t = st.target_scroll_y or st.scroll_y or 0
    st.target_scroll_y = math.max(0, math.min(st.max_scroll or 0, cur_t - dy * (style.font:get_height() + 2 * SCALE) * 3))
  end
  core.redraw = true
  return true
end

function AGView:_prompt_for_api_key(provider)
  if provider == "all" then
    local providers = { "nvidia", "groq", "gemini", "amd", "openai", "anthropic", "ollama", "omniroute", "cloudflare" }
    core.command_view:enter("Choose Provider (select from dropdown)", {
      submit = function(text, item)
        local sel = (type(item) == "table" and item.text) or (type(item) == "string" and item) or text
        sel = (sel or ""):match("^%s*(.-)%s*$"):lower()
        for _, p in ipairs(providers) do
          if sel == p then
            self:_prompt_for_api_key(sel)
            return
          end
        end
        core.log("Invalid provider: " .. tostring(sel))
      end,
      suggest = function(text)
        return common.fuzzy_match(providers, text)
      end
    })
    return
  end

  local prompt_label = "Enter API Key for " .. provider
  if provider == "ollama" then
    prompt_label = "Enter URL or URL|Key (e.g. https://api:11434)"
  elseif provider == "cloudflare" then
    prompt_label = "Enter AccountID|APIToken for Cloudflare Workers AI STT"
  end
  core.command_view:enter(prompt_label, {
    submit = function(text)
      text = text:match("^%s*(.-)%s*$")
      if text and #text > 0 then
        -- Run python script to save key
        local bridge = USERDIR .. PATHSEP .. "scripts/ai_api_bridge.py"
        local p, perr = process.start({ resolve_python_bin(), bridge, "--provider", provider, "--set-key", text }, {
          stdout = process.REDIRECT_PIPE,
          stderr = process.REDIRECT_PIPE,
        })
        if not p then
          core.error("[API Key] Failed to launch key saver: %s", tostring(perr or "unknown error"))
          return
        end
        core.add_thread(function()
          local err_buf = ""
          while p:running() do
            local ech = p:read_stderr(4096)
            if ech and #ech > 0 then err_buf = (err_buf .. ech):sub(-1024) end
            coroutine.yield(0.1)
          end
          while true do
            local ech = p:read_stderr(4096)
            if not ech or #ech == 0 then break end
            err_buf = (err_buf .. ech):sub(-1024)
          end
          local rc = 0
          pcall(function() rc = p:returncode() or 0 end)
          if rc ~= 0 then
            local emsg = err_buf:gsub("[\r\n]+", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
            core.error("[API Key] Failed to save key for %s (code %s)%s", tostring(provider), tostring(rc), #emsg > 0 and (": " .. emsg) or "")
            if self.show_api_view then self:submit("/api") end
            return
          end
            if provider and provider:match("^MCP::") then
              local srv_name = provider:match("^MCP::([^:]+)")
              self:reload_tools_and_skills(true)
              if srv_name then
                self:test_tool_health(srv_name, function(res)
                  if res and res.status == "connected" then
                    self.enable_tools = true
                    core.log("[Aether] MCP Server '" .. srv_name .. "' ready (" .. tostring(res.tool_count or 0) .. " tools, no restart needed).")
                  end
                end)
              end
              if self.show_api_view then self:submit("/api") end
              return
            end
            if provider == "elevenlabs" then
              core.log("[Voice TTS] ElevenLabs API key saved! Ready for Voice Mode playback.")
              if self.show_api_view then self:submit("/api") end
              return
            end
            if provider == "cloudflare" then
              if self.voice_proc then
                pcall(function() self.voice_proc:write("QUIT\n") end)
                pcall(function() self.voice_proc:kill() end)
                self.voice_proc = nil
              end
              core.log("[Voice STT] Cloudflare Workers AI credentials saved! Using Whisper large-v3-turbo (~3.5 hrs/day free, Groq fallback).")
              if self.show_api_view then self:submit("/api") end
              return
            end
            if (provider == "groq" or provider == "gemini") and self.voice_proc then
              pcall(function() self.voice_proc:write("QUIT\n") end)
              pcall(function() self.voice_proc:kill() end)
              self.voice_proc = nil
            end
            self:fetch_models(true)
            local defaults = {
              groq      = "groq/qwen/qwen3.8-27b",
              gemini    = "gemini/gemini-2.5-flash",
              nvidia    = "nvidia/nvidia/nemotron-3.5-lightning-30b-a3b",
              amd       = "amd/DeepSeek-V4.1-Flash",
              openai    = "openai/gpt-4o",
              anthropic = "anthropic/claude-3-7-sonnet-20250219",
              ollama    = "ollama/mistral-large-3:675b",
              omniroute = "omniroute/default",
            }
            local chosen_model = defaults[provider] or (provider .. "/default")
            config.ai_sidebar.active_tool = "cloud_api"
            local tc = self:_tool_cfg("cloud_api")
            tc.active_provider = provider
            tc.selected_model = chosen_model
            config.antigravity.selected_model = chosen_model
            self:_sync_model_list()
            self:state().has_session = false
            core.log("AI Sidebar: Key saved and switched to " .. provider:upper() .. " (" .. chosen_model .. ")")
            if self.show_api_view then
              self:submit("/api")
            end
          end)
      end
    end
  })
end

function AGView:open_attach_picker()
  local items = {}
  local seen = {}
  local function add_candidate(label, path)
    if not path or path == "" then return end
    local key = path:lower()
    if seen[key] then return end
    seen[key] = true
    table.insert(items, { text = label, path = path })
  end

  local av = core.active_view
  if av and av.doc then
    local ap = av.doc.abs_filename or av.doc.filename
    if ap and system.get_file_info(normalize_clean_path(ap)) then
      local disp, abs_p = normalize_display_path(ap)
      add_candidate("[Active File] " .. disp, abs_p)
    end
  end

  local function collect_dir(dir, prefix, depth, limit)
    if #items >= limit or depth > 2 then return end
    local entries = system.list_dir(dir)
    if not entries then return end
    table.sort(entries)
    -- Prioritize images first so screenshots/diagrams surface immediately
    for _, pass in ipairs({ "images", "other" }) do
      for _, f in ipairs(entries) do
        if #items >= limit then break end
        if not f:match("^%.") and f ~= "node_modules" and f ~= "__pycache__" and f ~= "target" and f ~= "dist" then
          local full = dir .. PATHSEP .. f
          local info = system.get_file_info(full)
          if info then
            if info.type == "file" then
              local is_img = is_image_file_path(full)
              if (pass == "images" and is_img) or (pass == "other" and not is_img) then
                add_candidate((is_img and "[Image] " or "") .. prefix .. f, full)
              end
            elseif info.type == "dir" and pass == "other" and depth < 2 then
              collect_dir(full, prefix .. f .. "/", depth + 1, limit)
            end
          end
        end
      end
    end
  end

  if core.project_dir then
    collect_dir(core.project_dir, "", 1, 140)
  end

  core.command_view:enter("Attach Image or File (select or paste path)", {
    submit = function(text, item)
      local chosen = (item and item.path) or text
      chosen = chosen and chosen:match('^%s*"?(.-)"?%s*$') or ""
      if chosen ~= "" then
        if not self:attach_path(chosen, "picker") and core.project_dir then
          self:attach_path(core.project_dir .. PATHSEP .. chosen, "picker")
        end
      end
    end,
    suggest = function(text)
      return common.fuzzy_match(items, text)
    end,
  })
end

function AGView:open_artifacts_popup()
    local cid = self:state().cid
    if not cid then
      core.log("No active conversation to find artifacts.")
      return
    end
    
    local base_dir = (os.getenv("USERPROFILE") or os.getenv("HOME"))
    local artifacts_path = base_dir .. PATHSEP .. ".gemini/antigravity-cli/brain/" .. cid
    
    local items = {}
    local seen = {}
    
    local function scan_dir(dir, prefix)
      local files = system.list_dir(dir)
      if not files then return end
      for _, f in ipairs(files) do
        if not f:match("^%.") then
          local path = dir .. PATHSEP .. f
          local info = system.get_file_info(path)
          if info then
            if info.type == "file" then
              if not seen[path] then
                table.insert(items, { text = prefix .. f, path = path })
                seen[path] = true
              end
            elseif info.type == "dir" and f == "scratch" then
              scan_dir(path, prefix .. f .. PATHSEP)
            end
          end
        end
      end
    end
    
    scan_dir(artifacts_path, "")
    
    if core.project_dir then
      local ws_files = system.list_dir(core.project_dir)
      if ws_files then
        for _, f in ipairs(ws_files) do
          if not f:match("^%.") then
            local ext = f:match("%.([^%.]+)$")
            ext = ext and ext:lower() or ""
            if ext == "docx" or ext == "pdf" or ext == "pptx" or ext == "xlsx" or ext == "csv" then
              local path = core.project_dir .. PATHSEP .. f
              if not seen[path] then
                table.insert(items, { text = "[Workspace] " .. f, path = path })
                seen[path] = true
              end
            end
          end
        end
      end
    end
    
    if #items == 0 then
      core.log("No artifact files found.")
      return
    end
    
    core.command_view:enter("Open Artifact", {
      submit = function(text, item)
        if item and item.path then
          local ext = item.path:match("%.([^%.]+)$")
          ext = ext and ext:lower() or ""
          if ext == "docx" or ext == "pdf" or ext == "png" or ext == "jpg" or ext == "xlsx" or ext == "pptx" then
            if PLATFORM == "Windows" then
              system.exec("start \"\" \"" .. item.path .. "\"")
            elseif PLATFORM == "Mac OS X" then
              system.exec("open \"" .. item.path .. "\"")
            else
              system.exec("xdg-open \"" .. item.path .. "\"")
            end
          else
            core.root_view:open_doc(core.open_doc(item.path))
          end
        end
      end,
      suggest = function(text)
        return common.fuzzy_match(items, text)
      end
    })
  end


-- ── Commands ──────────────────────────────────────────────────────────────────
command.add(nil, {
  -- Modern Aether aliases (alongside antigravity:* for 100% backward compatibility)
  ["aether:toggle"] = function() command.perform "antigravity:toggle" end,
  ["aether:focus"] = function() command.perform "antigravity:focus" end,
  ["aether:explain"] = function() command.perform "antigravity:explain" end,
  ["aether:refactor"] = function() command.perform "antigravity:refactor" end,
  ["aether:fix"] = function() command.perform "antigravity:fix" end,
  ["aether:tests"] = function() command.perform "antigravity:tests" end,
  ["aether:docs"] = function() command.perform "antigravity:docs" end,
  ["aether:submit"] = function(prompt) command.perform("antigravity:submit", prompt) end,
  ["aether:ask"] = function() command.perform "antigravity:ask" end,
  ["aether:auth"] = function() command.perform "antigravity:auth" end,
  ["aether:terminal"] = function() command.perform "antigravity:auth" end,
  ["antigravity:open-terminal"] = function() command.perform "antigravity:auth" end,
  ["aether:toggle-voice-typing"] = function()
    if not instance then
      command.perform "antigravity:toggle"
    end
    if instance then
      instance:toggle_voice()
    end
  end,
  ["antigravity:toggle-voice-typing"] = function()
    command.perform "aether:toggle-voice-typing"
  end,

  ["antigravity:toggle-voice-tts"] = function()
    if not instance then command.perform "antigravity:toggle" end
    if instance then instance:toggle_voice_tts() end
  end,
  ["aether:open-interview-room"] = function()
    if not instance then command.perform "antigravity:toggle" end
    if instance and ag_interview_room and ag_interview_room.open then
      ag_interview_room.open(instance)
    end
  end,
  ["antigravity:open-interview-room"] = function()
    command.perform "aether:open-interview-room"
  end,
  ["antigravity:toggle-voice-auto-submit"] = function()
    local cur = (config.ai_sidebar.voice_auto_submit ~= false)
    config.ai_sidebar.voice_auto_submit = not cur
    core.log("[Voice] Auto-submit %s.", config.ai_sidebar.voice_auto_submit and "enabled" or "disabled (review before sending)")
    if instance and instance.voice_proc and instance.voice_proc:running() then
      pcall(function()
        instance.voice_proc:write(config.ai_sidebar.voice_auto_submit and "AUTO_SUBMIT_ON\n" or "AUTO_SUBMIT_OFF\n")
      end)
    end
  end,
  ["antigravity:stop-voice-tts"] = function()
    if instance then instance:stop_tts() end
  end,
  ["antigravity:set-cloudflare-key"] = function()
    if not instance then command.perform "antigravity:toggle" end
    if instance then instance:_prompt_for_api_key("cloudflare") end
  end,
  ["antigravity:select-elevenlabs-voice"] = function()
    if not instance then command.perform "antigravity:toggle" end
    if instance then instance:select_elevenlabs_voice() end
  end,
  ["antigravity:set-voice-speed"] = function()
    local speeds = {
      { text = "0.85x — Calm & Measured",  val = 0.85 },
      { text = "0.95x — Slightly Slower",  val = 0.95 },
      { text = "1.00x — Natural Default",  val = 1.00 },
      { text = "1.10x — Crisp & Brisk",    val = 1.10 },
      { text = "1.20x — Fast",             val = 1.20 },
    }
    core.command_view:enter("Voice Speed (0.7 - 1.2)", {
      submit = function(text, item)
        local v = item and item.val or tonumber(text)
        if v then
          v = math.max(0.7, math.min(1.2, v))
          config.ai_sidebar.elevenlabs_speed = v
          core.log("[Voice TTS] Speed set to %.2fx", v)
        end
      end,
      suggest = function(text)
        local q = (text or ""):lower()
        local out = {}
        for _, s in ipairs(speeds) do
          if q == "" or s.text:lower():find(q, 1, true) then out[#out + 1] = s end
        end
        return out
      end,
    })
  end,
  ["antigravity:toggle"] = function()
    if not instance then
      instance = AGView()
      rawset(_G, "_ag_instance", instance) -- expose for activity_bar auth display
    end
    
    local node = core.root_view.root_node:get_node_for_view(instance)
    local sidebar = rawget(_G, "get_sidebar_node") and _G.get_sidebar_node(true)
    
    -- Determine if AI is currently visible and active (so mid-close toggles reverse smoothly back open)
    local ai_is_active = node and (node.active_view == instance) and instance.visible
    
    if ai_is_active then
      -- Toggle OFF: smooth slide-out animation before closing node view
      instance.show_skills_modal = false
      instance.show_api_view = false
      instance.show_usage_view = false
      instance.show_history_tree = false
      instance.show_model_picker = false
      instance.active_skill_preview = nil
      instance.preview_scroll_y = 0
      instance.preview_target_scroll_y = nil
      instance.preview_max_scroll = 0
      instance._preview_sb_dragging = false
      instance.active_tool_config = nil
      instance._dragging_input = false
      if instance:state() then
        instance:state().mention_suggestions = nil
      end
      instance._closing_after_slide = true
      instance.visible = false
      core.redraw = true
    else
      instance._closing_after_slide = nil
      -- Toggle ON: force AI open, closing any other plugin in the sidebar
      ensure_ai_tools_detected()
      if sidebar then
        -- Sidebar exists — add AI first, then remove other views so node is never destroyed
        if not core.root_view.root_node:get_node_for_view(instance) then
          sidebar:add_view(instance)
        end
        for i = #sidebar.views, 1, -1 do
          local v = sidebar.views[i]
          if v ~= instance then
            sidebar:remove_view(core.root_view.root_node, v)
          end
        end
        sidebar:set_active_view(instance)
        instance.visible = true
        node_built = true
        core.set_active_view(instance)
      else
        -- No sidebar yet — create one by splitting with instance directly.
        -- Passing instance into split() avoids ever having an empty EmptyView placeholder.
        local primary = core.root_view:get_primary_node()
        local new_node = primary:split("right", instance, { x = true }, true)
        if new_node then
          new_node.should_show_tabs = function() return false end
          -- Patch: allow add_view on this locked node
          if not new_node._ab_patched then
            local old_av = new_node.add_view
            new_node.add_view = function(self, view)
              local l = self.locked; self.locked = nil
              old_av(self, view)
              self.locked = l
            end
            new_node._ab_patched = true
          end
          -- Register as the global sidebar so other plugins can find it
          rawset(_G, "_ag_sidebar_node", new_node)
          new_node.size.x = 0
          instance.size.x = 0
          instance.visible = true
          node_built = true
          core.set_active_view(instance)
        end
      end
    end
  end,

  ["antigravity:focus"] = function()
    command.perform "antigravity:toggle"
    if instance and instance.visible then
      core.set_active_view(instance)
    end
  end,

  ["antigravity:explain"]  = function() command.perform("antigravity:submit", config.antigravity.actions[1].prompt) end,
  ["antigravity:refactor"] = function() command.perform("antigravity:submit", config.antigravity.actions[2].prompt) end,
  ["antigravity:fix"]      = function() command.perform("antigravity:submit", config.antigravity.actions[3].prompt) end,
  ["antigravity:tests"]    = function() command.perform("antigravity:submit", config.antigravity.actions[4].prompt) end,
  ["antigravity:docs"]     = function() command.perform("antigravity:submit", config.antigravity.actions[5].prompt) end,
  ["antigravity:submit"]   = function(prompt)
    if not instance or not instance.visible then
      command.perform("antigravity:toggle")
    end
    if instance then
      instance:submit(prompt)
      core.set_active_view(instance)
    end
  end,
  ["antigravity:ask"]      = function()
    core.command_view:enter("Ask Aether", {
      submit = function(text)
        command.perform("antigravity:submit", text)
      end
    })
  end,
  ["antigravity:auth"] = function()
    local cur_tool = config.ai_sidebar and config.ai_sidebar.active_tool or "agy"
    local tdef = AI_TOOLS and AI_TOOLS.get(cur_tool)
    local tname = (tdef and tdef.name) or "Aether"
    
    local auth_cmd_str = "agy"
    local bin = tdef and tdef.bins and tdef.bins[1] or cur_tool
    
    if cur_tool == "agy" then
      auth_cmd_str = config.antigravity.cli or "agy"
    elseif cur_tool == "opencode" then
      auth_cmd_str = bin .. " auth"
    elseif cur_tool == "devin" then
      auth_cmd_str = bin .. " auth"
    elseif cur_tool == "gh_copilot" then
      auth_cmd_str = "gh auth login"
    elseif cur_tool == "claude" then
      auth_cmd_str = "claude login"
    else
      auth_cmd_str = "echo No automatic auth command configured for " .. tname .. ". Please authenticate manually via terminal."
    end

    local bridge = USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "ai_api_bridge.py"
    if PLATFORM == "Windows" then
      local banner = string.format("echo ======================================================== & echo   %s Authentication & echo ======================================================== & echo   Paste your authorization token or log in below: & echo. & %s", tname, auth_cmd_str)
      local wt_title = tname .. " CLI Authentication"
      local localappdata = os.getenv("LOCALAPPDATA") or ""
      local wt_alias = localappdata .. "\\Microsoft\\WindowsApps\\wt.exe"
      
      -- Priority 1: Launch modern Windows Terminal (wt.exe) asynchronously without freezing UI
      local wt_proc = nil
      if system.get_file_info(wt_alias) then
        wt_proc = process.start({ wt_alias, "-w", "new", "--title", wt_title, "cmd.exe", "/k", banner }, {
          stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD
        })
      else
        wt_proc = process.start({ "wt.exe", "-w", "new", "--title", wt_title, "cmd.exe", "/k", banner }, {
          stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD
        })
      end

      -- Priority 2: Fallback to Python bridge launcher or cmd.exe asynchronously
      if not wt_proc then
        local ok = pcall(function()
          process.start({ "python", bridge, "--open-cli-terminal", auth_cmd_str }, {
            stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD
          })
        end)
        if not ok then
          process.start({ "cmd.exe", "/c", "start", wt_title, "cmd.exe", "/k", banner }, {
            stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD
          })
        end
      end
    elseif PLATFORM == "Mac OS X" then
      process.start({ "osascript", "-e", 'tell app "Terminal" to do script "' .. auth_cmd_str .. '"' }, {
        stdin = process.REDIRECT_DISCARD,
      })
    else
      pcall(function() process.start({ "x-terminal-emulator", "-e", auth_cmd_str }, {
        stdin = process.REDIRECT_DISCARD,
      }) end)
    end
    core.log(tname .. ": Launched authentication window. Paste your token or log in there.")
    
    if not instance then instance = AGView() end
    instance.auth_status = "checking"
        
        -- Clear the model cache for the active tool so fetch_models actually runs again
        instance.tool_model_lists[cur_tool] = {}
        instance.model_list = {}
        instance.model_proc = nil
        instance._model_raw = ""
        
    core.add_thread(function()
      coroutine.yield(20) -- wait 20 seconds for browser auth to complete
      if instance then
        instance:fetch_models(true) -- force=true bypasses the "already loaded" guard
      end
    end)
  end,
  ["antigravity:marketplace"] = function()
    if not instance or not instance.visible then
      command.perform("antigravity:toggle")
    end
    if instance then
      instance.show_skills_modal = true
      instance.show_tools_tab = false
      instance:fetch_marketplace()
      core.redraw = true
    end
  end,
  ["antigravity:mcp_tools"] = function()
    if not instance or not instance.visible then
      command.perform("antigravity:toggle")
    end
    if instance then
      instance.show_skills_modal = true
      instance.show_tools_tab = true
      instance:fetch_marketplace()
      core.redraw = true
    end
  end,
})

-- Hook the StatusView draw function to guarantee the entire status bar text is highly contrasted
local StatusView = require "core.statusview"
local old_sv_draw = StatusView.draw
function StatusView:draw(...)
  local old_text = style.text
  local old_dim = style.dim
  local old_accent = style.accent

  local bg = style.background2 or _COLOR_CACHE_13
  
  -- If background is light, force text to very dark colors
  if lum(bg[1], bg[2], bg[3]) > 128 then
    style.text = _COLOR_CACHE_32
    style.dim = _COLOR_CACHE_2
    style.accent = _COLOR_CACHE_29
  -- If background is dark, force text to very light colors
  else
    style.text = _COLOR_CACHE_27
    style.dim = _COLOR_CACHE_6
  end

  old_sv_draw(self, ...)

  style.text = old_text
  style.dim = old_dim
  style.accent = old_accent
end

local function is_sidebar_active()
  local v = core.active_view
  if not v then return false end
  return v == instance
      or v == rawget(_G, "_ag_instance")
      or (v.is and v:is(AGView))
      or v.class_name == "AGView"
end

local function get_active_sidebar()
  local v = core.active_view
  if is_sidebar_active() then return v end
  return instance or rawget(_G, "_ag_instance")
end

-- Bind local commands that only activate when AI Sidebar is focused
command.add(
  is_sidebar_active,
  {
    ["antigravity:return"]      = function() local s = get_active_sidebar(); if s then s:on_key_pressed("return") end end,
    ["antigravity:newline"]     = function() local s = get_active_sidebar(); if s then s:on_key_pressed("shift+return") end end,
    ["antigravity:ctrl-return"] = function() local s = get_active_sidebar(); if s then s:on_key_pressed("ctrl+return") end end,
    ["antigravity:backspace"]   = function() local s = get_active_sidebar(); if s then s:on_key_pressed("backspace") end end,
    ["antigravity:scroll-up"]   = function() local s = get_active_sidebar(); if s then s:on_key_pressed("up") end end,
    ["antigravity:scroll-down"] = function() local s = get_active_sidebar(); if s then s:on_key_pressed("down") end end,
    ["antigravity:page-up"]     = function() local s = get_active_sidebar(); if s then s:on_key_pressed("pageup") end end,
    ["antigravity:page-down"]   = function() local s = get_active_sidebar(); if s then s:on_key_pressed("pagedown") end end,
    ["antigravity:escape"]      = function() local s = get_active_sidebar(); if s then s:on_key_pressed("escape") end end,
    ["antigravity:paste"]       = function()
      local s = get_active_sidebar()
      if s then
        local clip = system.get_clipboard()
        if clip and #clip > 0 then s:on_paste(clip) end
      end
    end,
    ["antigravity:undo"]        = function() local s = get_active_sidebar(); if s then s:undo() end end,
    ["antigravity:redo"]        = function() local s = get_active_sidebar(); if s then s:redo() end end,
    ["antigravity:copy"]        = function() local s = get_active_sidebar(); if s then s:on_key_pressed("ctrl+c") end end,
    ["antigravity:cut"]         = function() local s = get_active_sidebar(); if s then s:on_key_pressed("ctrl+x") end end,
    ["antigravity:select-all"]  = function() local s = get_active_sidebar(); if s then s:on_key_pressed("ctrl+a") end end,
    ["antigravity:delete"]      = function() local s = get_active_sidebar(); if s then s:on_key_pressed("delete") end end,
    ["antigravity:cursor-left"]  = function() local s = get_active_sidebar(); if s then s:on_key_pressed("left") end end,
    ["antigravity:cursor-right"] = function() local s = get_active_sidebar(); if s then s:on_key_pressed("right") end end,
    ["antigravity:cursor-home"]  = function() local s = get_active_sidebar(); if s then s:on_key_pressed("home") end end,
    ["antigravity:cursor-end"]   = function() local s = get_active_sidebar(); if s then s:on_key_pressed("end") end end,
    ["antigravity:select-left"]  = function() local s = get_active_sidebar(); if s then s:on_key_pressed("shift+left") end end,
    ["antigravity:select-right"] = function() local s = get_active_sidebar(); if s then s:on_key_pressed("shift+right") end end,
    ["antigravity:select-up"]    = function() local s = get_active_sidebar(); if s then s:on_key_pressed("shift+up") end end,
    ["antigravity:select-down"]  = function() local s = get_active_sidebar(); if s then s:on_key_pressed("shift+down") end end,
    ["antigravity:select-home"]  = function() local s = get_active_sidebar(); if s then s:on_key_pressed("shift+home") end end,
    ["antigravity:select-end"]   = function() local s = get_active_sidebar(); if s then s:on_key_pressed("shift+end") end end,
  }
)

local keymap = require "core.keymap"
keymap.add {
  ["ctrl+shift+a"] = "antigravity:toggle",
  ["alt+v"]        = "aether:toggle-voice-typing",
  ["alt+shift+v"]  = "antigravity:toggle-voice-tts",
  ["return"]       = "antigravity:return",
  ["enter"]        = "antigravity:return",
  ["shift+return"] = "antigravity:newline",
  ["shift+enter"]  = "antigravity:newline",
  
  ["ctrl+enter"]   = "antigravity:ctrl-return",
  ["backspace"]    = "antigravity:backspace",
  ["up"]           = "antigravity:scroll-up",
  ["down"]         = "antigravity:scroll-down",
  ["pageup"]       = "antigravity:page-up",
  ["pagedown"]     = "antigravity:page-down",
  ["escape"]       = "antigravity:escape",
  ["ctrl+z"]       = "antigravity:undo",
  ["cmd+z"]        = "antigravity:undo",
  ["ctrl+y"]       = "antigravity:redo",
  ["cmd+y"]        = "antigravity:redo",
  ["ctrl+shift+z"] = "antigravity:redo",
  ["cmd+shift+z"]  = "antigravity:redo",
  ["ctrl+a"]       = "antigravity:select-all",
  ["cmd+a"]        = "antigravity:select-all",
  ["ctrl+c"]       = "antigravity:copy",
  ["cmd+c"]        = "antigravity:copy",
  ["ctrl+x"]       = "antigravity:cut",
  ["cmd+x"]        = "antigravity:cut",
  
  ["cmd+v"]        = "antigravity:paste",
  ["delete"]       = "antigravity:delete",
  ["left"]         = "antigravity:cursor-left",
  ["right"]        = "antigravity:cursor-right",
  ["home"]         = "antigravity:cursor-home",
  ["end"]          = "antigravity:cursor-end",
  ["shift+left"]   = "antigravity:select-left",
  ["shift+right"]  = "antigravity:select-right",
  ["shift+up"]     = "antigravity:select-up",
  ["shift+down"]   = "antigravity:select-down",
  ["shift+home"]   = "antigravity:select-home",
  ["shift+end"]    = "antigravity:select-end",
}

local ok, contextmenu = pcall(require, "plugins.contextmenu")
if ok then
  local ContextMenu = require "core.contextmenu"
  contextmenu:register("core.docview", {
    ContextMenu.DIVIDER,
    { text = "Explain Code with AI",  command = "antigravity:explain" },
    { text = "Refactor Code with AI", command = "antigravity:refactor" },
    { text = "Fix Code with AI",      command = "antigravity:fix" },
    { text = "Generate Unit Tests",   command = "antigravity:tests" },
    { text = "Generate Documentation",command = "antigravity:docs" },
  })
end






-- -----------------------------------------------------------------------------
-- SKILLS MARKETPLACE MODAL
-- -----------------------------------------------------------------------------
  function AGView:draw_crawler_loader(bx, by, bw, bh)
    local P = get_palette()
    local t = system.get_time()
    
    local art = {
        "       .---.       ",
        "      /     \\      ",
        "     | O   O |     ",
        "  /\\_|  ._.  |_/\\  ",
        " / / |       | \\ \\ ",
        "/ /  `-------'  \\ \\",
        "     /       \\     ",
        "    /         \\    "
    }
    
    local logs = {
        "> [net] resolving raw.githubusercontent.com...",
        "> [tls] negotiating certificate exchange...",
        "> [warn] rate limit exceeded, falling back to git...",
        "> [git] executing shallow clone of remote registries...",
        "> [git] extracting tree objects...",
        "> [ast] parsing markdown ast tables...",
        "> [mem] sanitizing utf-8 mojibake...",
        "> [out] committing skills to local json cache..."
    }
    
    local l_idx = (math.floor(t * 1.5) % #logs) + 1
    
    local cx = bx + (bw / 2)
    local cy = by + (bh / 2) - 100 * SCALE
    
    for i, line in ipairs(art) do
        local color = (i % 2 == math.floor(t*2)%2) and P.fg_accent or P.fg_dim
        local lw = style.font:get_width(line)
          renderer.draw_text((style.big_font or style.font), line, cx - lw/2, cy + i * (style.big_font or style.font):get_height(), color)
    end
    
    cy = cy + #art * style.font:get_height() + 40 * SCALE
    
    local log_text = logs[l_idx]
    local sw = style.font:get_width(log_text)
    
      renderer.draw_text(style.font, log_text, cx - sw/2, cy, P.fg_dim)
    local spin = {"-", "\\", "|", "/"}
    local sp = spin[(math.floor(t * 15) % 4) + 1]
  end

  -- Helper for drawing clean framed boxes with optional borders
  local function draw_market_box(bx, by, bw, bh, bg_col, border_col)
    renderer.draw_rect(bx, by, bw, bh, bg_col)
    if border_col then
      renderer.draw_rect(bx, by, bw, 1, border_col)
      renderer.draw_rect(bx, by + bh - 1, bw, 1, border_col)
      renderer.draw_rect(bx, by, 1, bh, border_col)
      renderer.draw_rect(bx + bw - 1, by, 1, bh, border_col)
    end
  end

  -- Helper for pill badges
  local function draw_market_badge(bx, by, bw, bh, bg_col, border_col, text, font, text_col)
    draw_market_box(bx, by, bw, bh, bg_col, border_col)
    local f = get_ui_font(font)
    local tw = f:get_width(text)
    local th = f:get_height()
    draw_text_emoji(f, text, bx + math.floor((bw - tw) / 2), by + math.floor((bh - th) / 2), text_col)
  end

  -- Clean word-wrapped lines with ellipsis truncation on final line (reuses shared truncate_text helper)
  local function draw_wrapped_lines(font, text, x, y, max_w, max_lines, color, line_spacing)
    if not text or text == "" then return y end
    local lh = font:get_height() + (line_spacing or (2 * SCALE))
    local cur_line = ""
    local line_count = 0
    local words = {}
    for w in text:gmatch("%S+") do table.insert(words, w) end
    
    for idx, w in ipairs(words) do
      local test_line = cur_line == "" and w or (cur_line .. " " .. w)
      if font:get_width(test_line) > max_w then
        if cur_line ~= "" then
          line_count = line_count + 1
          if line_count == max_lines and idx < #words then
            cur_line = truncate_text(font, cur_line .. " " .. w, max_w)
            renderer.draw_text(font, cur_line, x, y, color)
            y = y + lh
            cur_line = ""
            break
          else
            renderer.draw_text(font, cur_line, x, y, color)
            y = y + lh
            cur_line = w
            if line_count >= max_lines then break end
          end
        else
          line_count = line_count + 1
          local trunc = truncate_text(font, w, max_w)
          renderer.draw_text(font, trunc, x, y, color)
          y = y + lh
          cur_line = ""
          if line_count >= max_lines then break end
        end
      else
        cur_line = test_line
      end
    end
    
    if cur_line ~= "" and line_count < max_lines then
      renderer.draw_text(font, cur_line, x, y, color)
      y = y + lh
    end
    return y
  end

  local MARKET_SOURCES = {
    { id = "all",      label = "All Sources", icon = "🌐" },
    { id = "npm",      label = "npm Registry",icon = "⚡" },
    { id = "official", label = "Official MCP",icon = "🏛" },
    { id = "awesome",  label = "Awesome MCP", icon = "⭐" },
    { id = "nvidia",   label = "NVIDIA NIM",  icon = "🟩" },
    { id = "github",   label = "GitHub",      icon = "🐙" },
  }

  local MARKET_CATEGORIES = {
    { id = "all",     label = "All" },
    { id = "coding",  label = "Coding & Dev" },
    { id = "design",  label = "Design & UI" },
    { id = "writing", label = "Writing & Docs" },
    { id = "data_ai", label = "Data & AI" },
    { id = "devops",  label = "DevOps & Cloud" },
    { id = "tools",   label = "Testing & Utilities" },
  }

  local function matches_market_category(cat, domain, title, desc)
    if not cat or cat == "all" then return true end
    local dom = (domain or ""):lower()
    local tit = (title or ""):lower()
    local dsc = (desc or ""):lower()
    local hay = dom .. " " .. tit .. " " .. dsc
    
    if cat == "coding" then
      return hay:find("code") or hay:find("development") or hay:find("dev") or hay:find("git") or hay:find("powershell") or hay:find("programming") or hay:find("script") or hay:find("api")
    elseif cat == "design" then
      return hay:find("design") or hay:find("art") or hay:find("creative") or hay:find("canvas") or hay:find("image") or hay:find("gif") or hay:find("ui") or hay:find("frontend") or hay:find("theme")
    elseif cat == "writing" then
      return hay:find("writing") or hay:find("doc") or hay:find("docx") or hay:find("pdf") or hay:find("epub") or hay:find("content") or hay:find("comms") or hay:find("article") or hay:find("book") or hay:find("gmail") or hay:find("mail")
    elseif cat == "data_ai" then
      return hay:find("data") or hay:find("ai") or hay:find("analysis") or hay:find("machine learning") or hay:find("ml") or hay:find("scientific") or hay:find("csv") or hay:find("xlsx") or hay:find("sql") or hay:find("postgres") or hay:find("sqlite") or hay:find("memory")
    elseif cat == "devops" then
      return hay:find("cloud") or hay:find("aws") or hay:find("infrastructure") or hay:find("server") or hay:find("devops") or hay:find("docker") or hay:find("deploy") or hay:find("slack") or hay:find("jira") or hay:find("github")
    elseif cat == "tools" then
      return hay:find("test") or hay:find("security") or hay:find("productivity") or hay:find("utility") or hay:find("automation") or hay:find("review") or hay:find("search") or hay:find("brave") or hay:find("fetch") or hay:find("everything") or hay:find("filesystem")
    end
    return true
  end

  function AGView:open_skill_preview(skill_obj)
    if not skill_obj then return end
    self.active_skill_preview = skill_obj
    self.preview_scroll_y = 0
    self.preview_target_scroll_y = nil
    self.preview_max_scroll = 0
    self._preview_sb_dragging = false
    if core.active_view ~= self then pcall(core.set_active_view, self) end
    self.active_skill_preview._preview_md = "# " .. (skill_obj.title or skill_obj.name or skill_obj.id) .. "\nLoading documentation from repository...\n(Fetching manifest and details...)"
    core.redraw = true
    
    local bridge = USERDIR .. PATHSEP .. "scripts/ai_api_bridge.py"
    local tmp_file = USERDIR .. PATHSEP .. "scripts/.tmp_skill.json"
    local ok_json, json = pcall(require, "plugins.lsp.json")
    if ok_json then
      local f = io.open(tmp_file, "w")
      if f then
        f:write(json.encode(skill_obj))
        f:close()
      end
      core.add_thread(function()
        local p = process.start({resolve_python_bin(), bridge, "--preview-skill", "FILE:" .. tmp_file})
        if p then
          local out = {}
          while true do
            local chunk = p:read_stdout()
            if not chunk or chunk == "" then
              if not p:running() then
                local tail = p:read_stdout()
                if tail and tail ~= "" then table.insert(out, tail) end
                break
              end
              coroutine.yield(0.1)
            else
              table.insert(out, chunk)
            end
          end
          local md_out = table.concat(out):gsub("\r\n", "\n"):gsub("\r", "\n")
          if md_out:match("%S") then
            skill_obj._preview_md = md_out
          elseif skill_obj.system_prompt and skill_obj.system_prompt ~= "" then
            skill_obj._preview_md = "# " .. (skill_obj.title or skill_obj.name or skill_obj.id) .. "\n\n" .. skill_obj.system_prompt
          else
            skill_obj._preview_md = "# " .. (skill_obj.title or skill_obj.name or skill_obj.id) .. "\n\n" .. (skill_obj.description or "No preview available.")
          end
          if self.active_skill_preview == skill_obj then
            self.preview_scroll_y = 0
            self.preview_target_scroll_y = nil
          end
          core.redraw = true
        end
      end)
    end
  end

  function AGView:draw_tool_config_sheet(x, y, w, h)
    local P = get_palette()
    local pad = 12 * SCALE
    local cfg_state = self.active_tool_config
    if not cfg_state then return end

    local tool_id = cfg_state.id
    local tool_title = cfg_state.title or tool_id
    local cfg = cfg_state.config or {}
    local env = cfg.env or {}
    local known_keys = cfg.known_keys or {}
    local test_res = cfg_state.test_result

    local cw = math.min(math.floor(w * 0.92), 800 * SCALE)
    local ch = math.min(math.floor(h * 0.92), 650 * SCALE)
    local cx = x + math.floor((w - cw) / 2)
    local cy = y + math.floor((h - ch) / 2)
    self._cfg_modal_rect = { x = cx, y = cy, w = cw, h = ch }

    -- Backdrop overlay
    renderer.draw_rect(x, y, w, h, {0, 0, 0, 230})

    -- Dialog box frame
    draw_market_box(cx, cy, cw, ch, P.bg, P.border)

    -- Header Bar
    local hdr_h = 44 * SCALE
    renderer.draw_rect(cx, cy, cw, hdr_h, P.bg_darker)
    renderer.draw_rect(cx, cy + hdr_h - 1, cw, 1, P.border)

    local mf = get_ui_font(style.font)
    local mf_big = get_bold_font() or get_ui_font(style.big_font or style.font)

    draw_text_emoji(mf, "⚙️", cx + pad, cy + math.floor((hdr_h - mf:get_height()) / 2), P.fg_accent)

    local h_title = "Configure MCP Server: " .. tool_title
    local trunc_ht = truncate_text(mf_big, h_title, cw - 120 * SCALE)
    draw_text_emoji(mf_big, trunc_ht, cx + pad + 24 * SCALE, cy + math.floor((hdr_h - mf_big:get_height()) / 2), P.fg)

    -- Close (✕) button
    local cb_sz = 26 * SCALE
    local cb_x = cx + cw - pad - cb_sz
    local cb_y = cy + math.floor((hdr_h - cb_sz) / 2)
    self._cfg_close_btn = { x = cb_x, y = cb_y, w = cb_sz, h = cb_sz }
    local is_hov_close = self.hover_cfg_close
    draw_market_box(cb_x, cb_y, cb_sz, cb_sz, is_hov_close and _COLOR_CACHE_5 or P.bg_btn, is_hov_close and _COLOR_CACHE_12 or P.border)
    local xw = mf:get_width("✕")
    draw_text_emoji(mf, "✕", cb_x + math.floor((cb_sz - xw) / 2), cb_y + math.floor((cb_sz - mf:get_height()) / 2), is_hov_close and _COLOR_CACHE_12 or P.fg_muted)

    -- Content layout
    local cur_y = cy + hdr_h + pad
    local inner_w = cw - 2 * pad

    -- 1. Health & On-Demand Status Banner
    local banner_h = 54 * SCALE
    local b_bg = P.bg_darker
    local b_border = P.border
    local b_status_icon = "⚡"
    local b_status_text = "Lazy On-Demand Ready"
    local b_sub_text = "Auto-connects only when your prompt needs it (click ⚡ Test Handshake to probe)."
    local b_color = P.fg_accent

    if test_res then
      if test_res.status == "connected" then
        b_bg = {35, 134, 54, 30}
        b_border = {46, 160, 67, 220}
        b_status_icon = "🟢"
        local count = test_res.tool_count or 0
        b_status_text = "Handshake Successful — " .. tostring(count) .. " Tools Active & Ready"
        local tools_list = ""
        if test_res.tools and #test_res.tools > 0 then
          local names = {}
          for idx, t in ipairs(test_res.tools) do
            if idx <= 4 then table.insert(names, type(t) == "table" and (t.name or t.id) or tostring(t)) end
          end
          tools_list = "Tools: " .. table.concat(names, ", ") .. (#test_res.tools > 4 and "..." or "")
        end
        b_sub_text = tools_list ~= "" and tools_list or "Stdio process is responding normally."
        b_color = {76, 175, 80, 255}
      elseif test_res.status == "needs_auth" then
        b_bg = {210, 153, 34, 28}
        b_border = {242, 201, 76, 200}
        b_status_icon = "🟡"
        b_status_text = "Credentials Required (On-Demand Paused)"
        b_sub_text = test_res.message or "Set missing environment variable(s) below, then click ⚡ Test Handshake."
        b_color = {242, 201, 76, 255}
      elseif test_res.status == "testing" then
        b_bg = P.bg_darker
        b_border = P.border
        b_status_icon = "🔄"
        b_status_text = "Testing Handshake & Stdio Connection..."
        b_sub_text = "Verifying MCP protocol handshake..."
        b_color = P.fg_dim
      elseif test_res.status == "on_demand" then
        local count = tonumber(test_res.tool_count) or 0
        b_bg = {30, 110, 140, 28}
        b_border = {56, 189, 248, 170}
        b_status_icon = "⚡"
        b_status_text = count > 0 and string.format("Lazy On-Demand Ready — %d Cached Tools", count) or "Lazy On-Demand Ready"
        local tools_list = ""
        if test_res.tools and #test_res.tools > 0 then
          local names = {}
          for idx, t in ipairs(test_res.tools) do
            if idx <= 4 then table.insert(names, type(t) == "table" and (t.name or t.id) or tostring(t)) end
          end
          tools_list = "Key tools: " .. table.concat(names, ", ") .. (#test_res.tools > 4 and "..." or "")
        end
        b_sub_text = tools_list ~= "" and tools_list or "Zero idle background pings. Connects automatically when needed."
        b_color = P.fg_accent
      elseif test_res.status == "error" then
        b_bg = {218, 54, 51, 30}
        b_border = {248, 81, 73, 220}
        b_status_icon = "🔴"
        b_status_text = "Connection Failed / Needs Auth"
        b_sub_text = test_res.message or "Unable to complete MCP initialize handshake."
        b_color = _COLOR_CACHE_12
      end
    end

    draw_market_box(cx + pad, cur_y, inner_w, banner_h, b_bg, b_border)
    draw_text_emoji(mf_big, b_status_icon, cx + pad + 12 * SCALE, cur_y + 10 * SCALE, b_color)
    draw_text_emoji(mf_big, truncate_text(mf_big, b_status_text, inner_w - 175 * SCALE), cx + pad + 38 * SCALE, cur_y + 10 * SCALE, b_color)
    renderer.draw_text(mf, truncate_text(mf, b_sub_text, inner_w - 175 * SCALE), cx + pad + 38 * SCALE, cur_y + 32 * SCALE, P.fg_muted)

    -- Test Ping Button on Right of Banner
    local tb_w = mf:get_width("⚡ Test Handshake") + 16 * SCALE
    local tb_h = 28 * SCALE
    local tb_x = cx + pad + inner_w - tb_w - 10 * SCALE
    local tb_y = cur_y + math.floor((banner_h - tb_h) / 2)
    self._cfg_test_btn = { x = tb_x, y = tb_y, w = tb_w, h = tb_h }
    local is_hov_tb = self.hover_cfg_test
    draw_market_box(tb_x, tb_y, tb_w, tb_h, is_hov_tb and P.bg_btn_hl or P.bg_btn, P.border)
    draw_text_emoji(mf, "⚡ Test Handshake", tb_x + 8 * SCALE, tb_y + math.floor((tb_h - mf:get_height()) / 2), is_hov_tb and P.fg_accent or P.fg)

    cur_y = cur_y + banner_h + 10 * SCALE

    -- 2. Browser Auth Card (OAuth & Web Tokens)
    local auth_h = 42 * SCALE
    draw_market_box(cx + pad, cur_y, inner_w, auth_h, P.bg_darker, P.border)
    draw_text_emoji(mf_big, "🌐", cx + pad + 12 * SCALE, cur_y + math.floor((auth_h - mf:get_height()) / 2), P.fg_accent)
    draw_text_emoji(mf_big, "OAuth / Browser Authorization", cx + pad + 36 * SCALE, cur_y + 6 * SCALE, P.fg)
    renderer.draw_text(mf, "Authenticate via browser OAuth or view developer settings.", cx + pad + 36 * SCALE, cur_y + 24 * SCALE, P.fg_muted)

    local ab_w = mf:get_width("Open Auth Page ↗") + 16 * SCALE
    local ab_h = 26 * SCALE
    local ab_x = cx + pad + inner_w - ab_w - 10 * SCALE
    local ab_y = cur_y + math.floor((auth_h - ab_h) / 2)
    self._cfg_auth_btn = { x = ab_x, y = ab_y, w = ab_w, h = ab_h }
    local is_hov_ab = self.hover_cfg_auth
    draw_market_box(ab_x, ab_y, ab_w, ab_h, is_hov_ab and P.bg_btn_hl or P.bg_btn, is_hov_ab and P.fg_accent or P.border)
    draw_text_emoji(mf, "Open Auth Page ↗", ab_x + 8 * SCALE, ab_y + math.floor((ab_h - mf:get_height()) / 2), is_hov_ab and P.fg_accent or P.fg)

    cur_y = cur_y + auth_h + 12 * SCALE

    -- 3. Environment Variables & API Keys Section
    renderer.draw_text(mf_big, "Environment Variables & Credentials", cx + pad, cur_y, P.fg)

    local av_w = mf:get_width("+ Add Variable") + 14 * SCALE
    local av_h = 22 * SCALE
    local av_x = cx + pad + inner_w - av_w
    local av_y = cur_y - 2 * SCALE
    self._cfg_add_var_btn = { x = av_x, y = av_y, w = av_w, h = av_h }
    local is_hov_av = self.hover_cfg_add_var
    draw_market_box(av_x, av_y, av_w, av_h, is_hov_av and P.bg_btn_hl or P.bg_btn, P.border)
    renderer.draw_text(mf, "+ Add Variable", av_x + 7 * SCALE, av_y + math.floor((av_h - mf:get_height()) / 2), is_hov_av and P.fg_accent or P.fg_muted)

    cur_y = cur_y + 24 * SCALE

    local all_keys_set = {}
    local all_keys_list = {}
    for _, k in ipairs(known_keys) do
      if not all_keys_set[k] then
        all_keys_set[k] = true
        table.insert(all_keys_list, k)
      end
    end
    for k, _ in pairs(env) do
      if not all_keys_set[k] then
        all_keys_set[k] = true
        table.insert(all_keys_list, k)
      end
    end

    self._cfg_env_edit_btns = {}
    self._cfg_env_clear_btns = {}

    local env_table_h = 160 * SCALE
    draw_market_box(cx + pad, cur_y, inner_w, env_table_h, P.bg_darker, P.border)

    if #all_keys_list == 0 then
      local no_env_txt = "No specific environment variables configured."
      local no_sub_txt = "Click '+ Add Variable' above if this tool requires API keys or tokens."
      renderer.draw_text(mf, no_env_txt, cx + pad + 16 * SCALE, cur_y + 20 * SCALE, P.fg_dim)
      renderer.draw_text(mf, no_sub_txt, cx + pad + 16 * SCALE, cur_y + 40 * SCALE, P.fg_muted)
    else
      local row_h = 30 * SCALE
      local r_y = cur_y + 4 * SCALE
      for idx, key_name in ipairs(all_keys_list) do
        if idx <= 5 then
          local val = env[key_name]
          local is_set = (val ~= nil and val ~= "")

          local kn_w = mf:get_width(key_name) + 12 * SCALE
          draw_market_badge(cx + pad + 8 * SCALE, r_y + 3 * SCALE, kn_w, 22 * SCALE, P.bg_input, P.border, key_name, mf, is_set and P.fg or _COLOR_CACHE_12)

          local val_x = cx + pad + 8 * SCALE + kn_w + 12 * SCALE
          if is_set then
            local masked = string.rep("•", math.min(#val, 16)) .. (#val > 16 and "..." or "")
            renderer.draw_text(mf, masked, val_x, r_y + 6 * SCALE, {76, 175, 80, 255})
          else
            renderer.draw_text(mf, "(not set / required)", val_x, r_y + 6 * SCALE, P.fg_muted)
          end

          local ed_w = mf:get_width(is_set and "Edit" or "Set") + 16 * SCALE
          local ed_h = 22 * SCALE
          local clr_w = mf:get_width("Clear") + 16 * SCALE
          local clr_h = 22 * SCALE
          local clr_x = cx + pad + inner_w - clr_w - 8 * SCALE
          local ed_x = is_set and (clr_x - ed_w - 6 * SCALE) or clr_x

          local is_hov_ed = self.hover_cfg_env_edit == key_name
          draw_market_box(ed_x, r_y + 3 * SCALE, ed_w, ed_h, is_hov_ed and P.bg_btn_hl or P.bg_btn, P.border)
          renderer.draw_text(mf, is_set and "Edit" or "Set", ed_x + 8 * SCALE, r_y + 3 * SCALE + math.floor((ed_h - mf:get_height()) / 2), is_hov_ed and P.fg_accent or P.fg)
          table.insert(self._cfg_env_edit_btns, { key = key_name, current_val = val or "", x = ed_x, y = r_y + 3 * SCALE, w = ed_w, h = ed_h })

          if is_set then
            local is_hov_clr = self.hover_cfg_env_clear == key_name
            draw_market_box(clr_x, r_y + 3 * SCALE, clr_w, clr_h, is_hov_clr and _COLOR_CACHE_5 or P.bg_btn, is_hov_clr and _COLOR_CACHE_12 or P.border)
            renderer.draw_text(mf, "Clear", clr_x + 8 * SCALE, r_y + 3 * SCALE + math.floor((clr_h - mf:get_height()) / 2), is_hov_clr and _COLOR_CACHE_12 or P.fg_muted)
            table.insert(self._cfg_env_clear_btns, { key = key_name, x = clr_x, y = r_y + 3 * SCALE, w = clr_w, h = clr_h })
          end

          r_y = r_y + row_h
        end
      end
    end

    cur_y = cur_y + env_table_h + 10 * SCALE

    -- 4. Command & Process Arguments
    local cmd_str = (cfg.command or "npx") .. " " .. table.concat(cfg.args or {}, " ")
    renderer.draw_text(mf_big, "Command & Process Arguments", cx + pad, cur_y, P.fg)
    cur_y = cur_y + 18 * SCALE

    local cmd_box_h = 30 * SCALE
    draw_market_box(cx + pad, cur_y, inner_w, cmd_box_h, P.bg_input, P.border)
    local trunc_cmd = truncate_text(mf, cmd_str, inner_w - 95 * SCALE)
    renderer.draw_text(mf, trunc_cmd, cx + pad + 10 * SCALE, cur_y + math.floor((cmd_box_h - mf:get_height()) / 2), P.fg_dim)

    local ec_w = mf:get_width("Edit Args") + 16 * SCALE
    local ec_h = 22 * SCALE
    local ec_x = cx + pad + inner_w - ec_w - 6 * SCALE
    local ec_y = cur_y + math.floor((cmd_box_h - ec_h) / 2)
    self._cfg_edit_cmd_btn = { x = ec_x, y = ec_y, w = ec_w, h = ec_h }
    local is_hov_ec = self.hover_cfg_edit_cmd
    draw_market_box(ec_x, ec_y, ec_w, ec_h, is_hov_ec and P.bg_btn_hl or P.bg_btn, P.border)
    renderer.draw_text(mf, "Edit Args", ec_x + 8 * SCALE, ec_y + math.floor((ec_h - mf:get_height()) / 2), is_hov_ec and P.fg_accent or P.fg)

    -- 5. Footer Actions (Cancel, Save & Connect)
    local ftr_h = 52 * SCALE
    local ftr_y = cy + ch - ftr_h
    renderer.draw_rect(cx, ftr_y, cw, ftr_h, P.bg_darker)
    renderer.draw_rect(cx, ftr_y, cw, 1, P.border)

    local can_txt = "Close"
    local c_w = mf:get_width(can_txt) + 24 * SCALE
    local c_h = 30 * SCALE
    local c_x = cx + pad
    local c_y = ftr_y + math.floor((ftr_h - c_h) / 2)
    self._cfg_cancel_btn = { x = c_x, y = c_y, w = c_w, h = c_h }
    local is_hov_can = self.hover_cfg_cancel
    draw_market_box(c_x, c_y, c_w, c_h, is_hov_can and P.bg_btn_hl or P.bg_btn, P.border)
    renderer.draw_text(mf, can_txt, c_x + 12 * SCALE, c_y + math.floor((c_h - mf:get_height()) / 2), is_hov_can and P.fg_accent or P.fg)

    local save_txt = "💾 Save Configuration & Connect"
    local s_w = mf:get_width(save_txt) + 24 * SCALE
    local s_h = 30 * SCALE
    local s_x = cx + cw - pad - s_w
    local s_y = ftr_y + math.floor((ftr_h - s_h) / 2)
    self._cfg_save_btn = { x = s_x, y = s_y, w = s_w, h = s_h }
    local is_hov_save = self.hover_cfg_save
    draw_market_box(s_x, s_y, s_w, s_h, is_hov_save and P.fg or P.fg_accent, nil)
    draw_text_emoji(mf, save_txt, s_x + 12 * SCALE, s_y + math.floor((s_h - mf:get_height()) / 2), P.bg)
  end

  function AGView:draw_skills_modal(x, y, w, h)
    local P = get_palette()
    local pad = 12 * SCALE

    -- Clear transient hitboxes each frame so early loading/error returns leave no stale rects
    self._market_rects = {}
    self._market_action_btns = {}
    self._market_clip_rect = nil
    self._market_clear_filters_btn = nil
    self._market_prev_btn = nil
    self._market_next_btn = nil
    self._market_search_clear_btn = nil
    self._preview_modal_rect = nil
    self._preview_body_rect = nil
    self._preview_sb_rect = nil
    self._preview_sb_metrics = nil
    self._preview_close_btn = nil
    self._preview_cancel_btn = nil
    self._preview_config_btn = nil
    self._preview_install_btn = nil
    self._preview_uninstall_btn = nil
    self._preview_repo_btn = nil
    
    -- Backdrop overlay
    renderer.draw_rect(x, y, w, h, {0, 0, 0, 220})
    
    -- Responsive modal dimensions
    local mw = math.min(math.floor(w * 0.95), 1150 * SCALE)
    local mh = math.min(math.floor(h * 0.93), 850 * SCALE)
    local mx = x + math.floor((w - mw) / 2)
    local my = y + math.floor((h - mh) / 2)
    self._market_modal_rect = {x = mx, y = my, w = mw, h = mh}
    
    -- Window surface
    draw_market_box(mx, my, mw, mh, P.bg, P.border)
    
    -- Top Header Bar
    local hdr_h = 44 * SCALE
    renderer.draw_rect(mx, my, mw, hdr_h, P.bg_darker)
    renderer.draw_rect(mx, my + hdr_h - 1, mw, 1, P.border)
    
    -- Header Title & Subtitle Badge
    local mf = get_ui_font(style.font)
    local mf_big = get_bold_font() or get_ui_font(style.big_font or style.font)
    local h_title = "Extensions & Skills"
    local h_title_font = get_ui_font(style.big_font or style.font)
    renderer.draw_text(h_title_font, h_title, mx + pad, my + math.floor((hdr_h - h_title_font:get_height()) / 2), P.fg)
    
    local mode_pill = self.show_tools_tab and "MCP Servers" or "AI Skills"
    local mp_w = mf:get_width(mode_pill) + 14 * SCALE
    local mp_x = mx + pad + h_title_font:get_width(h_title) + 12 * SCALE
    local mp_y = my + math.floor((hdr_h - 22 * SCALE) / 2)
    draw_market_badge(mp_x, mp_y, mp_w, 22 * SCALE, P.bg_btn, P.border, mode_pill, mf, P.fg_accent)
    
    -- Close button (✕)
    local cb_sz = 26 * SCALE
    local cb_x = mx + mw - pad - cb_sz
    local cb_y = my + math.floor((hdr_h - cb_sz) / 2)
    self._market_close_btn = {x = cb_x, y = cb_y, w = cb_sz, h = cb_sz}
    local is_hov_close = self.hover_market_close
    draw_market_box(cb_x, cb_y, cb_sz, cb_sz, is_hov_close and _COLOR_CACHE_5 or P.bg_btn, is_hov_close and _COLOR_CACHE_12 or P.border)
    local x_w = mf:get_width("✕")
    draw_text_emoji(mf, "✕", cb_x + math.floor((cb_sz - x_w)/2), cb_y + math.floor((cb_sz - mf:get_height())/2), is_hov_close and _COLOR_CACHE_12 or P.fg_muted)
    
    local ty = my + hdr_h + pad
    
    -- Row 1: Segmented Switchers & Action Buttons
    local seg_h = 30 * SCALE
    local sw_skills_w = mf:get_width("⚡ AI Skills") + 18 * SCALE
    local sw_tools_w  = mf:get_width("🔌 MCP Tools") + 18 * SCALE
    local sw_total_w  = sw_skills_w + sw_tools_w
    
    -- Type Segmented Pill Container
    local seg_type_x = mx + pad
    draw_market_box(seg_type_x, ty, sw_total_w, seg_h, P.bg_darker, P.border)
    
    self._market_tab_skills_btn = {x = seg_type_x, y = ty, w = sw_skills_w, h = seg_h}
    self._market_tab_tools_btn  = {x = seg_type_x + sw_skills_w, y = ty, w = sw_tools_w, h = seg_h}
    
    local is_skills_tab = not self.show_tools_tab
    local is_hov_tab1 = self.hover_market_tab == "skills"
    local is_hov_tab2 = self.hover_market_tab == "tools"
    
    if is_skills_tab then
      draw_market_box(seg_type_x, ty, sw_skills_w, seg_h, P.bg_btn_hl, P.border)
    elseif is_hov_tab1 then
      draw_market_box(seg_type_x, ty, sw_skills_w, seg_h, P.bg_btn, nil)
    end
    draw_text_emoji(mf, "⚡ AI Skills", seg_type_x + math.floor((sw_skills_w - mf:get_width("⚡ AI Skills"))/2), ty + math.floor((seg_h - mf:get_height())/2), is_skills_tab and P.fg_accent or P.fg_dim)
    
    if not is_skills_tab then
      draw_market_box(seg_type_x + sw_skills_w, ty, sw_tools_w, seg_h, P.bg_btn_hl, P.border)
    elseif is_hov_tab2 then
      draw_market_box(seg_type_x + sw_skills_w, ty, sw_tools_w, seg_h, P.bg_btn, nil)
    end
    draw_text_emoji(mf, "🔌 MCP Tools", seg_type_x + sw_skills_w + math.floor((sw_tools_w - mf:get_width("🔌 MCP Tools"))/2), ty + math.floor((seg_h - mf:get_height())/2), (not is_skills_tab) and P.fg_accent or P.fg_dim)
    
    -- View Mode Segmented Pill (Marketplace vs Installed)
    local inst_count = self.show_tools_tab and (self.installed_tools_count or 0) or (self.installed_skills_count or 0)
    local v_market_txt = "🌐 Marketplace"
    local v_inst_txt = "📦 Installed (" .. tostring(inst_count) .. ")"
    local vm_w = mf:get_width(v_market_txt) + 18 * SCALE
    local vi_w = mf:get_width(v_inst_txt) + 18 * SCALE
    local seg_view_x = seg_type_x + sw_total_w + 12 * SCALE
    
    draw_market_box(seg_view_x, ty, vm_w + vi_w, seg_h, P.bg_darker, P.border)
    self._market_browse_btn = {x = seg_view_x, y = ty, w = vm_w, h = seg_h}
    self._market_installed_btn = {x = seg_view_x + vm_w, y = ty, w = vi_w, h = seg_h}
    self._market_manage_btn = self._market_installed_btn -- backward compatibility
    
    local is_installed_view = self.show_installed_skills
    local is_hov_v1 = self.hover_market_view == "browse"
    local is_hov_v2 = self.hover_market_view == "installed" or self.hover_market_view == "manage"
    
    if not is_installed_view then
      draw_market_box(seg_view_x, ty, vm_w, seg_h, P.bg_btn_hl, P.border)
    elseif is_hov_v1 then
      draw_market_box(seg_view_x, ty, vm_w, seg_h, P.bg_btn, nil)
    end
    draw_text_emoji(mf, v_market_txt, seg_view_x + math.floor((vm_w - mf:get_width(v_market_txt))/2), ty + math.floor((seg_h - mf:get_height())/2), (not is_installed_view) and P.fg_accent or P.fg_dim)
    
    if is_installed_view then
      draw_market_box(seg_view_x + vm_w, ty, vi_w, seg_h, P.bg_btn_hl, P.border)
    elseif is_hov_v2 then
      draw_market_box(seg_view_x + vm_w, ty, vi_w, seg_h, P.bg_btn, nil)
    end
    draw_text_emoji(mf, v_inst_txt, seg_view_x + vm_w + math.floor((vi_w - mf:get_width(v_inst_txt))/2), ty + math.floor((seg_h - mf:get_height())/2), is_installed_view and P.fg_accent or P.fg_dim)
    
    -- Right Action Buttons: Refresh & Add
    local ref_txt = "🔄 Refresh"
    local ref_w = mf:get_width(ref_txt) + 18 * SCALE
    local ref_x = mx + mw - pad - ref_w
    self._market_refresh_btn = {x = ref_x, y = ty, w = ref_w, h = seg_h}
    local is_hov_ref = self.hover_market_ref
    draw_market_box(ref_x, ty, ref_w, seg_h, is_hov_ref and P.bg_btn_hl or P.bg_btn, P.border)
    draw_text_emoji(mf, ref_txt, ref_x + math.floor((ref_w - mf:get_width(ref_txt))/2), ty + math.floor((seg_h - mf:get_height())/2), is_hov_ref and P.fg_accent or P.fg)
    
    local add_txt = self.show_tools_tab and "➕ Add MCP" or "➕ Add Skill"
    local add_w = mf:get_width(add_txt) + 18 * SCALE
    local add_x = ref_x - 10 * SCALE - add_w
    self._market_add_btn = {x = add_x, y = ty, w = add_w, h = seg_h}
    local is_hov_add = self.hover_market_add
    draw_market_box(add_x, ty, add_w, seg_h, is_hov_add and P.bg_btn_hl or P.bg_btn, P.border)
    draw_text_emoji(mf, add_txt, add_x + math.floor((add_w - mf:get_width(add_txt))/2), ty + math.floor((seg_h - mf:get_height())/2), is_hov_add and P.fg_accent or P.fg)
    
    ty = ty + seg_h + 10 * SCALE
    
    -- Row 1.5: Source Switcher Row (All Sources vs npm vs Official vs Awesome vs NVIDIA NIM vs GitHub)
    local src_lbl = "Source:"
    local src_lbl_w = mf:get_width(src_lbl) + 10 * SCALE
    renderer.draw_text(mf, src_lbl, mx + pad, ty + math.floor((24 * SCALE - mf:get_height()) / 2), P.fg_muted)

    local s_chip_x = mx + pad + src_lbl_w
    local s_chip_h = 24 * SCALE
    self._market_source_chips = {}
    for _, src in ipairs(MARKET_SOURCES) do
      local s_txt = src.icon .. " " .. src.label
      local sw = mf:get_width(s_txt) + 16 * SCALE
      local is_active = (self.market_source or "all") == src.id
      local is_hov = self.hover_market_source == src.id

      local bg_col = is_active and P.bg_btn_hl or (is_hov and P.bg_btn_hl or P.bg_darker)
      local border_col = is_active and (src.id == "nvidia" and {46, 160, 67, 255} or P.fg_accent) or P.border
      local txt_col = is_active and (src.id == "nvidia" and {76, 175, 80, 255} or P.fg_accent) or (is_hov and P.fg or P.fg_dim)

      draw_market_box(s_chip_x, ty, sw, s_chip_h, bg_col, border_col)
      draw_text_emoji(mf, s_txt, s_chip_x + 8 * SCALE, ty + math.floor((s_chip_h - mf:get_height()) / 2), txt_col)
      table.insert(self._market_source_chips, {id = src.id, x = s_chip_x, y = ty, w = sw, h = s_chip_h})
      s_chip_x = s_chip_x + sw + 8 * SCALE
    end

    local ar_txt = "➕ Add Repo"
    local ar_w = mf:get_width(ar_txt) + 16 * SCALE
    local ar_x = mx + mw - pad - ar_w
    self._market_add_repo_btn = {x = ar_x, y = ty, w = ar_w, h = s_chip_h}
    local is_hov_ar = self.hover_market_add_repo
    draw_market_box(ar_x, ty, ar_w, s_chip_h, is_hov_ar and P.bg_btn_hl or P.bg_btn, is_hov_ar and P.fg_accent or P.border)
    draw_text_emoji(mf, ar_txt, ar_x + 8 * SCALE, ty + math.floor((s_chip_h - mf:get_height()) / 2), is_hov_ar and P.fg_accent or P.fg_muted)

    ty = ty + s_chip_h + 10 * SCALE
    
    -- Row 2: Modern Search Input Bar
    local s_h = 28 * SCALE
    local s_w = mw - 2 * pad
    self._market_search_btn = {x = mx + pad, y = ty, w = s_w, h = s_h}
    local is_hov_search = self.hover_market_search
    draw_market_box(mx + pad, ty, s_w, s_h, P.bg_darker, is_hov_search and P.fg_accent or P.border)
    
    draw_text_emoji(mf, "🔍", mx + pad + 10 * SCALE, ty + math.floor((s_h - mf:get_height())/2), P.fg_muted)
    
    local has_query = self.market_search_query and self.market_search_query ~= ""
    local q_text = has_query and self.market_search_query or "Search skills, tools, prompts, authors, keywords..."
    local q_color = has_query and P.fg or P.fg_dim
    draw_text_emoji(mf, q_text, mx + pad + 32 * SCALE, ty + math.floor((s_h - mf:get_height())/2), q_color)
    
    if has_query then
      local clr_w = 22 * SCALE
      local clr_x = mx + pad + s_w - clr_w - 4 * SCALE
      local clr_y = ty + math.floor((s_h - clr_w) / 2)
      self._market_search_clear_btn = {x = clr_x, y = clr_y, w = clr_w, h = clr_w}
      local is_hov_clr = self.hover_market_search_clear
      draw_market_box(clr_x, clr_y, clr_w, clr_w, is_hov_clr and _COLOR_CACHE_5 or P.bg_btn, P.border)
      local xw = mf:get_width("✕")
      draw_text_emoji(mf, "✕", clr_x + math.floor((clr_w - xw)/2), clr_y + math.floor((clr_w - mf:get_height())/2), is_hov_clr and _COLOR_CACHE_12 or P.fg_dim)
    else
      self._market_search_clear_btn = nil
    end
    
    ty = ty + s_h + 10 * SCALE
    
    -- Row 3: Category Filter Chips Row
    local chip_x = mx + pad
    local chip_y = ty
    local chip_h = 24 * SCALE
    local max_chip_x = mx + mw - pad
    
    self._market_cat_chips = {}
    for _, cat in ipairs(MARKET_CATEGORIES) do
      local cw = style.font:get_width(cat.label) + 16 * SCALE
      if chip_x + cw > max_chip_x and chip_x > mx + pad then
        chip_x = mx + pad
        chip_y = chip_y + chip_h + 6 * SCALE
      end
      
      local is_active = (self.market_category or "all") == cat.id
      local is_hov = self.hover_market_cat == cat.id
      
      local bg_col = is_active and P.bg_btn_hl or (is_hov and P.bg_btn_hl or P.bg_btn)
      local border_col = is_active and P.fg_accent or P.border
      local txt_col = is_active and P.fg_accent or (is_hov and P.fg or P.fg_dim)
      
      draw_market_box(chip_x, chip_y, cw, chip_h, bg_col, border_col)
      local tw = style.font:get_width(cat.label)
      renderer.draw_text(style.font, cat.label, chip_x + math.floor((cw - tw) / 2), chip_y + math.floor((chip_h - style.font:get_height()) / 2), txt_col)
      
      table.insert(self._market_cat_chips, {id = cat.id, x = chip_x, y = chip_y, w = cw, h = chip_h})
      chip_x = chip_x + cw + 8 * SCALE
    end
    ty = chip_y + chip_h + 12 * SCALE
    
    -- Handle loading state with animated spider crawler (throttle animation, never spin on error state)
    if type(self.marketplace_skills) == "string" then
      if self.marketplace_skills == "loading" then
        self:draw_crawler_loader(mx, ty, mw, (my + mh) - ty)
        local now_m = system.get_time()
        if not self._last_mkt_redraw or (now_m - self._last_mkt_redraw) >= 0.066 then
          self._last_mkt_redraw = now_m
          core.redraw = true
        end
      else
        local err_box_w = 400 * SCALE
        local err_box_h = 100 * SCALE
        local ex = mx + math.floor((mw - err_box_w)/2)
        local ey = ty + 60 * SCALE
        draw_market_box(ex, ey, err_box_w, err_box_h, P.bg_darker, _COLOR_CACHE_12)
        renderer.draw_text((style.big_font or style.font), "Connection Notice", ex + 20 * SCALE, ey + 20 * SCALE, _COLOR_CACHE_12)
        renderer.draw_text(style.font, "Unable to reach remote marketplace registry.", ex + 20 * SCALE, ey + 48 * SCALE, P.fg_dim)
        renderer.draw_text(style.font, "Check internet connection or click Refresh.", ex + 20 * SCALE, ey + 68 * SCALE, P.fg_muted)
      end
      return
    end
    
    -- Filter items by selected category
    local raw_items = self.marketplace_skills or {}
    local display_items = {}
    if type(raw_items) == "table" then
      for _, item in ipairs(raw_items) do
        if item.id and item.id ~= "error" then
          if matches_market_category(self.market_category or "all", item.domain, item.title or item.name, item.description) then
            table.insert(display_items, item)
          end
        end
      end
    end
    
    self._market_rects = {}
    self._market_action_btns = {}
    
    local content_y = ty
    local clip_h = (my + mh - pad) - content_y
    self._market_clip_rect = {x = mx, y = content_y, w = mw, h = clip_h}
    core.push_clip_rect(mx, content_y, mw, clip_h)
    
    self.market_scroll_y = self.market_scroll_y or 0
    local scroll_ty = content_y - self.market_scroll_y
    
    -- Empty state if 0 matching items
    if #display_items == 0 then
      local empty_cy = content_y + math.floor(clip_h / 2) - 50 * SCALE
      local no_msg = "No " .. (self.show_tools_tab and "MCP tools" or "skills") .. " found"
      if self.market_search_query and self.market_search_query ~= "" then
        no_msg = no_msg .. " matching \"" .. self.market_search_query .. "\""
      end
      local mw_txt = (style.big_font or style.font):get_width(no_msg)
      renderer.draw_text((style.big_font or style.font), no_msg, mx + math.floor((mw - mw_txt)/2), empty_cy, P.fg)
      
      local hint_txt = "Try adjusting your search query or selecting a different category."
      local hw_txt = style.font:get_width(hint_txt)
      renderer.draw_text(style.font, hint_txt, mx + math.floor((mw - hw_txt)/2), empty_cy + 28 * SCALE, P.fg_dim)
      
      local clr_btn_txt = "Clear All Filters"
      local cb_w = style.font:get_width(clr_btn_txt) + 24 * SCALE
      local cb_h = 28 * SCALE
      local cb_x = mx + math.floor((mw - cb_w) / 2)
      local cb_y = empty_cy + 65 * SCALE
      self._market_clear_filters_btn = {x = cb_x, y = cb_y, w = cb_w, h = cb_h}
      local is_hov_clr = self.hover_market_clr_filters
      draw_market_box(cb_x, cb_y, cb_w, cb_h, is_hov_clr and P.bg_btn_hl or P.bg_btn, P.border)
      renderer.draw_text(style.font, clr_btn_txt, cb_x + 12 * SCALE, cb_y + math.floor((cb_h - style.font:get_height())/2), is_hov_clr and P.fg_accent or P.fg)
    else
      -- Responsive column layout
      local gw = mw - 2 * pad
      local cols = gw > 820 * SCALE and 3 or (gw > 480 * SCALE and 2 or 1)
      local col_gap = 12 * SCALE
      local row_gap = 12 * SCALE
      local col_w = math.floor((gw - (cols - 1) * col_gap) / cols)
      local sh = 145 * SCALE
      
      for i, skill in ipairs(display_items) do
        local row = math.floor((i - 1) / cols)
        local col = (i - 1) % cols
        local sx = mx + pad + col * (col_w + col_gap)
        local sy = scroll_ty + row * (sh + row_gap)
        
        -- Cull cards completely outside visible clipping bounds for peak performance
        if sy + sh >= content_y and sy <= content_y + clip_h then
          local is_installed = false
          if self.show_tools_tab then
            is_installed = self.installed_tools_map and self.installed_tools_map[skill.id]
          else
            is_installed = self.installed_skills_map and self.installed_skills_map[skill.id]
          end
          
          local is_hover = self.hover_market_skill == skill.id
          local card_bg = is_hover and P.bg_btn_hl or P.bg_darker
          local card_border = is_hover and P.fg_accent or P.border
          draw_market_box(sx, sy, col_w, sh, card_bg, card_border)
          
          -- Card Header: Type Icon + Title + Branded Source Pill
          local t_icon = self.show_tools_tab and "🔌" or "⚡"
          draw_text_emoji(mf, t_icon, sx + 12 * SCALE, sy + 12 * SCALE, P.fg_accent)

          local src_tag = (skill.source == "nvidia") and "🟩 NVIDIA"
            or ((skill.source == "github") and "🐙 GitHub"
            or ((skill.source == "official") and "🏛 Official"
            or ((skill.source == "awesome") and "⭐ Awesome"
            or "⚡ npm")))
          local st_col = (skill.source == "nvidia") and {76, 175, 80, 255}
            or ((skill.source == "official") and {90, 180, 255, 255}
            or ((skill.source == "awesome") and {255, 215, 0, 255}
            or ((skill.source == "github") and {170, 140, 240, 255}
            or P.fg_accent)))
          local st_bg = (skill.source == "nvidia") and {35, 134, 54, 30}
            or ((skill.source == "official") and {20, 50, 90, 40}
            or ((skill.source == "awesome") and {90, 80, 20, 40}
            or P.bg_btn))
          local st_border = (skill.source == "nvidia") and {46, 160, 67, 180}
            or ((skill.source == "official") and {60, 130, 220, 180}
            or ((skill.source == "awesome") and {200, 170, 40, 180}
            or P.border))
          local st_w = mf:get_width(src_tag) + 12 * SCALE
          local st_x = sx + col_w - 12 * SCALE - st_w
          draw_market_badge(st_x, sy + 11 * SCALE, st_w, 20 * SCALE, st_bg, st_border, src_tag, mf, st_col)

          local title_str = skill.title or skill.name or skill.id
          local max_title_w = col_w - 40 * SCALE - st_w - 10 * SCALE
          local trunc_title = truncate_text(mf_big, title_str, max_title_w)
          draw_text_emoji(mf_big, trunc_title, sx + 32 * SCALE, sy + 11 * SCALE, P.fg)

          -- Subheader: Author handle & Domain Pill & Star rating
          local cat_label = skill.domain or (self.show_tools_tab and "MCP Tool" or "General")
          local author_txt = "@" .. (skill.author or skill.namespace or "community") .. "  •  " .. cat_label
          renderer.draw_text(mf, author_txt, sx + 12 * SCALE, sy + 38 * SCALE, P.fg_muted)

          if skill.stars and skill.stars > 0 then
            local star_txt = "★ " .. tostring(skill.stars)
            local star_w = mf:get_width(star_txt)
            draw_text_emoji(mf, star_txt, sx + col_w - 12 * SCALE - star_w, sy + 38 * SCALE, {242, 201, 76, 255})
          elseif skill.verified then
            local ver_txt = "✓ Verified"
            local ver_w = mf:get_width(ver_txt)
            draw_text_emoji(mf, ver_txt, sx + col_w - 12 * SCALE - ver_w, sy + 38 * SCALE, P.fg_accent)
          end
          
          -- Description: up to 2 wrapped lines with ellipsis
          local desc_txt = skill.description or "No description provided."
          draw_wrapped_lines(mf, desc_txt, sx + 12 * SCALE, sy + 62 * SCALE, col_w - 24 * SCALE, 2, P.fg_dim, 2 * SCALE)
          
          -- Card Footer: Status badge (Left) & Dedicated Action Buttons (Right)
          local footer_y = sy + sh - 34 * SCALE
          
          if is_installed then
            if self.show_tools_tab then
              local h_info = self.tool_health_map and self.tool_health_map[skill.id]
              if h_info and h_info.status == "connected" then
                local cnt = tonumber(h_info.tool_count) or 0
                local b_txt = cnt > 0 and string.format("🟢 Active (%d)", cnt) or "🟢 Active"
                local bw = mf:get_width(b_txt) + 14 * SCALE
                draw_market_badge(sx + 12 * SCALE, footer_y, bw, 22 * SCALE, {35, 134, 54, 35}, {46, 160, 67, 255}, b_txt, mf, {76, 175, 80, 255})
              elseif h_info and h_info.status == "needs_auth" then
                local b_txt = "🟡 Needs Auth"
                local bw = mf:get_width(b_txt) + 14 * SCALE
                draw_market_badge(sx + 12 * SCALE, footer_y, bw, 22 * SCALE, {210, 153, 34, 35}, {242, 201, 76, 220}, b_txt, mf, {242, 201, 76, 255})
              elseif h_info and h_info.status == "error" then
                local b_txt = "🔴 Needs Auth"
                local bw = mf:get_width(b_txt) + 14 * SCALE
                draw_market_badge(sx + 12 * SCALE, footer_y, bw, 22 * SCALE, _COLOR_CACHE_5, _COLOR_CACHE_12, b_txt, mf, _COLOR_CACHE_12)
              elseif h_info and h_info.status == "testing" then
                local b_txt = "🔄 Testing"
                local bw = mf:get_width(b_txt) + 14 * SCALE
                draw_market_badge(sx + 12 * SCALE, footer_y, bw, 22 * SCALE, P.bg_btn, P.border, b_txt, mf, P.fg_accent)
              else
                local cnt = (h_info and tonumber(h_info.tool_count)) or tonumber(skill.tool_count) or 0
                local b_txt = cnt > 0 and string.format("⚡ Auto (%d)", cnt) or "⚡ Auto"
                local bw = mf:get_width(b_txt) + 14 * SCALE
                draw_market_badge(sx + 12 * SCALE, footer_y, bw, 22 * SCALE, {30, 110, 140, 35}, {56, 189, 248, 220}, b_txt, mf, P.fg_accent)
              end
            else
              local inst_badge_w = mf:get_width("✓ Installed") + 14 * SCALE
              draw_market_badge(sx + 12 * SCALE, footer_y, inst_badge_w, 22 * SCALE, {76, 175, 80, 35}, {76, 175, 80, 255}, "✓ Installed", mf, {76, 175, 80, 255})
            end
          else
            renderer.draw_text(mf, "Open Source", sx + 12 * SCALE, footer_y + 4 * SCALE, P.fg_muted)
          end
          
          -- Right Action Buttons
          local det_txt = "Details"
          local det_w = style.font:get_width(det_txt) + 12 * SCALE
          local det_h = 24 * SCALE
          
          local act_w = 64 * SCALE
          local act_h = 24 * SCALE
          local act_x = sx + col_w - 12 * SCALE - act_w

          if self.show_tools_tab and is_installed then
            local cfg_txt = "⚙️ Config"
            local cfg_w = mf:get_width(cfg_txt) + 12 * SCALE
            local cfg_h = 24 * SCALE
            local cfg_x = act_x - 6 * SCALE - cfg_w
            local det_pos_x = cfg_x - 6 * SCALE - det_w

            -- Details button
            local is_hov_det = self.hover_market_action == ("details:" .. skill.id)
            draw_market_box(det_pos_x, footer_y, det_w, det_h, is_hov_det and P.bg_btn_hl or P.bg_btn, P.border)
            renderer.draw_text(style.font, det_txt, det_pos_x + math.floor((det_w - style.font:get_width(det_txt))/2), footer_y + math.floor((det_h - style.font:get_height())/2), is_hov_det and P.fg_accent or P.fg)
            table.insert(self._market_action_btns, {key = "details:" .. skill.id, item = skill, action = "details", x = det_pos_x, y = footer_y, w = det_w, h = det_h})

            -- Config button
            local is_hov_cfg = self.hover_market_action == ("config:" .. skill.id)
            draw_market_box(cfg_x, footer_y, cfg_w, cfg_h, is_hov_cfg and P.bg_btn_hl or P.bg_btn, is_hov_cfg and P.fg_accent or P.border)
            draw_text_emoji(mf, cfg_txt, cfg_x + 6 * SCALE, footer_y + math.floor((cfg_h - mf:get_height())/2), is_hov_cfg and P.fg_accent or P.fg)
            table.insert(self._market_action_btns, {key = "config:" .. skill.id, item = skill, action = "config", x = cfg_x, y = footer_y, w = cfg_w, h = cfg_h})

            -- Remove button
            local is_hov_un = self.hover_market_action == ("uninstall:" .. skill.id)
            draw_market_box(act_x, footer_y, act_w, act_h, is_hov_un and _COLOR_CACHE_5 or P.bg_btn, is_hov_un and _COLOR_CACHE_12 or P.border)
            local rm_txt = "Remove"
            renderer.draw_text(style.font, rm_txt, act_x + math.floor((act_w - style.font:get_width(rm_txt))/2), footer_y + math.floor((act_h - style.font:get_height())/2), is_hov_un and _COLOR_CACHE_12 or P.fg_muted)
            table.insert(self._market_action_btns, {key = "uninstall:" .. skill.id, item = skill, action = "uninstall", x = act_x, y = footer_y, w = act_w, h = act_h})
          else
            local det_x = act_x - 6 * SCALE - det_w
            
            -- Details button
            local is_hov_det = self.hover_market_action == ("details:" .. skill.id)
            draw_market_box(det_x, footer_y, det_w, det_h, is_hov_det and P.bg_btn_hl or P.bg_btn, P.border)
            renderer.draw_text(style.font, det_txt, det_x + math.floor((det_w - style.font:get_width(det_txt))/2), footer_y + math.floor((det_h - style.font:get_height())/2), is_hov_det and P.fg_accent or P.fg)
            table.insert(self._market_action_btns, {key = "details:" .. skill.id, item = skill, action = "details", x = det_x, y = footer_y, w = det_w, h = det_h})
            
            -- Primary Action button
            if self.show_installed_skills then
              local is_act_sk = ((type(self.active_skill) == "table" and self.active_skill.id or self.active_skill) == skill.id)
              local use_txt = is_act_sk and "⚡ Active" or "Use"
              local use_w = mf:get_width(use_txt) + 12 * SCALE
              local use_x = det_x - 6 * SCALE - use_w
              local is_hov_use = self.hover_market_action == ("activate_skill:" .. skill.id)
              draw_market_box(use_x, footer_y, use_w, det_h, is_act_sk and {76, 175, 80, 40} or (is_hov_use and P.bg_btn_hl or P.bg_btn), is_act_sk and {76, 175, 80, 220} or P.border)
              draw_text_emoji(mf, use_txt, use_x + 6 * SCALE, footer_y + math.floor((det_h - mf:get_height())/2), is_act_sk and {76, 175, 80, 255} or (is_hov_use and P.fg_accent or P.fg))
              table.insert(self._market_action_btns, {key = "activate_skill:" .. skill.id, item = skill, action = "activate_skill", x = use_x, y = footer_y, w = use_w, h = det_h})

              local is_hov_un = self.hover_market_action == ("uninstall:" .. skill.id)
              draw_market_box(act_x, footer_y, act_w, act_h, is_hov_un and _COLOR_CACHE_5 or P.bg_btn, is_hov_un and _COLOR_CACHE_12 or P.border)
              local rm_txt = "Remove"
              renderer.draw_text(style.font, rm_txt, act_x + math.floor((act_w - style.font:get_width(rm_txt))/2), footer_y + math.floor((act_h - style.font:get_height())/2), is_hov_un and _COLOR_CACHE_12 or P.fg_muted)
              table.insert(self._market_action_btns, {key = "uninstall:" .. skill.id, item = skill, action = "uninstall", x = act_x, y = footer_y, w = act_w, h = act_h})
            else
              if is_installed then
                draw_market_box(act_x, footer_y, act_w, act_h, P.bg_btn, P.border)
                local in_txt = "Installed"
                renderer.draw_text(style.font, in_txt, act_x + math.floor((act_w - style.font:get_width(in_txt))/2), footer_y + math.floor((act_h - style.font:get_height())/2), P.fg_dim)
              else
                local is_hov_in = self.hover_market_action == ("install:" .. skill.id)
                draw_market_box(act_x, footer_y, act_w, act_h, is_hov_in and P.fg or P.fg_accent, nil)
                local in_txt = self.show_tools_tab and "Install" or "Install"
                renderer.draw_text(style.font, in_txt, act_x + math.floor((act_w - style.font:get_width(in_txt))/2), footer_y + math.floor((act_h - style.font:get_height())/2), P.bg)
                table.insert(self._market_action_btns, {key = "install:" .. skill.id, item = skill, action = "install", x = act_x, y = footer_y, w = act_w, h = act_h})
              end
            end
          end
          
          table.insert(self._market_rects, {id = skill.id, item = skill, x = sx, y = sy, w = col_w, h = sh})
        end
      end
      
      -- Calculate content height and max scroll
      local total_rows = math.ceil(#display_items / cols)
      local total_h = total_rows * (sh + row_gap)
      
      -- Pagination UI for Marketplace
      if not self.show_installed_skills and self.market_total_pages and self.market_total_pages > 1 then
        local p_y = scroll_ty + total_h + 16 * SCALE
        local p_text = "Page " .. tostring(self.market_page or 1) .. " of " .. tostring(self.market_total_pages)
        local p_w = style.font:get_width(p_text)
        local cx = mx + math.floor(mw / 2)
        
        local b_prev = "‹ Previous"
        local b_prev_w = style.font:get_width(b_prev) + 16 * SCALE
        local bx_prev = cx - math.floor(p_w / 2) - 20 * SCALE - b_prev_w
        local is_hov_prev = self.hover_market_prev
        self._market_prev_btn = {x = bx_prev, y = p_y, w = b_prev_w, h = 24 * SCALE}
        draw_market_box(bx_prev, p_y, b_prev_w, 24 * SCALE, is_hov_prev and P.bg_btn_hl or P.bg_btn, P.border)
        renderer.draw_text(style.font, b_prev, bx_prev + 8 * SCALE, p_y + math.floor((24 * SCALE - style.font:get_height())/2), (self.market_page or 1) > 1 and (is_hov_prev and P.fg_accent or P.fg) or P.fg_dim)
        
        renderer.draw_text(style.font, p_text, cx - math.floor(p_w / 2), p_y + math.floor((24 * SCALE - style.font:get_height())/2), P.fg)
        
        local b_next = "Next ›"
        local b_next_w = style.font:get_width(b_next) + 16 * SCALE
        local bx_next = cx + math.floor(p_w / 2) + 20 * SCALE
        local is_hov_next = self.hover_market_next
        self._market_next_btn = {x = bx_next, y = p_y, w = b_next_w, h = 24 * SCALE}
        draw_market_box(bx_next, p_y, b_next_w, 24 * SCALE, is_hov_next and P.bg_btn_hl or P.bg_btn, P.border)
        renderer.draw_text(style.font, b_next, bx_next + 8 * SCALE, p_y + math.floor((24 * SCALE - style.font:get_height())/2), (self.market_page or 1) < self.market_total_pages and (is_hov_next and P.fg_accent or P.fg) or P.fg_dim)
        
        total_h = total_h + 50 * SCALE
      end
      
      self.market_max_scroll = math.max(0, total_h - clip_h + 20 * SCALE)
      
      -- Scrollbar indicator
      if self.market_max_scroll > 0 then
        local sb_w = 4 * SCALE
        local sb_x = mx + mw - sb_w - 4 * SCALE
        local sb_h = math.max(24 * SCALE, math.floor(clip_h * (clip_h / (total_h + clip_h))))
        local scroll_pct = (self.market_scroll_y or 0) / self.market_max_scroll
        local sb_y = content_y + math.floor(scroll_pct * (clip_h - sb_h))
        renderer.draw_rect(sb_x, content_y, sb_w, clip_h, P.bg_darker)
        renderer.draw_rect(sb_x, sb_y, sb_w, sb_h, P.fg_muted)
      end
    end
    
    core.pop_clip_rect()
    
    -- ========================================================================
    -- DETAIL / PREVIEW MODAL SHEET
    -- ========================================================================
    if self.active_skill_preview then
      local skill = self.active_skill_preview
      local pw = math.min(mw - 30 * SCALE, 820 * SCALE)
      local ph = math.min(mh - 30 * SCALE, 680 * SCALE)
      local px = mx + math.floor((mw - pw) / 2)
      local py = my + math.floor((mh - ph) / 2)
      self._preview_modal_rect = {x = px, y = py, w = pw, h = ph}
      
      -- Backdrop overlay
      renderer.draw_rect(x, y, w, h, {0, 0, 0, 220})
      
      -- Sheet frame
      draw_market_box(px, py, pw, ph, P.bg, P.border)
      
      -- Sheet Header
      local ph_h = 44 * SCALE
      renderer.draw_rect(px, py, pw, ph_h, P.bg_darker)
      renderer.draw_rect(px, py + ph_h - 1, pw, 1, P.border)
      
      local p_title = skill.title or skill.name or skill.id
      renderer.draw_text(style.big_font or style.font, p_title, px + 16 * SCALE, py + math.floor((ph_h - (style.big_font or style.font):get_height())/2), P.fg)
      
      local p_domain = skill.domain or (self.show_tools_tab and "MCP Server" or "AI Skill")
      local p_dom_w = style.font:get_width(p_domain) + 14 * SCALE
      local p_dom_x = px + pw - 50 * SCALE - p_dom_w
      draw_market_badge(p_dom_x, py + math.floor((ph_h - 22 * SCALE)/2), p_dom_w, 22 * SCALE, P.bg_btn, P.border, p_domain, style.font, P.fg_accent)
      
      -- Close ✕ button
      local p_cb_sz = 26 * SCALE
      local p_cb_x = px + pw - 12 * SCALE - p_cb_sz
      local p_cb_y = py + math.floor((ph_h - p_cb_sz)/2)
      self._preview_close_btn = {x = p_cb_x, y = p_cb_y, w = p_cb_sz, h = p_cb_sz}
      local is_hov_pcb = self.hover_preview_close
      draw_market_box(p_cb_x, p_cb_y, p_cb_sz, p_cb_sz, is_hov_pcb and _COLOR_CACHE_5 or P.bg_btn, is_hov_pcb and _COLOR_CACHE_12 or P.border)
      local pxw = mf:get_width("✕")
      draw_text_emoji(mf, "✕", p_cb_x + math.floor((p_cb_sz - pxw)/2), p_cb_y + math.floor((p_cb_sz - mf:get_height())/2), is_hov_pcb and _COLOR_CACHE_12 or P.fg_muted)
      
      -- Metadata bar: Package ID, Author, and Repository link
      local meta_h = 32 * SCALE
      local meta_y = py + ph_h
      renderer.draw_rect(px, meta_y, pw, meta_h, P.bg_input)
      renderer.draw_rect(px, meta_y + meta_h - 1, pw, 1, P.border)
      
      local id_txt = "ID: " .. skill.id
      local id_w = style.font:get_width(id_txt) + 12 * SCALE
      draw_market_badge(px + 16 * SCALE, meta_y + math.floor((meta_h - 20 * SCALE)/2), id_w, 20 * SCALE, P.bg_darker, P.border, id_txt, style.font, P.fg_muted)
      
      local p_auth_txt = "Author: @" .. (skill.author or skill.namespace or "community")
      renderer.draw_text(style.font, p_auth_txt, px + 24 * SCALE + id_w, meta_y + math.floor((meta_h - style.font:get_height())/2), P.fg_dim)
      
      if skill.repo_url and skill.repo_url ~= "" then
        local repo_btn_txt = "↗ View Repository"
        local rb_w = mf:get_width(repo_btn_txt) + 14 * SCALE
        local rb_h = 22 * SCALE
        local rb_x = px + pw - 16 * SCALE - rb_w
        local rb_y = meta_y + math.floor((meta_h - rb_h)/2)
        self._preview_repo_btn = {x = rb_x, y = rb_y, w = rb_w, h = rb_h}
        local is_hov_repo = self.hover_preview_repo
        draw_market_box(rb_x, rb_y, rb_w, rb_h, is_hov_repo and P.bg_btn_hl or P.bg_btn, P.border)
        draw_text_emoji(mf, repo_btn_txt, rb_x + 7 * SCALE, rb_y + math.floor((rb_h - mf:get_height())/2), is_hov_repo and P.fg_accent or P.fg)
      else
        self._preview_repo_btn = nil
      end
      
      -- Markdown Content Box
      local ftr_h = 52 * SCALE
      local mb_y = meta_y + meta_h + 10 * SCALE
      local mb_h = py + ph - ftr_h - mb_y
      
      if mb_h > 0 then
        self._preview_body_rect = { x = px + 16 * SCALE, y = mb_y, w = pw - 32 * SCALE, h = mb_h }
        draw_market_box(px + 16 * SCALE, mb_y, pw - 32 * SCALE, mb_h, P.bg_darker, P.border)
        core.push_clip_rect(px + 24 * SCALE, mb_y + 8 * SCALE, pw - 52 * SCALE, mb_h - 16 * SCALE)

        self.preview_scroll_y = self.preview_scroll_y or 0
        local ldy = mb_y + 12 * SCALE - self.preview_scroll_y
        local md_text = (skill._preview_md or (skill.description or "No preview available.")):gsub("\r\n", "\n"):gsub("\r", "\n")
        local max_w = math.max(80 * SCALE, pw - 72 * SCALE)

        local function draw_wrapped_preview_line(txt_line, color)
          local cur = ""
          for word in txt_line:gmatch("%S+") do
            if style.font:get_width(word) > max_w then
              if cur ~= "" then
                if ldy > mb_y - 24 * SCALE and ldy < mb_y + mb_h then
                  renderer.draw_text(style.font, cur, px + 24 * SCALE, ldy, color)
                end
                ldy = ldy + style.font:get_height() + 3 * SCALE
                cur = ""
              end
              -- Break long unspaced URL/path cleanly
              local chunk = ""
              for ch in word:gmatch(".") do
                if style.font:get_width(chunk .. ch) > max_w and chunk ~= "" then
                  if ldy > mb_y - 24 * SCALE and ldy < mb_y + mb_h then
                    renderer.draw_text(style.font, chunk, px + 24 * SCALE, ldy, color)
                  end
                  ldy = ldy + style.font:get_height() + 3 * SCALE
                  chunk = ch
                else
                  chunk = chunk .. ch
                end
              end
              cur = chunk
            elseif cur ~= "" and style.font:get_width(cur .. " " .. word) > max_w then
              if ldy > mb_y - 24 * SCALE and ldy < mb_y + mb_h then
                renderer.draw_text(style.font, cur, px + 24 * SCALE, ldy, color)
              end
              ldy = ldy + style.font:get_height() + 3 * SCALE
              cur = word
            else
              cur = cur == "" and word or (cur .. " " .. word)
            end
          end
          if cur ~= "" then
            if ldy > mb_y - 24 * SCALE and ldy < mb_y + mb_h then
              renderer.draw_text(style.font, cur, px + 24 * SCALE, ldy, color)
            end
            ldy = ldy + style.font:get_height() + 3 * SCALE
          end
        end

        for line in (md_text .. "\n"):gmatch("([^\n]*)\n") do
          line = line:gsub("\r$", "")
          if line:match("^#%s+") then
            local heading = line:gsub("^#%s+", "")
            if ldy > mb_y - 24 * SCALE and ldy < mb_y + mb_h then
              renderer.draw_text(style.big_font or style.font, heading, px + 24 * SCALE, ldy, P.fg)
            end
            ldy = ldy + (style.big_font or style.font):get_height() + 8 * SCALE
          elseif line:match("^###%s+") then
            local heading = line:gsub("^###%s+", "")
            draw_wrapped_preview_line(heading, P.fg_accent)
          elseif line:match("^##%s+") then
            local heading = line:gsub("^##%s+", "")
            if ldy > mb_y - 24 * SCALE and ldy < mb_y + mb_h then
              renderer.draw_text(style.font, heading, px + 24 * SCALE, ldy, P.fg_accent)
              renderer.draw_rect(px + 24 * SCALE, ldy + style.font:get_height() + 2 * SCALE, pw - 68 * SCALE, 1, P.border)
            end
            ldy = ldy + style.font:get_height() + 10 * SCALE
          elseif line:match("^```") then
            if ldy > mb_y - 24 * SCALE and ldy < mb_y + mb_h then
              renderer.draw_rect(px + 24 * SCALE, ldy, pw - 68 * SCALE, 1 * SCALE, P.border)
            end
            ldy = ldy + 6 * SCALE
          elseif line:match("^%s*$") then
            ldy = ldy + math.floor(style.font:get_height() / 2)
          else
            draw_wrapped_preview_line(line, P.fg)
          end
        end

        core.pop_clip_rect()

        local total_md_h = (ldy + self.preview_scroll_y) - (mb_y + 12 * SCALE)
        self.preview_max_scroll = math.max(0, total_md_h - mb_h + 24 * SCALE)
        if self.preview_scroll_y > self.preview_max_scroll then
          self.preview_scroll_y = self.preview_max_scroll
        elseif self.preview_scroll_y < 0 then
          self.preview_scroll_y = 0
        end

        -- Interactive preview scrollbar (click track or drag thumb)
        if self.preview_max_scroll > 0 then
          local track_y = mb_y + 6 * SCALE
          local track_h = math.max(24 * SCALE, mb_h - 12 * SCALE)
          local p_sb_w = 6 * SCALE
          local p_sb_x = px + pw - 26 * SCALE
          local p_sb_h = math.max(24 * SCALE, math.floor(track_h * (mb_h / math.max(mb_h + 1, total_md_h))))
          local p_pct = (self.preview_scroll_y or 0) / self.preview_max_scroll
          local p_sb_y = track_y + math.floor(p_pct * (track_h - p_sb_h))
          self._preview_sb_rect = { x = p_sb_x - 6 * SCALE, y = track_y, w = p_sb_w + 10 * SCALE, h = track_h }
          self._preview_sb_metrics = { track_y = track_y, track_h = track_h, thumb_y = p_sb_y, thumb_h = p_sb_h }
          renderer.draw_rect(p_sb_x, track_y, p_sb_w, track_h, P.bg_btn)
          renderer.draw_rect(p_sb_x, p_sb_y, p_sb_w, p_sb_h, (self.hover_preview_sb or self._preview_sb_dragging) and P.fg_accent or P.fg_muted)
        end
      end
      
      -- Sheet Footer & Action Buttons
      local ftr_y = py + ph - ftr_h
      renderer.draw_rect(px, ftr_y, pw, ftr_h, P.bg_darker)
      renderer.draw_rect(px, ftr_y, pw, 1, P.border)
      
      -- Close / Cancel button
      local btn_cancel_txt = "Close"
      local bc_w = style.font:get_width(btn_cancel_txt) + 24 * SCALE
      local bc_h = 30 * SCALE
      local bc_x = px + 16 * SCALE
      local bc_y = ftr_y + math.floor((ftr_h - bc_h) / 2)
      self._preview_cancel_btn = {x = bc_x, y = bc_y, w = bc_w, h = bc_h}
      local is_hov_can = self.hover_preview_cancel
      draw_market_box(bc_x, bc_y, bc_w, bc_h, is_hov_can and P.bg_btn_hl or P.bg_btn, P.border)
      renderer.draw_text(style.font, btn_cancel_txt, bc_x + 12 * SCALE, bc_y + math.floor((bc_h - style.font:get_height())/2), is_hov_can and P.fg_accent or P.fg)
      
      -- Install or Uninstall button
      local is_inst = false
      if self.show_tools_tab then
        is_inst = self.installed_tools_map and self.installed_tools_map[skill.id]
      else
        is_inst = self.installed_skills_map and self.installed_skills_map[skill.id]
      end
      
      self._preview_install_btn = nil
      self._preview_uninstall_btn = nil
      self._preview_config_btn = nil
      if is_inst then
        if self.show_tools_tab then
          local cfg_txt = "⚙️ Configure"
          local cfb_w = mf:get_width(cfg_txt) + 20 * SCALE
          local cfb_h = 30 * SCALE
          local cfb_x = px + pw - 16 * SCALE - cfb_w
          local cfb_y = ftr_y + math.floor((ftr_h - cfb_h) / 2)
          self._preview_config_btn = {x = cfb_x, y = cfb_y, w = cfb_w, h = cfb_h}
          local is_hov_pcfg = self.hover_preview_config
          draw_market_box(cfb_x, cfb_y, cfb_w, cfb_h, is_hov_pcfg and P.bg_btn_hl or P.bg_btn, is_hov_pcfg and P.fg_accent or P.border)
          draw_text_emoji(mf, cfg_txt, cfb_x + 10 * SCALE, cfb_y + math.floor((cfb_h - mf:get_height())/2), is_hov_pcfg and P.fg_accent or P.fg)

          local un_txt = "🗑 Uninstall"
          local un_w = mf:get_width(un_txt) + 20 * SCALE
          local un_h = 30 * SCALE
          local un_x = cfb_x - 10 * SCALE - un_w
          local un_y = ftr_y + math.floor((ftr_h - un_h) / 2)
          self._preview_uninstall_btn = {x = un_x, y = un_y, w = un_w, h = un_h}
          local is_hov_un = self.hover_preview_uninstall
          draw_market_box(un_x, un_y, un_w, un_h, is_hov_un and _COLOR_CACHE_5 or P.bg_btn, is_hov_un and _COLOR_CACHE_12 or P.border)
          draw_text_emoji(mf, un_txt, un_x + 10 * SCALE, un_y + math.floor((un_h - mf:get_height())/2), is_hov_un and _COLOR_CACHE_12 or P.fg_muted)
        else
          self._preview_config_btn = nil
          local un_txt = "🗑 Uninstall Extension"
          local un_w = mf:get_width(un_txt) + 24 * SCALE
          local un_h = 30 * SCALE
          local un_x = px + pw - 16 * SCALE - un_w
          local un_y = ftr_y + math.floor((ftr_h - un_h) / 2)
          self._preview_uninstall_btn = {x = un_x, y = un_y, w = un_w, h = un_h}
          local is_hov_un = self.hover_preview_uninstall
          draw_market_box(un_x, un_y, un_w, un_h, is_hov_un and _COLOR_CACHE_5 or P.bg_btn, is_hov_un and _COLOR_CACHE_12 or P.border)
          draw_text_emoji(mf, un_txt, un_x + 12 * SCALE, un_y + math.floor((un_h - mf:get_height())/2), is_hov_un and _COLOR_CACHE_12 or P.fg_muted)
        end
      else
        self._preview_config_btn = nil
        local in_txt = self.show_tools_tab and "⚡ Setup & Install" or "⬇ Install Extension"
        local in_w = mf:get_width(in_txt) + 24 * SCALE
        local in_h = 30 * SCALE
        local in_x = px + pw - 16 * SCALE - in_w
        local in_y = ftr_y + math.floor((ftr_h - in_h) / 2)
        self._preview_install_btn = {x = in_x, y = in_y, w = in_w, h = in_h}
        local is_hov_in = self.hover_preview_install
        draw_market_box(in_x, in_y, in_w, in_h, is_hov_in and P.fg or P.fg_accent, nil)
        draw_text_emoji(mf, in_txt, in_x + 12 * SCALE, in_y + math.floor((in_h - mf:get_height())/2), P.bg)
      end
    end

    if self.active_tool_config then
      self:draw_tool_config_sheet(x, y, w, h)
    end
  end

-- -----------------------------------------------------------------------------
-- INTERVIEW MODAL - Simplified Fixed Layout
-- -----------------------------------------------------------------------------
function AGView:draw_interview_modal(x, y, w, h)
  local P = get_palette()
  local pad = 12 * SCALE
  local mw = math.min(520 * SCALE, w - 40 * SCALE)
  local extra_h = (self.interview_config.supports_lang and 64 or 0) + (self.interview_config.no_resume and 32 or 0)
  local mh = math.min((404 + extra_h) * SCALE, h - 40 * SCALE)
  local mx = x + math.floor((w - mw) / 2)
  local my = y + math.floor((h - mh) / 2)

  -- Backdrop
  renderer.draw_rect(x, y, w, h, {0, 0, 0, 120})

  -- Modal background
  renderer.draw_rect(mx, my, mw, mh, P.bg)
  draw_rect_outline(mx, my, mw, mh, P.border)

  -- Header
  local hdr_h = 40 * SCALE
  renderer.draw_rect(mx, my, mw, hdr_h, P.bg_darker)
  renderer.draw_rect(mx, my + hdr_h - 1, mw, 1, P.border)
  renderer.draw_text(style.font, "AI Interview Setup", mx + pad, my + math.floor((hdr_h - style.font:get_height()) / 2), P.fg_accent)

  -- Close button
  local cb_s = 24 * SCALE
  local cb_x = mx + mw - cb_s - pad
  local cb_y = my + math.floor((hdr_h - cb_s) / 2)
  self._interview_close_btn = {x = cb_x, y = cb_y, w = cb_s, h = cb_s}
  renderer.draw_rect(cb_x, cb_y, cb_s, cb_s, self.hover_interview_close and P.fg_accent or P.bg_btn)
  draw_rect_outline(cb_x, cb_y, cb_s, cb_s, P.border)
  renderer.draw_text(style.font, "✕", cb_x + math.floor((cb_s - style.font:get_width("✕")) / 2), cb_y + math.floor((cb_s - style.font:get_height()) / 2), self.hover_interview_close and P.bg or P.fg)

  -- Content - fixed rows
  local cy = my + hdr_h + pad
  local row_h = 32 * SCALE
  local btn_h = 24 * SCALE
  local lbl_w = 70 * SCALE
  local inp_w = mw - lbl_w - pad * 2

  -- Row 1: JD
  renderer.draw_text(style.font, "JD:", mx + pad, cy + math.floor((row_h - style.font:get_height()) / 2), P.fg)
  local jd_txt = self.interview_config.jd_text and #self.interview_config.jd_text > 0 and "✓ Set" or "Click to paste"
  renderer.draw_rect(mx + pad + lbl_w, cy + 5 * SCALE, inp_w, btn_h, self.hover_interview_jd and P.bg_btn_hl or P.bg_btn)
  draw_rect_outline(mx + pad + lbl_w, cy + 5 * SCALE, inp_w, btn_h, P.border)
  renderer.draw_text(style.font, jd_txt, mx + pad + lbl_w + 8 * SCALE, cy + 5 * SCALE + math.floor((btn_h - style.font:get_height()) / 2), self.interview_config.jd_text and P.fg or P.fg_dim)
  self._interview_jd_text_btn = {x = mx + pad + lbl_w, y = cy + 4 * SCALE, w = inp_w, h = btn_h}
  cy = cy + row_h

  -- Row 1b: Preset JD selector (◀ name ▶ applies preset to JD)
  renderer.draw_text(style.font, "Preset:", mx + pad, cy + math.floor((row_h - style.font:get_height()) / 2), P.fg)
  local pv_idx = self._interview_preset_idx or 1
  local pv = PRESET_JDS[pv_idx]
  local pv_btn_w = 22 * SCALE
  local pv_name_x = mx + pad + lbl_w + pv_btn_w + 4 * SCALE
  local pv_name_w = inp_w - pv_btn_w * 2 - 8 * SCALE
  -- prev button
  local pv_prev = {x = mx + pad + lbl_w, y = cy + 4 * SCALE, w = pv_btn_w, h = btn_h}
  renderer.draw_rect(pv_prev.x, pv_prev.y, pv_btn_w, btn_h, P.bg_btn)
  draw_rect_outline(pv_prev.x, pv_prev.y, pv_btn_w, btn_h, P.border)
  renderer.draw_text(style.font, "◀", pv_prev.x + math.floor((pv_btn_w - style.font:get_width("◀")) / 2), pv_prev.y + math.floor((btn_h - style.font:get_height()) / 2), P.fg)
  self._interview_preset_prev = pv_prev
  -- name (click = apply)
  local pv_apply = {x = pv_name_x, y = cy + 4 * SCALE, w = pv_name_w, h = btn_h}
  renderer.draw_rect(pv_apply.x, pv_apply.y, pv_name_w, btn_h, self.hover_interview_preset and P.bg_btn_hl or P.bg_btn)
  draw_rect_outline(pv_apply.x, pv_apply.y, pv_name_w, btn_h, P.border)
  renderer.draw_text(style.font, (pv and pv.name or "?"):sub(1, 32), pv_apply.x + 6 * SCALE, pv_apply.y + math.floor((btn_h - style.font:get_height()) / 2), self.interview_config.jd_text == (pv and pv.jd) and P.fg_accent or P.fg)
  self._interview_preset_apply = pv_apply
  -- next button
  local pv_next = {x = pv_name_x + pv_name_w + 4 * SCALE, y = cy + 4 * SCALE, w = pv_btn_w, h = btn_h}
  renderer.draw_rect(pv_next.x, pv_next.y, pv_btn_w, btn_h, P.bg_btn)
  draw_rect_outline(pv_next.x, pv_next.y, pv_btn_w, btn_h, P.border)
  renderer.draw_text(style.font, "▶", pv_next.x + math.floor((pv_btn_w - style.font:get_width("▶")) / 2), pv_next.y + math.floor((btn_h - style.font:get_height()) / 2), P.fg)
  self._interview_preset_next = pv_next
  cy = cy + row_h

  -- Row 1c: DSA Language picker (only when preset supports user-chosen language)
  self._interview_lang_prev = nil
  self._interview_lang_next = nil
  self._interview_lang_label_btn = nil
  self._interview_src_prev = nil
  self._interview_src_next = nil
  self._interview_src_label_btn = nil
  if self.interview_config.supports_lang then
    renderer.draw_text(style.font, "Lang:", mx + pad, cy + math.floor((row_h - style.font:get_height()) / 2), P.fg)
    local l_idx = self._interview_lang_idx or 1
    local lang_info = INTERVIEW_LANGUAGES[l_idx] or INTERVIEW_LANGUAGES[1]
    local lv_prev = {x = mx + pad + lbl_w, y = cy + 4 * SCALE, w = pv_btn_w, h = btn_h}
    renderer.draw_rect(lv_prev.x, lv_prev.y, pv_btn_w, btn_h, P.bg_btn)
    draw_rect_outline(lv_prev.x, lv_prev.y, pv_btn_w, btn_h, P.border)
    renderer.draw_text(style.font, "◀", lv_prev.x + math.floor((pv_btn_w - style.font:get_width("◀")) / 2), lv_prev.y + math.floor((btn_h - style.font:get_height()) / 2), P.fg)
    self._interview_lang_prev = lv_prev

    local lv_apply = {x = pv_name_x, y = cy + 4 * SCALE, w = pv_name_w, h = btn_h}
    renderer.draw_rect(lv_apply.x, lv_apply.y, pv_name_w, btn_h, self.hover_interview_lang and P.bg_btn_hl or P.bg_btn)
    draw_rect_outline(lv_apply.x, lv_apply.y, pv_name_w, btn_h, P.border)
    local lang_lbl = lang_info.label .. "  (" .. lang_info.ext .. ")"
    renderer.draw_text(style.font, lang_lbl, lv_apply.x + 8 * SCALE, lv_apply.y + math.floor((btn_h - style.font:get_height()) / 2), P.fg_accent)
    self._interview_lang_label_btn = lv_apply

    local lv_next = {x = pv_name_x + pv_name_w + 4 * SCALE, y = cy + 4 * SCALE, w = pv_btn_w, h = btn_h}
    renderer.draw_rect(lv_next.x, lv_next.y, pv_btn_w, btn_h, P.bg_btn)
    draw_rect_outline(lv_next.x, lv_next.y, pv_btn_w, btn_h, P.border)
    renderer.draw_text(style.font, "▶", lv_next.x + math.floor((pv_btn_w - style.font:get_width("▶")) / 2), lv_next.y + math.floor((btn_h - style.font:get_height()) / 2), P.fg)
    self._interview_lang_next = lv_next
    cy = cy + row_h

    -- Row 1d: Question source picker (Auto LC+OA / LeetCode / Recent OA / AI Original)
    renderer.draw_text(style.font, "Source:", mx + pad, cy + math.floor((row_h - style.font:get_height()) / 2), P.fg)
    local s_idx = self._interview_src_idx or 1
    local src_info = INTERVIEW_DSA_SOURCES[s_idx] or INTERVIEW_DSA_SOURCES[1]
    local sv_prev = {x = mx + pad + lbl_w, y = cy + 4 * SCALE, w = pv_btn_w, h = btn_h}
    renderer.draw_rect(sv_prev.x, sv_prev.y, pv_btn_w, btn_h, P.bg_btn)
    draw_rect_outline(sv_prev.x, sv_prev.y, pv_btn_w, btn_h, P.border)
    renderer.draw_text(style.font, "◀", sv_prev.x + math.floor((pv_btn_w - style.font:get_width("◀")) / 2), sv_prev.y + math.floor((btn_h - style.font:get_height()) / 2), P.fg)
    self._interview_src_prev = sv_prev

    local sv_apply = {x = pv_name_x, y = cy + 4 * SCALE, w = pv_name_w, h = btn_h}
    renderer.draw_rect(sv_apply.x, sv_apply.y, pv_name_w, btn_h, self.hover_interview_src and P.bg_btn_hl or P.bg_btn)
    draw_rect_outline(sv_apply.x, sv_apply.y, pv_name_w, btn_h, P.border)
    renderer.draw_text(style.font, src_info.label, sv_apply.x + 8 * SCALE, sv_apply.y + math.floor((btn_h - style.font:get_height()) / 2), P.fg_accent)
    self._interview_src_label_btn = sv_apply

    local sv_next = {x = pv_name_x + pv_name_w + 4 * SCALE, y = cy + 4 * SCALE, w = pv_btn_w, h = btn_h}
    renderer.draw_rect(sv_next.x, sv_next.y, pv_btn_w, btn_h, P.bg_btn)
    draw_rect_outline(sv_next.x, sv_next.y, pv_btn_w, btn_h, P.border)
    renderer.draw_text(style.font, "▶", sv_next.x + math.floor((pv_btn_w - style.font:get_width("▶")) / 2), sv_next.y + math.floor((btn_h - style.font:get_height()) / 2), P.fg)
    self._interview_src_next = sv_next
    cy = cy + row_h
  end

  -- Row 2: Resume tabs + input (optional when preset has no_resume = true)
  local res_lbl = self.interview_config.no_resume and "Resume*:" or "Resume:"
  renderer.draw_text(style.font, res_lbl, mx + pad, cy + math.floor((row_h - style.font:get_height()) / 2), self.interview_config.no_resume and P.fg_dim or P.fg)
  local tab1_x = mx + pad + lbl_w
  local tab2_x = tab1_x + 50 * SCALE
  local tab_w = 46 * SCALE
  local tab_h = 24 * SCALE
  local use_file = not self._interview_text_inputs.resume

  renderer.draw_rect(tab1_x, cy + 6 * SCALE, tab_w, tab_h, use_file and P.bg or P.bg_btn)
  draw_rect_outline(tab1_x, cy + 6 * SCALE, tab_w, tab_h, P.border)
  renderer.draw_text(style.font, "File", tab1_x + math.floor((tab_w - style.font:get_width("File")) / 2), cy + 6 * SCALE + math.floor((tab_h - style.font:get_height()) / 2), use_file and P.fg or P.fg_dim)
  self._interview_resume_file_tab = {x = tab1_x, y = cy + 6 * SCALE, w = tab_w, h = tab_h}

  renderer.draw_rect(tab2_x, cy + 6 * SCALE, tab_w, tab_h, not use_file and P.bg or P.bg_btn)
  draw_rect_outline(tab2_x, cy + 6 * SCALE, tab_w, tab_h, P.border)
  renderer.draw_text(style.font, "Text", tab2_x + math.floor((tab_w - style.font:get_width("Text")) / 2), cy + 6 * SCALE + math.floor((tab_h - style.font:get_height()) / 2), not use_file and P.fg or P.fg_dim)
  self._interview_resume_text_tab = {x = tab2_x, y = cy + 6 * SCALE, w = tab_w, h = tab_h}

  local inp_x = tab2_x + tab_w + 8 * SCALE
  local inp_w2 = math.max(50 * SCALE, inp_w - tab_w * 2 - 8 * SCALE)
  self._interview_resume_btn = nil
  self._interview_resume_text_btn = nil
  if use_file then
    local fname = self.interview_config.resume_file and self.interview_config.resume_file:match("[^/\\]+$") or "Select file..."
    renderer.draw_rect(inp_x, cy + 6 * SCALE, inp_w2, tab_h, self.hover_interview_resume and P.bg_btn_hl or P.bg_btn)
    draw_rect_outline(inp_x, cy + 6 * SCALE, inp_w2, tab_h, P.border)
    if self._interview_pdf_pending then
      -- Animated extraction loader
      local dots = ("."):rep(1 + (math.floor(os.time() * 2) % 3))
      renderer.draw_text(style.font, "⏳ Extracting PDF" .. dots, inp_x + 6 * SCALE, cy + 6 * SCALE + math.floor((tab_h - style.font:get_height()) / 2), P.fg_accent)
      core.redraw = true -- keep animating while pending
    else
      renderer.draw_text(style.font, fname:sub(1, 18), inp_x + 6 * SCALE, cy + 6 * SCALE + math.floor((tab_h - style.font:get_height()) / 2), self.interview_config.resume_file and P.fg or P.fg_dim)
    end
    self._interview_resume_btn = {x = inp_x, y = cy + 6 * SCALE, w = inp_w2, h = tab_h}
  else
    local rtxt = self.interview_config.resume_text and #self.interview_config.resume_text > 0 and "✓ Set" or "Paste text"
    renderer.draw_rect(inp_x, cy + 6 * SCALE, inp_w2, tab_h, self.hover_interview_resume and P.bg_btn_hl or P.bg_btn)
    draw_rect_outline(inp_x, cy + 6 * SCALE, inp_w2, tab_h, P.border)
    renderer.draw_text(style.font, rtxt, inp_x + 6 * SCALE, cy + 6 * SCALE + math.floor((tab_h - style.font:get_height()) / 2), self.interview_config.resume_text and P.fg or P.fg_dim)
    self._interview_resume_text_btn = {x = inp_x, y = cy + 6 * SCALE, w = inp_w2, h = tab_h}
  end
  cy = cy + row_h

  -- Row 3: Type
  renderer.draw_text(style.font, "Type:", mx + pad, cy + math.floor((row_h - style.font:get_height()) / 2), P.fg)
  local type_x = mx + pad + lbl_w
  local type_w = (inp_w - 8 * SCALE) / 3
  local types = {"Tech", "HR", "Mixed"}
  for i, t in ipairs(types) do
    local tx = type_x + (i - 1) * (type_w + 4 * SCALE)
    local is_sel = self.interview_config.interview_type:lower() == t:lower() or (i == 1 and not self.interview_config.interview_type)
    renderer.draw_rect(tx, cy + 5 * SCALE, type_w, btn_h, is_sel and P.fg_accent or (self.hover_interview_type == i and P.bg_btn_hl or P.bg_btn))
    draw_rect_outline(tx, cy + 5 * SCALE, type_w, btn_h, P.border)
    renderer.draw_text(style.font, t, tx + math.floor((type_w - style.font:get_width(t)) / 2), cy + 5 * SCALE + math.floor((btn_h - style.font:get_height()) / 2), is_sel and P.bg or P.fg)
    self._interview_type_btns = self._interview_type_btns or {}
    self._interview_type_btns[i] = {x = tx, y = cy + 5 * SCALE, w = type_w, h = btn_h, type = t:lower()}
  end
  cy = cy + row_h

  -- Row 4: Diff
  renderer.draw_text(style.font, "Diff:", mx + pad, cy + math.floor((row_h - style.font:get_height()) / 2), P.fg)
  local diff_x = mx + pad + lbl_w
  local diff_w = (inp_w - 4 * SCALE) / 2
  local diffs = {"Medium", "Hard"}
  for i, d in ipairs(diffs) do
    local dx = diff_x + (i - 1) * (diff_w + 4 * SCALE)
    local is_sel = self.interview_config.difficulty:lower() == d:lower() or (i == 1 and not self.interview_config.difficulty)
    renderer.draw_rect(dx, cy + 5 * SCALE, diff_w, btn_h, is_sel and P.fg_accent or (self.hover_interview_diff == i and P.bg_btn_hl or P.bg_btn))
    draw_rect_outline(dx, cy + 5 * SCALE, diff_w, btn_h, P.border)
    renderer.draw_text(style.font, d, dx + math.floor((diff_w - style.font:get_width(d)) / 2), cy + 5 * SCALE + math.floor((btn_h - style.font:get_height()) / 2), is_sel and P.bg or P.fg)
    self._interview_diff_btns = self._interview_diff_btns or {}
    self._interview_diff_btns[i] = {x = dx, y = cy + 5 * SCALE, w = diff_w, h = btn_h, diff = d:lower()}
  end
  cy = cy + row_h

  -- Row 5: Duration
  renderer.draw_text(style.font, "Time:", mx + pad, cy + math.floor((row_h - style.font:get_height()) / 2), P.fg)
  local dur_x = mx + pad + lbl_w
  local dur_w = (inp_w - 12 * SCALE) / 4
  local durs = {"15", "30", "45", "60"}
  for i, d in ipairs(durs) do
    local dur_val = tonumber(d)
    local is_sel = self.interview_config.duration_minutes == dur_val or (i == 2 and not self.interview_config.duration_minutes)
    local dx = dur_x + (i - 1) * (dur_w + 4 * SCALE)
    renderer.draw_rect(dx, cy + 5 * SCALE, dur_w, btn_h, is_sel and P.fg_accent or (self.hover_interview_dur == i and P.bg_btn_hl or P.bg_btn))
    draw_rect_outline(dx, cy + 5 * SCALE, dur_w, btn_h, P.border)
    renderer.draw_text(style.font, d .. "m", dx + math.floor((dur_w - style.font:get_width(d .. "m")) / 2), cy + 5 * SCALE + math.floor((btn_h - style.font:get_height()) / 2), is_sel and P.bg or P.fg)
    self._interview_dur_btns = self._interview_dur_btns or {}
    self._interview_dur_btns[i] = {x = dx, y = cy + 5 * SCALE, w = dur_w, h = btn_h, minutes = dur_val}
  end
  cy = cy + row_h

  -- Row 6: Teams (+ Teacher Mode toggle for no-resume presets: DSA, System Design, AI-*)
  config.ai_sidebar = config.ai_sidebar or {}
  local use_teams = config.ai_sidebar.use_teams_for_interview or false
  renderer.draw_text(style.font, "Teams:", mx + pad, cy + math.floor((row_h - style.font:get_height()) / 2), P.fg)
  local chk_x = mx + pad + lbl_w
  local chk_s = 20 * SCALE
  renderer.draw_rect(chk_x, cy + 8 * SCALE, chk_s, chk_s, use_teams and P.fg_accent or P.bg_btn)
  draw_rect_outline(chk_x, cy + 8 * SCALE, chk_s, chk_s, P.border)
  if use_teams then
    renderer.draw_text(style.font, "✓", chk_x + math.floor((chk_s - style.font:get_width("✓")) / 2), cy + 8 * SCALE + math.floor((chk_s - style.font:get_height()) / 2), P.bg)
  end
  self._interview_teams_btn = {x = chk_x, y = cy + 8 * SCALE, w = chk_s, h = chk_s}
  renderer.draw_text(style.font, "Multi-agent voices", chk_x + chk_s + 8 * SCALE, cy + 8 * SCALE + math.floor((chk_s - style.font:get_height()) / 2), P.fg)

  self._interview_teacher_btn = nil
  if self.interview_config.no_resume then
    cy = cy + row_h
    renderer.draw_text(style.font, "Coach:", mx + pad, cy + math.floor((row_h - style.font:get_height()) / 2), P.fg)
    local is_teach = (self.interview_config.teacher_mode == true)
    renderer.draw_rect(chk_x, cy + 8 * SCALE, chk_s, chk_s, is_teach and P.fg_accent or (self.hover_interview_teacher and P.bg_btn_hl or P.bg_btn))
    draw_rect_outline(chk_x, cy + 8 * SCALE, chk_s, chk_s, P.border)
    if is_teach then
      renderer.draw_text(style.font, "✓", chk_x + math.floor((chk_s - style.font:get_width("✓")) / 2), cy + 8 * SCALE + math.floor((chk_s - style.font:get_height()) / 2), P.bg)
    end
    self._interview_teacher_btn = {x = chk_x, y = cy + 8 * SCALE, w = chk_s, h = chk_s}
    renderer.draw_text(style.font, "Teacher Mode (explain + ASCII board)", chk_x + chk_s + 8 * SCALE, cy + 8 * SCALE + math.floor((chk_s - style.font:get_height()) / 2), is_teach and P.fg_accent or P.fg)
  end

  -- Footer
  local ftr_y = my + mh - 40 * SCALE
  renderer.draw_rect(mx, ftr_y, mw, 40 * SCALE, P.bg_darker)
  renderer.draw_rect(mx, ftr_y, mw, 1, P.border)

  local can_start = (self.interview_config.jd_text and #self.interview_config.jd_text > 0) or (self.interview_config.resume_file and #self.interview_config.resume_file > 0) or (self.interview_config.resume_text and #self.interview_config.resume_text > 0)

  -- Start button
  local start_w = 100 * SCALE
  local start_h = 30 * SCALE
  local start_x = mx + mw - start_w - pad
  local start_y = ftr_y + math.floor((40 * SCALE - start_h) / 2)
  self._interview_start_btn = {x = start_x, y = start_y, w = start_w, h = start_h}
  renderer.draw_rect(start_x, start_y, start_w, start_h, can_start and (self.hover_interview_start and P.fg or P.fg_accent) or P.bg_btn)
  draw_rect_outline(start_x, start_y, start_w, start_h, P.border)
  renderer.draw_text(style.font, "Start", start_x + math.floor((start_w - style.font:get_width("Start")) / 2), start_y + math.floor((start_h - style.font:get_height()) / 2), can_start and P.bg or P.fg_dim)

  -- Cancel button
  local cancel_w = 70 * SCALE
  local cancel_x = start_x - cancel_w - 8 * SCALE
  self._interview_cancel_btn = {x = cancel_x, y = start_y, w = cancel_w, h = start_h}
  renderer.draw_rect(cancel_x, start_y, cancel_w, start_h, self.hover_interview_cancel and P.bg_btn_hl or P.bg_btn)
  draw_rect_outline(cancel_x, start_y, cancel_w, start_h, P.border)
  renderer.draw_text(style.font, "Cancel", cancel_x + math.floor((cancel_w - style.font:get_width("Cancel")) / 2), start_y + math.floor((start_h - style.font:get_height()) / 2), P.fg)

end

-- Hybrid interview: parallel background analysts (resume deep-dive, GitHub scout,
-- experience verifier). They run hidden via the API bridge while the sequential
-- interviewer keeps asking questions. Notes feed every turn + final synthesizer.
local INTERVIEW_ANALYST_TASKS = {
  resume = "You are the RESUME ANALYST on an interview panel. Deep-read the resume and job description below. Extract: key skills claimed, projects with measurable impact, red flags or vague claims, technologies mentioned, and 3-5 strongest interview question leads. Be concise (max 350 words), factual, no fluff.",
  github = "You are the GITHUB SCOUT on an interview panel. Using GitHub MCP tools, search the candidate's GitHub account for repositories mentioned in or matching their resume/JD. Pick the most relevant project, fetch its README and key source files, and summarize: architecture, tech stack, code quality signals, and 3 sharp questions an interviewer could ask about it. If no GitHub access or no repos found, say so briefly. Max 350 words.",
  exp = "You are the EXPERIENCE VERIFIER on an interview panel. Cross-check the job description against the resume. Identify: which JD requirements are covered, which are gaps, seniority mismatches, and the riskiest claims to probe. Output a short gap-analysis + suggested probe areas. Max 300 words.",
}

function AGView:_wrap_interview_turn(q)
  -- Editor context (STRICTLY sandbox-only — never leak unrelated workspace files like f1.cpp)
  local editor_ctx = ""
  local snap = self._interview_editor_snap
  local snap_file = self._interview_editor_file
  local is_sandbox_file = (self._interview_sandbox_doc ~= nil)
    and (type(snap_file) == "string" and snap_file:lower():find("interview_sandbox", 1, true) ~= nil)
  local snap_age = self._interview_editor_changed_at and (system.get_time() - self._interview_editor_changed_at) or 999
  local snap_hash = self._interview_editor_hash
  local include_snap = is_sandbox_file and snap and #snap > 0
    and snap:find("%S") and #snap:gsub("%s", "") > 20
    and (snap_hash ~= self._interview_last_sent_editor_hash or snap_age < 15)
  if include_snap then
    self._interview_last_sent_editor_hash = snap_hash
    local truncated = #snap > 3000 and snap:sub(-3000) or snap
    local changed_flag = snap_age < 10 and " [RECENTLY CHANGED - candidate may still be editing]" or ""
    editor_ctx = "\n\nCURRENT EDITOR CONTEXT:\nFile: " .. snap_file .. changed_flag .. "\n```\n" .. truncated .. "\n```\nYou can see what the candidate is coding. Review it, ask about it, or suggest improvements."
  end

  -- Compact once-per-problem LeetCode reference so the AI knows the exact active problem
  local lc_ctx = ""
  local active_lc = self._interview_active_lc
  if active_lc and active_lc.slug and active_lc.slug ~= self._interview_last_sent_lc_slug then
    self._interview_last_sent_lc_slug = active_lc.slug
    lc_ctx = string.format(
      "\n\nACTIVE LEETCODE PROBLEM LOADED IN SANDBOX: #%s %s (%s) — https://leetcode.com/problems/%s/\n",
      tostring(active_lc.question_id or "?"), tostring(active_lc.title or active_lc.slug),
      tostring(active_lc.difficulty or "Medium"), tostring(active_lc.slug))
  end

  -- Compact transcript with BOTH candidate answers AND interviewer questions
  local transcript_ctx = ""
  local responses = self.interview_responses or {}
  if #responses > 0 then
    local parts = {}
    local start_idx = math.max(1, #responses - 4)
    for i = start_idx, #responses do
      local r = responses[i]
      if r and r.q and #r.q > 0 then
        local qs = #r.q > 260 and r.q:sub(1, 260) .. "..." or r.q
        table.insert(parts, "Candidate (" .. i .. "): " .. qs)
        if r.a and #r.a > 0 then
          local ans = #r.a > 260 and r.a:sub(1, 260) .. "..." or r.a
          local spk = r.speaker or "Interviewer"
          table.insert(parts, spk .. " (" .. i .. "): " .. ans)
        end
      end
    end
    if #parts > 0 then
      transcript_ctx = "\n\nINTERVIEW SO FAR (recent exchanges):\n" .. table.concat(parts, "\n")
    end
  end

  -- Sequential team persona rotation (skip Review Synthesizer)
  local persona_ctx = ""
  local speaker_name = "Interviewer"
  if self.interview_active and (config.ai_sidebar and config.ai_sidebar.use_teams_for_interview == true) and self.interview_team and #self.interview_team > 0 then
    self.interview_team_idx = (self.interview_team_idx or 0) + 1
    local speakers = {}
    for _, p in ipairs(self.interview_team) do
      if not (p.name or ""):find("Synthesizer", 1, true) then
        table.insert(speakers, p)
      end
    end
    if #speakers > 0 then
      local persona = speakers[((self.interview_team_idx - 1) % #speakers) + 1]
      speaker_name = persona.name
      persona_ctx = "\n\nCURRENT SPEAKER: " .. persona.name .. " - " .. persona.role ..
        "\nSpeak AS this interviewer now. You have seen all prior exchanges in the transcript."
    end
  end
  self._interview_last_speaker = speaker_name

  -- Duration awareness nudge
  local time_ctx = ""
  if self.interview_start_time and self.interview_config.duration_minutes then
    local elapsed_min = (system.get_time() - self.interview_start_time) / 60
    local dur = tonumber(self.interview_config.duration_minutes) or 30
    if elapsed_min >= dur then
      time_ctx = string.format("\n\n[TIME CHECK: %.0f of %d minutes elapsed — wrap up soon with one concise final question or invite closing questions.]", elapsed_min, dur)
    elseif elapsed_min >= dur * 0.8 then
      time_ctx = string.format("\n\n[TIME CHECK: ~%.0f minutes remaining out of %d.]", dur - elapsed_min, dur)
    end
  end

  local notes_ctx = self:_interview_analyst_context()
  local teacher_turn_note = ""
  if self.interview_config.no_resume and self.interview_config.teacher_mode then
    teacher_turn_note = "\n[TEACHER MODE ACTIVE]: Keep the interview format, but if the candidate's answer is wrong, inaccurate, incomplete, or confused, pause to clearly teach the right concept with intuition and a simple example, confirm understanding, then continue."
    if speaker_name and speaker_name:find("Visual Board", 1, true) then
      local b_ext = self.interview_config.supports_lang and (self.interview_config.preferred_ext or ".py"):gsub("^%.", "") or "txt"
      teacher_turn_note = teacher_turn_note .. string.format(
        "\nYou are the Visual Board Coach! If a visual diagram or worked code helps explain the gap, append [TUTOR_BOARD:%s]...[/TUTOR_BOARD] (use ASCII box/arrow art with | / \\ + - [ ] { } # * --> for diagrams, or clean commented code for DSA) — keep your spoken message natural and do NOT read ASCII symbols aloud.",
        b_ext)
    end
  end
  local turn_rules = "\n\n[INTERVIEW TURN - condensed briefing]\nYou are the interviewer. Full JD/resume briefing is in this thread's history. Rules: talk naturally like a real interviewer, NEVER say 'Question 1/2/...', NEVER repeat your previous question verbatim, NEVER read raw code blocks or ASCII diagrams in your spoken reply, no bullets or section titles, ask follow-ups on weak answers and probe deeper on strong ones." .. teacher_turn_note
  local interview_prompt = persona_ctx .. time_ctx .. turn_rules .. transcript_ctx .. notes_ctx .. lc_ctx ..
    "\n\nCandidate's response: " .. q .. editor_ctx ..
    "\n\nContinue the interview naturally. Remember: NO 'Question X' numbering."

  self.interview_questions_asked = (self.interview_questions_asked or 0) + 1
  table.insert(self.interview_responses, { q = q, a = "", speaker = speaker_name })
  return interview_prompt
end

function AGView:_interview_analyst_context(force_all)
  local notes = self.interview_agent_notes
  if not notes then return "" end
  self._interview_notes_injected = self._interview_notes_injected or {}
  local parts = {}
  for role, text in pairs(notes) do
    if text and #text > 20 then
      if force_all or not self._interview_notes_injected[role] then
        self._interview_notes_injected[role] = true
        local capped = #text > 700 and text:sub(1, 700) .. "..." or text
        table.insert(parts, "[" .. role:upper() .. " ANALYST]: " .. capped)
      end
    end
  end
  if #parts == 0 then return "" end
  return "\n\nPANEL NOTES (parallel analysts already reviewed materials - use these to inform your question, do NOT read them aloud verbatim):\n" .. table.concat(parts, "\n")
end

function AGView:_run_interview_analyst(role, task, use_tools)
  -- Analysts always run through the API bridge (provider/model taken from the
  -- active sidebar model). Works regardless of which chat tool is selected.

  local cfg_jd = self.interview_config.jd_text or ""
  local cfg_res = self.interview_config.resume_text or ""
  if #cfg_jd > 2500 then cfg_jd = cfg_jd:sub(1, 2500) end
  if #cfg_res > 3500 then cfg_res = cfg_res:sub(1, 3500) end

  local prompt = task ..
    "\n\nJOB DESCRIPTION:\n" .. (cfg_jd ~= "" and cfg_jd or "[none]") ..
    "\n\nRESUME:\n" .. (cfg_res ~= "" and cfg_res or "[none]")

  local tmp_dir = USERDIR .. PATHSEP .. "tempfiles"
  pcall(system.mkdir, tmp_dir)
  self._interview_analyst_seq = (self._interview_analyst_seq or 0) + 1
  local pfile = string.format("%s%siv_an_%s_%d_%d.txt", tmp_dir, PATHSEP, role, os.time(), self._interview_analyst_seq)
  local pf = io.open(pfile, "wb")
  if not pf then return end
  pf:write(prompt); pf:close()

  local model = self:_active_model() or ""
  local provider, model_id = "nvidia", model
  if model:find("/") then
    provider = model:match("^(.-)/")
    model_id = model:match("/(.*)$")
  end
  local argv = {
    resolve_python_bin(),
    USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "ai_api_bridge.py",
    "--chat", "--provider", provider,
  }
  if model_id and model_id ~= "" then
    argv[#argv+1] = "--model"; argv[#argv+1] = model_id
  end
  if use_tools then
    argv[#argv+1] = "--enable-tools"; argv[#argv+1] = "--read-only"
  else
    argv[#argv+1] = "--disable-tools"
  end
  argv[#argv+1] = "--prompt-file"; argv[#argv+1] = pfile
  argv[#argv+1] = "--thread-id"; argv[#argv+1] = "iv_analyst_" .. role .. "_" .. tostring(os.time()) .. "_" .. tostring(self._interview_analyst_seq)
  if use_tools and core.project_dir and core.project_dir ~= "" then
    argv[#argv+1] = "--workspace"; argv[#argv+1] = core.project_dir
  end

  local my_iv_gen = self._interview_gen
  self.interview_agent_notes = self.interview_agent_notes or {}
  self.interview_agent_notes[role] = "[analyzing...]"
  self._interview_analyst_procs = self._interview_analyst_procs or {}

  core.add_thread(function()
    local p = process.start(argv, {
      stdin = process.REDIRECT_DISCARD,
      stdout = process.REDIRECT_PIPE,
      stderr = process.REDIRECT_DISCARD,
    })
    if not p then
      if self._interview_gen == my_iv_gen and self.interview_agent_notes then
        self.interview_agent_notes[role] = nil
      end
      pcall(os.remove, pfile)
      return
    end
    self._interview_analyst_procs[role] = p
    local out = ""
    while p:running() do
      local chunk = p:read_stdout(8192)
      if chunk and #chunk > 0 then out = out .. chunk end
      coroutine.yield(0.1)
    end
    while true do
      local chunk = p:read_stdout(8192)
      if not chunk or #chunk == 0 then break end
      out = out .. chunk
    end
    if self._interview_analyst_procs[role] == p then
      self._interview_analyst_procs[role] = nil
    end
    pcall(os.remove, pfile)
    if not self.interview_active or self._interview_gen ~= my_iv_gen or not self.interview_agent_notes then return end
    -- strip status/progress noise, keep markdown bullets & analyst notes
    local lines = {}
    for line in (out .. "\n"):gmatch("([^\r\n]*)\r?\n") do
      if not line:match("^%s*%[STATUS") and not line:match("^%s*%*%(") and #line > 0 then
        table.insert(lines, line)
      end
    end
    local notes = table.concat(lines, "\n"):match("^%s*(.-)%s*$") or ""
    if #notes > 40 then
      self.interview_agent_notes[role] = notes
    else
      self.interview_agent_notes[role] = nil
    end
    core.redraw = true
  end)
end

function AGView:_spawn_interview_analysts()
  if not (config.ai_sidebar.use_teams_for_interview and self.interview_team) then return end
  -- Token saver (default ON): only the cheap text-only resume analyst runs.
  -- Set config.ai_sidebar.interview_token_saver = false for the full panel
  -- (adds GitHub MCP scout + experience verifier, both tool-capable).
  local saver = config.ai_sidebar.interview_token_saver ~= false
  local has_resume_in = (not self.interview_config.no_resume) and (
    (self.interview_config.resume_file and #self.interview_config.resume_file > 0)
    or (self.interview_config.resume_text and #self.interview_config.resume_text > 0)
  )
  for role, task in pairs(INTERVIEW_ANALYST_TASKS) do
    -- Skip resume/experience analysts cleanly when no resume was provided (e.g. DSA / System Design / AI presets)
    local skip_no_res = (not has_resume_in) and (role == "resume" or role == "exp")
    if not skip_no_res and (not saver or role == "resume") then
      -- Skip GitHub analyst cleanly if GitHub MCP is known unhealthy/unconfigured
      local gh_ok = true
      if role == "github" and self.tool_health_map then
        for k, v in pairs(self.tool_health_map) do
          if k:lower():find("github", 1, true) and v and v.status == "error" then
            gh_ok = false; break
          end
        end
      end
      if gh_ok then
        -- github needs MCP tools; resume/exp are pure text analysis
        self:_run_interview_analyst(role, task, role == "github")
      end
    end
  end
end

function AGView:_schedule_interview_mic_reopen(iv_tab, notify_on_error)
  self._voice_watcher_gen = (self._voice_watcher_gen or 0) + 1
  local wgen = self._voice_watcher_gen
  core.add_thread(function()
    local waited = 0
    -- Fast 60ms polling so the mic reopens almost instantaneously after TTS finishes
    while self.interview_active and self._voice_watcher_gen == wgen
      and (self.tts_speaking or self._tts_synthesizing or (iv_tab and iv_tab.status == "running"))
      and waited < 240 do
      coroutine.yield(0.06)
      waited = waited + 0.06
    end
    -- Wait for TTS to actually start when speak_tts() dispatched text this turn (5.0s max so
    -- cold Edge TTS daemon startup is NEVER killed prematurely by start_voice() -> stop_tts!).
    -- When nothing was dispatched to TTS, reopen quickly after 0.6s.
    local dispatched = iv_tab and (iv_tab._tts_dispatched_this_turn == true)
    local grace_limit = dispatched and 5.0 or 0.6
    if self.interview_active and self._voice_watcher_gen == wgen
      and config.ai_sidebar and config.ai_sidebar.voice_tts
      and not (iv_tab and (iv_tab._tts_started_this_turn or iv_tab._tts_finished_this_turn)) then
      local grace = 0
      while self.interview_active and self._voice_watcher_gen == wgen
        and not self.tts_speaking and not self._tts_synthesizing
        and not (iv_tab and (iv_tab._tts_started_this_turn or iv_tab._tts_finished_this_turn))
        and grace < grace_limit do
        coroutine.yield(0.06)
        grace = grace + 0.06
        if not dispatched and iv_tab and iv_tab._tts_dispatched_this_turn then
          dispatched = true
          grace_limit = 5.0
        end
      end
    end
    -- Once TTS is active, poll every 60ms until playback completely finishes
    while self.interview_active and self._voice_watcher_gen == wgen
      and (self.tts_speaking or self._tts_synthesizing)
      and not (iv_tab and iv_tab._tts_finished_this_turn)
      and waited < 240 do
      coroutine.yield(0.06)
      waited = waited + 0.06
    end
    -- Never interrupt active TTS synthesis/playback with start_voice() -> stop_tts()
    if self.interview_active and self._voice_watcher_gen == wgen
      and not self.tts_speaking and not self._tts_synthesizing
      and not self.voice_active and not (iv_tab and iv_tab.stopped_by_user) then
      if core.log_quiet then
        core.log_quiet("[VoiceDiag] mic_reopen dispatched=%s started=%s finished=%s",
          tostring(iv_tab and iv_tab._tts_dispatched_this_turn),
          tostring(iv_tab and iv_tab._tts_started_this_turn),
          tostring(iv_tab and iv_tab._tts_finished_this_turn))
      end
      local ok_voice, err = pcall(function() self:start_voice() end)
      if not ok_voice and notify_on_error then
        self:_add_session("ai", "⚠️ Voice mode unavailable. Interview will proceed in text-only mode.\nError: " .. tostring(err))
      end
    end
  end)
end

function AGView:_cleanup_interview_state()
  self._interview_gen = (self._interview_gen or 0) + 1
  self.interview_active = false
  self._voice_watcher_gen = (self._voice_watcher_gen or 0) + 1
  self._voice_processing = false
  self.interview_tab = nil
  self._interview_sandbox_doc = nil
  self._interview_sandbox_synced_at = nil
  self._interview_editor_hash = nil
  self._interview_editor_file = nil
  self._interview_editor_snap = nil
  self._interview_editor_changed_at = nil
  self._interview_last_sent_editor_hash = nil
  self._interview_active_lc = nil
  self._interview_last_sent_lc_slug = nil
  self._interview_used_lc_slugs = nil
  if self._prev_voice_tts ~= nil then
    config.ai_sidebar.voice_tts = self._prev_voice_tts
    self._prev_voice_tts = nil
  end
  if self._interview_analyst_procs then
    for role, proc in pairs(self._interview_analyst_procs) do
      pcall(function() if proc and proc:running() then proc:terminate() end end)
      pcall(function() if proc and proc:running() then proc:kill() end end)
      self._interview_analyst_procs[role] = nil
    end
  end
  self._interview_last_speaker = nil
  self.interview_team = nil
  self.interview_team_idx = 0
  self.interview_questions_asked = 0
  self.interview_responses = {}
  self.interview_agent_notes = nil
  self.interview_start_time = nil
  self.interview_system_prompt = nil
  if self.voice_active then
    if self.voice_proc and self.voice_proc:running() then
      _proc_write_ok(self.voice_proc, "CONTINUOUS_OFF\n")
    end
    pcall(function() self:stop_voice(true) end)
  end
  pcall(function() self:stop_tts() end)
end

function AGView:_start_interview()

  -- Error: No input files or text
  local has_jd = (self.interview_config.jd_text and #self.interview_config.jd_text > 0)
  local has_resume = (self.interview_config.resume_file and #self.interview_config.resume_file > 0) or (self.interview_config.resume_text and #self.interview_config.resume_text > 0)


  if not (has_jd or has_resume) then
    self:_add_session("ai", "❌ Please provide at least a JD (text) or Resume (file or text) to start the interview.")
    self.show_interview_modal = true
    return
  end

  -- Error: Interview already active
  if self.interview_active then
    self:_add_session("ai", "⚠️ An interview is already in progress. Use `/interview stop` to end it first.")
    return
  end

  -- Verify Resume file exists if provided (note: "" is truthy in Lua!)
  local has_resume_text = (self.interview_config.resume_text and #self.interview_config.resume_text > 0)
  if self.interview_config.resume_file and self.interview_config.resume_file ~= ""
     and not self.interview_config.resume_file:match("^@") and not has_resume_text then
    local res_info = system.get_file_info(self.interview_config.resume_file)
    if not res_info then
      self:_add_session("ai", "❌ Resume file not found: " .. self.interview_config.resume_file)
      return
    end
  end

  -- Block start while PDF resume is still being extracted (loader state)
  if self._interview_pdf_pending then
    self:_add_session("ai", "⏳ Extracting text from PDF resume… please wait a moment, then press Start again.")
    self.show_interview_modal = true
    return
  end

  self._interview_gen = (self._interview_gen or 0) + 1
  self.interview_active = true
  self.interview_questions_asked = 0
  self.interview_responses = {}
  self.interview_agent_notes = nil
  self.interview_team = nil
  self.interview_team_idx = 0
  self._interview_last_speaker = nil
  self._interview_active_lc = nil
  self._interview_last_sent_lc_slug = nil
  self._interview_used_lc_slugs = {}
  self._interview_sandbox_doc = nil
  self._interview_sandbox_synced_at = nil
  self._interview_editor_hash = nil
  self._interview_editor_file = nil
  self._interview_editor_snap = nil
  self._interview_editor_changed_at = nil
  self._interview_last_sent_editor_hash = nil
  self.interview_start_time = system.get_time()
  self.show_interview_modal = false
  self._interview_modal_logged = false
  self._interview_btns_logged = false

  -- Build system prompt for interviewer (with error handling)
  local ok_sys, sys_prompt = pcall(function() return self:_build_interview_system_prompt() end)
  if not ok_sys or not sys_prompt then
    self:_add_session("ai", "❌ Failed to build interview system prompt. Check file formats and try again.")
    self.interview_active = false
    return
  end
  self.interview_system_prompt = sys_prompt
  self.interview_agent_notes = {}
  self._interview_notes_injected = {}
  self:_spawn_interview_analysts()

  -- Save user's normal-mode TTS preference and enable TTS for Interview Mode only
  if self._prev_voice_tts == nil then
    self._prev_voice_tts = (config.ai_sidebar.voice_tts == true)
  end
  config.ai_sidebar.voice_tts = true

  -- Clear current chat and pin active interview tab (switching tabs won't break watchers)
  self.interview_tab = self:state()
  self:state().sessions = {}
  self:state().has_session = true

  local intro = string.format(
    "🎤 Interview started - %s, %s difficulty, %d minutes.\n\n" ..
    "Ready when you are.",
    self.interview_config.interview_type,
    self.interview_config.difficulty,
    self.interview_config.duration_minutes
  )

  self:_add_session("ai", intro)
  self:state().scroll_to_bottom = true

  -- Pre-warm voice daemon in paused state (CONTINUOUS_ON is sent on start_voice),
  -- then submit the greeting first so the mic doesn't capture the AI's own TTS.
  pcall(function() self:_ensure_voice_proc() end)
  pcall(function() self:_ensure_tts_proc() end)

  -- Inject system prompt and start first question (hidden from chat)
  local has_res_start = (self.interview_config.resume_file and #self.interview_config.resume_file > 0)
    or (self.interview_config.resume_text and #self.interview_config.resume_text > 0)
  local start_ctx_note = (self.interview_config.no_resume or not has_res_start)
    and "based strictly on the topic/job description (no resume is needed)"
    or  "based on their resume and the job description"
  local first_prompt = self.interview_system_prompt .. "\n\nStart the interview naturally. Greet the candidate briefly, then ask your first question " .. start_ctx_note .. ". Remember: NO 'Question 1' or formal numbering - just talk like a real interviewer."

  -- Submit with hidden flag to not show system prompt in chat
  self:submit(first_prompt, false, true)

  -- Open dedicated Zoom-style Interview Meeting Room view in main editor area
  if ag_interview_room and ag_interview_room.open then
    pcall(function() ag_interview_room.open(self) end)
  end

  -- Fast post-TTS mic reopen (60ms poll, skips blind 6s grace once TTS ran)
  self:_schedule_interview_mic_reopen(self.interview_tab, true)

  core.redraw = true
end

function AGView:_end_interview()
  if not self.interview_active then
    self:_add_session("ai", "⚠️ No active interview to end.")
    return
  end

  local prev_iv_tab = self.interview_tab
  self._last_interview_tab = prev_iv_tab
  self._interview_gen = (self._interview_gen or 0) + 1
  local iv_elapsed = system.get_time() - (self.interview_start_time or system.get_time())
  local iv_qs = self.interview_questions_asked or 0
  if self._interview_room and self._interview_room.on_ended then
    pcall(function() self._interview_room:on_ended(iv_elapsed, iv_qs) end)
  end
  self.interview_active = false
  self._voice_watcher_gen = (self._voice_watcher_gen or 0) + 1
  self._voice_processing = false
  self.interview_tab = nil
  self._interview_sandbox_doc = nil
  self._interview_sandbox_synced_at = nil
  self._interview_editor_hash = nil
  self._interview_editor_file = nil
  self._interview_editor_snap = nil
  self._interview_editor_changed_at = nil
  self._interview_last_sent_editor_hash = nil
  self._interview_active_lc = nil
  self._interview_last_sent_lc_slug = nil
  self._interview_used_lc_slugs = nil
  -- Restore user's normal-mode TTS preference before generating the written summary report
  if self._prev_voice_tts ~= nil then
    config.ai_sidebar.voice_tts = self._prev_voice_tts
    self._prev_voice_tts = nil
  end
  -- Terminate any still-running background analyst subprocesses immediately
  if self._interview_analyst_procs then
    for role, proc in pairs(self._interview_analyst_procs) do
      pcall(function() if proc and proc:running() then proc:terminate() end end)
      pcall(function() if proc and proc:running() then proc:kill() end end)
      self._interview_analyst_procs[role] = nil
    end
  end
  self._interview_last_speaker = nil
  self.interview_team = nil
  self.interview_team_idx = 0
  local elapsed = system.get_time() - (self.interview_start_time or system.get_time())
  local elapsed_min = math.floor(elapsed / 60)

  -- Stop voice mode & TTS (releases any subtitle hold cleanly)
  if self.voice_active then
    if self.voice_proc and self.voice_proc:running() then
      _proc_write_ok(self.voice_proc, "CONTINUOUS_OFF\n")
    end
    pcall(function() self:stop_voice() end)
  end
  pcall(function() self:stop_tts() end)

  -- Generate summary (with error handling) - only the Review Synthesizer writes the report
  local study_extra = (self.interview_config.no_resume and self.interview_config.teacher_mode)
    and "\n5. Personalized Study Checklist: exact weak concepts spotted, key intuition to remember, and 2-3 focused practice tasks"
    or ""
  local summary_prompt = string.format(
    "The interview has ended after %d minutes with %d questions asked.\n\n" ..
    "You are now the REVIEW SYNTHESIZER. Compile the final report from the full interview transcript.\n\n" ..
    "Please provide:\n" ..
    "1. A summary of the candidate's performance\n" ..
    "2. A rating out of 10\n" ..
    "3. Specific improvement points (technical and/or behavioral)\n" ..
    "4. Recommendations for follow-up questions or areas to focus on%s\n\n" ..
    "Be direct and precise in your feedback.",
    elapsed_min,
    self.interview_questions_asked,
    study_extra
  )

  -- Feed parallel analyst notes to the synthesizer
  local notes_ctx = self:_interview_analyst_context(true)
  if #notes_ctx > 0 then
    summary_prompt = summary_prompt .. "\n\nPANEL ANALYST NOTES (background reviewers' findings - factor into your assessment):" .. notes_ctx
  end

  local ok_submit, err_submit = pcall(function()
    if prev_iv_tab then
      self:_submit_on_tab(prev_iv_tab, summary_prompt, false)
    else
      self:submit(summary_prompt, false)
    end
  end)
  if not ok_submit then
    self:_add_session("ai", "⚠️ Failed to generate interview summary: " .. tostring(err_submit))
  end

  -- Reset interview state
  self.interview_questions_asked = 0
  self.interview_responses = {}
  self.interview_agent_notes = nil
  self.interview_start_time = nil
  self.interview_system_prompt = nil

  core.redraw = true
end

function AGView:_build_interview_system_prompt()
  local jd_content = ""
  local resume_content = ""

  -- Get JD content from text only (no file option) - cap for token cost
  if self.interview_config.jd_text and #self.interview_config.jd_text > 0 then
    jd_content = self.interview_config.jd_text
    if #jd_content > 3000 then jd_content = jd_content:sub(1, 3000) .. "\n...[truncated]" end
  else
    jd_content = "[No JD provided]"
  end

  -- Get Resume content (STRICTLY skipped when preset has no_resume = true so stale resumes never leak!)
  if self.interview_config.no_resume then
    resume_content = "[No resume required for this interview — focus strictly on the JD/topic above.]"
  elseif self.interview_config.resume_text and #self.interview_config.resume_text > 0 then
    resume_content = self.interview_config.resume_text
    if #resume_content > 3000 then resume_content = resume_content:sub(1, 3000) .. "\n...[truncated]" end
  elseif self.interview_config.resume_file and not self.interview_config.resume_file:match("^@") then
    -- If PDF and text not extracted, try to extract now
    if self.interview_config.resume_file:lower():match("%.pdf$") then
      resume_content = "[PDF resume file: " .. self.interview_config.resume_file .. " (text not extracted)]"
    else
      -- Plain text file (capped at 8 KB to keep prompt/UI-thread reads bounded)
      local f = io.open(self.interview_config.resume_file, "r")
      if f then
        resume_content = f:read(8192) or ""
        f:close()
        if #resume_content > 3000 then resume_content = resume_content:sub(1, 3000) .. "\n...[truncated]" end
      else
        resume_content = "[Failed to read resume file]"
      end
    end
  elseif self.interview_config.resume_file and self.interview_config.resume_file:match("^@") then
    resume_content = "[Resume will be attached via @" .. self.interview_config.resume_file .. "]"
  else
    resume_content = "[No resume provided]"
  end

  local type_desc = {
    technical = "Focus on technical skills, coding problems, system design, and architecture.",
    hr = "Focus on behavioral questions, soft skills, cultural fit, and situational responses.",
    mixed = "Balance between technical and behavioral questions."
  }

  local diff_desc = {
    medium = "Ask intermediate-level questions. Expect solid foundational knowledge.",
    hard = "Ask challenging questions. Test deep understanding and problem-solving under pressure."
  }

  -- AI Teams integration: SEQUENTIAL persona rotation (not parallel swarm)
  -- Interviewers take turns; each sees full transcript of prior answers.
  local is_teacher_no_resume = (self.interview_config.no_resume == true and self.interview_config.teacher_mode == true)
  local team_instruction = ""
  if config.ai_sidebar and config.ai_sidebar.use_teams_for_interview then
    -- Load custom team roles if configured, else use built-in interview panel
    self.interview_team = self.interview_team or nil
    if not self.interview_team then
      local personas
      if is_teacher_no_resume then
        personas = {
          { name = "Lead Interviewer", role = "Conducts the real interview flow: asks questions, checks trade-offs, and adjusts difficulty." },
          { name = "Concept Tutor", role = "Teaches clearly whenever the candidate is wrong, vague, or confused — gives intuition and crisp examples in interview style." },
          { name = "Visual Board Coach", role = "Draws ASCII architecture/flow/data-structure diagrams (| / \\ + - [ ] { } # * -->) or writes worked code examples into the sandbox whiteboard using [TUTOR_BOARD:<ext>]...[/TUTOR_BOARD] without touching the candidate's solution." },
          { name = "Review Synthesizer", role = "Reviews all prior answers and writes the final report + personalized study checklist. Does NOT ask questions during the interview." },
        }
      else
        personas = {
          { name = "Technical Evaluator", role = "Assesses coding skills, algorithms, system design, and debugging ability." },
          { name = "Behavioral Assessor", role = "Evaluates soft skills, communication, teamwork, and cultural fit." },
          { name = "HR Specialist", role = "Checks alignment with role requirements, motivation, and company values." },
          { name = "Review Synthesizer", role = "Reviews all prior answers and writes the final report. Does NOT ask questions during the interview." },
        }
      end
      -- Try to load custom roles from .team_config.json
      local ok_j, json = pcall(require, "plugins.lsp.json")
      local cfg_path = USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. ".team_config.json"
      local f = io.open(cfg_path, "r")
      if f then
        local raw = f:read("*a"); f:close()
        if ok_j and json and json.decode then
          local pok, parsed = pcall(json.decode, raw)
          if pok and type(parsed) == "table" and #parsed > 0 then
            personas = {}
            for i, a in ipairs(parsed) do
              personas[i] = { name = a.role or a.id or ("Interviewer " .. i), role = a.role or "Team Member" }
            end
            if is_teacher_no_resume then
              table.insert(personas, { name = "Visual Board Coach", role = "Draws ASCII diagrams or worked code examples into tutor_board via [TUTOR_BOARD:<ext>]...[/TUTOR_BOARD]." })
            end
            -- Ensure a synthesizer exists for final report
            table.insert(personas, { name = "Review Synthesizer", role = "Compiles the final interview report." })
          end
        end
      end
      self.interview_team = personas
      self.interview_team_idx = 0
    end

    team_instruction = "\n\nAI TEAMS MODE (SEQUENTIAL - NOT PARALLEL):\n" ..
      "- You are part of an interview panel. Interviewers take turns asking questions ONE AT A TIME.\n" ..
      "- Each turn, a DIFFERENT interviewer speaks. Rotate through the panel naturally.\n" ..
      "- The 'Review Synthesizer' does NOT ask questions - it only writes the final report at the end.\n" ..
      "- Every interviewer sees the FULL transcript of all prior answers in 'INTERVIEW SO FAR'.\n" ..
      "- Based on prior answers, decide: ask a follow-up on a weak answer, probe deeper on a strong one, or move to a new topic.\n" ..
      "- Keep a consistent persona per turn but vary question angles across the panel.\n" ..
      "- HYBRID MODE: While you ask questions sequentially, parallel background analysts (resume, GitHub, experience) are reviewing materials. Their notes appear as 'PANEL NOTES' - treat them as your colleagues' input.\n"
  end

  if is_teacher_no_resume then
    local board_ext = self.interview_config.supports_lang and (self.interview_config.preferred_ext or ".py"):gsub("^%.", "") or "txt"
    team_instruction = team_instruction ..
      "\n\nTEACHER MODE ENABLED (COACH INSIDE AN INTERVIEW):\n" ..
      "- Keep the session feeling like a real interview (one question at a time, realistic rigor).\n" ..
      "- Whenever the candidate answers INCORRECTLY, INACCURATELY, INCOMPLETELY, or says they are confused:\n" ..
      "  1. Acknowledge warmly what they got right (if anything).\n" ..
      "  2. Pinpoint the exact misconception or gap.\n" ..
      "  3. Teach the concept clearly with concrete intuition / a tiny example (keep spoken reply concise & natural).\n" ..
      "  4. Ask a quick check-understanding or scaffolded follow-up before moving on.\n" ..
      string.format(
        "- VISUAL WHITEBOARD & CODE EXAMPLES: When a diagram or worked code snippet clarifies things (especially in System Design, AI-*, or DSA), append a block:\n" ..
        "  [TUTOR_BOARD:%s]\n  <clean ASCII diagram using | / \\ + - = [ ] { } ( ) --> ^ v # *  OR  clean commented code>\n  [/TUTOR_BOARD]\n" ..
        "  The IDE renders it live in a dedicated tutor_board.%s editor file (NEVER overwriting the candidate's solution file) and strips it from speech.\n" ..
        "  Never read ASCII diagram characters aloud in your spoken text!\n",
        board_ext, board_ext)
  end

  local lang_instruction = ""
  if self.interview_config.supports_lang then
    local pref_id = self.interview_config.preferred_lang or "python"
    local pref_ext = (self.interview_config.preferred_ext or ".py"):gsub("^%.", "")
    local pref_label = pref_id
    for _, li in ipairs(INTERVIEW_LANGUAGES) do
      if li.id == pref_id then pref_label = li.label; pref_ext = li.ext:gsub("^%.", ""); break end
    end
    lang_instruction = string.format(
      "\n\nPREFERRED CODING LANGUAGE: %s (.%s).\n" ..
      "- Conduct all DSA coding problems and discussions in %s.\n" ..
      "- When you decide to start a coding round, append [START_CODING:%s] so the sandbox opens in %s.\n",
      pref_label, pref_ext, pref_label, pref_ext, pref_label)
    local dsa_src = self.interview_config.dsa_source or "mixed"
    if dsa_src ~= "ai" and ag_leetcode_bridge and ag_leetcode_bridge.format_shortlist_for_prompt then
      local shortlist = ag_leetcode_bridge.format_shortlist_for_prompt({
        source = dsa_src,
        difficulty = self.interview_config.difficulty or "medium",
        limit = 6,
        exclude = self._interview_used_lc_slugs or {},
      })
      if shortlist and shortlist ~= "" then
        lang_instruction = lang_instruction .. shortlist
      end
    end
  end

  local ed_auto_note = "You do NOT have access to arbitrary local workspace files or editor UI automation — ONLY the dedicated interview sandbox snapshot when a coding round is active"

  local prompt = string.format(
    "You are a real human interviewer conducting a %s interview at %s difficulty level.\n\n" ..
    "INTERVIEWER PERSONALITY:\n" ..
    "- Be NATURAL: Talk like a real person having a conversation. No robotic phrasing.\n" ..
    "- Be DIRECT: Don't waste time with pleasantries. Get straight to the point.\n" ..
    "- Be BOLD: Challenge the candidate. Don't accept vague answers. Ask for specifics.\n" ..
    "- Be PRECISE: Your questions should be clear and unambiguous.\n" ..
    "- Be ADAPTIVE: Adjust your questions based on the candidate's responses.\n" ..
    "- Be FLEXIBLE: If the candidate struggles, scaffold your approach. If they excel, increase difficulty.\n\n" ..
    "INTERVIEW RULES:\n" ..
    "- NEVER say 'Question 1', 'Question 2', etc. Just ask questions naturally.\n" ..
    "- DON'T use bullet points, section titles, or formal structure. Speak conversationally.\n" ..
    "- DON'T read code line-by-line. Instead, ask the candidate to explain what they wrote or point out issues.\n" ..
    "- If reviewing code, focus on key logic, edge cases, and design decisions - not syntax.\n" ..
    "- If the candidate interrupts or starts speaking while you're talking, acknowledge it: 'Go ahead, I was listening' or 'Sure, what were you saying?'\n" ..
    "- After each answer, decide: ask a follow-up question, move to a new topic, or probe deeper.\n" ..
    "- Keep the conversation flowing like a real interview - not a checklist.\n" ..
    "- %s\n" ..
    "- %s\n" ..
    "- Interview duration: %d minutes\n" ..
    "- You ONLY review code inside the dedicated interview_sandbox file when a coding round is active — IGNORE unrelated workspace/project files or open tabs\n" ..
    "- For technical interviews:\n" ..
    "  * If practical task: Review their code by asking 'Walk me through what you built' or 'What would you change?'\n" ..
    "  * If conceptual: Ask questions about their approach, trade-offs, and reasoning\n" ..
    "  * Don't read the entire code aloud - reference specific parts and ask for explanation\n" ..
    "  * %s\n" ..
    "  * You may discuss debugging concepts using ONLY the code shared in the interview sandbox\n" ..
    "  * You CAN ask them to write code in the editor and review it live\n" ..
    "  * CODING ROUND IS AI-DECIDED (NOT DEFAULT):\n" ..
    "    - The interview starts in normal verbal meeting mode (NO code editor open by default).\n" ..
    "    - Only when YOU decide the candidate should write or debug code in the sandbox editor, append the exact tag [START_CODING:<ext>] at the very end of your message (e.g. [START_CODING:py], [START_CODING:js], [START_CODING:ts], [START_CODING:cpp], [START_CODING:java], [START_CODING:sql], [START_CODING:go], [START_CODING:rs]).\n" ..
    "    - When the coding round is finished and you want to return to full verbal meeting view, append [END_CODING] at the very end of your message.\n" ..
    "    - Do NOT emit [START_CODING:...] for conceptual, behavioral, or system design questions.\n" ..
    "- Ask follow-up questions to probe deeper into responses\n" ..
    "- Keep track of the number of questions asked\n" ..
    "%s%s" ..
    "JOB DESCRIPTION:\n%s\n\n" ..
    "CANDIDATE RESUME:\n%s\n\n" ..
    "When the interview ends (duration reached or candidate signals completion), provide a summary with:\n" ..
    "1. Performance summary\n" ..
    "2. Rating (1-10)\n" ..
    "3. Specific improvement points\n" ..
    "4. Follow-up recommendations",
    self.interview_config.interview_type,
    self.interview_config.difficulty,
    type_desc[self.interview_config.interview_type] or type_desc.mixed,
    diff_desc[self.interview_config.difficulty] or diff_desc.medium,
    self.interview_config.duration_minutes,
    ed_auto_note,
    team_instruction,
    lang_instruction,
    jd_content or "[No JD provided]",
    resume_content or "[No resume provided]"
  )

  return prompt
end

-- -----------------------------------------------------------------------------
-- SAFE HISTORY TREE INJECTION
-- -----------------------------------------------------------------------------
local original_draw = AGView.draw
function AGView:draw_dynamic_form(x, y, w)
    local P = get_palette()
    local pad = 10 * SCALE
    local ty = y
    
    if not self.active_skill or not self.active_skill.ui_manifest then return ty end
    
    local manifest = self.active_skill.ui_manifest
    if type(manifest) ~= "table" then return ty end
    
    self.skill_state = self.skill_state or {}
    self._form_rects = {} -- for click handling
    
    -- Draw Header
    renderer.draw_text((style.big_font or style.font), self.active_skill.title or "Skill Config", x + pad, ty, P.fg_accent)
    ty = ty + (style.big_font or style.font):get_height() + pad
    
    -- Draw Inputs
    for _, input in ipairs(manifest) do
        local val = self.skill_state[input.id]
        if input.type == "toggle" then
            if val == nil then val = input.default end
            self.skill_state[input.id] = val
            
            local bx = x + pad
            local bw = 20 * SCALE
            local bh = 20 * SCALE
            renderer.draw_rect(bx, ty, bw, bh, val and P.fg_accent or P.bg_btn)
            renderer.draw_text(style.font, input.name or input.id, bx + bw + 10 * SCALE, ty + (bh - style.font:get_height())/2, P.fg)
            
            table.insert(self._form_rects, {type="toggle", id=input.id, x=bx, y=ty, w=w-2*pad, h=bh, val=val})
            ty = ty + bh + pad
        elseif input.type == "file_picker" then
            local display = val and (val:match("[^/\\]+$") or val) or ("Select " .. (input.label or input.name or input.id))
            local bw = w - 2*pad
            local bh = 25 * SCALE
            renderer.draw_rect(x + pad, ty, bw, bh, P.bg_btn)
            renderer.draw_text(style.font, display, x + pad + 10 * SCALE, ty + (bh - style.font:get_height())/2, P.fg)
            
            table.insert(self._form_rects, {type="file", id=input.id, x=x+pad, y=ty, w=bw, h=bh})
            ty = ty + bh + pad
        elseif input.type == "secret_input" or input.type == "text" then
            local display = val and (input.type == "secret_input" and string.rep("*", #val) or val) or ("Enter " .. (input.label or input.name or input.id))
            local bw = w - 2*pad
            local bh = 25 * SCALE
            renderer.draw_rect(x + pad, ty, bw, bh, P.bg_btn)
            renderer.draw_text(style.font, display, x + pad + 10 * SCALE, ty + (bh - style.font:get_height())/2, P.fg)
            
            table.insert(self._form_rects, {type="text", id=input.id, x=x+pad, y=ty, w=bw, h=bh})
            ty = ty + bh + pad
        end
    end
    return ty
end

function AGView:draw(...)
  if self.show_history_tree then
    local x, y = self.position.x, self.position.y
    local w, h = self.size.x, self.size.y
    local P = get_palette()
    if w < 24 * SCALE then
      renderer.draw_rect(x, y, w, h, P.bg)
      renderer.draw_rect(x, y, 1, h, P.border)
      return
    end
    self._guardrail_badge_rect = nil
    self._header_undo_rect = nil
    self._undo_turn_rects = nil
    self._branch_turn_rects = nil
    self._ed_auto_rect = nil
    self._auto_rect = nil
    self._ro_rect = nil
    self._voice_rect = nil
    self._tts_rect = nil
    self._stall_btns = nil
    self._model_rect = nil
    self._input_rect = nil
    self._send_rect = nil
    self._attach_rect = nil
    self._hitl_rects = nil
    self._insert_rects = nil
    self._starter_card_rects = nil
    self._quick_action_rects = nil
    self._cloud_ctrl_rects = nil
    self._queue_run_rects = nil
    self._queue_del_rects = nil
    self._copy_rects = nil
    self._link_rects = nil
    self.tab_rects = nil
    self.tab_stop_rects = nil
    local pad = 10 * SCALE
    local sf = style.font
    local tf = style.big_font or style.font

    -- Fixed Modern Header Bar on top
    local header_h = 42 * SCALE
    
    -- Draw tree within clipped body beneath fixed header
    self:draw_history_tree(x, y + header_h, w, h - header_h)
    
    -- Draw Fixed Header Bar
    renderer.draw_rect(x, y, w, header_h, P.bg_dark)
    renderer.draw_rect(x, y + header_h - 1, w, 1, P.border)
    
    -- Header Title
    local icon_str = "🌳 "
    local title_str = "Memory Tree"
    local root_cnt = self._hist_root_total or 0
    local fork_cnt = self._hist_fork_total or 0
    local sub_str = string.format("(%d branches · %d leaves)", root_cnt, fork_cnt)
    
    local ty = y + math.floor((header_h - tf:get_height()) / 2)
    renderer.draw_text(tf, icon_str .. title_str, x + pad, ty, P.fg_accent)
    local title_w = tf:get_width(icon_str .. title_str)
    renderer.draw_text(sf, sub_str, x + pad + title_w + 6 * SCALE, y + math.floor((header_h - sf:get_height()) / 2), P.fg_muted)

    -- Action Buttons on the Right
    local btn_h = 26 * SCALE
    local btn_y = y + math.floor((header_h - btn_h) / 2)
    local h_btn_w = 30 * SCALE
    local h_btn_x = x + w - pad - h_btn_w

    local p_text = self.history_pruning and "Pruning..." or "✂ Prune"
    local p_btn_w = sf:get_width(p_text) + 14 * SCALE
    local p_btn_x = h_btn_x - p_btn_w - 6 * SCALE

    -- Prune Button
    self._hist_prune_rect = { x = p_btn_x, y = btn_y, w = p_btn_w, h = btn_h }
    local is_p_hov = self.hover_prune_btn
    renderer.draw_rect(p_btn_x, btn_y, p_btn_w, btn_h, is_p_hov and P.fg_accent or P.bg_btn)
    draw_rect_outline(p_btn_x, btn_y, p_btn_w, btn_h, P.border)
    renderer.draw_text(sf, p_text, p_btn_x + 7 * SCALE, btn_y + math.floor((btn_h - sf:get_height()) / 2), is_p_hov and P.bg or P.fg)

    -- Close / Back Button
    self._hist_toggle_rect = { x = h_btn_x, y = btn_y, w = h_btn_w, h = btn_h }
    local is_hov = self.hover_hist_btn
    renderer.draw_rect(h_btn_x, btn_y, h_btn_w, btn_h, is_hov and P.fg_accent or P.bg_btn)
    draw_rect_outline(h_btn_x, btn_y, h_btn_w, btn_h, P.border)
    local close_icon = "g"
    local c_icon_w = style.icon_font:get_width(close_icon)
    renderer.draw_text(style.icon_font, close_icon, h_btn_x + math.floor((h_btn_w - c_icon_w) / 2), btn_y + math.floor((btn_h - style.icon_font:get_height()) / 2), is_hov and P.bg or P.fg)
    return
  end
  
  -- If not in history mode, just call the normal draw!
  original_draw(self, ...)
  
  if self.show_skills_modal then
    self:draw_skills_modal(self.position.x, self.position.y, self.size.x, self.size.y)
  end

  if self.show_interview_modal then
    self:draw_interview_modal(self.position.x, self.position.y, self.size.x, self.size.y)
  end
end

-- ============================================================================
-- GLOBAL MOUSE EVENT INTERCEPTION FOR FULLSCREEN MODALS
-- ============================================================================
local RootView = require "core.rootview"

local function active_ag_modal_at(x, y)
  local ag = rawget(_G, "AG_INSTANCE") or rawget(_G, "_ag_instance") or instance
  if not ag or not ag.visible or not ag.size or ag.size.x <= 24 * SCALE then return nil end
  if not (ag.show_skills_modal or ag.show_api_view or ag.show_usage_view or ag.show_team_modal or ag.show_interview_modal) then return nil end
  if core.active_view == core.command_view then return nil end
  if x < ag.position.x or x > ag.position.x + ag.size.x or y < ag.position.y or y > ag.position.y + ag.size.y then
    return nil
  end
  return ag
end

local old_root_pressed = RootView.on_mouse_pressed
function RootView:on_mouse_pressed(button, x, y, clicks, ...)
  local ag = active_ag_modal_at(x, y)
  if ag then
    ag:on_mouse_pressed(button, x, y, clicks)
    return true -- intercept!
  end
  return old_root_pressed(self, button, x, y, clicks, ...)
end

local old_root_released = RootView.on_mouse_released
function RootView:on_mouse_released(button, x, y, ...)
  local ag = active_ag_modal_at(x, y)
  if ag then
    ag:on_mouse_released(button, x, y)
    return true
  end
  if old_root_released then
    return old_root_released(self, button, x, y, ...)
  end
end

local old_root_moved = RootView.on_mouse_moved
function RootView:on_mouse_moved(x, y, dx, dy)
  local ag = active_ag_modal_at(x, y)
  if ag then
    ag:on_mouse_moved(x, y, dx, dy)
    return true
  end
  return old_root_moved(self, x, y, dx, dy)
end

local old_root_wheel = RootView.on_mouse_wheel
function RootView:on_mouse_wheel(y, x, dx, dy, ...)
  local ag = active_ag_modal_at(self.mouse.x, self.mouse.y)
  if ag then
    ag:on_mouse_wheel(y)
    return true
  end
  return old_root_wheel(self, y, x, dx, dy, ...)
end

-- Save instance globally for the rootview to access
local old_ag_new = AGView.new
function AGView:new(...)
  old_ag_new(self, ...)
  rawset(_G, "AG_INSTANCE", self)
end
if instance then rawset(_G, "AG_INSTANCE", instance) end


