-- Store diagnostic messages received by an LSP.
-- @copyright Jefferson Gonzalez
-- @license MIT

local core = require "core"
local config = require "core.config"
local util = require "plugins.lsp.util"
local Timer = require "plugins.lsp.timer"

---@class lsp.diagnostics
local diagnostics = {}

---@class lsp.diagnostics.position
---@field line integer
---@field character integer

---@class lsp.diagnostics.range
---@field start lsp.diagnostics.position
---@field end lsp.diagnostics.position

---@class lsp.diagnostics.severity
---@field ERROR integer
---@field WARNING integer
---@field INFO integer
---@field HINT integer
diagnostics.severity = {
  ERROR = 1,
  WARNING = 2,
  INFO = 3,
  HINT = 4
}

---@alias lsp.diagnostics.severity_code
---|>`diagnostics.severity.ERROR`
---| `diagnostics.severity.WARNING`
---| `diagnostics.severity.INFO`
---| `diagnostics.severity.HINT`

---@class lsp.diagnostics.code_description
---@field href string

---@class lsp.diagnostics.tag
---@field UNNECESSARY integer
---@field DEPRECATED integer
diagnostics.tag = {
  UNNECESSARY = 1,
  DEPRECATED = 2
}

---@alias lsp.diagnostics.tag_code
---|>`diagnostics.tag.UNNECESSARY`
---| `diagnostics.tag.DEPRECATED`

---@class lsp.diagnostics.location
---@field uri string
---@field range lsp.diagnostics.range

---@class lsp.diagnostics.related_information
---@field location lsp.diagnostics.location
---@field message string

---A diagnostic message.
---@class lsp.diagnostics.message
---@field range lsp.diagnostics.position
---@field severity? lsp.diagnostics.severity_code | integer
---@field code? integer | string
---@field codeDescription? lsp.diagnostics.code_description
---@field source? string
---@field message string
---@field tags? lsp.diagnostics.tag_code[]
---@field relatedInformation? lsp.diagnostics.related_information[]
---@field data? any

---A diagnostic item.
---@class lsp.diagnostics.item
---@field filename string
---@field messages lsp.diagnostics.message[]

---@type table<integer, lsp.diagnostics.item>
diagnostics.list = {}

---@type integer
diagnostics.count = 0

-- Try to load lintplus plugin if available for diagnostics rendering
local lintplus_found, lintplus = nil, nil
if config.plugins.lintplus ~= false then
  lintplus_found, lintplus = pcall(require, "plugins.lintplus")
end
local lintplus_kinds = { "error", "warning", "info", "hint" }

---List of linplus coroutines to delay messages population
---@type table<string,lsp.timer>
local lintplus_delays = {}

---Used to set proper diagnostic type on lintplus
---@type table<integer, string>
diagnostics.lintplus_kinds = lintplus_kinds

---@type boolean
diagnostics.lintplus_found = lintplus_found

---@param a lsp.diagnostics.message
---@param b lsp.diagnostics.message
local function sort_helper(a, b)
  local a_severity = a.severity or diagnostics.severity.ERROR
  local b_severity = b.severity or diagnostics.severity.ERROR
  if a_severity ~= b_severity then return a_severity < b_severity end
  local a_line = (a.range and a.range.start and a.range.start.line) or 0
  local b_line = (b.range and b.range.start and b.range.start.line) or 0
  if a_line ~= b_line then return a_line < b_line end
  local a_col = (a.range and a.range.start and a.range.start.character) or 0
  local b_col = (b.range and b.range.start and b.range.start.character) or 0
  if a_col ~= b_col then return a_col < b_col end
  return tostring(a.message or "") < tostring(b.message or "")
end

---Normalize path to absolute form safely (handles Windows forward-slash drive paths).
---@param filename string|nil
---@return string|nil
local function safe_abs_path(filename)
  if not filename or filename == "" then return nil end
  local f = filename
  if PLATFORM == "Windows" then
    f = f:gsub("/", "\\")
    if f:match("^%a:\\") then
      return f
    end
  end
  return core.project_absolute_path(f)
end

---Normalize path key for case-insensitive lookup on Windows.
---@param filename string|nil
---@return string|nil
local function path_key(filename)
  local p = safe_abs_path(filename)
  if not p then return nil end
  p = p:gsub("\\", "/")
  if PLATFORM == "Windows" then p = p:lower() end
  return p
end

---Merge & deduplicate per-server diagnostics for an entry.
local function rebuild_merged(entry)
  local merged = {}
  local seen = {}
  if entry.by_server then
    for srv_name, list in pairs(entry.by_server) do
      for _, msg in ipairs(list) do
        local r = msg.range or {}
        local s = r.start or {}
        local e = r["end"] or s
        local text = tostring(msg.message or "")
        local dedup_key = string.format(
          "%d:%d:%d:%d:%s",
          s.line or 0, s.character or 0,
          e.line or 0, e.character or 0,
          text:lower():gsub("%s+", " ")
        )
        if not seen[dedup_key] then
          seen[dedup_key] = true
          if not msg._server_name and srv_name ~= "_default" then
            msg._server_name = srv_name
          end
          table.insert(merged, msg)
        end
      end
    end
  end
  table.sort(merged, sort_helper)
  entry.messages = merged
  return merged
end

---Helper to catch some trange occurances where nil is given as filename
---@param filename string|nil
---@return string | nil
local function get_absolute_path(filename)
  if not filename then
    core.error(
      "[LSP Diagnostics]: nil filename given",
      tostring(filename)
    )
    return nil
  end
  return safe_abs_path(filename)
end

---Get the position of diagnostics associated to a file.
---@param filename string
---@return integer | nil
function diagnostics.get_index(filename)
  ---@cast filename +nil
  local key = path_key(filename)
  if not key then return nil end
  for index, diagnostic in ipairs(diagnostics.list) do
    local dkey = diagnostic._key or path_key(diagnostic.filename)
    if dkey == key then
      return index
    end
  end
  return nil
end

---Get the diagnostics associated to a file.
---@param filename string
---@param severity? lsp.diagnostics.severity_code | integer
---@return lsp.diagnostics.message[] | nil
function diagnostics.get(filename, severity)
  local index = diagnostics.get_index(filename)
  if not index then return nil end
  local diagnostic = diagnostics.list[index]
  if not severity then return diagnostic.messages end

  local results = {}
  for _, message in ipairs(diagnostic.messages) do
    if (message.severity or diagnostics.severity.ERROR) == severity then
      table.insert(results, message)
    end
  end

  return #results > 0 and results or nil
end

---Adds a new list of diagnostics associated to a file & server (merging across servers).
---@param filename string
---@param messages lsp.diagnostics.message[]
---@param server_name? string
---@return boolean
function diagnostics.add(filename, messages, server_name)
  local index = diagnostics.get_index(filename)

  ---@cast filename +nil
  local abs = get_absolute_path(filename)
  if not abs then return false end
  local key = path_key(abs)
  local srv = (server_name and server_name ~= "") and server_name or "_default"

  if not index then
    local entry = {
      filename = abs,
      _key = key,
      by_server = { [srv] = messages or {} },
      messages = {},
    }
    rebuild_merged(entry)
    diagnostics.count = diagnostics.count + 1
    table.insert(diagnostics.list, entry)
  else
    local entry = diagnostics.list[index]
    entry.filename = abs
    entry._key = key
    entry.by_server = entry.by_server or {}
    entry.by_server[srv] = messages or {}
    rebuild_merged(entry)
  end

  return true
end

---Removes diagnostics associated to a file (optionally scoped to a single server).
---@param filename string
---@param server_name? string
---@return integer remaining_count
function diagnostics.clear(filename, server_name)
  local index = diagnostics.get_index(filename)
  if not index then return 0 end

  local entry = diagnostics.list[index]
  if server_name and server_name ~= "" and entry.by_server then
    entry.by_server[server_name] = nil
    local has_any = false
    for _ in pairs(entry.by_server) do has_any = true; break end
    if has_any then
      local merged = rebuild_merged(entry)
      if #merged > 0 then
        return #merged
      end
    end
  end

  table.remove(diagnostics.list, index)
  diagnostics.count = math.max(0, diagnostics.count - 1)
  return 0
end

---Removes all diagnostics published by a specific server across all files.
---@param server_name string
function diagnostics.clear_server(server_name)
  if not server_name or server_name == "" then return end
  for i = #diagnostics.list, 1, -1 do
    local entry = diagnostics.list[i]
    if entry.by_server and entry.by_server[server_name] then
      local fname = entry.filename
      local rem = diagnostics.clear(fname, server_name)
      if lintplus_found then
        if rem > 0 then
          diagnostics.lintplus_populate(fname)
        else
          diagnostics.lintplus_clear_messages(fname, true)
        end
      end
    end
  end
  core.redraw = true
end

---Get the amount of diagnostics associated to a file.
---@param filename string
---@param severity? lsp.diagnostics.severity_code | integer
function diagnostics.get_messages_count(filename, severity)
  local index = diagnostics.get_index(filename)

  if not index then return 0 end

  if not severity then return #diagnostics.list[index].messages end

  local count = 0
  for _, message in ipairs(diagnostics.list[index].messages) do
    if (message.severity or diagnostics.severity.ERROR) == severity then
      count = count + 1
    end
  end

  return count
end

---@param doc core.doc
function diagnostics.lintplus_init_doc(doc)
  if lintplus_found then
    lintplus.init_doc(doc.filename, doc)
  end
end

---Format diagnostic message with source & optional code for clarity.
local function format_diag_text(message)
  local text = tostring(message.message or "")
  local src = message.source or message._server_name
  local code = message.code
  if type(code) == "table" then code = code.value end
  local tag = ""
  if src and src ~= "" then
    tag = tostring(src)
    if code and tostring(code) ~= "" then
      tag = tag .. " " .. tostring(code)
    end
  elseif code and tostring(code) ~= "" then
    tag = tostring(code)
  end
  if tag ~= "" then
    return "[" .. tag .. "] " .. text
  end
  return text
end

---Remove registered diagnostics from lintplus for the given file or for
---all files if no filename is given.
---@param filename? string
---@param force? boolean
function diagnostics.lintplus_clear_messages(filename, force)
  if lintplus_found then
    local key = filename and path_key(filename) or nil
    if key and lintplus_delays[key] then
      if force then
        lintplus_delays[key]:stop()
        lintplus_delays[key] = nil
      elseif lintplus_delays[key]:running() then
        return
      end
    end
    if filename then
      lintplus.clear_messages(safe_abs_path(filename))
    else
      for k, t in pairs(lintplus_delays) do
        t:stop()
        lintplus_delays[k] = nil
      end
      for fname, _ in pairs(lintplus.messages) do
        lintplus.clear_messages(fname)
      end
    end
    core.redraw = true
  end
end

---@param filename? string
function diagnostics.lintplus_populate(filename)
  if lintplus_found then
    diagnostics.lintplus_clear_messages(filename, true)

    local function push_for_file(abs_file, messages)
      if not messages or #messages == 0 then return end
      local doc = util.get_open_doc(abs_file)
      local fname = safe_abs_path(abs_file)
      for _, message in ipairs(messages) do
        local line, col = util.toselection(message.range, doc)
        local kind = lintplus_kinds[message.severity or diagnostics.severity.ERROR] or "error"
        local text = format_diag_text(message)
        lintplus.add_message(fname, line, col, kind, text, nil, message.source or message._server_name)
      end
    end

    if not filename then
      for _, diagnostic in ipairs(diagnostics.list) do
        push_for_file(diagnostic.filename, diagnostic.messages)
      end
    else
      push_for_file(filename, diagnostics.get(filename))
    end
    core.redraw = true
  end
end

---@param filename string
function diagnostics.lintplus_populate_delayed(filename)
  if lintplus_found then
    local key = path_key(filename) or filename
    local abs = safe_abs_path(filename)
    if not lintplus_delays[key] then
      lintplus_delays[key] = Timer(
        config.plugins.lsp.diagnostics_delay or 500,
        true
      )
      lintplus_delays[key].on_timer = function()
        lintplus_delays[key] = nil
        diagnostics.lintplus_populate(abs)
      end
      lintplus_delays[key]:start()
    else
      lintplus_delays[key]:reset()
      lintplus_delays[key]:start()
    end
  end
end


return diagnostics
