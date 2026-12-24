--- mod-version:3
-- 
-- Official LSP Configuration & On-Demand Toggles
-- 

local core = require "core"
local common = require "core.common"
local command = require "core.command"
local keymap = require "core.keymap"
local config = require "core.config"
if config.plugins.lsp == false then return end
local ok_lspcfg, lspconfig_or_err = pcall(require, "plugins.lsp.config")
local lspconfig = ok_lspcfg and lspconfig_or_err or nil
if not ok_lspcfg then
  core.error("[LSP Setup] Failed to load plugins.lsp.config: %s", tostring(lspconfig_or_err))
end
local lsp = require "plugins.lsp"
local util = require "plugins.lsp.util"
local scanner = nil
if config.plugins.project_lsp_scanner ~= false then
  local ok_sc, sc_mod = pcall(require, "plugins.project_lsp_scanner")
  if ok_sc then scanner = sc_mod end
end

-- Fix autocomplete empty needle (vital for dot triggers & instant dropdowns)
local orig_fuzzy_match = common.fuzzy_match
function common.fuzzy_match(haystack, needle, files)
  if type(haystack) == "table" and (not needle or needle == "") then
    local res = {}
    for _, item in ipairs(haystack) do
      table.insert(res, item)
    end
    return res
  end
  return orig_fuzzy_match(haystack, needle, files)
end

-- [ULTRA-LIGHTWEIGHT ON-DEMAND LSP]
-- Respect init.lua / user_settings.lua; toggle anytime via Alt+L / Ctrl+Alt+L.
if config.plugins.lsp.autostart_server == nil then
  config.plugins.lsp.autostart_server = false
end
if config.plugins.lsp.is_enabled == nil then
  config.plugins.lsp.is_enabled = config.plugins.lsp.autostart_server
end

-- Keep server verbosity quiet by default to save disk I/O and RAM (respects Settings UI)
if config.plugins.lsp.log_server_stderr == nil then
  config.plugins.lsp.log_server_stderr = false
end

-- Enhanced Autocomplete & Inline Diagnostics Configuration (respects Settings UI)
if config.plugins.autocomplete.min_len == nil then
  config.plugins.autocomplete.min_len = 1        -- Trigger suggestions instantly on 1st character (like VS Code)
end
if config.plugins.autocomplete.max_suggestions == nil then
  config.plugins.autocomplete.max_suggestions = 100
end

-- Lint+ Inline Messages & Error Underlines (Diagnostics)
config.lint = config.lint or {}
config.lint.inline_messages = { error = true, warning = true, info = true, hint = true }
config.lint.lens_style = "solid"               -- Underline problematic code

-- Extreme Resource Saving Configurations (defaults only — never clobber Settings UI)
if config.plugins.lsp.stop_unneeded_servers == nil then
  config.plugins.lsp.stop_unneeded_servers = true  -- Instantly kill servers when their last file tab is closed
end
if config.plugins.lsp.more_yielding == nil then
  config.plugins.lsp.more_yielding = true          -- Prevents editor freezing during heavy background parsing
end
if config.plugins.lsp.force_verbosity_off == nil then
  config.plugins.lsp.force_verbosity_off = true    -- Disables heavy server logging to save disk I/O and RAM
end
if config.plugins.lsp.smart_project_scan == nil then
  config.plugins.lsp.smart_project_scan = true
end
if config.plugins.lsp.project_scan_max_servers == nil then
  config.plugins.lsp.project_scan_max_servers = 3
end
if config.plugins.lsp.prestart_detected == nil then
  config.plugins.lsp.prestart_detected = false
end

local _lsp_servers_configured = false
local function ensure_lsp_servers_configured()
  if _lsp_servers_configured or not lspconfig then return end
  _lsp_servers_configured = true
  --------------------------------------------------------------------------------
  -- RESOURCE OPTIMIZED LANGUAGE SERVERS WITH PRE-FLIGHT EXISTENCE CHECKS
  --------------------------------------------------------------------------------
  
  -- Single-pass PATH executable index: turns 3,000+ io.open() probes into ~40 list_dir() + O(1) lookups
  local path_index = nil
  local function get_path_index()
    if path_index ~= nil then return path_index end
    path_index = {}
    local path_env = os.getenv("PATH") or ""
    local sep = (PLATFORM == "Windows") and ";" or ":"
    for dir in path_env:gmatch("[^" .. sep .. "]+") do
      dir = dir:gsub('^"(.*)"$', '%1'):gsub("[/\\]+$", "")
      local entries = system.list_dir(dir)
      if entries then
        for _, fn in ipairs(entries) do
          local key = (PLATFORM == "Windows") and fn:lower() or fn
          if not path_index[key] then
            path_index[key] = dir .. PATHSEP .. fn
          end
        end
      end
    end
    return path_index
  end

  local win_exts = (PLATFORM == "Windows") and { "", ".exe", ".cmd", ".bat" } or { "" }
  local function fast_find_bin(name)
    if not name or name == "" then return nil, false end
    if name:find("[/\\]") then
      if util.file_exists(name) then return name, true end
      return nil, false
    end
    local idx = get_path_index()
    local low = (PLATFORM == "Windows") and name:lower() or name
    for _, ext in ipairs(win_exts) do
      local hit = idx[low .. ext]
      if hit then return hit, true end
    end
    return nil, false
  end

  local function resolve_first_bin(candidates, max_n)
    local count = max_n or #candidates
    for i = 1, count do
      local cand = candidates[i]
      if cand and cand ~= "" then
        local hit, is_file = fast_find_bin(cand)
        if hit then return hit, is_file end
      end
    end
    return nil, false
  end

  local node_bin = select(1, fast_find_bin("node"))

  local function win_cmd(bin, args)
    local out = {}
    if PLATFORM == "Windows" and not bin:lower():match("%.exe$") then
      table.insert(out, "cmd.exe")
      table.insert(out, "/c")
    end
    table.insert(out, bin)
    if args then
      for _, a in ipairs(args) do table.insert(out, a) end
    end
    return out
  end

  -- 1. Rust: Disable heavy `cargo check` on every keystroke/save
  local home_dir = HOME or os.getenv("USERPROFILE") or os.getenv("HOME")
  local rust_candidates = { "rust-analyzer" }
  if home_dir then
    table.insert(rust_candidates, home_dir .. PATHSEP .. ".cargo" .. PATHSEP .. "bin" .. PATHSEP .. ((PLATFORM == "Windows") and "rust-analyzer.exe" or "rust-analyzer"))
  end
  local rust_bin, rust_is_file = resolve_first_bin(rust_candidates)
  if rust_bin then
    lspconfig.rust_analyzer.setup({
      command = win_cmd(rust_bin),
      windows_skip_cmd = (PLATFORM == "Windows" and rust_is_file and rust_bin:lower():match("%.exe$") ~= nil),
      settings = {
        ["rust-analyzer"] = {
          checkOnSave = { enable = false }, -- Stops heavy compiling on save
          cargo = { autoreload = false },   -- Stops background polling
          diagnostics = { disabled = {"unresolved-proc-macro"} }
        }
      }
    })
  end
  
  -- 2. Go: Auto-resolve gopls from PATH, GOPATH/bin, or ~/go/bin
  local gopath_env = os.getenv("GOPATH")
  local gopls_exe = (PLATFORM == "Windows") and "gopls.exe" or "gopls"
  local gopls_candidates = { "gopls" }
  if gopath_env then table.insert(gopls_candidates, gopath_env .. PATHSEP .. "bin" .. PATHSEP .. gopls_exe) end
  if home_dir then table.insert(gopls_candidates, home_dir .. PATHSEP .. "go" .. PATHSEP .. "bin" .. PATHSEP .. gopls_exe) end
  local gopls_bin, gopls_is_file = resolve_first_bin(gopls_candidates)
  if gopls_bin then
    lspconfig.gopls.setup({
      command = win_cmd(gopls_bin),
      windows_skip_cmd = (PLATFORM == "Windows" and gopls_is_file and gopls_bin:lower():match("%.exe$") ~= nil),
      settings = { gopls = { analyses = { unusedparams = true } } }
    })
  else
    core.log_quiet("[LSP Setup] 'gopls' not found on system. Go LSP will remain disabled until installed.")
  end
  
  -- 3. Java (JDTLS): Dynamically resolve per-user USERDIR paths cleanly
  local jdtls_bin_name = (PLATFORM == "Windows") and "jdtls.bat" or "jdtls"
  local jdtls_local = USERDIR .. PATHSEP .. "jdtls" .. PATHSEP .. "bin" .. PATHSEP .. jdtls_bin_name
  local jdtls_data  = USERDIR .. PATHSEP .. "jdtls_data"
  local jdtls_cmd = nil
  if util.file_exists(jdtls_local) then
    jdtls_cmd = { jdtls_local, "-data", jdtls_data }
  elseif util.command_exists("jdtls") then
    jdtls_cmd = { "jdtls", "-data", jdtls_data }
  end

  if jdtls_cmd then
    lspconfig.jdtls.setup({
      command = jdtls_cmd
    })
  else
    core.log_quiet("[LSP Setup] JDTLS executable not found. Java LSP disabled.")
  end
  
  -- 4. Python (Pyright): Launch node.exe + langserver.index.js directly on Windows (skips cmd.exe shell)
  local pyright_bin = resolve_first_bin({ "pyright-langserver", "pyright" })
  if pyright_bin then
    local py_settings = {
      analysis = {
        diagnosticMode = "openFilesOnly",  -- Crucial: Kills workspace-wide CPU spikes
        typeCheckingMode = "basic",        -- Avoid deep type-checking overhead
        autoSearchPaths = true,
        autoImportCompletions = true,
        useLibraryCodeForTypes = true,
      }
    }
    if PLATFORM == "Windows" then
      for _, py_cand in ipairs({
        "C:\\Python314\\python.exe",
        "C:\\Python313\\python.exe",
        "C:\\Python312\\python.exe",
      }) do
        if util.file_exists(py_cand) then
          py_settings.pythonPath = py_cand
          break
        end
      end
    end
    local pyright_opts = {
      settings = { python = py_settings }
    }
    local appdata_npm = os.getenv("APPDATA")
    local pyright_js = appdata_npm and (appdata_npm .. "\\npm\\node_modules\\pyright\\langserver.index.js")
    if PLATFORM == "Windows" and node_bin and pyright_js and util.file_exists(pyright_js) then
      pyright_opts.command = { node_bin, pyright_js, "--stdio" }
      pyright_opts.windows_skip_cmd = true
    elseif PLATFORM == "Windows" then
      pyright_opts.command = { "cmd.exe", "/c", "pyright-langserver", "--stdio" }
    end
    lspconfig.pyright.setup(pyright_opts)
  end
  
  -- Python (Ruff): Lightning fast Rust-based formatter and linter
  local ruff_bin, ruff_is_file = resolve_first_bin({ "ruff" })
  if ruff_bin then
    lsp.add_server({
      name = "ruff_lsp", language = "python",
      file_patterns = { "%.py$" },
      command = win_cmd(ruff_bin, { "server" }),
      windows_skip_cmd = (PLATFORM == "Windows" and ruff_is_file and ruff_bin:lower():match("%.exe$") ~= nil),
      verbose = false
    })
  end
  
  -- 5. JS/TS (TSServer): Direct node.exe launch + native Windows tsserver.js path
  if resolve_first_bin({ "typescript-language-server" }) then
    local tsserver_path = nil
    local appdata_npm = os.getenv("APPDATA")
    local npm_prefix = os.getenv("NPM_CONFIG_PREFIX")
    local ts_candidates = {}
    if core.project_dir then table.insert(ts_candidates, core.project_dir .. "/node_modules/typescript/lib/tsserver.js") end
    if npm_prefix then table.insert(ts_candidates, npm_prefix .. "/node_modules/typescript/lib/tsserver.js") end
    if appdata_npm then
      table.insert(ts_candidates, appdata_npm .. "/npm/node_modules/typescript/lib/tsserver.js")
      table.insert(ts_candidates, appdata_npm .. "/npm/node_modules/eas-cli/node_modules/typescript/lib/tsserver.js")
    end
    if home_dir then table.insert(ts_candidates, home_dir .. "/.npm-global/lib/node_modules/typescript/lib/tsserver.js") end
    table.insert(ts_candidates, "/usr/local/lib/node_modules/typescript/lib/tsserver.js")
    for _, p in ipairs(ts_candidates) do
      if p and util.file_exists(p) then
        tsserver_path = (PLATFORM == "Windows") and p:gsub("/", "\\") or p
        break
      end
    end

    local ts_init = {
      typescript = { disableAutomaticTypeAcquisition = true },
      javascript = { disableAutomaticTypeAcquisition = true }
    }
    if tsserver_path then
      ts_init.tsserver = { path = tsserver_path }
    end

    local ts_opts = {
      init_options = ts_init,
      settings = {
        typescript = { disableAutomaticTypeAcquisition = true },
        javascript = { disableAutomaticTypeAcquisition = true }
      }
    }
    local tsls_js = appdata_npm and (appdata_npm .. "\\npm\\node_modules\\typescript-language-server\\lib\\cli.mjs")
    if PLATFORM == "Windows" and node_bin and tsls_js and util.file_exists(tsls_js) then
      ts_opts.command = { node_bin, tsls_js, "--stdio" }
      ts_opts.windows_skip_cmd = true
    elseif PLATFORM == "Windows" then
      ts_opts.command = { "cmd.exe", "/c", "typescript-language-server", "--stdio" }
    end
    lspconfig.tsserver.setup(ts_opts)
  else
    core.log_quiet("[LSP Setup] 'typescript-language-server' not found on system. JS/TS LSP disabled until installed.")
  end

  -- 6. C/C++ (clangd): auto-register if installed (with MinGW/GCC query-driver for stdlib headers)
  local clangd_candidates = {
    "clangd",
    "C:\\Program Files\\LLVM\\bin\\clangd.exe",
    "C:\\msys64\\ucrt64\\bin\\clangd.exe",
    "C:\\msys64\\mingw64\\bin\\clangd.exe",
  }
  local winget_pkgs = (PLATFORM == "Windows") and os.getenv("LOCALAPPDATA") and (os.getenv("LOCALAPPDATA") .. "\\Microsoft\\WinGet\\Packages") or nil
  local gcc_query_globs = {}
  if winget_pkgs then
    local wp_entries = system.list_dir(winget_pkgs)
    if wp_entries then
      for _, entry in ipairs(wp_entries) do
        local low = entry:lower()
        if low:find("llvm.clangd", 1, true) then
          local sub = winget_pkgs .. "\\" .. entry
          local sub_entries = system.list_dir(sub)
          if sub_entries then
            for _, se in ipairs(sub_entries) do
              table.insert(clangd_candidates, sub .. "\\" .. se .. "\\bin\\clangd.exe")
            end
          end
          table.insert(clangd_candidates, sub .. "\\bin\\clangd.exe")
        elseif low:find("winlibs", 1, true) then
          local sub = winget_pkgs .. "\\" .. entry .. "\\mingw64\\bin"
          if util.file_exists(sub .. "\\g++.exe") then
            table.insert(gcc_query_globs, (sub .. "\\g++.exe"):gsub("\\", "/"))
          end
          if util.file_exists(sub .. "\\gcc.exe") then
            table.insert(gcc_query_globs, (sub .. "\\gcc.exe"):gsub("\\", "/"))
          end
        end
      end
    end
  end
  local gpp_bin = select(1, fast_find_bin("g++"))
  local gcc_bin = select(1, fast_find_bin("gcc"))
  if gpp_bin then table.insert(gcc_query_globs, gpp_bin:gsub("\\", "/")) end
  if gcc_bin then table.insert(gcc_query_globs, gcc_bin:gsub("\\", "/")) end
  if PLATFORM == "Windows" then
    table.insert(gcc_query_globs, "C:/msys64/ucrt64/bin/g++.exe")
    table.insert(gcc_query_globs, "C:/msys64/ucrt64/bin/gcc.exe")
    table.insert(gcc_query_globs, "C:/msys64/mingw64/bin/g++.exe")
    table.insert(gcc_query_globs, "C:/msys64/mingw64/bin/gcc.exe")
  end
  -- Deduplicate query-driver globs
  local seen_qd, uniq_qd = {}, {}
  for _, q in ipairs(gcc_query_globs) do
    local k = (PLATFORM == "Windows") and q:lower() or q
    if not seen_qd[k] then
      seen_qd[k] = true
      table.insert(uniq_qd, q)
    end
  end

  local clangd_bin, clangd_is_file = resolve_first_bin(clangd_candidates)
  if clangd_bin and lspconfig.clangd then
    local clangd_args = {
      "--background-index=false",
      "--completion-style=detailed",
      "--header-insertion=iwyu",
    }
    if #uniq_qd > 0 then
      table.insert(clangd_args, "--query-driver=" .. table.concat(uniq_qd, ","))
    end
    lspconfig.clangd.setup({
      command = win_cmd(clangd_bin, clangd_args),
      windows_skip_cmd = (PLATFORM == "Windows" and clangd_is_file and clangd_bin:lower():match("%.exe$") ~= nil),
    })
  end

  -- 7. Web Languages (HTML / CSS / JSON) — resolve exact installed binary name (no nested table)
  local html_bin = resolve_first_bin({ "vscode-html-language-server", "vscode-html-languageserver", "html-languageserver" })
  if html_bin and lspconfig.vscode_html_ls then
    lspconfig.vscode_html_ls.setup({ command = win_cmd(html_bin, { "--stdio" }) })
  end

  local css_bin = resolve_first_bin({ "vscode-css-language-server", "vscode-css-languageserver", "css-languageserver" })
  if css_bin and lspconfig.vscode_css_ls then
    lspconfig.vscode_css_ls.setup({
      command = win_cmd(css_bin, { "--stdio" }),
      file_patterns = { "%.css$", "%.scss$", "%.less$", "%.sass$" },
    })
  end

  local json_bin = resolve_first_bin({ "vscode-json-language-server", "vscode-json-languageserver", "json-languageserver" })
  if json_bin and lspconfig.vscode_json_ls then
    lspconfig.vscode_json_ls.setup({ command = win_cmd(json_bin, { "--stdio" }) })
  end

  -- 8. Additional Languages (Lua, PHP, Bash, YAML, Dockerfile, SQL) — auto-register when installed
  local lua_bin = resolve_first_bin({ "lua-language-server" })
  if lua_bin and lspconfig.lua_ls then
    lspconfig.lua_ls.setup({ command = win_cmd(lua_bin) })
  end

  local php_bin = resolve_first_bin({ "intelephense" })
  if php_bin and lspconfig.intelephense then
    lspconfig.intelephense.setup({ command = win_cmd(php_bin, { "--stdio" }) })
  end

  local bash_bin = resolve_first_bin({ "bash-language-server" })
  if bash_bin and lspconfig.bashls then
    lspconfig.bashls.setup({ command = win_cmd(bash_bin, { "start" }) })
  end

  local yaml_bin = resolve_first_bin({ "yaml-language-server" })
  if yaml_bin and lspconfig.yamlls then
    lspconfig.yamlls.setup({ command = win_cmd(yaml_bin, { "--stdio" }) })
  end

  local docker_bin = resolve_first_bin({ "docker-langserver", "dockerfile-language-server-nodejs" })
  if docker_bin and lspconfig.dockerls then
    lspconfig.dockerls.setup({ command = win_cmd(docker_bin, { "--stdio" }) })
  end

  local sql_bin = resolve_first_bin({ "sql-language-server", "sqls" })
  if sql_bin and lspconfig.sql_ls then
    lspconfig.sql_ls.setup({ command = win_cmd(sql_bin, { "up", "--method", "stdio" }) })
  end
end

-- Register lightweight server configs (zero subprocesses spawned until scanner approves & file opens or Ctrl+Alt+L)
ensure_lsp_servers_configured()

local _manual_lsp_override = false

local function stop_disallowed_servers(project_dir)
  if not scanner or config.plugins.lsp.smart_project_scan == false then return end
  for sname, srv in pairs(lsp.servers_running or {}) do
    local allowed = scanner.is_server_allowed(sname, nil, project_dir)
    if not allowed and not _manual_lsp_override then
      pcall(function() srv:exit() end)
      pcall(function() require("plugins.lsp.diagnostics").clear_server(sname) end)
      lsp.servers_running = util.table_remove_key(lsp.servers_running, sname)
      core.log_quiet("[LSP Scan] Stopped '%s' (not used in %s)", sname, tostring(project_dir))
    end
  end
end

local function run_project_scan(dir, show_report, force_refresh)
  if not scanner then return end
  dir = dir or core.project_dir
  scanner.scan_async(dir, function(ranked, allowed_langs, allowed_servers, is_preliminary)
    if not is_preliminary then
      stop_disallowed_servers(dir)
    end
    -- Activate ONLY allowed LSPs for currently open documents (or pre-warm if enabled)
    if config.plugins.lsp.is_enabled ~= false and config.plugins.lsp.autostart_server then
      for _, doc in ipairs(core.docs or {}) do
        if doc.filename then
          lsp.start_server(doc.filename, dir)
          if doc.lsp_open ~= true then
            pcall(lsp.open_document, doc)
          end
        end
      end
      if not is_preliminary and config.plugins.lsp.prestart_detected then
        for sname, is_ok in pairs(allowed_servers or {}) do
          if is_ok and lsp.servers[sname] and not lsp.servers_running[sname] then
            local pats = lsp.servers[sname].file_patterns or {}
            local dummy = pats[1] and ("__warm__" .. pats[1]:gsub("[%%%$%^]", "")) or nil
            if dummy then pcall(lsp.start_server, dummy, dir) end
          end
        end
      end
    end

    if is_preliminary then return end
    local top_langs = {}
    for _, item in ipairs(ranked or {}) do
      if allowed_langs[item.lang] then
        table.insert(top_langs, string.format("%s(%.0f%%)", item.lang, item.share_pct))
      end
    end
    local summary = (#top_langs > 0)
      and ("Active LSP languages: " .. table.concat(top_langs, ", "))
      or "No project LSP languages detected."
    if show_report then
      core.log("[LSP Scan] %s", summary)
      core.log_quiet("%s", scanner.format_report())
    else
      core.log_quiet("[LSP Scan] %s", summary)
    end
  end, force_refresh)
end

if scanner then
  lsp.should_start_server = function(server_name, filename, project_dir)
    if _manual_lsp_override then
      return true, "manual override"
    end
    return scanner.is_server_allowed(server_name, filename, project_dir)
  end

  local orig_set_project_dir = core.set_project_dir
  function core.set_project_dir(new_dir, ...)
    local res = orig_set_project_dir(new_dir, ...)
    if res and new_dir and new_dir ~= scanner.last_dir then
      _manual_lsp_override = false
      run_project_scan(new_dir, false, false)
    end
    return res
  end

  -- Run immediately on first tick (no artificial 250ms delay)
  core.add_thread(function()
    if core.project_dir then
      run_project_scan(core.project_dir, false, false)
    end
  end)
end

-- Command for toggling LSP on demand + project scan commands
command.add(nil, {
  ["lsp:toggle-servers"] = function()
    config.plugins.lsp.is_enabled = not config.plugins.lsp.is_enabled
    if config.plugins.lsp.is_enabled then
      _manual_lsp_override = false
      ensure_lsp_servers_configured()
      if scanner and scanner.last_dir ~= core.project_dir then
        run_project_scan(core.project_dir, false, false)
      else
        lsp.start_servers()
      end
      core.log("[LSP] Enabled — Starting project-matched Language Servers")
    else
      _manual_lsp_override = false
      lsp.stop_servers()
      local ac = package.loaded["plugins.autocomplete"]
      if ac and ac.close then ac.close() end
      local gt = package.loaded["plugins.ghost_text"]
      if gt and gt.clear then gt.clear() end
      core.log("[LSP] Disabled — Language Servers, autocomplete, and ghost text stopped")
    end
  end,
  ["lsp:scan-project"] = function()
    if not scanner then
      core.warn("[LSP Scan] Scanner plugin is disabled.")
      return
    end
    _manual_lsp_override = false
    run_project_scan(core.project_dir, true, true)
  end,
  ["lsp:project-report"] = function()
    if not scanner then
      core.warn("[LSP Scan] Scanner plugin is disabled.")
      return
    end
    core.log("[LSP Scan]\n%s", scanner.format_report())
  end,
})

local ok_s, settings = pcall(require, "plugins.settings")
if ok_s and type(settings) == "table" and settings.add then
  settings.add("LSP Project Scanner", {
    {
      label = "Smart Project Language Scan",
      description = "Recursively scan the active project and start LSP servers ONLY for ranked languages used in it.",
      path = "plugins.lsp.smart_project_scan",
      type = settings.type.TOGGLE,
      default = true,
    },
    {
      label = "Max Auto-Started LSP Languages",
      description = "Maximum primary language servers auto-enabled per project (0 = allow all detected).",
      path = "plugins.lsp.project_scan_max_servers",
      type = settings.type.NUMBER,
      default = 3,
      min = 0,
      max = 12,
      step = 1,
    },
    {
      label = "Pre-warm Top Project LSPs",
      description = "Start detected LSP servers immediately after scan (OFF = lazy start on first matching file).",
      path = "plugins.lsp.prestart_detected",
      type = settings.type.TOGGLE,
      default = false,
    },
  })
end

-- Official Lite XL LSP Keybindings (As requested from documentation)
keymap.add { 
  -- Inline Diagnostics & Troubleshooting
  ["shift+alt+e"] = "lsp:toggle-diagnostics",
  ["alt+e"]       = "lsp:view-document-diagnostics",
  ["ctrl+alt+e"]  = "lsp:view-all-diagnostics",
  
  -- Symbol Search
  ["alt+s"]       = "lsp:view-document-symbols",
  ["shift+alt+s"] = "lsp:find-workspace-symbol",
  
  -- Navigation
  ["alt+d"]       = "lsp:goto-definition",
  ["alt+f"]       = "lsp:find-references",
  
  -- Document Formatting
  ["alt+shift+f"] = "lsp:format-document",
  
  -- Custom Quality of Life additions
  ["ctrl+alt+l"]  = "lsp:toggle-servers",
  ["ctrl+space"]  = "autocomplete:trigger"
}
