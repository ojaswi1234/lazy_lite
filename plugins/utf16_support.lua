-- mod-version:3
-- plugins/utf16_support.lua — Seamless UTF-16 LE / UTF-16 BE & UTF-8 BOM decoding on Doc:load
-- Prevents `?` and NUL dark-block artifacts when opening PowerShell UTF-16 redirected files.

local core = require "core"
local Doc  = require "core.doc"

local function decode_utf16(raw, big_endian)
  local out = {}
  local i = 3 -- skip 2-byte BOM
  local n = #raw
  while i <= n - 1 do
    local b1, b2 = raw:byte(i, i + 1)
    i = i + 2
    local code = big_endian and (b1 * 256 + b2) or (b2 * 256 + b1)
    if code >= 0xD800 and code <= 0xDBFF and i <= n - 1 then
      local c1, c2 = raw:byte(i, i + 1)
      local low = big_endian and (c1 * 256 + c2) or (c2 * 256 + c1)
      if low >= 0xDC00 and low <= 0xDFFF then
        i = i + 2
        code = 0x10000 + ((code - 0xD800) * 0x400) + (low - 0xDC00)
      else
        code = 0xFFFD
      end
    elseif code >= 0xDC00 and code <= 0xDFFF then
      code = 0xFFFD
    end
    out[#out + 1] = utf8.char(code)
  end
  return table.concat(out)
end

local function load_utf8_text_into_doc(doc, text)
  doc:reset()
  doc.lines = {}
  local i = 1
  local pos = 1
  local len = #text
  while pos <= len do
    local nl = text:find("\n", pos, true)
    local line
    if nl then
      line = text:sub(pos, nl - 1)
      pos = nl + 1
    else
      line = text:sub(pos)
      pos = len + 1
    end
    if line:byte(-1) == 13 then
      line = line:sub(1, -2)
      doc.crlf = true
    end
    doc.lines[i] = line .. "\n"
    doc.highlighter.lines[i] = false
    i = i + 1
    if nl and pos > len then
      -- Trailing newline stays terminating previous line (matches fp:lines() behavior)
      break
    end
  end
  if #doc.lines == 0 then
    doc.lines[1] = "\n"
    doc.highlighter.lines[1] = false
  end
  doc:reset_syntax()
end

local orig_doc_load = Doc.load
function Doc:load(filename)
  local fp = io.open(filename, "rb")
  if not fp then
    return orig_doc_load(self, filename)
  end
  local head = fp:read(3)
  if not head then
    fp:close()
    return orig_doc_load(self, filename)
  end

  local b1, b2, b3 = head:byte(1, 3)
  local is_le  = (b1 == 0xFF and b2 == 0xFE)
  local is_be  = (b1 == 0xFE and b2 == 0xFF)
  local is_bom = (b1 == 0xEF and b2 == 0xBB and b3 == 0xBF)

  if not is_le and not is_be and not is_bom then
    fp:close()
    return orig_doc_load(self, filename)
  end

  local rest = fp:read("*a") or ""
  fp:close()
  local raw = head .. rest

  if is_bom then
    load_utf8_text_into_doc(self, raw:sub(4))
  else
    load_utf8_text_into_doc(self, decode_utf16(raw, is_be))
  end
end
