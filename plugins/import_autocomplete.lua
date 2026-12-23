-- mod-version:3
-- plugins/import_autocomplete.lua
-- Lightweight, pure-Lua project-local import & export autocomplete helper for Lite XL.
-- Supports Python (`from ... import ...`, `import ...`, relative imports, auto-import)
-- and JS/TS/JSX/TSX (`import { ... } from "..."`, `import ... from "..."`,
-- `import * as ... from "..."`, relative paths, re-exports, auto-import, and templates).
-- Zero daemons, zero background polling, mtime-cached per-file export extraction.

local core = require "core"
local config = require "core.config"
local system = require "system"

local M = {}

local MAX_FILES = 600
local MAX_DEPTH = 8
local MAX_FILE_BYTES = 262144 -- 256 KB cap per scanned file
local DIR_CACHE_TTL = 4.0     -- seconds before rescanning directory tree

local IGNORE_DIRS = {
  [".git"] = true, [".hg"] = true, [".svn"] = true,
  ["node_modules"] = true, ["__pycache__"] = true,
  [".venv"] = true, ["venv"] = true, ["env"] = true, [".tox"] = true,
  [".pytest_cache"] = true, [".mypy_cache"] = true, [".ruff_cache"] = true,
  ["dist"] = true, ["build"] = true, ["out"] = true, ["target"] = true,
  ["vendor"] = true, [".next"] = true, [".nuxt"] = true, [".svelte-kit"] = true,
  [".terraform"] = true, [".gradle"] = true, [".idea"] = true, [".vscode"] = true,
  [".cache"] = true, ["coverage"] = true, [".gemini"] = true, ["tempfiles"] = true,
}

local PY_EXTS = { py = true, pyi = true }
local JS_EXTS = { ts = true, tsx = true, js = true, jsx = true, mjs = true, cjs = true, mts = true, cts = true }
local JS_EXT_ORDER = { ".ts", ".tsx", ".js", ".jsx", ".mts", ".cts", ".mjs", ".cjs" }
local C_EXTS = { c = true, h = true, cpp = true, cc = true, cxx = true, hpp = true, hxx = true, hh = true, ["c++"] = true, ["h++"] = true, inl = true }
local C_HDR_EXTS = { h = true, hpp = true, hxx = true, hh = true, ["h++"] = true, inl = true }

local C_STD_HEADERS = {
  "stdio.h", "stdlib.h", "string.h", "stdint.h", "stdbool.h", "stddef.h",
  "math.h", "ctype.h", "time.h", "limits.h", "float.h", "errno.h",
  "assert.h", "signal.h", "inttypes.h", "stdarg.h",
}
local CPP_STD_HEADERS = {
  "iostream", "iomanip", "fstream", "sstream", "string", "string_view",
  "vector", "array", "deque", "list", "forward_list", "set", "unordered_set",
  "map", "unordered_map", "multiset", "multimap", "stack", "queue",
  "algorithm", "numeric", "functional", "utility", "tuple", "pair",
  "memory", "optional", "variant", "any", "bitset", "limits", "cmath",
  "cstdio", "cstdlib", "cstring", "cstdint", "cctype", "climits", "cassert",
  "ctime", "chrono", "thread", "mutex", "condition_variable", "future",
  "atomic", "regex", "filesystem", "stdexcept", "exception", "type_traits",
  "iterator", "random", "ranges", "span", "bit", "format",
}

-- Caches keyed by normalized absolute paths
local _file_list_cache = {}  -- root_dir -> { ts = number, py = {}, js = {} }
local _exports_cache = {}    -- abs_path -> { mtime = number, exports = {}, defaults = {}, reexports = {}, all = nil }

local mt = { __tostring = function(t) return t.text or "" end }

local function norm_path(p)
  if not p or p == "" then return "" end
  p = p:gsub("\\", "/")
  p = p:gsub("/+$", "")
  return p
end

local function dir_of(p)
  p = norm_path(p)
  return p:match("^(.*)/[^/]+$") or ""
end

local function basename(p)
  p = norm_path(p)
  return p:match("([^/]+)$") or p
end

local function strip_ext(name)
  return name:gsub("%.[^%.]+$", "")
end

local function ext_of(name)
  local e = name:match("%.([^%.]+)$")
  return e and e:lower() or ""
end

local function join_path(a, b)
  a = norm_path(a)
  b = (b or ""):gsub("\\", "/"):gsub("^/+", "")
  if a == "" then return b end
  if b == "" then return a end
  return a .. "/" .. b
end

local function resolve_rel_path(base_dir, rel)
  base_dir = norm_path(base_dir)
  rel = (rel or ""):gsub("\\", "/")
  local parts = {}
  local drive = base_dir:match("^(%a:)")
  local is_abs = base_dir:sub(1, 1) == "/"
  local rest = drive and base_dir:sub(3) or base_dir
  for seg in rest:gmatch("[^/]+") do
    parts[#parts + 1] = seg
  end
  for seg in rel:gmatch("[^/]+") do
    if seg == "." or seg == "" then
      -- no-op
    elseif seg == ".." then
      if #parts > 0 then table.remove(parts) end
    else
      parts[#parts + 1] = seg
    end
  end
  local out = table.concat(parts, "/")
  if drive then return drive .. "/" .. out end
  if is_abs then return "/" .. out end
  return out
end

local function make_relative_path(from_dir, target_path)
  from_dir = norm_path(from_dir)
  target_path = norm_path(target_path)
  local fl = (PLATFORM == "Windows") and from_dir:lower() or from_dir
  local tl = (PLATFORM == "Windows") and target_path:lower() or target_path

  local fparts, tparts, tlow = {}, {}, {}
  for seg in from_dir:gmatch("[^/]+") do fparts[#fparts + 1] = seg end
  for seg in target_path:gmatch("[^/]+") do tparts[#tparts + 1] = seg end
  for seg in tl:gmatch("[^/]+") do tlow[#tlow + 1] = seg end
  local flow = {}
  for seg in fl:gmatch("[^/]+") do flow[#flow + 1] = seg end

  -- Different drives on Windows -> fallback to basename
  if PLATFORM == "Windows" and (flow[1] or "") ~= (tlow[1] or "") then
    return "./" .. basename(target_path)
  end

  local i = 1
  while i <= #flow and i <= #tlow and flow[i] == tlow[i] do
    i = i + 1
  end

  local out = {}
  for _ = i, #fparts do out[#out + 1] = ".." end
  for j = i, #tparts do out[#out + 1] = tparts[j] end
  local rel = table.concat(out, "/")
  if not rel:match("^%.%.?/") then
    rel = "./" .. rel
  end
  return rel
end

local function strip_js_import_ext(rel)
  rel = rel:gsub("%.[mc]?[jt]sx?$", "")
  rel = rel:gsub("/index$", "")
  return rel
end

local function get_doc_lang(doc)
  if not doc then return nil end
  local fn = doc.filename or ""
  local e = ext_of(fn)
  if PY_EXTS[e] then return "python" end
  if JS_EXTS[e] then return "js" end
  if C_EXTS[e] then return "c_cpp" end
  local syn = (doc.syntax and doc.syntax.name or ""):lower()
  if syn == "python" then return "python" end
  if syn == "javascript" or syn == "javascriptreact" or syn == "typescript" or syn == "typescriptreact" then
    return "js"
  end
  if syn == "c" or syn == "c++" or syn == "cpp" then return "c_cpp" end
  return nil
end

local function get_project_root(doc)
  if core.project_dir and core.project_dir ~= "" then
    return norm_path(core.project_dir)
  end
  if doc and doc.filename and doc.filename ~= "" then
    return dir_of(doc.filename)
  end
  return nil
end

local function is_enabled()
  if config.plugins.import_autocomplete == false then return false end
  local ac = config.plugins.autocomplete
  if type(ac) == "table" and ac.import_autocomplete == false then return false end
  return true
end

--------------------------------------------------------------------------------
-- Fast, bounded, TTL-cached directory indexer
--------------------------------------------------------------------------------
local function get_project_files(root_dir)
  root_dir = norm_path(root_dir)
  if root_dir == "" then return { py = {}, js = {} } end
  local now = (system.get_time and system.get_time()) or os.time()
  local cached = _file_list_cache[root_dir]
  if cached and (now - cached.ts) < DIR_CACHE_TTL then
    return cached
  end

  local py, js = {}, {}
  local count = 0

  local function walk(dir, depth)
    if depth > MAX_DEPTH or count >= MAX_FILES then return end
    local entries = system.list_dir(dir)
    if not entries then return end
    for _, name in ipairs(entries) do
      if count >= MAX_FILES then return end
      local full = dir .. "/" .. name
      local e = ext_of(name)
      if PY_EXTS[e] then
        py[#py + 1] = full
        count = count + 1
      elseif JS_EXTS[e] then
        if not name:lower():match("%.d%.ts$") then
          js[#js + 1] = full
          count = count + 1
        end
      elseif not IGNORE_DIRS[name:lower()] and name:sub(1, 1) ~= "." then
        local info = system.get_file_info(full)
        if info and info.type == "dir" then
          walk(full, depth + 1)
        end
      end
    end
  end

  walk(root_dir, 0)
  cached = { ts = now, py = py, js = js }
  _file_list_cache[root_dir] = cached
  return cached
end

function M.invalidate_cache()
  _file_list_cache = {}
  _exports_cache = {}
end

--------------------------------------------------------------------------------
-- File Export Parsers (mtime-cached)
--------------------------------------------------------------------------------
local function read_file_capped(path)
  local info = system.get_file_info(path)
  if not info or info.type ~= "file" then return nil, 0 end
  if (info.size or 0) > MAX_FILE_BYTES then return nil, info.modified or 0 end
  local fp = io.open(path, "r")
  if not fp then return nil, 0 end
  local content = fp:read("*a")
  fp:close()
  return content, info.modified or 0
end

local function parse_python_exports(abs_path)
  abs_path = norm_path(abs_path)
  local info = system.get_file_info(abs_path)
  if not info or info.type ~= "file" then return nil end
  local mtime = info.modified or 0
  local cached = _exports_cache[abs_path]
  if cached and cached.mtime == mtime then return cached end

  local content = read_file_capped(abs_path)
  if not content then return nil end

  local exports = {}
  local seen = {}
  local explicit_all = nil

  local function add_exp(name, kind, sig)
    if not name or name == "" or seen[name] then return end
    seen[name] = true
    exports[#exports + 1] = { name = name, kind = kind, detail = sig }
  end

  -- Parse __all__ = ["a", "b"] if present
  local all_body = content:match("%f[%w_]__all__%s*=%s*%[(.-)%]")
    or content:match("%f[%w_]__all__%s*=%s*%((.-)%)")
  if all_body then
    explicit_all = {}
    for sym in all_body:gmatch("['\"]([%a_][%w_]*)['\"]") do
      explicit_all[sym] = true
    end
  end

  for line in (content .. "\n"):gmatch("([^\r\n]*)\r?\n") do
    -- Only top-level definitions (no leading whitespace)
    local async_fn, async_args = line:match("^async%s+def%s+([%a_][%w_]*)%s*(%([^%)]*%)?)")
    if async_fn then
      add_exp(async_fn, "Function", "async def " .. async_fn .. (async_args or "()"))
    else
      local fn, args = line:match("^def%s+([%a_][%w_]*)%s*(%([^%)]*%)?)")
      if fn then
        add_exp(fn, "Function", "def " .. fn .. (args or "()"))
      else
        local cls = line:match("^class%s+([%a_][%w_]*)")
        if cls then
          add_exp(cls, "Class", "class " .. cls)
        else
          local var = line:match("^([A-Z][A-Z0-9_]*)%s*[:=]")
          if var and var ~= "__all__" then
            add_exp(var, "Constant", var)
          else
            local lvar = line:match("^([a-z][a-zA-Z0-9_]*)%s*[:=]%s*[^=]")
            if lvar and lvar ~= "else" and lvar ~= "try" and lvar ~= "finally" and lvar ~= "except" then
              add_exp(lvar, "Variable", lvar)
            end
          end
        end
      end
    end
  end

  -- If __all__ is defined, filter to it (and add any re-exported names from __all__)
  if explicit_all then
    local filtered = {}
    local fseen = {}
    for _, ex in ipairs(exports) do
      if explicit_all[ex.name] then
        filtered[#filtered + 1] = ex
        fseen[ex.name] = true
      end
    end
    for sym in pairs(explicit_all) do
      if not fseen[sym] then
        filtered[#filtered + 1] = { name = sym, kind = "Export", detail = "__all__" }
      end
    end
    exports = filtered
  end

  cached = { mtime = mtime, exports = exports, defaults = {}, reexports = {} }
  _exports_cache[abs_path] = cached
  return cached
end

local function resolve_js_module(from_dir, spec)
  if not spec or spec == "" then return nil end
  if not spec:match("^%.%.?/") then return nil end
  local target = resolve_rel_path(from_dir, spec)
  local info = system.get_file_info(target)
  if info and info.type == "file" then return target end
  for _, ext in ipairs(JS_EXT_ORDER) do
    local cand = target .. ext
    local ci = system.get_file_info(cand)
    if ci and ci.type == "file" then return cand end
  end
  if info and info.type == "dir" then
    for _, ext in ipairs(JS_EXT_ORDER) do
      local cand = target .. "/index" .. ext
      local ci = system.get_file_info(cand)
      if ci and ci.type == "file" then return cand end
    end
  end
  return nil
end

local function parse_js_exports(abs_path, depth)
  depth = depth or 0
  if depth > 3 then return nil end
  abs_path = norm_path(abs_path)
  local info = system.get_file_info(abs_path)
  if not info or info.type ~= "file" then return nil end
  local mtime = info.modified or 0
  local cached = _exports_cache[abs_path]
  if cached and cached.mtime == mtime and depth == 0 then return cached end
  if cached and cached.mtime == mtime then return cached end

  local content = read_file_capped(abs_path)
  if not content then return nil end

  local exports = {}
  local defaults = {}
  local reexports = {}
  local seen = {}
  local def_seen = {}

  local function add_exp(name, kind, detail)
    if not name or name == "" or name == "default" or seen[name] then return end
    seen[name] = true
    exports[#exports + 1] = { name = name, kind = kind, detail = detail }
  end

  local function add_def(name, detail)
    if not name or name == "" or def_seen[name] then return end
    def_seen[name] = true
    defaults[#defaults + 1] = { name = name, kind = "Default", detail = detail }
  end

  -- export default function|class Name / export default Name / export default ...
  local d_fn = content:match("%f[%w_]export%s+default%s+async%s+function%*?%s+([%a_$][%w_$]*)")
    or content:match("%f[%w_]export%s+default%s+function%*?%s+([%a_$][%w_$]*)")
  local d_cls = content:match("%f[%w_]export%s+default%s+abstract%s+class%s+([%a_$][%w_$]*)")
    or content:match("%f[%w_]export%s+default%s+class%s+([%a_$][%w_$]*)")
  local d_id = content:match("%f[%w_]export%s+default%s+([%a_$][%w_$]*)%s*[;\r\n]")
  if d_fn then
    add_def(d_fn, "export default function " .. d_fn)
  elseif d_cls then
    add_def(d_cls, "export default class " .. d_cls)
  elseif d_id and d_id ~= "function" and d_id ~= "class" and d_id ~= "async" and d_id ~= "new" and d_id ~= "abstract" then
    add_def(d_id, "export default " .. d_id)
  elseif content:find("export%s+default%s+") then
    local fallback = strip_ext(basename(abs_path))
    if fallback:lower() == "index" then
      fallback = basename(dir_of(abs_path))
    end
    if fallback:match("^[%a_$][%w_$]*$") then
      add_def(fallback, "export default")
    end
  end

  -- Named declarations
  for name in content:gmatch("%f[%w_]export%s+async%s+function%*?%s+([%a_$][%w_$]*)") do
    add_exp(name, "Function", "export async function " .. name)
  end
  for name in content:gmatch("%f[%w_]export%s+function%*?%s+([%a_$][%w_$]*)") do
    add_exp(name, "Function", "export function " .. name)
  end
  for name in content:gmatch("%f[%w_]export%s+abstract%s+class%s+([%a_$][%w_$]*)") do
    add_exp(name, "Class", "export class " .. name)
  end
  for name in content:gmatch("%f[%w_]export%s+class%s+([%a_$][%w_$]*)") do
    add_exp(name, "Class", "export class " .. name)
  end
  for name in content:gmatch("%f[%w_]export%s+const%s+([%a_$][%w_$]*)") do
    add_exp(name, "Constant", "export const " .. name)
  end
  for name in content:gmatch("%f[%w_]export%s+let%s+([%a_$][%w_$]*)") do
    add_exp(name, "Variable", "export let " .. name)
  end
  for name in content:gmatch("%f[%w_]export%s+var%s+([%a_$][%w_$]*)") do
    add_exp(name, "Variable", "export var " .. name)
  end
  for name in content:gmatch("%f[%w_]export%s+interface%s+([%a_$][%w_$]*)") do
    add_exp(name, "Interface", "export interface " .. name)
  end
  for name in content:gmatch("%f[%w_]export%s+type%s+([%a_$][%w_$]*)") do
    add_exp(name, "Type", "export type " .. name)
  end
  for name in content:gmatch("%f[%w_]export%s+const%s+enum%s+([%a_$][%w_$]*)") do
    add_exp(name, "Enum", "export enum " .. name)
  end
  for name in content:gmatch("%f[%w_]export%s+enum%s+([%a_$][%w_$]*)") do
    add_exp(name, "Enum", "export enum " .. name)
  end

  -- export { foo, bar as baz } (with optional `from "..."`)
  for block in content:gmatch("%f[%w_]export%s+type%s*{(.-)}") do
    for part in block:gmatch("[^,]+") do
      local alias = part:match("as%s+([%a_$][%w_$]*)")
      local sym = alias or part:match("^%s*([%a_$][%w_$]*)")
      if sym then add_exp(sym, "Type", "re-export type") end
    end
  end
  for block in content:gmatch("%f[%w_]export%s*{(.-)}") do
    for part in block:gmatch("[^,]+") do
      local alias = part:match("as%s+([%a_$][%w_$]*)")
      local sym = alias or part:match("^%s*([%a_$][%w_$]*)")
      if sym then
        if sym == "default" then
          local orig = part:match("^%s*([%a_$][%w_$]*)%s+as%s+default")
          if orig then add_def(orig, "export default") end
        else
          add_exp(sym, "Export", "export { " .. sym .. " }")
        end
      end
    end
  end

  -- export * from "./..."
  local file_dir = dir_of(abs_path)
  for spec in content:gmatch("%f[%w_]export%s+%*%s+from%s+['\"]([^'\"]+)['\"]") do
    reexports[#reexports + 1] = spec
    local target = resolve_js_module(file_dir, spec)
    if target then
      local sub = parse_js_exports(target, depth + 1)
      if sub then
        for _, ex in ipairs(sub.exports) do
          add_exp(ex.name, ex.kind, "re-exported from " .. spec)
        end
      end
    end
  end

  -- CommonJS: module.exports = { a, b } / exports.foo =
  local cjs_obj = content:match("module%.exports%s*=%s*{(.-)}")
  if cjs_obj then
    for part in cjs_obj:gmatch("[^,]+") do
      local key = part:match("^%s*([%a_$][%w_$]*)")
      if key then add_exp(key, "Export", "module.exports") end
    end
  end
  for name in content:gmatch("%f[%w_]exports%.([%a_$][%w_$]*)%s*=") do
    add_exp(name, "Export", "exports." .. name)
  end

  cached = { mtime = mtime, exports = exports, defaults = defaults, reexports = reexports }
  _exports_cache[abs_path] = cached
  return cached
end

--------------------------------------------------------------------------------
-- Module Resolution (Python)
--------------------------------------------------------------------------------
local function resolve_py_module(doc, mod_spec)
  if not mod_spec or mod_spec == "" then return nil end
  local doc_dir = dir_of(doc and doc.filename or "")
  local root_dir = get_project_root(doc)

  local leading_dots, rest = mod_spec:match("^(%.+)(.*)$")
  local search_bases = {}
  if leading_dots then
    local base = doc_dir
    for _ = 2, #leading_dots do
      base = dir_of(base)
    end
    search_bases[#search_bases + 1] = base
  else
    if doc_dir ~= "" then search_bases[#search_bases + 1] = doc_dir end
    if root_dir and root_dir ~= doc_dir then search_bases[#search_bases + 1] = root_dir end
    -- Also check common `src/` layout
    if root_dir then
      local src = root_dir .. "/src"
      local si = system.get_file_info(src)
      if si and si.type == "dir" then search_bases[#search_bases + 1] = src end
    end
    rest = mod_spec
  end

  local rel_path = (rest or ""):gsub("%.", "/")
  for _, base in ipairs(search_bases) do
    if rel_path == "" then
      local init_p = base .. "/__init__.py"
      local info = system.get_file_info(init_p)
      if info and info.type == "file" then return init_p end
    else
      local py_file = base .. "/" .. rel_path .. ".py"
      local info = system.get_file_info(py_file)
      if info and info.type == "file" then return py_file end
      local pyi_file = base .. "/" .. rel_path .. ".pyi"
      info = system.get_file_info(pyi_file)
      if info and info.type == "file" then return pyi_file end
      local init_p = base .. "/" .. rel_path .. "/__init__.py"
      info = system.get_file_info(init_p)
      if info and info.type == "file" then return init_p end
    end
  end
  return nil
end

local function list_py_project_modules(doc, partial_mod)
  local root_dir = get_project_root(doc)
  local doc_dir = dir_of(doc and doc.filename or "")
  if not root_dir and doc_dir == "" then return {} end
  local cur_file = norm_path(doc and doc.filename or "")

  local leading_dots = (partial_mod or ""):match("^(%.+)")
  local out = {}
  local seen = {}

  if leading_dots then
    local base = doc_dir
    for _ = 2, #leading_dots do base = dir_of(base) end
    local entries = system.list_dir(base) or {}
    for _, name in ipairs(entries) do
      if name:sub(1, 1) ~= "." and not IGNORE_DIRS[name:lower()] then
        local full = base .. "/" .. name
        if full:lower() ~= cur_file:lower() then
          local e = ext_of(name)
          if PY_EXTS[e] and name ~= "__init__.py" then
            local mod = leading_dots .. strip_ext(name)
            if not seen[mod] then
              seen[mod] = true
              out[#out + 1] = { mod = mod, file = full, kind = "Module" }
            end
          else
            local info = system.get_file_info(full)
            if info and info.type == "dir" then
              local mod = leading_dots .. name
              if not seen[mod] then
                seen[mod] = true
                out[#out + 1] = { mod = mod, file = full, kind = "Package" }
              end
            end
          end
        end
      end
    end
    return out
  end

  local files = get_project_files(root_dir)
  for _, full in ipairs(files.py) do
    if full:lower() ~= cur_file:lower() then
      local rel = full
      if full:lower():sub(1, #root_dir + 1) == (root_dir:lower() .. "/") then
        rel = full:sub(#root_dir + 2)
      end
      -- Convert path to dotted module
      if rel:match("__init__%.py$") then
        rel = rel:gsub("/?__init__%.py$", "")
      else
        rel = rel:gsub("%.pyi?$", "")
      end
      if rel ~= "" then
        local mod = rel:gsub("/", ".")
        if not seen[mod] then
          seen[mod] = true
          out[#out + 1] = { mod = mod, file = full, kind = "Module" }
        end
      end
    end
  end
  return out
end

local function list_py_submodules(doc, pkg_mod)
  local doc_dir = dir_of(doc and doc.filename or "")
  local root_dir = get_project_root(doc)
  local leading_dots, rest = pkg_mod:match("^(%.+)(.*)$")
  local bases = {}
  if leading_dots then
    local base = doc_dir
    for _ = 2, #leading_dots do base = dir_of(base) end
    bases[#bases + 1] = (rest ~= "") and (base .. "/" .. rest:gsub("%.", "/")) or base
  else
    local rel = pkg_mod:gsub("%.", "/")
    if doc_dir ~= "" then bases[#bases + 1] = doc_dir .. "/" .. rel end
    if root_dir and root_dir ~= doc_dir then bases[#bases + 1] = root_dir .. "/" .. rel end
  end

  local out = {}
  local seen = {}
  for _, dir in ipairs(bases) do
    local entries = system.list_dir(dir)
    if entries then
      for _, name in ipairs(entries) do
        if name ~= "__init__.py" and name:sub(1, 1) ~= "." and not IGNORE_DIRS[name:lower()] then
          local full = dir .. "/" .. name
          local e = ext_of(name)
          if PY_EXTS[e] then
            local nm = strip_ext(name)
            if not seen[nm] then
              seen[nm] = true
              out[#out + 1] = { name = nm, kind = "Module", detail = pkg_mod .. "." .. nm }
            end
          else
            local info = system.get_file_info(full)
            if info and info.type == "dir" and not seen[name] then
              seen[name] = true
              out[#out + 1] = { name = name, kind = "Package", detail = pkg_mod .. "." .. name }
            end
          end
        end
      end
    end
  end
  return out
end

--------------------------------------------------------------------------------
-- Import Context Detector
--------------------------------------------------------------------------------
function M.detect_context(doc, line, col)
  if not is_enabled() or not doc or not doc.lines then return nil end
  local lang = get_doc_lang(doc)
  if not lang then return nil end
  local text = doc.lines[line] or ""
  local before = text:sub(1, math.max(0, col - 1))
  local after = text:sub(col)

  if lang == "python" then
    -- 1. `from <mod> import <partial_sym>` (also supports `a, b, <sym>` and `(`)
    local mod, tail = before:match("^%s*from%s+([%w_%.]+)%s+import%s+([%w_,%s%(]*)$")
    if mod then
      local p = tail:match("([%a_][%w_]*)$") or ""
      if not p:match("^as$") and not tail:match("%sas%s+[%w_]*$") then
        return { lang = "python", kind = "py_from_import", module = mod, partial = p, strict = true }
      end
    end
    -- 2. `from <partial_mod>`
    local pmod = before:match("^%s*from%s+([%w_%.]*)$")
    if pmod and not before:match("^%s*from%s+[%w_%.]+%s+$") then
      return { lang = "python", kind = "py_from_module", partial = pmod, strict = true }
    end
    -- 3. `import <partial_mod>`
    local imod = before:match("^%s*import%s+([%w_%.]*)$")
    if imod then
      return { lang = "python", kind = "py_import_module", partial = imod, strict = true }
    end
    return nil
  end

  if lang == "js" then
    -- 1. Inside quotes after `from` or `require(` or `import(`
    local q, ppath = before:match("%f[%w_]from%s+(['\"])([^'\"]*)$")
    if not q then
      q, ppath = before:match("%f[%w_]import%s+(['\"])([^'\"]*)$")
    end
    if not q then
      q, ppath = before:match("%f[%w_]require%s*%(%s*(['\"])([^'\"]*)$")
    end
    if not q then
      q, ppath = before:match("%f[%w_]import%s*%(%s*(['\"])([^'\"]*)$")
    end
    if q then
      return { lang = "js", kind = "js_path", quote = q, partial = ppath or "", strict = true }
    end

    -- 2. `import { <sym> } from "<mod>"` (or `import type { ... } from "..."`)
    local full_line = text
    local brace_open = before:match("^%s*import%s+type%s*{([^}]*)$")
      or before:match("^%s*import%s+[^{;]*,%s*{([^}]*)$")
      or before:match("^%s*import%s*{([^}]*)$")
    if brace_open then
      local mod_spec = after:match("}%s*from%s+['\"]([^'\"]+)['\"]")
        or full_line:match("}%s*from%s+['\"]([^'\"]+)['\"]")
      local p = brace_open:match("([%a_$][%w_$]*)$") or ""
      if not brace_open:match("%sas%s+[%w_$]*$") then
        return {
          lang = "js", kind = "js_named_import",
          module = mod_spec, partial = p,
          strict = (mod_spec ~= nil and mod_spec ~= "")
        }
      end
    end

    -- 3. `import <default> from "<mod>"`
    local def_part = before:match("^%s*import%s+([%a_$][%w_$]*)$")
      or (before:match("^%s*import%s+$") and "")
    if def_part ~= nil then
      local mod_spec = after:match("^%s*from%s+['\"]([^'\"]+)['\"]")
      if mod_spec and mod_spec ~= "" then
        return { lang = "js", kind = "js_default_import", module = mod_spec, partial = def_part, strict = true }
      end
    end
    return nil
  end

  if lang == "c_cpp" then
    local inc_local = before:match("^%s*#%s*include%s+\"([^\"]*)$")
    if inc_local ~= nil then
      return { lang = "c_cpp", kind = "c_include_local", partial = inc_local, strict = true }
    end
    local inc_sys = before:match("^%s*#%s*include%s+<([^>]*)$")
    if inc_sys ~= nil then
      return { lang = "c_cpp", kind = "c_include_system", partial = inc_sys, strict = true }
    end
    return nil
  end

  return nil
end

--------------------------------------------------------------------------------
-- Edit helpers (replace partial cleanly, insert top-of-file auto-import)
--------------------------------------------------------------------------------
local function replace_before_cursor(doc, remove_len, insert_text, cursor_back)
  local line, col = doc:get_selection()
  local start_col = math.max(1, col - (remove_len or 0))
  doc:remove(line, start_col, line, col)
  doc:insert(line, start_col, insert_text)
  local final_col = start_col + #insert_text - (cursor_back or 0)
  doc:set_selection(line, final_col, line, final_col)
end

local function symbol_already_imported(doc, sym, mod_spec, lang)
  local limit = math.min(#doc.lines, 100)
  for i = 1, limit do
    local l = doc.lines[i]
    if l then
      if lang == "python" then
        if l:match("^%s*from%s+" .. mod_spec:gsub("(%W)", "%%%1") .. "%s+import%s+") and l:find("%f[%w_]" .. sym .. "%f[^%w_]") then
          return true
        end
      elseif lang == "js" then
        if l:match("^%s*import%s+") and l:find(mod_spec, 1, true) and l:find("%f[%w_$]" .. sym .. "%f[^%w_$]") then
          return true
        end
      end
    end
  end
  return false
end

local function insert_import_at_top(doc, import_line, lang)
  local insert_at = 1
  local limit = math.min(#doc.lines, 60)
  local last_imp = 0
  for i = 1, limit do
    local l = (doc.lines[i] or "")
    local trimmed = l:match("^%s*(.*)$") or ""
    if i == 1 and trimmed:sub(1, 2) == "#!" then
      insert_at = 2
    elseif i <= 3 and lang == "python" and (trimmed:match("^#.*coding") or trimmed:match("^#")) then
      insert_at = i + 1
    elseif i <= 2 and lang == "js" and trimmed:match("^['\"]use strict['\"]") then
      insert_at = i + 1
    elseif lang == "python" and (trimmed:match("^import%s+") or trimmed:match("^from%s+")) then
      last_imp = i
    elseif lang == "js" and trimmed:match("^import%s+") then
      last_imp = i
    end
  end
  if last_imp > 0 then insert_at = last_imp + 1 end
  doc:insert(insert_at, 1, import_line .. "\n")
end

local function make_item(label, info, desc, onselect)
  return setmetatable({
    text = label,
    info = info,
    desc = desc,
    onselect = onselect,
    _is_import = true,
  }, mt)
end

--------------------------------------------------------------------------------
-- Build JS/TS relative path suggestions inside `"./..."` or `"../..."`
--------------------------------------------------------------------------------
local function get_js_path_items(doc, ctx)
  local doc_dir = dir_of(doc.filename or "")
  local root_dir = get_project_root(doc)
  local items = {}
  local seen = {}
  local p = ctx.partial or ""

  -- Determine target directory & typed prefix
  local dir_prefix = p:match("^(.*)/[^/]*$")
  if dir_prefix then
    dir_prefix = dir_prefix .. "/"
  elseif p == "." or p == ".." then
    dir_prefix = p .. "/"
  else
    dir_prefix = "./"
  end

  local search_dir = resolve_rel_path(doc_dir, dir_prefix)
  local entries = system.list_dir(search_dir) or {}
  local cur_file_low = norm_path(doc.filename or ""):lower()

  local function add_path_item(rel_spec, is_dir, full_path)
    if seen[rel_spec] then return end
    seen[rel_spec] = true
    local desc = is_dir and "Folder — select to browse inside" or ("Module: " .. basename(full_path))
    items[#items + 1] = make_item(rel_spec, is_dir and "Folder" or "File", desc, function()
      local line, col = doc:get_selection()
      local before = (doc.lines[line] or ""):sub(1, col - 1)
      local cur_p = before:match("['\"]([^'\"]*)$") or ""
      replace_before_cursor(doc, #cur_p, rel_spec, 0)
      if is_dir then
        -- Retrigger immediately so user can drill into subfolders
        core.add_thread(function()
          local ac = package.loaded["plugins.autocomplete"]
          if ac and ac.open then ac.open() end
        end)
      end
      return true
    end)
  end

  for _, name in ipairs(entries) do
    if name:sub(1, 1) ~= "." and not IGNORE_DIRS[name:lower()] then
      local full = search_dir .. "/" .. name
      if full:lower() ~= cur_file_low then
        local info = system.get_file_info(full)
        if info and info.type == "dir" then
          add_path_item(dir_prefix .. name .. "/", true, full)
        elseif info and info.type == "file" then
          local e = ext_of(name)
          if JS_EXTS[e] and not name:lower():match("%.d%.ts$") then
            local spec = strip_js_import_ext(dir_prefix .. name)
            add_path_item(spec, false, full)
          end
        end
      end
    end
  end

  -- Also suggest nested project files when user hasn't locked to a specific folder
  if (p == "" or p == "./") and root_dir then
    local files = get_project_files(root_dir)
    for _, full in ipairs(files.js) do
      if full:lower() ~= cur_file_low then
        local rel = strip_js_import_ext(make_relative_path(doc_dir, full))
        if rel ~= "./" and not seen[rel] then
          add_path_item(rel, false, full)
        end
      end
    end
  end

  return items
end

--------------------------------------------------------------------------------
-- Public API: Get import suggestions for current cursor
--------------------------------------------------------------------------------
function M.get_suggestions(doc, line, col, ctx)
  if not is_enabled() or not doc then return {}, false end
  ctx = ctx or M.detect_context(doc, line, col)
  local items = {}

  if ctx then
    -- Python: `from <mod>` or `import <mod>`
    if ctx.kind == "py_from_module" or ctx.kind == "py_import_module" then
      local mods = list_py_project_modules(doc, ctx.partial)
      for _, m in ipairs(mods) do
        items[#items + 1] = make_item(m.mod, m.kind, "Project module: " .. basename(m.file), function()
          local cl, cc = doc:get_selection()
          local before = (doc.lines[cl] or ""):sub(1, cc - 1)
          local cur_p = before:match("([%w_%.]*)$") or ""
          replace_before_cursor(doc, #cur_p, m.mod, 0)
          return true
        end)
      end
      return items, true
    end

    -- Python: `from <mod> import <sym>`
    if ctx.kind == "py_from_import" then
      local seen = {}
      local target_file = resolve_py_module(doc, ctx.module)
      if target_file then
        local parsed = parse_python_exports(target_file)
        if parsed then
          local show_priv = (ctx.partial or ""):sub(1, 1) == "_"
          for _, ex in ipairs(parsed.exports) do
            if (show_priv or ex.name:sub(1, 1) ~= "_") and not seen[ex.name] then
              seen[ex.name] = true
              items[#items + 1] = make_item(ex.name, ex.kind, ex.detail .. " (from " .. ctx.module .. ")")
            end
          end
        end
      end
      -- Also suggest submodules inside a package (`from pkg import sub`)
      for _, sm in ipairs(list_py_submodules(doc, ctx.module)) do
        if not seen[sm.name] then
          seen[sm.name] = true
          items[#items + 1] = make_item(sm.name, sm.kind, sm.detail)
        end
      end
      return items, true
    end

    -- JS/TS: path inside `"./..."`
    if ctx.kind == "js_path" then
      return get_js_path_items(doc, ctx), true
    end

    -- JS/TS: `import { <sym> } from "<mod>"`
    if ctx.kind == "js_named_import" then
      if ctx.module and ctx.module ~= "" then
        local doc_dir = dir_of(doc.filename or "")
        local target = resolve_js_module(doc_dir, ctx.module)
        if target then
          local parsed = parse_js_exports(target)
          if parsed then
            for _, ex in ipairs(parsed.exports) do
              items[#items + 1] = make_item(ex.name, ex.kind, ex.detail .. " (from " .. ctx.module .. ")")
            end
            for _, def in ipairs(parsed.defaults) do
              items[#items + 1] = make_item("default as " .. def.name, "Default", def.detail .. " (from " .. ctx.module .. ")")
            end
          end
        end
      end
      return items, true
    end

    -- JS/TS: `import <default> from "<mod>"`
    if ctx.kind == "js_default_import" then
      local doc_dir = dir_of(doc.filename or "")
      local target = resolve_js_module(doc_dir, ctx.module)
      if target then
        local parsed = parse_js_exports(target)
        if parsed then
          for _, def in ipairs(parsed.defaults) do
            items[#items + 1] = make_item(def.name, "Default", def.detail .. " (from " .. ctx.module .. ")")
          end
        end
      end
      local base = strip_ext(basename(ctx.module)):gsub("[^%w_$]", "")
      if base == "" then base = "mod" end
      items[#items + 1] = make_item("* as " .. base, "Namespace", "Import all exports as namespace '" .. base .. "'")
      return items, true
    end

    -- C/C++: `#include "<local.h>"`
    if ctx.kind == "c_include_local" then
      local doc_dir = dir_of(doc.filename or "")
      local root_dir = get_project_root(doc)
      local p = ctx.partial or ""
      local dir_prefix = p:match("^(.*)/[^/]*$")
      dir_prefix = dir_prefix and (dir_prefix .. "/") or ""
      local search_dir = (dir_prefix ~= "") and resolve_rel_path(doc_dir, dir_prefix) or doc_dir
      local cur_file_low = norm_path(doc.filename or ""):lower()
      local seen = {}
      local function add_hdr(rel, is_dir, full)
        if seen[rel] then return end
        seen[rel] = true
        items[#items + 1] = make_item(rel, is_dir and "Folder" or "Header", is_dir and "Folder — select to browse" or ("Local header: " .. basename(full)), function()
          local cl, cc = doc:get_selection()
          local before = (doc.lines[cl] or ""):sub(1, cc - 1)
          local cur_p = before:match('"([^"]*)$') or ""
          replace_before_cursor(doc, #cur_p, rel, 0)
          if is_dir then
            core.add_thread(function()
              local ac = package.loaded["plugins.autocomplete"]
              if ac and ac.open then ac.open() end
            end)
          end
          return true
        end)
      end
      local entries = system.list_dir(search_dir) or {}
      for _, name in ipairs(entries) do
        if name:sub(1, 1) ~= "." and not IGNORE_DIRS[name:lower()] then
          local full = search_dir .. "/" .. name
          if full:lower() ~= cur_file_low then
            local info = system.get_file_info(full)
            if info and info.type == "dir" then
              add_hdr(dir_prefix .. name .. "/", true, full)
            elseif info and info.type == "file" and C_HDR_EXTS[ext_of(name)] then
              add_hdr(dir_prefix .. name, false, full)
            end
          end
        end
      end
      -- Also include headers in project root include/ dir if present
      if root_dir and dir_prefix == "" then
        for _, inc_sub in ipairs({ root_dir .. "/include", root_dir }) do
          local inc_entries = system.list_dir(inc_sub) or {}
          for _, name in ipairs(inc_entries) do
            local full = inc_sub .. "/" .. name
            if full:lower() ~= cur_file_low and C_HDR_EXTS[ext_of(name)] then
              add_hdr(name, false, full)
            end
          end
        end
      end
      return items, true
    end

    -- C/C++: `#include <header>`
    if ctx.kind == "c_include_system" then
      local fn_ext = ext_of(doc.filename or "")
      local is_cpp = (fn_ext == "cpp" or fn_ext == "cc" or fn_ext == "cxx" or fn_ext == "hpp" or fn_ext == "hxx" or fn_ext == "hh" or fn_ext == "c++")
      local syn = (doc.syntax and doc.syntax.name or ""):lower()
      if syn == "c++" or syn == "cpp" then is_cpp = true end
      local hdr_lists = is_cpp and { CPP_STD_HEADERS, C_STD_HEADERS } or { C_STD_HEADERS, CPP_STD_HEADERS }
      local seen = {}
      for _, list in ipairs(hdr_lists) do
        for _, hdr in ipairs(list) do
          if not seen[hdr] then
            seen[hdr] = true
            local is_c_hdr = (hdr:sub(-2) == ".h")
            items[#items + 1] = make_item(hdr, is_c_hdr and "C Header" or "C++ Header", "#include <" .. hdr .. ">", function()
              local cl, cc = doc:get_selection()
              local before = (doc.lines[cl] or ""):sub(1, cc - 1)
              local cur_p = before:match("<([^>]*)$") or ""
              replace_before_cursor(doc, #cur_p, hdr, 0)
              return true
            end)
          end
        end
      end
      return items, true
    end
  end

  -- Non-strict context: offer import templates + lightweight project auto-imports
  local lang = get_doc_lang(doc)
  if not lang then return items, false end
  local line_text = (doc.lines[line] or ""):sub(1, math.max(0, col - 1))
  local word = line_text:match("([%a_$][%w_$]*)$") or ""
  if #word < 2 then return items, false end
  local lw = word:lower()

  -- Smart import templates (works even with snippets/default_snippets disabled!)
  if lang == "python" then
    if ("from"):sub(1, #lw) == lw or ("import"):sub(1, #lw) == lw then
      items[#items + 1] = make_item("from ... import ...", "Snippet", "Template: from <module> import <symbol>", function()
        replace_before_cursor(doc, #word, "from  import ", 8)
        core.add_thread(function()
          local ac = package.loaded["plugins.autocomplete"]
          if ac and ac.open then ac.open() end
        end)
        return true
      end)
      items[#items + 1] = make_item("import ... as ...", "Snippet", "Template: import <module> as <alias>", function()
        replace_before_cursor(doc, #word, "import  as ", 4)
        return true
      end)
    end
  elseif lang == "js" then
    if ("import"):sub(1, #lw) == lw then
      items[#items + 1] = make_item('import { } from ""', "Snippet", "Named import (pick module path first)", function()
        replace_before_cursor(doc, #word, 'import {  } from ""', 1)
        core.add_thread(function()
          local ac = package.loaded["plugins.autocomplete"]
          if ac and ac.open then ac.open() end
        end)
        return true
      end)
      items[#items + 1] = make_item('import * as from ""', "Snippet", "Namespace import (import * as alias from \"...\")", function()
        replace_before_cursor(doc, #word, 'import * as  from ""', 8)
        return true
      end)
      items[#items + 1] = make_item('import from ""', "Snippet", "Default import from module", function()
        replace_before_cursor(doc, #word, 'import  from ""', 8)
        return true
      end)
    end
  elseif lang == "c_cpp" then
    if ("include"):sub(1, #lw) == lw then
      items[#items + 1] = make_item("#include <>", "Snippet", "System/standard header include", function()
        local cl, cc = doc:get_selection()
        local before = (doc.lines[cl] or ""):sub(1, cc - 1)
        local has_hash = before:match("#%s*[%a_]*$") ~= nil
        replace_before_cursor(doc, has_hash and #before:match("#%s*[%a_]*$") or #word, "#include <>", 1)
        core.add_thread(function()
          local ac = package.loaded["plugins.autocomplete"]
          if ac and ac.open then ac.open() end
        end)
        return true
      end)
      items[#items + 1] = make_item('#include ""', "Snippet", "Local project header include", function()
        local cl, cc = doc:get_selection()
        local before = (doc.lines[cl] or ""):sub(1, cc - 1)
        local has_hash = before:match("#%s*[%a_]*$") ~= nil
        replace_before_cursor(doc, has_hash and #before:match("#%s*[%a_]*$") or #word, '#include ""', 1)
        core.add_thread(function()
          local ac = package.loaded["plugins.autocomplete"]
          if ac and ac.open then ac.open() end
        end)
        return true
      end)
    end
  end

  -- Project auto-import symbols (skip inside comments/strings or after dot)
  if line_text:match("%.%s*[%w_$]*$") then return items, false end
  if #word < 3 then return items, false end

  local root_dir = get_project_root(doc)
  if not root_dir then return items, false end
  local doc_dir = dir_of(doc.filename or "")
  local cur_file_low = norm_path(doc.filename or ""):lower()
  local files = get_project_files(root_dir)
  local limit = 15
  local added = 0

  if lang == "python" then
    for _, full in ipairs(files.py) do
      if added >= limit then break end
      if full:lower() ~= cur_file_low then
        local parsed = parse_python_exports(full)
        if parsed then
          local rel = full
          if full:lower():sub(1, #root_dir + 1) == (root_dir:lower() .. "/") then
            rel = full:sub(#root_dir + 2)
          end
          local mod = rel:gsub("/?__init__%.py$", ""):gsub("%.pyi?$", ""):gsub("/", ".")
          if mod ~= "" then
            for _, ex in ipairs(parsed.exports) do
              if ex.name:sub(1, 1) ~= "_" and ex.name:lower():find(lw, 1, true) then
                local imp_line = "from " .. mod .. " import " .. ex.name
                items[#items + 1] = make_item(
                  ex.name,
                  "Auto-Import",
                  imp_line .. "\n" .. (ex.detail or ""),
                  function()
                    replace_before_cursor(doc, #word, ex.name, 0)
                    if not symbol_already_imported(doc, ex.name, mod, "python") then
                      insert_import_at_top(doc, imp_line, "python")
                    end
                    return true
                  end
                )
                added = added + 1
                if added >= limit then break end
              end
            end
          end
        end
      end
    end
  elseif lang == "js" then
    -- Two-pass: direct exports first, then re-exports (so ./utils beats ./barrel)
    local reexp_items = {}
    for _, full in ipairs(files.js) do
      if added >= limit then break end
      if full:lower() ~= cur_file_low then
        local parsed = parse_js_exports(full)
        if parsed then
          local rel = strip_js_import_ext(make_relative_path(doc_dir, full))
          for _, ex in ipairs(parsed.exports) do
            if ex.name:lower():find(lw, 1, true) then
              local is_reexp = type(ex.detail) == "string" and ex.detail:sub(1, 16) == "re-exported from"
              local imp_line = 'import { ' .. ex.name .. ' } from "' .. rel .. '";'
              local it = make_item(
                ex.name,
                "Auto-Import",
                imp_line .. "\n" .. (ex.detail or ""),
                function()
                  replace_before_cursor(doc, #word, ex.name, 0)
                  if not symbol_already_imported(doc, ex.name, rel, "js") then
                    insert_import_at_top(doc, imp_line, "js")
                  end
                  return true
                end
              )
              if is_reexp then
                reexp_items[#reexp_items + 1] = it
              else
                items[#items + 1] = it
                added = added + 1
                if added >= limit then break end
              end
            end
          end
          if added < limit then
            for _, def in ipairs(parsed.defaults) do
              if def.name:lower():find(lw, 1, true) then
                local imp_line = 'import ' .. def.name .. ' from "' .. rel .. '";'
                items[#items + 1] = make_item(
                  def.name,
                  "Auto-Import",
                  imp_line .. "\n" .. (def.detail or ""),
                  function()
                    replace_before_cursor(doc, #word, def.name, 0)
                    if not symbol_already_imported(doc, def.name, rel, "js") then
                      insert_import_at_top(doc, imp_line, "js")
                    end
                    return true
                  end
                )
                added = added + 1
                if added >= limit then break end
              end
            end
          end
        end
      end
    end
    for _, it in ipairs(reexp_items) do
      if added >= limit then break end
      items[#items + 1] = it
      added = added + 1
    end
  end

  return items, false
end

return M
