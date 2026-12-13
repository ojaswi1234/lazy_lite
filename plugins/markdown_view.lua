-- mod-version:3
local core = require "core"
local system = require "system"

-- [AUTO-GENERATED CACHED COLORS FOR GC OPTIMIZATION]
local _COLOR_CACHE_0 = {255, 100, 100, 255}
local _COLOR_CACHE_1 = {100, 180, 255, 255}
local _ZEBRA_SRC = nil
local _ZEBRA_COL = nil
local function get_zebra_color(src)
  if not src then return nil end
  if _ZEBRA_SRC ~= src or not _ZEBRA_COL or _ZEBRA_COL[1] ~= src[1] or _ZEBRA_COL[2] ~= src[2] or _ZEBRA_COL[3] ~= src[3] then
    _ZEBRA_SRC = src
    _ZEBRA_COL = { src[1] or 40, src[2] or 44, src[3] or 52, 85 }
  end
  return _ZEBRA_COL
end
local command = require "core.command"
local keymap = require "core.keymap"
local View = require "core.view"
local DocView = require "core.docview"
local style = require "core.style"
local common = require "core.common"

local MarkdownView = View:extend()

local function is_markdown_doc(doc)
  if not doc then return false end
  local name = (doc.filename or doc.name or ""):lower()
  if name:match("%.md$") or name:match("%.markdown$") or name:match("%.mdx$") then
    return true
  end
  return doc.syntax and doc.syntax.name == "Markdown" or false
end

local function point_in_rect(x, y, r)
  return r and x >= r.x and x < r.x + r.w and y >= r.y and y < r.y + r.h
end

local ok_math_renderer, math_renderer = pcall(require, "libraries.math_renderer")
if not ok_math_renderer then math_renderer = nil end

-- ── Font Loading & Grouping (flat Font userdatas only) ──────────────────────
-- Put Segoe UI Symbol + Cambria ahead of Segoe UI Emoji so math operators,
-- arrows, Greek, sets, and super/subscripts get crisp vector outlines with
-- zero missing glyphs while keeping full color/outline emoji support.
local emoji_fonts = {}
pcall(function()
  local candidates = {}
  if PLATFORM == "Windows" then
    local windir = os.getenv("WINDIR") or "C:\\Windows"
    table.insert(candidates, windir .. "\\Fonts\\seguisym.ttf")
    table.insert(candidates, windir .. "\\Fonts\\cambria.ttc")
    table.insert(candidates, windir .. "\\Fonts\\seguiemj.ttf")
    table.insert(candidates, windir .. "\\Fonts\\arialuni.ttf")
    table.insert(candidates, USERDIR .. "/fonts/NotoEmoji-Regular.ttf")
    table.insert(candidates, USERDIR .. "/fonts/NotoColorEmoji.ttf")
  else
    table.insert(candidates, USERDIR .. "/fonts/NotoEmoji-Regular.ttf")
    for _, p in ipairs({
      "/usr/share/fonts/truetype/ancient-scripts/Symbola.ttf",
      "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
      "/usr/share/fonts/truetype/freefont/FreeSerif.ttf",
      "/System/Library/Fonts/Apple Symbols.ttf",
      "/System/Library/Fonts/Apple Color Emoji.ttc",
      "/Library/Fonts/Apple Color Emoji.ttc",
      "/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf",
      "/usr/share/fonts/noto/NotoColorEmoji.ttf",
      "/usr/share/fonts/google-noto-emoji/NotoColorEmoji.ttf",
    }) do table.insert(candidates, p) end
    table.insert(candidates, USERDIR .. "/fonts/NotoColorEmoji.ttf")
  end

  local base_sz = (style.font and style.font.get_size and style.font:get_size()) or (14 * (SCALE or 1))
  for _, path in ipairs(candidates) do
    local f = io.open(path, "rb")
    if f then
      f:close()
      local ok, fnt = pcall(renderer.font.load, path, base_sz)
      if ok and fnt then
        table.insert(emoji_fonts, fnt)
        if PLATFORM == "Windows" and #emoji_fonts >= 3 then break
        elseif PLATFORM ~= "Windows" and #emoji_fonts >= 2 then break end
      end
    end
  end
end)

local function append_flat_fonts(out, f)
  if not f then return end
  if type(f) == "table" then
    for _, sub in ipairs(f) do
      append_flat_fonts(out, sub)
    end
  else
    table.insert(out, f)
  end
end

local function group_with_emoji(base_font, extra_fonts)
  if not base_font then return style.font end
  if not extra_fonts or #extra_fonts == 0 then return base_font end
  local flat = {}
  append_flat_fonts(flat, base_font)
  for _, ef in ipairs(extra_fonts) do
    append_flat_fonts(flat, ef)
  end
  if #flat <= 1 then return base_font end
  local ok, grp = pcall(renderer.font.group, flat)
  return (ok and grp) or base_font
end

local _bold_font_cache = nil
local function load_bold_font(base_font)
  if _bold_font_cache ~= nil then
    return _bold_font_cache or base_font
  end
  local sz = (base_font and base_font.get_size and base_font:get_size()) or (14 * (SCALE or 1))
  local bold_candidates = {
    USERDIR .. "/fonts/Outfit-Bold.ttf",
    USERDIR .. "/fonts/JetBrainsMono-Bold.ttf",
    USERDIR .. "/fonts/FiraCodeiScript-Bold.ttf",
  }
  if PLATFORM == "Windows" then
    local windir = os.getenv("WINDIR") or "C:\\Windows"
    table.insert(bold_candidates, windir .. "\\Fonts\\seguisb.ttf")
    table.insert(bold_candidates, windir .. "\\Fonts\\segoeuib.ttf")
    table.insert(bold_candidates, windir .. "\\Fonts\\consolab.ttf")
  end
  for _, path in ipairs(bold_candidates) do
    local f = io.open(path, "rb")
    if f then
      f:close()
      local ok, fnt = pcall(renderer.font.load, path, sz)
      if ok and fnt then
        _bold_font_cache = group_with_emoji(fnt, emoji_fonts)
        return _bold_font_cache
      end
    end
  end
  _bold_font_cache = false
  return base_font
end

local function load_italic_font(base_font)
  if not base_font then return style.font end
  local ok_opt, fnt = pcall(function()
    if base_font.copy then
      return base_font:copy(base_font:get_size(), { smoothing = true })
    end
  end)
  return (ok_opt and fnt) and group_with_emoji(fnt, emoji_fonts) or base_font
end

local function draw_outline(x, y, w, h, color)
  renderer.draw_rect(x, y, w, 1, color)
  renderer.draw_rect(x, y + h - 1, w, 1, color)
  renderer.draw_rect(x, y, 1, h, color)
  renderer.draw_rect(x + w - 1, y, 1, h, color)
end

-- ── Constructor & View Hooks ────────────────────────────────────────────────
function MarkdownView:new(doc)
  MarkdownView.super.new(self)
  if type(doc) == "string" then
    doc = core.open_doc(doc)
  end
  self.doc = doc or require("core.doc")()
  self.is_markdown_view = true
  self.scrollable = true
  self.name = "Preview: " .. (self.doc.filename or self.doc.name or "Untitled")
  self.scroll = { x = 0, y = 0, to = { x = 0, y = 0 } }
  self.max_scroll = { x = 0, y = 0 }
  self._content_h = 0
  self.links = {}
  self.buttons = {}
  self.floating_buttons = {}
  self.hovered_btn_id = nil
  self.hovered_link_url = nil
  self.anchors = {}
  self.image_cache = {}
  self.image_scales = {}
  self._image_version = 0
  self._ui_version = 0
  self.details_open = {}
  self.collapsed_headings = {}
  self.table_sorts = {}
  self.zoom_timer = {}
  self.copy_flash_id = nil
  self.copy_flash_until = 0

  local normal_base = style.font
  local base_size = (normal_base and normal_base.get_size and normal_base:get_size()) or (14 * (SCALE or 1))
  local normal_font = group_with_emoji(normal_base, emoji_fonts)
  local bold_font = load_bold_font(normal_font)
  local italic_font = load_italic_font(normal_base)
  local code_font = group_with_emoji(style.code_font or normal_base, emoji_fonts)

  local function scaled_heading(mult)
    local h_f = nil
    pcall(function()
      if normal_base and normal_base.copy then
        h_f = normal_base:copy(math.max(10, math.floor(base_size * mult)))
      end
    end)
    if not h_f then h_f = bold_font or normal_font end
    return group_with_emoji(h_f, emoji_fonts)
  end

  self.fonts = {
    normal = normal_font,
    bold   = bold_font,
    italic = italic_font,
    code   = code_font,
    h1     = scaled_heading(1.85),
    h2     = scaled_heading(1.48),
    h3     = scaled_heading(1.24),
    h4     = scaled_heading(1.12),
    h5     = scaled_heading(1.04),
    h6     = bold_font,
    small  = scaled_heading(0.86),
  }
end

function MarkdownView:set_target_size(axis, value)
  return false
end

MarkdownView.try_close = DocView.try_close

function MarkdownView:get_name()
  local cur_name = self.doc and (self.doc.get_name and self.doc:get_name() or self.doc.filename or self.doc.name) or "Untitled"
  return "Preview: " .. cur_name
end

function MarkdownView:get_scrollable_size()
  return (self._content_h or 0) + (style.padding and style.padding.y or 10) * 2
end

function MarkdownView:get_h_scrollable_size()
  return (self.size and self.size.x or 0) + (self.max_scroll and self.max_scroll.x or 0)
end

-- ── Text Decoding & Inline Markdown Parser ──────────────────────────────────
local ENTITY_MAP = {
  amp = "&", lt = "<", gt = ">", quot = '"', apos = "'",
  nbsp = " ", mdash = "—", ndash = "–", hellip = "…",
  rarr = "→", larr = "←", uarr = "↑", darr = "↓",
  check = "✓", cross = "✗", copy = "©", reg = "®", trade = "™",
}

local function decode_html_entities(s)
  if not s or not s:find("&", 1, true) then return s end
  s = s:gsub("&#(%d+);", function(n)
    local cp = tonumber(n)
    if cp and cp >= 32 and cp <= 126 then return string.char(cp) end
    if cp and utf8 and utf8.char then
      local ok, ch = pcall(utf8.char, cp)
      if ok and ch then return ch end
    end
    return ""
  end)
  s = s:gsub("&([%a]+);", function(name)
    return ENTITY_MAP[name:lower()] or ("&" .. name .. ";")
  end)
  return s
end

local function slugify_heading(text)
  local s = (text or ""):lower()
  s = s:gsub("`", ""):gsub("%*%*", ""):gsub("__", "")
  s = s:gsub("%[([^%]]+)%]%([^%)]+%)", "%1")
  s = s:gsub("[^%w%s%-]", ""):gsub("%s+", "-"):gsub("%-+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
  return s
end

-- Parse inline markdown into typed segments:
-- { text=..., type="normal"|"bold"|"italic"|"bold_italic"|"strike"|"code"|"link"|"code_link", url=... }
local function parse_inline_segments(raw_text)
  local segments = {}
  local compiled = (math_renderer and math_renderer.compile_markdown_text)
    and math_renderer.compile_markdown_text(raw_text or "")
    or (raw_text or "")
  local text = decode_html_entities(compiled)
  if text == "" then return segments end

  -- Protect backslash escapes before scanning delimiters
  local escaped_chars = {}
  text = text:gsub("\\([\\`*_{}%[%]%(%)#+%-.!|~>])", function(ch)
    table.insert(escaped_chars, ch)
    return "\002" .. tostring(#escaped_chars) .. "\003"
  end)

  local function unescape_str(s)
    return (s:gsub("\002(%d+)\003", function(idx)
      return escaped_chars[tonumber(idx)] or ""
    end))
  end

  local function emit(txt, stype, url)
    if not txt or txt == "" then return end
    local clean = unescape_str(txt)
    if clean ~= "" then
      table.insert(segments, { text = clean, type = stype or "normal", url = url })
    end
  end

  local function strip_wrapping_style(inner)
    -- Allow [**bold**](url) or [`code`](url) cleanly
    local code_inner = inner:match("^`(.+)`$")
    if code_inner then return code_inner, "code_link" end
    local bold_inner = inner:match("^%*%*(.+)%*%*$") or inner:match("^__(.+)__$")
    if bold_inner then return bold_inner, "link" end
    return inner, "link"
  end

  local pos = 1
  local n = #text
  while pos <= n do
    local best_s = math.huge
    local best_e = nil
    local best_kind = nil
    local cap1, cap2 = nil, nil

    local function consider(kind, s, e, c1, c2)
      if s and s < best_s then
        best_s, best_e, best_kind, cap1, cap2 = s, e, kind, c1, c2
      end
    end

    -- 1. Double-backtick and single-backtick inline code (highest priority)
    local cs2, ce2, cc2 = text:find("``%s*(.-)%s*``", pos)
    if cs2 and cc2 ~= "" then consider("code", cs2, ce2, cc2) end
    local cs1, ce1, cc1 = text:find("`([^`\n]+)`", pos)
    if cs1 then consider("code", cs1, ce1, cc1) end

    -- 2. Inline markdown images ![alt](url) -> render readable link badge inline
    local ims, ime, ima, imu = text:find("!%[([^%]]*)%]%(([^%)\n]+)%)", pos)
    if ims then
      local clean_u = (imu:match('^([^%s"]+)') or imu)
      local lbl = (ima ~= "" and ("[img: " .. ima .. "]") or "[image]")
      consider("link", ims, ime, lbl, clean_u)
    end

    -- 3. Markdown links [label](url "title")
    local ls, le, l_lbl, l_url = text:find("%[([^%]\n]+)%]%(([^%)\n]+)%)", pos)
    if ls then
      local clean_u = (l_url:match('^%s*<([^>]+)>') or l_url:match('^%s*([^%s"]+)') or l_url):match("^%s*(.-)%s*$")
      local clean_l, ltype = strip_wrapping_style(l_lbl)
      consider(ltype, ls, le, clean_l, clean_u)
    end

    -- 4. Autolinks <https://...>
    local as, ae, au = text:find("<(https?://[^>%s]+)>", pos)
    if as then consider("link", as, ae, au, au) end

    -- 5. Bold + Italic (***text*** or ___text___)
    local bis1, bie1, bic1 = text:find("%*%*%*([^%*\n]-)%*%*%*", pos)
    if bis1 and bic1 ~= "" then consider("bold_italic", bis1, bie1, bic1) end
    local bis2, bie2, bic2 = text:find("___([^_\n]-)___", pos)
    if bis2 and bic2 ~= "" then consider("bold_italic", bis2, bie2, bic2) end

    -- 6. Bold (**text** or __text__)
    local bs1, be1, bc1 = text:find("%*%*([^\n]-)%*%*", pos)
    if bs1 and bc1 ~= "" and bc1:sub(1, 1) ~= " " then consider("bold", bs1, be1, bc1) end
    local bs2, be2, bc2 = text:find("__([^\n]-)__", pos)
    if bs2 and bc2 ~= "" and bc2:sub(1, 1) ~= " " then consider("bold", bs2, be2, bc2) end

    -- 7. Italic (*text* or word-bounded _text_)
    local is1, ie1, ic1 = text:find("%*([^%*\n]+)%*", pos)
    if is1 and ic1 ~= "" and not ic1:match("^%s") and not ic1:match("%s$") then
      consider("italic", is1, ie1, ic1)
    end
    local is2, ie2, ic2 = text:find("_([^_\n]+)_", pos)
    if is2 and ic2 ~= "" and not ic2:match("^%s") and not ic2:match("%s$") then
      local prev_ch = (is2 > 1) and text:sub(is2 - 1, is2 - 1) or ""
      local next_ch = (ie2 < n) and text:sub(ie2 + 1, ie2 + 1) or ""
      if not prev_ch:match("[%w]") and not next_ch:match("[%w]") then
        consider("italic", is2, ie2, ic2)
      end
    end

    -- 8. Strikethrough ~~text~~
    local ss, se, sc = text:find("~~([^~\n]+)~~", pos)
    if ss and sc ~= "" then consider("strike", ss, se, sc) end

    -- 9. Bare URLs
    local us, ue = text:find("https?://[%w%-_%.~:/?#%[%]@!$&'*+,;=%%]+", pos)
    if us then
      local raw_u = text:sub(us, ue)
      local trimmed_u = raw_u:gsub("[.,;:!?%)]+$", "")
      if #trimmed_u > 8 then
        ue = us + #trimmed_u - 1
        consider("link", us, ue, trimmed_u, trimmed_u)
      end
    end

    -- 10. GitHub repo#123, #123, @user (only outside URLs)
    local rs, re_, repo_p, rnum = text:find("([%w_%-]+/[%w_%-]+)#(%d+)", pos)
    if rs then
      local prev_ch = (rs > 1) and text:sub(rs - 1, rs - 1) or ""
      if not prev_ch:match("[%w/:]") then
        consider("link", rs, re_, repo_p .. "#" .. rnum, "https://github.com/" .. repo_p .. "/issues/" .. rnum)
      end
    end

    local ms, me, m_user = text:find("@([%w_%-]+)", pos)
    if ms then
      local prev_ch = (ms > 1) and text:sub(ms - 1, ms - 1) or ""
      if not prev_ch:match("[%w%.]") then
        consider("link", ms, me, "@" .. m_user, "https://github.com/" .. m_user)
      end
    end

    local is_num, ie_num, i_digits = text:find("#(%d+)", pos)
    if is_num then
      local prev_ch = (is_num > 1) and text:sub(is_num - 1, is_num - 1) or ""
      if not prev_ch:match("[%w/&#]") then
        consider("link", is_num, ie_num, "#" .. i_digits, "gh:" .. i_digits)
      end
    end

    if not best_kind then
      emit(text:sub(pos), "normal")
      break
    end

    if best_s > pos then
      emit(text:sub(pos, best_s - 1), "normal")
    end
    emit(cap1, best_kind, cap2)
    pos = best_e + 1
  end

  return segments
end

-- Word-aware wrapping for styled inline runs across arbitrary fonts & widths
local function wrap_styled_segments(segments, fonts_tbl, base_font, max_w, force_type)
  max_w = math.max(18 * (SCALE or 1), max_w or 100)
  local sc = SCALE or 1
  local extra_pad_const = math.floor(4 * sc)
  local default_f = base_font or fonts_tbl.normal

  local function font_for(t)
    if t == "code" or t == "code_link" then return fonts_tbl.code end
    if force_type == "heading" then return default_f end
    if t == "bold" or t == "bold_italic" then return fonts_tbl.bold or default_f end
    if t == "italic" then return fonts_tbl.italic or default_f end
    return default_f
  end

  -- Split on explicit \n first
  local sublines = { {} }
  for _, seg in ipairs(segments or {}) do
    local first = true
    for part in ((seg.text or "") .. "\n"):gmatch("([^\n]*)\n") do
      if not first then table.insert(sublines, {}) end
      first = false
      if part ~= "" then
        table.insert(sublines[#sublines], { text = part, type = seg.type, url = seg.url })
      end
    end
  end

  local wrapped_lines = {}
  for _, sub in ipairs(sublines) do
    local tokens = {}
    for _, seg in ipairs(sub) do
      local f = font_for(seg.type)
      local is_code = (seg.type == "code" or seg.type == "code_link")
      local epad = is_code and extra_pad_const or 0
      if is_code then
        table.insert(tokens, {
          word = seg.text, type = seg.type, font = f,
          w = f:get_width(seg.text) + epad, extra_pad = epad,
          is_ws = false, url = seg.url,
        })
      else
        local lead = seg.text:match("^(%s+)")
        if lead then
          table.insert(tokens, {
            word = lead, type = seg.type, font = f,
            w = f:get_width(lead), extra_pad = 0, is_ws = true, url = seg.url,
          })
        end
        for word in seg.text:gmatch("%S+%s*") do
          table.insert(tokens, {
            word = word, type = seg.type, font = f,
            w = f:get_width(word), extra_pad = 0, is_ws = false, url = seg.url,
          })
        end
      end
    end

    local lines = {}
    local cur_line = {}
    local cur_w = 0
    for _, tok in ipairs(tokens) do
      local f = tok.font
      if tok.w > max_w then
        if cur_w > 0 then
          table.insert(lines, cur_line)
          cur_line = {}
          cur_w = 0
        end
        local chunk = ""
        for ch in tok.word:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
          if f:get_width(chunk .. ch) + tok.extra_pad > max_w then
            if #chunk > 0 then
              local cw = f:get_width(chunk) + tok.extra_pad
              table.insert(lines, { { text = chunk, type = tok.type, font = f, width = cw, extra_pad = tok.extra_pad, url = tok.url } })
            end
            chunk = ch
          else
            chunk = chunk .. ch
          end
        end
        if #chunk > 0 then
          local cw = f:get_width(chunk) + tok.extra_pad
          table.insert(cur_line, { text = chunk, type = tok.type, font = f, width = cw, extra_pad = tok.extra_pad, url = tok.url })
          cur_w = cw
        end
      else
        if cur_w + tok.w > max_w and cur_w > 0 then
          table.insert(lines, cur_line)
          cur_line = {}
          cur_w = 0
          if tok.is_ws then goto continue_tok end
        end
        if not (cur_w == 0 and #lines > 0 and tok.is_ws) then
          table.insert(cur_line, { text = tok.word, type = tok.type, font = f, width = tok.w, extra_pad = tok.extra_pad, url = tok.url })
          cur_w = cur_w + tok.w
        end
      end
      ::continue_tok::
    end
    if #cur_line > 0 then table.insert(lines, cur_line) end

    if #lines == 0 then
      table.insert(wrapped_lines, { tokens = {}, width = 0 })
    else
      for _, ln in ipairs(lines) do
        local lw = 0
        for ti, tok in ipairs(ln) do
          if ti == #ln and tok.text then
            local trimmed = tok.text:gsub("%s+$", "")
            if trimmed ~= tok.text then
              tok.text = trimmed
              tok.width = tok.font:get_width(trimmed) + (tok.extra_pad or 0)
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

-- ── Elastic Multi-Line GFM Pipe Table Parser & Layout Engine ────────────────
local function split_table_row(line)
  local inner = (line or ""):gsub("\\|", "\001")
  inner = inner:match("^%s*(.-)%s*$") or ""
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

local function is_table_separator_row(cells)
  if not cells or #cells == 0 then return false, {} end
  local aligns = {}
  local has_dash = false
  for ci, cell in ipairs(cells) do
    local c = (cell or ""):match("^%s*(.-)%s*$") or ""
    if c == "" then
      aligns[ci] = "left"
    elseif c:match("^:?%-+:?$") then
      has_dash = true
      local l = (c:sub(1, 1) == ":")
      local r = (c:sub(-1) == ":")
      aligns[ci] = (l and r and "center") or (r and "right") or "left"
    else
      return false, {}
    end
  end
  return has_dash, aligns
end

local function layout_md_table(blk, fonts, max_w)
  local num_cols = #blk.headers
  if num_cols == 0 then return end
  local sc = SCALE or 1
  local pad_x = blk.pad_x or math.floor(10 * sc)
  local avail_w = math.max(math.floor(100 * sc), math.floor(max_w))
  local nat_cols = blk._nat_col_widths
  local nat_total = blk._nat_total_w or 0

  blk.col_widths = {}
  for c = 1, num_cols do blk.col_widths[c] = nat_cols[c] end

  if nat_total > 0 and nat_total <= avail_w then
    local diff = avail_w - nat_total
    for c = 1, num_cols do
      blk.col_widths[c] = blk.col_widths[c] + math.floor(diff * (nat_cols[c] / nat_total))
    end
    local sum = 0
    for c = 1, num_cols do sum = sum + blk.col_widths[c] end
    if sum < avail_w then
      blk.col_widths[num_cols] = blk.col_widths[num_cols] + (avail_w - sum)
    end
  elseif nat_total > avail_w and nat_total > 0 then
    local hard_min = math.max(math.floor(24 * sc), math.min(math.floor(48 * sc), math.floor(avail_w / num_cols * 0.65)))
    local fixed = {}
    local rem_w = avail_w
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
          local target_min = math.min(nat_cols[c], hard_min)
          if math.floor(nat_cols[c] * ratio) <= target_min then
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
    if sum > avail_w then
      local excess = sum - avail_w
      local guard = 0
      while excess > 0 and guard < 200 do
        guard = guard + 1
        local best_c = 1
        for c = 2, num_cols do
          if blk.col_widths[c] > blk.col_widths[best_c] then best_c = c end
        end
        local floor_c = (guard > num_cols) and math.floor(12 * sc) or hard_min
        local take = math.min(excess, math.max(1, blk.col_widths[best_c] - floor_c))
        blk.col_widths[best_c] = blk.col_widths[best_c] - take
        excess = excess - take
      end
    elseif sum < avail_w then
      blk.col_widths[num_cols] = blk.col_widths[num_cols] + (avail_w - sum)
    end
  end

  local tw = 0
  for c = 1, num_cols do tw = tw + blk.col_widths[c] end
  blk.total_w = tw

  local hdr_lh = math.floor(fonts.bold:get_height() + 4 * sc)
  local row_lh = math.floor(fonts.normal:get_height() + 4 * sc)
  local v_pad = math.floor(6 * sc)

  blk.wrapped_headers = {}
  local max_hdr_lines = 1
  for c = 1, num_cols do
    local inner_w = math.max(16 * sc, blk.col_widths[c] - 2 * pad_x)
    local wl = wrap_styled_segments(blk.parsed_headers[c], fonts, fonts.bold, inner_w)
    blk.wrapped_headers[c] = wl
    if #wl > max_hdr_lines then max_hdr_lines = #wl end
  end
  blk.hdr_lh = hdr_lh
  blk.v_pad = v_pad
  blk.hdr_h = math.max(math.floor(fonts.bold:get_height() + 14 * sc), max_hdr_lines * hdr_lh + 2 * v_pad)

  blk.wrapped_rows = {}
  blk.row_heights = {}
  blk.row_offsets = {}
  blk.row_lh = row_lh
  local cur_y = 0
  for r_idx, row_segs in ipairs(blk.parsed_rows) do
    local wrow = {}
    local max_r_lines = 1
    for c = 1, num_cols do
      local inner_w = math.max(16 * sc, blk.col_widths[c] - 2 * pad_x)
      local wl = wrap_styled_segments(row_segs[c], fonts, fonts.normal, inner_w)
      wrow[c] = wl
      if #wl > max_r_lines then max_r_lines = #wl end
    end
    local rh = math.max(math.floor(fonts.normal:get_height() + 12 * sc), max_r_lines * row_lh + 2 * v_pad)
    blk.wrapped_rows[r_idx] = wrow
    blk.row_heights[r_idx] = rh
    blk.row_offsets[r_idx] = cur_y
    cur_y = cur_y + rh
  end
  blk.h = blk.hdr_h + cur_y + math.floor(12 * sc)
end

local function build_md_table(raw_lines, fonts, max_w, sort_spec, start_line)
  local all_rows = {}
  for _, l in ipairs(raw_lines) do
    table.insert(all_rows, split_table_row(l))
  end
  if #all_rows == 0 then return nil end

  local headers = { table.unpack(all_rows[1]) }
  local num_cols = #headers
  if num_cols == 0 then return nil end

  local aligns = {}
  local data_start = 2
  if #all_rows >= 2 then
    local ok_sep, sep_aligns = is_table_separator_row(all_rows[2])
    if ok_sep then
      aligns = sep_aligns
      data_start = 3
    end
  end
  for c = 1, num_cols do
    if not aligns[c] then aligns[c] = "left" end
  end

  local data_rows = {}
  for i = data_start, #all_rows do
    table.insert(data_rows, { row = all_rows[i], orig_idx = i })
  end
  local sort_col = sort_spec and sort_spec.col
  local sort_dir = sort_spec and sort_spec.dir
  if sort_col and (sort_dir == "asc" or sort_dir == "desc") and sort_col >= 1 and sort_col <= num_cols then
    table.sort(data_rows, function(a, b)
      local va = tostring((a.row and a.row[sort_col]) or "")
      local vb = tostring((b.row and b.row[sort_col]) or "")
      local na, nb = tonumber(va), tonumber(vb)
      if na and nb then
        if na ~= nb then
          return (sort_dir == "asc") and (na < nb) or (na > nb)
        end
      else
        local la, lb = va:lower(), vb:lower()
        if la ~= lb then
          return (sort_dir == "asc") and (la < lb) or (la > lb)
        end
      end
      return a.orig_idx < b.orig_idx
    end)
    headers[sort_col] = headers[sort_col] .. (sort_dir == "asc" and " ▲" or " ▼")
  end

  local function measure_segs(segs, default_f)
    local best, cur = 0, 0
    for _, s in ipairs(segs) do
      local f = (s.type == "code" or s.type == "code_link") and fonts.code or default_f
      for part in ((s.text or "") .. "\n"):gmatch("([^\n]*)\n") do
        cur = cur + f:get_width(part)
        if (s.text or ""):find("\n") then
          if cur > best then best = cur end
          cur = 0
        end
      end
    end
    if cur > best then best = cur end
    return best
  end

  local sc = SCALE or 1
  local pad_x = math.floor(10 * sc)
  local nat_cols = {}
  local parsed_headers = {}
  for c = 1, num_cols do
    local segs = parse_inline_segments(headers[c])
    parsed_headers[c] = segs
    nat_cols[c] = measure_segs(segs, fonts.bold) + 2 * pad_x
  end

  local parsed_rows = {}
  for _, dr in ipairs(data_rows) do
    local r = dr.row
    local r_segs = {}
    for c = 1, num_cols do
      local segs = parse_inline_segments(r[c] or "")
      r_segs[c] = segs
      nat_cols[c] = math.max(nat_cols[c], measure_segs(segs, fonts.normal) + 2 * pad_x)
    end
    table.insert(parsed_rows, r_segs)
  end

  local nat_total = 0
  for c = 1, num_cols do nat_total = nat_total + nat_cols[c] end

  local blk = {
    type = "table",
    source_line = start_line,
    sort_col = sort_col,
    sort_dir = sort_dir,
    headers = headers,
    parsed_headers = parsed_headers,
    parsed_rows = parsed_rows,
    aligns = aligns,
    pad_x = pad_x,
    _nat_col_widths = nat_cols,
    _nat_total_w = nat_total,
    raw_text = table.concat(raw_lines, "\n"),
  }
  layout_md_table(blk, fonts, max_w)
  return blk
end

-- ── AST Compiler & Pre-Layout Engine ────────────────────────────────────────
local function is_hr_line(s)
  local compact = (s or ""):gsub("%s+", "")
  return compact:match("^%-%-%-+$") or compact:match("^%*%*%*+$") or compact:match("^___+$")
end

function MarkdownView:_parse_blocks_range(lines, i_start, i_end, fonts, cw, blocks, indent_lvl)
  local sc = SCALE or 1
  local i = i_start
  local in_html_comment = false
  local para_buf = {}

  local function flush_paragraph()
    if #para_buf == 0 then return end
    local joined = {}
    for _, pl in ipairs(para_buf) do
      if pl:match("  $") or pl:match("\\$") then
        table.insert(joined, (pl:gsub("[ \\]+$", "")) .. "\n")
      else
        table.insert(joined, pl .. " ")
      end
    end
    local ptext = table.concat(joined):gsub("<[bB][rR]%s*/?>", "\n"):gsub("%s+$", "")
    if ptext ~= "" then
      table.insert(blocks, { type = "paragraph", text = ptext, details_indent = indent_lvl or 0 })
    end
    para_buf = {}
  end

  while i <= i_end do
    local line = lines[i]

    if in_html_comment then
      local c_end = line:find("-->", 1, true)
      if c_end then
        in_html_comment = false
        line = line:sub(c_end + 3)
        if line:match("^%s*$") then
          i = i + 1
          goto next_line
        end
      else
        i = i + 1
        goto next_line
      end
    end

    if line:find("<!--", 1, true) then
      line = line:gsub("<!%-%-.-%-%->", "")
      local open_pos = line:find("<!--", 1, true)
      if open_pos then
        line = line:sub(1, open_pos - 1)
        in_html_comment = true
      end
      if line:match("^%s*$") then
        flush_paragraph()
        i = i + 1
        goto next_line
      end
    end

    -- Collapsible HTML <details> / <summary> accordion
    local det_attrs, det_rest = line:match("^%s*<[dD][eE][tT][aA][iI][lL][sS]([^>]*)>(.*)$")
    if det_attrs then
      flush_paragraph()
      local start_ln = i
      local default_open = det_attrs:lower():find("%f[%a]open%f[%A]") ~= nil
      local summary_text = det_rest:match("<[sS][uU][mM][mM][aA][rR][yY][^>]*>(.-)</[sS][uU][mM][mM][aA][rR][yY]>")
      local inner_start = i + 1
      local inner_end = i_end
      local close_ln = nil

      if det_rest:find("</[dD][eE][tT][aA][iI][lL][sS]>", 1, false) then
        close_ln = i
        inner_end = i - 1
      else
        local depth = 1
        local scan_fence = nil
        local j = i + 1
        while j <= i_end do
          local sl = lines[j]
          local _, fc, fl = sl:match("^(%s*)([`~])([`~]*)")
          if fc and (1 + #fl) >= 3 then
            if scan_fence == fc then scan_fence = nil elseif not scan_fence then scan_fence = fc end
          elseif not scan_fence then
            if sl:match("^%s*<[dD][eE][tT][aA][iI][lL][sS][^>]*>") then
              depth = depth + 1
            elseif sl:match("</[dD][eE][tT][aA][iI][lL][sS]>") then
              depth = depth - 1
              if depth == 0 then
                close_ln = j
                inner_end = j - 1
                break
              end
            end
          end
          j = j + 1
        end
      end

      if not summary_text and inner_start <= inner_end then
        local sl1 = lines[inner_start]
        local inline_sum = sl1:match("<[sS][uU][mM][mM][aA][rR][yY][^>]*>(.-)</[sS][uU][mM][mM][aA][rR][yY]>")
        if inline_sum then
          summary_text = inline_sum
          inner_start = inner_start + 1
        elseif sl1:match("<[sS][uU][mM][mM][aA][rR][yY][^>]*>") then
          local sum_parts = { (sl1:gsub("^.*<[sS][uU][mM][mM][aA][rR][yY][^>]*>", "")) }
          local k = inner_start + 1
          while k <= inner_end do
            local skl = lines[k]
            if skl:find("</[sS][uU][mM][mM][aA][rR][yY]>", 1, false) then
              table.insert(sum_parts, (skl:gsub("</[sS][uU][mM][mM][aA][rR][yY]>.*$", "")))
              inner_start = k + 1
              break
            end
            table.insert(sum_parts, skl:match("^%s*(.-)%s*$"))
            k = k + 1
          end
          summary_text = table.concat(sum_parts, " ")
        end
      end

      summary_text = (summary_text or "Details"):gsub("<[^>]+>", ""):match("^%s*(.-)%s*$")
      if summary_text == "" then summary_text = "Details" end

      local det_key = "details_" .. tostring(start_ln) .. "_" .. summary_text
      if self.details_open[det_key] == nil then
        self.details_open[det_key] = default_open
      end
      local is_open = self.details_open[det_key] == true

      table.insert(blocks, {
        type = "details_header",
        key = det_key,
        open = is_open,
        summary = summary_text,
        source_line = start_ln,
        details_indent = indent_lvl or 0,
      })
      if is_open and inner_start <= inner_end then
        local inner_cw = math.max(80 * sc, cw - math.floor(14 * sc))
        self:_parse_blocks_range(lines, inner_start, inner_end, fonts, inner_cw, blocks, (indent_lvl or 0) + 1)
      end
      i = close_ln and (close_ln + 1) or (i_end + 1)
      goto next_line
    end

    -- Blank line
    if line:match("^%s*$") then
      flush_paragraph()
      table.insert(blocks, { type = "spacer", h = math.floor(fonts.normal:get_height() * 0.45), details_indent = indent_lvl or 0 })
      i = i + 1
      goto next_line
    end

    -- Fenced code blocks (``` or ~~~, with optional indent)
    local indent_sp, fence_ch, fence_len, lang_tag = line:match("^(%s*)([`~])([`~]*)(.*)$")
    if fence_ch and (1 + #fence_len) >= 3 then
      local full_fence_len = 1 + #fence_len
      local ok_fence = true
      for fi = 1, #fence_len do
        if fence_len:sub(fi, fi) ~= fence_ch then ok_fence = false break end
      end
      if ok_fence and not lang_tag:find(fence_ch, 1, true) then
        flush_paragraph()
        local lang = (lang_tag:match("^%s*([%w_%-%+%.#]+)") or "")
        local code_lines = {}
        i = i + 1
        while i <= i_end do
          local cl = lines[i]
          local close_m = cl:match("^%s*(" .. fence_ch:rep(full_fence_len) .. "+)%s*$")
          if close_m then
            i = i + 1
            break
          end
          table.insert(code_lines, (cl:gsub("\t", "  ")))
          i = i + 1
        end
        table.insert(blocks, {
          type = "code",
          lang = lang,
          lines = code_lines,
          raw_text = table.concat(code_lines, "\n"),
          details_indent = indent_lvl or 0,
        })
        goto next_line
      end
    end

    -- Standalone image line ![alt](url "title") or <img src="...">
    local img_alt, img_raw = line:match("^%s*!%[([^%]]*)%]%(([^%)\n]+)%)%s*$")
    if not img_raw then
      img_raw = line:match('^%s*<img[^>]+src=["\']([^"\']+)["\']')
      img_alt = line:match('alt=["\']([^"\']*)["\']') or "Image"
    end
    if img_raw then
      flush_paragraph()
      local img_url = (img_raw:match('^%s*<([^>]+)>') or img_raw:match('^%s*([^%s"]+)') or img_raw):match("^%s*(.-)%s*$")
      table.insert(blocks, { type = "image", alt = img_alt or "Image", url = img_url, details_indent = indent_lvl or 0 })
      i = i + 1
      goto next_line
    end

    -- Setext Heading lookahead (line followed by === or ---)
    if i < i_end and not line:match("^%s*[#>*%-%d|]") then
      local nxt = lines[i + 1]
      if nxt:match("^%s*===+%s*$") then
        flush_paragraph()
        table.insert(blocks, { type = "heading", level = 1, text = line:match("^%s*(.-)%s*$"), source_line = i, details_indent = indent_lvl or 0 })
        i = i + 2
        goto next_line
      elseif nxt:match("^%s*%-%-%-+%s*$") then
        flush_paragraph()
        table.insert(blocks, { type = "heading", level = 2, text = line:match("^%s*(.-)%s*$"), source_line = i, details_indent = indent_lvl or 0 })
        i = i + 2
        goto next_line
      end
    end

    -- ATX Headings # .. ######
    local hashes, h_text = line:match("^%s*(#+)%s+(.*)$")
    if hashes and #hashes <= 6 then
      flush_paragraph()
      h_text = (h_text:gsub("%s+#+%s*$", ""))
      table.insert(blocks, { type = "heading", level = #hashes, text = h_text, source_line = i, details_indent = indent_lvl or 0 })
      i = i + 1
      goto next_line
    end

    -- Horizontal Rule (---, ***, ___)
    if is_hr_line(line) then
      flush_paragraph()
      table.insert(blocks, { type = "hr", details_indent = indent_lvl or 0 })
      i = i + 1
      goto next_line
    end

    -- GFM Pipe Table (require header + divider row, OR >= 2 pipe rows)
    if line:find("|", 1, true) and i < i_end and lines[i + 1]:find("|", 1, true) then
      local row2_cells = split_table_row(lines[i + 1])
      local is_sep = is_table_separator_row(row2_cells)
      local looks_like_table = is_sep or (line:match("^%s*|") and lines[i + 1]:match("^%s*|"))
      if looks_like_table then
        flush_paragraph()
        local tbl_start_line = i
        local tbl_lines = {}
        while i <= i_end and lines[i]:find("|", 1, true) and not lines[i]:match("^%s*$") do
          table.insert(tbl_lines, lines[i])
          i = i + 1
        end
        local sort_spec = self.table_sorts and self.table_sorts["tbl_" .. tostring(tbl_start_line)]
        local tbl_blk = build_md_table(tbl_lines, fonts, cw, sort_spec, tbl_start_line)
        if tbl_blk then
          tbl_blk.details_indent = indent_lvl or 0
          table.insert(blocks, tbl_blk)
          goto next_line
        end
      end
    end

    -- Blockquotes (> / >> / GFM Callouts [!NOTE] [!TIP] [!IMPORTANT] [!WARNING] [!CAUTION])
    if line:match("^%s*>") then
      flush_paragraph()
      local q_lines = {}
      local max_depth = 1
      while i <= i_end and lines[i]:match("^%s*>") do
        local depth = 0
        local rest = lines[i]:match("^%s*(.*)$")
        while rest:sub(1, 1) == ">" do
          depth = depth + 1
          rest = rest:sub(2):gsub("^%s?", "")
        end
        if depth > max_depth then max_depth = depth end
        table.insert(q_lines, rest)
        i = i + 1
      end
      local first_q = (q_lines[1] or ""):match("^%s*%[!([%a]+)%]%s*(.*)$")
      local callout_kind = nil
      if first_q then
        callout_kind = first_q:upper()
        local remainder = (q_lines[1] or ""):gsub("^%s*%[![%a]+%]%s*", "")
        if remainder == "" then
          table.remove(q_lines, 1)
        else
          q_lines[1] = remainder
        end
      end
      local q_text = table.concat(q_lines, "\n"):gsub("<[bB][rR]%s*/?>", "\n")
      table.insert(blocks, {
        type = "blockquote",
        depth = math.min(max_depth, 3),
        callout = callout_kind,
        text = q_text,
        details_indent = indent_lvl or 0,
      })
      goto next_line
    end

    -- Standalone HTML <input type="checkbox"> line
    local html_pre_ind, html_cb_tag, html_cb_body = line:match("^(%s*)(<input[^>]*type=[\"']?checkbox[\"']?[^>]*>)%s*(.*)$")
    if html_cb_tag then
      flush_paragraph()
      local src_line = i
      local level = math.min(4, math.floor(#(html_pre_ind or "") / 2))
      local is_checked = html_cb_tag:lower():find("%f[%a]checked%f[%A]") ~= nil
      table.insert(blocks, {
        type = "list_item",
        kind = "task",
        html_checkbox = true,
        checked = is_checked,
        source_line = src_line,
        level = level,
        text = (html_cb_body or ""):gsub("<[^>]+>", ""):gsub("<[bB][rR]%s*/?>", "\n"),
        details_indent = indent_lvl or 0,
      })
      i = i + 1
      goto next_line
    end

    -- Lists: Task (- [ ] / * [x] / 1. [ ]), Unordered (- / * / +), Ordered (1. / 1))
    local list_src_line = i
    local l_ind, task_mark, l_body = line:match("^(%s*)[%-%*%+]%s+%[([ xX])%]%s*(.*)$")
    local list_kind, list_marker = "task", nil
    if not l_body then
      l_ind, list_marker, task_mark, l_body = line:match("^(%s*)(%d+[%.%)])%s+%[([ xX])%]%s*(.*)$")
      list_kind = "task"
    end
    if not l_body then
      l_ind, l_body = line:match("^(%s*)[%-%*%+]%s+(.*)$")
      list_kind = "bullet"
    end
    if not l_body then
      l_ind, list_marker, l_body = line:match("^(%s*)(%d+[%.%)])%s+(.*)$")
      list_kind = "ordered"
    end
    if l_body then
      flush_paragraph()
      local level = math.min(4, math.floor(#(l_ind or "") / 2))
      local item_parts = { l_body }
      while i + 1 <= i_end do
        local nxt = lines[i + 1]
        if nxt:match("^%s*$") or nxt:match("^%s*```") or nxt:match("^%s*~~~") or nxt:match("^%s*#+%s")
           or nxt:match("^%s*>") or nxt:match("^%s*|") or is_hr_line(nxt)
           or nxt:match("^%s*<[dD][eE][tT][aA][iI][lL][sS]") or nxt:match("^%s*</[dD][eE][tT][aA][iI][lL][sS]>")
           or nxt:match("^%s*<input[^>]*type=[\"']?checkbox")
           or nxt:match("^%s*[%-%*%+]%s+") or nxt:match("^%s*%d+[%.%)]%s+") then
          break
        end
        i = i + 1
        table.insert(item_parts, (nxt:match("^%s*(.-)%s*$")))
      end
      table.insert(blocks, {
        type = "list_item",
        kind = list_kind,
        checked = (task_mark == "x" or task_mark == "X"),
        source_line = list_src_line,
        marker = list_marker,
        level = level,
        text = table.concat(item_parts, " "):gsub("<[bB][rR]%s*/?>", "\n"),
        details_indent = indent_lvl or 0,
      })
      i = i + 1
      goto next_line
    end

    -- GitHub/Chat timestamps (preserve legacy chat header indicator cleanly)
    if (line:match("ago%s*$") or line:match("edited.*$")) and #line < 60 then
      flush_paragraph()
      table.insert(blocks, { type = "chat_header", text = line, details_indent = indent_lvl or 0 })
      i = i + 1
      goto next_line
    end

    table.insert(para_buf, line)
    i = i + 1
    ::next_line::
  end
  flush_paragraph()
end

function MarkdownView:_compile_document(max_w)
  local doc = self.doc
  local change_id = doc and doc.get_change_id and doc:get_change_id() or 0
  local cw = math.max(120, math.floor(max_w))
  local img_ver = self._image_version or 0
  local ui_ver = self._ui_version or 0
  if self._compiled and self._compiled.change_id == change_id and self._compiled.max_w == cw
     and self._compiled.img_ver == img_ver and self._compiled.ui_ver == ui_ver then
    return self._compiled
  end

  local fonts = self.fonts
  local sc = SCALE or 1
  local lines = {}
  for idx, raw in ipairs((doc and doc.lines) or {}) do
    local cleaned = raw:gsub("[\r\n]", "")
    if idx == 1 then cleaned = cleaned:gsub("^\239\187\191", "") end
    table.insert(lines, cleaned)
  end

  local blocks = {}
  local i = 1
  local n = #lines

  -- 1. Optional YAML frontmatter at top of file
  if n >= 3 and lines[1]:match("^%-%-%-%s*$") then
    local fm_end = nil
    for j = 2, math.min(n, 40) do
      if lines[j]:match("^%-%-%-%s*$") or lines[j]:match("^%.%.%.%s*$") then
        fm_end = j
        break
      end
    end
    if fm_end then
      local fm_items = {}
      for k = 2, fm_end - 1 do
        local l = lines[k]:match("^%s*(.-)%s*$")
        if l ~= "" then table.insert(fm_items, l) end
      end
      if #fm_items > 0 then
        table.insert(blocks, { type = "frontmatter", lines = fm_items, details_indent = 0 })
      end
      i = fm_end + 1
    end
  end

  self:_parse_blocks_range(lines, i, n, fonts, cw, blocks, 0)

  -- Precompute layout coordinates (y_rel, h, wrapped lines), heading folds, & task stats
  local cur_y = 0
  local max_content_w = cw
  local anchors = {}
  local fold_level = nil
  local fold_indent = 0
  local task_total, task_done = 0, 0
  local first_unchecked_y = nil

  for _, blk in ipairs(blocks) do
    local d_ind = blk.details_indent or 0
    local blk_w = math.max(80 * sc, cw - d_ind * math.floor(14 * sc))

    if fold_level then
      if blk.type == "details_header" and d_ind < fold_indent then
        fold_level = nil
      elseif blk.type == "heading" and blk.level <= fold_level and d_ind <= fold_indent then
        fold_level = nil
      end
    end

    if fold_level then
      blk.hidden_by_fold = true
      blk.h = 0
      blk.y_rel = cur_y
    else
      blk.hidden_by_fold = false
      blk.y_rel = cur_y
      if blk.type == "spacer" then
        cur_y = cur_y + (blk.h or 8)
      elseif blk.type == "details_header" then
        local segs = parse_inline_segments(blk.summary or "Details")
        blk.wrapped = wrap_styled_segments(segs, fonts, fonts.bold, math.max(40 * sc, blk_w - math.floor(24 * sc)))
        blk.line_h = math.floor(fonts.bold:get_height() + 4 * sc)
        blk.pad_v = math.floor(5 * sc)
        blk.h = blk.pad_v * 2 + #blk.wrapped * blk.line_h + math.floor(4 * sc)
        cur_y = cur_y + blk.h
      elseif blk.type == "frontmatter" then
        local fh = fonts.small:get_height() + math.floor(4 * sc)
        blk.line_h = fh
        blk.h = math.floor(12 * sc) + #blk.lines * fh + math.floor(8 * sc)
        cur_y = cur_y + blk.h
      elseif blk.type == "hr" then
        blk.h = math.floor(fonts.normal:get_height() + 8 * sc)
        cur_y = cur_y + blk.h
      elseif blk.type == "heading" then
        local hf = fonts["h" .. tostring(blk.level)] or fonts.h1
        local h_key = "h_" .. tostring(blk.source_line or 0) .. "_" .. tostring(blk.text or "")
        blk.fold_key = h_key
        blk.collapsed = (self.collapsed_headings and self.collapsed_headings[h_key] == true)
        local segs = parse_inline_segments(blk.text)
        blk.font = hf
        blk.wrapped = wrap_styled_segments(segs, fonts, hf, math.max(60 * sc, blk_w - math.floor(24 * sc)), "heading")
        blk.line_h = math.floor(hf:get_height() + 4 * sc)
        local pad_top = (blk.level <= 2) and math.floor(10 * sc) or math.floor(6 * sc)
        local pad_bot = (blk.level <= 2) and math.floor(8 * sc) or math.floor(4 * sc)
        blk.pad_top = pad_top
        blk.h = pad_top + #blk.wrapped * blk.line_h + pad_bot
        local slug = slugify_heading(blk.text)
        if slug ~= "" and not anchors[slug] then
          blk.slug = slug
          anchors[slug] = cur_y
        end
        cur_y = cur_y + blk.h
        if blk.collapsed then
          fold_level = blk.level
          fold_indent = d_ind
        end
      elseif blk.type == "paragraph" then
        local segs = parse_inline_segments(blk.text)
        blk.wrapped = wrap_styled_segments(segs, fonts, fonts.normal, blk_w)
        blk.line_h = math.floor(fonts.normal:get_height() + 5 * sc)
        blk.h = #blk.wrapped * blk.line_h + math.floor(4 * sc)
        cur_y = cur_y + blk.h
      elseif blk.type == "chat_header" then
        local segs = parse_inline_segments(blk.text)
        blk.wrapped = wrap_styled_segments(segs, fonts, fonts.bold, blk_w)
        blk.line_h = math.floor(fonts.bold:get_height() + 4 * sc)
        blk.h = math.floor(12 * sc) + #blk.wrapped * blk.line_h
        cur_y = cur_y + blk.h
      elseif blk.type == "list_item" then
        local indent_w = math.floor((blk.level or 0) * 18 * sc)
        local mark_str = "• "
        if blk.kind == "task" then
          task_total = task_total + 1
          if blk.checked then
            task_done = task_done + 1
          elseif not first_unchecked_y then
            first_unchecked_y = cur_y
          end
          mark_str = "   "
          local box_sz = math.max(math.floor(12 * sc), math.floor(fonts.normal:get_height() * 0.72))
          blk.box_size = box_sz
          blk.mark_w = box_sz + math.floor(8 * sc)
        elseif blk.kind == "ordered" then
          mark_str = (blk.marker or "1.") .. " "
          blk.mark_w = math.floor(fonts.normal:get_width(mark_str) + 4 * sc)
        else
          if blk.level == 1 then
            mark_str = "◦ "
          elseif blk.level >= 2 then
            mark_str = "▪ "
          end
          blk.mark_w = math.floor(fonts.normal:get_width(mark_str) + 4 * sc)
        end
        blk.indent_w = indent_w
        blk.mark_str = mark_str
        local segs = parse_inline_segments(blk.text)
        local avail = math.max(40 * sc, blk_w - indent_w - blk.mark_w)
        blk.wrapped = wrap_styled_segments(segs, fonts, fonts.normal, avail)
        blk.line_h = math.floor(fonts.normal:get_height() + 5 * sc)
        blk.h = math.max(1, #blk.wrapped) * blk.line_h + math.floor(2 * sc)
        cur_y = cur_y + blk.h
      elseif blk.type == "blockquote" then
        local bar_off = math.floor((blk.depth or 1) * 8 * sc + 10 * sc)
        local avail = math.max(40 * sc, blk_w - bar_off - math.floor(10 * sc))
        local segs = parse_inline_segments(blk.text)
        blk.bar_off = bar_off
        blk.wrapped = wrap_styled_segments(segs, fonts, fonts.normal, avail)
        blk.line_h = math.floor(fonts.normal:get_height() + 5 * sc)
        blk.callout_h = blk.callout and (fonts.bold:get_height() + math.floor(6 * sc)) or 0
        blk.h = math.floor(8 * sc) + blk.callout_h + #blk.wrapped * blk.line_h + math.floor(6 * sc)
        cur_y = cur_y + blk.h
      elseif blk.type == "code" then
        local code_lh = math.floor(fonts.code:get_height() + 4 * sc)
        local hdr_h = math.floor(fonts.small:get_height() + 8 * sc)
        local max_lw = 0
        for _, cl in ipairs(blk.lines) do
          local w = fonts.code:get_width(cl) + math.floor(24 * sc)
          if w > max_lw then max_lw = w end
        end
        if max_lw > max_content_w then max_content_w = max_lw end
        blk.code_w = math.max(blk_w, max_lw)
        blk.hdr_h = hdr_h
        blk.line_h = code_lh
        blk.pad_v = math.floor(8 * sc)
        blk.h = math.floor(6 * sc) + hdr_h + math.max(1, #blk.lines) * code_lh + blk.pad_v * 2 + math.floor(6 * sc)
        cur_y = cur_y + blk.h
      elseif blk.type == "table" then
        cur_y = cur_y + (blk.h or 0)
      elseif blk.type == "image" then
        local img_data = self:get_image_data(blk.url)
        if type(img_data) == "table" and img_data.rects then
          local scale = (self.image_scales and self.image_scales[blk.url]) or 1.5
          local img_w = math.floor(img_data.w * scale)
          local img_h = math.floor(img_data.h * scale)
          if img_w > max_content_w then max_content_w = img_w end
          blk.h = img_h + math.floor(fonts.normal:get_height() + 18 * sc)
        else
          blk.h = fonts.normal:get_height() + math.floor(10 * sc)
        end
        cur_y = cur_y + blk.h
      end
    end
  end

  self._compiled = {
    change_id = change_id,
    max_w = cw,
    img_ver = img_ver,
    ui_ver = ui_ver,
    blocks = blocks,
    anchors = anchors,
    total_h = cur_y,
    base_content_w = max_content_w,
    max_content_w = max_content_w,
    task_total = task_total,
    task_done = task_done,
    first_unchecked_y = first_unchecked_y,
  }
  self.anchors = anchors
  self._content_h = cur_y
  return self._compiled
end

function MarkdownView:_toggle_task(blk)
  local doc = self.doc
  if not doc or not blk or not blk.source_line then return false end
  local ln = blk.source_line
  local raw = doc.lines and doc.lines[ln]
  if not raw then return false end

  if blk.html_checkbox then
    local tag_s, tag_e = raw:find("<input[^>]*type=[\"']?checkbox[\"']?[^>]*>")
    if not tag_s then return false end
    local tag = raw:sub(tag_s, tag_e)
    local has_checked = tag:lower():find("%f[%a]checked%f[%A]") ~= nil
    local new_tag
    if has_checked then
      new_tag = tag:gsub("%s*[cC][hH][eE][cC][kK][eE][dD]%s*=%s*[\"'][^\"']*[\"']", "")
                   :gsub("%s*[cC][hH][eE][cC][kK][eE][dD]([%s/>])", "%1")
    else
      new_tag = tag:gsub("(/?>)$", " checked%1")
    end
    doc:remove(ln, tag_s, ln, tag_e + 1)
    doc:insert(ln, tag_s, new_tag)
  else
    local prefix = raw:match("^(%s*[%-%*%+]%s+%[)[ xX]%]")
      or raw:match("^(%s*%d+[%.%)]%s+%[)[ xX]%]")
    if not prefix then return false end
    local col = #prefix + 1
    local cur_ch = raw:sub(col, col)
    local new_ch = (cur_ch == "x" or cur_ch == "X") and " " or "x"
    doc:remove(ln, col, ln, col + 1)
    doc:insert(ln, col, new_ch)
  end
  self._compiled = nil
  core.redraw = true
  return true
end

function MarkdownView:_reflow_images()
  local compiled = self._compiled
  if not compiled or not compiled.blocks then return end
  local sc = SCALE or 1
  local fonts = self.fonts
  local cur_y = 0
  local max_content_w = compiled.base_content_w or compiled.max_w or 120
  local anchors = {}

  for _, blk in ipairs(compiled.blocks) do
    blk.y_rel = cur_y
    if blk.hidden_by_fold then
      -- folded content takes 0 height
    else
      if blk.slug and not anchors[blk.slug] then
        anchors[blk.slug] = cur_y
      end
      if blk.type == "image" then
        local img_data = self.image_cache and self.image_cache[blk.url]
        if type(img_data) == "table" and img_data.rects then
          local scale = (self.image_scales and self.image_scales[blk.url]) or 1.5
          local img_w = math.floor(img_data.w * scale)
          local img_h = math.floor(img_data.h * scale)
          if img_w > max_content_w then max_content_w = img_w end
          blk.h = img_h + math.floor(fonts.normal:get_height() + 18 * sc)
        else
          blk.h = fonts.normal:get_height() + math.floor(10 * sc)
        end
        cur_y = cur_y + blk.h
      elseif blk.type == "spacer" then
        cur_y = cur_y + (blk.h or 8)
      else
        cur_y = cur_y + (blk.h or 0)
      end
    end
  end

  compiled.anchors = anchors
  compiled.total_h = cur_y
  compiled.max_content_w = max_content_w
  self.anchors = anchors
  self._content_h = cur_y
end

-- ── Image Loader Helper (resolves doc-relative paths cleanly) ───────────────
local function resolve_python_exe()
  local cands = {
    "C:\\Python314\\python.exe",
    "C:\\Python313\\python.exe",
    "C:\\Python312\\python.exe",
  }
  if PLATFORM == "Windows" then
    for _, c in ipairs(cands) do
      if system.get_file_info(c) then return c end
    end
  end
  return "python"
end

function MarkdownView:_resolve_asset_path(raw_url)
  if not raw_url or raw_url == "" then return raw_url end
  if raw_url:match("^https?://") then return raw_url end
  local normalized = raw_url:gsub("^[%./\\]+", function(prefix)
    if prefix:match("^%.[/\\]") then return "" end
    return prefix
  end)
  local function probe(p)
    if not p or p == "" then return nil end
    local clean = p:gsub("[/\\]+$", "")
    if clean == "" then clean = p end
    if system.get_file_info(clean) then return clean end
    if clean ~= p and system.get_file_info(p) then return p end
    return nil
  end
  if common.is_absolute_path(normalized) then
    local found = probe(normalized:gsub("[/\\]", PATHSEP))
    if found then return found end
  end
  local rel = normalized:gsub("[/\\]", PATHSEP)
  local doc_dir = self.doc and self.doc.abs_filename and common.dirname(self.doc.abs_filename)
  if doc_dir then
    local found = probe(doc_dir .. PATHSEP .. rel)
    if found then return found end
  end
  if core.project_dir then
    local found = probe(core.project_dir .. PATHSEP .. rel)
    if found then return found end
  end
  return raw_url
end

function MarkdownView:get_image_data(url, req_w, req_h, force)
  self.image_cache = self.image_cache or {}
  if not force and self.image_cache[url] then return self.image_cache[url] end

  self.image_cache[url] = self.image_cache[url] or "loading"
  local resolved_url = self:_resolve_asset_path(url)
  local tmp_dir = USERDIR .. PATHSEP .. "tempfiles"
  pcall(system.mkdir, tmp_dir)
  local out_file = tmp_dir .. PATHSEP .. "md_img_" .. tostring(math.random(1000000)) .. ".lua"

  core.add_thread(function()
    local py_script = USERDIR .. "/plugins/img_to_rects.py"
    local cmd = { resolve_python_exe(), py_script, resolved_url, out_file }
    if req_w and req_h then
      table.insert(cmd, tostring(req_w))
      table.insert(cmd, tostring(req_h))
    end
    local p = process.start(cmd)
    if p then
      while p:running() do coroutine.yield(0.1) end
      local f = io.open(out_file, "r")
      if f then
        f:close()
        local ok, res = pcall(dofile, out_file)
        if ok and type(res) == "table" then
          if res.rects then
            for _, r in ipairs(res.rects) do
              r.color = { r[4], r[5], r[6], 255 }
            end
          end
          self.image_cache[url] = res
          if self.image_scales and not self.image_scales[url] then
            self.image_scales[url] = 1.0
          end
          self:_reflow_images()
        else
          self.image_cache[url] = { error = "Failed to parse image output" }
        end
        pcall(os.remove, out_file)
      else
        self.image_cache[url] = { error = "Image converter produced no output" }
      end
    else
      self.image_cache[url] = { error = "Python not found" }
    end
    core.redraw = true
  end)

  return "loading"
end

-- ── Shared Styled Token Line Renderer ───────────────────────────────────────
function MarkdownView:_draw_wrapped_lines(wlines, x_start, y_start, lh, base_color, vx1, vy1, vx2, vy2, align, cell_w, pad_x)
  local sc = SCALE or 1
  local syn = style.syntax or {}
  local accent = style.accent or _COLOR_CACHE_1

  for li, wl in ipairs(wlines or {}) do
    local ly = y_start + (li - 1) * lh
    if ly + lh >= vy1 and ly <= vy2 then
      local line_x = x_start
      if align == "center" and cell_w then
        line_x = math.max(x_start, x_start + math.floor((cell_w - 2 * (pad_x or 0) - (wl.width or 0)) / 2))
      elseif align == "right" and cell_w then
        line_x = math.max(x_start, x_start + (cell_w - 2 * (pad_x or 0) - (wl.width or 0)))
      end

      local cur_x = line_x
      for _, tok in ipairs(wl.tokens or {}) do
        local tf = tok.font or self.fonts.normal
        local tw = tok.width or tf:get_width(tok.text)
        local tcol = base_color or style.text

        if tok.type == "bold" or tok.type == "bold_italic" then
          tcol = syn.keyword or accent or tcol
        elseif tok.type == "italic" then
          tcol = syn.comment or syn.string or tcol
        elseif tok.type == "strike" then
          tcol = style.dim or tcol
        elseif tok.type == "link" or tok.type == "code_link" then
          tcol = accent
        elseif tok.type == "code" then
          tcol = syn.string or syn.keyword or tcol
        end

        if tok.type == "code" or tok.type == "code_link" then
          local epad = math.floor(2 * sc)
          local bg_w = math.ceil(tw + epad * 2)
          local bg_h = tf:get_height() + math.floor(2 * sc)
          local bg_y = ly + math.floor((lh - bg_h) / 2)
          renderer.draw_rect(math.floor(cur_x - epad), bg_y, bg_w, bg_h, style.line_highlight or style.background2)
          draw_outline(math.floor(cur_x - epad), bg_y, bg_w, bg_h, style.divider or style.dim)
        end

        renderer.draw_text(tf, tok.text, cur_x, ly + math.floor((lh - tf:get_height()) / 2), tcol)

        if tok.type == "strike" then
          local sy = ly + math.floor(lh / 2)
          renderer.draw_rect(cur_x, sy, math.max(1, tw), math.max(1, math.floor(sc)), tcol)
        end

        if tok.url then
          local uy = ly + lh - math.max(2, math.floor(2 * sc))
          local link_col = (self.hovered_link_url == tok.url) and (style.text or accent) or accent
          renderer.draw_rect(cur_x, uy, math.max(1, tw), 1, link_col)
          local lx1, ly1 = math.max(vx1, cur_x), math.max(vy1, ly)
          local lx2, ly2 = math.min(vx2, cur_x + tw), math.min(vy2, ly + lh)
          if lx2 > lx1 and ly2 > ly1 then
            table.insert(self.links, { x = lx1, y = ly1, w = lx2 - lx1, h = ly2 - ly1, url = tok.url })
          end
        end

        cur_x = cur_x + tw
      end
    end
  end
end

-- Helper: toggle in-place between raw Markdown DocView and rendered MarkdownView in the same tab
local function toggle_markdown_view(target_view)
  if not target_view or not target_view.doc then return false end
  local doc = target_view.doc
  local root = core.root_view and core.root_view.root_node
  local node = root and root:get_node_for_view(target_view)
  if not node or node.type ~= "leaf" then return false end
  local idx = node:get_view_idx(target_view)
  if not idx then return false end

  local next_view
  if target_view.is_markdown_view then
    doc._md_preview_scroll_y = (target_view.scroll and target_view.scroll.y) or 0
    next_view = DocView(doc)
    if doc._md_editor_cursor then
      local lc = doc._md_editor_cursor
      pcall(function() doc:set_selection(lc[1], lc[2], lc[3], lc[4]) end)
    end
    if doc._md_editor_scroll_y and next_view.scroll then
      next_view.scroll.y = doc._md_editor_scroll_y
      next_view.scroll.to.y = doc._md_editor_scroll_y
    end
  else
    if not is_markdown_doc(doc) then return false end
    local l1, c1, l2, c2 = doc:get_selection()
    doc._md_editor_cursor = { l1, c1, l2, c2 }
    doc._md_editor_scroll_y = (target_view.scroll and target_view.scroll.y) or 0
    next_view = MarkdownView(doc)
    if doc._md_preview_scroll_y and next_view.scroll then
      next_view.scroll.y = doc._md_preview_scroll_y
      next_view.scroll.to.y = doc._md_preview_scroll_y
    end
  end

  next_view.position.x, next_view.position.y = target_view.position.x, target_view.position.y
  next_view.size.x, next_view.size.y = target_view.size.x, target_view.size.y
  node.views[idx] = next_view
  node:set_active_view(next_view)
  core.last_active_view = nil
  core.redraw = true
  return true, next_view
end

local function draw_toggle_pill(font, label, rx, ry, is_hovered, accent, extra_col)
  local sc = SCALE or 1
  local pad_x = math.floor(10 * sc)
  local ph = math.max(math.floor(24 * sc), font:get_height() + math.floor(8 * sc))
  local pw = font:get_width(label) + pad_x * 2
  local bg = is_hovered and (style.line_highlight or style.background3 or style.background2)
    or (style.background2 or style.background3 or style.background)
  local border_col = is_hovered and accent or (style.divider or style.dim)
  renderer.draw_rect(rx, ry, pw, ph, bg)
  draw_outline(rx, ry, pw, ph, border_col)
  local tx = rx + pad_x
  local ty = ry + math.floor((ph - font:get_height()) / 2)
  renderer.draw_text(font, label, tx, ty, extra_col or (is_hovered and accent or style.text))
  return { x = rx, y = ry, w = pw, h = ph }
end

-- ── Main Render Loop ────────────────────────────────────────────────────────
function MarkdownView:draw()
  self:draw_background(style.background)
  self.links = {}
  self.buttons = {}
  self.floating_buttons = {}
  self.image_scales = self.image_scales or {}

  local vx1, vy1 = self.position.x, self.position.y
  local vx2, vy2 = vx1 + self.size.x, vy1 + self.size.y
  if self.size.x <= 4 or self.size.y <= 4 then return end

  local sc = SCALE or 1
  local pad_x = style.padding and style.padding.x or math.floor(14 * sc)
  local pad_y = style.padding and style.padding.y or math.floor(10 * sc)
  local max_w = math.max(120 * sc, self.size.x - pad_x * 2)

  local compiled = self:_compile_document(max_w)
  local base_x = vx1 - self.scroll.x + pad_x
  local base_y = vy1 - self.scroll.y + pad_y
  local syn = style.syntax or {}
  local accent = style.accent or _COLOR_CACHE_1

  core.push_clip_rect(vx1, vy1, self.size.x, self.size.y)

  for bi, blk in ipairs(compiled.blocks) do
    local by = base_y + blk.y_rel
    if not blk.hidden_by_fold and by + (blk.h or 0) >= vy1 and by <= vy2 then
      local d_ind = blk.details_indent or 0
      local ind_px = d_ind * math.floor(14 * sc)
      local bx = base_x + ind_px
      local bw = math.max(80 * sc, max_w - ind_px)
      if d_ind > 0 and (blk.h or 0) > 0 then
        renderer.draw_rect(bx - math.floor(9 * sc), by, math.max(1, math.floor(2 * sc)), blk.h, style.divider or style.dim)
      end

      if blk.type == "details_header" then
        local det_id = blk.key or ("det_" .. tostring(bi))
        local is_det_hov = (self.hovered_btn_id == det_id)
        local box_h = blk.h - math.floor(4 * sc)
        local bg_col = is_det_hov and (style.line_highlight or style.background3 or style.background2)
          or (style.background2 or style.line_highlight)
        renderer.draw_rect(bx, by, bw, box_h, bg_col)
        draw_outline(bx, by, bw, box_h, is_det_hov and accent or (style.divider or style.dim))
        local chev = blk.open and "▾" or "▸"
        local ch_y = by + (blk.pad_v or math.floor(5 * sc)) + math.floor((blk.line_h - self.fonts.bold:get_height()) / 2)
        renderer.draw_text(self.fonts.bold, chev, bx + math.floor(8 * sc), ch_y, accent)
        self:_draw_wrapped_lines(blk.wrapped, bx + math.floor(22 * sc), by + (blk.pad_v or math.floor(5 * sc)), blk.line_h, is_det_hov and accent or style.text, vx1, vy1, vx2, vy2)
        local lx1, ly1 = math.max(vx1, bx), math.max(vy1, by)
        local lx2, ly2 = math.min(vx2, bx + bw), math.min(vy2, by + box_h)
        if lx2 > lx1 and ly2 > ly1 then
          table.insert(self.buttons, {
            id = det_id, x = lx1, y = ly1, w = lx2 - lx1, h = ly2 - ly1,
            action = function()
              self.details_open[blk.key] = not blk.open
              self._ui_version = (self._ui_version or 0) + 1
            end
          })
        end
      elseif blk.type == "frontmatter" then
        renderer.draw_rect(bx, by, bw, blk.h - math.floor(6 * sc), style.background2 or style.line_highlight)
        draw_outline(bx, by, bw, blk.h - math.floor(6 * sc), style.divider or style.dim)
        local fy = by + math.floor(6 * sc)
        for _, fl in ipairs(blk.lines) do
          renderer.draw_text(self.fonts.small, fl, bx + math.floor(10 * sc), fy, style.dim)
          fy = fy + blk.line_h
        end
      elseif blk.type == "hr" then
        local hry = by + math.floor((blk.h or 16) / 2)
        renderer.draw_rect(bx, hry, bw, math.max(1, math.floor(2 * sc)), style.divider or style.dim)
      elseif blk.type == "heading" then
        local hcol = (blk.level <= 2) and (syn.keyword or accent or style.text) or (syn.string or accent or style.text)
        local ty = by + (blk.pad_top or 0)
        local fold_id = blk.fold_key or ("fold_" .. tostring(bi))
        local is_fold_hov = (self.hovered_btn_id == fold_id)
        local chev_w = math.floor(18 * sc)
        local chev = blk.collapsed and "▸" or "▾"
        local chev_col = (blk.collapsed or is_fold_hov) and accent or style.dim
        local cy = ty + math.max(0, math.floor((blk.line_h - self.fonts.normal:get_height()) / 2))
        renderer.draw_text(self.fonts.normal, chev, bx + math.floor(2 * sc), cy, chev_col)
        local fx1, fy1 = math.max(vx1, bx), math.max(vy1, ty)
        local fx2, fy2 = math.min(vx2, bx + chev_w + math.floor(4 * sc)), math.min(vy2, ty + blk.line_h)
        if fx2 > fx1 and fy2 > fy1 then
          table.insert(self.buttons, {
            id = fold_id, x = fx1, y = fy1, w = fx2 - fx1, h = fy2 - fy1,
            action = function()
              self.collapsed_headings[fold_id] = not blk.collapsed
              self._ui_version = (self._ui_version or 0) + 1
            end
          })
        end
        self:_draw_wrapped_lines(blk.wrapped, bx + chev_w, ty, blk.line_h, hcol, vx1, vy1, vx2, vy2)
        if blk.collapsed then
          local tag = "collapsed"
          local tw = self.fonts.small:get_width(tag) + math.floor(10 * sc)
          local tx = bx + bw - tw
          if tx > bx + chev_w + math.floor(60 * sc) then
            local th = self.fonts.small:get_height() + math.floor(4 * sc)
            local tby = ty + math.max(0, math.floor((blk.line_h - th) / 2))
            renderer.draw_rect(tx, tby, tw, th, style.background2 or style.line_highlight)
            draw_outline(tx, tby, tw, th, style.divider or style.dim)
            renderer.draw_text(self.fonts.small, tag, tx + math.floor(5 * sc), tby + math.floor(2 * sc), style.dim)
          end
        end
        if blk.level <= 2 then
          local ul_y = by + blk.h - math.floor(4 * sc)
          renderer.draw_rect(bx, ul_y, bw, 1, style.divider or style.dim)
        end
      elseif blk.type == "paragraph" then
        self:_draw_wrapped_lines(blk.wrapped, bx, by, blk.line_h, style.text, vx1, vy1, vx2, vy2)
      elseif blk.type == "chat_header" then
        renderer.draw_rect(bx, by + math.floor(2 * sc), bw, 1, style.dim)
        self:_draw_wrapped_lines(blk.wrapped, bx, by + math.floor(6 * sc), blk.line_h, accent, vx1, vy1, vx2, vy2)
      elseif blk.type == "list_item" then
        local ix = bx + (blk.indent_w or 0)
        if blk.kind == "task" then
          local box_sz = blk.box_size or math.max(math.floor(12 * sc), math.floor(self.fonts.normal:get_height() * 0.72))
          local cb_id = "task_" .. tostring(blk.source_line or bi)
          local is_cb_hov = (self.hovered_btn_id == cb_id)
          local cb_x = ix + math.floor(1 * sc)
          local cb_y = by + math.max(1, math.floor((blk.line_h - box_sz) / 2))
          if blk.checked then
            local fill_col = is_cb_hov and (syn.keyword or accent) or accent
            renderer.draw_rect(cb_x, cb_y, box_sz, box_sz, fill_col)
            local tick = "✓"
            local tick_w = self.fonts.bold:get_width(tick)
            local tick_f = self.fonts.bold
            if tick_w <= 0 then tick = "x"; tick_w = self.fonts.small:get_width(tick); tick_f = self.fonts.small end
            renderer.draw_text(tick_f, tick, cb_x + math.floor((box_sz - tick_w) / 2), cb_y + math.floor((box_sz - tick_f:get_height()) / 2), style.background)
          else
            renderer.draw_rect(cb_x, cb_y, box_sz, box_sz, style.background2 or style.background)
            draw_outline(cb_x, cb_y, box_sz, box_sz, is_cb_hov and accent or (style.dim or style.text))
          end
          local hit_pad = math.floor(4 * sc)
          local lx1 = math.max(vx1, cb_x - hit_pad)
          local ly1 = math.max(vy1, by)
          local lx2 = math.min(vx2, cb_x + box_sz + hit_pad)
          local ly2 = math.min(vy2, by + blk.line_h)
          if lx2 > lx1 and ly2 > ly1 then
            table.insert(self.buttons, {
              id = cb_id, x = lx1, y = ly1, w = lx2 - lx1, h = ly2 - ly1,
              action = function() self:_toggle_task(blk) end
            })
          end
        else
          renderer.draw_text(self.fonts.bold, blk.mark_str, ix, by + math.floor(2 * sc), accent)
        end
        local tx = ix + (blk.mark_w or math.floor(16 * sc))
        local tcol = (blk.kind == "task" and blk.checked) and style.dim or style.text
        self:_draw_wrapped_lines(blk.wrapped, tx, by, blk.line_h, tcol, vx1, vy1, vx2, vy2)
      elseif blk.type == "blockquote" then
        local box_h = blk.h - math.floor(6 * sc)
        renderer.draw_rect(bx, by, bw, box_h, style.line_highlight or style.background2)
        local bar_col = accent
        local callout_label = nil
        if blk.callout == "WARNING" or blk.callout == "CAUTION" then
          bar_col = _COLOR_CACHE_0
          callout_label = "⚠ " .. blk.callout
        elseif blk.callout == "TIP" then
          bar_col = syn.string or accent
          callout_label = "💡 TIP"
        elseif blk.callout == "IMPORTANT" then
          bar_col = syn.keyword or accent
          callout_label = "❗ IMPORTANT"
        elseif blk.callout then
          callout_label = "ℹ " .. blk.callout
        end
        for d = 1, (blk.depth or 1) do
          renderer.draw_rect(bx + math.floor((d - 1) * 7 * sc), by, math.max(3, math.floor(3 * sc)), box_h, d == 1 and bar_col or style.dim)
        end
        local ty = by + math.floor(4 * sc)
        if callout_label then
          renderer.draw_text(self.fonts.bold, callout_label, bx + blk.bar_off, ty, bar_col)
          ty = ty + blk.callout_h
        end
        self:_draw_wrapped_lines(blk.wrapped, bx + blk.bar_off, ty, blk.line_h, style.dim or style.text, vx1, vy1, vx2, vy2)
      elseif blk.type == "code" then
        local box_y = by + math.floor(4 * sc)
        local box_h = blk.h - math.floor(10 * sc)
        local box_w = math.max(bw, blk.code_w or bw)
        renderer.draw_rect(bx, box_y, box_w, box_h, style.background2 or style.line_highlight)
        draw_outline(bx, box_y, box_w, box_h, style.divider or style.dim)
        -- Header strip with language pill & copy button
        renderer.draw_rect(bx, box_y, box_w, blk.hdr_h, style.background3 or style.line_highlight)
        local lang_lbl = (blk.lang ~= "" and blk.lang or "code")
        renderer.draw_text(self.fonts.small, lang_lbl, bx + math.floor(10 * sc), box_y + math.floor((blk.hdr_h - self.fonts.small:get_height()) / 2), style.dim)

        local c_id = "code_" .. tostring(bi)
        local is_copied = (self.copy_flash_id == c_id and system.get_time() <= self.copy_flash_until)
        local is_c_hov = (self.hovered_btn_id == c_id)
        local copy_lbl = is_copied and "Copied!" or "Copy"
        local copy_w = self.fonts.small:get_width(copy_lbl) + math.floor(12 * sc)
        local copy_x = math.min(bx + box_w, vx1 + self.size.x - pad_x) - copy_w - math.floor(4 * sc)
        if copy_x > bx + math.floor(60 * sc) then
          local ch_y = box_y + math.floor((blk.hdr_h - self.fonts.small:get_height()) / 2)
          renderer.draw_text(self.fonts.small, copy_lbl, copy_x + math.floor(6 * sc), ch_y, (is_copied or is_c_hov) and accent or style.text)
          local lx1, ly1 = math.max(vx1, copy_x), math.max(vy1, box_y)
          local lx2, ly2 = math.min(vx2, copy_x + copy_w), math.min(vy2, box_y + blk.hdr_h)
          if lx2 > lx1 and ly2 > ly1 then
            table.insert(self.buttons, {
              id = c_id, x = lx1, y = ly1, w = lx2 - lx1, h = ly2 - ly1,
              action = function()
                system.set_clipboard(blk.raw_text or "")
                self.copy_flash_id = c_id
                self.copy_flash_until = system.get_time() + 1.4
                core.log("Copied code block to clipboard.")
              end
            })
          end
        end

        local code_y = box_y + blk.hdr_h + blk.pad_v
        local ccol = syn.string or style.text
        for _, cl in ipairs(blk.lines) do
          if code_y + blk.line_h >= vy1 and code_y <= vy2 then
            renderer.draw_text(self.fonts.code, cl, bx + math.floor(10 * sc), code_y, ccol)
          end
          code_y = code_y + blk.line_h
        end
      elseif blk.type == "table" then
        local tbl_x = bx
        local tbl_y = by + math.floor(4 * sc)
        local tbl_w = blk.total_w
        local tbl_h = blk.h - math.floor(12 * sc)
        renderer.draw_rect(tbl_x, tbl_y, tbl_w, tbl_h, style.background)
        draw_outline(tbl_x, tbl_y, tbl_w, tbl_h, style.divider or style.dim)

        -- Copy button geometry computed upfront so last column header hitbox doesn't collide
        local t_id = "tbl_copy_" .. tostring(bi)
        local is_t_copied = (self.copy_flash_id == t_id and system.get_time() <= self.copy_flash_until)
        local is_t_hov = (self.hovered_btn_id == t_id)
        local t_lbl = is_t_copied and "Copied!" or "Copy"
        local t_bw = self.fonts.small:get_width(t_lbl) + math.floor(10 * sc)
        local t_bx = tbl_x + tbl_w - t_bw - math.floor(4 * sc)
        local t_by = tbl_y + math.floor(3 * sc)
        local t_bh = self.fonts.small:get_height() + math.floor(4 * sc)
        local show_copy_btn = t_bx > tbl_x + math.floor(40 * sc)

        -- Header row (each column header is clickable to sort)
        renderer.draw_rect(tbl_x, tbl_y, tbl_w, blk.hdr_h, style.background2 or style.line_highlight)
        renderer.draw_rect(tbl_x, tbl_y + blk.hdr_h - 1, tbl_w, 1, style.divider or style.dim)

        local tbl_sort_key = "tbl_" .. tostring(blk.source_line or bi)
        local cur_cx = tbl_x
        for c = 1, #blk.col_widths do
          local cw = blk.col_widths[c]
          local col_id = tbl_sort_key .. "_col_" .. tostring(c)
          local is_col_hov = (self.hovered_btn_id == col_id)
          if is_col_hov or blk.sort_col == c then
            renderer.draw_rect(cur_cx + 1, tbl_y + 1, math.max(0, cw - 2), math.max(0, blk.hdr_h - 2), style.line_highlight or style.background3 or style.background2)
          end
          local wlines = blk.wrapped_headers[c]
          local block_h = #wlines * blk.hdr_lh
          local start_cy = tbl_y + math.max(blk.v_pad, math.floor((blk.hdr_h - block_h) / 2))
          core.push_clip_rect(math.max(vx1, cur_cx + math.floor(2 * sc)), math.max(vy1, tbl_y), math.max(0, cw - math.floor(4 * sc)), blk.hdr_h)
          self:_draw_wrapped_lines(wlines, cur_cx + blk.pad_x, start_cy, blk.hdr_lh, accent, vx1, vy1, vx2, vy2, blk.aligns[c], cw, blk.pad_x)
          core.pop_clip_rect()

          local hdr_right = (c == #blk.col_widths and show_copy_btn) and (t_bx - math.floor(2 * sc)) or (cur_cx + cw)
          local hx1, hy1 = math.max(vx1, cur_cx), math.max(vy1, tbl_y)
          local hx2, hy2 = math.min(vx2, hdr_right), math.min(vy2, tbl_y + blk.hdr_h)
          if hx2 > hx1 and hy2 > hy1 and blk.source_line then
            table.insert(self.buttons, {
              id = col_id, x = hx1, y = hy1, w = hx2 - hx1, h = hy2 - hy1,
              action = function()
                local cur = self.table_sorts[tbl_sort_key]
                if not cur or cur.col ~= c then
                  self.table_sorts[tbl_sort_key] = { col = c, dir = "asc" }
                elseif cur.dir == "asc" then
                  self.table_sorts[tbl_sort_key] = { col = c, dir = "desc" }
                else
                  self.table_sorts[tbl_sort_key] = nil
                end
                self._ui_version = (self._ui_version or 0) + 1
              end
            })
          end

          if c < #blk.col_widths then
            renderer.draw_rect(cur_cx + cw - 1, tbl_y, 1, blk.hdr_h, style.divider or style.dim)
          end
          cur_cx = cur_cx + cw
        end

        -- Copy button on table header right
        if show_copy_btn then
          renderer.draw_rect(t_bx, t_by, t_bw, t_bh, style.background3 or style.background)
          renderer.draw_text(self.fonts.small, t_lbl, t_bx + math.floor(5 * sc), t_by + math.floor(2 * sc), (is_t_copied or is_t_hov) and accent or style.dim)
          local lx1, ly1 = math.max(vx1, t_bx), math.max(vy1, t_by)
          local lx2, ly2 = math.min(vx2, t_bx + t_bw), math.min(vy2, t_by + t_bh)
          if lx2 > lx1 and ly2 > ly1 then
            table.insert(self.buttons, {
              id = t_id, x = lx1, y = ly1, w = lx2 - lx1, h = ly2 - ly1,
              action = function()
                system.set_clipboard(blk.raw_text or "")
                self.copy_flash_id = t_id
                self.copy_flash_until = system.get_time() + 1.4
                core.log("Copied Markdown table to clipboard.")
              end
            })
          end
        end

        -- Data rows (flexible wrapped heights)
        for r_idx, wrow in ipairs(blk.wrapped_rows) do
          local ry = tbl_y + blk.hdr_h + blk.row_offsets[r_idx]
          local rh = blk.row_heights[r_idx]
          if ry + rh >= vy1 and ry <= vy2 then
            if r_idx % 2 == 0 then
              local zebra_col = get_zebra_color(style.line_highlight or style.background2)
              if zebra_col then
                renderer.draw_rect(tbl_x + 1, ry, math.max(0, tbl_w - 2), rh, zebra_col)
              end
            end
            if r_idx < #blk.wrapped_rows then
              renderer.draw_rect(tbl_x, ry + rh - 1, tbl_w, 1, style.divider or style.dim)
            end
            local rx = tbl_x
            for c = 1, #blk.col_widths do
              local cw = blk.col_widths[c]
              local wlines = wrow[c]
              local block_h = #wlines * blk.row_lh
              local start_cy = ry + math.max(blk.v_pad, math.floor((rh - block_h) / 2))
              core.push_clip_rect(math.max(vx1, rx + math.floor(2 * sc)), math.max(vy1, ry), math.max(0, cw - math.floor(4 * sc)), rh)
              self:_draw_wrapped_lines(wlines, rx + blk.pad_x, start_cy, blk.row_lh, style.text, vx1, vy1, vx2, vy2, blk.aligns[c], cw, blk.pad_x)
              core.pop_clip_rect()
              if c < #blk.col_widths then
                renderer.draw_rect(rx + cw - 1, ry, 1, rh, style.divider or style.dim)
              end
              rx = rx + cw
            end
          end
        end
      elseif blk.type == "image" then
        local img_data = self:get_image_data(blk.url)
        if type(img_data) == "string" and img_data == "loading" then
          renderer.draw_text(self.fonts.normal, "[...] Loading image: " .. (blk.alt ~= "" and blk.alt or blk.url), bx, by, style.dim)
        elseif type(img_data) == "table" and img_data.rects then
          local scale = self.image_scales[blk.url] or 1.5
          local img_w = img_data.w * scale
          local img_h = img_data.h * scale
          local lx1, ly1 = math.max(vx1, bx), math.max(vy1, by)
          local lx2, ly2 = math.min(vx2, bx + img_w), math.min(vy2, by + img_h)
          if lx2 > lx1 and ly2 > ly1 then
            table.insert(self.links, { x = lx1, y = ly1, w = lx2 - lx1, h = ly2 - ly1, url = blk.url })
          end
          for _, r in ipairs(img_data.rects) do
            local ry_px = math.floor(by + r[2] * scale)
            local rh_px = math.ceil(scale)
            if ry_px + rh_px >= vy1 and ry_px <= vy2 then
              local rcol = r.color
              if not rcol then
                rcol = { r[4], r[5], r[6], 255 }
                r.color = rcol
              end
              renderer.draw_rect(math.floor(bx + r[1] * scale), ry_px, math.ceil(r[3] * scale), rh_px, rcol)
            end
          end
          local ctrl_y = by + img_h + math.floor(4 * sc)
          local controls = {
            { id = "img_out_" .. blk.url, label = "[-] Zoom Out", action = function()
                self.image_scales[blk.url] = math.max(0.2, scale - 0.2)
                self:_reflow_images()
                self.zoom_timer[blk.url] = system.get_time() + 0.5
              end },
            { id = "img_in_" .. blk.url, label = "[+] Zoom In", action = function()
                self.image_scales[blk.url] = scale + 0.2
                self:_reflow_images()
                self.zoom_timer[blk.url] = system.get_time() + 0.5
              end },
            { id = "img_hd_" .. blk.url, label = "[HD] Max Res", action = function()
                self:get_image_data(blk.url, 800, 800, true)
              end },
          }
          local cx = bx
          local ch = self.fonts.normal:get_height()
          for _, ctrl in ipairs(controls) do
            local cw_btn = self.fonts.normal:get_width(ctrl.label)
            local is_btn_hover = (self.hovered_btn_id == ctrl.id)
            local btn_col = is_btn_hover and (style.text or accent) or accent
            renderer.draw_text(self.fonts.normal, ctrl.label, cx, ctrl_y, btn_col)
            if is_btn_hover then
              renderer.draw_rect(cx, ctrl_y + ch - 1, cw_btn, 1, btn_col)
            end
            local bx1, by1 = math.max(vx1, cx), math.max(vy1, ctrl_y)
            local bx2, by2 = math.min(vx2, cx + cw_btn), math.min(vy2, ctrl_y + ch)
            if bx2 > bx1 and by2 > by1 then
              table.insert(self.buttons, { id = ctrl.id, x = bx1, y = by1, w = bx2 - bx1, h = by2 - by1, action = ctrl.action })
            end
            cx = cx + cw_btn + math.floor(14 * sc)
          end
        elseif type(img_data) == "table" and img_data.error then
          local msg = "[Image: " .. (blk.alt ~= "" and blk.alt or blk.url) .. " — " .. tostring(img_data.error) .. "]"
          renderer.draw_text(self.fonts.normal, msg, bx, by, _COLOR_CACHE_0)
          local tw = self.fonts.normal:get_width(msg)
          local lx1, ly1 = math.max(vx1, bx), math.max(vy1, by)
          local lx2, ly2 = math.min(vx2, bx + tw), math.min(vy2, by + self.fonts.normal:get_height())
          if lx2 > lx1 and ly2 > ly1 then
            table.insert(self.links, { x = lx1, y = ly1, w = lx2 - lx1, h = ly2 - ly1, url = blk.url })
          end
        end
      end
    end
  end

  core.pop_clip_rect()

  self.max_scroll.y = math.max(0, (compiled.total_h or 0) - self.size.y + pad_y * 2)
  self.max_scroll.x = math.max(0, (compiled.max_content_w or max_w) - max_w)
  if self.scroll.to.y > self.max_scroll.y then self.scroll.to.y = self.max_scroll.y end
  if self.scroll.y > self.max_scroll.y then self.scroll.y = self.max_scroll.y end
  if self.scroll.to.x > self.max_scroll.x then self.scroll.to.x = self.max_scroll.x end
  if self.scroll.x > self.max_scroll.x then self.scroll.x = self.max_scroll.x end

  self:draw_scrollbar()

  -- Floating Top-Right Toolbar: Task Progress Pill + In-Place Edit Toggle
  if self.size.x >= 140 * sc and self.size.y >= 40 * sc then
    local ui_font = style.font or self.fonts.normal
    local sb_w = style.scrollbar_size or math.floor(10 * sc)
    local by = vy1 + math.floor(8 * sc)
    local edit_lbl = "✎ Edit"
    local edit_w = ui_font:get_width(edit_lbl) + math.floor(20 * sc)
    local edit_x = vx1 + self.size.x - edit_w - sb_w - math.floor(10 * sc)
    local edit_rect = draw_toggle_pill(
      ui_font, edit_lbl, edit_x, by,
      self.hovered_btn_id == "md_toggle_edit", accent
    )
    edit_rect.id = "md_toggle_edit"
    edit_rect.action = function() toggle_markdown_view(self) end
    table.insert(self.floating_buttons, edit_rect)

    if (compiled.task_total or 0) > 0 then
      local t_lbl = string.format("☑ %d/%d", compiled.task_done or 0, compiled.task_total)
      local t_w = ui_font:get_width(t_lbl) + math.floor(20 * sc)
      local t_x = edit_x - t_w - math.floor(6 * sc)
      if t_x > vx1 + pad_x then
        local all_done = (compiled.task_done == compiled.task_total)
        local t_rect = draw_toggle_pill(
          ui_font, t_lbl, t_x, by,
          self.hovered_btn_id == "md_task_summary", accent,
          all_done and accent or style.dim
        )
        t_rect.id = "md_task_summary"
        t_rect.action = function()
          local target = compiled.first_unchecked_y or 0
          self.scroll.to.y = common.clamp(target, 0, self.max_scroll.y or target)
        end
        table.insert(self.floating_buttons, t_rect)
      end
    end
  end
end

-- ── Input & Navigation ──────────────────────────────────────────────────────
function MarkdownView:_open_link(raw_url)
  if not raw_url or raw_url == "" then return end
  if raw_url:sub(1, 1) == "#" then
    local slug = raw_url:sub(2):lower()
    local target_y = self.anchors and self.anchors[slug]
    if target_y then
      self.scroll.to.y = math.max(0, math.min(self.max_scroll.y or target_y, target_y))
      core.redraw = true
    end
    return
  end
  if raw_url:match("^gh:(%d+)") then
    local num = raw_url:match("^gh:(%d+)")
    system.exec("gh issue view --web " .. num)
    return
  end
  if raw_url:match("^[%a][%w%+%-%.]*://") or raw_url:match("^mailto:") then
    local safe_url = raw_url:gsub('"', '\\"')
    if PLATFORM == "Windows" then
      system.exec('cmd.exe /c start "" "' .. safe_url .. '"')
    elseif PLATFORM == "Mac OS X" then
      system.exec('open "' .. safe_url .. '"')
    else
      system.exec('xdg-open "' .. safe_url .. '"')
    end
    return
  end

  local resolved = self:_resolve_asset_path(raw_url:gsub("#.*$", ""))
  local clean_path = resolved:gsub("[/\\]+$", "")
  if clean_path == "" then clean_path = resolved end
  local info = system.get_file_info(clean_path) or system.get_file_info(resolved)

  local function open_doc_in_editor(target_path)
    local doc = core.open_doc(target_path)
    if not doc then return end
    if target_path:lower():match("%.md$") or target_path:lower():match("%.markdown$") then
      local view = MarkdownView(doc)
      local node = (core.root_view.root_node and core.root_view.root_node:get_node_for_view(self))
        or core.root_view:get_primary_node()
      if node then
        node:add_view(view)
        core.set_active_view(view)
      end
    else
      core.root_view:open_doc(doc)
    end
    core.redraw = true
  end

  if info and info.type == "dir" then
    for _, fname in ipairs({ "README.md", "readme.md", "index.md" }) do
      local index_path = clean_path .. PATHSEP .. fname
      local index_info = system.get_file_info(index_path)
      if index_info and index_info.type ~= "dir" then
        open_doc_in_editor(index_path)
        return
      end
    end
    if PLATFORM == "Windows" then
      local win_dir = clean_path:gsub("/", "\\")
      system.exec('explorer.exe "' .. win_dir:gsub('"', '\\"') .. '"')
    elseif PLATFORM == "Mac OS X" then
      system.exec('open "' .. clean_path:gsub('"', '\\"') .. '"')
    else
      system.exec('xdg-open "' .. clean_path:gsub('"', '\\"') .. '"')
    end
    core.log("[Markdown] Opened folder: %s", clean_path)
    return
  end

  if info and info.type ~= "dir" then
    open_doc_in_editor(clean_path)
    return
  end

  core.warn("[Markdown] Link target not found: %s", raw_url)
end

function MarkdownView:on_mouse_pressed(button, x, y, clicks)
  if x < self.position.x or x > self.position.x + self.size.x
     or y < self.position.y or y > self.position.y + self.size.y then
    return false
  end
  if MarkdownView.super.on_mouse_pressed(self, button, x, y, clicks) then
    return true
  end

  if button == "left" and self.floating_buttons then
    for _, btn in ipairs(self.floating_buttons) do
      if point_in_rect(x, y, btn) then
        btn.action()
        core.redraw = true
        return true
      end
    end
  end

  if button == "left" and self.buttons then
    for _, btn in ipairs(self.buttons) do
      if point_in_rect(x, y, btn) then
        btn.action()
        core.redraw = true
        return true
      end
    end
  end

  if button == "left" and self.links then
    for _, link in ipairs(self.links) do
      if x >= link.x and x < link.x + link.w and y >= link.y and y < link.y + link.h then
        self:_open_link(link.url)
        return true
      end
    end
  end
  return true
end

function MarkdownView:on_mouse_wheel(dy, x, y)
  if keymap.modkeys["ctrl"] and self.links then
    for _, link in ipairs(self.links) do
      local mx = self.mouse_x or 0
      local my = self.mouse_y or 0
      if mx >= link.x and mx < link.x + link.w and my >= link.y and my < link.y + link.h then
        local url = link.url
        self.image_scales[url] = math.max(0.2, (self.image_scales[url] or 1.5) + (dy * 0.1))
        self:_reflow_images()
        self.zoom_timer = self.zoom_timer or {}
        self.zoom_timer[url] = system.get_time() + 0.5
        core.redraw = true
        return true
      end
    end
  end
  if keymap.modkeys["shift"] and (self.max_scroll.x or 0) > 0 then
    self.scroll.to.x = common.clamp(self.scroll.to.x - dy * (style.font:get_width(" ") * 4), 0, self.max_scroll.x)
    core.redraw = true
    return true
  end
  return MarkdownView.super.on_mouse_wheel(self, dy, x, y)
end

function MarkdownView:on_mouse_moved(x, y, dx, dy)
  if x < self.position.x or x > self.position.x + self.size.x
     or y < self.position.y or y > self.position.y + self.size.y then
    self.mouse_x = nil
    self.mouse_y = nil
    self.cursor = "arrow"
    return
  end
  self.mouse_x = x
  self.mouse_y = y
  if MarkdownView.super.on_mouse_moved(self, x, y, dx, dy) then
    self.cursor = "arrow"
    return true
  end
  local prev_btn_id = self.hovered_btn_id
  local prev_link_url = self.hovered_link_url
  self.hovered_btn_id = nil
  self.hovered_link_url = nil
  local hovering_link = false
  if self.floating_buttons then
    for i, btn in ipairs(self.floating_buttons) do
      if point_in_rect(x, y, btn) then
        hovering_link = true
        self.hovered_btn_id = btn.id or ("fbtn_" .. i)
        break
      end
    end
  end
  if not hovering_link and self.buttons then
    for i, btn in ipairs(self.buttons) do
      if point_in_rect(x, y, btn) then
        hovering_link = true
        self.hovered_btn_id = btn.id or btn.label or ("btn_" .. i)
        break
      end
    end
  end
  if not hovering_link and self.links then
    for _, link in ipairs(self.links) do
      if x >= link.x and x < link.x + link.w and y >= link.y and y < link.y + link.h then
        hovering_link = true
        self.hovered_link_url = link.url
        break
      end
    end
  end
  if prev_btn_id ~= self.hovered_btn_id or prev_link_url ~= self.hovered_link_url then
    core.redraw = true
  end
  if hovering_link then
    self.cursor = "hand"
    core.request_cursor("hand")
  else
    self.cursor = "arrow"
    core.request_cursor("arrow")
  end
  return true
end

function MarkdownView:on_mouse_left()
  self.mouse_x = nil
  self.mouse_y = nil
  self.cursor = "arrow"
  if self.hovered_btn_id or self.hovered_link_url then
    self.hovered_btn_id = nil
    self.hovered_link_url = nil
    core.redraw = true
  end
end

function MarkdownView:update()
  MarkdownView.super.update(self)
  local now = system.get_time()
  if self.copy_flash_id and now > (self.copy_flash_until or 0) then
    self.copy_flash_id = nil
    core.redraw = true
  end
  if self.zoom_timer then
    for url, deadline in pairs(self.zoom_timer) do
      if deadline and now > deadline then
        self.zoom_timer[url] = nil
        local img_data = self.image_cache and self.image_cache[url]
        if type(img_data) == "table" and img_data.w and img_data.h then
          local scale = (self.image_scales and self.image_scales[url]) or 1.5
          self:get_image_data(url, math.floor(img_data.w * scale), math.floor(img_data.h * scale), true)
        end
      end
    end
  end
end

-- ── Floating In-Place Preview Toggle Button on Markdown DocViews ────────────
local orig_docview_draw = DocView.draw
function DocView:draw(...)
  orig_docview_draw(self, ...)
  if self ~= core.command_view and is_markdown_doc(self.doc) and self.size and self.size.x >= 140 * (SCALE or 1) and self.size.y >= 40 * (SCALE or 1) then
    local sc = SCALE or 1
    local ui_font = style.font
    local accent = style.accent or _COLOR_CACHE_1
    local lbl = "📖 Preview"
    local pw = ui_font:get_width(lbl) + math.floor(20 * sc)
    local sb_w = style.scrollbar_size or math.floor(10 * sc)
    local bx = self.position.x + self.size.x - pw - sb_w - math.floor(10 * sc)
    local by = self.position.y + math.floor(8 * sc)
    self._md_toggle_rect = draw_toggle_pill(ui_font, lbl, bx, by, self._md_toggle_hover == true, accent)
  else
    self._md_toggle_rect = nil
    self._md_toggle_hover = false
  end
end

local orig_docview_on_mouse_moved = DocView.on_mouse_moved
function DocView:on_mouse_moved(x, y, dx, dy)
  if self._md_toggle_rect and not self.mouse_selecting then
    local inside = point_in_rect(x, y, self._md_toggle_rect)
    if inside then
      if not self._md_toggle_hover then
        self._md_toggle_hover = true
        core.redraw = true
      end
      self.cursor = "hand"
      core.request_cursor("hand")
      return
    elseif self._md_toggle_hover then
      self._md_toggle_hover = false
      self.cursor = "ibeam"
      core.redraw = true
    end
  end
  return orig_docview_on_mouse_moved(self, x, y, dx, dy)
end

local orig_docview_on_mouse_pressed = DocView.on_mouse_pressed
function DocView:on_mouse_pressed(button, x, y, clicks)
  if self._md_toggle_rect and point_in_rect(x, y, self._md_toggle_rect) then
    if button == "left" then
      toggle_markdown_view(self)
    end
    return true
  end
  return orig_docview_on_mouse_pressed(self, button, x, y, clicks)
end

local function toggle_active_markdown()
  local av = core.active_view
  if av and (av.is_markdown_view or (av.doc and is_markdown_doc(av.doc))) then
    return toggle_markdown_view(av)
  end
  local node = core.root_view and core.root_view:get_active_node_default()
  if node and node.views then
    for _, v in ipairs(node.views) do
      if v.is_markdown_view or (v.doc and is_markdown_doc(v.doc)) then
        node:set_active_view(v)
        return toggle_markdown_view(v)
      end
    end
  end
  return false
end

command.add(function()
  local av = core.active_view
  return av ~= nil and (av.is_markdown_view or (av.doc ~= nil and is_markdown_doc(av.doc)))
end, {
  ["markdown:toggle"] = function() toggle_active_markdown() end,
  ["markdown:open-native-preview"] = function() toggle_active_markdown() end,
})

command.add(nil, {
  ["markdown:preview"] = function() toggle_active_markdown() end,
})

keymap.add { ["ctrl+shift+m"] = "markdown:toggle" }

return MarkdownView
