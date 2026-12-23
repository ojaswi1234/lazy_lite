-- mod-version:3
-- plugins/project_lsp_scanner.lua
-- Recursive deep project language scanner & weighted ranking engine for Lite XL LSP.
-- Scans the active project folder asynchronously (pure Lua, yielding every 80 entries),
-- ranks detected languages by project markers + file share + byte share + open-tab bias,
-- and gates LSP server startup so only relevant servers run for the current project.

local core   = require "core"
local config = require "core.config"
local system = require "system"

local Scanner = {
  last_dir     = nil,
  last_scan_ts = 0,
  scanning     = false,
  stats        = {},   -- lang -> { files, bytes, markers, score, share_pct }
  ranking      = {},   -- sorted array of { lang, score, files, bytes, markers, share_pct, servers }
  allowed_langs = {},  -- lang -> true
  allowed_servers = {}, -- server_name -> true
  total_files  = 0,
  total_bytes  = 0,
  _scan_seq    = 0,
}

local MAX_FILES        = 2500
local MAX_DEPTH        = 10
local FRAME_BUDGET_S   = 0.004 -- 4ms time-slice per frame, zero artificial sleep
local CACHE_TTL_SEC    = 600   -- 10 min persistent scan cache
local CACHE_MAX_DIRS   = 30
local CACHE_PATH       = USERDIR .. PATHSEP .. "project_lsp_cache.json"

local _cache = nil
local _cache_dirty = false

local function get_json()
  local ok, j = pcall(require, "plugins.lsp.json")
  if ok and type(j) == "table" and j.encode and j.decode then return j end
  return nil
end

local function load_cache()
  if _cache ~= nil then return _cache end
  _cache = {}
  local j = get_json()
  if not j then return _cache end
  local fp = io.open(CACHE_PATH, "r")
  if not fp then return _cache end
  local raw = fp:read("*a")
  fp:close()
  if raw and #raw > 2 then
    local ok, dec = pcall(j.decode, raw)
    if ok and type(dec) == "table" then _cache = dec end
  end
  return _cache
end

local function save_cache()
  if not _cache_dirty or not _cache then return end
  local j = get_json()
  if not j then return end
  -- Cap cache size by oldest ts
  local keys = {}
  for k, v in pairs(_cache) do keys[#keys + 1] = { k = k, ts = (type(v) == "table" and v.ts) or 0 } end
  if #keys > CACHE_MAX_DIRS then
    table.sort(keys, function(a, b) return a.ts > b.ts end)
    for i = CACHE_MAX_DIRS + 1, #keys do _cache[keys[i].k] = nil end
  end
  local ok, enc = pcall(j.encode, _cache)
  if not ok or not enc then return end
  local tmp = CACHE_PATH .. ".tmp"
  local fp = io.open(tmp, "w")
  if fp then
    fp:write(enc)
    fp:close()
    os.remove(CACHE_PATH)
    if not os.rename(tmp, CACHE_PATH) then pcall(os.remove, tmp) end
  end
  _cache_dirty = false
end

-- Fast-skip known non-source/binary extensions to avoid needless get_file_info() syscalls
local SKIP_EXTS = {
  png = true, jpg = true, jpeg = true, gif = true, svg = true, ico = true, webp = true, bmp = true,
  mp4 = true, mkv = true, mov = true, mp3 = true, wav = true, flac = true, ogg = true,
  zip = true, tar = true, gz = true, bz2 = true, xz = true, ["7z"] = true, rar = true,
  pdf = true, pptx = true, ppt = true, docx = true, doc = true, xlsx = true, xls = true,
  woff = true, woff2 = true, ttf = true, otf = true, eot = true,
  exe = true, dll = true, so = true, dylib = true, bin = true, pdb = true,
  pyc = true, pyo = true, class = true, o = true, obj = true, lib = true, a = true,
  db = true, sqlite = true, sqlite3 = true, log = true, tmp = true, bak = true, map = true,
  md = true, txt = true, rst = true, csv = true, tsv = true,
}

local IGNORE_DIRS = {
  [".git"] = true, [".hg"] = true, [".svn"] = true,
  ["node_modules"] = true, ["__pycache__"] = true,
  [".venv"] = true, ["venv"] = true, ["env"] = true, [".tox"] = true,
  [".pytest_cache"] = true, [".mypy_cache"] = true, [".ruff_cache"] = true,
  ["dist"] = true, ["build"] = true, ["out"] = true, ["target"] = true,
  ["vendor"] = true, [".next"] = true, [".nuxt"] = true, [".svelte-kit"] = true,
  [".terraform"] = true, [".gradle"] = true, [".idea"] = true, [".vscode"] = true,
  [".cache"] = true, ["bin"] = true, ["obj"] = true, ["coverage"] = true,
  ["tempfiles"] = true, ["appdata"] = true, [".gemini"] = true,
}

-- File extension -> canonical language key
local EXT_TO_LANG = {
  py = "python", pyw = "python", pyi = "python",
  js = "javascript", mjs = "javascript", cjs = "javascript", jsx = "javascript",
  ts = "typescript", mts = "typescript", cts = "typescript", tsx = "typescript",
  go = "go",
  java = "java",
  rs = "rust",
  c = "c", h = "c",
  cpp = "cpp", cc = "cpp", cxx = "cpp", hpp = "cpp", hxx = "cpp", hh = "cpp",
  lua = "lua",
  php = "php",
  html = "html", htm = "html",
  css = "css", scss = "css", sass = "css", less = "css",
  json = "json", jsonc = "json",
  yml = "yaml", yaml = "yaml",
  sh = "bash", bash = "bash", zsh = "bash",
  sql = "sql",
  cs = "csharp",
  xml = "xml",
}

-- Special filenames -> language markers (high-confidence project signals)
local MARKER_FILES = {
  ["pyproject.toml"]   = { lang = "python",     weight = 1.0 },
  ["requirements.txt"] = { lang = "python",     weight = 0.9 },
  ["setup.py"]         = { lang = "python",     weight = 0.9 },
  ["pipfile"]          = { lang = "python",     weight = 0.9 },
  ["poetry.lock"]      = { lang = "python",     weight = 0.8 },
  ["uv.lock"]          = { lang = "python",     weight = 0.8 },
  ["manage.py"]        = { lang = "python",     weight = 0.9 },
  ["tsconfig.json"]    = { lang = "typescript", weight = 1.0 },
  ["jsconfig.json"]    = { lang = "javascript", weight = 0.8 },
  ["package.json"]     = { lang = "javascript", weight = 0.7 },
  ["go.mod"]           = { lang = "go",         weight = 1.0 },
  ["go.work"]          = { lang = "go",         weight = 1.0 },
  ["go.sum"]           = { lang = "go",         weight = 0.7 },
  ["pom.xml"]          = { lang = "java",       weight = 1.0 },
  ["build.gradle"]     = { lang = "java",       weight = 1.0 },
  ["build.gradle.kts"] = { lang = "java",       weight = 1.0 },
  ["settings.gradle"]  = { lang = "java",       weight = 0.8 },
  ["cargo.toml"]       = { lang = "rust",       weight = 1.0 },
  ["cargo.lock"]       = { lang = "rust",       weight = 0.8 },
  ["cmakelists.txt"]   = { lang = "cpp",        weight = 1.0 },
  ["compile_commands.json"] = { lang = "cpp",   weight = 1.0 },
  ["meson.build"]      = { lang = "c",          weight = 0.9 },
  ["composer.json"]    = { lang = "php",        weight = 1.0 },
  ["artisan"]          = { lang = "php",        weight = 0.9 },
  ["dockerfile"]       = { lang = "docker",     weight = 0.9 },
  ["docker-compose.yml"]  = { lang = "docker",  weight = 0.8 },
  ["docker-compose.yaml"] = { lang = "docker",  weight = 0.8 },
}

-- Secondary config languages get slight penalty when real code languages are present
local CONFIG_ONLY_LANGS = {
  json = true, yaml = true, xml = true, docker = true,
}

-- Canonical language -> LSP server names registered in lsp_setup.lua / lsp.servers
local LANG_TO_SERVERS = {
  python     = { "pyright", "ruff_lsp" },
  javascript = { "typescript_ls", "tsserver" },
  typescript = { "typescript_ls", "tsserver" },
  go         = { "gopls" },
  java       = { "jdtls" },
  rust       = { "rust_analyzer" },
  c          = { "clangd" },
  cpp        = { "clangd" },
  lua        = { "lua_ls" },
  php        = { "intelephense" },
  html       = { "vscode_html_ls" },
  css        = { "vscode_css_ls", "cssls" },
  json       = { "vscode_json_ls" },
  yaml       = { "yaml_ls", "yamlls" },
  bash       = { "bash_ls", "bashls" },
  docker     = { "dockerfile_ls_nodejs", "dockerls" },
  sql        = { "sql_ls", "sqlls" },
}

-- Reverse lookup: server_name -> list of languages it serves
local SERVER_TO_LANGS = {}
for lang, srvs in pairs(LANG_TO_SERVERS) do
  for _, sn in ipairs(srvs) do
    SERVER_TO_LANGS[sn] = SERVER_TO_LANGS[sn] or {}
    table.insert(SERVER_TO_LANGS[sn], lang)
  end
end

local function is_generic_root(dir)
  if not dir or dir == "" then return true end
  local norm = dir:lower():gsub("\\", "/"):gsub("/+$", "")
  local up = (os.getenv("USERPROFILE") or os.getenv("HOME") or ""):lower():gsub("\\", "/"):gsub("/+$", "")
  if norm == "" or norm == "c:" or norm == "/" then return true end
  if up ~= "" and (norm == up or norm == up .. "/desktop" or norm == up .. "/documents" or norm == up .. "/downloads") then
    return true
  end
  return false
end

local function ensure_lang_bucket(tbl, lang)
  local b = tbl[lang]
  if not b then
    b = { files = 0, bytes = 0, marker_w = 0, markers = {}, has_open = false }
    tbl[lang] = b
  end
  return b
end

local function compute_ranking(raw_stats, total_files, total_bytes, open_langs, max_servers)
  local has_code_lang = false
  for lang, b in pairs(raw_stats) do
    if not CONFIG_ONLY_LANGS[lang] and (b.files > 0 or b.marker_w > 0) then
      has_code_lang = true
      break
    end
  end

  local ranked = {}
  for lang, b in pairs(raw_stats) do
    local file_share = (total_files > 0) and (b.files / total_files) or 0
    local byte_share = (total_bytes > 0) and (b.bytes / total_bytes) or 0
    local abs_presence = math.min(1.0, math.log(1 + b.files) / 4.0)
    local open_boost = open_langs[lang] and 1.0 or 0.0
    local cfg_penalty = (has_code_lang and CONFIG_ONLY_LANGS[lang] and b.marker_w == 0) and 1.0 or 0.0

    local score = (100.0 * b.marker_w)
                + (35.0 * file_share)
                + (25.0 * byte_share)
                + (15.0 * abs_presence)
                + (20.0 * open_boost)
                - (10.0 * cfg_penalty)

    local m_list = {}
    for mk in pairs(b.markers) do m_list[#m_list + 1] = mk end
    table.sort(m_list)

    ranked[#ranked + 1] = {
      lang      = lang,
      score     = math.floor(score * 10 + 0.5) / 10,
      files     = b.files,
      bytes     = b.bytes,
      markers   = m_list,
      share_pct = math.floor(file_share * 1000 + 0.5) / 10,
      servers   = LANG_TO_SERVERS[lang] or {},
      open_now  = (open_langs[lang] == true),
    }
  end

  table.sort(ranked, function(a, b)
    if a.score ~= b.score then return a.score > b.score end
    if a.files ~= b.files then return a.files > b.files end
    return a.lang < b.lang
  end)

  local allowed_langs = {}
  local allowed_servers = {}
  local cap = tonumber(max_servers)
  if cap == nil then cap = 3 end
  local picked_code_servers = {}
  local unique_srv_count = 0

  for _, item in ipairs(ranked) do
    local is_cfg = CONFIG_ONLY_LANGS[item.lang] == true
    local strong_signal = (#item.markers > 0) or item.open_now or (item.score >= 10.0)
    if (item.files > 0 or #item.markers > 0) and strong_signal then
      local allow_this = false
      if cap <= 0 then
        allow_this = true
      elseif item.open_now then
        allow_this = true
      elseif not is_cfg then
        -- Count distinct primary LSPs so JS+TS sharing typescript_ls only count as 1
        local primary = item.servers[1]
        if primary and picked_code_servers[primary] then
          allow_this = true
        elseif unique_srv_count < cap then
          allow_this = true
          if primary then
            picked_code_servers[primary] = true
            unique_srv_count = unique_srv_count + 1
          end
        end
      elseif not has_code_lang or #item.markers > 0 then
        if unique_srv_count < cap then
          allow_this = true
        end
      end

      if allow_this then
        allowed_langs[item.lang] = true
        for _, sn in ipairs(item.servers) do
          allowed_servers[sn] = true
        end
      end
    end
  end

  return ranked, allowed_langs, allowed_servers
end

---Collect languages of currently open documents.
local function get_open_doc_langs()
  local langs = {}
  for _, doc in ipairs(core.docs or {}) do
    if doc.filename then
      local ext = doc.filename:match("%.([^%.\\/]+)$")
      if ext then
        local l = EXT_TO_LANG[ext:lower()]
        if l then langs[l] = true end
      end
    end
  end
  return langs
end

---Run a synchronous scan (useful for unit tests & small folders).
function Scanner.scan_sync(dir, opts)
  opts = opts or {}
  local max_files = opts.max_files or MAX_FILES
  local max_depth = opts.max_depth or MAX_DEPTH
  local raw_stats = {}
  local total_files, total_bytes = 0, 0

  if not dir or dir == "" then
    return {}, {}, {}
  end

  local function walk(cur_dir, depth)
    if depth > max_depth or total_files >= max_files then return end
    local entries = system.list_dir(cur_dir)
    if not entries then return end
    for _, name in ipairs(entries) do
      if total_files >= max_files then return end
      local low = name:lower()
      local full = cur_dir .. PATHSEP .. name
      local info = system.get_file_info(full)
      if info then
        if info.type == "dir" then
          if not IGNORE_DIRS[low] and not name:match("^%.") then
            walk(full, depth + 1)
          end
        elseif info.type == "file" then
          -- Check marker files (strong weight at root, slightly lower in subdirs)
          local mk = MARKER_FILES[low]
          if mk then
            local b = ensure_lang_bucket(raw_stats, mk.lang)
            local w = (depth == 0) and mk.weight or (mk.weight * 0.5)
            if w > b.marker_w then b.marker_w = w end
            b.markers[name] = true
          elseif low:match("^dockerfile%.") then
            local b = ensure_lang_bucket(raw_stats, "docker")
            b.marker_w = math.max(b.marker_w, depth == 0 and 0.9 or 0.45)
            b.markers[name] = true
          end

          -- Check source file extension
          local ext = low:match("%.([^%.]+)$")
          local lang = ext and EXT_TO_LANG[ext]
          if lang then
            local sz = tonumber(info.size) or 0
            local b = ensure_lang_bucket(raw_stats, lang)
            b.files = b.files + 1
            b.bytes = b.bytes + sz
            total_files = total_files + 1
            total_bytes = total_bytes + sz
          end
        end
      end
    end
  end

  walk(dir, 0)

  local open_langs = opts.open_langs or get_open_doc_langs()
  local max_srvs = opts.max_servers
  if max_srvs == nil then
    max_srvs = config.plugins.lsp and config.plugins.lsp.project_scan_max_servers
  end
  if max_srvs == nil then max_srvs = 3 end

  local ranked, allowed_langs, allowed_servers = compute_ranking(raw_stats, total_files, total_bytes, open_langs, max_srvs)
  Scanner.last_dir        = dir
  Scanner.last_scan_ts    = system.get_time()
  Scanner.stats           = raw_stats
  Scanner.ranking         = ranked
  Scanner.allowed_langs   = allowed_langs
  Scanner.allowed_servers = allowed_servers
  Scanner.total_files     = total_files
  Scanner.total_bytes     = total_bytes
  return ranked, allowed_langs, allowed_servers
end

---Run a non-blocking, cached, time-sliced deep recursive scan.
function Scanner.scan_async(dir, callback, force_refresh)
  dir = dir or core.project_dir
  if not dir or dir == "" then return end

  -- Avoid scanning huge generic folders like Desktop/Home/C:\
  if is_generic_root(dir) then
    Scanner.last_dir = dir
    Scanner.last_scan_ts = system.get_time()
    Scanner.ranking = {}
    Scanner.allowed_langs = {}
    Scanner.allowed_servers = {}
    Scanner.total_files = 0
    Scanner.total_bytes = 0
    if callback then callback({}, {}, {}) end
    return
  end

  local root_info = system.get_file_info(dir)
  local root_mtime = root_info and root_info.modified or 0
  local now_wall = os.time()

  -- 1. Instant cache hit (<0.5 ms) if folder mtime unchanged within TTL
  if not force_refresh then
    local c = load_cache()
    local hit = c[dir]
    if type(hit) == "table" and hit.mtime == root_mtime and (now_wall - (hit.ts or 0)) < CACHE_TTL_SEC and type(hit.ranking) == "table" then
      local allowed_langs, allowed_servers = {}, {}
      for _, l in ipairs(hit.allowed_langs or {}) do allowed_langs[l] = true end
      for _, s in ipairs(hit.allowed_servers or {}) do allowed_servers[s] = true end
      Scanner.last_dir        = dir
      Scanner.last_scan_ts    = system.get_time()
      Scanner.ranking         = hit.ranking
      Scanner.allowed_langs   = allowed_langs
      Scanner.allowed_servers = allowed_servers
      Scanner.total_files     = hit.total_files or 0
      Scanner.total_bytes     = hit.total_bytes or 0
      Scanner.scanning        = false
      if callback then callback(hit.ranking, allowed_langs, allowed_servers) end
      return
    end
  end

  Scanner._scan_seq = Scanner._scan_seq + 1
  local my_seq = Scanner._scan_seq
  Scanner.scanning = true

  -- 2. Root-marker fast path: immediately detect root project languages in <0.5 ms
  local raw_stats = {}
  local total_files, total_bytes = 0, 0
  local subdirs = {}
  local root_entries = system.list_dir(dir) or {}
  for _, name in ipairs(root_entries) do
    local low = name:lower()
    local ext = low:match("%.([^%.]+)$")
    local mk = MARKER_FILES[low]
    if mk then
      local b = ensure_lang_bucket(raw_stats, mk.lang)
      b.marker_w = math.max(b.marker_w, mk.weight)
      b.markers[name] = true
    elseif low:match("^dockerfile%.") then
      local b = ensure_lang_bucket(raw_stats, "docker")
      b.marker_w = math.max(b.marker_w, 0.9)
      b.markers[name] = true
    end
    if not (ext and SKIP_EXTS[ext]) then
      local full = dir .. PATHSEP .. name
      local info = system.get_file_info(full)
      if info then
        if info.type == "dir" then
          if not IGNORE_DIRS[low] and not name:match("^%.") then
            subdirs[#subdirs + 1] = { dir = full, depth = 1 }
          end
        elseif info.type == "file" then
          local lang = ext and EXT_TO_LANG[ext]
          if lang then
            local sz = tonumber(info.size) or 0
            local b = ensure_lang_bucket(raw_stats, lang)
            b.files = b.files + 1
            b.bytes = b.bytes + sz
            total_files = total_files + 1
            total_bytes = total_bytes + sz
          end
        end
      end
    end
  end

  local max_srvs = (config.plugins.lsp and config.plugins.lsp.project_scan_max_servers)
  if max_srvs == nil then max_srvs = 3 end
  local open_langs = get_open_doc_langs()

  -- Publish immediate root-level results so matching LSPs can start right away while deep scan completes
  if next(raw_stats) ~= nil then
    local r0, al0, as0 = compute_ranking(raw_stats, total_files, total_bytes, open_langs, max_srvs)
    Scanner.last_dir        = dir
    Scanner.ranking         = r0
    Scanner.allowed_langs   = al0
    Scanner.allowed_servers = as0
    Scanner.total_files     = total_files
    Scanner.total_bytes     = total_bytes
    if callback then callback(r0, al0, as0, true) end
  end

  -- 3. Time-sliced deep recursive scan (zero artificial sleep!)
  core.add_thread(function()
    local slice_start = system.get_time()
    while #subdirs > 0 and total_files < MAX_FILES do
      if my_seq ~= Scanner._scan_seq then return end
      local cur = table.remove(subdirs)
      local entries = system.list_dir(cur.dir)
      if entries then
        for _, name in ipairs(entries) do
          if my_seq ~= Scanner._scan_seq then return end
          if (system.get_time() - slice_start) >= FRAME_BUDGET_S then
            coroutine.yield()
            slice_start = system.get_time()
          end
          local low = name:lower()
          local ext = low:match("%.([^%.]+)$")
          local mk = MARKER_FILES[low]
          if mk then
            local b = ensure_lang_bucket(raw_stats, mk.lang)
            local w = mk.weight * 0.5
            if w > b.marker_w then b.marker_w = w end
            b.markers[name] = true
          elseif low:match("^dockerfile%.") then
            local b = ensure_lang_bucket(raw_stats, "docker")
            b.marker_w = math.max(b.marker_w, 0.45)
            b.markers[name] = true
          end
          if not (ext and SKIP_EXTS[ext]) then
            local full = cur.dir .. PATHSEP .. name
            local info = system.get_file_info(full)
            if info then
              if info.type == "dir" then
                if cur.depth < MAX_DEPTH and not IGNORE_DIRS[low] and not name:match("^%.") then
                  subdirs[#subdirs + 1] = { dir = full, depth = cur.depth + 1 }
                end
              elseif info.type == "file" then
                local lang = ext and EXT_TO_LANG[ext]
                if lang then
                  local sz = tonumber(info.size) or 0
                  local b = ensure_lang_bucket(raw_stats, lang)
                  b.files = b.files + 1
                  b.bytes = b.bytes + sz
                  total_files = total_files + 1
                  total_bytes = total_bytes + sz
                  if total_files >= MAX_FILES then break end
                end
              end
            end
          end
        end
      end
    end

    if my_seq ~= Scanner._scan_seq then return end
    local ranked, allowed_langs, allowed_servers = compute_ranking(raw_stats, total_files, total_bytes, get_open_doc_langs(), max_srvs)

    Scanner.last_dir        = dir
    Scanner.last_scan_ts    = system.get_time()
    Scanner.stats           = raw_stats
    Scanner.ranking         = ranked
    Scanner.allowed_langs   = allowed_langs
    Scanner.allowed_servers = allowed_servers
    Scanner.total_files     = total_files
    Scanner.total_bytes     = total_bytes
    Scanner.scanning        = false

    -- Store compact cache entry
    local al_arr, as_arr = {}, {}
    for l in pairs(allowed_langs) do al_arr[#al_arr + 1] = l end
    for s in pairs(allowed_servers) do as_arr[#as_arr + 1] = s end
    local c = load_cache()
    c[dir] = {
      ts = os.time(),
      mtime = root_mtime,
      ranking = ranked,
      allowed_langs = al_arr,
      allowed_servers = as_arr,
      total_files = total_files,
      total_bytes = total_bytes,
    }
    _cache_dirty = true
    save_cache()

    if callback then callback(ranked, allowed_langs, allowed_servers, false) end
  end)
end

function Scanner.clear_cache()
  _cache = {}
  _cache_dirty = false
  pcall(os.remove, CACHE_PATH)
end

---Decide whether a registered LSP server should start for the current project.
---@return boolean allowed
---@return string reason
function Scanner.is_server_allowed(server_name, filename, project_dir)
  if config.plugins.lsp and config.plugins.lsp.smart_project_scan == false then
    return true, "project scan disabled"
  end

  local dir = project_dir or core.project_dir
  -- On generic roots (Desktop/Home), allow only the language of the actively opened file
  if is_generic_root(dir) then
    if filename then
      local ext = filename:match("%.([^%.\\/]+)$")
      local flang = ext and EXT_TO_LANG[ext:lower()]
      local s_langs = SERVER_TO_LANGS[server_name]
      if flang and s_langs then
        for _, sl in ipairs(s_langs) do
          if sl == flang then return true, "single-file mode" end
        end
      end
    end
    return false, "generic root directory"
  end

  -- If scan hasn't finished for this directory yet, wait/defer instead of eagerly spawning everything
  if Scanner.last_dir ~= dir then
    return false, "awaiting project language scan"
  end

  if Scanner.allowed_servers[server_name] then
    return true, "detected in project"
  end

  return false, "language not ranked for current project"
end

---Format a concise ranked summary string for notifications/logs.
function Scanner.format_report()
  if #Scanner.ranking == 0 then
    return "No supported source languages detected in " .. tostring(Scanner.last_dir or "(none)")
  end
  local lines = {
    string.format("Project LSP Scan (%d files in %s):", Scanner.total_files, tostring(Scanner.last_dir or ""))
  }
  for i, item in ipairs(Scanner.ranking) do
    local tag = Scanner.allowed_langs[item.lang] and "[ON] " or "[--] "
    local mk = (#item.markers > 0) and (" markers=" .. table.concat(item.markers, ",")) or ""
    lines[#lines + 1] = string.format(
      "  %d. %s%-11s score=%5.1f  files=%4d (%4.1f%%)%s",
      i, tag, item.lang, item.score, item.files, item.share_pct, mk
    )
    if i >= 12 then break end
  end
  return table.concat(lines, "\n")
end

return Scanner
