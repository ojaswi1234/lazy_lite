-- libraries/md_html_css.lua
-- Lightweight HTML Element & Inline CSS Compiler for Lite XL Live Markdown Previewer.
-- Supports:
--   * Inline CSS properties (`color`, `background`, `background-color`, `font-weight`,
--     `font-style`, `font-family`, `font-size`, `text-decoration`, `text-align`,
--     `border`, `border-left`, `border-color`, `padding`, `margin`, `display`, `visibility`)
--   * Optional `<style>...</style>` CSS rules (tag, `.class`, `#id`)
--   * HTML inline elements (`<span>`, `<font>`, `<b>`, `<strong>`, `<i>`, `<em>`, `<u>`,
--     `<ins>`, `<s>`, `<del>`, `<strike>`, `<code>`, `<kbd>`, `<mark>`, `<sub>`, `<sup>`,
--     `<small>`, `<big>`, `<a href>`, `<img src>`, `<br>`)
--   * HTML block elements (`<div>`, `<p>`, `<center>`, `<section>`, `<header>`, `<h1>`..`<h6>`,
--     `<hr>`, `<blockquote>`, `<ul>`, `<ol>`, `<li>`, `<pre>`, `<table><tr><th><td>`)

local M = {}

local function trim(s)
  return (tostring(s or ""):match("^%s*(.-)%s*$")) or ""
end

local NAMED_COLORS = {
  black = { 20, 22, 26, 255 }, white = { 250, 250, 252, 255 },
  red = { 229, 72, 77, 255 }, crimson = { 220, 38, 68, 255 },
  tomato = { 242, 95, 76, 255 }, salmon = { 244, 128, 114, 255 },
  coral = { 245, 127, 92, 255 }, orange = { 245, 158, 11, 255 },
  darkorange = { 230, 120, 16, 255 }, gold = { 245, 196, 48, 255 },
  yellow = { 245, 212, 66, 255 }, lightyellow = { 255, 248, 185, 255 },
  lime = { 101, 214, 84, 255 }, green = { 56, 178, 92, 255 },
  forestgreen = { 46, 139, 87, 255 }, springgreen = { 45, 212, 132, 255 },
  teal = { 38, 166, 154, 255 }, cyan = { 45, 200, 225, 255 },
  aqua = { 45, 200, 225, 255 }, skyblue = { 96, 185, 245, 255 },
  deepskyblue = { 38, 169, 235, 255 }, dodgerblue = { 56, 148, 245, 255 },
  blue = { 66, 135, 245, 255 }, royalblue = { 75, 118, 230, 255 },
  navy = { 38, 64, 148, 255 }, indigo = { 104, 88, 228, 255 },
  purple = { 164, 98, 235, 255 }, violet = { 188, 118, 242, 255 },
  magenta = { 228, 86, 198, 255 }, pink = { 242, 124, 178, 255 },
  hotpink = { 244, 94, 164, 255 }, brown = { 168, 102, 68, 255 },
  maroon = { 155, 48, 58, 255 }, olive = { 142, 156, 56, 255 },
  silver = { 192, 198, 208, 255 }, gray = { 136, 142, 154, 255 },
  grey = { 136, 142, 154, 255 }, lightgray = { 205, 210, 218, 255 },
  lightgrey = { 205, 210, 218, 255 }, darkgray = { 96, 102, 114, 255 },
  darkgrey = { 96, 102, 114, 255 }, slateblue = { 112, 102, 215, 255 },
}

function M.parse_color(raw)
  if type(raw) ~= "string" then return nil end
  local s = trim(raw):lower():gsub("!important", "")
  s = trim(s)
  if s == "" or s == "none" or s == "transparent" or s == "inherit" or s == "initial" then
    return nil
  end
  if NAMED_COLORS[s] then
    local c = NAMED_COLORS[s]
    return { c[1], c[2], c[3], c[4] }
  end
  local hex = s:match("^#([%da-f]+)$")
  if hex then
    if #hex == 3 or #hex == 4 then
      local r = tonumber(hex:sub(1, 1) .. hex:sub(1, 1), 16)
      local g = tonumber(hex:sub(2, 2) .. hex:sub(2, 2), 16)
      local b = tonumber(hex:sub(3, 3) .. hex:sub(3, 3), 16)
      local a = (#hex == 4) and tonumber(hex:sub(4, 4) .. hex:sub(4, 4), 16) or 255
      return { r, g, b, a }
    elseif #hex == 6 or #hex == 8 then
      local r = tonumber(hex:sub(1, 2), 16)
      local g = tonumber(hex:sub(3, 4), 16)
      local b = tonumber(hex:sub(5, 6), 16)
      local a = (#hex == 8) and tonumber(hex:sub(7, 8), 16) or 255
      return { r, g, b, a }
    end
  end
  local r, g, b, a = s:match("^rgba?%s*%(%s*([%d%.]+)%s*,%s*([%d%.]+)%s*,%s*([%d%.]+)%s*,?%s*([%d%.]*)%s*%)$")
  if r then
    local rn = math.max(0, math.min(255, math.floor(tonumber(r) or 0)))
    local gn = math.max(0, math.min(255, math.floor(tonumber(g) or 0)))
    local bn = math.max(0, math.min(255, math.floor(tonumber(b) or 0)))
    local an = 255
    if a and a ~= "" then
      local af = tonumber(a) or 1
      an = (af <= 1.0) and math.floor(af * 255) or math.floor(af)
      an = math.max(0, math.min(255, an))
    end
    return { rn, gn, bn, an }
  end
  return nil
end

local function parse_px(val, fallback)
  if type(val) ~= "string" then return fallback end
  local n = tonumber(val:match("([%d%.]+)%s*px")) or tonumber(val:match("^%s*([%d%.]+)%s*$"))
  if n then return n end
  local em = tonumber(val:match("([%d%.]+)%s*r?em"))
  if em then return em * 14 end
  return fallback
end

local function extract_border_spec(val)
  local col = nil
  local width = 1
  for tok in tostring(val or ""):gmatch("%S+") do
    local c = M.parse_color(tok)
    if c then col = c end
    local px = tok:match("^([%d%.]+)px$")
    if px then width = math.max(1, math.floor(tonumber(px) or 1)) end
  end
  if not col then
    local fn_col = tostring(val or ""):match("(rgba?%b())")
    if fn_col then col = M.parse_color(fn_col) end
  end
  return col, width
end

-- Parse inline CSS declaration string: "color:#38bdf8; font-weight:bold; padding: 8px 12px"
function M.parse_css(css_str, out)
  local res = out or {}
  if type(css_str) ~= "string" or css_str == "" then return res end

  -- Protect semicolons/colons inside rgb(...) or url(...) if any
  local idx = 1
  local n = #css_str
  local decls = {}
  local buf = {}
  local paren = 0
  local q = nil
  while idx <= n do
    local ch = css_str:sub(idx, idx)
    if q then
      table.insert(buf, ch)
      if ch == q and css_str:sub(idx - 1, idx - 1) ~= "\\" then q = nil end
    else
      if ch == '"' or ch == "'" then
        q = ch; table.insert(buf, ch)
      elseif ch == "(" then
        paren = paren + 1; table.insert(buf, ch)
      elseif ch == ")" then
        paren = math.max(0, paren - 1); table.insert(buf, ch)
      elseif ch == ";" and paren == 0 then
        local part = trim(table.concat(buf))
        if part ~= "" then table.insert(decls, part) end
        buf = {}
      else
        table.insert(buf, ch)
      end
    end
    idx = idx + 1
  end
  local tail = trim(table.concat(buf))
  if tail ~= "" then table.insert(decls, tail) end

  for _, decl in ipairs(decls) do
    local prop, raw_val = decl:match("^([%w_%-]+)%s*:%s*(.+)$")
    if prop and raw_val then
      prop = prop:lower()
      local val = trim(raw_val:gsub("!important", ""))
      local low = val:lower()

      if prop == "color" then
        local c = M.parse_color(val)
        if c then res.color = c end
      elseif prop == "background-color" or prop == "background" then
        -- Extract color token even inside "linear-gradient(...)" or shorthand
        local c = M.parse_color(val)
        if not c then
          for tok in val:gmatch("#[%da-fA-F]+") do c = M.parse_color(tok); if c then break end end
          if not c then
            local rgba = val:match("rgba?%b()")
            if rgba then c = M.parse_color(rgba) end
          end
          if not c then
            for tok in val:gmatch("[%a]+") do c = M.parse_color(tok); if c then break end end
          end
        end
        if c then res.bg = c end
      elseif prop == "font-weight" then
        local num = tonumber(low)
        if low == "bold" or low == "bolder" or (num and num >= 600) then
          res.bold = true
        elseif low == "normal" or (num and num < 600) then
          res.bold = false
        end
      elseif prop == "font-style" then
        if low == "italic" or low == "oblique" then res.italic = true
        elseif low == "normal" then res.italic = false end
      elseif prop == "font-family" then
        if low:find("mono") or low:find("consolas") or low:find("courier") or low:find("fira") or low:find("jetbrains") then
          res.code = true
        end
      elseif prop == "font-size" then
        local px = parse_px(low, nil)
        if not px then
          local pct = tonumber(low:match("([%d%.]+)%%"))
          if pct then px = 14 * (pct / 100) end
        end
        if low == "xx-small" or low == "x-small" or low == "small" or (px and px <= 12.5) then
          res.font_role = "small"
        elseif low == "large" or (px and px >= 16 and px < 20) then
          res.font_role = "h4"
        elseif low == "x-large" or (px and px >= 20 and px < 25) then
          res.font_role = "h3"
        elseif low == "xx-large" or (px and px >= 25) then
          res.font_role = "h2"
        end
      elseif prop == "text-decoration" or prop == "text-decoration-line" then
        if low:find("underline", 1, true) then res.underline = true end
        if low:find("line%-through") then res.strike = true end
        if low == "none" then res.underline = false; res.strike = false end
      elseif prop == "text-align" then
        if low == "center" or low == "right" or low == "left" then
          res.align = low
        end
      elseif prop == "vertical-align" then
        if low == "super" then res.valign = "sup"
        elseif low == "sub" then res.valign = "sub" end
      elseif prop == "border" or prop == "border-color" then
        if low == "none" or low == "0" then
          res.border = nil
        else
          local bc, bw = extract_border_spec(val)
          if bc then res.border = bc; res.border_w = bw end
        end
      elseif prop == "border-left" or prop == "border-left-color" then
        local bc, bw = extract_border_spec(val)
        if bc then res.border_left = bc; res.border_left_w = math.max(2, bw) end
      elseif prop == "padding" then
        local first_px = parse_px(val:match("^(%S+)"), nil)
        if first_px then res.pad = math.min(32, math.floor(first_px)) end
      elseif prop == "padding-left" or prop == "padding-right" then
        local px = parse_px(val, nil)
        if px then res.pad_x = math.min(32, math.floor(px)) end
      elseif prop == "padding-top" or prop == "padding-bottom" then
        local px = parse_px(val, nil)
        if px then res.pad_y = math.min(24, math.floor(px)) end
      elseif prop == "margin-top" or prop == "margin-bottom" then
        local px = parse_px(val, nil)
        if px then res[prop:gsub("%-", "_")] = math.min(28, math.floor(px)) end
      elseif prop == "display" and low == "none" then
        res.hidden = true
      elseif prop == "visibility" and low == "hidden" then
        res.hidden = true
      end
    end
  end
  return res
end

-- Parse attribute key="value" / key='value' / key=value / boolean flags
function M.parse_attrs(attr_str)
  local attrs = {}
  if type(attr_str) ~= "string" or attr_str == "" then return attrs end
  local pos = 1
  local n = #attr_str
  while pos <= n do
    local s, e, k = attr_str:find("([%a_:][%w_%-:%.]*)", pos)
    if not s then break end
    local lk = k:lower()
    local after = e + 1
    local eq_pos = attr_str:match("^%s*=()", after)
    if eq_pos then
      local rest = attr_str:sub(eq_pos)
      local qch = rest:match("^%s*([\"'])")
      if qch then
        local qstart = attr_str:find(qch, eq_pos, true)
        local qend = attr_str:find(qch, qstart + 1, true)
        if qend then
          attrs[lk] = attr_str:sub(qstart + 1, qend - 1)
          pos = qend + 1
        else
          attrs[lk] = trim(attr_str:sub(qstart + 1))
          break
        end
      else
        local v, next_p = rest:match("^%s*([^%s>]+)%s*()")
        attrs[lk] = v or ""
        pos = eq_pos + (next_p or #rest) - 1
      end
    else
      attrs[lk] = true
      pos = after
    end
  end
  return attrs
end

-- Extract rules from <style>...</style> into sheet_map[selector] = parsed_style_tbl
function M.parse_stylesheet(css_text, sheet)
  sheet = sheet or {}
  if type(css_text) ~= "string" or css_text == "" then return sheet end
  local clean = css_text:gsub("/%*.-%*/", "")
  for sel_raw, body in clean:gmatch("([^{}]+){([^}]*)}") do
    local parsed = M.parse_css(body)
    if next(parsed) ~= nil then
      for single_sel in sel_raw:gmatch("([^,]+)") do
        local key = trim(single_sel):lower()
        if key ~= "" then
          sheet[key] = sheet[key] or {}
          for pk, pv in pairs(parsed) do sheet[key][pk] = pv end
        end
      end
    end
  end
  return sheet
end

function M.merge_styles(base, override)
  if not base and not override then return nil end
  local res = {}
  if base then for k, v in pairs(base) do res[k] = v end end
  if override then for k, v in pairs(override) do res[k] = v end end
  if next(res) == nil then return nil end
  return res
end

function M.resolve_element_style(tag_name, attrs, parent_style, sheet)
  -- Inherit inheritable inline properties (color, bold, italic, code, align, font_role, underline, strike)
  local st = {}
  if parent_style then
    for _, ik in ipairs({ "color", "bold", "italic", "code", "align", "font_role", "underline", "strike", "valign" }) do
      if parent_style[ik] ~= nil then st[ik] = parent_style[ik] end
    end
  end

  tag_name = (tag_name or ""):lower()
  if tag_name == "b" or tag_name == "strong" then st.bold = true
  elseif tag_name == "i" or tag_name == "em" or tag_name == "cite" or tag_name == "var" or tag_name == "dfn" then st.italic = true
  elseif tag_name == "u" or tag_name == "ins" then st.underline = true
  elseif tag_name == "s" or tag_name == "del" or tag_name == "strike" then st.strike = true
  elseif tag_name == "code" or tag_name == "tt" or tag_name == "samp" then st.code = true
  elseif tag_name == "kbd" then st.code = true; st.kbd = true
  elseif tag_name == "mark" then st.mark = true; st.bg = st.bg or { 245, 208, 66, 95 }
  elseif tag_name == "sub" then st.valign = "sub"; st.font_role = "small"
  elseif tag_name == "sup" then st.valign = "sup"; st.font_role = "small"
  elseif tag_name == "small" then st.font_role = "small"
  elseif tag_name == "big" then st.font_role = "h5"
  elseif tag_name == "center" then st.align = "center"
  end

  -- Apply <style> stylesheet rules if provided (tag, .class, #id)
  if sheet then
    if sheet[tag_name] then
      for k, v in pairs(sheet[tag_name]) do st[k] = v end
    end
    if type(attrs and attrs.class) == "string" then
      for cls in attrs.class:gmatch("%S+") do
        local rule = sheet["." .. cls:lower()]
        if rule then
          for k, v in pairs(rule) do st[k] = v end
        end
      end
    end
    if type(attrs and attrs.id) == "string" then
      local rule = sheet["#" .. trim(attrs.id):lower()]
      if rule then
        for k, v in pairs(rule) do st[k] = v end
      end
    end
  end

  if attrs then
    if type(attrs.align) == "string" then
      local a = trim(attrs.align):lower()
      if a == "left" or a == "center" or a == "right" then st.align = a end
    end
    if type(attrs.color) == "string" then
      local c = M.parse_color(attrs.color)
      if c then st.color = c end
    end
    if type(attrs.bgcolor) == "string" then
      local c = M.parse_color(attrs.bgcolor)
      if c then st.bg = c end
    end
    if tag_name == "font" and type(attrs.size) == "string" then
      local sz = tonumber(attrs.size:match("(%d+)"))
      if sz then
        if sz <= 2 then st.font_role = "small"
        elseif sz == 4 then st.font_role = "h4"
        elseif sz >= 5 then st.font_role = "h3" end
      end
    end
    if type(attrs.style) == "string" then
      M.parse_css(attrs.style, st)
    end
  end

  return st
end

function M.extract_text_and_style(raw_html, sheet)
  -- Helper for single-tag wrappers like <h2 style="color:red">Title</h2>
  if type(raw_html) ~= "string" then return "", nil end
  return trim(raw_html), sheet
end

return M
