-- mod-version:3
-- plugins/notifications.lua — Unified Task Completion Notification Service for Lite XL
-- Delivers animated in-editor floating toasts, statusbar notification bell + history drawer,
-- optional subtle sound chimes, and non-blocking Windows desktop alerts when unfocused.

local core      = require "core"
local common    = require "core.common"
local command   = require "core.command"
local config    = require "core.config"
local style     = require "core.style"
local system    = require "system"
local renderer  = require "renderer"
local process   = require "process"
local RootView  = require "core.rootview"
local StatusView = require "core.statusview"

-- ── Configuration Defaults ───────────────────────────────────────────────────
config.notifications = config.notifications or {}
local function cfg_default(k, v)
  if config.notifications[k] == nil then config.notifications[k] = v end
end
cfg_default("enabled", true)
cfg_default("min_duration_sec", 5)
cfg_default("notify_ai", true)
cfg_default("notify_terminal", true)
cfg_default("notify_background", true)
cfg_default("desktop_when_unfocused", true)
cfg_default("play_sound", false)
cfg_default("toast_duration_sec", 4.8)
cfg_default("smart_dedup", true)
cfg_default("smart_hints", true)
cfg_default("dnd_allow_errors", true)
cfg_default("persist_history", true)
cfg_default("smart_suppress_focused", false)

local Notifications = {
  active       = {},   -- currently visible toasts (max 3 stacked)
  history      = {},   -- ring buffer (max 40 entries, newest first)
  unread       = 0,
  show_drawer  = false,
  drawer_scroll = 0,
  drawer_filter = "all", -- "all" | "error" | "ai" | "terminal" | "background"
  dnd_enabled  = false,
  dnd_until    = nil,    -- os.time() expiry for timed snooze
  _source_burst = {},    -- source -> { times = {}, extra = 0 }
  _bell_rect   = nil,
  _drawer_rect = nil,
  _drawer_btns = {},
  _hover_id    = nil,
  _hover_act   = nil,
  _next_id     = 0,
  _last_desktop_t = 0,
  unread_has_error = false,
  _hist_dirty  = false,
}

local MAX_ACTIVE      = 3
local MAX_HISTORY     = 40
local DEDUP_ACTIVE_S  = 25.0
local DEDUP_HIST_S    = 45.0
local BURST_WINDOW_S  = 12.0
local BURST_THRESHOLD = 4
local HISTORY_PATH    = USERDIR .. PATHSEP .. "notifications_history.json"

local KIND_LABELS = {
  success = "DONE",
  error   = "FAIL",
  warn    = "WARN",
  info    = "INFO",
}

local function get_kind_color(kind)
  if kind == "success" then
    return style.good or { 80, 210, 130, 255 }
  elseif kind == "error" then
    return style.error or { 235, 85, 85, 255 }
  elseif kind == "warn" then
    return style.warn or { 240, 185, 65, 255 }
  end
  return style.accent or { 100, 175, 255, 255 }
end

local function format_duration(sec)
  if type(sec) ~= "number" or sec < 0 then return nil end
  if sec < 60 then
    return string.format("%.1fs", sec)
  end
  local mins = math.floor(sec / 60)
  local rem = math.floor(sec % 60)
  return string.format("%dm %02ds", mins, rem)
end

local function wrap_lines(font, text, max_w, max_lines)
  local lines = {}
  local clean = tostring(text or ""):gsub("[\r\n]+", " "):gsub("%s+", " "):match("^%s*(.-)%s*$") or ""
  if clean == "" then return lines end
  local cur = ""
  for word in clean:gmatch("%S+") do
    local candidate = (cur == "") and word or (cur .. " " .. word)
    if font:get_width(candidate) <= max_w then
      cur = candidate
    else
      if cur ~= "" then
        lines[#lines + 1] = cur
        if max_lines and #lines >= max_lines then
          local tail = lines[#lines]
          while #tail > 4 and font:get_width(tail .. "...") > max_w do
            tail = tail:sub(1, -2)
          end
          lines[#lines] = tail .. "..."
          return lines
        end
        cur = word
      else
        -- Single very long token
        local sub = word
        while #sub > 4 and font:get_width(sub .. "...") > max_w do
          sub = sub:sub(1, -2)
        end
        lines[#lines + 1] = sub .. (#sub < #word and "..." or "")
        cur = ""
      end
    end
  end
  if cur ~= "" and (not max_lines or #lines < max_lines) then
    lines[#lines + 1] = cur
  end
  return lines
end

-- ── Native Windows Balloon Alert & Chime (Async, Non-blocking) ───────────────
local function fire_desktop_alert(title, message, kind, also_sound)
  if PLATFORM ~= "Windows" then return end
  local now = system.get_time()
  local min_gap = (kind == "error") and 0.35 or 1.2
  if now - Notifications._last_desktop_t < min_gap then
    return
  end
  Notifications._last_desktop_t = now

  local t = tostring(title or "Lite XL"):gsub("'", "''"):gsub("[\r\n]+", " "):sub(1, 90)
  local m = tostring(message or "Task completed."):gsub("'", "''"):gsub("[\r\n]+", " "):sub(1, 200)
  local icon = (kind == "error") and "Error" or ((kind == "warn") and "Warning" or "Info")
  local sound_stmt = ""
  if also_sound then
    if kind == "error" then
      sound_stmt = "[System.Media.SystemSounds]::Hand.Play(); "
    else
      sound_stmt = "[System.Media.SystemSounds]::Asterisk.Play(); "
    end
  end

  local ps_script = table.concat({
    "Add-Type -AssemblyName System.Windows.Forms,System.Drawing -ErrorAction SilentlyContinue;",
    sound_stmt,
    "$n=New-Object System.Windows.Forms.NotifyIcon;",
    "$n.Icon=[System.Drawing.SystemIcons]::Application;",
    "$n.BalloonTipIcon='" .. icon .. "';",
    "$n.BalloonTipTitle='" .. t .. "';",
    "$n.BalloonTipText='" .. m .. "';",
    "$n.Visible=$true;",
    "$n.ShowBalloonTip(4000);",
    "Start-Sleep -Milliseconds 4200;",
    "$n.Dispose()"
  }, " ")

  pcall(process.start, {
    "powershell.exe", "-NoProfile", "-WindowStyle", "Hidden", "-Command", ps_script
  }, {
    stdin = process.REDIRECT_DISCARD,
    stdout = process.REDIRECT_DISCARD,
    stderr = process.REDIRECT_DISCARD,
  })
end

local function fire_sound_only(kind)
  if PLATFORM ~= "Windows" then return end
  local sound_expr = (kind == "error")
    and "[System.Media.SystemSounds]::Hand.Play()"
    or "[System.Media.SystemSounds]::Asterisk.Play()"
  pcall(process.start, {
    "powershell.exe", "-NoProfile", "-WindowStyle", "Hidden", "-Command",
    "Add-Type -AssemblyName System.Drawing; " .. sound_expr
  }, {
    stdin = process.REDIRECT_DISCARD,
    stdout = process.REDIRECT_DISCARD,
    stderr = process.REDIRECT_DISCARD,
  })
end

local function get_json()
  local ok, j = pcall(require, "plugins.lsp.json")
  if ok and type(j) == "table" and j.encode and j.decode then return j end
  return nil
end

local function normalize_for_dedup(txt)
  return tostring(txt or "")
    :lower()
    :gsub("%d+%.?%d*%s*s%f[%A]", "")     -- strip durations like "5.2s"
    :gsub("%d%d:%d%d:%d%d", "")          -- strip timestamps
    :gsub("line%s+%d+", "line N")        -- group same error across line tweaks
    :gsub("code%s+%d+", "code N")        -- keep exit codes grouped when identical
    :gsub("0x%x+", "0xH")
    :gsub("%s+", " ")
    :match("^%s*(.-)%s*$") or ""
end

local function infer_category(opts)
  if opts.category and opts.category ~= "" then return opts.category end
  local src = tostring(opts.source or ""):lower()
  if src:find("ai") or src:find("branch") or src:find("agent") then return "ai" end
  if src:find("term") or src:find("shell") or src:find("cmd") or src:find("powershell") or src:find("bash") then return "terminal" end
  return "background"
end

local HINT_RULES = {
  { pats = { "429", "at capacity", "rate limit", "rate_limit", "concurrency" }, priority = "high",
    hint = "Rate/concurrency limit hit — switch model or wait ~30s before retrying." },
  { pats = { "401", "403", "unauthorized", "authentication", "invalid api key", "missing_api_key" }, priority = "critical",
    hint = "Check your API key or sign-in credentials." },
  { pats = { "speechconfig", "generation_config" }, priority = "high",
    hint = "Incompatible Gemini model config — switch to a standard chat model." },
  { pats = { "stream_stall", "no streaming chunk", "timed out", "timeout" }, priority = "high",
    hint = "Connection stalled — retry or pick a faster model/endpoint." },
  { pats = { "econnrefused", "connection refused", "cannot connect", "failed to connect" }, priority = "high",
    hint = "Target server/service looks stopped — start it and retry." },
  { pats = { "modulenotfounderror", "no module named" }, priority = "high",
    hint = "Missing Python package — install it in the active environment." },
  { pats = { "enoent", "not recognized as an internal", "command not found", "file not found" }, priority = "high",
    hint = "Check the file path or verify the executable is on PATH." },
  { pats = { "permission denied", "access is denied", "eacces" }, priority = "critical",
    hint = "Check file permissions or close any process locking the file." },
  { pats = { "syntaxerror", "syntax error", "traceback", "fatal" }, priority = "critical",
    hint = "Open the output/file to inspect the exact failing line." },
}

local function classify_notification(opts, kind)
  local combined = (tostring(opts.title or "") .. " " .. tostring(opts.message or "")):lower()
  local priority = opts.priority
  local hint = opts.hint

  if not priority then
    if kind == "error" then priority = "high"
    elseif kind == "warn" then priority = "normal"
    elseif kind == "success" then priority = "normal"
    else priority = "low" end
  end

  if config.notifications.smart_hints ~= false and (kind == "error" or kind == "warn") then
    for _, rule in ipairs(HINT_RULES) do
      for _, pat in ipairs(rule.pats) do
        if combined:find(pat, 1, true) then
          if not hint then hint = rule.hint end
          if rule.priority == "critical" and priority ~= "critical" then
            priority = "critical"
          end
          return priority, hint
        end
      end
    end
  end

  return priority, hint
end

function Notifications.is_dnd_active()
  if not Notifications.dnd_enabled then return false end
  if Notifications.dnd_until and os.time() >= Notifications.dnd_until then
    Notifications.dnd_enabled = false
    Notifications.dnd_until = nil
    return false
  end
  return true
end

function Notifications.set_dnd(mode)
  if mode == false or mode == 0 or mode == "off" then
    Notifications.dnd_enabled = false
    Notifications.dnd_until = nil
  elseif type(mode) == "number" and mode > 0 then
    Notifications.dnd_enabled = true
    Notifications.dnd_until = os.time() + math.floor(mode * 60)
  else
    Notifications.dnd_enabled = true
    Notifications.dnd_until = nil
  end
  core.redraw = true
  return Notifications.is_dnd_active()
end

function Notifications.toggle_dnd()
  if Notifications.is_dnd_active() then
    Notifications.set_dnd(false)
    core.log("[Notifications] Do Not Disturb: OFF")
  else
    Notifications.set_dnd(true)
    core.log("[Notifications] Do Not Disturb: ON%s", config.notifications.dnd_allow_errors ~= false and " (errors still alert)" or "")
  end
end

function Notifications.save_history()
  if not config.notifications.persist_history or not Notifications._hist_dirty then return false end
  local j = get_json()
  if not j then return false end
  local out = {}
  for i = 1, math.min(MAX_HISTORY, #Notifications.history) do
    local h = Notifications.history[i]
    out[#out + 1] = {
      title    = h.title,
      message  = h.message,
      kind     = h.kind,
      priority = h.priority,
      hint     = h.hint,
      source   = h.source,
      category = h.category,
      elapsed  = h.elapsed,
      ts_str   = h.ts_str,
      count    = h.count or 1,
    }
  end
  local ok, enc = pcall(j.encode, out)
  if not ok or not enc then return false end
  local tmp = HISTORY_PATH .. ".tmp"
  local fp = io.open(tmp, "w")
  if not fp then return false end
  fp:write(enc)
  fp:close()
  os.remove(HISTORY_PATH)
  if not os.rename(tmp, HISTORY_PATH) then
    pcall(os.remove, tmp)
    return false
  end
  Notifications._hist_dirty = false
  return true
end

local function load_history()
  if not config.notifications.persist_history then return end
  local j = get_json()
  if not j then return end
  local fp = io.open(HISTORY_PATH, "r")
  if not fp then return end
  local raw = fp:read("*a")
  fp:close()
  if not raw or #raw < 2 then return end
  local ok, list = pcall(j.decode, raw)
  if ok and type(list) == "table" then
    for i = 1, math.min(MAX_HISTORY, #list) do
      local h = list[i]
      if type(h) == "table" and h.title then
        Notifications._next_id = Notifications._next_id + 1
        table.insert(Notifications.history, {
          id       = Notifications._next_id,
          title    = tostring(h.title),
          message  = tostring(h.message or ""),
          kind     = h.kind or "info",
          priority = h.priority or "normal",
          hint     = h.hint,
          source   = h.source,
          category = h.category or "background",
          elapsed  = h.elapsed,
          ts_str   = h.ts_str or "",
          count    = tonumber(h.count) or 1,
          epoch    = 0,
        })
      end
    end
  end
end

local function should_throttle_source_burst(source, kind, now)
  if kind == "error" or not source or source == "" then return false, 0 end
  local b = Notifications._source_burst[source]
  if not b then
    b = { times = {}, extra = 0 }
    Notifications._source_burst[source] = b
  end
  local kept = {}
  for _, ts in ipairs(b.times) do
    if (now - ts) <= BURST_WINDOW_S then kept[#kept + 1] = ts end
  end
  kept[#kept + 1] = now
  b.times = kept
  if #kept > BURST_THRESHOLD then
    b.extra = (b.extra or 0) + 1
    return true, b.extra
  end
  b.extra = 0
  return false, 0
end

local function find_dedup_entry(list, dedup_key, now, max_age_s)
  for i = 1, math.min(10, #list) do
    local e = list[i]
    if e.dedup_key == dedup_key and (now - (e.last_at or e.created_at or 0)) <= max_age_s then
      return e, i
    end
  end
  return nil, nil
end

-- ── Public Push API ──────────────────────────────────────────────────────────
function Notifications.push(opts)
  if not config.notifications.enabled then return nil end
  opts = opts or {}

  local now = system.get_time()
  local kind = opts.kind or "info"
  local source = opts.source and tostring(opts.source) or nil
  local category = infer_category(opts)
  local title = tostring(opts.title or "Task Complete")
  local message = tostring(opts.message or "")
  local dur_str = format_duration(opts.elapsed)
  local priority, hint = classify_notification(opts, kind)
  local is_err = (kind == "error" or priority == "critical" or priority == "high")

  local base_ttl = tonumber(config.notifications.toast_duration_sec) or 4.8
  local eff_ttl = tonumber(opts.ttl) or ((priority == "critical") and math.max(base_ttl, 10.0) or ((kind == "error") and math.max(base_ttl, 8.0) or base_ttl))

  local dedup_key = opts.dedup_key or (
    (source or "") .. "|" .. kind .. "|" .. normalize_for_dedup(title) .. "|" .. normalize_for_dedup(message)
  )

  -- Smart DND / Focus suppression
  local dnd_on = Notifications.is_dnd_active()
  local dnd_suppress = dnd_on and not (is_err and config.notifications.dnd_allow_errors ~= false)

  -- Optional focus suppression for non-error tasks when user is actively focused on the window
  local unfocused = not (system.window_has_focus and system.window_has_focus())
  if not unfocused and not is_err and not opts.force and config.notifications.smart_suppress_focused then
    dnd_suppress = true
  end

  -- 1. Smart Deduplication: coalesce repeated identical alerts into one card with `×N` badge
  if config.notifications.smart_dedup ~= false then
    local existing_act, act_idx = find_dedup_entry(Notifications.active, dedup_key, now, DEDUP_ACTIVE_S)
    local existing_hist = find_dedup_entry(Notifications.history, dedup_key, now, DEDUP_HIST_S)
    local target = existing_act or existing_hist
    if target then
      target.count = (target.count or 1) + 1
      target.last_at = now
      target.created_at = now
      target.expires_at = now + eff_ttl
      target.ts_str = os.date("%H:%M:%S")
      if dur_str then target.elapsed = dur_str end
      if hint and not target.hint then target.hint = hint end
      if existing_act and act_idx and act_idx > 1 then
        table.remove(Notifications.active, act_idx)
        table.insert(Notifications.active, 1, existing_act)
      elseif not existing_act and existing_hist and not dnd_suppress then
        existing_hist.ttl = eff_ttl
        table.insert(Notifications.active, 1, existing_hist)
        while #Notifications.active > MAX_ACTIVE do
          table.remove(Notifications.active)
        end
      end
      Notifications._hist_dirty = true
      core.redraw = true
      return target
    end
  end

  -- 2. Burst throttling: fold rapid non-error floods from one source into a summary toast
  local throttled, extra_count = false, 0
  if config.notifications.smart_dedup ~= false then
    throttled, extra_count = should_throttle_source_burst(source, kind, now)
  end

  Notifications._next_id = Notifications._next_id + 1
  local entry = {
    id         = Notifications._next_id,
    title      = title,
    message    = message,
    kind       = kind,
    priority   = priority,
    hint       = hint,
    source     = source,
    category   = category,
    dedup_key  = dedup_key,
    count      = 1,
    elapsed    = dur_str,
    action     = (type(opts.action) == "table" and opts.action.label and opts.action.callback) and opts.action or nil,
    created_at = now,
    last_at    = now,
    expires_at = now + eff_ttl,
    ts_str     = os.date("%H:%M:%S"),
    ttl        = eff_ttl,
    hover_at   = nil,
    rect       = nil,
    close_rect = nil,
    act_rect   = nil,
  }

  table.insert(Notifications.history, 1, entry)
  while #Notifications.history > MAX_HISTORY do
    table.remove(Notifications.history)
  end
  Notifications._hist_dirty = true

  if not Notifications.show_drawer then
    Notifications.unread = Notifications.unread + 1
    if is_err then
      Notifications.unread_has_error = true
    end
  end

  if dnd_suppress then
    core.redraw = true
    return entry
  end

  if throttled then
    -- Replace/update a single summary toast for this source burst
    local burst_key = "__burst__|" .. tostring(source)
    local b_entry = find_dedup_entry(Notifications.active, burst_key, now, BURST_WINDOW_S + 4)
    if b_entry then
      b_entry.message = string.format("%d more updates from %s (open bell to review).", extra_count, tostring(source))
      b_entry.count = extra_count
      b_entry.last_at = now
      b_entry.expires_at = now + eff_ttl
      b_entry.ts_str = entry.ts_str
    else
      table.insert(Notifications.active, 1, {
        id         = -Notifications._next_id,
        title      = tostring(source) .. " Activity",
        message    = string.format("%d rapid updates grouped (open bell to review).", extra_count),
        kind       = "info",
        priority   = "low",
        source     = source,
        category   = category,
        dedup_key  = burst_key,
        count      = extra_count,
        created_at = now,
        last_at    = now,
        expires_at = now + eff_ttl,
        ttl        = eff_ttl,
        ts_str     = entry.ts_str,
      })
      while #Notifications.active > MAX_ACTIVE do
        table.remove(Notifications.active)
      end
    end
    core.redraw = true
    return entry
  end

  table.insert(Notifications.active, 1, entry)
  while #Notifications.active > MAX_ACTIVE do
    table.remove(Notifications.active)
  end

  -- Wake animations cleanly
  core.redraw = true

  -- Trigger desktop alert when unfocused or explicitly forced
  local want_desktop = (opts.desktop ~= false) and config.notifications.desktop_when_unfocused and (unfocused or opts.force_desktop)
  local want_sound = (opts.sound ~= false) and config.notifications.play_sound
  if want_desktop then
    local body = entry.message ~= "" and entry.message or entry.title
    if entry.hint then body = body .. " — " .. entry.hint end
    if entry.elapsed then body = body .. " (" .. entry.elapsed .. ")" end
    fire_desktop_alert(entry.title, body, kind, want_sound)
  elseif want_sound then
    fire_sound_only(kind)
  end

  return entry
end

-- Helper gated by subsystem toggle & minimum task duration threshold
function Notifications.notify_task_complete(opts)
  if not config.notifications.enabled then return nil end
  opts = opts or {}
  local cat = opts.category or "background"
  if cat == "ai" and config.notifications.notify_ai == false then return nil end
  if cat == "terminal" and config.notifications.notify_terminal == false then return nil end
  if cat == "background" and config.notifications.notify_background == false then return nil end

  local threshold = tonumber(config.notifications.min_duration_sec) or 5
  local elapsed = tonumber(opts.elapsed) or 0
  local is_error = (opts.kind == "error") or (opts.is_failure == true)
  if not opts.force and not is_error and elapsed < threshold then
    return nil
  end
  return Notifications.push(opts)
end

function Notifications.dismiss(id)
  for i = #Notifications.active, 1, -1 do
    if Notifications.active[i].id == id then
      table.remove(Notifications.active, i)
      core.redraw = true
      return true
    end
  end
  return false
end

function Notifications.clear_all()
  Notifications.active = {}
  Notifications.history = {}
  Notifications.unread = 0
  Notifications.unread_has_error = false
  Notifications._hist_dirty = true
  pcall(os.remove, HISTORY_PATH)
  core.redraw = true
end

function Notifications.clear_errors()
  for i = #Notifications.active, 1, -1 do
    if Notifications.active[i].kind == "error" then table.remove(Notifications.active, i) end
  end
  for i = #Notifications.history, 1, -1 do
    if Notifications.history[i].kind == "error" then table.remove(Notifications.history, i) end
  end
  Notifications.unread_has_error = false
  Notifications._hist_dirty = true
  core.redraw = true
end

function Notifications.toggle_drawer()
  Notifications.show_drawer = not Notifications.show_drawer
  if Notifications.show_drawer then
    Notifications.unread = 0
    Notifications.unread_has_error = false
    Notifications.drawer_scroll = 0
  end
  core.redraw = true
end

-- Expose on core cleanly for plugins everywhere
core.notifications = Notifications
core.notify = Notifications.push
core.notify_task_complete = Notifications.notify_task_complete

-- Track active background jobs so core event loop still wakes briefly while unfocused
core._notif_bg_monitors = core._notif_bg_monitors or {}
core._notif_idle_monitors = core._notif_idle_monitors or {}
core._notif_bg_count = core._notif_bg_count or 0
function Notifications.register_bg_monitor(fn)
  if type(fn) ~= "function" then return end
  for _, existing in ipairs(core._notif_bg_monitors) do
    if existing == fn then return end
  end
  table.insert(core._notif_bg_monitors, fn)
end

-- Slower periodic background monitors (e.g. visible TreeView refresh when unfocused & not minimized)
function Notifications.register_slow_monitor(fn)
  if type(fn) ~= "function" then return end
  for _, existing in ipairs(core._notif_idle_monitors) do
    if existing == fn then return end
  end
  table.insert(core._notif_idle_monitors, fn)
end

function Notifications.begin_bg_task()
  core._notif_bg_count = (core._notif_bg_count or 0) + 1
  return core._notif_bg_count
end

function Notifications.end_bg_task()
  core._notif_bg_count = math.max(0, (core._notif_bg_count or 0) - 1)
  return core._notif_bg_count
end

function Notifications.has_active_bg_tasks()
  if (core._notif_bg_count or 0) > 0 then return true end
  for _, fn in ipairs(core._notif_bg_monitors) do
    local ok, active = pcall(fn)
    if ok and active then return true end
  end
  return false
end

function Notifications.get_unfocused_wait_cap()
  if Notifications.has_active_bg_tasks() then return 0.2 end
  for _, fn in ipairs(core._notif_idle_monitors) do
    local ok, wait_s = pcall(fn)
    if ok and type(wait_s) == "number" and wait_s > 0 then
      return wait_s
    end
  end
  return nil
end

if not system._lxl_notif_wait_wrapped and type(system.wait_event) == "function" then
  local orig_wait_event = system.wait_event
  system.wait_event = function(...)
    local n = select("#", ...)
    local timeout = n > 0 and (...) or nil
    if timeout == nil then
      local cap = Notifications.get_unfocused_wait_cap()
      if cap then
        return orig_wait_event(cap)
      end
      return orig_wait_event()
    end
    return orig_wait_event(...)
  end
  system._lxl_notif_wait_wrapped = true
end

-- ── Theme-Aware Palette Helper ───────────────────────────────────────────────
local function get_theme_colors()
  local m = style.mossy
  local bg = (m and m.card_bg) or style.background2 or style.background
  local hdr = (m and m.sidebar_bg) or style.background3 or style.background2 or style.background
  local fg = style.text
  local muted = style.dim or style.text
  local border = (m and m.border) or style.divider or style.line_highlight
  local btn = style.background3 or style.line_highlight or style.background
  local btn_hl = style.line_highlight or style.selection or style.background3
  return bg, hdr, fg, muted, border, btn, btn_hl
end

local function draw_outline(x, y, w, h, col)
  local t = math.max(1, math.floor(SCALE))
  renderer.draw_rect(x, y, w, t, col)
  renderer.draw_rect(x, y + h - t, w, t, col)
  renderer.draw_rect(x, y, t, h, col)
  renderer.draw_rect(x + w - t, y, t, h, col)
end

local function pt_in(r, px, py)
  return r and px >= r.x and px <= r.x + r.w and py >= r.y and py <= r.y + r.h
end

-- ── Expiry Maintenance (Called only when active toasts exist) ──────────────────
local function prune_expired_toasts(now)
  local kept_redraw = false
  for i = #Notifications.active, 1, -1 do
    local t = Notifications.active[i]
    local exp = t.expires_at or ((t.created_at or now) + (t.ttl or 4.8))
    if Notifications._hover_id == t.id then
      -- Pause countdown smoothly while hovered without jumping created_at backwards
      local min_exp = now + math.max(1.2, (t.ttl or 4.8) * 0.25)
      if exp < min_exp then t.expires_at = min_exp end
    elseif now >= exp then
      table.remove(Notifications.active, i)
      kept_redraw = true
    end
  end
  if #Notifications.active > 0 or kept_redraw then
    core.redraw = true
  end
end

-- ── Floating Toast Cards & History Drawer Drawing ────────────────────────────
local function draw_toast_stack(root_w, base_bottom_y, bg, fg, muted, border, btn, btn_hl)
  if #Notifications.active == 0 then return end
  local now = system.get_time()
  prune_expired_toasts(now)
  if #Notifications.active == 0 then return end

  local font = style.font
  local small_font = style.font
  local lh = font:get_height() + 2 * SCALE
  local pad = 10 * SCALE
  local card_w = math.min(350 * SCALE, math.max(220 * SCALE, root_w - 24 * SCALE))
  local right_x = root_w - 12 * SCALE - card_w
  local cur_y = base_bottom_y - 10 * SCALE

  for idx = 1, #Notifications.active do
    local t = Notifications.active[idx]
    local age = now - t.created_at
    local exp = t.expires_at or (t.created_at + t.ttl)
    local remain = math.max(0, exp - now)
    local alpha_mul = 1.0
    if age < 0.16 then
      alpha_mul = common.clamp(age / 0.16, 0, 1)
    elseif remain < 0.35 then
      alpha_mul = common.clamp(remain / 0.35, 0, 1)
    end
    local slide_dx = (age < 0.16) and math.floor((1 - alpha_mul) * 18 * SCALE) or 0

    local kind_col = get_kind_color(t.kind)
    local msg_lines = wrap_lines(small_font, t.message, card_w - pad * 2 - 14 * SCALE, 2)
    local hint_lines = (t.hint and #t.hint > 0) and wrap_lines(small_font, "Tip: " .. t.hint, card_w - pad * 2 - 14 * SCALE, 1) or {}
    local act_h = t.action and (lh + 8 * SCALE) or 0
    local card_h = pad * 2 + lh + (#msg_lines * lh) + (#hint_lines * lh) + (act_h > 0 and (act_h + 4 * SCALE) or 0)

    cur_y = cur_y - card_h
    local cx = right_x + slide_dx
    local cy = cur_y

    local a = math.floor(245 * alpha_mul)
    local is_err = (t.kind == "error")
    local bg_c = is_err and {
      math.min(255, math.floor((bg[1] or 30) * 0.80 + (kind_col[1] or 235) * 0.20)),
      math.floor((bg[2] or 30) * 0.86),
      math.floor((bg[3] or 36) * 0.86),
      a
    } or { bg[1] or 30, bg[2] or 30, bg[3] or 36, a }
    local br_c = (Notifications._hover_id == t.id or is_err)
      and { kind_col[1], kind_col[2], kind_col[3], is_err and math.floor(215 * alpha_mul) or a }
      or  { border[1] or 70, border[2] or 70, border[3] or 80, a }

    renderer.draw_rect(cx, cy, card_w, card_h, bg_c)
    draw_outline(cx, cy, card_w, card_h, br_c)
    renderer.draw_rect(cx, cy, 4 * SCALE, card_h, { kind_col[1], kind_col[2], kind_col[3], a })

    -- Title row: badge (on error/warn) + title + elapsed + close button
    local tx = cx + pad + 2 * SCALE
    local ty = cy + pad
    local title_draw_x = tx
    local close_txt = "x"
    local close_w = small_font:get_width(close_txt) + 10 * SCALE
    local close_x = cx + card_w - pad - close_w + 4 * SCALE
    if is_err or t.kind == "warn" then
      local b_lbl = (t.priority == "critical") and "CRIT" or (KIND_LABELS[t.kind] or "ERR")
      local bw = small_font:get_width(b_lbl) + 8 * SCALE
      renderer.draw_rect(title_draw_x, ty, bw, lh - 1 * SCALE, { kind_col[1], kind_col[2], kind_col[3], math.floor(48 * alpha_mul) })
      draw_outline(title_draw_x, ty, bw, lh - 1 * SCALE, { kind_col[1], kind_col[2], kind_col[3], math.floor(195 * alpha_mul) })
      renderer.draw_text(small_font, b_lbl, title_draw_x + 4 * SCALE, ty, { kind_col[1], kind_col[2], kind_col[3], a })
      title_draw_x = title_draw_x + bw + 6 * SCALE
    end
    if (t.count or 1) > 1 then
      local c_lbl = "x" .. tostring(t.count)
      local cw = small_font:get_width(c_lbl) + 8 * SCALE
      renderer.draw_rect(title_draw_x, ty, cw, lh - 1 * SCALE, { muted[1] or 160, muted[2] or 160, muted[3] or 170, math.floor(55 * alpha_mul) })
      renderer.draw_text(small_font, c_lbl, title_draw_x + 4 * SCALE, ty, { fg[1] or 230, fg[2] or 230, fg[3] or 230, a })
      title_draw_x = title_draw_x + cw + 5 * SCALE
    end
    local meta_str = ""
    if t.source and t.elapsed then
      meta_str = t.source .. " · " .. t.elapsed
    elseif t.elapsed then
      meta_str = t.elapsed
    elseif t.source then
      meta_str = t.source
    end
    local meta_w = (meta_str ~= "") and (small_font:get_width(meta_str) + 8 * SCALE) or 0
    local title_max_w = math.max(50 * SCALE, close_x - title_draw_x - meta_w - 6 * SCALE)
    local title_lines = wrap_lines(font, t.title, title_max_w, 1)
    local title_str = title_lines[1] or t.title
    renderer.draw_text(font, title_str, title_draw_x, ty, { fg[1] or 230, fg[2] or 230, fg[3] or 230, a })

    if meta_str ~= "" then
      renderer.draw_text(small_font, meta_str, close_x - meta_w, ty, { muted[1] or 160, muted[2] or 160, muted[3] or 160, a })
    end
    renderer.draw_text(small_font, close_txt, close_x + 4 * SCALE, ty, { muted[1] or 160, muted[2] or 160, muted[3] or 160, a })

    t.rect = { x = cx, y = cy, w = card_w, h = card_h }
    t.close_rect = { x = close_x - 2 * SCALE, y = cy + 2 * SCALE, w = close_w + 4 * SCALE, h = lh + 6 * SCALE }

    -- Body lines
    local body_y = ty + lh + 2 * SCALE
    for _, line_str in ipairs(msg_lines) do
      renderer.draw_text(small_font, line_str, tx, body_y, { muted[1] or 180, muted[2] or 180, muted[3] or 180, a })
      body_y = body_y + lh
    end
    for _, hl in ipairs(hint_lines) do
      local warn_c = style.warn or kind_col
      renderer.draw_text(small_font, hl, tx, body_y, { warn_c[1] or 240, warn_c[2] or 185, warn_c[3] or 65, a })
      body_y = body_y + lh
    end

    -- Optional Action Pill
    if t.action then
      local ay = body_y + 4 * SCALE
      local albl = tostring(t.action.label)
      local aw = small_font:get_width(albl) + 16 * SCALE
      local ah = lh + 4 * SCALE
      local is_act_hov = (Notifications._hover_act == t.id)
      local abg = is_act_hov and btn_hl or btn
      renderer.draw_rect(tx, ay, aw, ah, { abg[1] or 50, abg[2] or 55, abg[3] or 68, a })
      draw_outline(tx, ay, aw, ah, { kind_col[1], kind_col[2], kind_col[3], math.floor(190 * alpha_mul) })
      renderer.draw_text(small_font, albl, tx + 8 * SCALE, ay + 2 * SCALE, { kind_col[1], kind_col[2], kind_col[3], a })
      t.act_rect = { x = tx, y = ay, w = aw, h = ah }
    else
      t.act_rect = nil
    end

    -- Subtle remaining progress bar along card bottom
    local pct = common.clamp(remain / t.ttl, 0, 1)
    renderer.draw_rect(cx + 4 * SCALE, cy + card_h - 2 * SCALE, math.floor((card_w - 4 * SCALE) * pct), 2 * SCALE, { kind_col[1], kind_col[2], kind_col[3], math.floor(170 * alpha_mul) })

    cur_y = cur_y - 8 * SCALE
  end
end

local function draw_history_drawer(root_w, base_bottom_y, bg, hdr, fg, muted, border, btn, btn_hl)
  if not Notifications.show_drawer then
    Notifications._drawer_rect = nil
    Notifications._drawer_btns = {}
    return
  end
  local font = style.font
  local lh = font:get_height() + 2 * SCALE
  local pad = 10 * SCALE
  local dw = math.min(390 * SCALE, math.max(260 * SCALE, root_w - 24 * SCALE))
  local dh = math.min(360 * SCALE, math.max(180 * SCALE, base_bottom_y - 48 * SCALE))
  local dx = root_w - 12 * SCALE - dw
  local dy = base_bottom_y - 10 * SCALE - dh

  Notifications._drawer_rect = { x = dx, y = dy, w = dw, h = dh }
  Notifications._drawer_btns = {}

  renderer.draw_rect(dx, dy, dw, dh, bg)
  draw_outline(dx, dy, dw, dh, border)

  -- Header
  local hdr_h = lh + 14 * SCALE
  renderer.draw_rect(dx, dy, dw, hdr_h, hdr)
  renderer.draw_rect(dx, dy + hdr_h - 1, dw, 1, border)
  local dnd_on = Notifications.is_dnd_active()
  local hdr_title = string.format("Notifications (%d)", #Notifications.history)
  renderer.draw_text(font, hdr_title, dx + pad, dy + 7 * SCALE, fg)

  local clr_lbl = "Clear"
  local clr_w = font:get_width(clr_lbl) + 14 * SCALE
  local clr_x = dx + dw - pad - clr_w - 22 * SCALE
  renderer.draw_rect(clr_x, dy + 4 * SCALE, clr_w, hdr_h - 8 * SCALE, btn)
  renderer.draw_text(font, clr_lbl, clr_x + 7 * SCALE, dy + 7 * SCALE, muted)
  table.insert(Notifications._drawer_btns, { kind = "clear", x = clr_x, y = dy + 4 * SCALE, w = clr_w, h = hdr_h - 8 * SCALE })

  local dnd_lbl = dnd_on and "DND: ON" or "DND"
  local dnd_w = font:get_width(dnd_lbl) + 14 * SCALE
  local dnd_x = clr_x - dnd_w - 6 * SCALE
  local dnd_col = dnd_on and (style.warn or { 240, 185, 65, 255 }) or muted
  renderer.draw_rect(dnd_x, dy + 4 * SCALE, dnd_w, hdr_h - 8 * SCALE, btn)
  if dnd_on then draw_outline(dnd_x, dy + 4 * SCALE, dnd_w, hdr_h - 8 * SCALE, dnd_col) end
  renderer.draw_text(font, dnd_lbl, dnd_x + 7 * SCALE, dy + 7 * SCALE, dnd_col)
  table.insert(Notifications._drawer_btns, { kind = "dnd", x = dnd_x, y = dy + 4 * SCALE, w = dnd_w, h = hdr_h - 8 * SCALE })

  local close_x = dx + dw - pad - 14 * SCALE
  renderer.draw_text(font, "x", close_x + 4 * SCALE, dy + 7 * SCALE, muted)
  table.insert(Notifications._drawer_btns, { kind = "close", x = close_x - 2 * SCALE, y = dy + 2 * SCALE, w = 20 * SCALE, h = hdr_h - 4 * SCALE })

  -- Smart Filter Pill Row
  local bar_y = dy + hdr_h
  local bar_h = lh + 10 * SCALE
  renderer.draw_rect(dx, bar_y, dw, bar_h, bg)
  renderer.draw_rect(dx, bar_y + bar_h - 1, dw, 1, border)
  local err_cnt = 0
  for _, h in ipairs(Notifications.history) do
    if h.kind == "error" then err_cnt = err_cnt + 1 end
  end
  local filters = {
    { id = "all",        label = "All" },
    { id = "error",      label = err_cnt > 0 and ("Errors " .. err_cnt) or "Errors" },
    { id = "ai",         label = "AI" },
    { id = "terminal",   label = "Term" },
    { id = "background", label = "BG" },
  }
  local fx = dx + pad
  local cur_filter = Notifications.drawer_filter or "all"
  for _, flt in ipairs(filters) do
    local fw = font:get_width(flt.label) + 12 * SCALE
    local active = (cur_filter == flt.id)
    local fcol = (flt.id == "error" and err_cnt > 0) and (style.error or { 235, 85, 85, 255 }) or (active and (style.accent or fg) or muted)
    renderer.draw_rect(fx, bar_y + 3 * SCALE, fw, bar_h - 6 * SCALE, active and btn_hl or hdr)
    if active then draw_outline(fx, bar_y + 3 * SCALE, fw, bar_h - 6 * SCALE, fcol) end
    renderer.draw_text(font, flt.label, fx + 6 * SCALE, bar_y + 4 * SCALE, fcol)
    table.insert(Notifications._drawer_btns, { kind = "filter", filter = flt.id, x = fx, y = bar_y + 3 * SCALE, w = fw, h = bar_h - 6 * SCALE })
    fx = fx + fw + 6 * SCALE
  end

  local filtered = {}
  for _, h in ipairs(Notifications.history) do
    if cur_filter == "all"
       or (cur_filter == "error" and h.kind == "error")
       or (h.category == cur_filter) then
      filtered[#filtered + 1] = h
    end
  end

  local body_y = bar_y + bar_h + 4 * SCALE
  local body_h = dh - hdr_h - bar_h - 8 * SCALE
  core.push_clip_rect(dx + 2 * SCALE, body_y, dw - 4 * SCALE, body_h)

  if #filtered == 0 then
    local empty_s = (cur_filter == "all") and "No completed tasks recorded yet." or ("No " .. cur_filter .. " notifications.")
    renderer.draw_text(font, empty_s, dx + math.floor((dw - font:get_width(empty_s)) / 2), body_y + math.floor(body_h / 2) - lh, muted)
  else
    local iy = body_y - (Notifications.drawer_scroll or 0)
    for _, h in ipairs(filtered) do
      local kcol = get_kind_color(h.kind)
      local msg_lines = wrap_lines(font, h.message, dw - pad * 2 - 12 * SCALE, 2)
      local hint_lines = (h.hint and #h.hint > 0) and wrap_lines(font, "Tip: " .. h.hint, dw - pad * 2 - 12 * SCALE, 1) or {}
      local show_btn_row = (h.action ~= nil) or (h.kind == "error")
      local row_h = 10 * SCALE + lh + (#msg_lines * lh) + (#hint_lines * lh) + (show_btn_row and (lh + 6 * SCALE) or 0)
      if iy + row_h >= body_y and iy <= body_y + body_h then
        renderer.draw_rect(dx + 6 * SCALE, iy, dw - 12 * SCALE, row_h, hdr)
        draw_outline(dx + 6 * SCALE, iy, dw - 12 * SCALE, row_h, border)
        renderer.draw_rect(dx + 6 * SCALE, iy, 3 * SCALE, row_h, kcol)

        local cnt_str = ((h.count or 1) > 1) and (" x" .. tostring(h.count)) or ""
        local meta = string.format("%s%s · %s", h.source and (h.source .. " ") or "", h.elapsed or "", h.ts_str or "")
        local mw = font:get_width(meta)
        local tline = wrap_lines(font, h.title .. cnt_str, math.max(50 * SCALE, dw - 28 * SCALE - mw), 1)[1] or (h.title .. cnt_str)
        renderer.draw_text(font, tline, dx + 14 * SCALE, iy + 4 * SCALE, fg)
        renderer.draw_text(font, meta, dx + dw - 12 * SCALE - mw, iy + 4 * SCALE, muted)

        local ly = iy + 6 * SCALE + lh
        for _, ml in ipairs(msg_lines) do
          renderer.draw_text(font, ml, dx + 14 * SCALE, ly, muted)
          ly = ly + lh
        end
        for _, hl in ipairs(hint_lines) do
          renderer.draw_text(font, hl, dx + 14 * SCALE, ly, style.warn or kcol)
          ly = ly + lh
        end
        if show_btn_row then
          local bx = dx + 14 * SCALE
          if h.action then
            local albl = tostring(h.action.label)
            local aw = font:get_width(albl) + 12 * SCALE
            renderer.draw_rect(bx, ly + 1 * SCALE, aw, lh + 2 * SCALE, btn)
            draw_outline(bx, ly + 1 * SCALE, aw, lh + 2 * SCALE, kcol)
            renderer.draw_text(font, albl, bx + 6 * SCALE, ly + 2 * SCALE, kcol)
            table.insert(Notifications._drawer_btns, {
              kind = "action", callback = h.action.callback,
              x = bx, y = math.max(body_y, ly + 1 * SCALE),
              w = aw, h = lh + 2 * SCALE
            })
            bx = bx + aw + 6 * SCALE
          end
          if h.kind == "error" then
            local clbl = "Copy Error"
            local cw = font:get_width(clbl) + 12 * SCALE
            local copy_txt = h.title .. "\n" .. h.message .. (h.hint and ("\nTip: " .. h.hint) or "")
            renderer.draw_rect(bx, ly + 1 * SCALE, cw, lh + 2 * SCALE, btn)
            draw_outline(bx, ly + 1 * SCALE, cw, lh + 2 * SCALE, border)
            renderer.draw_text(font, clbl, bx + 6 * SCALE, ly + 2 * SCALE, muted)
            table.insert(Notifications._drawer_btns, {
              kind = "copy", text = copy_txt,
              x = bx, y = math.max(body_y, ly + 1 * SCALE),
              w = cw, h = lh + 2 * SCALE
            })
          end
        end
      end
      iy = iy + row_h + 6 * SCALE
    end
  end
  core.pop_clip_rect()
end

-- ── Hook RootView for Overlay Rendering & Input ──────────────────────────────
local orig_root_draw = RootView.draw
function RootView:draw(...)
  orig_root_draw(self, ...)
  if #Notifications.active == 0 and not Notifications.show_drawer then
    return
  end
  local bg, hdr, fg, muted, border, btn, btn_hl = get_theme_colors()
  local sb_h = (core.status_view and core.status_view.visible and core.status_view.size.y) or 0
  local base_bottom_y = self.size.y - sb_h
  draw_history_drawer(self.size.x, base_bottom_y, bg, hdr, fg, muted, border, btn, btn_hl)
  draw_toast_stack(self.size.x, base_bottom_y, bg, fg, muted, border, btn, btn_hl)
end

local orig_root_moved = RootView.on_mouse_moved
function RootView:on_mouse_moved(x, y, dx, dy, ...)
  Notifications._hover_id = nil
  Notifications._hover_act = nil
  for _, t in ipairs(Notifications.active) do
    if pt_in(t.rect, x, y) then
      Notifications._hover_id = t.id
      if pt_in(t.act_rect, x, y) then
        Notifications._hover_act = t.id
      end
      core.redraw = true
      break
    end
  end
  return orig_root_moved(self, x, y, dx, dy, ...)
end

local orig_root_pressed = RootView.on_mouse_pressed
function RootView:on_mouse_pressed(button, x, y, clicks, ...)
  -- Check toasts first
  for _, t in ipairs(Notifications.active) do
    if pt_in(t.rect, x, y) then
      if pt_in(t.close_rect, x, y) then
        Notifications.dismiss(t.id)
        return true
      elseif pt_in(t.act_rect, x, y) and t.action and t.action.callback then
        local cb = t.action.callback
        Notifications.dismiss(t.id)
        pcall(cb)
        return true
      else
        Notifications.dismiss(t.id)
        return true
      end
    end
  end

  -- Check notification drawer
  if Notifications.show_drawer and pt_in(Notifications._drawer_rect, x, y) then
    for _, b in ipairs(Notifications._drawer_btns) do
      if pt_in(b, x, y) then
        if b.kind == "clear" then
          Notifications.clear_all()
        elseif b.kind == "dnd" then
          Notifications.toggle_dnd()
        elseif b.kind == "filter" then
          Notifications.drawer_filter = b.filter or "all"
          Notifications.drawer_scroll = 0
          core.redraw = true
        elseif b.kind == "copy" and b.text then
          pcall(system.set_clipboard, b.text)
          core.log("[Notifications] Error details copied to clipboard.")
        elseif b.kind == "close" then
          Notifications.show_drawer = false
          core.redraw = true
        elseif b.kind == "action" and b.callback then
          Notifications.show_drawer = false
          core.redraw = true
          pcall(b.callback)
        end
        return true
      end
    end
    return true
  end

  return orig_root_pressed(self, button, x, y, clicks, ...)
end

local orig_root_wheel = RootView.on_mouse_wheel
function RootView:on_mouse_wheel(y, x, dx, dy, ...)
  if Notifications.show_drawer and pt_in(Notifications._drawer_rect, self.mouse.x, self.mouse.y) then
    Notifications.drawer_scroll = math.max(0, (Notifications.drawer_scroll or 0) - y * 28 * SCALE)
    core.redraw = true
    return true
  end
  return orig_root_wheel(self, y, x, dx, dy, ...)
end

-- ── StatusBar Bell Item ──────────────────────────────────────────────────────
if core.status_view and core.status_view.add_item then
  local _BELL_BUF = {}
  core.status_view:add_item({
    name = "notifications:bell",
    alignment = StatusView.Item.RIGHT,
    get_item = function()
      for i = #_BELL_BUF, 1, -1 do _BELL_BUF[i] = nil end
      local unread = Notifications.unread or 0
      local dnd_on = Notifications.is_dnd_active()
      if unread > 0 and Notifications.unread_has_error then
        _BELL_BUF[1] = style.error or { 235, 85, 85, 255 }
      elseif dnd_on then
        _BELL_BUF[1] = style.warn or { 240, 185, 65, 255 }
      else
        _BELL_BUF[1] = (unread > 0) and (style.accent or style.text) or (style.dim or style.text)
      end
      _BELL_BUF[2] = style.icon_font or style.font
      _BELL_BUF[3] = dnd_on and "\u{f1f6}" or "\u{f0f3}"
      if unread > 0 then
        _BELL_BUF[4] = style.font
        _BELL_BUF[5] = (dnd_on and " DND " or " ") .. tostring(unread)
      elseif dnd_on then
        _BELL_BUF[4] = style.font
        _BELL_BUF[5] = " DND"
      elseif #Notifications.history > 0 then
        _BELL_BUF[4] = style.font
        _BELL_BUF[5] = ""
      end
      return _BELL_BUF
    end,
    command = "notifications:toggle-history",
    tooltip = "Task Completion Notifications",
  })
end

-- ── Commands & Settings Integration ──────────────────────────────────────────
command.add(nil, {
  ["notifications:toggle-history"] = function()
    Notifications.toggle_drawer()
  end,
  ["notifications:clear-all"] = function()
    Notifications.clear_all()
  end,
  ["notifications:clear-errors"] = function()
    Notifications.clear_errors()
  end,
  ["notifications:toggle-dnd"] = function()
    Notifications.toggle_dnd()
  end,
  ["notifications:snooze-30m"] = function()
    Notifications.set_dnd(30)
    core.log("[Notifications] Snoozed for 30 minutes%s", config.notifications.dnd_allow_errors ~= false and " (errors still alert)." or ".")
  end,
  ["notifications:test"] = function()
    Notifications.push({
      title = "Notification Service Active",
      message = "Long-running AI, Terminal, and background task alerts are enabled.",
      kind = "success",
      source = "System",
      elapsed = 5.2,
    })
  end,
})

local ok_s, settings = pcall(require, "plugins.settings")
if ok_s and type(settings) == "table" and settings.add then
  settings.add("Notifications", {
    {
      label = "Enable Task Notifications",
      description = "Show alerts when long-running AI, terminal, or background tasks complete or fail.",
      path = "notifications.enabled",
      type = settings.type.TOGGLE,
      default = true,
    },
    {
      label = "Minimum Task Duration",
      description = "Only notify for successful tasks running at least this many seconds (errors always notify).",
      path = "notifications.min_duration_sec",
      type = settings.type.SELECTION,
      default = 5,
      values = {
        { "Always (0s)",    0 },
        { "Quick (3s+)",    3 },
        { "Balanced (5s+)", 5 },
        { "Long (10s+)",   10 },
        { "Heavy (20s+)",  20 },
      },
    },
    {
      label = "Notify Terminal Commands",
      description = "Trigger completion alerts when long bottom-terminal commands finish.",
      path = "notifications.notify_terminal",
      type = settings.type.TOGGLE,
      default = true,
    },
    {
      label = "Notify AI Tasks",
      description = "Trigger completion alerts when AI sidebar tasks finish or error.",
      path = "notifications.notify_ai",
      type = settings.type.TOGGLE,
      default = true,
    },
    {
      label = "Desktop Alert When Unfocused",
      description = "Show a Windows balloon notification when a task finishes while Lite XL is in the background.",
      path = "notifications.desktop_when_unfocused",
      type = settings.type.TOGGLE,
      default = true,
    },
    {
      label = "Play Completion Sound",
      description = "Play a subtle system chime when a task completes or fails.",
      path = "notifications.play_sound",
      type = settings.type.TOGGLE,
      default = false,
    },
    {
      label = "Smart Deduplication & Grouping",
      description = "Collapse repeated alerts into one card with a xN counter and group rapid non-error floods.",
      path = "notifications.smart_dedup",
      type = settings.type.TOGGLE,
      default = true,
    },
    {
      label = "Smart Error Hints",
      description = "Classify error severity and show concise troubleshooting tips for common failures (429, auth, timeouts, missing modules).",
      path = "notifications.smart_hints",
      type = settings.type.TOGGLE,
      default = true,
    },
    {
      label = "Allow Errors During DND",
      description = "Let high/critical failures break through Do Not Disturb / snooze mode.",
      path = "notifications.dnd_allow_errors",
      type = settings.type.TOGGLE,
      default = true,
    },
    {
      label = "Persist History Across Restarts",
      description = "Save recent notification history (max 40 items) so errors aren't lost on restart.",
      path = "notifications.persist_history",
      type = settings.type.TOGGLE,
      default = true,
    },
    {
      label = "Suppress Success While Focused",
      description = "Quietly log non-error notifications to history when Lite XL is focused (errors still toast).",
      path = "notifications.smart_suppress_focused",
      type = settings.type.TOGGLE,
      default = false,
    },
  })
end

load_history()

local orig_quit = core.quit
function core.quit(force)
  pcall(Notifications.save_history)
  return orig_quit(force)
end

return Notifications
