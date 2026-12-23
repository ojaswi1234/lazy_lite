-- mod-version:3
-- Full VS Code & Project Config Compatibility for Lite XL
-- Supports:
--   1. .vscode/settings.json (global + [lang] overrides, excludes, associations, eol, trim, final newline, python interpreter, terminal env)
--   2. .editorconfig (cascading parent lookup up to root = true, globs, indent, eol, trim_trailing_whitespace, insert_final_newline)
--   3. .vscode/tasks.json & .vscode/launch.json (variable substitution + bottom terminal execution, Ctrl+Shift+B build task)
--   4. .vscode/*.code-snippets (registers project snippets with plugins.snippets)
--   5. *.code-workspace (multi-root folder mounting + workspace settings)
--   6. .devcontainer/devcontainer.json & .devcontainer.json (settings, extensions, forwardPorts, remoteEnv)
--   7. .vscode/extensions.json & .vscode/mcp.json (recommendations + workspace MCP server discovery)

local core    = require "core"
local common  = require "core.common"
local config  = require "core.config"
local command = require "core.command"
local keymap  = require "core.keymap"
local system  = require "system"
local syntax  = require "core.syntax"
local Doc     = require "core.doc"
local DocView = require "core.docview"

local ok_snip, snippets_mod = false, nil
if config.plugins.snippets ~= false then
  ok_snip, snippets_mod = pcall(require, "plugins.snippets")
end

local M = {}

local BASELINE = {
  tab_type       = config.tab_type or "soft",
  indent_size    = config.indent_size or 4,
  line_limit     = config.line_limit or 120,
  ignore_files   = {},
}
for _, pat in ipairs(config.ignore_files or {}) do
  table.insert(BASELINE.ignore_files, pat)
end

local LANG_TO_SYNTAX = {
  python = "Python",
  javascript = "JavaScript",
  javascriptreact = "JSX",
  typescript = "TypeScript",
  typescriptreact = "TSX",
  lua = "Lua",
  rust = "Rust",
  go = "Go",
  c = "C",
  cpp = "C++",
  csharp = "C#",
  java = "Java",
  html = "HTML",
  css = "CSS",
  scss = "SCSS",
  json = "JSON",
  jsonc = "JSON",
  yaml = "YAML",
  markdown = "Markdown",
  shellscript = "Shell script",
  bash = "Shell script",
  powershell = "PowerShell",
  dockerfile = "Dockerfile",
  sql = "SQL",
  toml = "TOML",
}

local LANG_TO_FILES = {
  python = { "%.py$" },
  javascript = { "%.js$", "%.mjs$", "%.cjs$" },
  javascriptreact = { "%.jsx$" },
  typescript = { "%.ts$" },
  typescriptreact = { "%.tsx$" },
  lua = { "%.lua$" },
  rust = { "%.rs$" },
  go = { "%.go$" },
  c = { "%.c$", "%.h$" },
  cpp = { "%.cpp$", "%.hpp$", "%.cc$" },
  html = { "%.html?$" },
  css = { "%.css$" },
  json = { "%.json$" },
  jsonc = { "%.jsonc$" },
  markdown = { "%.md$" },
  shellscript = { "%.sh$" },
  bash = { "%.sh$" },
  powershell = { "%.ps1$" },
  yaml = { "%.ya?ml$" },
  toml = { "%.toml$" },
}

local state = {
  project_dir     = nil,
  settings        = {},
  lang_settings   = {},
  tasks           = {},
  launches        = {},
  extensions      = { recommendations = {}, unwanted = {} },
  mcp_servers     = {},
  devcontainer    = nil,
  workspace_file  = nil,
  forward_ports   = {},
  snippet_keys    = {},
  editorconfig_cache = {},
}

-- ── 1. JSONC Parser (supports // comments, /* */ comments, trailing commas) ─

local function strip_jsonc(raw)
  local out = {}
  local i, len = 1, #raw
  local in_str = false
  local esc = false
  while i <= len do
    local c = raw:sub(i, i)
    if in_str then
      out[#out + 1] = c
      if esc then
        esc = false
      elseif c == "\\" then
        esc = true
      elseif c == '"' then
        in_str = false
      end
      i = i + 1
    else
      if c == '"' then
        in_str = true
        out[#out + 1] = c
        i = i + 1
      elseif c == "/" and raw:sub(i, i + 1) == "//" then
        local nl = raw:find("\n", i + 2, true)
        i = nl and nl or (len + 1)
      elseif c == "/" and raw:sub(i, i + 1) == "/*" then
        local e = raw:find("*/", i + 2, true)
        i = e and (e + 2) or (len + 1)
      else
        out[#out + 1] = c
        i = i + 1
      end
    end
  end
  -- Strip trailing commas before ] or }
  local clean = table.concat(out)
  -- Safe state pass to remove trailing commas only outside strings
  local res = {}
  local j, clen = 1, #clean
  in_str, esc = false, false
  while j <= clen do
    local ch = clean:sub(j, j)
    if in_str then
      res[#res + 1] = ch
      if esc then esc = false
      elseif ch == "\\" then esc = true
      elseif ch == '"' then in_str = false end
      j = j + 1
    elseif ch == '"' then
      in_str = true
      res[#res + 1] = ch
      j = j + 1
    elseif ch == "," then
      local nxt = clean:match("^%s*([}%]])", j + 1)
      if nxt then
        j = j + 1
      else
        res[#res + 1] = ch
        j = j + 1
      end
    else
      res[#res + 1] = ch
      j = j + 1
    end
  end
  return table.concat(res)
end

local function utf8_encode(cp)
  if cp < 0x80 then
    return string.char(cp)
  elseif cp < 0x800 then
    return string.char(0xC0 + math.floor(cp / 64), 0x80 + (cp % 64))
  elseif cp < 0x10000 then
    return string.char(
      0xE0 + math.floor(cp / 4096),
      0x80 + (math.floor(cp / 64) % 64),
      0x80 + (cp % 64)
    )
  else
    return string.char(
      0xF0 + math.floor(cp / 262144),
      0x80 + (math.floor(cp / 4096) % 64),
      0x80 + (math.floor(cp / 64) % 64),
      0x80 + (cp % 64)
    )
  end
end

function M.parse_jsonc(raw)
  if not raw or raw == "" then return nil, "empty input" end
  -- Strip UTF-8 BOM if present
  if raw:sub(1, 3) == "\239\187\191" then raw = raw:sub(4) end
  local str = strip_jsonc(raw)
  local pos = 1
  local len = #str

  local function skip_ws()
    local _, e = str:find("^%s*", pos)
    pos = (e or pos - 1) + 1
  end

  local parse_val

  local function parse_str()
    pos = pos + 1
    local parts = {}
    while pos <= len do
      local c = str:sub(pos, pos)
      if c == '"' then
        pos = pos + 1
        return table.concat(parts)
      elseif c == "\\" then
        local nxt = str:sub(pos + 1, pos + 1)
        if nxt == '"' or nxt == "\\" or nxt == "/" then
          parts[#parts + 1] = nxt; pos = pos + 2
        elseif nxt == "b" then parts[#parts + 1] = "\b"; pos = pos + 2
        elseif nxt == "f" then parts[#parts + 1] = "\f"; pos = pos + 2
        elseif nxt == "n" then parts[#parts + 1] = "\n"; pos = pos + 2
        elseif nxt == "r" then parts[#parts + 1] = "\r"; pos = pos + 2
        elseif nxt == "t" then parts[#parts + 1] = "\t"; pos = pos + 2
        elseif nxt == "u" then
          local hex = str:sub(pos + 2, pos + 5)
          local cp = tonumber(hex, 16)
          if cp then
            parts[#parts + 1] = utf8_encode(cp)
            pos = pos + 6
          else
            parts[#parts + 1] = nxt; pos = pos + 2
          end
        else
          parts[#parts + 1] = nxt; pos = pos + 2
        end
      else
        local sp = str:find('["\\]', pos)
        if sp then
          if sp > pos then parts[#parts + 1] = str:sub(pos, sp - 1) end
          pos = sp
        else
          parts[#parts + 1] = str:sub(pos)
          pos = len + 1
        end
      end
    end
    error("unterminated string")
  end

  local function parse_arr()
    pos = pos + 1
    local arr = {}
    skip_ws()
    if str:sub(pos, pos) == "]" then pos = pos + 1; return arr end
    while pos <= len do
      arr[#arr + 1] = parse_val()
      skip_ws()
      local ch = str:sub(pos, pos)
      if ch == "," then
        pos = pos + 1; skip_ws()
      elseif ch == "]" then
        pos = pos + 1; return arr
      else
        error("expected ',' or ']' in array at " .. pos)
      end
    end
    error("unterminated array")
  end

  local function parse_obj()
    pos = pos + 1
    local obj = {}
    skip_ws()
    if str:sub(pos, pos) == "}" then pos = pos + 1; return obj end
    while pos <= len do
      skip_ws()
      if str:sub(pos, pos) ~= '"' then error("expected string key at " .. pos) end
      local k = parse_str()
      skip_ws()
      if str:sub(pos, pos) ~= ":" then error("expected ':' at " .. pos) end
      pos = pos + 1
      obj[k] = parse_val()
      skip_ws()
      local ch = str:sub(pos, pos)
      if ch == "," then
        pos = pos + 1; skip_ws()
      elseif ch == "}" then
        pos = pos + 1; return obj
      else
        error("expected ',' or '}' in object at " .. pos)
      end
    end
    error("unterminated object")
  end

  parse_val = function()
    skip_ws()
    local c = str:sub(pos, pos)
    if c == '"' then return parse_str()
    elseif c == "{" then return parse_obj()
    elseif c == "[" then return parse_arr()
    elseif str:sub(pos, pos + 3) == "true" then pos = pos + 4; return true
    elseif str:sub(pos, pos + 4) == "false" then pos = pos + 5; return false
    elseif str:sub(pos, pos + 3) == "null" then pos = pos + 4; return nil
    else
      local num_s = str:match("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
      if num_s and #num_s > 0 then
        pos = pos + #num_s
        return tonumber(num_s)
      end
      error("unexpected token near pos " .. pos)
    end
  end

  local ok, val = pcall(parse_val)
  if not ok then return nil, val end
  return val
end

local function read_jsonc_file(path)
  if not path or not system.get_file_info(path) then return nil end
  local f = io.open(path, "rb")
  if not f then return nil end
  local raw = f:read("*a")
  f:close()
  local data = M.parse_jsonc(raw)
  return data
end

-- ── 2. EditorConfig Glob & Cascading Lookup ────────────────────────────────

local function expand_braces(pat)
  local s, e, inner = pat:find("{([^{}]*)}")
  if not s then return { pat } end
  local pre = pat:sub(1, s - 1)
  local suf = pat:sub(e + 1)
  local out = {}
  for alt in (inner .. ","):gmatch("([^,]*),") do
    for _, sub_p in ipairs(expand_braces(pre .. alt .. suf)) do
      out[#out + 1] = sub_p
    end
  end
  return out
end

local function ec_glob_to_lua(glob, has_slash)
  local buf = { has_slash and "^" or "(?:^|/)" }
  -- Lua patterns lack non-capturing group; match whole rel_path or basename cleanly
  local prefix = has_slash and "^" or "(.*[/])?"
  local i, n = 1, #glob
  local parts = { has_slash and "^" or "^.*/?" }
  -- Actually simpler: if no slash, we test basename directly!
  parts = { "^" }
  while i <= n do
    local c = glob:sub(i, i)
    if c == "*" then
      if glob:sub(i, i + 1) == "**" then
        if glob:sub(i + 2, i + 2) == "/" then
          parts[#parts + 1] = ".*"
          i = i + 3
        else
          parts[#parts + 1] = ".*"
          i = i + 2
        end
      else
        parts[#parts + 1] = has_slash and "[^/]*" or ".*"
        i = i + 1
      end
    elseif c == "?" then
      parts[#parts + 1] = has_slash and "[^/]" or "."
      i = i + 1
    elseif c == "[" then
      local close = glob:find("]", i + 1, true)
      if close then
        local inner = glob:sub(i + 1, close - 1)
        if inner:sub(1, 1) == "!" or inner:sub(1, 1) == "^" then
          inner = "^" .. inner:sub(2)
        end
        parts[#parts + 1] = "[" .. inner .. "]"
        i = close + 1
      else
        parts[#parts + 1] = "%["
        i = i + 1
      end
    elseif c:match("[%(%)%.%%%+%-%^%$]") then
      parts[#parts + 1] = "%" .. c
      i = i + 1
    else
      parts[#parts + 1] = c
      i = i + 1
    end
  end
  parts[#parts + 1] = "$"
  return table.concat(parts)
end

local function match_editorconfig_section(section_pat, rel_path, base_name)
  local has_slash = section_pat:find("/", 1, true) ~= nil
  local clean_pat = section_pat:gsub("^/+", "")
  local target = has_slash and rel_path or base_name
  for _, expanded in ipairs(expand_braces(clean_pat)) do
    local lpat = ec_glob_to_lua(expanded, has_slash)
    if target:match(lpat) then return true end
  end
  return false
end

local function parse_editorconfig_file(ec_path)
  local f = io.open(ec_path, "rb")
  if not f then return nil end
  local raw = f:read("*a")
  f:close()
  if not raw then return nil end
  if raw:sub(1, 3) == "\239\187\191" then raw = raw:sub(4) end

  local is_root = false
  local sections = {}
  local cur = nil

  for line in raw:gmatch("[^\r\n]+") do
    local trimmed = line:match("^%s*(.-)%s*$")
    if trimmed ~= "" and not trimmed:match("^[#;]") then
      local sec = trimmed:match("^%[(.-)%]$")
      if sec then
        cur = { pattern = sec, props = {} }
        sections[#sections + 1] = cur
      else
        local k, v = trimmed:match("^([%w_%-]+)%s*=%s*(.-)%s*$")
        if k and v then
          k = k:lower()
          v = v:gsub("%s*[#;].*$", ""):match("^%s*(.-)%s*$"):lower()
          if not cur then
            if k == "root" and v == "true" then is_root = true end
          else
            cur.props[k] = v
          end
        end
      end
    end
  end

  return { dir = common.dirname(ec_path), is_root = is_root, sections = sections }
end

function M.resolve_editorconfig_for_file(abs_path)
  if not abs_path or abs_path == "" then return nil end
  local chain = {}
  local cur_dir = common.dirname(abs_path)
  local depth = 0
  while cur_dir and cur_dir ~= "" and depth < 24 do
    local ec_path = cur_dir .. PATHSEP .. ".editorconfig"
    if system.get_file_info(ec_path) then
      local parsed = parse_editorconfig_file(ec_path)
      if parsed then
        table.insert(chain, 1, parsed) -- root-most first
        if parsed.is_root then break end
      end
    end
    local parent = common.dirname(cur_dir)
    if not parent or parent == cur_dir then break end
    cur_dir = parent
    depth = depth + 1
  end

  if #chain == 0 then return nil end
  local merged = {}
  local base_name = common.basename(abs_path)
  for _, ec in ipairs(chain) do
    local prefix = (ec.dir or ""):gsub("[/\\]+$", "") .. PATHSEP
    local rel = abs_path
    if abs_path:sub(1, #prefix):lower() == prefix:lower() then
      rel = abs_path:sub(#prefix + 1):gsub("\\", "/")
    else
      rel = base_name
    end
    for _, sec in ipairs(ec.sections) do
      if match_editorconfig_section(sec.pattern, rel, base_name) then
        for k, v in pairs(sec.props) do
          if v == "unset" then
            merged[k] = nil
          else
            merged[k] = v
          end
        end
      end
    end
  end
  return merged
end

-- ── 3. Variable Substitution & Path Helpers ────────────────────────────────

local function join_path(base, p)
  if not p or p == "" then return base end
  if p:match("^[%a]:[/\\]") or p:sub(1, 1) == "/" or p:sub(1, 1) == "\\" then
    return p:gsub("/", PATHSEP)
  end
  base = (base or core.project_dir or ""):gsub("[/\\]+$", "")
  return (base .. PATHSEP .. p):gsub("/", PATHSEP)
end

function M.substitute_vars(str, base_dir)
  if type(str) ~= "string" then return str end
  local ws = (base_dir and base_dir ~= "") and base_dir or (state.project_dir or core.project_dir or "")
  ws = ws:gsub("[/\\]+$", "")
  local ws_name = common.basename(ws)

  local doc = (core.active_view and core.active_view.doc) and core.active_view.doc or nil
  local f_abs = (doc and doc.abs_filename) or ""
  local f_dir = (f_abs ~= "") and (common.dirname(f_abs) or ws) or ws
  local f_base = (f_abs ~= "") and common.basename(f_abs) or ""
  local f_noext = f_base:gsub("%.[^%.]+$", "")
  local f_ext = f_base:match("(%.[^%.]+)$") or ""
  local rel_file = f_abs
  if ws ~= "" and f_abs:sub(1, #ws):lower() == ws:lower() then
    rel_file = f_abs:sub(#ws + 2)
  end

  local out = str:gsub("%${([^}]+)}", function(token)
    if token == "workspaceFolder" then return ws
    elseif token == "workspaceFolderBasename" then return ws_name
    elseif token == "file" then return f_abs
    elseif token == "fileDirname" then return f_dir
    elseif token == "fileBasename" then return f_base
    elseif token == "fileBasenameNoExtension" then return f_noext
    elseif token == "fileExtname" then return f_ext
    elseif token == "relativeFile" then return rel_file
    elseif token == "pathSeparator" or token == "/" then return PATHSEP
    elseif token:sub(1, 4) == "env:" then
      return os.getenv(token:sub(5)) or ""
    end
    return "${" .. token .. "}"
  end)
  return out
end

-- ── 4. Apply Workspace Settings & File Rules ───────────────────────────────

local function vscode_exclude_to_lua_pattern(glob)
  if type(glob) ~= "string" or glob == "" then return nil end
  local pat = glob:gsub("^%*%*/", ""):gsub("/%*%*$", "")
  pat = pat:gsub("[%(%)%.%%%+%-%^%$%[%]%?]", "%%%1")
  pat = pat:gsub("%*", ".*")
  return "^" .. pat .. "$"
end

local function apply_settings_table(tbl)
  if type(tbl) ~= "table" then return end
  for k, v in pairs(tbl) do
    local lang_key = type(k) == "string" and k:match("^%[(.+)%]$")
    if lang_key and type(v) == "table" then
      state.lang_settings[lang_key:lower()] = state.lang_settings[lang_key:lower()] or {}
      for lk, lv in pairs(v) do
        state.lang_settings[lang_key:lower()][lk] = lv
      end
    else
      state.settings[k] = v
    end
  end
end

local function find_syntax_by_name(lang_name)
  if not lang_name then return nil end
  local target = LANG_TO_SYNTAX[lang_name:lower()] or lang_name
  local ok_s, syn = pcall(syntax.get, "file." .. target:lower())
  for _, item in ipairs(syntax.items or {}) do
    if item.name and item.name:lower() == target:lower() then
      return item
    end
  end
  return ok_s and syn or nil
end

local function detect_doc_lang_id(doc)
  if not doc then return nil end
  local syn_name = (doc.syntax and doc.syntax.name or ""):lower()
  for lid, sname in pairs(LANG_TO_SYNTAX) do
    if sname:lower() == syn_name then return lid end
  end
  local fname = (doc.abs_filename or doc.filename or ""):lower()
  if fname:match("%.py$") then return "python"
  elseif fname:match("%.tsx$") then return "typescriptreact"
  elseif fname:match("%.ts$") then return "typescript"
  elseif fname:match("%.jsx$") then return "javascriptreact"
  elseif fname:match("%.js$") or fname:match("%.mjs$") then return "javascript"
  elseif fname:match("%.lua$") then return "lua"
  elseif fname:match("%.rs$") then return "rust"
  elseif fname:match("%.go$") then return "go"
  elseif fname:match("%.jsonc?$") then return "json"
  elseif fname:match("%.md$") then return "markdown"
  elseif fname:match("%.ya?ml$") then return "yaml"
  elseif fname:match("%.html?$") then return "html"
  elseif fname:match("%.css$") then return "css"
  end
  return nil
end

local function apply_ignore_excludes()
  local merged = {}
  local seen = {}
  for _, p in ipairs(BASELINE.ignore_files) do
    if not seen[p] then
      seen[p] = true
      merged[#merged + 1] = p
    end
  end
  for _, key in ipairs({ "files.exclude", "search.exclude" }) do
    local ex = state.settings[key]
    if type(ex) == "table" then
      for glob, enabled in pairs(ex) do
        if enabled == true then
          local lpat = vscode_exclude_to_lua_pattern(glob)
          if lpat and not seen[lpat] then
            seen[lpat] = true
            merged[#merged + 1] = lpat
          end
        end
      end
    end
  end
  config.ignore_files = merged
end

local function apply_terminal_and_python_settings(base_dir)
  local interp = state.settings["python.defaultInterpreterPath"] or state.settings["python.pythonPath"]
  if type(interp) == "string" and interp ~= "" then
    core.vscode_python_interpreter = join_path(base_dir, M.substitute_vars(interp, base_dir))
  else
    core.vscode_python_interpreter = nil
  end

  local env_map = {}
  local env_key = (PLATFORM == "Windows") and "terminal.integrated.env.windows"
               or (PLATFORM == "Mac OS X") and "terminal.integrated.env.osx"
               or "terminal.integrated.env.linux"
  if type(state.settings[env_key]) == "table" then
    for k, v in pairs(state.settings[env_key]) do
      if v ~= nil then env_map[k] = M.substitute_vars(tostring(v), base_dir) end
    end
  end
  if state.devcontainer and type(state.devcontainer.remoteEnv) == "table" then
    for k, v in pairs(state.devcontainer.remoteEnv) do
      if v ~= nil then env_map[k] = M.substitute_vars(tostring(v), base_dir) end
    end
  end
  core.vscode_terminal_env = env_map
  core.vscode_forward_ports = state.forward_ports
  core.vscode_mcp_servers = state.mcp_servers
  core.vscode_extensions = state.extensions
end

function M.apply_doc_rules(doc)
  if not doc then return end
  local lid = detect_doc_lang_id(doc)
  local ls = (lid and state.lang_settings[lid]) or {}

  local function get_setting(key)
    if ls[key] ~= nil then return ls[key] end
    return state.settings[key]
  end

  -- 1. files.associations syntax match
  local assoc = state.settings["files.associations"]
  if type(assoc) == "table" and doc.abs_filename then
    local bname = common.basename(doc.abs_filename)
    for glob, target_lang in pairs(assoc) do
      if match_editorconfig_section(glob, bname, bname) then
        local matched_syn = find_syntax_by_name(target_lang)
        if matched_syn then doc.syntax = matched_syn end
        break
      end
    end
  end

  -- 2. Base indent/eol from .vscode/settings.json
  local indent_type = nil
  local indent_size = nil
  local confirmed = false

  local ins_spaces = get_setting("editor.insertSpaces")
  if type(ins_spaces) == "boolean" then
    indent_type = ins_spaces and "soft" or "hard"
    confirmed = true
  end

  local tab_size = get_setting("editor.tabSize")
  if type(tab_size) == "number" and tab_size >= 1 then
    indent_size = math.floor(tab_size)
    confirmed = true
  end

  local eol = get_setting("files.eol")
  if eol == "\r\n" then
    doc.crlf = true
  elseif eol == "\n" then
    doc.crlf = false
  end

  if type(get_setting("files.trimTrailingWhitespace")) == "boolean" then
    doc._vsc_trim_ws = get_setting("files.trimTrailingWhitespace")
  else
    doc._vsc_trim_ws = nil
  end
  if type(get_setting("files.insertFinalNewline")) == "boolean" then
    doc._vsc_final_nl = get_setting("files.insertFinalNewline")
  else
    doc._vsc_final_nl = nil
  end
  if type(get_setting("editor.formatOnSave")) == "boolean" then
    doc._vsc_format_on_save = get_setting("editor.formatOnSave")
  else
    doc._vsc_format_on_save = nil
  end

  -- 3. .editorconfig takes precedence for per-file formatting rules (EditorConfig spec)
  if doc.abs_filename then
    local ec = M.resolve_editorconfig_for_file(doc.abs_filename)
    if ec then
      if ec.indent_style == "space" then
        indent_type = "soft"; confirmed = true
      elseif ec.indent_style == "tab" then
        indent_type = "hard"; confirmed = true
      end
      if ec.indent_size == "tab" and tonumber(ec.tab_width) then
        indent_size = math.floor(tonumber(ec.tab_width)); confirmed = true
      elseif tonumber(ec.indent_size) then
        indent_size = math.floor(tonumber(ec.indent_size)); confirmed = true
      end
      if ec.end_of_line == "crlf" then
        doc.crlf = true
      elseif ec.end_of_line == "lf" then
        doc.crlf = false
      end
      if ec.trim_trailing_whitespace == "true" then
        doc._vsc_trim_ws = true
      elseif ec.trim_trailing_whitespace == "false" then
        doc._vsc_trim_ws = false
      end
      if ec.insert_final_newline == "true" then
        doc._vsc_final_nl = true
      elseif ec.insert_final_newline == "false" then
        doc._vsc_final_nl = false
      end
    end
  end

  if indent_type or indent_size then
    doc.indent_info = {
      type = indent_type or (doc.indent_info and doc.indent_info.type) or config.tab_type,
      size = indent_size or (doc.indent_info and doc.indent_info.size) or config.indent_size,
      confirmed = confirmed or (get_setting("editor.detectIndentation") == false),
    }
  elseif get_setting("editor.detectIndentation") == false then
    doc.indent_info = {
      type = config.tab_type,
      size = config.indent_size,
      confirmed = true,
    }
  end
end

-- ── 5. Project Config Loaders (.vscode, devcontainer, snippets, workspace) ──

local function load_code_snippets_from_dir(vsc_dir)
  if not ok_snip or not snippets_mod or not snippets_mod.add then return end
  local files = system.list_dir(vsc_dir)
  if not files then return end
  table.sort(files)
  for _, fn in ipairs(files) do
    if fn:lower():match("%.code%-snippets$") then
      local data = read_jsonc_file(vsc_dir .. PATHSEP .. fn)
      if type(data) == "table" then
        for name, def in pairs(data) do
          if type(def) == "table" and def.prefix and def.body then
            local tmpl = (type(def.body) == "table") and table.concat(def.body, "\n") or tostring(def.body)
            local prefixes = (type(def.prefix) == "table") and def.prefix or { tostring(def.prefix) }
            local file_pats = nil
            if type(def.scope) == "string" and def.scope ~= "" then
              file_pats = {}
              for lang in def.scope:gmatch("[^,%s]+") do
                local lpats = LANG_TO_FILES[lang:lower()]
                if lpats then
                  for _, p in ipairs(lpats) do file_pats[#file_pats + 1] = p end
                end
              end
              if #file_pats == 0 then file_pats = nil end
            end
            for _, trig in ipairs(prefixes) do
              local s_key = fn .. ":" .. tostring(name) .. ":" .. tostring(trig)
              if not state.snippet_keys[s_key] then
                state.snippet_keys[s_key] = true
                pcall(snippets_mod.add, {
                  trigger  = tostring(trig),
                  format   = "lsp",
                  files    = file_pats,
                  info     = "VS Code Snippet",
                  desc     = tostring(def.description or name),
                  template = tmpl,
                })
              end
            end
          end
        end
      end
    end
  end
end

local function normalize_task(raw_task, base_dir)
  if type(raw_task) ~= "table" then return nil end
  local os_block = (PLATFORM == "Windows") and raw_task.windows
                or (PLATFORM == "Mac OS X") and raw_task.osx
                or raw_task.linux
  local cmd = (type(os_block) == "table" and os_block.command) or raw_task.command
  if not cmd or cmd == "" then return nil end
  local args = (type(os_block) == "table" and os_block.args) or raw_task.args
  local opts = (type(os_block) == "table" and os_block.options) or raw_task.options or {}

  local parts = { M.substitute_vars(tostring(cmd), base_dir) }
  if type(args) == "table" then
    for _, a in ipairs(args) do
      local sv = M.substitute_vars(tostring(a), base_dir)
      if sv:find("%s") and not sv:match('^".*"$') then sv = '"' .. sv .. '"' end
      parts[#parts + 1] = sv
    end
  end
  local grp = raw_task.group
  local is_build = (grp == "build") or (type(grp) == "table" and grp.kind == "build")
  local is_default = (type(grp) == "table" and grp.isDefault == true)
  return {
    label = raw_task.label or cmd,
    cmd = table.concat(parts, " "),
    cwd = opts.cwd and join_path(base_dir, M.substitute_vars(opts.cwd, base_dir)) or base_dir,
    env = opts.env,
    is_build = is_build,
    is_default = is_default,
  }
end

local function load_dotenv_map(env_path)
  local map = {}
  local f = io.open(env_path, "rb")
  if not f then return map end
  local raw = f:read("*a")
  f:close()
  for line in (raw or ""):gmatch("[^\r\n]+") do
    local t = line:match("^%s*(.-)%s*$")
    if t ~= "" and not t:match("^#") then
      local k, v = t:match("^([%a_][%w_]*)%s*=%s*(.-)%s*$")
      if k then
        v = v:gsub('^"(.-)"$', "%1"):gsub("^'(.-)'$", "%1")
        map[k] = v
      end
    end
  end
  return map
end

local function normalize_launch(cfg, base_dir)
  if type(cfg) ~= "table" then return nil end
  local ltype = (cfg.type or ""):lower()
  local parts = {}
  local py_bin = core.vscode_python_interpreter
              or (state.project_dir and (
                    system.get_file_info(state.project_dir .. PATHSEP .. ".venv" .. PATHSEP .. "Scripts" .. PATHSEP .. "python.exe") and (state.project_dir .. PATHSEP .. ".venv" .. PATHSEP .. "Scripts" .. PATHSEP .. "python.exe")
                 or system.get_file_info(state.project_dir .. PATHSEP .. ".venv" .. PATHSEP .. "bin" .. PATHSEP .. "python") and (state.project_dir .. PATHSEP .. ".venv" .. PATHSEP .. "bin" .. PATHSEP .. "python")
                 ))
              or (PLATFORM == "Windows" and "python" or "python3")

  if cfg.runtimeExecutable then
    parts[#parts + 1] = M.substitute_vars(tostring(cfg.runtimeExecutable), base_dir)
  elseif ltype:find("python", 1, true) or ltype == "debugpy" then
    parts[#parts + 1] = (cfg.python and M.substitute_vars(cfg.python, base_dir)) or py_bin
    if cfg.module then
      parts[#parts + 1] = "-m"
      parts[#parts + 1] = M.substitute_vars(tostring(cfg.module), base_dir)
    end
  elseif ltype == "node" or ltype == "pwa-node" then
    parts[#parts + 1] = "node"
  elseif ltype == "go" then
    parts[#parts + 1] = "go"
    parts[#parts + 1] = "run"
  end

  if cfg.program then
    local prog = M.substitute_vars(tostring(cfg.program), base_dir)
    if prog:find("%s") and not prog:match('^".*"$') then prog = '"' .. prog .. '"' end
    parts[#parts + 1] = prog
  end

  if type(cfg.args) == "table" then
    for _, a in ipairs(cfg.args) do
      local sv = M.substitute_vars(tostring(a), base_dir)
      if sv:find("%s") and not sv:match('^".*"$') then sv = '"' .. sv .. '"' end
      parts[#parts + 1] = sv
    end
  end

  if #parts == 0 then return nil end
  local env = {}
  if cfg.envFile then
    local ef = join_path(base_dir, M.substitute_vars(tostring(cfg.envFile), base_dir))
    for k, v in pairs(load_dotenv_map(ef)) do env[k] = v end
  end
  if type(cfg.env) == "table" then
    for k, v in pairs(cfg.env) do
      if v ~= nil then env[k] = M.substitute_vars(tostring(v), base_dir) end
    end
  end
  return {
    name = cfg.name or "Launch",
    type = cfg.type or "custom",
    cmd  = table.concat(parts, " "),
    cwd  = cfg.cwd and join_path(base_dir, M.substitute_vars(cfg.cwd, base_dir)) or base_dir,
    env  = env,
  }
end

local function mount_workspace_folders(ws_path, ws_data)
  if type(ws_data) ~= "table" or type(ws_data.folders) ~= "table" then return 0 end
  local ws_dir = common.dirname(ws_path) or core.project_dir
  local added = 0
  local existing = {}
  for _, pdir in ipairs(core.project_directories or {}) do
    existing[(pdir.name or ""):gsub("[/\\]+$", ""):lower()] = true
  end
  for _, entry in ipairs(ws_data.folders) do
    local fp = type(entry) == "table" and entry.path or nil
    if fp and fp ~= "" then
      local abs = system.absolute_path(join_path(ws_dir, fp)) or join_path(ws_dir, fp)
      local info = system.get_file_info(abs)
      if info and info.type == "dir" then
        local norm = abs:gsub("[/\\]+$", ""):lower()
        if not existing[norm] then
          existing[norm] = true
          pcall(core.add_project_directory, abs)
          added = added + 1
        end
      end
    end
  end
  return added
end

function M.open_workspace_file(ws_path)
  local data = read_jsonc_file(ws_path)
  if type(data) ~= "table" then
    core.warn("[VS Code Compat] Invalid workspace file: %s", tostring(ws_path))
    return false
  end
  state.workspace_file = ws_path
  local mounted = mount_workspace_folders(ws_path, data)
  if type(data.settings) == "table" then
    apply_settings_table(data.settings)
    apply_ignore_excludes()
    apply_terminal_and_python_settings(common.dirname(ws_path) or state.project_dir)
  end
  if type(data.tasks) == "table" and type(data.tasks.tasks) == "table" then
    for _, t in ipairs(data.tasks.tasks) do
      local nt = normalize_task(t, common.dirname(ws_path))
      if nt then state.tasks[#state.tasks + 1] = nt end
    end
  end
  if type(data.launch) == "table" and type(data.launch.configurations) == "table" then
    for _, c in ipairs(data.launch.configurations) do
      local nc = normalize_launch(c, common.dirname(ws_path))
      if nc then state.launches[#state.launches + 1] = nc end
    end
  end
  for _, doc in ipairs(core.docs or {}) do
    M.apply_doc_rules(doc)
  end
  core.log("[VS Code Compat] Loaded workspace '%s' (%d folder(s) added)", common.basename(ws_path), mounted)
  core.redraw = true
  return true
end

function M.reload_project(project_dir)
  local dir = (project_dir and project_dir ~= "") and project_dir or core.project_dir
  if not dir or dir == "" then return end
  dir = dir:gsub("[/\\]+$", "")

  -- Restore global baseline before layering this project's overrides
  config.tab_type     = BASELINE.tab_type
  config.indent_size  = BASELINE.indent_size
  config.line_limit   = BASELINE.line_limit
  config.ignore_files = {}
  for _, p in ipairs(BASELINE.ignore_files) do
    table.insert(config.ignore_files, p)
  end

  state.project_dir   = dir
  state.settings      = {}
  state.lang_settings = {}
  state.tasks         = {}
  state.launches      = {}
  state.extensions    = { recommendations = {}, unwanted = {} }
  state.mcp_servers   = {}
  state.devcontainer  = nil
  state.forward_ports = {}
  state.workspace_file = nil

  -- 1. DevContainer (.devcontainer/devcontainer.json or .devcontainer.json)
  local dc_path = dir .. PATHSEP .. ".devcontainer" .. PATHSEP .. "devcontainer.json"
  if not system.get_file_info(dc_path) then
    dc_path = dir .. PATHSEP .. ".devcontainer.json"
  end
  local dc = read_jsonc_file(dc_path)
  if type(dc) == "table" then
    state.devcontainer = dc
    if type(dc.customizations) == "table" and type(dc.customizations.vscode) == "table" then
      local v = dc.customizations.vscode
      if type(v.settings) == "table" then apply_settings_table(v.settings) end
      if type(v.extensions) == "table" then
        for _, ext in ipairs(v.extensions) do
          table.insert(state.extensions.recommendations, ext)
        end
      end
    end
    if type(dc.forwardPorts) == "table" then
      for _, p in ipairs(dc.forwardPorts) do
        table.insert(state.forward_ports, p)
      end
    end
  end

  -- 2. .code-workspace in project root (apply settings/folders if present)
  local root_entries = system.list_dir(dir) or {}
  table.sort(root_entries)
  for _, fn in ipairs(root_entries) do
    if fn:lower():match("%.code%-workspace$") then
      state.workspace_file = dir .. PATHSEP .. fn
      local ws_data = read_jsonc_file(state.workspace_file)
      if type(ws_data) == "table" then
        if type(ws_data.settings) == "table" then apply_settings_table(ws_data.settings) end
        mount_workspace_folders(state.workspace_file, ws_data)
      end
      break
    end
  end

  -- 3. .vscode/settings.json (overrides workspace/devcontainer defaults)
  local vsc_dir = dir .. PATHSEP .. ".vscode"
  if system.get_file_info(vsc_dir) then
    local settings_data = read_jsonc_file(vsc_dir .. PATHSEP .. "settings.json")
    if type(settings_data) == "table" then
      apply_settings_table(settings_data)
    end

    -- 4. .vscode/tasks.json
    local tasks_data = read_jsonc_file(vsc_dir .. PATHSEP .. "tasks.json")
    if type(tasks_data) == "table" and type(tasks_data.tasks) == "table" then
      for _, t in ipairs(tasks_data.tasks) do
        local nt = normalize_task(t, dir)
        if nt then state.tasks[#state.tasks + 1] = nt end
      end
    end

    -- 5. .vscode/launch.json
    local launch_data = read_jsonc_file(vsc_dir .. PATHSEP .. "launch.json")
    if type(launch_data) == "table" and type(launch_data.configurations) == "table" then
      for _, c in ipairs(launch_data.configurations) do
        local nc = normalize_launch(c, dir)
        if nc then state.launches[#state.launches + 1] = nc end
      end
    end

    -- 6. .vscode/extensions.json
    local ext_data = read_jsonc_file(vsc_dir .. PATHSEP .. "extensions.json")
    if type(ext_data) == "table" then
      if type(ext_data.recommendations) == "table" then
        for _, ext in ipairs(ext_data.recommendations) do
          table.insert(state.extensions.recommendations, ext)
        end
      end
      if type(ext_data.unwantedRecommendations) == "table" then
        for _, ext in ipairs(ext_data.unwantedRecommendations) do
          table.insert(state.extensions.unwanted, ext)
        end
      end
    end

    -- 7. .vscode/mcp.json (supports both "servers" and "mcpServers")
    local mcp_data = read_jsonc_file(vsc_dir .. PATHSEP .. "mcp.json")
    if type(mcp_data) == "table" then
      local srv_tbl = mcp_data.servers or mcp_data.mcpServers
      if type(srv_tbl) == "table" then
        for name, cfg in pairs(srv_tbl) do
          if type(cfg) == "table" then
            state.mcp_servers[name] = cfg
          end
        end
      end
    end

    -- 8. .vscode/*.code-snippets
    load_code_snippets_from_dir(vsc_dir)
  end

  -- Apply global editor settings from merged settings.json
  if type(state.settings["editor.insertSpaces"]) == "boolean" then
    config.tab_type = state.settings["editor.insertSpaces"] and "soft" or "hard"
  end
  if type(state.settings["editor.tabSize"]) == "number" and state.settings["editor.tabSize"] >= 1 then
    config.indent_size = math.floor(state.settings["editor.tabSize"])
  end
  if type(state.settings["editor.rulers"]) == "table" and type(state.settings["editor.rulers"][1]) == "number" then
    config.line_limit = math.floor(state.settings["editor.rulers"][1])
  end

  apply_ignore_excludes()
  apply_terminal_and_python_settings(dir)

  for _, doc in ipairs(core.docs or {}) do
    M.apply_doc_rules(doc)
  end
end

-- ── 6. Doc Hooks & Live Config Reload ──────────────────────────────────────

local old_doc_new = Doc.new
function Doc:new(filename, abs_filename, new_file)
  old_doc_new(self, filename, abs_filename, new_file)
  M.apply_doc_rules(self)
end

local old_doc_load = Doc.load
function Doc:load(filename)
  old_doc_load(self, filename)
  M.apply_doc_rules(self)
end

local function is_project_config_file(abs_path)
  if not abs_path then return false end
  local b = common.basename(abs_path):lower()
  if b == ".editorconfig" or b == "devcontainer.json" or b == ".devcontainer.json" or b:match("%.code%-workspace$") then
    return true
  end
  if abs_path:lower():find("%.vscode[/\\]") then
    return true
  end
  return false
end

local old_doc_save = Doc.save
function Doc:save(filename, abs_filename)
  local target_abs = abs_filename or self.abs_filename

  -- Format on save if enabled in .vscode/settings.json and LSP is ready
  if self._vsc_format_on_save and core.active_view and core.active_view.doc == self and command.map["lsp:format-document"] then
    if command.is_valid("lsp:format-document") then
      pcall(command.perform, "lsp:format-document")
    end
  end

  -- Enforce trim_trailing_whitespace / files.trimTrailingWhitespace cleanly
  if self._vsc_trim_ws then
    for i = 1, #self.lines do
      local line = self.lines[i]
      local trimmed = line:gsub("[ \t]+(\r?\n?)$", "%1")
      if trimmed ~= line then
        self.lines[i] = trimmed
      end
    end
  end

  -- Enforce insert_final_newline / files.insertFinalNewline
  if self._vsc_final_nl and #self.lines > 0 then
    local last = self.lines[#self.lines]
    if last:sub(-1) ~= "\n" then
      self.lines[#self.lines] = last .. "\n"
    end
  end

  old_doc_save(self, filename, abs_filename)

  if is_project_config_file(target_abs or self.abs_filename) then
    M.reload_project(core.project_dir)
  else
    M.apply_doc_rules(self)
  end
end

local old_open_folder_project = core.open_folder_project
function core.open_folder_project(dir_path_abs)
  old_open_folder_project(dir_path_abs)
  M.reload_project(dir_path_abs)
end

-- ── 7. Terminal Execution Helpers for Tasks & Launch Configs ───────────────

local function run_in_terminal(cmd_str, cwd, env)
  local ok_t, term_mod = pcall(require, "plugins.toggle_terminal")
  if not ok_t or not term_mod or not term_mod.get_instance then
    core.warn("[VS Code Compat] toggle_terminal plugin unavailable.")
    return false
  end
  local tv = term_mod.get_instance()
  if not tv then
    command.perform("terminal:toggle")
    tv = term_mod.get_instance()
  elseif not tv.visible then
    command.perform("terminal:toggle")
  end
  if not tv then return false end

  local parts = {}
  if cwd and cwd ~= "" and cwd ~= core.project_dir then
    if PLATFORM == "Windows" then
      parts[#parts + 1] = "Set-Location -LiteralPath '" .. cwd:gsub("'", "''") .. "'"
    else
      parts[#parts + 1] = "cd '" .. cwd:gsub("'", "'\\''") .. "'"
    end
  end
  if type(env) == "table" then
    for k, v in pairs(env) do
      if type(k) == "string" and k:match("^[%a_][%w_]*$") and v ~= nil then
        if PLATFORM == "Windows" then
          parts[#parts + 1] = "$env:" .. k .. "='" .. tostring(v):gsub("'", "''") .. "'"
        else
          parts[#parts + 1] = "export " .. k .. "='" .. tostring(v):gsub("'", "'\\''") .. "'"
        end
      end
    end
  end
  parts[#parts + 1] = cmd_str
  local sep = (PLATFORM == "Windows") and "; " or " && "
  tv:run(table.concat(parts, sep))
  return true
end

-- ── 8. Commands & Keymaps ──────────────────────────────────────────────────

command.add(nil, {
  ["vscode:reload-config"] = function()
    M.reload_project(core.project_dir)
    core.log("[VS Code Compat] Reloaded project config (.vscode / .editorconfig / .devcontainer).")
  end,

  ["vscode:run-task"] = function()
    if #state.tasks == 0 then
      M.reload_project(core.project_dir)
    end
    if #state.tasks == 0 then
      core.warn("[VS Code Compat] No tasks found in .vscode/tasks.json")
      return
    end
    core.command_view:enter("Run VS Code Task", {
      submit = function(_, item)
        if item and item.task then
          run_in_terminal(item.task.cmd, item.task.cwd, item.task.env)
        end
      end,
      suggest = function(text)
        local labels = {}
        local by_label = {}
        for _, t in ipairs(state.tasks) do
          local lbl = t.label .. (t.is_build and " [build]" or "")
          labels[#labels + 1] = lbl
          by_label[lbl] = t
        end
        local res = {}
        for _, m in ipairs(common.fuzzy_match(labels, text)) do
          res[#res + 1] = { text = m, task = by_label[m] }
        end
        return res
      end,
    })
  end,

  ["vscode:run-build-task"] = function()
    if #state.tasks == 0 then M.reload_project(core.project_dir) end
    local chosen = nil
    for _, t in ipairs(state.tasks) do
      if t.is_build and t.is_default then chosen = t; break end
      if t.is_build and not chosen then chosen = t end
    end
    if chosen then
      run_in_terminal(chosen.cmd, chosen.cwd, chosen.env)
    else
      command.perform("vscode:run-task")
    end
  end,

  ["vscode:run-launch"] = function()
    if #state.launches == 0 then M.reload_project(core.project_dir) end
    if #state.launches == 0 then
      core.warn("[VS Code Compat] No configurations found in .vscode/launch.json")
      return
    end
    core.command_view:enter("Run VS Code Launch Configuration", {
      submit = function(_, item)
        if item and item.cfg then
          run_in_terminal(item.cfg.cmd, item.cfg.cwd, item.cfg.env)
        end
      end,
      suggest = function(text)
        local labels = {}
        local by_label = {}
        for _, c in ipairs(state.launches) do
          local lbl = string.format("%s (%s)", c.name, c.type)
          labels[#labels + 1] = lbl
          by_label[lbl] = c
        end
        local res = {}
        for _, m in ipairs(common.fuzzy_match(labels, text)) do
          res[#res + 1] = { text = m, cfg = by_label[m] }
        end
        return res
      end,
    })
  end,

  ["vscode:open-workspace"] = function()
    if state.workspace_file and system.get_file_info(state.workspace_file) then
      M.open_workspace_file(state.workspace_file)
      return
    end
    core.command_view:enter("Path to .code-workspace file", {
      text = (core.project_dir or "") .. PATHSEP,
      submit = function(text)
        if text and text ~= "" then M.open_workspace_file(text) end
      end,
    })
  end,

  ["vscode:inspect-config"] = function()
    local mcp_n = 0
    for _ in pairs(state.mcp_servers) do mcp_n = mcp_n + 1 end
    core.log(
      "[VS Code Compat] Project=%s | indent=%s/%d | tasks=%d | launches=%d | mcp=%d | ports=%d | exts=%d",
      tostring(state.project_dir),
      tostring(config.tab_type),
      tonumber(config.indent_size) or 4,
      #state.tasks,
      #state.launches,
      mcp_n,
      #state.forward_ports,
      #state.extensions.recommendations
    )
  end,
})

keymap.add({
  ["ctrl+shift+b"] = "vscode:run-build-task",
})

-- Load current project config on plugin startup
core.add_thread(function()
  M.reload_project(core.project_dir)
end)

M.state = state
return M
