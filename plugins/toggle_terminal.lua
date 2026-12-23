
-- [AUTO-GENERATED CACHED COLORS FOR GC OPTIMIZATION]
local _COLOR_CACHE_0 = {255, 50, 50, 255}
local _COLOR_CACHE_1 = { 0,0,0,255 }
local _COLOR_CACHE_2 = {255, 255, 255, 255}
-- mod-version:3
-- Terminal bottom sheet (Ctrl+`)
-- Uses size animation (like treeview) for hide/show — no node removal needed.
-- Command-runner mode: each Enter runs cmd.exe /c <command> (reliable on Windows).

local core    = require "core"
local config  = require "core.config"
local style   = require "core.style"
local command = require "core.command"
local common  = require "core.common"

local function append_wrapped(lines, kind, text, max_chars)
  table.insert(lines, { kind = kind, text = text })
end

local View    = require "core.view"
local process = require "process"
local system  = require "system"
local ui_smooth = require "libraries.ui_smooth"

local _PORT_RED_COL   = { common.color "#FB4934" }
local _DARK_BTN_FALL  = { common.color "#444444" }
local _ACCENT_FALL    = { common.color "#E67E80" }
local _CURSOR_FALL    = { common.color "#A9DC76" }
local _ANSI_CACHE_KEY = nil
local _ANSI_CACHE_PAL = nil
local _ANSI_CACHE_BRT = nil
local function get_ansi_palettes()
  local sig = tostring(style.background3) .. ":" .. tostring(style.error) .. ":" .. tostring(style.accent) .. ":" .. tostring(style.text) .. ":" .. tostring(style.dim)
  if _ANSI_CACHE_KEY ~= sig then
    _ANSI_CACHE_KEY = sig
    _ANSI_CACHE_PAL = {
      [0] = style.background3 or { common.color("#333333") },
      [1] = style.error or { common.color("#cc6666") },
      [2] = style.accent or { common.color("#b5bd68") },
      [3] = style.syntax.string or { common.color("#f0c674") },
      [4] = style.syntax.keyword or { common.color("#81a2be") },
      [5] = style.syntax.literal or { common.color("#b294bb") },
      [6] = style.syntax.operator or { common.color("#8abeb7") },
      [7] = style.text or { common.color("#c5c8c6") },
    }
    _ANSI_CACHE_BRT = {
      [0] = style.dim or { common.color("#666666") },
      [1] = { common.color("#d54e53") },
      [2] = { common.color("#b9ca4a") },
      [3] = { common.color("#e7c547") },
      [4] = { common.color("#7aa6da") },
      [5] = { common.color("#c397d8") },
      [6] = { common.color("#70c0b1") },
      [7] = { common.color("#ffffff") },
    }
  end
  return _ANSI_CACHE_PAL, _ANSI_CACHE_BRT
end

local function shell_quote(value)
  value = tostring(value or "")
  return "'" .. value:gsub("'", "'\\''") .. "'"
end

local function utf8_prev_index(text, cursor)
  cursor = math.max(1, math.min(cursor or (#text + 1), #text + 1))
  if cursor <= 1 then return 1 end
  local i = cursor - 1
  while i > 1 do
    local b = text:byte(i)
    if not b or b < 0x80 or b >= 0xC0 then break end
    i = i - 1
  end
  return i
end

local function utf8_next_index(text, cursor)
  cursor = math.max(1, math.min(cursor or (#text + 1), #text + 1))
  if cursor > #text then return #text + 1 end
  local i = cursor + 1
  while i <= #text do
    local b = text:byte(i)
    if not b or b < 0x80 or b >= 0xC0 then break end
    i = i + 1
  end
  return i
end

local function sort_positions(l1, c1, l2, c2)
  if l1 < l2 or (l1 == l2 and c1 <= c2) then
    return l1, c1, l2, c2
  end
  return l2, c2, l1, c1
end

local function strip_ansi(text)
  return text:gsub("\027%[[%?0-9;]*[A-Za-z]", "")
end

local ANSI_COLS_30 = {
  [30] = {common.color("#282828")},
  [31] = {common.color("#CC241D")},
  [32] = {common.color("#98971A")},
  [33] = {common.color("#D79921")},
  [34] = {common.color("#458588")},
  [35] = {common.color("#B16286")},
  [36] = {common.color("#689D6A")},
  [37] = {common.color("#A89984")},
}
local ANSI_COLS_90 = {
  [90] = {common.color("#928374")},
  [91] = {common.color("#FB4934")},
  [92] = {common.color("#B8BB26")},
  [93] = {common.color("#FABD2F")},
  [94] = {common.color("#83A598")},
  [95] = {common.color("#D3869B")},
  [96] = {common.color("#8EC07C")},
  [97] = {common.color("#EBDBB2")},
}

local function draw_ansi_text(font, text, x, y, default_color)
  if not text:find("\027%[") then
    return renderer.draw_text(font, text, x, y, default_color)
  end
  
  local cx = x
  local current_color = default_color
  local last_pos = 1
  for start_pos, codes, end_pos in text:gmatch("()\027%[([0-9;]*)m()") do
    if start_pos > last_pos then
      local sub = text:sub(last_pos, start_pos - 1)
      renderer.draw_text(font, sub, cx, y, current_color)
      cx = cx + font:get_width(sub)
    end
    
    if codes == "0" or codes == "" then current_color = default_color end
    for code in codes:gmatch("%d+") do
      local n = tonumber(code)
      if n == 0 then current_color = default_color
      elseif n >= 30 and n <= 37 then
        current_color = ANSI_COLS_30[n] or default_color
      elseif n >= 90 and n <= 97 then
        current_color = ANSI_COLS_90[n] or default_color
      end
    end
    last_pos = end_pos
  end
  if last_pos <= #text then
    renderer.draw_text(font, text:sub(last_pos), cx, y, current_color)
    cx = cx + font:get_width(text:sub(last_pos))
  end
  return cx
end

local function get_prompt(s)
  if s.shell.is_port_manager then return "" end
  if s.proc then return "" end
  if core.active_codespace then
    if s.waiting_sentinel then return "" end  -- running, no input prompt
    local repo_only = core.active_codespace.repo:match("[^/]+$") or core.active_codespace.repo
    return "\u{f09b} /workspaces/" .. repo_only .. "$ "
  end
  local prefix = ""
  if s.venv_name then prefix = "(" .. s.venv_name .. ") " end
  local suffix = (PLATFORM == "Windows" and "> " or "$ ")
  if s.shell.name and s.shell.name:match("Bash") then suffix = "$ " end
  return prefix .. (s.shell.prompt_prefix or "") .. (s.cwd or core.project_dir) .. suffix
end

local shells = {}
if PLATFORM == "Windows" then
  local wsl_distro = nil
  if core.project_dir then
    wsl_distro = core.project_dir:match("^\\\\wsl%.localhost\\([^\\]+)") or core.project_dir:match("^\\\\wsl%$\\([^\\]+)")
  end

  if wsl_distro then
    table.insert(shells, { name = "WSL (" .. wsl_distro .. ")", cmd = {"wsl.exe", "-d", wsl_distro}, prompt_prefix = "" })
  end

  table.insert(shells, { name = "PowerShell", cmd = {"powershell.exe", "-NoProfile"}, prompt_prefix = "" })
  table.insert(shells, { name = "Command Prompt", cmd = {"cmd.exe"}, prompt_prefix = "" })

  local sys = require "system"
  if sys.get_file_info("C:\\Program Files\\Git\\bin\\bash.exe") then
    table.insert(shells, { name = "Git Bash", cmd = {"C:\\Program Files\\Git\\bin\\bash.exe", "--login", "-i"}, prompt_prefix = "" })
  end
  if not wsl_distro and sys.get_file_info("C:\\Windows\\System32\\wsl.exe") then
    table.insert(shells, { name = "WSL", cmd = {"C:\\Windows\\System32\\wsl.exe", "-e", "bash"}, prompt_prefix = "" })
  end
else
  local function has_cmd(c) return os.execute("command -v " .. c .. " >/dev/null 2>&1") == 0 end
  if has_cmd("bash") then table.insert(shells, { name = "bash", cmd = {"bash"}, prompt_prefix = "" }) end
  if has_cmd("zsh") then table.insert(shells, { name = "zsh", cmd = {"zsh"}, prompt_prefix = "" }) end
  table.insert(shells, { name = "sh", cmd = {"sh"}, prompt_prefix = "" })
end
table.insert(shells, { name = "Port Manager", is_port_manager = true })


-- ── Config ────────────────────────────────────────────────────────────────────
config.terminal = {
  target_height = 220,
  min_height    = 80,
  scrollback    = 500,   -- max output lines kept
}

-- ── Dynamic contrast helpers (same logic as mossy_statusbar/treeview) ────────
local function luminance(r, g, b)
  return r * 0.299 + g * 0.587 + b * 0.114
end

local function get_contrast_bg(base)
  if type(base) ~= "table" then return base end
  local r, g, b, a = base[1], base[2], base[3], base[4] or 255
  local lum = luminance(r, g, b)
  if lum > 128 then
    return { math.max(0, math.floor(r*0.92)), math.max(0, math.floor(g*0.92)), math.max(0, math.floor(b*0.92)), a }
  else
    return { math.min(255, math.floor(r+(255-r)*0.08)), math.min(255, math.floor(g+(255-g)*0.08)), math.min(255, math.floor(b+(255-b)*0.08)), a }
  end
end

local function get_contrast_fg(bg)
  if type(bg) ~= "table" then return _COLOR_CACHE_1 end
  local r, g, b = bg[1], bg[2], bg[3]
  -- If bg is light → use dark text; if bg is dark → use light text
  if luminance(r, g, b) > 128 then
    return { math.floor(r*0.2), math.floor(g*0.2), math.floor(b*0.2), 255 }   -- near-black tinted
  else
    return { math.min(255,math.floor(r+(255-r)*0.82)), math.min(255,math.floor(g+(255-g)*0.82)), math.min(255,math.floor(b+(255-b)*0.82)), 255 }  -- near-white tinted
  end
end

-- ── Colours (read from mossy palette or literal fallback) ─────────────────────
local function tc(key, fallback)
  if style.mossy and style.mossy[key] then return style.mossy[key] end
  return { common.color(fallback) }
end

-- ── View ──────────────────────────────────────────────────────────────────────
local TermView = View:extend()
local instance   = nil   -- single instance kept alive across toggles
TermView.instances = TermView.instances or {}
-- have we added to node tree yet?
local node_built = false
-- Sentinel used to detect end-of-command in persistent shell sessions.
-- Must be unique enough to never appear in normal command output.
local SENTINEL_BASE = "__LITEXL_DONE_"
local function make_sentinel(n) return SENTINEL_BASE .. tostring(n) .. "__" end

-- ── Cross-Platform Python Virtualenv & ML Plot Helpers ──────────────────────
local _VENV_CANDIDATES = {
  ".venv", "venv", "env", ".env", "myenv", ".virtualenv", "virtualenv"
}
local _PLOT_SESS_SEQ = 0

local function get_plot_hook_dir()
  return USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "python_plot_hook"
end

local function ensure_dir_recursive(dir_path)
  if not dir_path or dir_path == "" then return end
  if common.mkdirp then
    pcall(common.mkdirp, dir_path)
  else
    pcall(system.mkdir, dir_path)
  end
end

local function get_session_plots_dir()
  _PLOT_SESS_SEQ = _PLOT_SESS_SEQ + 1
  local d = USERDIR .. PATHSEP .. "tempfiles" .. PATHSEP .. "term_plots" .. PATHSEP .. "sess_" .. tostring(math.floor(system.get_time() * 1000)) .. "_" .. tostring(_PLOT_SESS_SEQ)
  ensure_dir_recursive(d)
  return d
end

local function get_shell_family(shell_opts)
  if not shell_opts then return PLATFORM == "Windows" and "powershell" or "bash" end
  if shell_opts.is_port_manager then return "port_manager" end
  local name = (shell_opts.name or ""):lower()
  local exe  = (shell_opts.cmd and shell_opts.cmd[1] or ""):lower()
  if exe:find("powershell", 1, true) or exe:find("pwsh", 1, true) or name:find("powershell", 1, true) then
    return "powershell"
  elseif exe:find("cmd.exe", 1, true) or name:find("command prompt", 1, true) then
    return "cmd"
  elseif name:find("git bash", 1, true) or (exe:find("git", 1, true) and exe:find("bash", 1, true)) then
    return "gitbash"
  elseif exe:find("wsl", 1, true) or name:find("wsl", 1, true) then
    return "wsl"
  elseif exe:find("zsh", 1, true) or name:find("zsh", 1, true) then
    return "zsh"
  elseif exe:find("bash", 1, true) or name:find("bash", 1, true) then
    return "bash"
  elseif exe:find("sh", 1, true) or name == "sh" then
    return "sh"
  end
  return (PLATFORM == "Windows") and "powershell" or "bash"
end

local function to_posix_path(p, for_wsl)
  if not p or p == "" then return "" end
  local drive, rest = p:match("^([%a]):[/\\](.*)$")
  if drive then
    local dl = drive:lower()
    local clean_rest = rest:gsub("\\", "/")
    if for_wsl then
      return "/mnt/" .. dl .. "/" .. clean_rest
    else
      return "/" .. dl .. "/" .. clean_rest
    end
  end
  return p:gsub("\\", "/")
end

local function probe_venv_dir(venv_dir, shell_family)
  if not venv_dir or venv_dir == "" then return nil end
  local dinfo = system.get_file_info(venv_dir)
  if not dinfo or dinfo.type ~= "dir" then return nil end

  local is_posix_shell = (shell_family == "bash" or shell_family == "zsh" or shell_family == "sh" or shell_family == "wsl")
  local sep = "/"

  -- Windows native scripts layout: Scripts/Activate.ps1, Scripts/activate.bat, Scripts/activate
  local win_ps1 = venv_dir .. PATHSEP .. "Scripts" .. PATHSEP .. "Activate.ps1"
  local win_bat = venv_dir .. PATHSEP .. "Scripts" .. PATHSEP .. "activate.bat"
  local win_sh  = venv_dir .. PATHSEP .. "Scripts" .. PATHSEP .. "activate"
  local win_py  = venv_dir .. PATHSEP .. "Scripts" .. PATHSEP .. "python.exe"

  -- Unix / macOS / WSL layout: bin/activate, bin/python(3)
  local unix_act = venv_dir .. PATHSEP .. "bin" .. PATHSEP .. "activate"
  local unix_py  = venv_dir .. PATHSEP .. "bin" .. PATHSEP .. "python"
  local unix_py3 = venv_dir .. PATHSEP .. "bin" .. PATHSEP .. "python3"
  local has_cfg  = system.get_file_info(venv_dir .. PATHSEP .. "pyvenv.cfg") ~= nil

  if shell_family == "wsl" or (PLATFORM ~= "Windows" and is_posix_shell) then
    if system.get_file_info(unix_act) and (has_cfg or system.get_file_info(unix_py) or system.get_file_info(unix_py3)) then
      return {
        name = venv_dir:match("([^/\\]+)$") or "venv",
        path = venv_dir,
        activate = unix_act,
        kind = "posix",
      }
    end
    return nil
  end

  if PLATFORM == "Windows" then
    if shell_family == "powershell" and system.get_file_info(win_ps1) and (has_cfg or system.get_file_info(win_py)) then
      return { name = venv_dir:match("([^/\\]+)$") or "venv", path = venv_dir, activate = win_ps1, kind = "ps1" }
    elseif shell_family == "cmd" and system.get_file_info(win_bat) and (has_cfg or system.get_file_info(win_py)) then
      return { name = venv_dir:match("([^/\\]+)$") or "venv", path = venv_dir, activate = win_bat, kind = "bat" }
    elseif shell_family == "gitbash" and system.get_file_info(win_sh) and (has_cfg or system.get_file_info(win_py)) then
      return { name = venv_dir:match("([^/\\]+)$") or "venv", path = venv_dir, activate = win_sh, kind = "posix" }
    elseif system.get_file_info(win_ps1) and system.get_file_info(win_py) then
      return { name = venv_dir:match("([^/\\]+)$") or "venv", path = venv_dir, activate = win_ps1, kind = "ps1" }
    elseif system.get_file_info(win_bat) and system.get_file_info(win_py) then
      return { name = venv_dir:match("([^/\\]+)$") or "venv", path = venv_dir, activate = win_bat, kind = "bat" }
    end
  elseif system.get_file_info(unix_act) and (has_cfg or system.get_file_info(unix_py) or system.get_file_info(unix_py3)) then
    return { name = venv_dir:match("([^/\\]+)$") or "venv", path = venv_dir, activate = unix_act, kind = "posix" }
  end
  return nil
end

local function detect_python_venv(base_dir, shell_family)
  -- 0. Honor VS Code / project python.defaultInterpreterPath if configured
  if core.vscode_python_interpreter and core.vscode_python_interpreter ~= "" then
    local interp = core.vscode_python_interpreter:gsub("/", PATHSEP):gsub("[/\\]+$", "")
    local venv_cand = interp:match("^(.+)[/\\][Ss]cripts[/\\]python[^/\\]*$")
                   or interp:match("^(.+)[/\\]bin[/\\]python[^/\\]*$")
    if venv_cand then
      local res = probe_venv_dir(venv_cand, shell_family)
      if res then return res end
    end
  end

  local dir = (base_dir and base_dir ~= "") and base_dir or core.project_dir
  if not dir or dir == "" then return nil end
  dir = dir:gsub("[/\\]+$", "")

  -- 1. Check standard priority names first
  local seen = {}
  for _, name in ipairs(_VENV_CANDIDATES) do
    seen[name] = true
    local res = probe_venv_dir(dir .. PATHSEP .. name, shell_family)
    if res then return res end
  end

  -- 2. Scan direct subdirectories containing pyvenv.cfg (catches custom venv names)
  local entries = system.list_dir(dir)
  if entries then
    table.sort(entries)
    for _, entry in ipairs(entries) do
      if not seen[entry] and entry ~= ".git" and entry ~= "node_modules" and entry ~= "__pycache__" then
        local sub = dir .. PATHSEP .. entry
        if system.get_file_info(sub .. PATHSEP .. "pyvenv.cfg") then
          local res = probe_venv_dir(sub, shell_family)
          if res then return res end
        end
      end
    end
  end
  return nil
end

local function build_shell_init_cmd(shell_family, venv_info, hook_dir, plots_dir, with_clear, extra_env)
  local ws_env = extra_env or core.vscode_terminal_env
  if shell_family == "powershell" then
    local parts = {}
    table.insert(parts, "$PSDefaultParameterValues['Out-File:Encoding']='utf8'")
    table.insert(parts, "[Console]::OutputEncoding=[System.Text.Encoding]::UTF8")
    table.insert(parts, "$OutputEncoding=[System.Text.Encoding]::UTF8")
    local p_dir = (plots_dir or ""):gsub("'", "''")
    local h_dir = (hook_dir or ""):gsub("'", "''")
    if p_dir ~= "" then
      table.insert(parts, "$env:LITE_TERM_PLOTS_DIR='" .. p_dir .. "'")
      table.insert(parts, "$env:MPLBACKEND='Agg'")
    end
    if h_dir ~= "" then
      table.insert(parts, "$env:PYTHONPATH=('" .. h_dir .. "'+$(if($env:PYTHONPATH){';'+$env:PYTHONPATH}else{''}))")
    end
    if type(ws_env) == "table" then
      for k, v in pairs(ws_env) do
        if type(k) == "string" and k:match("^[%a_][%w_]*$") and v ~= nil then
          table.insert(parts, "$env:" .. k .. "='" .. tostring(v):gsub("'", "''") .. "'")
        end
      end
    end
    if venv_info and venv_info.activate then
      local act = venv_info.activate:gsub("'", "''")
      table.insert(parts, "Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force -ErrorAction SilentlyContinue")
      table.insert(parts, "& '" .. act .. "'")
    end
    -- Emit OSC 133;D;$code on each prompt return so long command completion triggers editor notifications
    table.insert(parts, "function global:__lxl_wrap_prompt { if ($global:__lxl_ps_wrapped_fn -eq $function:prompt) { return }; $global:__lxl_op=$function:prompt; function global:prompt { $ok=$?; $ec=$LASTEXITCODE; $c=if(-not $ok){if($ec -and $ec -ne 0){$ec}else{1}}else{0}; [Console]::Write([char]27+']133;D;'+$c+[char]7); if($global:__lxl_op){& $global:__lxl_op}else{'PS> '} }; $global:__lxl_ps_wrapped_fn=$function:prompt }; __lxl_wrap_prompt")
    if with_clear then
      table.insert(parts, "Clear-Host")
    end
    return table.concat(parts, "; ")
  elseif shell_family == "cmd" then
    local parts = {}
    if plots_dir and plots_dir ~= "" then
      table.insert(parts, 'set "LITE_TERM_PLOTS_DIR=' .. plots_dir:gsub("/", "\\") .. '"')
      table.insert(parts, 'set "MPLBACKEND=Agg"')
    end
    if hook_dir and hook_dir ~= "" then
      local h = hook_dir:gsub("/", "\\")
      table.insert(parts, '(if defined PYTHONPATH (set "PYTHONPATH=' .. h .. ';%PYTHONPATH%") else (set "PYTHONPATH=' .. h .. '"))')
    end
    if type(ws_env) == "table" then
      for k, v in pairs(ws_env) do
        if type(k) == "string" and k:match("^[%a_][%w_]*$") and v ~= nil then
          table.insert(parts, 'set "' .. k .. '=' .. tostring(v):gsub('"', '') .. '"')
        end
      end
    end
    if venv_info and venv_info.activate then
      table.insert(parts, 'call "' .. venv_info.activate:gsub("/", "\\") .. '"')
    end
    if with_clear then
      table.insert(parts, "cls")
    end
    return table.concat(parts, " & ")
  else
    local is_wsl = (shell_family == "wsl")
    local src_kw = (shell_family == "sh") and "." or "source"
    local parts = {}
    if plots_dir and plots_dir ~= "" then
      local p = to_posix_path(plots_dir, is_wsl):gsub("'", "'\\''")
      table.insert(parts, "export LITE_TERM_PLOTS_DIR='" .. p .. "' MPLBACKEND='Agg'")
    end
    if hook_dir and hook_dir ~= "" then
      local h = to_posix_path(hook_dir, is_wsl):gsub("'", "'\\''")
      table.insert(parts, "export PYTHONPATH='" .. h .. "'\"${PYTHONPATH:+:$PYTHONPATH}\"")
    end
    if type(ws_env) == "table" then
      for k, v in pairs(ws_env) do
        if type(k) == "string" and k:match("^[%a_][%w_]*$") and v ~= nil then
          table.insert(parts, "export " .. k .. "='" .. tostring(v):gsub("'", "'\\''") .. "'")
        end
      end
    end
    if venv_info and venv_info.activate then
      local a = to_posix_path(venv_info.activate, is_wsl):gsub("'", "'\\''")
      table.insert(parts, src_kw .. " '" .. a .. "'")
    end
    if shell_family ~= "sh" then
      table.insert(parts, [[__lxl_done() { local r=$?; printf '\033]133;D;%d\007' "$r"; }; PROMPT_COMMAND="__lxl_done${PROMPT_COMMAND:+;$PROMPT_COMMAND}"]])
    end
    if with_clear then
      table.insert(parts, "clear")
    end
    return table.concat(parts, " && ")
  end
end

local function build_venv_activate_cmd(shell_family, venv_info)
  if not venv_info or not venv_info.activate then return nil end
  if shell_family == "powershell" then
    local act = venv_info.activate:gsub("'", "''")
    return "Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force -ErrorAction SilentlyContinue; & '" .. act .. "'; if (Get-Command __lxl_wrap_prompt -ErrorAction SilentlyContinue) { __lxl_wrap_prompt }"
  elseif shell_family == "cmd" then
    return 'call "' .. venv_info.activate:gsub("/", "\\") .. '"'
  else
    local is_wsl = (shell_family == "wsl")
    local src_kw = (shell_family == "sh") and "." or "source"
    local a = to_posix_path(venv_info.activate, is_wsl):gsub("'", "'\\''")
    return src_kw .. " '" .. a .. "'"
  end
end

local function is_venv_create_cmd(cmd_str)
  if not cmd_str or cmd_str == "" then return false end
  local lc = cmd_str:lower()
  return (lc:find("venv", 1, true) ~= nil and (lc:find("-m%s+venv") ~= nil or lc:find("uv%s+venv") ~= nil or lc:find("virtualenv") ~= nil))
end

local function parse_plot_meta(meta_path)
  local f = io.open(meta_path, "r")
  if not f then return nil end
  local raw = f:read("*a")
  f:close()
  if not raw or raw == "" then return nil end
  local title = raw:match('"title"%s*:%s*"([^"]*)"')
  local png   = raw:match('"png"%s*:%s*"([^"]*)"')
  local rects = raw:match('"rects"%s*:%s*"([^"]*)"')
  if png then png = png:gsub("\\\\", "\\") end
  if rects then rects = rects:gsub("\\\\", "\\") end
  return { title = title or "Plot", png = png, rects = rects }
end

local function resolve_python_for_fallback()
  if PLATFORM == "Windows" then
    for _, p in ipairs({
      "C:\\Python314\\python.exe",
      "C:\\Python313\\python.exe",
      "C:\\Python312\\python.exe",
      "C:\\Python311\\python.exe",
      "C:\\Python310\\python.exe",
    }) do
      if system.get_file_info(p) then return p end
    end
    return "python"
  end
  return "python3"
end

function TermView:new()
  TermView.super.new(self)
  self.visible      = false  -- start hidden; first terminal:toggle flips it to true
  self.target_size  = config.terminal.target_height * SCALE
  self.size.y       = 0      -- start collapsed; animate on first show
  self.scrollable = true
  self.sessions = {}
  self.active_idx = 1
  self.split_indices = { 1 }
  self.show_sidebar = true
  self.hovering_url = false
  self.is_fullscreen = false
  self.dragging_selection = false
  self.hovered_btn_name = nil
  self.plots = {}
  self.active_plot_idx = 0
  self.show_plot_drawer = false
  self.auto_open_plots = true
  self.plot_zoom = 1.0
  self.plot_btns = {}
  self.venv_btn_rect = nil
  self._seen_plot_stems = {}
  self._last_plot_scan = 0
  self._pending_first_shell = shells[1]
  table.insert(TermView.instances, self)
  if TermView._ensure_bg_poller then
    TermView._ensure_bg_poller()
  end
end

function TermView:state()
  return self.sessions[self.active_idx]
end

local function is_ignored_notif_cmd(cmd, exit_code)
  if not cmd then return true end
  local trimmed = cmd:match("^%s*(.-)%s*$"):lower()
  if trimmed == "" then return true end
  local first = trimmed:match("^(%S+)")
  if first == "clear" or first == "cls" or first == "clear-host" or first == "exit" then
    return true
  end
  local is_fail = (exit_code ~= nil and exit_code ~= 0)
  if not is_fail and (first == "pwd" or first == "ls" or first == "dir") then
    return true
  end
  return false
end

local function read_term_row_trimmed(s, row_idx)
  if not s or not s.term or not s.term.grid or not row_idx or row_idx < 1 then return "" end
  local row = s.term.grid[row_idx]
  if not row then return "" end
  local chars = {}
  for x = 1, s.term.cols do
    local c = row[x]
    if c and c.char then chars[#chars + 1] = c.char end
  end
  return table.concat(chars):match("^%s*(.-)%s*$") or ""
end

local function read_term_abs_line_trimmed(s, abs_idx)
  if not s or not s.term or not abs_idx or abs_idx < 1 then return "" end
  local sb_len = s.term.scrollback and #s.term.scrollback or 0
  if abs_idx <= sb_len then
    local row = s.term.scrollback[abs_idx]
    if not row then return "" end
    local chars = {}
    for x = 1, math.min(#row, s.term.cols or #row) do
      local c = row[x]
      if c and c.char then chars[#chars + 1] = c.char end
    end
    return table.concat(chars):match("^%s*(.-)%s*$") or ""
  end
  return read_term_row_trimmed(s, abs_idx - sb_len)
end

local function scan_term_output_for_error(s)
  if not s or not s.term then return false, nil end
  local sb_len = s.term.scrollback and #s.term.scrollback or 0
  local total_abs = sb_len + (s.term.cursor_y or 1)
  local start_abs = math.max(1, (s._cmd_start_abs_line or math.max(1, total_abs - 30)) + 1)
  if start_abs > total_abs then start_abs = math.max(1, total_abs - 12) end
  local first_err = nil
  for idx = start_abs, math.min(total_abs, start_abs + 120) do
    local line = read_term_abs_line_trimmed(s, idx)
    if line ~= "" then
      local low = line:lower()
      if low:find("is not recognized as", 1, true)
         or low:find("commandnotfoundexception", 1, true)
         or low:find("objectnotfound", 1, true)
         or low:find("traceback (most recent call last)", 1, true)
         or low:find("cannot find the path", 1, true)
         or low:find("cannot find the file", 1, true)
         or low:find("no such file or directory", 1, true)
         or low:find("access is denied", 1, true)
         or low:find("permission denied", 1, true)
         or low:find("npm err!", 1, true)
         or low:find("fullyqualifiederrorid", 1, true)
         or low:find("parsererror", 1, true)
         or low:match("^syntaxerror:")
         or low:match("^fatal:")
         or low:match("^error:")
         or low:match("exited with code%s+[1-9]")
         or low:match("exit code%s+[1-9]")
         or low:match("%f[%a]failed%f[%A]") then
        first_err = line
        return true, first_err
      end
    end
  end
  return false, nil
end

local function trim_term_prompt_line(s)
  if not s or not s.term or not s.term.grid or not s.term.cursor_y then return "" end
  local cur = read_term_row_trimmed(s, s.term.cursor_y)
  if cur ~= "" then return cur end
  local prev = read_term_row_trimmed(s, s.term.cursor_y - 1)
  if prev ~= "" then return prev end
  return read_term_row_trimmed(s, s.term.cursor_y - 2)
end

local function looks_like_shell_prompt(line_txt)
  if not line_txt or line_txt == "" then return false end
  if line_txt:match("<[^>]*>$") then return false end
  if line_txt:match("^PS%s+.+>$") then return true end
  if line_txt:match("^%([^%)]+%)%s+PS%s+.+>$") then return true end
  if line_txt:match("^%[[^%]]+%]%s+PS%s+.+>$") then return true end
  if line_txt:match("^[A-Za-z]:\\.*>$") then return true end
  if line_txt:match("^%([^%)]+%)%s+[A-Za-z]:\\.*>$") then return true end
  if line_txt:match("^[%w%._@:%-%~/%\\()%[%]]+[%$#>%%]$") then return true end
  return false
end

function TermView:_begin_tracked_cmd(s, cmd_str)
  if not s or not cmd_str then return end
  local trimmed = cmd_str:match("^%s*(.-)%s*$") or ""
  if trimmed == "" then return end
  local first = trimmed:lower():match("^(%S+)")
  if first ~= "ls" and first ~= "dir" and first ~= "pwd" and is_ignored_notif_cmd(trimmed, nil) then
    return
  end
  s.active_cmd = trimmed
  s.cmd_started_at = system.get_time()
  s.last_output_time = s.cmd_started_at
  local sb_len = (s.term and s.term.scrollback and #s.term.scrollback) or 0
  local cy = (s.term and s.term.cursor_y) or 1
  s._cmd_start_abs_line = sb_len + cy
end

function TermView:_notify_cmd_done(sess, exit_code, err_hint)
  if not sess or not sess.active_cmd or not sess.cmd_started_at then return end
  local cmd = sess.active_cmd
  local started = sess.cmd_started_at
  sess.active_cmd = nil
  sess.cmd_started_at = nil
  if is_ignored_notif_cmd(cmd, exit_code) then return end
  local elapsed = system.get_time() - started
  if not core.notify_task_complete then return end

  local ok = (exit_code == nil or exit_code == 0)
  local short_cmd = (#cmd > 64) and (cmd:sub(1, 61) .. "...") or cmd
  local msg = short_cmd
  if not ok then
    local _, detected_err = scan_term_output_for_error(sess)
    local hint = err_hint or detected_err
    if hint and hint ~= "" then
      if #hint > 90 then hint = hint:sub(1, 87) .. "..." end
      msg = short_cmd .. " — " .. hint
    end
  end
  local term_ref = self
  core.notify_task_complete({
    title = ok and "Terminal Command Finished" or string.format("Command Failed (Code %s)", tostring(exit_code)),
    message = msg,
    kind = ok and "success" or "error",
    is_failure = not ok,
    force = not ok,
    source = (sess.shell and sess.shell.name) or "Terminal",
    category = "terminal",
    elapsed = elapsed,
    action = {
      label = "Focus Terminal",
      callback = function()
        local attached = core.root_view and core.root_view.root_node and core.root_view.root_node:get_node_for_view(term_ref)
        if not attached or not term_ref.visible then
          if term_ref == instance then
            command.perform("terminal:focus")
          else
            term_ref.visible = true
          end
        end
        core.set_active_view(term_ref)
      end,
    },
  })
end

function TermView:add_session(shell_opts)
  if core.active_codespace then
    shell_opts = { name = "Cloud Shell", cmd = {"gh", "cs", "ssh", "-c", core.active_codespace.name} }
  else
    if shell_opts and shell_opts ~= shells[1] then
      setmetatable(shell_opts, { __index = shells[1] })
    else
      shell_opts = shells[1]
    end
  end
  local sess_cwd = core.project_dir
  local shell_fam = get_shell_family(shell_opts)
  local detected_venv = (not shell_opts.is_port_manager) and detect_python_venv(sess_cwd, shell_fam) or nil
  local s = {
    lines = {},
    input = "",
    cursor = 1,
    scroll_y = 0,
    proc = nil,
    -- Persistent shell for codespace sessions (avoids per-command SSH handshake)
    persistent_proc = nil,
    codespace_cwd = nil,   -- tracks cwd inside the persistent shell
    sentinel_n = 0,        -- counter for unique sentinels
    waiting_sentinel = nil,-- sentinel we're waiting for
    history = {},
    history_idx = 1,
    selection = nil,
    scroll_to_bottom = true,
    shell = shell_opts,
    shell_family = shell_fam,
    cwd = sess_cwd,
    venv = detected_venv,
    venv_name = detected_venv and detected_venv.name or nil,
    venv_activated = false,
    env_initialized = false,
    plots_dir = (not shell_opts.is_port_manager) and get_session_plots_dir() or nil,
    start_time = system.get_time(),
  }
  table.insert(self.sessions, s)
  self.active_idx = #self.sessions
  if shell_opts.is_port_manager then
    self:refresh_ports(s)
  else
    local right_w = 0
    if self.show_sidebar ~= false then
      local max_w = 100 * SCALE
      local num_terms = 0
      for i, sess in ipairs(self.sessions) do 
        if not sess.shell.is_port_manager then 
          num_terms = num_terms + 1 
          local title_w = style.font:get_width("├─ " .. (sess.shell.name or ("Term " .. i))) + 30 * SCALE
          if title_w > max_w then max_w = title_w end
        end 
      end
      if num_terms > 1 then right_w = max_w end
    end
    local available_w = self.size.x - right_w
    local col_w = math.floor(available_w / math.max(1, #self.split_indices))
    local char_w = style.code_font:get_width("W")
    local init_cols = math.floor((col_w - 20 * SCALE) / char_w)
    init_cols = math.max(40, init_cols)
    
    local lh = style.code_font:get_height() + 2 * SCALE
    local out_h = self.size.y - 31 * SCALE
    local init_rows = math.floor((out_h - 10 * SCALE) / lh)
    init_rows = math.max(10, init_rows)
    
    s.term = require("plugins.toggle_terminal.vt100_parser").new(init_cols, init_rows)
    s.term.on_osc = function(payload)
      if type(payload) ~= "string" then return end
      local ec = payload:match("^133;D;?(%-?%d*)")
      if ec ~= nil then
        s.osc_seen = true
        if s.active_cmd then
          local code_num = tonumber(ec)
          local age = s.cmd_started_at and (system.get_time() - s.cmd_started_at) or 0
          -- Always report failures immediately regardless of duration; only skip 0-code bounce inside first 50ms
          if (code_num ~= nil and code_num ~= 0) or age >= 0.05 then
            self:_notify_cmd_done(s, code_num)
          end
        end
      end
    end
    local exe_path = USERDIR .. "/plugins/toggle_terminal/lite-pty/lite-pty.exe"
    if not system.get_file_info(exe_path) then
      exe_path = USERDIR .. "/plugins/toggle_terminal/lite-pty/lite-pty"
    end
    
    local shell_str = ""
    if shell_opts.cmd and #shell_opts.cmd > 0 then
      local parts = {}
      for i, v in ipairs(shell_opts.cmd) do
        if v:find(" ") then
          table.insert(parts, '"' .. v .. '"')
        else
          table.insert(parts, v)
        end
      end
      shell_str = table.concat(parts, " ")
    end
    
    local args = {exe_path, "-cols", tostring(init_cols), "-rows", tostring(init_rows)}
    if shell_str ~= "" then
      table.insert(args, "-shell")
      table.insert(args, shell_str)
    end
    s.proc = process.start(args)
    s.ctrl_port_found = false
  end
end

local ignore_procs = {
  ["svchost.exe"] = true,
  ["system"] = true,
  ["lsass.exe"] = true,
  ["wininit.exe"] = true,
  ["smss.exe"] = true,
  ["vmms.exe"] = true,
  ["vmms"] = true,
  ["agy.exe"] = true,
  ["agy"] = true,
  ["csrss.exe"] = true,
  ["services.exe"] = true,
  ["wlanext.exe"] = true,
  ["spoolsv.exe"] = true,
  ["explorer.exe"] = true,
  ["searchapp.exe"] = true,
  ["dashost.exe"] = true,
  ["taskhostw.exe"] = true,
  ["winlogon.exe"] = true,
  ["dwm.exe"] = true,
  ["fontdrvhost.exe"] = true,
  ["wmiprvse.exe"] = true,
  ["conhost.exe"] = true,
  ["searchindexer.exe"] = true,
  ["securityhealthservice.exe"] = true,
  ["lsaiso.exe"] = true,
  ["wudfhost.exe"] = true,
  ["system idle process"] = true,
  ["registry"] = true,
  ["secure system"] = true,
  ["ctfmon.exe"] = true,
  ["sihost.exe"] = true,
  ["rtkngui64.exe"] = true,
}

function TermView:refresh_ports(s)
  if s.fetching then return end
  s.fetching = true
  s.ports = {}
  s.port_buttons = {}
  s.selected_ports = {}
  s.checkbox_rects = {}
  s.filtered_ports = {}
  
  core.add_thread(function()
    local p_names = {}
    if PLATFORM == "Windows" then
      local p1 = process.start({"tasklist", "/FO", "CSV", "/NH"}, { stdout = process.REDIRECT_PIPE, stderr = process.REDIRECT_DISCARD })
      s.proc_p1 = p1
      if p1 then
        local out = ""
        local deadline = system.get_time() + 3
        while true do
          local chunk = p1:read_stdout(4096)
          if chunk and #chunk > 0 then
            out = out .. chunk
          elseif not p1:running() then
            break
          elseif system.get_time() > deadline then
            p1:kill()
            break
          else
            coroutine.yield(0.02)
          end
        end
        for line in (out .. "\n"):gmatch("[^\r\n]+") do
          local name, pid = line:match('^"([^"]+)","([^"]+)"')
          if pid and name then
            local pid_num = tonumber(pid)
            if pid_num then
              p_names[tostring(pid_num)] = name
            end
          end
        end
      end
      
      local p2 = process.start({"cmd.exe", "/c", "netstat -ano | findstr LISTENING"}, { stdout = process.REDIRECT_PIPE })
      s.proc_p2 = p2
      if p2 then
        local out_parts = {}
        local deadline = system.get_time() + 4
        while true do
          local chunk = p2:read_stdout(4096)
          if chunk and #chunk > 0 then
            out_parts[#out_parts + 1] = chunk
          elseif not p2:running() then
            break
          elseif system.get_time() > deadline then
            p2:kill()
            break
          else
            coroutine.yield(0.05)
          end
        end
        local out = table.concat(out_parts)
        for line in (out .. "\n"):gmatch("[^\n]+") do
          local proto, local_addr, foreign_addr, state, pid = line:match("%s*(%w+)%s+([%w%.%:%[%]]+)%s+([%w%.%:%[%]]+)%s+(%w+)%s+(%d+)")
          if proto and local_addr and pid and pid ~= "0" and pid ~= "4" then
            local ip, port = local_addr:match("^(.*):(%d+)$")
            if port and (ip == "0.0.0.0" or ip == "127.0.0.1" or ip == "[::]" or ip == "[::1]") then
               local pname = p_names[pid] or "Unknown"
               if not ignore_procs[pname:lower()] then
                 table.insert(s.ports, { proto = proto, port = port, pid = pid, name = pname })
               end
            end
          end
        end
      end
    else
      -- Linux / macOS implementation using ps and ss
      local p1 = process.start({"sh", "-c", "ps -e -o pid=,comm="}, { stdout = process.REDIRECT_PIPE })
      if p1 then
        local out = ""
        local deadline = system.get_time() + 4
        while true do
          local chunk = p1:read_stdout(4096)
          if chunk and #chunk > 0 then out = out .. chunk
          elseif not p1:running() then break
          elseif system.get_time() > deadline then break
          else coroutine.yield(0.05) end
        end
        for line in (out .. "\n"):gmatch("[^\n]+") do
          local pid, name = line:match("^%s*(%d+)%s+(.+)$")
          if pid and name then p_names[pid] = name end
        end
      end
      
      local p2 = process.start({"sh", "-c", "ss -lntp"}, { stdout = process.REDIRECT_PIPE })
      if p2 then
        local out = ""
        local deadline = system.get_time() + 4
        while true do
          local chunk = p2:read_stdout(4096)
          if chunk and #chunk > 0 then out = out .. chunk
          elseif not p2:running() then break
          elseif system.get_time() > deadline then break
          else coroutine.yield(0.05) end
        end
        for line in (out .. "\n"):gmatch("[^\n]+") do
          local state, recv, send, local_addr, peer_addr, users = line:match("^LISTEN%s+%S+%s+%S+%s+(%S+)%s+%S+%s+(.+)$")
          if local_addr then
            local ip, port = local_addr:match("^(.*):(%d+)$")
            if port and (ip == "0.0.0.0" or ip == "127.0.0.1" or ip == "[::]" or ip == "[::1]" or ip == "*") then
              local pid = users:match('pid=(%d+)')
              if pid then
                local pname = p_names[pid] or users:match('^users:%(%(%"([^%"]+)%"') or "Unknown"
                if not ignore_procs[pname:lower()] then
                  table.insert(s.ports, { proto = "TCP", port = port, pid = pid, name = pname })
                end
              end
            end
          end
        end
      end
    end
    
    table.sort(s.ports, function(a, b) return tonumber(a.port) < tonumber(b.port) end)
    
    s.fetching = false
    core.redraw = true
  end)
end

-- Called by the node system when the user drags the resize divider
function TermView:set_target_size(axis, value)
  if axis == "y" then
    if self.is_fullscreen then
      self.is_fullscreen = false
      self._was_fullscreen = false
    end
    if not self.visible and value > 10 * SCALE then self.visible = true end
    local max_h = core.root_view.root_node.size.y
    local node = core.root_view.root_node:get_node_for_view(self)
    if node then
      local parent = node:get_parent_node(core.root_view.root_node)
      if parent then max_h = parent.size.y - style.divider_size end
    end
    self.target_size = math.min(max_h, math.max(config.terminal.min_height * SCALE, value))
    -- Cancel any toggle tween so manual divider drags stay 1:1 with the cursor
    self._toggle_anim = nil
    self._anim_target = self.visible and self.target_size or 0
    if self.visible then
      self.size.y = self.target_size
    end
    return true
  end
end

function TermView:get_name() return "Terminal" end

function TermView:_push_chunk(kind, chunk, no_redraw)
  local s = self:state()
  if not s then return end

  local right_w = 0
  if self.show_sidebar ~= false then
    local max_w = 100 * SCALE
    local num_terms = 0
    for i, sess in ipairs(self.sessions) do 
      if not sess.shell.is_port_manager then 
        num_terms = num_terms + 1 
        local title_w = style.font:get_width("├─ " .. (sess.shell.name or ("Term " .. i))) + 30 * SCALE
        if title_w > max_w then max_w = title_w end
      end 
    end
    if num_terms > 1 then right_w = max_w end
  end
  if s.shell.is_port_manager then right_w = 0 end
  local num_terms = 0
  for _, sess in ipairs(self.sessions) do if not sess.shell.is_port_manager then num_terms = num_terms + 1 end end
  if num_terms <= 1 then right_w = 0 end
  
  local available_w = self.size.x - right_w
  local col_w = math.floor(available_w / math.max(1, #self.split_indices))
  local char_w = style.code_font:get_width("W")
  local max_cols = math.floor((col_w - 20 * SCALE) / char_w)
  max_cols = math.max(20, max_cols)

  if not s.lines then s.lines = {} end
  if #s.lines == 0 then
    table.insert(s.lines, {kind = kind, text = ""})
    s.vis_len = 0
  end

  local i = 1
  local len = #chunk
  local last_line = s.lines[#s.lines]
  
  while i <= len do
    local b = chunk:byte(i)
    if b == 27 then
      local j = i + 1
      if chunk:byte(j) == 91 then
        j = j + 1
        while j <= len do
          local cb = chunk:byte(j)
          if (cb >= 64 and cb <= 126) then break end
          j = j + 1
        end
      end
      last_line.text = last_line.text .. chunk:sub(i, j)
      i = j + 1
    elseif b == 10 then -- \n
      table.insert(s.lines, {kind = kind, text = ""})
      last_line = s.lines[#s.lines]
      s.vis_len = 0
      i = i + 1
    elseif b == 13 then -- \r
      if i < len and chunk:byte(i + 1) == 10 then
        -- Skip \r if it's part of a \r\n sequence to prevent erasing the line before \n
        i = i + 1
      else
        last_line.text = ""
        s.vis_len = 0
        i = i + 1
      end
    else
      local char_len = 1
      if b >= 0xC0 then
        if b >= 0xF0 then char_len = 4
        elseif b >= 0xE0 then char_len = 3
        else char_len = 2 end
      end
      last_line.text = last_line.text .. chunk:sub(i, math.min(len, i + char_len - 1))
      s.vis_len = (s.vis_len or 0) + 1
      i = i + char_len
      if s.vis_len >= max_cols then
        table.insert(s.lines, {kind = kind, text = ""})
        last_line = s.lines[#s.lines]
        s.vis_len = 0
      end
    end
  end

  local max_scroll = config.terminal.scrollback or 500
  if #s.lines > max_scroll + 50 then
    local overflow = #s.lines - max_scroll
    table.move(s.lines, overflow + 1, #s.lines, 1)
    for j = max_scroll + 1, #s.lines do s.lines[j] = nil end
  end

  if s.scroll_to_bottom then
    local lh = style.code_font:get_height() + 2 * SCALE
    local out_h = self.size.y - 31 * SCALE
    s.scroll_y = math.max(0, (#s.lines + 1) * lh - out_h + 10 * SCALE)
  end
  if not no_redraw then core.redraw = true end
end

function TermView:_push(kind, text)
  self:_push_chunk(kind, text, false)
end

function TermView:_flush_chunk_buffer(kind)
end

function TermView:_ensure_persistent_proc(s)
end

function TermView:run(cmd_str)
  if self._pending_first_shell and #self.sessions == 0 then
    local pshell = self._pending_first_shell
    self._pending_first_shell = nil
    self:add_session(pshell)
    self.split_indices = { 1 }
    self.active_idx = 1
  end
  local s = self:state()
  if not s then return end
  self:_push("cmd", cmd_str)
  self:_begin_tracked_cmd(s, cmd_str)
  if s.proc and s.proc:running() then
    pcall(function() s.proc:write(cmd_str .. "\n") end)
    return
  end
  if s.proc then pcall(function() s.proc:kill() end) end
  
  local shell = s.shell
  if shell.cmd then
    local cmd = {}
    for _, c in ipairs(shell.cmd) do table.insert(cmd, c) end
    table.insert(cmd, cmd_str)
    local opts = {}
    if s.cwd then opts.cwd = s.cwd end
    s.proc = process.start(cmd, opts)
    s.out_buf = ""
  end
end

function TermView:update()
  TermView.super.update(self)
  local dest = self.visible and self.target_size or 0
  if self.is_fullscreen and self.visible then
    local node = core.root_view.root_node:get_node_for_view(self)
    if node then
      local parent = node:get_parent_node(core.root_view.root_node)
      dest = parent and (parent.size.y - style.divider_size) or core.root_view.root_node.size.y
    else
      dest = core.root_view.root_node.size.y
    end
  end

  local now = system.get_time()
  local cur_fs = self.is_fullscreen and true or false
  local fs_changed = (self._was_fullscreen ~= nil) and (self._was_fullscreen ~= cur_fs)
  self._was_fullscreen = cur_fs

  if self._anim_target ~= dest then
    local dist = math.abs(dest - self.size.y)
    -- Snap window-resize adjustments while fullscreen stays active; tween toggles & fullscreen transitions
    if self.is_fullscreen and self.visible and not fs_changed and not self._toggle_anim and self._anim_target ~= nil then
      self.size.y = dest
      self._anim_target = dest
    elseif dist > 0.5 then
      local ref_h = math.max(1, self.target_size)
      local dur = math.max(0.09, math.min(0.16, 0.16 * (dist / ref_h)))
      self._toggle_anim = {
        from = self.size.y,
        dest = dest,
        -- Advance start_time by one frame so movement begins immediately on frame 1
        start_time = now - (1 / math.max(30, config.fps or 60)),
        duration = dur,
      }
      self._anim_target = dest
      core.redraw = true
    else
      self.size.y = dest
      self._toggle_anim = nil
      self._anim_target = dest
    end
  end

  if self._toggle_anim then
    local anim = self._toggle_anim
    local t = (now - anim.start_time) / math.max(0.001, anim.duration)
    if t >= 1 then
      self.size.y = anim.dest
      self._toggle_anim = nil
    else
      -- Wall-clock easeOutCubic eliminates framerate-dependent speed jumps and long tail crawl
      local inv = 1 - t
      local ease = 1 - (inv * inv * inv)
      self.size.y = anim.from + (anim.dest - anim.from) * ease
    end
    core.redraw = true
  elseif math.abs(self.size.y - dest) > 0.5 then
    self.size.y = dest
    core.redraw = true
  else
    self.size.y = dest
  end
  local is_animating = self._toggle_anim ~= nil

  -- Spawn initial shell only after the slide-open animation finishes so Frame 1-10 stay 60fps
  if not is_animating and self.visible and self._pending_first_shell and #self.sessions == 0 then
    local pshell = self._pending_first_shell
    self._pending_first_shell = nil
    self:add_session(pshell)
    self.split_indices = { 1 }
    self.active_idx = 1
    core.redraw = true
  end
  
  if self.dragging_selection then
    local s = self:state()
    if s then
      local mx, my = core.root_view.mouse.x, core.root_view.mouse.y
      local hdr_h = 26 * SCALE
      local top = self.position.y + hdr_h
      local bottom = self.position.y + self.size.y
      local lh = style.code_font:get_height() + 2 * SCALE
      
      local scrolled = false
      if my < top then
        s.scroll_y = math.max(0, (s.scroll_y or 0) - lh)
        scrolled = true
      elseif my > bottom then
        local out_h = self.size.y - 31 * SCALE
        local max_scroll = math.max(0, (#s.lines + 1) * lh - out_h + 10 * SCALE)
        s.scroll_y = math.min(max_scroll, (s.scroll_y or 0) + lh)
        scrolled = true
      end
      
      if scrolled then
        s.scroll_to_bottom = false
        local l, c = self:resolve_position(mx, my)
        if not s.selection then s.selection = { l1 = l, c1 = c, l2 = l, c2 = c } end
        s.selection.l2 = l
        s.selection.c2 = c
        core.redraw = true
      end
    end
  end
  
  local max_cols, max_rows
  if self.visible and self.size.x > 0 then
    local right_w = 0
    if self.show_sidebar ~= false then
      local max_w = 100 * SCALE
      local num_terms = 0
      for i, sess in ipairs(self.sessions) do
        if not sess.shell.is_port_manager then
          num_terms = num_terms + 1
          local title_w = style.font:get_width("├─ " .. (sess.shell.name or ("Term " .. i))) + 30 * SCALE
          if title_w > max_w then max_w = title_w end
        end
      end
      if num_terms > 1 then right_w = max_w end
    end
    local available_w = self.size.x - right_w
    local col_w = math.floor(available_w / math.max(1, #self.split_indices))
    local char_w = style.code_font:get_width("W")
    max_cols = math.floor((col_w - 20 * SCALE) / char_w)
    max_cols = math.max(40, max_cols)

    local lh = style.code_font:get_height() + 2 * SCALE
    local out_h = self.target_size - 31 * SCALE
    max_rows = math.floor((out_h - 10 * SCALE) / lh)
    max_rows = math.max(10, max_rows)
  end

  self:_poll_background_sessions(max_cols, max_rows, is_animating)
end

local _term_bg_poller_started = false
function TermView._has_any_active_cmd()
  for _, tv in ipairs(TermView.instances or {}) do
    for _, s in ipairs(tv.sessions or {}) do
      if s.active_cmd or (s.proc and s.active_cmd ~= nil) then
        return true
      end
    end
  end
  return false
end

function TermView._ensure_bg_poller()
  if _term_bg_poller_started then return end
  _term_bg_poller_started = true

  core._notif_bg_monitors = core._notif_bg_monitors or {}
  if core.notifications and core.notifications.register_bg_monitor then
    core.notifications.register_bg_monitor(TermView._has_any_active_cmd)
  else
    table.insert(core._notif_bg_monitors, TermView._has_any_active_cmd)
  end

  core.add_thread(function()
    while true do
      local now = system.get_time()
      local has_proc = false
      local fast_poll = false
      for _, tv in ipairs(TermView.instances or {}) do
        for _, s in ipairs(tv.sessions or {}) do
          if s.proc then
            has_proc = true
            if s.active_cmd or (s.last_output_time and (now - s.last_output_time) < 2.0) then
              fast_poll = true
            end
          end
        end
        if #tv.sessions > 0 then
          pcall(tv._poll_background_sessions, tv, nil, nil, false)
        end
      end
      if fast_poll then
        coroutine.yield(0.05)
      elseif has_proc then
        coroutine.yield(0.20)
      else
        coroutine.yield(0.35)
      end
    end
  end)
end

-- Polls PTY output, OSC completion hooks, idle-prompt fallback, and process exit
-- regardless of whether TermView is visible, collapsed (size.y==0), or detached.
function TermView:_poll_background_sessions(max_cols, max_rows, is_animating)
  local cur_frame = core.frame_start
  if cur_frame ~= nil then
    if self._last_sess_poll_frame == cur_frame then return end
    self._last_sess_poll_frame = cur_frame
  end

  for _, s in ipairs(self.sessions) do
    if s.proc then
        if max_cols and s.term and (s.term.cols ~= max_cols or s.term.rows ~= max_rows) then
          if not s.target_cols or s.target_cols ~= max_cols or s.target_rows ~= max_rows then
            s.target_cols = max_cols
            s.target_rows = max_rows
            s.resize_timer = system.get_time() + 0.1
          end
        end

        -- Defer PTY resize + curl subprocess spawn until the slide animation finishes
        if s.term and s.resize_timer and not is_animating and system.get_time() > s.resize_timer then
          if s.needs_ctrl_resize or s.term.cols ~= s.target_cols or s.term.rows ~= s.target_rows then
            if s.term.cols ~= s.target_cols or s.term.rows ~= s.target_rows then
              s.term:resize(s.target_cols, s.target_rows)
            end
            if s.ctrl_port then
              process.start({"curl", "-s", "http://127.0.0.1:" .. s.ctrl_port .. "/resize?cols=" .. s.target_cols .. "&rows=" .. s.target_rows}, { stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD })
            end
            core.redraw = true
          end
          s.needs_ctrl_resize = nil
          s.resize_timer = nil
        end
      if not s.ctrl_port_found then s.out_buf = s.out_buf or "" end
      local budget_start = system.get_time()
      local processed_any = false
      local bytes_read = 0
      
      -- Drain stdout in bounded 16KB slices with 6ms / 256KB frame budget
      -- so heavy pip/npm/go/apt output stays smooth without UI hangs
      while true do
        local chunk = s.proc:read_stdout(16384)
        if not chunk or #chunk == 0 then break end
        processed_any = true
        bytes_read = bytes_read + #chunk
        if not s.ctrl_port_found then
          s.out_buf = (s.out_buf or "") .. chunk
          local cport, cport_end = s.out_buf:match("CTRL_PORT=(%d+)\n()")
          if cport then
            s.ctrl_port = tonumber(cport)
            s.ctrl_port_found = true
            local rest = s.out_buf:sub(cport_end)
            if #rest > 0 and s.term then
              s.term:feed(rest)
              if s.clearing then
                s.term.scrollback = {}
                s.scroll_y = 0
                s.scroll_to_bottom = true
                s.clearing_countdown = (s.clearing_countdown or 1) - 1
                if s.clearing_countdown <= 0 or (s.clearing_until and system.get_time() > s.clearing_until) then
                  s.clearing = false
                end
              elseif s.term.was_cleared then
                s.scroll_y = 0
                s.scroll_to_bottom = true
                s.term.was_cleared = false
              end
            end
            s.out_buf = nil
            -- Send initial resize once port is known (defer if currently sliding open)
            if s.term then
              if is_animating then
                s.target_cols = s.target_cols or s.term.cols
                s.target_rows = s.target_rows or s.term.rows
                s.needs_ctrl_resize = true
                s.resize_timer = system.get_time()
              else
                process.start({"curl", "-s", "http://127.0.0.1:" .. s.ctrl_port .. "/resize?cols=" .. s.term.cols .. "&rows=" .. s.term.rows}, { stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD })
              end
            end
            self:_schedule_session_init(s)
          elseif #s.out_buf > 1024 then
            s.ctrl_port_found = true
            if s.term then s.term:feed(s.out_buf) end
            s.out_buf = nil
            self:_schedule_session_init(s)
          end
        else
          if s.term then
            s.term:feed(chunk)
            if s.clearing then
              s.term.scrollback = {}
              s.scroll_y = 0
              s.scroll_to_bottom = true
              s.clearing_countdown = (s.clearing_countdown or 1) - 1
              if s.clearing_countdown <= 0 or (s.clearing_until and system.get_time() > s.clearing_until) then
                s.clearing = false
              end
            elseif s.term.was_cleared then
              s.scroll_y = 0
              s.scroll_to_bottom = true
              s.term.was_cleared = false
            end
          end
        end
        if bytes_read >= 262144 or (system.get_time() - budget_start) > 0.006 then break end
      end
      
      if processed_any then 
        s.last_output_time = system.get_time()
        core.redraw = true 
        if s.clearing then
          s.scroll_y = 0
        elseif s.scroll_to_bottom then
          self:scroll_to_end(s)
        end
      elseif s.active_cmd and s.cmd_started_at and s.last_output_time then
        local tnow = system.get_time()
        local min_d = (config.notifications and tonumber(config.notifications.min_duration_sec)) or 5
        if (tnow - s.last_output_time) >= 0.75 and looks_like_shell_prompt(trim_term_prompt_line(s)) then
          local has_err, err_hint = scan_term_output_for_error(s)
          if has_err then
            self:_notify_cmd_done(s, 1, err_hint)
          elseif (tnow - s.cmd_started_at) >= math.max(1.0, min_d) and (tnow - s.last_output_time) >= 1.1 then
            self:_notify_cmd_done(s, 0)
          end
        end
      end
      
      -- Handle unexpected exit / crash
        if not processed_any and not s.proc:running() then 
          if s.active_cmd then
            local prc = nil
            pcall(function() prc = s.proc:returncode() end)
            if (prc == nil or prc == 0) then
              local has_err, err_hint = scan_term_output_for_error(s)
              if has_err then
                self:_notify_cmd_done(s, 1, err_hint)
              else
                self:_notify_cmd_done(s, prc)
              end
            else
              self:_notify_cmd_done(s, prc)
            end
          end
          if s.start_time and system.get_time() - s.start_time < 0.5 then
            -- Died instantly. Avoid infinite loop by just cleaning up
            s.proc = nil
            return
          end
          
          local idx = 1
          for i, sess in ipairs(self.sessions) do
            if sess == s then idx = i; break end
          end
          
          -- Remove from splits
          for i, sess_idx in ipairs(self.split_indices) do
            if sess_idx == idx then table.remove(self.split_indices, i) break end
          end
          
          -- Remove the session
          table.remove(self.sessions, idx)
          
          -- Shift remaining split indices down
          for i, sess_idx in ipairs(self.split_indices) do
            if sess_idx > idx then self.split_indices[i] = sess_idx - 1 end
          end
          
          -- Auto-close terminal or switch focus if no splits remain
          if #self.split_indices == 0 then
            if #self.sessions > 0 then 
              self.split_indices = {1} 
              self.active_idx = 1
            else 
              if self.visible then command.perform("terminal:toggle") end
            end
          else 
            self.active_idx = self.split_indices[#self.split_indices] 
          end
          
          core.redraw = true
        end
    end
  end
  self:_scan_plots()
end

local function resolve_cd_target(cur_cwd, raw_arg)
  if not raw_arg or raw_arg == "" then return nil end
  local arg = raw_arg:match("^%s*(.-)%s*$")
  arg = arg:gsub('^/d%s+', ''):gsub('^"(.-)"$', '%1'):gsub("^'(.-)'$", '%1')
  if arg == "" or arg == "-" then return nil end
  if arg == "~" or arg:sub(1, 2) == "~/" or arg:sub(1, 2) == "~\\" then
    local home = os.getenv("USERPROFILE") or os.getenv("HOME")
    if not home then return nil end
    local rest = arg:sub(2):gsub("^[/\\]+", "")
    arg = (rest == "") and home or (home .. PATHSEP .. rest)
  end
  local base = (cur_cwd and cur_cwd ~= "") and cur_cwd or core.project_dir
  local cand
  if arg:match("^[%a]:[/\\]") or arg:sub(1, 1) == "/" or arg:sub(1, 1) == "\\" then
    cand = arg
  else
    cand = (base and base ~= "") and (base .. PATHSEP .. arg) or arg
  end
  local norm = system.absolute_path(cand) or cand
  local info = system.get_file_info(norm)
  if info and info.type == "dir" then
    return norm
  end
  return nil
end

function TermView:_activate_venv_now(s, venv_info)
  if not s or not s.proc or not s.proc:running() or not venv_info then return false end
  local cmd = build_venv_activate_cmd(s.shell_family, venv_info)
  if not cmd or cmd == "" then return false end
  s.venv = venv_info
  s.venv_name = venv_info.name
  s.venv_activated = true
  pcall(function() s.proc:write(cmd .. "\r") end)
  core.log("Terminal activated Python venv: %s", venv_info.name or "venv")
  core.redraw = true
  return true
end

function TermView:_schedule_session_init(s)
  if not s or s.env_initialized or (s.shell and s.shell.is_port_manager) then return end
  s.env_initialized = true
  core.add_thread(function()
    coroutine.yield(0.30)
    if not s.proc or not s.proc:running() then return end
    if not s.venv then
      s.venv = detect_python_venv(s.cwd or core.project_dir, s.shell_family)
      s.venv_name = s.venv and s.venv.name or nil
    end
    local init_cmd = build_shell_init_cmd(s.shell_family, s.venv, get_plot_hook_dir(), s.plots_dir, true)
    if init_cmd and init_cmd ~= "" then
      s.clearing = true
      s.clearing_countdown = 12
      s.clearing_until = system.get_time() + 1.2
      if s.venv then s.venv_activated = true end
      pcall(function() s.proc:write(init_cmd .. "\r") end)
      core.redraw = true
    end
  end)
end

function TermView:_sync_viewer_size_hint(avail_w, avail_h)
  local tw = math.floor(common.clamp(avail_w or 760, 320, 1400))
  local th = math.floor(common.clamp(avail_h or 480, 200, 900))
  local prev = self._last_viewer_hint
  if prev and math.abs(prev.w - tw) < 24 and math.abs(prev.h - th) < 24 then
    return
  end
  self._last_viewer_hint = { w = tw, h = th }
  local payload = tostring(tw) .. "," .. tostring(th)
  for _, s in ipairs(self.sessions) do
    if s.plots_dir then
      local f = io.open(s.plots_dir .. PATHSEP .. ".viewer_size", "w")
      if f then f:write(payload); f:close() end
    end
  end
end

function TermView:_ensure_plot_resolution(plot, canvas_w, canvas_h)
  if not plot or not plot.png_path or not plot.rects_path or not plot._rects_loaded then return end
  if plot._re_res_proc then return end
  local zoom = self.plot_zoom or 1.0
  local pad = 8 * SCALE
  local avail_w = math.max(120, canvas_w - pad * 2)
  local avail_h = math.max(90, canvas_h - pad * 2)
  local src_w = plot.src_w or plot.w or 760
  local src_h = plot.src_h or plot.h or 480
  local aspect = math.max(0.1, src_w / math.max(1, src_h))

  local box_w = math.floor(common.clamp(avail_w * zoom, 320, 1500))
  local box_h = math.floor(common.clamp(avail_h * zoom, 200, 950))
  box_w = math.min(box_w, src_w)
  box_h = math.min(box_h, src_h)

  local fit_w, fit_h
  if (box_w / math.max(1, box_h)) <= aspect then
    fit_w = box_w
    fit_h = math.max(1, math.floor(box_w / aspect + 0.5))
  else
    fit_h = box_h
    fit_w = math.max(1, math.floor(box_h * aspect + 0.5))
  end

  local cur_w = math.max(1, plot.w or 1)
  local ratio = fit_w / cur_w
  if math.abs(fit_w - cur_w) >= 48 and (ratio >= 1.18 or ratio <= 0.68) then
    if not plot._last_req_w or math.abs(plot._last_req_w - fit_w) >= 32 then
      plot._pending_res = { w = box_w, h = box_h, fit_w = fit_w, due = system.get_time() + 0.18 }
    end
  else
    plot._pending_res = nil
  end
end

function TermView:_load_plot_rects_entry(plot, force_reload)
  if not plot or not plot.rects_path then return end
  if plot._rects_loaded and not force_reload then return end
  local info = system.get_file_info(plot.rects_path)
  if not info or not info.size or info.size <= 0 then
    if not plot._fallback_started and plot.png_path and system.get_file_info(plot.png_path) then
      plot._fallback_started = true
      local img_script = USERDIR .. PATHSEP .. "plugins" .. PATHSEP .. "img_to_rects.py"
      if system.get_file_info(img_script) then
        local py = resolve_python_for_fallback()
        local hint = self._last_viewer_hint
        local mw = tostring(hint and hint.w or 760)
        local mh = tostring(hint and hint.h or 480)
        pcall(process.start, { py, img_script, plot.png_path, plot.rects_path, mw, mh }, {
          stdin = process.REDIRECT_DISCARD,
          stdout = process.REDIRECT_DISCARD,
          stderr = process.REDIRECT_DISCARD,
        })
      end
    end
    return
  end
  local f = io.open(plot.rects_path, "r")
  if not f then return end
  local raw = f:read("*a")
  f:close()
  if not raw or raw == "" then return end
  local ok, data
  if raw:match("^%s*return%s") then
    local chunk = load(raw, "plot_rects", "t", {})
    if chunk then ok, data = pcall(chunk) end
  else
    local chunk = load("return " .. raw, "plot_rects", "t", {})
    if chunk then ok, data = pcall(chunk) end
  end
  if not ok or type(data) ~= "table" or type(data.rects) ~= "table" then return end
  local spans = {}
  for _, r in ipairs(data.rects) do
    local rx, ry, rw, cr, cg, cb = r[1], r[2], r[3], r[4], r[5], r[6]
    if rx and ry and rw and cr and cg and cb and not (cr >= 253 and cg >= 253 and cb >= 253) then
      spans[#spans + 1] = { x = rx, y = ry, w = rw, col = { cr, cg, cb, 255 } }
    end
  end
  plot.w = tonumber(data.w) or plot.w or 760
  plot.h = tonumber(data.h) or plot.h or 480
  if data.src_w then plot.src_w = tonumber(data.src_w) end
  if data.src_h then plot.src_h = tonumber(data.src_h) end
  plot.rects = spans
  plot._rects_loaded = true
  core.redraw = true
end

function TermView:_scan_plots()
  local has_pending = false
  for _, p in ipairs(self.plots) do
    if not p._rects_loaded or p._re_res_proc or p._pending_res then
      has_pending = true
      break
    end
  end
  local now = system.get_time()
  local min_interval = has_pending and 0.10 or 0.35
  if now - (self._last_plot_scan or 0) < min_interval then return end
  self._last_plot_scan = now

  local added = false
  for _, s in ipairs(self.sessions) do
    if s.plots_dir then
      local files = system.list_dir(s.plots_dir)
      if files then
        table.sort(files)
        for _, fname in ipairs(files) do
          local stem = fname:match("^(.+)%.meta%.json$")
          if stem and not self._seen_plot_stems[stem] then
            local meta_path = s.plots_dir .. PATHSEP .. fname
            local meta = parse_plot_meta(meta_path)
            if meta then
              self._seen_plot_stems[stem] = true
              local entry = {
                stem = stem,
                title = meta.title or "Figure",
                png_path = meta.png,
                rects_path = meta.rects,
                rects = nil,
                w = 760,
                h = 480,
                _rects_loaded = false,
              }
              self:_load_plot_rects_entry(entry, false)
              table.insert(self.plots, entry)
              self.active_plot_idx = #self.plots
              added = true
            end
          end
        end
      end
    end
  end

  for _, p in ipairs(self.plots) do
    if not p._rects_loaded then
      self:_load_plot_rects_entry(p, false)
    elseif p._re_res_proc then
      local still_running = false
      local ok_r, res_r = pcall(function() return p._re_res_proc:running() end)
      if ok_r and res_r then still_running = true end
      if not still_running then
        p._re_res_proc = nil
        self:_load_plot_rects_entry(p, true)
      end
    elseif p._pending_res and now >= p._pending_res.due then
      local req = p._pending_res
      p._pending_res = nil
      local img_script = USERDIR .. PATHSEP .. "plugins" .. PATHSEP .. "img_to_rects.py"
      if system.get_file_info(img_script) and p.png_path and system.get_file_info(p.png_path) then
        local py = resolve_python_for_fallback()
        local ok_s, proc = pcall(process.start, {
          py, img_script, p.png_path, p.rects_path, tostring(req.w), tostring(req.h)
        }, {
          stdin = process.REDIRECT_DISCARD,
          stdout = process.REDIRECT_DISCARD,
          stderr = process.REDIRECT_DISCARD,
        })
        if ok_s and proc then
          p._last_req_w = req.fit_w
          p._re_res_proc = proc
          core.redraw = true
        end
      end
    end
  end

  if added then
    if self.auto_open_plots then
      self.show_plot_drawer = true
    end
    if not self.visible then
      self.visible = true
    end
    core.redraw = true
  end
end

function TermView:_clear_plots()
  for _, p in ipairs(self.plots) do
    if p.png_path then pcall(os.remove, p.png_path) end
    if p.rects_path then pcall(os.remove, p.rects_path) end
    if p.stem then
      for _, s in ipairs(self.sessions) do
        if s.plots_dir then
          pcall(os.remove, s.plots_dir .. PATHSEP .. p.stem .. ".meta.json")
        end
      end
    end
  end
  self.plots = {}
  self.active_plot_idx = 0
  self._seen_plot_stems = {}
  self.show_plot_drawer = false
  core.redraw = true
end

function TermView:_draw_plots_panel(px, py, pw, ph, is_drawer)
  self.plot_btns = {}
  self.plot_canvas_rect = nil

  local panel_bg = (style.mossy and style.mossy.sidebar_bg) or style.background2 or style.background
  local border = (style.mossy and style.mossy.border) or style.divider or { common.color("#444444") }
  local accent = style.accent or { common.color("#A9DC76") }
  local fg = style.text or { common.color("#ffffff") }
  local dim = style.dim or { common.color("#888888") }

  renderer.draw_rect(px, py, pw, ph, panel_bg)
  if is_drawer then
    renderer.draw_rect(px, py, 1 * SCALE, ph, border)
  end

  local tb_h = 26 * SCALE
  renderer.draw_rect(px, py + tb_h - 1 * SCALE, pw, 1 * SCALE, border)

  local total = #self.plots
  local idx = common.clamp(self.active_plot_idx or 0, 0, total)
  if idx == 0 and total > 0 then idx = total; self.active_plot_idx = idx end
  local plot = (idx > 0) and self.plots[idx] or nil

  -- Right toolbar buttons
  local defs = {}
  if is_drawer then table.insert(defs, { name = "close", label = "×" }) end
  table.insert(defs, { name = "clear", label = "Clear" })
  table.insert(defs, { name = "open_ext", label = "PNG" })
  table.insert(defs, { name = "fit", label = "Fit" })
  table.insert(defs, { name = "zoom_in", label = "+" })
  table.insert(defs, { name = "zoom_out", label = "-" })
  table.insert(defs, { name = "next", label = ">" })
  table.insert(defs, { name = "prev", label = "<" })

  local bx = px + pw - 6 * SCALE
  local pad_x = 7 * SCALE
  for _, d in ipairs(defs) do
    local lw = style.font:get_width(d.label)
    local bw = math.max(20 * SCALE, lw + pad_x * 2)
    bx = bx - bw
    local bh = 20 * SCALE
    local by = py + math.floor((tb_h - bh) / 2)
    local bname = "plot_" .. d.name
    local is_hov = (self.hovered_btn == bname)
    local btn_bg = is_hov and (style.background3 or style.line_highlight) or (style.background or panel_bg)
    renderer.draw_rect(bx, by, bw, bh, btn_bg)
    renderer.draw_rect(bx, by, bw, 1 * SCALE, border)
    renderer.draw_rect(bx, by + bh - 1 * SCALE, bw, 1 * SCALE, border)
    local tc = is_hov and accent or fg
    renderer.draw_text(style.font, d.label, bx + math.floor((bw - lw) / 2), by + math.floor((bh - style.font:get_height()) / 2), tc)
    table.insert(self.plot_btns, { name = d.name, hname = bname, x = bx, y = by, w = bw, h = bh })
    bx = bx - 4 * SCALE
  end

  -- Title text left of buttons
  local title_w = math.max(0, bx - (px + 10 * SCALE))
  if title_w > 10 * SCALE then
    core.push_clip_rect(px + 8 * SCALE, py, title_w, tb_h)
    local hd_tag = (plot and plot._re_res_proc) and " · HD..." or ""
    local res_tag = plot and string.format("%dx%d", plot.w or 0, plot.h or 0) or ""
    local title_str = plot and string.format("Plot %d/%d: %s · %s (%.0f%%)%s", idx, total, plot.title or "Figure", res_tag, (self.plot_zoom or 1.0) * 100, hd_tag) or "Python ML Plots"
    renderer.draw_text(style.font, title_str, px + 8 * SCALE, py + math.floor((tb_h - style.font:get_height()) / 2), plot and fg or dim)
    core.pop_clip_rect()
  end

  -- Plot canvas
  local cy = py + tb_h + 2 * SCALE
  local ch = ph - tb_h - 4 * SCALE
  local cx = px + 4 * SCALE
  local cw = pw - 8 * SCALE
  if ch <= 10 or cw <= 10 then return end
  self.plot_canvas_rect = { x = cx, y = cy, w = cw, h = ch }
  self:_sync_viewer_size_hint(cw - 16 * SCALE, ch - 16 * SCALE)

  core.push_clip_rect(cx, cy, cw, ch)
  if not plot then
    local msg = "No plots yet — run plt.show(), seaborn, or scikit-learn plot in terminal"
    local mw = style.font:get_width(msg)
    local mx = cx + math.max(6 * SCALE, math.floor((cw - mw) / 2))
    local my = cy + math.floor((ch - style.font:get_height()) / 2)
    renderer.draw_text(style.font, msg, mx, my, dim)
  elseif not plot.rects then
    local msg = "Rendering plot..."
    local mw = style.font:get_width(msg)
    renderer.draw_text(style.font, msg, cx + math.max(6 * SCALE, math.floor((cw - mw) / 2)), cy + math.floor((ch - style.font:get_height()) / 2), dim)
  else
    self:_ensure_plot_resolution(plot, cw, ch)
    local pad = 8 * SCALE
    local fit = math.min((cw - pad * 2) / math.max(1, plot.w), (ch - pad * 2) / math.max(1, plot.h))
    local sc = math.max(0.15, fit * (self.plot_zoom or 1.0))
    if math.abs(sc - 1.0) <= 0.03 then sc = 1.0 end
    local rw = math.max(1, math.floor(plot.w * sc + 0.5))
    local rh = math.max(1, math.floor(plot.h * sc + 0.5))
    local ox = cx + math.floor((cw - rw) / 2)
    local oy = cy + math.floor((ch - rh) / 2)

    renderer.draw_rect(ox - 1, oy - 1, rw + 2, rh + 2, border)
    renderer.draw_rect(ox, oy, rw, rh, { 255, 255, 255, 255 })

    local rects = plot.rects
    local cy_bot = cy + ch
    local cx_right = cx + cw
    if sc == 1.0 then
      for i = 1, #rects do
        local r = rects[i]
        local ry0 = oy + r.y
        if ry0 + 1 >= cy and ry0 <= cy_bot then
          local rx0 = ox + r.x
          if rx0 + r.w >= cx and rx0 <= cx_right then
            renderer.draw_rect(rx0, ry0, r.w, 1, r.col)
          end
        end
      end
    else
      for i = 1, #rects do
        local r = rects[i]
        local ry0 = oy + math.floor(r.y * sc)
        local ry1 = oy + math.floor((r.y + 1) * sc)
        if ry1 >= cy and ry0 <= cy_bot then
          local rx0 = ox + math.floor(r.x * sc)
          local rx1 = ox + math.floor((r.x + r.w) * sc)
          if rx1 >= cx and rx0 <= cx_right then
            local span_w = math.max(1, rx1 - rx0)
            local span_h = math.max(1, ry1 - ry0)
            renderer.draw_rect(rx0, ry0, span_w, span_h, r.col)
          end
        end
      end
    end
  end
  core.pop_clip_rect()
end

function TermView:draw()
  if self.size.y < 1 or self.size.x < 1 then return end
  core.push_clip_rect(self.position.x, self.position.y, self.size.x, self.size.y)
  local bg = (style.mossy and style.mossy.terminal_bg) or style.background2 or style.background
  self:draw_background(bg)
  
  local x, y, w, h = self.position.x, self.position.y, self.size.x, self.size.y
  
  -- Header Background
  local hdr_h = 26 * SCALE
  local hdr_bg = (style.mossy and style.mossy.sidebar_bg) or style.background or style.background3
  renderer.draw_rect(x, y, w, hdr_h, hdr_bg)
  
  -- Header Divider
  local div_color = (style.mossy and style.mossy.border) or style.divider or {common.color("#444444")}
  renderer.draw_rect(x, y + hdr_h - 1 * SCALE, w, 1 * SCALE, div_color)
  
  -- Draw TERMINAL, PORT MANAGER tabs & Python venv badge (bounded by clip rect so they never bleed over buttons)
  local max_tabs_w = math.max(0, w - 165 * SCALE)
  core.push_clip_rect(x, y, max_tabs_w, hdr_h)
  local tx = x + 10 * SCALE
  local s_cur = self:state()
  local is_pm_active = s_cur and s_cur.shell.is_port_manager
  local is_term_active = not is_pm_active
  
  -- TERMINAL Tab
  local clip_right = x + max_tabs_w
  local term_txt = "TERMINAL"
  local term_w = style.font:get_width(term_txt) + 20 * SCALE
  local fg_text = (style.mossy and style.mossy.terminal_text) or style.text
  local term_col = is_term_active and fg_text or style.dim
  renderer.draw_text(style.font, term_txt, tx + 10 * SCALE, y + math.floor((hdr_h - style.font:get_height()) / 2), term_col)
  if is_term_active then
    renderer.draw_rect(tx, y + hdr_h - 2 * SCALE, term_w, 2 * SCALE, style.accent or {common.color("#A9DC76")})
  end
  local term_rw = math.min(tx + term_w, clip_right) - tx
  self.terminal_tab_rect = (term_rw > 0) and { x = tx, y = y, w = term_rw, h = hdr_h } or nil
  tx = tx + term_w

  -- PORTS Tab
  local ports_txt = "PORT MANAGER"
  local ports_w = style.font:get_width(ports_txt) + 20 * SCALE
  local ports_col = is_pm_active and style.text or style.dim
  renderer.draw_text(style.font, ports_txt, tx + 10 * SCALE, y + math.floor((hdr_h - style.font:get_height()) / 2), ports_col)
  if is_pm_active then
    renderer.draw_rect(tx, y + hdr_h - 2 * SCALE, ports_w, 2 * SCALE, style.accent or {common.color("#A9DC76")})
  end
  local ports_rw = math.min(tx + ports_w, clip_right) - tx
  self.ports_tab_rect = (ports_rw > 0) and { x = tx, y = y, w = ports_rw, h = hdr_h } or nil
  tx = tx + ports_w + 8 * SCALE

  -- Draw vertical separator
  renderer.draw_rect(tx, y + 5 * SCALE, 1 * SCALE, hdr_h - 10 * SCALE, style.divider or {common.color("#444444")})
  tx = tx + 8 * SCALE

  -- Python Virtualenv Badge (click to activate / rescan venv)
  self.venv_btn_rect = nil
  if s_cur and not is_pm_active then
    local vlabel
    local vactive = false
    if s_cur.venv then
      vactive = s_cur.venv_activated == true
      vlabel = (vactive and "py:" or "activate:") .. (s_cur.venv.name or "venv")
    else
      vlabel = "py:scan venv"
    end
    local vpad = 7 * SCALE
    local vw = style.font:get_width(vlabel) + vpad * 2
    local vh = 18 * SCALE
    local vy = y + math.floor((hdr_h - vh) / 2)
    if tx + vw <= clip_right then
      local is_vhov = (self.hovered_btn == "venv_badge")
      local vbg = is_vhov and (style.background3 or style.line_highlight) or (vactive and (style.background or hdr_bg) or hdr_bg)
      local vtc = vactive and (style.accent or fg_text) or (s_cur.venv and fg_text or style.dim)
      renderer.draw_rect(tx, vy, vw, vh, vbg)
      if vactive or is_vhov then
        renderer.draw_rect(tx, vy, vw, 1 * SCALE, div_color)
        renderer.draw_rect(tx, vy + vh - 1 * SCALE, vw, 1 * SCALE, div_color)
      end
      renderer.draw_text(style.font, vlabel, tx + vpad, vy + math.floor((vh - style.font:get_height()) / 2), vtc)
      self.venv_btn_rect = { x = tx, y = y, w = vw, h = hdr_h }
    end
  end
  core.pop_clip_rect()

  -- (Horizontal session tabs removed, moved to right vertical sidebar)
  
  -- Draw buttons
  local btn_x = x + w - 30 * SCALE
  local btns = {
    { name = "trash",    icon = "" },
    { name = "sidebar",  icon = "󰍜" },
    { name = "maximize", icon = "" },
    { name = "split",    icon = "󰤽" },
    { name = "add",      icon = "" }
  }
  self.right_btns = {}
  for _, b in ipairs(btns) do
    local is_hov = (self.hovered_btn == b.name)
    if is_hov then
      renderer.draw_rect(btn_x, y, 30 * SCALE, hdr_h, style.background3 or style.line_highlight)
    end
    local col = is_hov and (style.accent or style.text) or style.text
    renderer.draw_text(style.icon_font, b.icon, btn_x + math.floor((30 * SCALE - style.icon_font:get_width(b.icon)) / 2), y + math.floor((hdr_h - style.icon_font:get_height()) / 2), col)
    table.insert(self.right_btns, { name = b.name, x = btn_x, y = y, w = 30 * SCALE, h = hdr_h })
    btn_x = btn_x - 30 * SCALE
  end
  
  -- Output
  local out_top = y + hdr_h + 3 * SCALE
  local out_bot = y + h - 2 * SCALE
  local out_h   = out_bot - out_top
  if out_h <= 2 then
    core.pop_clip_rect()
    return
  end
  
  if self:state() and self:state().shell.is_port_manager then
    for _, sess in ipairs(self.sessions) do sess.tab_rect = nil end
    self._plot_drawer_w = 0
    self.plot_btns = {}
    self.plot_canvas_rect = nil
    self:draw_port_manager(x, out_top, w, out_h)
    core.pop_clip_rect()
    return
  end
  
  local fg = (style.mossy and style.mossy.terminal_text) or style.text
  local col_err = style.error or {common.color("#ff5555")}
  local col_inf = style.accent or {common.color("#55ff55")}
  local border = (style.mossy and style.mossy.border) or style.divider or {common.color("#444444")}
  
  -- The split drawing loop
  local right_w = 0
  if self.show_sidebar ~= false then
    local max_w = 100 * SCALE
    local num_terms = 0
    for i, sess in ipairs(self.sessions) do 
      if not sess.shell.is_port_manager then 
        num_terms = num_terms + 1 
        local title_w = style.font:get_width("├─ " .. (sess.shell.name or ("Term " .. i))) + 30 * SCALE
        if title_w > max_w then max_w = title_w end
      end 
    end
    if num_terms > 1 then right_w = max_w end
  end
  if self:state() and self:state().shell.is_port_manager then right_w = 0 end

  local plot_drawer_w = 0
  if self.show_plot_drawer and #self.plots > 0 and w >= 380 * SCALE then
    plot_drawer_w = math.floor(math.max(200 * SCALE, math.min(440 * SCALE, w * 0.38)))
  end
  self._plot_drawer_w = plot_drawer_w
  
  local available_w = math.max(80 * SCALE, w - right_w - plot_drawer_w)
  local col_w = math.floor(available_w / math.max(1, #self.split_indices))

  if #self.sessions == 0 and self._pending_first_shell then
    local msg = "Initializing shell..."
    local mw = style.font:get_width(msg)
    local mh = style.font:get_height()
    local mcol = (style.mossy and style.mossy.sidebar_muted) or style.dim
    renderer.draw_text(style.font, msg, x + math.floor((w - mw) / 2), out_top + math.floor((out_h - mh) / 2), mcol)
    core.pop_clip_rect()
    return
  end
  
  local lh = style.code_font:get_height() + 2 * SCALE
  local char_w = style.code_font:get_width("W")
  local max_cols = math.max(20, math.floor((col_w - 20 * SCALE) / char_w))

  for col_idx, sess_idx in ipairs(self.split_indices) do
    local s = self.sessions[sess_idx]
    if not s then goto continue end
    
    local col_x = x + (col_idx - 1) * col_w
    if col_idx > 1 then
      renderer.draw_rect(col_x, out_top, 1 * SCALE, out_h, border)
    end
    
    local text_y = out_top + 4 * SCALE - (s.scroll_y or 0)
    local text_x = col_x + 10 * SCALE - (s.scroll_x or 0)
    
    local sel = s.selection
    local sel_l1, sel_c1, sel_l2, sel_c2
    if sel then sel_l1, sel_c1, sel_l2, sel_c2 = sort_positions(sel.l1, sel.c1, sel.l2, sel.c2) end

    core.push_clip_rect(col_x + 1 * SCALE, out_top, col_w - 2 * SCALE, out_h)

    if s.term then
      local cw = style.code_font:get_width("A")
      local total_lines = #s.term.scrollback + s.term.rows
      
      -- Drastically reduce rendering loop by only calculating visible rows!
      local start_r = math.max(1, math.floor((out_top - text_y) / lh))
      local end_r = math.min(total_lines, math.ceil((out_top + out_h - text_y) / lh) + 1)
      local sel_fallback = style.selection or {common.color("#ffffff", 50)}

      -- Hoist ANSI palette tables once per theme instead of per draw
      local ansi, ansi_bright = get_ansi_palettes()
      local pal_sig = tostring(_ANSI_CACHE_KEY) .. ":" .. tostring(fg)
      local cols = s.term.cols

      for r = start_r, end_r do
        local cy = text_y + (r - 1) * lh
        if cy + lh > out_top and cy < out_top + out_h then
          local row = s.term:get_absolute_line(r)
          if row then
            -- Draw one continuous selection rect per selected row instead of per-cell draw_rect calls
            if sel_l1 and r >= sel_l1 and r <= sel_l2 then
              local sc = (r == sel_l1) and math.max(1, sel_c1) or 1
              local ec = (r == sel_l2) and math.min(cols, sel_c2 - 1) or cols
              if ec >= sc then
                renderer.draw_rect(text_x + (sc - 1) * cw, cy, (ec - sc + 1) * cw, lh, sel_fallback)
              end
            end

            -- Build & cache trimmed style-run chunks on the row; skip per-cell work on clean rows
            local chunks = row._draw_chunks
            if row._dirty ~= false or row._draw_sig ~= pal_sig or not chunks then
              local last_col = 0
              for c = cols, 1, -1 do
                local cell = row[c]
                if cell and ((cell.char and cell.char ~= ' ' and cell.char ~= '') or ((cell.bg or 0) ~= 0)) then
                  last_col = c
                  break
                end
              end

              if last_col == 0 then
                chunks = {}
              else
                chunks = {}
                local cur_fg, cur_bg = nil, nil
                local run_start = 1
                local parts = {}
                for c = 1, last_col do
                  local cell = row[c]
                  if cell then
                    local cell_bold = cell.bold
                    local cfg_idx = cell.fg or 7
                    local cbg_idx = cell.bg or 0
                    local pal = cell_bold and ansi_bright or ansi
                    local cell_fg = (cfg_idx == 7 and not cell_bold) and fg or (pal[cfg_idx] or fg)
                    local cell_bg = (cbg_idx ~= 0) and ansi[cbg_idx] or nil

                    if cur_fg == nil then
                      cur_fg, cur_bg = cell_fg, cell_bg
                      run_start = c
                      parts[1] = cell.char or ' '
                    elseif cur_fg == cell_fg and cur_bg == cell_bg then
                      parts[#parts + 1] = cell.char or ' '
                    else
                      local str = table.concat(parts)
                      chunks[#chunks + 1] = {
                        x_off = (run_start - 1) * cw,
                        text = str,
                        w = cur_bg and style.code_font:get_width(str) or nil,
                        fg = cur_fg,
                        bg = cur_bg,
                      }
                      cur_fg, cur_bg = cell_fg, cell_bg
                      run_start = c
                      parts = { cell.char or ' ' }
                    end
                  end
                end
                if #parts > 0 and cur_fg ~= nil then
                  local str = table.concat(parts)
                  chunks[#chunks + 1] = {
                    x_off = (run_start - 1) * cw,
                    text = str,
                    w = cur_bg and style.code_font:get_width(str) or nil,
                    fg = cur_fg,
                    bg = cur_bg,
                  }
                end
              end
              row._draw_chunks = chunks
              row._draw_sig = pal_sig
              row._dirty = false
            end

            for k = 1, #chunks do
              local ch = chunks[k]
              local dx = text_x + ch.x_off
              if ch.bg and ch.w then
                renderer.draw_rect(dx, cy, ch.w, lh, ch.bg)
              end
              renderer.draw_text(style.code_font, ch.text, dx, cy, ch.fg)
            end
          end
        end
      end
      
      if core.active_view == self and sess_idx == self.active_idx then
        local cursor_cx = text_x + (s.term.cursor_x - 1) * cw
        local cursor_cy = text_y + (#s.term.scrollback + s.term.cursor_y - 1) * lh
        if system.get_time() % 1 < 0.5 then
          renderer.draw_rect(cursor_cx, cursor_cy, cw, lh, style.caret or { common.color("#A9DC76", 180) })
        end
      end
    end
    core.pop_clip_rect()
    ::continue::
  end

  if plot_drawer_w > 0 then
    self:_draw_plots_panel(x + available_w, out_top, plot_drawer_w, out_h, true)
  else
    self.plot_btns = {}
    self.plot_canvas_rect = nil
  end

  if right_w > 0 then
    local rx = x + w - right_w
    local right_bg = (style.mossy and style.mossy.sidebar_bg) or style.background2
    renderer.draw_rect(rx, out_top, right_w, out_h, right_bg)
    local div_color = (style.mossy and style.mossy.border) or style.divider or {common.color("#444444")}
    renderer.draw_rect(rx, out_top, 1 * SCALE, out_h, div_color)
    local ry = out_top
    -- First draw grouped split sessions
    for split_col, i in ipairs(self.split_indices) do
      local sess = self.sessions[i]
      if not sess or sess.shell.is_port_manager then goto skip_vsplit end
      local is_focused = (i == self.active_idx)
      local bg_color = is_focused and ((style.mossy and style.mossy.active_row) or style.background3 or style.background) or right_bg
      renderer.draw_rect(rx + 1 * SCALE, ry, right_w - 1 * SCALE, 26 * SCALE, bg_color)
      if is_focused then
        renderer.draw_rect(rx + 1 * SCALE, ry, 2 * SCALE, 26 * SCALE, style.accent or _CURSOR_FALL)
      end
      
      -- Draw tree branch prefix
      local prefix = (split_col == #self.split_indices) and "└─ " or "├─ "
      if split_col == 1 and #self.split_indices == 1 then prefix = "" end
      
      local title = prefix .. (sess.shell.name or ("Term " .. i))
      local fg_text = (style.mossy and style.mossy.active_row_text) or style.text
      local fg_dim = (style.mossy and style.mossy.sidebar_text) or style.dim
      local title_fg = is_focused and fg_text or fg_dim
      renderer.draw_text(style.font, title, rx + 10 * SCALE, ry + math.floor((26 * SCALE - style.font:get_height())/2), title_fg)
      sess.tab_rect = { x = rx, y = ry, w = right_w, h = 26 * SCALE }
      ry = ry + 26 * SCALE
      ::skip_vsplit::
    end
    
    -- Then draw remaining hidden sessions
    for i, sess in ipairs(self.sessions) do
      if sess.shell.is_port_manager then goto skip_vhidden end
      local is_in_split = false
      for _, s_idx in ipairs(self.split_indices) do if s_idx == i then is_in_split = true break end end
      if not is_in_split then
        renderer.draw_rect(rx + 1 * SCALE, ry, right_w - 1 * SCALE, 26 * SCALE, style.background2)
        local title = sess.shell.name or ("Term " .. i)
        renderer.draw_text(style.font, title, rx + 10 * SCALE, ry + math.floor((26 * SCALE - style.font:get_height())/2), style.dim)
        sess.tab_rect = { x = rx, y = ry, w = right_w, h = 26 * SCALE }
        ry = ry + 26 * SCALE
      end
      ::skip_vhidden::
    end
  else
    for i, sess in ipairs(self.sessions) do sess.tab_rect = nil end
  end
  core.pop_clip_rect()
end

function TermView:resolve_position(x, y)
  local hdr_h = 26 * SCALE
  local out_top = self.position.y + hdr_h + 3 * SCALE
  local right_w = 0
  if self.show_sidebar ~= false then
    local max_w = 100 * SCALE
    local num_terms = 0
    for i, sess in ipairs(self.sessions) do 
      if not sess.shell.is_port_manager then 
        num_terms = num_terms + 1 
        local title_w = style.font:get_width("├─ " .. (sess.shell.name or ("Term " .. i))) + 30 * SCALE
        if title_w > max_w then max_w = title_w end
      end 
    end
    if num_terms > 1 then right_w = max_w end
  end
  if self:state() and self:state().shell.is_port_manager then right_w = 0 end
  local available_w = math.max(80 * SCALE, self.size.x - right_w - (self._plot_drawer_w or 0))
  local col_w = math.floor(available_w / #self.split_indices)
  local col_idx = math.floor((x - self.position.x) / col_w) + 1
  col_idx = common.clamp(col_idx, 1, #self.split_indices)
  local col_x = self.position.x + (col_idx - 1) * col_w
  local s = self.sessions[self.split_indices[col_idx]]
  if not s then return 1, 1 end
  local text_x = col_x + 10 * SCALE - (s.scroll_x or 0)
  if not s then return 1, 1 end
  local text_y = out_top + 4 * SCALE - (s.scroll_y or 0)
  local lh = style.code_font:get_height() + 2 * SCALE
  local line = math.floor((y - text_y) / lh) + 1
  local total_lines = s.term and s.term:get_content_height() or #s.lines
  line = common.clamp(line, 1, total_lines)
  local col = 1
  
  local mono_w = math.max(1, style.code_font:get_width(" "))
  if s.term then
    local row = s.term:get_absolute_line(line)
    if row then
      local ascii_only = true
      for i = 1, s.term.cols do
        local cell = row[i]
        if not cell then break end
        local ch = cell.char
        if ch and #ch > 1 then ascii_only = false; break end
      end
      if ascii_only then
        col = common.clamp(math.floor((x - text_x) / mono_w + 0.5) + 1, 1, s.term.cols + 1)
      else
        local w = 0
        for i = 1, s.term.cols do
          local cell = row[i]
          if not cell then break end
          local char_w = style.code_font:get_width(cell.char)
          if x < text_x + w + char_w / 2 then break end
          w = w + char_w
          col = i + 1
        end
      end
    end
  elseif s.lines[line] then
    local txt = strip_ansi(s.lines[line].text)
    if not txt:find("[\128-\255]") then
      col = common.clamp(math.floor((x - text_x) / mono_w + 0.5) + 1, 1, #txt + 1)
    else
      local w = 0
      for i = 1, #txt do
        local char_w = style.code_font:get_width(txt:sub(i, i))
        if x < text_x + w + char_w / 2 then break end
        w = w + char_w
        col = i + 1
      end
    end
  end
  return line, col
end

function TermView:get_url_at(x, y)
  local line, col = self:resolve_position(x, y)
  local s = self:state()
  if not s then return nil end

  local txt = ""
  if s.term then
    local row = s.term:get_absolute_line(line)
    if row then
      -- Fast exit when cached chunks exist and none contain "http" (saves allocations on mouse move)
      if row._draw_chunks and row._dirty == false then
        local maybe_url = false
        for k = 1, #row._draw_chunks do
          if row._draw_chunks[k].text:find("http", 1, true) then maybe_url = true; break end
        end
        if not maybe_url then return nil end
      end
      local last_c = 0
      for i = s.term.cols, 1, -1 do
        if row[i] and row[i].char and row[i].char ~= ' ' and row[i].char ~= '' then
          last_c = i
          break
        end
      end
      if last_c == 0 then return nil end
      local chars = {}
      for i = 1, last_c do
        chars[i] = row[i] and row[i].char or ' '
      end
      txt = table.concat(chars)
    else
      return nil
    end
  elseif s.lines and s.lines[line] then
    txt = strip_ansi(s.lines[line].text)
  else
    return nil
  end
  
  local i = 1
  while true do
    local s_idx, e_idx, url = txt:find("(https?://[%w-_%.%?%.:/%+=&]+)", i)
    if not s_idx then break end
    if col >= s_idx and col <= e_idx then
      return url
    end
    i = e_idx + 1
  end
  return nil
end

function TermView:draw_port_manager(x, y, w, h)
  local s = self:state()
  s.port_buttons = {}
  s.checkbox_rects = {}
  s.select_all_btn_rect = nil
  local cx, cy = x + 20 * SCALE, y + 20 * SCALE
  
  -- Header
  local title_font = style.big_font or style.font
  renderer.draw_text(title_font, "PORT MANAGER", cx, cy, style.accent or _ACCENT_FALL)
  
  -- Refresh button
  local ref_w = style.font:get_width("Refresh") + 20*SCALE
  local ref_h = 24*SCALE
  local ref_x = cx + w - 40*SCALE - ref_w
  s.refresh_btn_rect = { x = ref_x, y = cy, w = ref_w, h = ref_h }
  local ref_bg = style.background3 or _DARK_BTN_FALL
  renderer.draw_rect(ref_x, cy, ref_w, ref_h, ref_bg)
  renderer.draw_text(style.font, "Refresh", ref_x + 10*SCALE, cy + math.floor((ref_h - style.font:get_height())/2), style.text)
  
  -- Kill Selected button
  local kill_sel_w = style.font:get_width("Kill Selected") + 20*SCALE
  local kill_sel_x = ref_x - kill_sel_w - 10*SCALE
  s.kill_sel_btn_rect = { x = kill_sel_x, y = cy, w = kill_sel_w, h = ref_h }
  renderer.draw_rect(kill_sel_x, cy, kill_sel_w, ref_h, _PORT_RED_COL)
  renderer.draw_text(style.font, "Kill Selected", kill_sel_x + 10*SCALE, cy + math.floor((ref_h - style.font:get_height())/2), _COLOR_CACHE_2)
  
  -- Port Forwarding button
  local pf_btn_w = style.font:get_width("Port Forwarding") + 20*SCALE
  local pf_btn_x = kill_sel_x - pf_btn_w - 10*SCALE
  s.pf_btn_rect = { x = pf_btn_x, y = cy, w = pf_btn_w, h = ref_h }
  local pf_bg = style.accent or _ACCENT_FALL
  renderer.draw_rect(pf_btn_x, cy, pf_btn_w, ref_h, pf_bg)
  renderer.draw_text(style.font, "Port Forwarding", pf_btn_x + 10*SCALE, cy + math.floor((ref_h - style.font:get_height())/2), get_contrast_fg(pf_bg))
  
  cy = cy + 40*SCALE
  
  -- Search Box
  local search_h = 24*SCALE
  local search_w = math.min(w - 40*SCALE, 400*SCALE)
  renderer.draw_rect(cx, cy, search_w, search_h, style.background3 or _DARK_BTN_FALL)
  
  local placeholder = "Search ports/process..."
  local display_text = (s.input and #s.input > 0) and s.input or placeholder
  local text_color = (s.input and #s.input > 0) and style.text or style.dim
  renderer.draw_text(style.font, display_text, cx + 10*SCALE, cy + math.floor((search_h - style.font:get_height())/2), text_color)
  
  if core.active_view == self and (system.get_time() % 1 < 0.5) then
    local cursor_x = cx + 10*SCALE + style.font:get_width(s.input:sub(1, (s.cursor or (#s.input + 1)) - 1))
    renderer.draw_rect(cursor_x, cy + 4*SCALE, 2*SCALE, search_h - 8*SCALE, style.accent or _CURSOR_FALL)
  end
  
  cy = cy + 40*SCALE
  
  if s.fetching then
    renderer.draw_text(style.font, "Scanning active ports...", cx, cy, style.dim)
    return
  end
  
  if not s.ports or #s.ports == 0 then
    renderer.draw_text(style.font, "No listening ports found.", cx, cy, style.dim)
    return
  end
  
  -- Filter ports
  local filter_text = (s.input or ""):lower()
  s.filtered_ports = {}
  for _, p in ipairs(s.ports) do
    if filter_text == "" or p.port:lower():find(filter_text, 1, true) or p.name:lower():find(filter_text, 1, true) then
      table.insert(s.filtered_ports, p)
    end
  end
  
  if #s.filtered_ports == 0 then
    renderer.draw_text(style.font, "No matches found.", cx, cy, style.dim)
    return
  end
  
  -- Table Header (responsive column layout)
  local kill_btn_w = style.font:get_width("KILL") + 16 * SCALE
  local c_check = cx
  local c_port = cx + 32 * SCALE
  local c_name = cx + 105 * SCALE
  local c_act = math.max(c_name + 160 * SCALE, x + w - 20 * SCALE - kill_btn_w)
  local c_pid = math.max(c_name + 90 * SCALE, c_act - 88 * SCALE)
  local max_name_w = math.max(40 * SCALE, c_pid - c_name - 12 * SCALE)
  
  -- Select All Button
  local sa_w = 14*SCALE
  s.select_all_btn_rect = { x = c_check, y = cy + math.floor((style.font:get_height() - sa_w)/2), w = sa_w, h = sa_w }
  renderer.draw_rect(s.select_all_btn_rect.x, s.select_all_btn_rect.y, sa_w, sa_w, style.dim)
  
  local any_unsel = false
  for _, p in ipairs(s.filtered_ports) do
    if not (s.selected_ports and s.selected_ports[p.pid]) then any_unsel = true break end
  end
  if not any_unsel and #s.filtered_ports > 0 then
    renderer.draw_rect(s.select_all_btn_rect.x + 2*SCALE, s.select_all_btn_rect.y + 2*SCALE, sa_w - 4*SCALE, sa_w - 4*SCALE, style.accent or _ACCENT_FALL)
  end
  
  renderer.draw_text(style.font, "PORT", c_port, cy, style.dim)
  renderer.draw_text(style.font, "PROCESS", c_name, cy, style.dim)
  renderer.draw_text(style.font, "PID", c_pid, cy, style.dim)
  renderer.draw_text(style.font, "ACTION", c_act, cy, style.dim)
  
  cy = cy + 30*SCALE
  renderer.draw_rect(cx, cy, w - 40*SCALE, 1*SCALE, style.dim)
  cy = cy + 10*SCALE
  
  s.port_buttons = {}
  s.checkbox_rects = {}

  local lh = 30 * SCALE
  local list_top = cy
  local list_bot = y + h
  local max_scroll = math.max(0, #s.filtered_ports * lh - math.max(0, list_bot - list_top - 20 * SCALE))
  s.scroll_y = math.min(math.max(0, s.scroll_y or 0), max_scroll)
  if s.target_scroll_y then
    s.target_scroll_y = math.min(math.max(0, s.target_scroll_y), max_scroll)
  end

  core.push_clip_rect(x, list_top, w, math.max(0, list_bot - list_top))
  local item_y = list_top - s.scroll_y
  local font_h = style.font:get_height()

  for i, p in ipairs(s.filtered_ports) do
    if item_y + lh > list_top and item_y < list_bot then
      -- Checkbox
      local cb_size = 14*SCALE
      local cb_y = item_y + math.floor((lh - cb_size)/2)
      local cby1, cby2 = math.max(list_top, cb_y), math.min(list_bot, cb_y + cb_size)
      if cby2 > cby1 then
        table.insert(s.checkbox_rects, { x = c_check, y = cby1, w = cb_size, h = cby2 - cby1, pid = p.pid })
      end
      renderer.draw_rect(c_check, cb_y, cb_size, cb_size, style.dim)
      if s.selected_ports and s.selected_ports[p.pid] then
        renderer.draw_rect(c_check + 2*SCALE, cb_y + 2*SCALE, cb_size - 4*SCALE, cb_size - 4*SCALE, style.accent or _ACCENT_FALL)
      end

      local row_ty = item_y + math.floor((lh - font_h) / 2)
      local disp_name = ui_smooth.truncate_utf8(style.font, tostring(p.name), max_name_w)
      renderer.draw_text(style.font, tostring(p.port), c_port, row_ty, style.text)
      renderer.draw_text(style.font, disp_name, c_name, row_ty, style.text)
      renderer.draw_text(style.font, tostring(p.pid), c_pid, row_ty, style.dim)

      -- Kill button
      local btn_w = kill_btn_w
      local btn_h = 20*SCALE
      local btn_x = c_act
      local btn_y = item_y + math.floor((lh - btn_h)/2)

      local bty1, bty2 = math.max(list_top, btn_y), math.min(list_bot, btn_y + btn_h)
      if bty2 > bty1 then
        table.insert(s.port_buttons, { x = btn_x, y = bty1, w = btn_w, h = bty2 - bty1, pid = p.pid, pids = p.pids, port = p.port })
      end

      renderer.draw_rect(btn_x, btn_y, btn_w, btn_h, _PORT_RED_COL)
      renderer.draw_text(style.font, "KILL", btn_x + 8*SCALE, btn_y + math.floor((btn_h - font_h)/2), _COLOR_CACHE_2)
    end
    item_y = item_y + lh
  end
  
  core.pop_clip_rect()
end

-- ── Input ──────────────────────────────────────────────────────────────────────
function TermView:scroll_to_end(sess)
  local s = sess or self:state()
  if not s then return end
  if s.clearing then
    s.scroll_y = 0
    s.target_scroll_y = nil
    s.scroll_to_bottom = true
    core.redraw = true
    return
  end
  s.scroll_to_bottom = true
  local lh = style.code_font:get_height() + 2 * SCALE
  local out_h = self.size.y - 31 * SCALE
  local total_lines = s.term and s.term:get_content_height() or (#s.lines + 1)
  s.scroll_y = math.max(0, total_lines * lh - out_h + 10 * SCALE)
  s.target_scroll_y = nil
  core.redraw = true
end

function TermView:on_text_input(text)
  local s = self:state()
  if s.shell.is_port_manager then
    s.cursor = s.cursor or (#s.input + 1)
    s.input = s.input:sub(1, s.cursor - 1) .. text .. s.input:sub(s.cursor)
    s.cursor = s.cursor + #text
    self:scroll_to_end(s)
  elseif s.proc and s.proc:running() then
    s.cmd_buffer = (s.cmd_buffer or "") .. text
    if text:find("[\r\n]") then
      local pasted_cmd = (s.cmd_buffer:match("([^\r\n]+)%s*[\r\n]+%s*$") or s.cmd_buffer:match("^%s*(.-)%s*$") or ""):gsub("%s+$", "")
      s.cmd_buffer = ""
      self:_begin_tracked_cmd(s, pasted_cmd)
    end
    s.proc:write(text)
    self:scroll_to_end(s)
  end
end

function TermView:on_key_pressed(key)
  local s = self:state()
  if not s.shell.is_port_manager then
    if not s.proc or not s.proc:running() then return false end
    local seq = nil
    if key == "up" then seq = "\27[A"
    elseif key == "down" then seq = "\27[B"
    elseif key == "right" then seq = "\27[C"
    elseif key == "left" then seq = "\27[D"
    elseif key == "return" then
      local cmd = (s.cmd_buffer or ""):match("^%s*(.-)%s*$"):lower()
      local line_txt = ""
      if s.term and s.term.grid and s.term.cursor_y and s.term.grid[s.term.cursor_y] then
        local chars = {}
        for x = 1, s.term.cols do
          local c = s.term.grid[s.term.cursor_y][x]
          if c and c.char then chars[#chars + 1] = c.char end
        end
        line_txt = table.concat(chars):match("^%s*(.-)%s*$"):lower()
      end
      s.cmd_buffer = ""

      local clean_cmd = (cmd ~= "" and cmd) or (line_txt:match(".*>%s*(.+)$") or line_txt:match(".*[%$#]%s*(.+)$") or "")
      self:_begin_tracked_cmd(s, clean_cmd)
      local cd_arg = clean_cmd:match("^cd%s+(.+)$") or clean_cmd:match("^set%-location%s+(.+)$") or clean_cmd:match("^pushd%s+(.+)$")
      if cd_arg then
        local new_dir = resolve_cd_target(s.cwd or core.project_dir, cd_arg)
        if new_dir then s.cwd = new_dir end
      end

      if is_venv_create_cmd(cmd) or is_venv_create_cmd(line_txt) then
        local watch_sess = s
        core.add_thread(function()
          for _, delay in ipairs({ 0.8, 1.0, 1.4, 1.8 }) do
            coroutine.yield(delay)
            if not watch_sess.proc or not watch_sess.proc:running() then return end
            local found = detect_python_venv(watch_sess.cwd or core.project_dir, watch_sess.shell_family)
            if found and (not watch_sess.venv or watch_sess.venv.path ~= found.path or not watch_sess.venv_activated) then
              self:_activate_venv_now(watch_sess, found)
              return
            end
          end
        end)
      end

      local is_clear = (cmd == "clear" or cmd == "cls" or cmd == "clear-host")
      if not is_clear and line_txt ~= "" then
        if line_txt == "clear" or line_txt == "cls" or line_txt == "clear-host"
           or line_txt:match("[%s>$#]clear%s*$")
           or line_txt:match("[%s>$#]cls%s*$")
           or line_txt:match("[%s>$#]clear%-host%s*$") then
          is_clear = true
        end
      end

      if is_clear then
        s.clearing = true
        s.clearing_countdown = 10
        s.clearing_until = system.get_time() + 1.0
        s.selection = nil
        if s.term then s.term:clear_all() end
        if s.lines then s.lines = {} end
        s.scroll_y = 0
        s.scroll_to_bottom = true
      end
      seq = "\r"
    elseif key == "backspace" then
      if s.cmd_buffer and #s.cmd_buffer > 0 then
        s.cmd_buffer = s.cmd_buffer:sub(1, -2)
      end
      seq = "\8"
    elseif key == "escape" then
      s.cmd_buffer = ""
      seq = "\27"
    elseif key == "tab" then seq = "\t"
    elseif key == "ctrl+c" or key == "ctrl+u" then
      s.cmd_buffer = ""
      seq = (key == "ctrl+c") and "\3" or "\21"
    elseif key == "ctrl+l" then
      if s.term then s.term:clear_all() end
      if s.lines then s.lines = {} end
      s.scroll_y = 0
      s.scroll_to_bottom = true
      s.clearing = true
      s.clearing_countdown = 10
      s.clearing_until = system.get_time() + 1.0
      s.cmd_buffer = ""
      s.selection = nil
      if s.proc and s.proc:running() then
        s.proc:write("\12")
      end
      core.redraw = true
      return true
    elseif key == "ctrl+v" or key == "shift+insert" then 
      local text = system.get_clipboard()
      if text then 
        text = text:gsub("\r\n", "\r"):gsub("\n", "\r")
        local clean = text:match("^%s*(.-)%s*$"):lower()
        if clean == "clear" or clean == "cls" or clean == "clear-host"
           or clean == "clear\r" or clean == "cls\r" or clean == "clear-host\r" then
          s.cmd_buffer = clean:gsub("\r", "")
          if clean:find("\r") then
            s.clearing = true
            s.clearing_countdown = 10
            s.clearing_until = system.get_time() + 1.0
            s.selection = nil
            if s.term then s.term:clear_all() end
            if s.lines then s.lines = {} end
            s.scroll_y = 0
            s.scroll_to_bottom = true
          end
        else
          s.cmd_buffer = (s.cmd_buffer or "") .. text:gsub("\r", "")
          if text:find("\r") then
            local executed_line = text:match("([^\r]+)%s*\r%s*$") or s.cmd_buffer
            self:_begin_tracked_cmd(s, executed_line)
            s.cmd_buffer = ""
          end
        end
        s.proc:write(text) 
      end
      return true
    end
    if seq then
      s.proc:write(seq)
      if not s.clearing then
        self:scroll_to_end(s)
      end
      return true
    end
    if key == "pageup" then
      local lh = style.code_font:get_height() + 2 * SCALE
      s.scroll_y = math.max(0, s.scroll_y - lh * 8)
      s.scroll_to_bottom = false
      core.redraw = true
      return true
    end
    if key == "pagedown" then
      local lh = style.code_font:get_height() + 2 * SCALE
      s.scroll_y = s.scroll_y + lh * 8
      s.scroll_to_bottom = false
      core.redraw = true
      return true
    end
    return false
  end

  if key == "return" then return true end
  if key == "backspace" then
    local text = s.input
    local cursor = s.cursor or (#text + 1)
    if #text > 0 and cursor > 1 then
      local i = cursor - 1
      while i > 0 and i <= #text and text:byte(i) >= 0x80 and text:byte(i) < 0xC0 do i = i - 1 end
      s.input = text:sub(1, i - 1) .. text:sub(cursor)
      s.cursor = i
    end
    return true
  end
  if key == "delete" then
    local text = s.input
    local cursor = s.cursor or (#text + 1)
    if cursor <= #text then
      local i = cursor + 1
      while i <= #text and text:byte(i) >= 0x80 and text:byte(i) < 0xC0 do i = i + 1 end
      s.input = text:sub(1, cursor - 1) .. text:sub(i)
    end
    return true
  end
  if key == "left" then
    s.cursor = utf8_prev_index(s.input, s.cursor or (#s.input + 1))
    core.redraw = true
    return true
  end
  if key == "right" then
    s.cursor = utf8_next_index(s.input, s.cursor or (#s.input + 1))
    core.redraw = true
    return true
  end
  if key == "home" then
    s.cursor = 1
    core.redraw = true
    return true
  end
  if key == "end" then
    s.cursor = #s.input + 1
    core.redraw = true
    return true
  end
  return false
end


function TermView:on_mouse_pressed(button, x, y, clicks)
  local hdr_h = 26 * SCALE
  local out_top = self.position.y + hdr_h + 3 * SCALE
  local s = self:state()

  -- 1. Header bar controls (right buttons checked BEFORE tabs so right-side icons win)
  if y >= self.position.y and y <= self.position.y + hdr_h then
    if button == "left" then
      if self.right_btns then
        for _, b in ipairs(self.right_btns) do
          if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
            if b.name == "hide" then
              command.perform("terminal:toggle")
            elseif b.name == "sidebar" then
              self.show_sidebar = not (self.show_sidebar ~= false)
              core.redraw = true
            elseif b.name == "maximize" then
              command.perform("terminal:fullscreen")
            elseif b.name == "trash" then
              if self:state().proc then pcall(function() self:state().proc:kill() end) end
              for i, sess_idx in ipairs(self.split_indices) do
                if sess_idx == self.active_idx then table.remove(self.split_indices, i) break end
              end
              table.remove(self.sessions, self.active_idx)
              for i, sess_idx in ipairs(self.split_indices) do
                if sess_idx > self.active_idx then self.split_indices[i] = sess_idx - 1 end
              end
              if #self.split_indices == 0 then
                if #self.sessions > 0 then self.split_indices = {1} self.active_idx = 1
                else command.perform("terminal:toggle") end
              else self.active_idx = self.split_indices[#self.split_indices] end
            elseif b.name == "add" then
              core.command_view:enter("Select Shell to Open", {
                submit = function(text, item)
                  self:add_session(item.shell)
                  self.split_indices = { #self.sessions }
                  self.active_idx = #self.sessions
                  core.redraw = true
                end,
                suggest = function(text)
                  local res = {}
                  for i, sh in ipairs(shells) do
                    table.insert(res, { text = sh.name, shell = sh })
                  end
                  return res
                end
              })
            elseif b.name == "split" then
              core.command_view:enter("Select Shell to Split", {
                submit = function(text, item)
                  self:add_session(item.shell)
                  table.insert(self.split_indices, #self.sessions)
                  self.active_idx = #self.sessions
                  core.redraw = true
                end,
                suggest = function(text)
                  local res = {}
                  for i, sh in ipairs(shells) do
                    table.insert(res, { text = sh.name, shell = sh })
                  end
                  return res
                end
              })
            elseif b.name == "dropdown" then
              core.command_view:enter("Switch Terminal", {
                submit = function(text, item)
                  self.active_idx = item.idx
                  core.redraw = true
                end,
                suggest = function(text)
                  local res = {}
                  for i, sess in ipairs(self.sessions) do
                    if not sess.shell.is_port_manager then
                      table.insert(res, { text = tostring(i) .. ": " .. sess.shell.name, idx = i })
                    end
                  end
                  return res
                end
              })
            end
            core.redraw = true
            return true
          end
        end
      end

      if self.terminal_tab_rect then
        local r = self.terminal_tab_rect
        if x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h then
          if s and s.shell.is_port_manager then
            local found = false
            for i, sess in ipairs(self.sessions) do
              if not sess.shell.is_port_manager then self.active_idx = i; found = true; break end
            end
            if not found then self:add_session(shells[1]) end
          end
          core.redraw = true
          return true
        end
      end

      if self.ports_tab_rect then
        local r = self.ports_tab_rect
        if x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h then
          local found = false
          for i, sess in ipairs(self.sessions) do
            if sess.shell.is_port_manager then self.active_idx = i; found = true; break end
          end
          if not found then self:add_session({ name = "Port Manager", is_port_manager = true }) end
          core.redraw = true
          return true
        end
      end

      if self.venv_btn_rect then
        local r = self.venv_btn_rect
        if x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h then
          if s and not s.shell.is_port_manager then
            local found = detect_python_venv(s.cwd or core.project_dir, s.shell_family)
            if found then
              self:_activate_venv_now(s, found)
            else
              s.venv = nil
              s.venv_name = nil
              s.venv_activated = false
              core.log("No Python virtual environment found in %s", s.cwd or core.project_dir or ".")
            end
          end
          core.redraw = true
          return true
        end
      end
    end
    return true
  end

  -- 2. Port Manager view (always consumes clicks inside body so nothing bleeds to terminal)
  if s and s.shell.is_port_manager then
    if button == "left" then
      if s.refresh_btn_rect then
        local r = s.refresh_btn_rect
        if x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h then
          self:refresh_ports(s)
          return true
        end
      end
      if s.kill_sel_btn_rect then
        local r = s.kill_sel_btn_rect
        if x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h then
          for pid, sel in pairs(s.selected_ports or {}) do
            if sel then
              core.log("Killing process %s...", pid)
              if PLATFORM == "Windows" then
                process.start({"taskkill", "/F", "/T", "/PID", tostring(pid)}, { stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD })
              end
            end
          end
          self:refresh_ports(s)
          return true
        end
      end
      if s.pf_btn_rect then
        local r = s.pf_btn_rect
        if x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h then
          command.perform("port_forward:toggle")
          return true
        end
      end
      if s.select_all_btn_rect then
        local r = s.select_all_btn_rect
        if x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h then
          s.selected_ports = s.selected_ports or {}
          local any_unsel = false
          for _, p in ipairs(s.filtered_ports or s.ports or {}) do
            if not s.selected_ports[p.pid] then any_unsel = true break end
          end
          for _, p in ipairs(s.filtered_ports or s.ports or {}) do
            s.selected_ports[p.pid] = any_unsel
          end
          core.redraw = true
          return true
        end
      end
      if s.checkbox_rects then
        for _, cb in ipairs(s.checkbox_rects) do
          if x >= cb.x and x <= cb.x + cb.w and y >= cb.y and y <= cb.y + cb.h then
            s.selected_ports = s.selected_ports or {}
            s.selected_ports[cb.pid] = not s.selected_ports[cb.pid]
            core.redraw = true
            return true
          end
        end
      end
      if s.port_buttons then
        for _, btn in ipairs(s.port_buttons) do
          if x >= btn.x and x <= btn.x + btn.w and y >= btn.y and y <= btn.y + btn.h then
            core.log("Killing process %s on port %s...", btn.pid, btn.port)
            if PLATFORM == "Windows" then
              process.start({"taskkill", "/F", "/T", "/PID", tostring(btn.pid)}, { stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD })
            end
            self:refresh_ports(s)
            return true
          end
        end
      end
    end
    return true
  end

  local function handle_plot_click()
    if not self.plot_btns then return false end
    for _, b in ipairs(self.plot_btns) do
      if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
        if b.name == "prev" and #self.plots > 0 then
          self.active_plot_idx = ((self.active_plot_idx - 2) % #self.plots) + 1
        elseif b.name == "next" and #self.plots > 0 then
          self.active_plot_idx = (self.active_plot_idx % #self.plots) + 1
        elseif b.name == "zoom_in" then
          self.plot_zoom = math.min(4.0, (self.plot_zoom or 1.0) + 0.25)
        elseif b.name == "zoom_out" then
          self.plot_zoom = math.max(0.3, (self.plot_zoom or 1.0) - 0.25)
        elseif b.name == "fit" then
          self.plot_zoom = 1.0
        elseif b.name == "open_ext" then
          local plot = self.plots[self.active_plot_idx]
          if plot and plot.png_path and system.get_file_info(plot.png_path) then
            if PLATFORM == "Windows" then
              process.start({"cmd.exe", "/c", "start", "", plot.png_path}, { stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD })
            elseif PLATFORM == "Mac OS X" then
              process.start({"open", plot.png_path}, { stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD })
            else
              process.start({"xdg-open", plot.png_path}, { stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD })
            end
          end
        elseif b.name == "clear" then
          self:_clear_plots()
        elseif b.name == "close" then
          self.show_plot_drawer = false
        end
        core.redraw = true
        return true
      end
    end
    return false
  end

  if button == "left" then
    if y > out_top then
      local right_w = 0
      if self.show_sidebar ~= false then
        local max_w = 100 * SCALE
        local num_terms = 0
        for i, sess in ipairs(self.sessions) do 
          if not sess.shell.is_port_manager then 
            num_terms = num_terms + 1 
            local title_w = style.font:get_width("├─ " .. (sess.shell.name or ("Term " .. i))) + 30 * SCALE
            if title_w > max_w then max_w = title_w end
          end 
        end
        if num_terms > 1 then right_w = max_w end
      end
      if self:state() and self:state().shell.is_port_manager then right_w = 0 end
      
      local sidebar_x = self.size.x - right_w
      local drawer_w = self._plot_drawer_w or 0
      local available_w = math.max(80 * SCALE, sidebar_x - drawer_w)
      
      if right_w > 0 and x - self.position.x >= sidebar_x then
        -- Let fall through to sidebar click handler
      elseif drawer_w > 0 and x - self.position.x >= available_w then
        handle_plot_click()
        return true
      else
        local col_w = math.floor(available_w / #self.split_indices)
        local col_idx = math.floor((x - self.position.x) / col_w) + 1
        col_idx = common.clamp(col_idx, 1, #self.split_indices)
        self.active_idx = self.split_indices[col_idx]
        core.redraw = true
  
        local url = self:get_url_at(x, y)
        if url then
          -- SECURITY: Strip shell metacharacters to prevent injection
          local safe_url = url:gsub('"', ''):gsub('&', ''):gsub(';', ''):gsub('|', '')
          if PLATFORM == "Windows" then
            require("process").start({"cmd.exe", "/c", "start", "", safe_url})
          elseif PLATFORM == "Mac OS X" then
            require("process").start({"open", safe_url})
          else
            require("process").start({"xdg-open", safe_url})
          end
          return true
        end
        
        local l, c = self:resolve_position(x, y)
        if s then
          s.selection = { l1 = l, c1 = c, l2 = l, c2 = c }
          self.dragging_selection = true
        end
        core.redraw = true
        return true
      end
    end
    return true
  elseif button == "right" then
    command.perform("terminal:paste")
    return true
  end
  return true
end


function TermView:on_mouse_moved(x, y, dx, dy)
  self._last_mx = x
  self._last_my = y
  if self.dragging_selection then
    local l, c = self:resolve_position(x, y)
    local st = self:state()
    if st then
      if not st.selection then st.selection = { l1 = l, c1 = c, l2 = l, c2 = c } end
      st.selection.l2 = l
      st.selection.c2 = c
    end
    core.redraw = true
    return true
  end

  local hdr_h = 26 * SCALE
  local out_top = self.position.y + hdr_h + 3 * SCALE
  if y >= self.position.y and y <= self.position.y + hdr_h then
    local hov_btn = nil
    if self.right_btns then
      for _, b in ipairs(self.right_btns) do
        if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
          hov_btn = b.name
          break
        end
      end
    end
    if hov_btn ~= self.hovered_btn then
      self.hovered_btn = hov_btn
      core.redraw = true
    end
    if self.hovered_btn then
      self.cursor = "hand"
      core.request_cursor("hand")
      return true
    end
    if self.venv_btn_rect and x >= self.venv_btn_rect.x and x <= self.venv_btn_rect.x + self.venv_btn_rect.w then
      if self.hovered_btn ~= "venv_badge" then self.hovered_btn = "venv_badge"; core.redraw = true end
      self.cursor = "hand"
      core.request_cursor("hand")
      return true
    end
    if (self.terminal_tab_rect and x >= self.terminal_tab_rect.x and x <= self.terminal_tab_rect.x + self.terminal_tab_rect.w) or
       (self.ports_tab_rect and x >= self.ports_tab_rect.x and x <= self.ports_tab_rect.x + self.ports_tab_rect.w) then
      self.cursor = "hand"
      core.request_cursor("hand")
      return true
    end
    self.cursor = "arrow"
    core.request_cursor("arrow")
    return true
  else
    if self.hovered_btn and (self._plot_drawer_w or 0) <= 0 then
      self.hovered_btn = nil
      core.redraw = true
    end
  end

  local st = self:state()
  if st and st.shell.is_port_manager then
    local hand = false
    local function in_r(r) return r and x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h end
    if in_r(st.refresh_btn_rect) or in_r(st.kill_sel_btn_rect) or in_r(st.pf_btn_rect) or in_r(st.select_all_btn_rect) then
      hand = true
    else
      for _, r in ipairs(st.checkbox_rects or {}) do if in_r(r) then hand = true; break end end
      if not hand then
        for _, r in ipairs(st.port_buttons or {}) do if in_r(r) then hand = true; break end end
      end
    end
    self.cursor = hand and "hand" or "arrow"
    core.request_cursor(self.cursor)
    return true
  end

  local function update_plot_btn_hover()
    local hov_p = nil
    if self.plot_btns then
      for _, b in ipairs(self.plot_btns) do
        if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
          hov_p = b.hname
          break
        end
      end
    end
    if hov_p ~= self.hovered_btn then
      self.hovered_btn = hov_p
      core.redraw = true
    end
    self.cursor = hov_p and "hand" or "arrow"
    core.request_cursor(self.cursor)
  end

  if y > out_top then
      local right_w = 0
      if self.show_sidebar ~= false then
        local max_w = 100 * SCALE
        local num_terms = 0
        for i, sess in ipairs(self.sessions) do 
          if not sess.shell.is_port_manager then 
            num_terms = num_terms + 1 
            local title_w = style.font:get_width("├─ " .. (sess.shell.name or ("Term " .. i))) + 30 * SCALE
            if title_w > max_w then max_w = title_w end
          end 
        end
        if num_terms > 1 then right_w = max_w end
      end

      local sidebar_x = self.size.x - right_w
      local drawer_w = self._plot_drawer_w or 0
      local available_w = math.max(80 * SCALE, sidebar_x - drawer_w)
      if right_w > 0 and x - self.position.x >= sidebar_x then
        self.cursor = "hand"
        core.request_cursor("hand")
        return true
      elseif drawer_w > 0 and x - self.position.x >= available_w then
        update_plot_btn_hover()
        return true
      else
        if self.hovered_btn then
          self.hovered_btn = nil
          core.redraw = true
        end
        local col_w = math.floor(available_w / math.max(1, #self.split_indices))
        local col_idx = common.clamp(math.floor((x - self.position.x) / math.max(1, col_w)) + 1, 1, #self.split_indices)
        local target_sess = self.sessions[self.split_indices[col_idx]]
        local url = self:get_url_at(x, y, target_sess)
        if url then
          self.cursor = "hand"
          core.request_cursor("hand")
        else
          self.cursor = "ibeam"
          core.request_cursor("ibeam")
        end
        return true
      end
    end
  return true
end

function TermView:on_mouse_released(button, x, y)
  if button == "left" then
    self.dragging_selection = false
  end
  return true
end

function TermView:on_mouse_left()
  TermView.super.on_mouse_left(self)
  if self.hovered_btn then
    self.hovered_btn = nil
    core.redraw = true
  end
  self.cursor = "arrow"
  core.request_cursor("arrow")
end

function TermView:on_mouse_wheel(dy, dx)
  local cr = self.plot_canvas_rect
  local mx, my = self._last_mx, self._last_my
  if cr and mx and my and mx >= cr.x and mx <= cr.x + cr.w and my >= cr.y and my <= cr.y + cr.h then
    self.plot_zoom = common.clamp((self.plot_zoom or 1.0) + dy * 0.1, 0.3, 4.0)
    core.redraw = true
    return true
  end
  local s = self:state()
  if s and s.shell and s.shell.is_port_manager then
    local base_s = s.target_scroll_y or s.scroll_y or 0
    s.target_scroll_y = math.max(0, base_s - dy * 45 * SCALE)
    core.redraw = true
    return true
  end

  local lh = style.code_font:get_height() + 2 * SCALE
  local step = math.max(lh * 4, config.mouse_wheel_scroll or (60 * SCALE))
  local base_s = s.target_scroll_y or s.scroll_y or 0
  local target_s = math.max(0, base_s - dy * step)

  -- Clamp scroll using the same content bounds as update()/scroll_to_end()
  local total_lines = s.term and s.term:get_content_height() or (#s.lines + 1)
  local inner = math.max(0, self.size.y - 31 * SCALE)
  local max_scroll = math.max(0, total_lines * lh - inner + 10 * SCALE)
  s.target_scroll_y = math.max(0, math.min(max_scroll, target_s))

  dx = dx or 0
  s.scroll_x = math.max(0, (s.scroll_x or 0) - dx * 40)

  if dy > 0 then
    s.scroll_to_bottom = false
  elseif s.target_scroll_y >= max_scroll - 15 * SCALE then
    s.scroll_to_bottom = true
  else
    s.scroll_to_bottom = false
  end
  core.redraw = true
  return true
end

-- ── Toggle (size-based, like built-in treeview — no node removal needed) ──────
command.add(nil, {
  ["terminal:toggle"] = function()
    if not instance then
      instance = TermView()
    end

    if node_built and (not core.root_view or not core.root_view.root_node:get_node_for_view(instance)) then
      node_built = false
    end

    if not node_built then
      -- First time: insert into node tree via split
      local target = core.root_view:get_active_node_default()
      -- resizable=true makes the top divider draggable by the user
      local new_node = target:split("down", instance, { y = true }, true)
      if new_node then
        new_node.size.y = 0   -- start at 0; update() will animate to target
        instance.size.y = 0
        if instance.size.x == 0 and target and target.size and target.size.x > 0 then
          instance.size.x = target.size.x
        end
      end
      node_built = true
    end

    -- Toggle visibility (size animates to 0 or target_height)
    instance.visible = not instance.visible
    if instance.visible then
      if #instance.sessions == 0 and not instance._pending_first_shell then
        instance._pending_first_shell = shells[1]
      end
      core.set_active_view(instance)
    else
      -- Return focus to editor (never focus core.command_view)
      local target_view = nil
      if core.root_view.get_primary_node then
        local pnode = core.root_view:get_primary_node()
        if pnode and pnode.active_view and pnode.active_view ~= instance and pnode.active_view ~= core.command_view then
          target_view = pnode.active_view
        end
      end
      if not target_view then
        local views = core.root_view.root_node:get_children()
        for _, v in ipairs(views) do
          if v ~= instance and v ~= core.command_view and v.doc then
            target_view = v
            break
          end
        end
      end
      if target_view then
        core.set_active_view(target_view)
      end
    end
    core.redraw = true
  end,

  ["terminal:focus"] = function()
    if not instance or not node_built or not instance.visible then
      command.perform "terminal:toggle"
    end
    if instance and instance.visible then core.set_active_view(instance) end
  end,

  ["terminal:fullscreen"] = function()
    if not instance then instance = TermView() end
    if not node_built then command.perform("terminal:toggle") end
    
    if not instance.visible then
      instance.visible = true
      if #instance.sessions == 0 and not instance._pending_first_shell then
        instance._pending_first_shell = shells[1]
      end
      core.set_active_view(instance)
    end

    instance.is_fullscreen = not instance.is_fullscreen
    if not instance.is_fullscreen then
      instance.target_size = config.terminal.target_height * SCALE
    end
    core.redraw = true
  end,
})

-- Global shortcut for fullscreen
local keymap = require "core.keymap"
keymap.add {
  ["ctrl+shift+`"] = "terminal:fullscreen",
}

keymap.add {
  ["ctrl+`"] = "terminal:toggle",
}



keymap.add {
  ["ctrl+shift+c"] = "terminal:copy",
}

-- Only copy from terminal when terminal is active and has a selection; otherwise let Ctrl+Shift+C perform core:change-project-folder
command.add(
  function()
    return core.active_view == instance
       and instance ~= nil
       and instance.visible
       and instance:state() ~= nil
       and instance:state().selection ~= nil
  end,
  {
    ["terminal:copy"] = function()
      local s = instance:state()
      local sel = s.selection
      local l1, c1, l2, c2 = sort_positions(sel.l1, sel.c1, sel.l2, sel.c2)
      local res = {}
      for i = l1, l2 do
        local txt = ""
        if s.term then
          local row = s.term:get_absolute_line(i)
          if row then
            local chars = {}
            for c = 1, s.term.cols do
              if row[c] then table.insert(chars, row[c].char) end
            end
            txt = table.concat(chars)
            txt = txt:gsub("%s+$", "")
          end
        else
          if i <= #s.lines then
            txt = strip_ansi(s.lines[i].text or "")
          else
            local prompt = get_prompt(s)
            txt = strip_ansi(prompt .. s.input)
          end
        end
        local sc = (i == l1) and c1 or 1
        local ec = (i == l2) and c2 - 1 or #txt
        table.insert(res, txt:sub(sc, ec))
      end
      system.set_clipboard(table.concat(res, "\n"))
    end,
  }
)

-- Bind local commands that only activate when Terminal is focused
command.add(
  function() return core.active_view == instance end,
  {
    ["terminal:return"]    = function() instance:on_key_pressed("return") end,
    ["terminal:backspace"] = function() instance:on_key_pressed("backspace") end,
    ["terminal:interrupt"] = function() instance:on_key_pressed("ctrl+c") end,
    ["terminal:clear"]     = function() instance:on_key_pressed("ctrl+l") end,
    ["terminal:scroll-up"] = function() instance:on_key_pressed("pageup") end,
    ["terminal:scroll-down"] = function() instance:on_key_pressed("pagedown") end,
    ["terminal:history-up"] = function() instance:on_key_pressed("up") end,
    ["terminal:history-down"] = function() instance:on_key_pressed("down") end,
    ["terminal:cursor-left"] = function() instance:on_key_pressed("left") end,
    ["terminal:cursor-right"] = function() instance:on_key_pressed("right") end,
    ["terminal:cursor-home"] = function() instance:on_key_pressed("home") end,
    ["terminal:cursor-end"] = function() instance:on_key_pressed("end") end,
    ["terminal:delete"] = function() instance:on_key_pressed("delete") end,
    ["terminal:paste"] = function()
      local text = system.get_clipboard()
      if text then
        text = text:gsub("\r", "")
        instance:on_text_input(text)
      end
    end,
  }
)

keymap.add {
    ["return"]    = "terminal:return",
    ["backspace"] = "terminal:backspace",
    
    ["ctrl+l"]    = "terminal:clear",
    
    ["shift+insert"] = "terminal:paste",
    ["pageup"]    = "terminal:scroll-up",
    ["pagedown"]  = "terminal:scroll-down",
  ["up"]        = "terminal:history-up",
  ["down"]      = "terminal:history-down",
  ["left"]      = "terminal:cursor-left",
  ["right"]     = "terminal:cursor-right",
  ["home"]      = "terminal:cursor-home",
  ["end"]       = "terminal:cursor-end",
  ["delete"]    = "terminal:delete",
}

-- Hook into core.quit to kill any zombie background processes when Lite-XL exits
local old_quit = core.quit
function core.quit(force)
  if TermView.instances then
    for _, tv in ipairs(TermView.instances) do
      if tv.sessions then
        for _, s in ipairs(tv.sessions) do
          if s.proc then pcall(function() s.proc:kill() end) end
          if s.plots_dir then
            local files = system.list_dir(s.plots_dir)
            if files then
              for _, fn in ipairs(files) do pcall(os.remove, s.plots_dir .. PATHSEP .. fn) end
            end
            pcall(os.remove, s.plots_dir)
          end
        end
      end
    end
  end
  return old_quit(force)
end

-- ── Error Line Marker Extractor ──────────────────────────────────────────────
local DocView = require "core.docview"
local old_draw_line_gutter = DocView.draw_line_gutter
local terminal_errors = {}
local first_error_jumped = false

local old_termview_update = TermView.update
local last_scanned_line = 0
local last_session_ptr = nil

function TermView:update(...)
    if old_termview_update then old_termview_update(self, ...) end
    if not self.visible or (self.size and (self.size.x <= 1 or self.size.y <= 1)) then return end
    local s = self:state()
    if not s then return end

    local now_scroll = system.get_time()
    local real_dt = self._last_scroll_t and (now_scroll - self._last_scroll_t) or (1 / (config.fps or 60))
    self._last_scroll_t = now_scroll

    if s.target_scroll_y ~= nil then
      local next_y, moved = ui_smooth.lerp(s.scroll_y or 0, s.target_scroll_y, real_dt, 22)
      s.scroll_y = next_y
      if moved then
        core.redraw = true
      else
        s.target_scroll_y = nil
      end
    end

    -- Smart auto-scroll re-attach only when settled near bottom (not while scrolling up away from bottom)
    local lh = style.code_font:get_height() + 2 * SCALE
    local out_h = self.size.y - 31 * SCALE
    local total_lines = s.term and s.term:get_content_height() or (s.lines and #s.lines + 1 or 1)
    local max_scroll = math.max(0, total_lines * lh - out_h + 10 * SCALE)
    if s.target_scroll_y == nil and (s.scroll_y or 0) >= max_scroll - 15 * SCALE then
      s.scroll_to_bottom = true
    end

  if last_session_ptr ~= s then
    last_scanned_line = s.lines and #s.lines or 0
    last_session_ptr = s
  end

  -- Throttle error scanning per-session to every 500ms
  local now = system.get_time()
  if now - (s.last_scan_time or 0) < 0.5 then return end
  s.last_scan_time = now

  if s.lines and #s.lines > last_scanned_line then
    local scan_limit = math.min(#s.lines, last_scanned_line + 200)
    for i = last_scanned_line + 1, scan_limit do
      local line_text = s.lines[i].text
      if line_text then
        local file, lnum
        -- 1. Python: File "script.py", line 42
        file, lnum = line_text:match('File "([^"]+)", line (%d+)')
        -- 2. Windows absolute paths (C:\foo\bar.c:42:)
        if not file then file, lnum = line_text:match('([%a]:\\[^:]+%.%w+):(%d+):') end
        -- 3. Generic (C/C++, Rust, Lua, Go, Ruby): src/main.c:42:5: error:
        if not file then file, lnum = line_text:match('([%w%._/\\-]+%.%w+):(%d+):') end
        -- 4. Node.js stack trace with Windows path
        if not file then file, lnum = line_text:match('%(([%a]:\\[^:]+%.%w+):(%d+):%d+%)') end
        -- 5. Node.js stack trace generic
        if not file then file, lnum = line_text:match('%(([%w%._/\\-]+%.%w+):(%d+):%d+%)') end
        -- 6. Java stack trace
        if not file then file, lnum = line_text:match('at .*%(([%w%._/\\-]+%.java):(%d+)%)') end
        -- 7. C# stack trace
        if not file then file, lnum = line_text:match('in ([%w%._/\\-]+%.cs):line (%d+)') end

        if file and lnum then
          lnum = tonumber(lnum)
          local abs = system.absolute_path(file)
          if not abs then
            local full = core.project_dir .. PATHSEP .. file
            local info = system.get_file_info(full)
            if info then abs = full end
          end
          if abs then
            terminal_errors[abs] = terminal_errors[abs] or {}
            terminal_errors[abs][lnum] = true
            core.redraw = true
          end
        end
      end
    end
    last_scanned_line = #s.lines
  end
end

local old_termview_run = TermView.run
function TermView:run(cmd, ...)
  terminal_errors = {}
  first_error_jumped = false
  return old_termview_run(self, cmd, ...)
end

function DocView:draw_line_gutter(line, x, y, width)
  local res = old_draw_line_gutter(self, line, x, y, width)
  local abs = self.doc.abs_filename
  if abs and terminal_errors[abs] and terminal_errors[abs][line] then
    local color = style.error or _COLOR_CACHE_0
    local icon = "" -- Warning/Error icon in Nerd Font
    -- Draw next to the line number
    renderer.draw_text(style.icon_font, icon, x + math.max(0, width - 15 * SCALE), y, color)
  end
  return res
end

local Node = require("core.node")

local old_node_draw_tabs_term = Node.draw_tabs
function Node:draw_tabs(...)
  if self.active_view and self.active_view.is and self.active_view:is(TermView) and #self.views == 1 then
    return
  end
  return old_node_draw_tabs_term(self, ...)
end

if Node.get_tab_height then
  local old_node_get_tab_height_term = Node.get_tab_height
  function Node:get_tab_height(...)
    if self.active_view and self.active_view.is and self.active_view:is(TermView) and #self.views == 1 then
      return 0
    end
    return old_node_get_tab_height_term(self, ...)
  end
else
  function TermView:get_tab_height()
    return 0
  end
end

return {
  TermView = TermView,
  get_instance = function() return instance end,
  detect_python_venv = detect_python_venv,
  build_shell_init_cmd = build_shell_init_cmd,
  build_venv_activate_cmd = build_venv_activate_cmd,
  get_shell_family = get_shell_family,
  to_posix_path = to_posix_path,
  is_venv_create_cmd = is_venv_create_cmd,
}
