
-- [AUTO-GENERATED CACHED COLORS FOR GC OPTIMIZATION]
local _COLOR_CACHE_0 = { 255, 255, 255, 255 }
local _COLOR_CACHE_1 = { 160, 160, 170, 255 }
local _COLOR_CACHE_2 = { 25, 25, 30, 240 }
-- mod-version:3
-- Auto-Healer plugin: Intercepts editor errors and delegates them to the Antigravity AI sidebar.
-- Also detects specific known failure patterns (e.g. agy CLI not set up) and auto-heals them.
-- Extended: Aware of AI Plugin Gen pipeline — calls _G.ai_plugin_gen_resume_fn after fixing plugin errors.

local core    = require "core"
local config = require "core.config"
local command = require "core.command"
local process = require "process"
local system  = require "system"
local style   = require "core.style"

-- ── Visual Overlay State ──────────────────────────────────────────────────────
if global then
  global {
    auto_healer_toast = {
      active = false,
      start_time = 0,
      error_msg = ""
    },
    ai_plugin_gen_resume_fn = false,
  }
else
  rawset(_G, "auto_healer_toast", {
    active = false,
    start_time = 0,
    error_msg = ""
  })
  rawset(_G, "ai_plugin_gen_resume_fn", false)
end

local function show_healer_toast(msg)
  _G.auto_healer_toast.active = true
  _G.auto_healer_toast.start_time = system.get_time()
  -- Clean up newlines for a single-line preview
  local clean = msg:gsub("\n", " ")
  _G.auto_healer_toast.error_msg = clean:sub(1, 60) .. (#clean > 60 and "..." or "")
end

-- Intercept mouse clicks, hover, and scroll on the toast to prevent transparent bleed-through
local RootView = require "core.rootview"
local function point_in_healer_toast(px, py)
  if not (_G.auto_healer_toast and _G.auto_healer_toast.active and core.root_view and core.root_view.size) then
    return false
  end
  local w = 550 * SCALE
  local h = 80 * SCALE
  local x = (core.root_view.size.x - w) / 2
  local y = core.root_view.size.y - h - 50 * SCALE
  return px >= x and px <= x + w and py >= y and py <= y + h
end

local old_root_on_mouse_pressed = RootView.on_mouse_pressed
function RootView:on_mouse_pressed(button, px, py, clicks)
  if point_in_healer_toast(px, py) then
    if button == "left" then
      _G.auto_healer_toast.active = false
      core.redraw = true
    end
    return true
  end
  return old_root_on_mouse_pressed(self, button, px, py, clicks)
end

local old_root_on_mouse_moved = RootView.on_mouse_moved
function RootView:on_mouse_moved(px, py, dx, dy)
  if point_in_healer_toast(px, py) then
    self.mouse.x, self.mouse.y = px, py
    core.request_cursor("hand")
    return true
  end
  return old_root_on_mouse_moved(self, px, py, dx, dy)
end

local old_root_on_mouse_wheel = RootView.on_mouse_wheel
function RootView:on_mouse_wheel(...)
  if point_in_healer_toast(self.mouse.x, self.mouse.y) then
    return true
  end
  return old_root_on_mouse_wheel(self, ...)
end

local old_root_draw = RootView.draw
local last_toast_redraw = 0
local _HEALER_SPIN_CHARS = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }
local _HEALER_PULSE_COL = { 180, 100, 255, 255 }
function RootView:draw()
  old_root_draw(self)
  
  if _G.auto_healer_toast.active then
    local t = system.get_time()
    local elapsed = t - _G.auto_healer_toast.start_time
    
    -- Auto-hide after 20 seconds to prevent getting stuck
    if elapsed > 20 then
      _G.auto_healer_toast.active = false
      return
    end

    local font = style.font
    local w = 550 * SCALE
    local h = 80 * SCALE
    local x = (self.size.x - w) / 2
    local y = self.size.y - h - 50 * SCALE -- Bottom center

    -- Draw main background (dark glass)
    renderer.draw_rect(x, y, w, h, _COLOR_CACHE_2)

    -- Pulse effect for the border (reusing table to avoid per-frame allocs)
    local pulse = (math.sin(t * 4) + 1) / 2
    _HEALER_PULSE_COL[1] = 180 + 75 * pulse
    _HEALER_PULSE_COL[2] = 100 + 50 * pulse
    local border = 2 * SCALE
    renderer.draw_rect(x, y, w, border, _HEALER_PULSE_COL)
    renderer.draw_rect(x, y + h - border, w, border, _HEALER_PULSE_COL)
    renderer.draw_rect(x, y, border, h, _HEALER_PULSE_COL)
    renderer.draw_rect(x + w - border, y, border, h, _HEALER_PULSE_COL)

    -- Close indicator [x]
    renderer.draw_text(font, "✕", x + w - 24 * SCALE, y + 12 * SCALE, _COLOR_CACHE_1)

    -- Spinner
    local spin_idx = (math.floor(t * 12) % #_HEALER_SPIN_CHARS) + 1
    renderer.draw_text(font, _HEALER_SPIN_CHARS[spin_idx], x + 15 * SCALE, y + 15 * SCALE, _HEALER_PULSE_COL)
    
    -- Title
    local title_font = style.big_font or font
    renderer.draw_text(title_font, "AI Auto-Healer Working", x + 40 * SCALE, y + 15 * SCALE, _COLOR_CACHE_0)
    
    -- Error preview (muted)
    renderer.draw_text(font, _G.auto_healer_toast.error_msg, x + 15 * SCALE, y + 42 * SCALE, _COLOR_CACHE_1)

    -- Fake progress bar (asymptotic to 99%)
    local progress = 0.99 * (1 - math.exp(-elapsed / 4))
    local bar_w = (w - 30 * SCALE) * progress
    renderer.draw_rect(x + 15 * SCALE, y + 65 * SCALE, bar_w, 4 * SCALE, _HEALER_PULSE_COL)
    
    -- Draw % text
    local fixed_pct = math.floor(progress * 100)
    local flawed_pct = 100 - fixed_pct
    local pct_text = string.format("%d%% Fixed | %d%% Flawed", fixed_pct, flawed_pct)
    local pct_w = font:get_width(pct_text)
    renderer.draw_text(font, pct_text, x + w - 15 * SCALE - pct_w, y + 15 * SCALE, _HEALER_PULSE_COL)

    -- Throttle redraw to ~15 FPS instead of spinning on every frame
    if t - last_toast_redraw >= 0.066 then
      last_toast_redraw = t
      core.redraw = true
    end
  end
end

-- ── Shared helper ─────────────────────────────────────────────────────────────
local function agy_path()
  return config.antigravity and config.antigravity.cli or "agy"
end

local function run_headless(prompt)
  local p = process.start({ agy_path(), "-p", prompt, "--dangerously-skip-permissions" }, {
    stdin = process.REDIRECT_DISCARD,
    stdout = process.REDIRECT_PIPE,
    stderr = process.REDIRECT_PIPE,
  })
  if not p then return end
  local doc = core.open_doc()
  doc.filename = "Auto-Heal Report.md"
  core.add_thread(function()
    while true do
      local out = p:read_stdout(2048) or ""
      local err = p:read_stderr(2048) or ""
      if #out > 0 or #err > 0 then
        doc:insert(doc:get_selection(), out .. err)
      end
      if p:returncode() ~= nil then break end
      coroutine.yield(0.1)
    end
  end)
end

-- ── Command Palette approval shortcut ────────────────────────────────────────
command.add(nil, {
  ["auto-healer:approve-fix"] = function()
    core.log("[Auto-Healer] Approval sent to AI.")
    if _G.auto_healer_toast then _G.auto_healer_toast.active = false end
    command.perform("antigravity:submit", "Yes, I agree with this fix. Please apply it now.")
  end,

  ["auto-healer:scan-workspace"] = function()
    core.log("[Auto-Healer] Initiating workspace scan...")
    show_healer_toast("Auto-Healer is analyzing the workspace for issues.")
    command.perform("antigravity:submit", "Scan the entire project workspace for hidden bugs, inconsistencies, and issues that could cause it to hang or become non-responsive. Provide a report and prioritize fixing them.")
  end,

  -- Manual trigger to run 'agy install' via integrated terminal
  ["auto-healer:run-agy-install"] = function()
    core.log("[Auto-Healer] Running 'agy install' in the background terminal...")
    command.perform("toggle-terminal:open")
    core.add_thread(function()
      coroutine.yield(0.3)
      command.perform("toggle-terminal:run", "agy install")
    end)
  end,

  ["auto-healer:resume-plugin-gen"] = function()
    local resume_fn = rawget(_G, "ai_plugin_gen_resume_fn")
    if type(resume_fn) == "function" then
      core.log("[Auto-Healer] Resuming AI Plugin Generator pipeline...")
      rawset(_G, "ai_plugin_gen_resume_fn", false)
      resume_fn()
    else
      core.log("[Auto-Healer] No plugin generation pipeline to resume.")
    end
  end,
})

-- ── Known pattern detector ────────────────────────────────────────────────────
-- Detects specific well-understood failure messages and provides targeted fixes
-- instead of sending them to the generic AI healer.
local KNOWN_PATTERNS = {
  {
    match   = "No such file or directory",
    title   = "Codespace Archive Missing",
    message = "Remote archive missing — re-running prepare_remote_archive()",
    command = nil,
    cmd_label = nil,
    auto_retry = { once = true, action = "prepare_remote_archive" },
  },
  {
    match   = "%[Antigravity%] CLI timed out",
    title   = "Antigravity CLI Timeout",
    message = "The Antigravity CLI timed out after 5 minutes with zero output.\n"
           .. "Most likely causes:\n"
           .. "  1. The AI model is taking too long to generate a response.\n"
           .. "  2. The Antigravity CLI has not been set up yet.\n\n"
           .. "If you suspect it's a setup issue, you can try running `agy install`.\n"
           .. "Options:\n"
           .. "  1. Run 'Auto-Healer: Run agy install' from the Command Palette.\n"
           .. "  2. OR open a terminal and run:  agy install\n\n"
           .. "After setup, reload Lite-XL (Ctrl+Shift+R) and try again.",
    command = "auto-healer:run-agy-install",
    cmd_label = "Run agy install now",
  },
  {
    match   = "Failed to tar remote files",
    title   = "Codespace SSH Tar Failed",
    message = "The remote tar command failed. Common causes:\n"
           .. "  1. The codespace is still waking up — wait 30s and reconnect.\n"
           .. "  2. The `gh` CLI SSH RPC failed (ArgumentNullException) — this is\n"
           .. "     a known gh CLI bug on Windows with single-quoted shell commands.\n"
           .. "  3. The remote_dir path is wrong or the codespace has no /workspaces.\n"
           .. "Fix: Open the Codespaces modal, disconnect, and reconnect.",
    command = nil,
    cmd_label = nil,
  },
  {
    match   = "Failed to download workspace",
    title   = "Codespace Download Failed",
    message = "Could not copy the tar archive from the remote codespace.\n"
           .. "Check your network connection and that `gh cs cp` is available.\n"
           .. "Run `gh cs list` in a terminal to verify the codespace is Available.",
    command = nil,
    cmd_label = nil,
  },
  {
    match   = "Failed to sync .* to Codespace",
    title   = "Codespace File Sync Failed",
    message = "A file save could not be synced to the remote codespace.\n"
           .. "The local shadow copy is up-to-date but the remote is behind.\n"
           .. "Reconnect the codespace to force a full re-sync.",
    command = nil,
    cmd_label = nil,
  },
  {
    match   = "%[AI Plugin Gen%]",
    title   = "AI Plugin Generator Error",
    message = "The AI Plugin Generator encountered an error during plugin creation.\n"
           .. "The auto-healer will attempt to diagnose and fix the issue.\n"
           .. "Once fixed, generation will resume automatically via _G.ai_plugin_gen_resume_fn().",
    command = "auto-healer:resume-plugin-gen",
    cmd_label = "Resume plugin generation",
    on_healed = function()
      -- After healer fixes the issue, resume the plugin gen pipeline
      local resume_fn = rawget(_G, "ai_plugin_gen_resume_fn")
      if type(resume_fn) == "function" then
        core.log("[Auto-Healer] Resuming AI Plugin Gen pipeline...")
        rawset(_G, "ai_plugin_gen_resume_fn", false)
        resume_fn()
      end
    end,
  },
}

local function check_known_patterns(err_str)
  for _, p in ipairs(KNOWN_PATTERNS) do
    if p.plain then
      if err_str:find(p.match, 1, true) then
        return p
      end
    else
      if err_str:find(p.match) then
        return p
      end
    end
  end
  return nil
end

-- ── 1. Hook handled errors ────────────────────────────────────────────────────

local recent_errors = {}
local function is_duplicate(err_str)
  local t = system.get_time()
  if recent_errors[err_str] and (t - recent_errors[err_str] < 300) then
    return true
  end
  recent_errors[err_str] = t
  return false
end

local old_error = core.error
local _healer_in_error = false

function core.error(fmt, ...)
  if _healer_in_error then
    return old_error(fmt, ...)
  end
  _healer_in_error = true

  local ok, ret = pcall(old_error, fmt, ...)
  if not ok then
    core.log_quiet("Suppressed old_error crash (likely missing statusview): %s", tostring(ret))
  end
  
  -- Handle clock skew (Group E.4)
  if type(fmt) == "string" and (fmt:find("token expired") or fmt:find("gh auth status")) then
    if os.time() < 1767225600 then -- 2026-01-01
      core.warn("System clock skew detected! Please fix your clock.")
    end
  end

  local err_str
  if type(fmt) == "string" and select("#", ...) > 0 then
    -- Catch cases where the format fails (e.g. invalid format string)
    local ok, res = pcall(string.format, fmt, ...)
    err_str = ok and res or tostring(fmt)
  else
    err_str = tostring(fmt)
  end

  -- Prevent infinite loops and ignore non-critical warnings
    -- (these checks are BEFORE debug.traceback to avoid expensive stack walks on benign errors)
    
    -- Comprehensive filter for network, server, and expected operational errors that aren't Lua bugs
    local ignore_list = {
      -- Network & Database Connection Failures
      "ECONNREFUSED", "ECONNRESET", "ETIMEDOUT", "EHOSTUNREACH", "ENOTFOUND", 
      "%[MongoDB%]", "MongoNetworkError",
      
      -- Language Server Protocol (LSP) crashes or timeouts
      "%[LSP%]", "LSP server", "Language server",
      
      -- Generic Network / Sockets
      "Network error", "Connection refused", "Connection reset by peer", "timeout",
      
      -- Missing Executables / Command Line Tool failures
      "command not found", "is not recognized as an internal or external command",
      "No such file or directory", "ENOENT",
      
      -- Permissions
      "Permission denied", "EACCES", "EPERM",
      
      -- Git / External Tool outputs
      "fatal: not a git repository",
      
      -- Safe / Benign Warnings & User Action Validation Errors
      "Too many files in project directory",
      "is a folder",
      "Cannot open",
      "File already exists",
      "already exists",
      "Unsaved changes",
      "Invalid regex",
      "Invalid pattern",
      "No file name",
      "Discard changes",
      "File not found",
      "Cannot rename",
      "Cannot remove",
      "Cannot delete",
      "No selection",
      "No text selected"
    }
    for _, pattern in ipairs(ignore_list) do
      if err_str:find(pattern) then
        _healer_in_error = false
        return ret
      end
    end

    if err_str:find("antigravity") and not err_str:find("%[Antigravity%]") then _healer_in_error = false; return ret end
    if err_str:find("auto_healer") then _healer_in_error = false; return ret end
    if is_duplicate(err_str) then _healer_in_error = false; return ret end
    if err_str:find("%[AI Visualizer%]")
       or err_str:find("Rate limit")
       or err_str:find("Filesystem is too slow")
       or err_str:find("Request too large")
       or err_str:find("Invalid JSON")
       or err_str:find("Groq error") then
      _healer_in_error = false
      return ret
    end

    local trace = debug.traceback("", 2)

    -- Ignore command palette validation errors (user entered bad/invalid argument)
    if trace and (trace:find("commandview.lua") and trace:find("'validate'")) then
      _healer_in_error = false
      return ret
    end

  core.add_thread(function()
    coroutine.yield(0.1)

    -- ── Check for known fixable patterns first ──────────────────────────────
    local known = check_known_patterns(err_str)
    if known then
      show_healer_toast(known.message)
      core.log("[Auto-Healer] Known issue: %s", known.title)
      core.log("[Auto-Healer] %s", known.message)
      if known.command then
        core.log("[Auto-Healer] To fix: run '%s' from the Command Palette.", known.command)
        core.command_view:enter("[Auto-Healer] " .. known.title .. " — run '" .. known.cmd_label .. "'? (y/n)", {
          submit = function(text)
            if text:lower() == "y" or text:lower() == "yes" then
              command.perform(known.command)
            end
          end
        })
      end
      return
    end

    -- ── Generic AI healer for unknown errors ────────────────────────────────
    local prompt = string.format(
      "Activate skill `lite_xl_healer`! The editor just caught a handled Lua error:\n\n```\n%s\n%s\n```\n\nPlease analyze this and APPLY THE FIX IMMEDIATELY using replace_file_content or multi_replace_file_content. DO NOT wait for my permission.",
      err_str, trace
    )

    core.log("[Auto-Healer] Caught error: %s", err_str)
    core.log("[Auto-Healer] Delegating to AI Sidebar to auto-fix...")

    show_healer_toast(err_str)

    local success = command.perform("antigravity:submit", prompt)
    if not success then
      core.log_quiet("[Auto-Healer] AI Sidebar unavailable for auto-fix.")
    end
  end)
  _healer_in_error = false
  return ret
end

-- ── 2. Hook fatal errors ──────────────────────────────────────────────────────
local old_on_error = core.on_error
function core.on_error(err)
  local trace = debug.traceback(tostring(err), 2)
  local fp = io.open(USERDIR .. "/auto_heal_pending.txt", "w")
  if fp then
    fp:write(tostring(err) .. "\n" .. trace)
    fp:close()
  end
  old_on_error(err)
end

-- ── 3. On boot, heal fatal crash from previous session ───────────────────────
core.add_thread(function()
  local path = USERDIR .. "/auto_heal_pending.txt"
  local fp = io.open(path, "r")
  if fp then
    local err_text = fp:read("*a")
    fp:close()
    os.remove(path)

    if err_text:find("Filesystem is too slow")
       or err_text:find("project files will not be indexed")
       or err_text:find("Rate limit")
       or err_text:find("Groq error")
       or err_text:find("Request too large") then
      return
    end

    local prompt = string.format(
      "Activate skill `lite_xl_healer`! The editor CRASHED in my last session with this fatal error:\n\n```\n%s\n```\n\n**Note to AI**: This crash happened in the PREVIOUS session. If you have already deployed a fix that resolves this, simply explain that to me so we don't get confused. Otherwise, please analyze this and APPLY THE FIX IMMEDIATELY. DO NOT wait for my permission.",
      err_text
    )

    core.log("[Auto-Healer] Found fatal crash from previous session.")
    core.log("[Auto-Healer] Delegating to AI Sidebar to auto-fix...")

    command.perform("antigravity:submit", prompt)
  end
end)