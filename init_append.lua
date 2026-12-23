-- [[ LazyLite Configuration ]]
-- ~/.config/lite-xl/init.lua
-- Dynamic theme and layout configuration for Lite-XL
-- Load order is critical — do NOT reorder these blocks.

local core    = require "core"
local config  = require "core.config"
local style   = require "core.style"
local keymap  = require "core.keymap"
local command = require "core.command"
local common  = require "core.common"

-- Idempotency guard: plugins.settings invokes core.load_user_directory() during core.run()
if core._mossy_init_loaded then
  config.fps = config.fps or 60
  config.animation_rate = config.animation_rate or 2.2
  return
end
core._mossy_init_loaded = true

-- ── Notification & Error/Warning Stream Listener ──────────────────────────────
do
  local notif_log_path = USERDIR .. "/notifications_stream.log"
  local log_queue = {}
  local last_flush_t = 0
  local rotated_checked = false

  local function flush_log_queue()
    if #log_queue == 0 then return end
    local payload = table.concat(log_queue)
    log_queue = {}
    last_flush_t = system and system.get_time and system.get_time() or 0
    pcall(function()
      if not rotated_checked then
        rotated_checked = true
        local st = system and system.get_file_info and system.get_file_info(notif_log_path)
        if st and st.size and st.size > 524288 then
          os.rename(notif_log_path, notif_log_path .. ".old")
        end
      end
      local fp = io.open(notif_log_path, "a")
      if fp then
        fp:write(payload)
        fp:close()
      end
    end)
  end

  local function log_entry(level, text, trace, immediate)
    local timestamp = os.date("%Y-%m-%d %H:%M:%S")
    log_queue[#log_queue + 1] = string.format("[%s] [%s] %s\n", timestamp, level, tostring(text))
    if trace and trace ~= "" then
      log_queue[#log_queue + 1] = string.format("    Traceback:\n      %s\n", tostring(trace):gsub("\n", "\n      "))
    end
    if immediate or #log_queue >= 16 then
      flush_log_queue()
    end
  end

  core.add_thread(function()
    while true do
      coroutine.yield(2.0)
      if #log_queue > 0 then flush_log_queue() end
    end
  end)

  local orig_custom_log = core.custom_log
  function core.custom_log(level, show, backtrace, fmt, ...)
    local msg
    if select("#", ...) > 0 and type(fmt) == "string" then
      local ok, res = pcall(string.format, fmt, ...)
      msg = ok and res or tostring(fmt)
    else
      msg = tostring(fmt)
    end

    if level == "WARN" or level == "ERROR" then
      local tb = backtrace and debug.traceback("", 2) or ""
      log_entry(level, msg, tb, level == "ERROR")
    elseif show then
      log_entry("NOTIFICATION", msg, nil, false)
    end

    return orig_custom_log(level, show, backtrace, fmt, ...)
  end

  local orig_on_error = core.on_error
  function core.on_error(err)
    local tb = debug.traceback("", 2)
    log_entry("FATAL", tostring(err), tb, true)
    if orig_on_error then
      return orig_on_error(err)
    end
  end
end

-- Global Process Spawn Protection
-- Wraps process.start to prevent fatal Lua crashes when executables (like bash, gh, powershell) are missing.
local process = require "process"
local orig_process_start = process.start
function process.start(...)
  local ok, a, b, c = pcall(orig_process_start, ...)
  if ok then return a, b, c else return nil, a end
end

-- Global Active View Guard
-- Prevents fatal crashes when core components or plugins attempt to restore active view to nil (e.g. NagView, TitleView, or closed tabs)
local function get_fallback_view()
  if not core.root_view then return nil end
  local node = core.root_view.get_primary_node and core.root_view:get_primary_node()
  if node then
    if node.active_view and node.active_view ~= core.nag_view then
      return node.active_view
    end
    if node.views and #node.views > 0 then
      for _, v in ipairs(node.views) do
        if v ~= core.nag_view then return v end
      end
    end
  end
  local default_node = core.root_view.get_active_node_default and core.root_view:get_active_node_default()
  return default_node and default_node.active_view
end

local orig_core_set_active_view = core.set_active_view
function core.set_active_view(view)
  if not view or (core.nag_view and view == core.nag_view and not core.nag_view.visible) then
    view = get_fallback_view()
  end
  if not view then return end
  return orig_core_set_active_view(view)
end

-- Global Unreadable / Symlink / Directory Doc Guard
-- Prevents fatal Lua assertions in core/doc/init.lua:69 (`assert(io.open(filename, "rb"))`)
-- when clicking WSL symlinks (ReparsePoints like `.terraform/.../linux_amd64`), directories,
-- or unreadable entries over Plan9 (`\\wsl.localhost\...`).
do
  local sys = require "system"
  local Doc = require "core.doc"

  local function probe_readable(path)
    if not path or path == "" then return false, "empty path" end
    local info = sys.get_file_info and sys.get_file_info(path)
    if info and info.type == "dir" then
      return false, "is a directory"
    end
    local fp, err = io.open(path, "rb")
    if fp then
      fp:close()
      return true
    end
    return false, err or "unreadable"
  end

  local orig_doc_load = Doc.load
  function Doc:load(filename, ...)
    local ok, err = probe_readable(filename)
    if not ok then
      if core.warn then
        core.warn("Cannot load %q: %s", tostring(filename), tostring(err))
      end
      self:reset()
      self.new_file = true
      return
    end
    return orig_doc_load(self, filename, ...)
  end

  local orig_open_doc = core.open_doc
  function core.open_doc(filename, ...)
    if filename and filename ~= "" then
      local norm = core.normalize_to_project_dir and core.normalize_to_project_dir(filename) or filename
      local abs = core.project_absolute_path and core.project_absolute_path(norm) or norm
      local info = (sys.get_file_info and (sys.get_file_info(abs) or sys.get_file_info(filename)))
      -- Only validate paths that exist on disk; genuinely non-existent paths remain new unsaved files.
      if info then
        local ok_abs, err_abs = probe_readable(abs)
        local ok_rel = ok_abs
        if not ok_abs and filename ~= abs then
          ok_rel = probe_readable(filename)
        end
        if not ok_rel then
          if core.warn then
            core.warn("Cannot open %q: %s", tostring(filename), tostring(err_abs))
          end
          return nil
        end
      end
    end
    return orig_open_doc(filename, ...)
  end
end

-- Global ContextMenu Divider & Nil-Command Guard
-- Prevents `contextmenu.lua:173: attempt to call a nil value (field 'command')`
-- when hovering or clicking a ContextMenu.DIVIDER or an item without a valid command.
do
  local ContextMenu = require "core.contextmenu"
  local DIVIDER = ContextMenu.DIVIDER

  local function is_selectable_item(item)
    return item ~= nil and item ~= DIVIDER
      and (type(item.command) == "string" or type(item.command) == "function")
  end

  local orig_cm_mouse_moved = ContextMenu.on_mouse_moved
  function ContextMenu:on_mouse_moved(px, py)
    local res = orig_cm_mouse_moved(self, px, py)
    if self.show_context_menu and self.selected and self.selected ~= -1 then
      if not is_selectable_item(self:get_item_selected()) then
        self.selected = -1
      end
    end
    return res
  end

  local orig_cm_on_selected = ContextMenu.on_selected
  function ContextMenu:on_selected(item)
    if not is_selectable_item(item) then return end
    return orig_cm_on_selected(self, item)
  end
end

-- ── 1. Color scheme — Dynamic Theme Resolution ───────────────────────────────
-- Dynamically loads user's saved theme from user_settings.lua to ensure
-- persistence across restarts and eliminate hardcoded overrides.
local function get_saved_theme()
  local ok, t = pcall(dofile, USERDIR .. "/user_settings.lua")
  if ok and type(t) == "table" and t.config and t.config.theme and t.config.theme ~= "" then
    return t.config.theme
  end
  return "everforest_lite_xl"
end

local active_theme = get_saved_theme()
local ok_theme = pcall(require, "colors." .. active_theme)
if not ok_theme then
  pcall(require, "colors.everforest_lite_xl")
end

-- ── 2. Font — Auto-Native OS Fonts & Universal Fallback ─────────────────────────
-- Global Universal Font Fallback Builder
-- Combines any primary typeface with vector outlines for modern emojis (Segoe UI Emoji),
-- box/technical symbols (Segoe UI Symbol), and Nerd Font icons (FiraCodeNerdFont)
-- so that missing-glyph question marks '?' never appear anywhere in the editor.
function core.create_font_fallback_group(primary, size, opts)
  if not primary then return nil end
  local primary_font = primary
  local sz = size
  if type(primary) == "string" then
    sz = sz or (15 * SCALE)
    local ok, f = pcall(renderer.font.load, primary, sz, opts or {})
    if not ok or not f then return nil end
    primary_font = f
  else
    sz = sz or (primary_font.get_size and primary_font:get_size()) or (primary_font.get_height and primary_font:get_height()) or (15 * SCALE)
  end

  local candidates = {}
  if PLATFORM == "Windows" then
    local windir = os.getenv("WINDIR") or "C:\\Windows"
    table.insert(candidates, windir .. "\\Fonts\\seguiemj.ttf")
    table.insert(candidates, windir .. "\\Fonts\\seguisym.ttf")
    table.insert(candidates, windir .. "\\Fonts\\arialuni.ttf")
  else
    for _, p in ipairs({
      "/System/Library/Fonts/Apple Color Emoji.ttc",
      "/Library/Fonts/Apple Color Emoji.ttc",
      "/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf",
      "/usr/share/fonts/noto/NotoColorEmoji.ttf",
      "/usr/share/fonts/google-noto-emoji/NotoColorEmoji.ttf",
      "/usr/share/fonts/truetype/ancient-scripts/Symbola.ttf",
    }) do table.insert(candidates, p) end
  end
  table.insert(candidates, USERDIR .. "/fonts/FiraCodeNerdFont-Regular.ttf")
  table.insert(candidates, USERDIR .. "/fonts/NotoEmoji-Regular.ttf")
  table.insert(candidates, USERDIR .. "/fonts/NotoColorEmoji.ttf")

  local chain = { primary_font }
  for _, path in ipairs(candidates) do
    local f_test = io.open(path, "rb")
    if f_test then
      f_test:close()
      local ok, f_extra = pcall(renderer.font.load, path, sz, opts or {})
      if ok and f_extra then
        table.insert(chain, f_extra)
        if #chain >= 5 then break end
      end
    end
  end

  if #chain > 1 then
    local ok, grp = pcall(renderer.font.group, chain)
    if ok and grp then
      return grp
    end
  end
  return primary_font
end

local function try_load_font(path, size, opts)
  return core.create_font_fallback_group(path, size, opts)
end

local os_fonts = {
  USERDIR .. "/fonts/FiraCode-iScript.ttf",
  USERDIR .. "/fonts/FiraCodeNerdFont-Regular.ttf",
}

if PLATFORM == "Windows" then
  local windir = os.getenv("WINDIR") or "C:\\Windows"
  table.insert(os_fonts, windir .. "\\Fonts\\consola.ttf") -- Consolas
  table.insert(os_fonts, windir .. "\\Fonts\\lucon.ttf")   -- Lucida Console
elseif PLATFORM == "Mac OS X" then
  table.insert(os_fonts, "/System/Library/Fonts/Menlo.ttc")
  table.insert(os_fonts, "/System/Library/Fonts/Monaco.ttf")
else
  table.insert(os_fonts, "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf")
  table.insert(os_fonts, "/usr/share/fonts/truetype/liberation/LiberationMono-Regular.ttf")
  table.insert(os_fonts, "/usr/share/fonts/dejavu/DejaVuSansMono.ttf")
end

local base_font = nil
local font_path_used = nil
for _, path in ipairs(os_fonts) do
  base_font = try_load_font(path, 15 * SCALE)
  if base_font then 
    font_path_used = path
    break 
  end
end

if base_font then
  style.font          = base_font
  style.big_font      = try_load_font(font_path_used, 20 * SCALE) or base_font
  style.code_font     = base_font
  
  -- Try to load icons, but fallback to base if missing
  local NERD_PATH = USERDIR .. "/fonts/FiraCodeNerdFont-Regular.ttf"
  style.icon_font     = try_load_font(NERD_PATH, 14 * SCALE) or base_font
  style.icon_big_font = try_load_font(NERD_PATH, 28 * SCALE) or base_font
end

-- ── 3. Editor behaviour (VS Code defaults) ────────────────────────────────────
config.tab_type               = "soft"
config.indent_size            = 4
config.max_project_files      = 50000
config.line_limit             = 120
config.highlight_current_line = true
config.mouse_wheel_scroll     = 50 * SCALE
config.blink_period           = 0.5
config.draw_whitespace        = false
config.max_undos              = 10000
config.file_size_limit        = 10
config.ignore_files           = {
  "^%.git$", "^node_modules$", "^__pycache__$", "^%.DS_Store$",
  "^venv$", "^%.venv$", "^build$", "^dist$", "^%.next$", "^vendor$",
  "^%.gemini$", "^AppData$", "^%.config$", "^%.cache$",
  "^%.npm$", "^%.rustup$", "^%.cargo$", "^%.antigravity$", "^tempfiles$",
  "^NTUSER%.DAT", "^ntuser%.dat", "%.tmp$", "%.log$", "%.cache$"
}

-- ── 4. Built-in plugin config ─────────────────────────────────────────────────
-- Plugin toggles are now managed by the GUI Settings plugin (user_settings.lua)
-- Hardcoding them here causes conflicts and startup warnings.
-- (Use the settings menu in the editor to toggle plugins)

-- ── 5. Hybrid Theme Universal Patches ──────────────────────────────────────────
local Node = require "core.node"
local renderer = require "renderer"
local real_draw_text = renderer.draw_text
local hide_tab_arrows_active = false
local function filtered_tab_draw_text(font, text, x, y, color)
  if hide_tab_arrows_active and (text == "\u{f104}" or text == "\u{f105}" or text == "\u{f107}") then
    return x
  end
  return real_draw_text(font, text, x, y, color)
end

local old_node_draw_tabs = Node.draw_tabs
function Node:draw_tabs(...)
  local old_text = style.text
  local old_dim = style.dim
  local old_bg2 = style.background2
  if style.mossy then
    style.background2 = style.tab_bar_background or style.mossy.activity_bg or style.background2
    style.text = style.syntax.normal or style.text
    style.dim = style.mossy.sidebar_muted or style.mossy.sidebar_text or style.dim
  end
  local prev_draw_text = renderer.draw_text
  real_draw_text = prev_draw_text
  hide_tab_arrows_active = true
  renderer.draw_text = filtered_tab_draw_text
  local ok_tab, res = pcall(old_node_draw_tabs, self, ...)
  hide_tab_arrows_active = false
  renderer.draw_text = prev_draw_text
  style.text = old_text
  style.dim = old_dim
  style.background2 = old_bg2
  if not ok_tab then error(res) end
  return res
end

-- Universal user_settings.lua pre-hydration BEFORE any plugin is required from init.lua.
-- Guarantees disabled_plugins AND all saved toggles/dropdowns/numbers/strings are already
-- in `config` from line 1 of every plugin (instead of waiting until core.run() merge_settings).
do
  local SKIP_ROOT_KEYS = {
    disabled_plugins = true,
    enabled_plugins = true,
    custom_keybindings = true,
    theme = true,
  }
  local function is_font_spec(tbl)
    return type(tbl) == "table" and type(tbl.fonts) == "table" and type(tbl.options) == "table"
  end
  local function deep_hydrate(dst, src, is_plugins_map)
    for k, v in pairs(src) do
      if is_plugins_map then
        -- Never overwrite disabled plugins (config.plugins.<name> == false)
        if dst[k] ~= false and type(v) == "table" and not is_font_spec(v) then
          if type(dst[k]) ~= "table" then dst[k] = {} end
          deep_hydrate(dst[k], v, false)
        elseif dst[k] ~= false and type(v) ~= "table" then
          dst[k] = v
        end
      else
        if type(v) == "table" and not is_font_spec(v) then
          -- Only recurse into config maps; replace arrays (e.g. list_strings) wholesale
          if #v > 0 then
            dst[k] = v
          else
            if type(dst[k]) ~= "table" then dst[k] = {} end
            deep_hydrate(dst[k], v, false)
          end
        elseif not is_font_spec(v) then
          dst[k] = v
        end
      end
    end
  end

  local ok_us, us_tbl = pcall(dofile, USERDIR .. "/user_settings.lua")
  if ok_us and type(us_tbl) == "table" and type(us_tbl.config) == "table" then
    local disabled = us_tbl.config.disabled_plugins
    if type(disabled) == "table" then
      for name, is_disabled in pairs(disabled) do
        if is_disabled and name ~= "settings" and not package.loaded["plugins." .. name] then
          config.plugins[name] = false
        end
      end
    end
    for k, v in pairs(us_tbl.config) do
      if not SKIP_ROOT_KEYS[k] and not is_font_spec(v) then
        if k == "plugins" and type(v) == "table" then
          deep_hydrate(config.plugins, v, true)
        elseif type(v) == "table" then
          if #v > 0 then
            config[k] = v
          else
            if type(config[k]) ~= "table" then config[k] = {} end
            deep_hydrate(config[k], v, false)
          end
        else
          config[k] = v
        end
      end
    end
  end
end

-- Diagnostic command to audit all registered Settings options at runtime
command.add(nil, {
  ["settings:audit"] = function()
    local ok_s, s = pcall(require, "plugins.settings")
    if not ok_s or type(s) ~= "table" then
      core.warn("[Settings Audit] plugins.settings not available.")
      return
    end
    local total, issues = 0, {}
    local function check_opt(scope, opt, pname)
      total = total + 1
      local full_path = pname and ("plugins." .. pname .. "." .. tostring(opt.path)) or tostring(opt.path)
      local t = (type(opt.type) == "string") and s.type[opt.type:upper()] or opt.type
      if type(t) ~= "number" then
        issues[#issues + 1] = string.format("%s [%s]: invalid type %s", full_path, scope, tostring(opt.type))
        return
      end
      if t ~= s.type.BUTTON and (not opt.path or opt.path == "") then
        issues[#issues + 1] = string.format("[%s]: missing path for '%s'", scope, tostring(opt.label))
        return
      end
      local cur = config
      for seg in full_path:gmatch("[^%.]+") do
        cur = (type(cur) == "table") and cur[seg] or nil
      end
      if cur == nil then cur = opt.default end
      if t == s.type.TOGGLE and cur ~= nil and type(cur) ~= "boolean" then
        issues[#issues + 1] = string.format("%s: expected boolean, got %s", full_path, type(cur))
      elseif t == s.type.SELECTION and type(opt.values) == "table" then
        local matched = false
        for _, pair in ipairs(opt.values) do
          if pair[2] == cur then matched = true; break end
        end
        if not matched then
          issues[#issues + 1] = string.format("%s: dropdown value %q not in options", full_path, tostring(cur))
        end
      end
    end
    for _, sec in ipairs(s.sections or {}) do
      for _, opt in ipairs((s.core and s.core[sec]) or {}) do check_opt("Core/" .. sec, opt, nil) end
    end
    for _, sec in ipairs(s.plugin_sections or {}) do
      for pname, opts in pairs((s.plugins and s.plugins[sec]) or {}) do
        for _, opt in ipairs(opts) do check_opt("Plugin/" .. sec, opt, pname) end
      end
    end
    if #issues == 0 then
      core.log("[Settings Audit] OK — %d options checked, 0 issues.", total)
    else
      core.warn("[Settings Audit] %d/%d issues found (see log).", #issues, total)
      for _, iss in ipairs(issues) do core.log_quiet("[Settings Audit] " .. iss) end
    end
  end,
})

local TreeView_ok, TreeView = false, nil
if config.plugins.treeview ~= false then
  TreeView_ok, TreeView = pcall(require, "plugins.treeview")
end
if TreeView_ok and TreeView then
  local old_tv_draw = TreeView.draw
  function TreeView:draw(...)
    local old_bg2 = style.background2
    local old_bg3 = style.background3
    local old_text = style.text
    local old_dim = style.dim
    if style.mossy then
      style.background2 = style.mossy.sidebar_bg or style.background2
      style.background3 = style.mossy.activity_bg or style.background3
      style.text = style.mossy.sidebar_text or style.text
      style.dim = style.mossy.sidebar_muted or style.dim
    end
    local ok_tv, err_tv = pcall(old_tv_draw, self, ...)
    style.background2 = old_bg2
    style.background3 = old_bg3
    style.text = old_text
    style.dim = old_dim
    if not ok_tv then error(err_tv) end
  end
end

local TitleView_ok, TitleView = pcall(require, "core.titleview")
if TitleView_ok then
  local old_title_draw = TitleView.draw
  function TitleView:draw(...)
    local old_bg2 = style.background2
    local old_bg3 = style.background3
    local old_text = style.text
    local old_dim = style.dim
    if style.mossy then
      style.background2 = style.titlebar_background or style.mossy.activity_bg or style.background2
      style.background3 = style.titlebar_background or style.mossy.activity_bg or style.background3
      style.text = style.titlebar_text or style.mossy.sidebar_text or style.text
      style.dim = style.mossy.sidebar_muted or style.dim
    end
    local ok_td, err_td = pcall(old_title_draw, self, ...)
    style.background2 = old_bg2
    style.background3 = old_bg3
    style.text = old_text
    style.dim = old_dim
    if not ok_td then error(err_td) end
  end
end

local ToolbarView_ok, ToolbarView = false, nil
if config.plugins.toolbarview ~= false then
  ToolbarView_ok, ToolbarView = pcall(require, "plugins.toolbarview")
end
if ToolbarView_ok and ToolbarView then
  local old_toolbar_draw = ToolbarView.draw
  function ToolbarView:draw(...)
    local old_bg2 = style.background2
    local old_bg3 = style.background3
    local old_text = style.text
    local old_dim = style.dim
    if style.mossy then
      style.background2 = style.mossy.activity_bg or style.background2
      style.background3 = style.mossy.activity_bg or style.background3
      style.text = style.mossy.activity_icon_hl or style.text
      style.dim = style.mossy.sidebar_muted or style.dim
    end
    local ok_tb, err_tb = pcall(old_toolbar_draw, self, ...)
    style.background2 = old_bg2
    style.background3 = old_bg3
    style.text = old_text
    style.dim = old_dim
    if not ok_tb then error(err_tb) end
  end
end

-- ── 6. Custom plugins ─────────────────────────────────────────────────────────
-- mossy_icons must load before mossy_treeview (dependency order)
local function safe_require(mod)
  if type(mod) == "string" then
    local plugin_name = mod:match("^plugins%.(.+)$")
    if plugin_name and config.plugins[plugin_name] == false then
      return
    end
  end
  local ok, err = pcall(require, mod)
  if not ok then
    core.warn("Failed to load %s: %s", mod, tostring(err))
    local f = io.open(USERDIR .. "/error_log.txt", "a")
    if f then
      f:write("Failed to load " .. mod .. ": " .. tostring(err) .. "\n")
      f:close()
    end
  end
end

safe_require "plugins.mossy_icons"
safe_require "plugins.mossy_treeview"
safe_require "plugins.toggle_terminal"
safe_require "plugins.git_timeline"
safe_require "plugins.github_actions"
safe_require "plugins.antigravity_sidebar"
safe_require "plugins.auto_healer"
safe_require "plugins.mossy_statusbar"
safe_require "plugins.loader_games"
safe_require "plugins.virtual_codespace_fs"
safe_require "plugins.github_codespaces"
safe_require "plugins.font_picker"
safe_require "plugins.empty_file_guide"


-- ── 6. Keybindings (VS Code parity) ──────────────────────────────────────────
keymap.add {
  ["ctrl+`"]        = "terminal:toggle",
  ["ctrl+shift+a"]  = "antigravity:toggle",
  ["ctrl+b"]        = "treeview:toggle",
  ["ctrl+p"]        = "core:find-file",
  ["ctrl+shift+p"]  = "core:find-command",
  ["ctrl+shift+e"]  = "treeview:focus",
  ["ctrl+/"]        = "doc:toggle-line-comments",
  ["ctrl+d"]        = "find-replace:select-add-next",
  ["ctrl+z"]        = "doc:undo",
  ["ctrl+y"]        = "doc:redo",
  ["ctrl+s"]        = "doc:save",
  ["ctrl+w"]        = "root:close-active",
  ["ctrl+shift+k"]  = "doc:delete-lines",
  ["alt+up"]        = "doc:move-lines-up",
  ["alt+down"]      = "doc:move-lines-down",
  ["ctrl+shift+r"]  = "core:restart",
  ["ctrl+shift+g"]  = "git-timeline:toggle",
  ["alt+p"]         = "pdf:open-file",
  ["shift+alt+f"]   = "lsp:format-document",
  ["alt+shift+f"]   = "lsp:format-document",
  ["ctrl+alt+l"]    = "lsp:toggle-servers",
}

-- ── 7. Open CWD when launched without arguments from a project folder ─────────
local function is_generic_dir(path)
  local p = path:lower():gsub("\\", "/")
  local userprofile = (os.getenv("USERPROFILE") or ""):lower():gsub("\\", "/")
  local exedir = EXEDIR:lower():gsub("\\", "/")
  
  if p == userprofile then return true end
  if p == userprofile .. "/desktop" then return true end
  if p == userprofile .. "/documents" then return true end
  if p == userprofile .. "/downloads" then return true end
  if p == userprofile .. "/onedrive" then return true end
  if p == userprofile .. "/onedrive/desktop" then return true end
  if p == userprofile .. "/onedrive/documents" then return true end
  if p == exedir then return true end
  if p == "c:/windows/system32" then return true end
  if p == "c:/windows" then return true end
  
  return false
end

local STARTUP_CWD = system.absolute_path(".")

local original_add_project_directory = core.add_project_directory
function core.add_project_directory(path)
  if #ARGS <= 1 and not core._cwd_handled then
    core._cwd_handled = true
    if STARTUP_CWD and STARTUP_CWD ~= path and not is_generic_dir(STARTUP_CWD) then
      path = STARTUP_CWD
      core.set_project_dir(STARTUP_CWD)
      
      local recents = core.recent_projects
      local dirname = common.normalize_volume(STARTUP_CWD)
      if recents and dirname then
        for i, v in ipairs(recents) do
          if v == dirname then
            table.remove(recents, i)
            break
          end
        end
        table.insert(recents, 1, dirname)
      end
    end
  end
  return original_add_project_directory(path)
end

-- ── 8. Responsive Filesystem Indexing ──────────────────────────────────────────
config.borderless = true
safe_require "plugins.resource_monitor"

-- Patch to prevent statusview crash when project_files is nil
local StatusView = require "core.statusview"
local orig_statusview_update = StatusView.update
function StatusView:update(...)
  if core.project_files == nil then
    core.project_files = {}
  end
  if orig_statusview_update then
    return orig_statusview_update(self, ...)
  end
end



-- ── 13. Fix Theme Inconsistency & State Cleanup ──────────────────────────────
-- When switching themes, Lua doesn't delete unknown keys from the style table.
-- We hook module reloading to explicitly wipe custom theme override properties
-- so colors from previous themes don't permanently bleed into newly selected themes.
local function remap_widget_theme_tree(w, old_map, visited)
  if type(w) ~= "table" or visited[w] then return end
  visited[w] = true
  for k, old_tbl in pairs(old_map) do
    local new_tbl = style[k]
    if old_tbl and new_tbl and old_tbl ~= new_tbl then
      if w.foreground_color == old_tbl then w.foreground_color = new_tbl end
      if w.background_color == old_tbl then w.background_color = new_tbl end
      if w.hover_text == old_tbl then w.hover_text = nil end
      if w.hover_back == old_tbl then w.hover_back = nil end
      if type(w.border) == "table" and w.border.color == old_tbl then
        w.border.color = new_tbl
      end
    end
  end
  if type(w.panes) == "table" then
    for _, pane in ipairs(w.panes) do
      if type(pane) == "table" and pane.tab then
        pane.tab.background_color = style.background
        pane.tab.foreground_color = (pane == w.active_pane) and style.accent or style.text
      end
    end
  end
  if type(w.childs) == "table" then
    for _, c in ipairs(w.childs) do
      remap_widget_theme_tree(c, old_map, visited)
    end
  end
end

local function refresh_theme_dependents(old_map)
  local bg = style.background
  if type(bg) == "table" then
    local is_light = (0.299 * (bg[1] or 0) + 0.587 * (bg[2] or 0) + 0.114 * (bg[3] or 0)) > 128
    style.scrollbar_track = style.scrollbar_track or style.background2
    style.good     = style.good     or { common.color(is_light and "#1E7E34" or "#72b886") }
    style.warn     = style.warn     or { common.color(is_light and "#B45309" or "#FFA94D") }
    style.error    = style.error    or { common.color(is_light and "#C81E1E" or "#FF5555") }
    style.modified = style.modified or { common.color(is_light and "#0369A1" or "#38BDF8") }
    style.nagbar   = style.nagbar   or { common.color(is_light and "#DC2626" or "#E03131") }
    style.nagbar_text = style.nagbar_text or { common.color("#FFFFFF") }
    style.nagbar_dim  = style.nagbar_dim  or { 0, 0, 0, 115 }
    style.drag_overlay = style.drag_overlay or { is_light and 0 or 255, is_light and 0 or 255, is_light and 0 or 255, 25 }
    style.drag_overlay_tab = style.drag_overlay_tab or style.accent
  end

  local s_mod = package.loaded["plugins.settings"]
  if type(s_mod) == "table" and s_mod.ui then
    remap_widget_theme_tree(s_mod.ui, old_map, {})
    if s_mod.ui.update then pcall(s_mod.ui.update, s_mod.ui) end
  end
  local w_ok, Widget = pcall(require, "libraries.widget")
  if w_ok and Widget and type(Widget.floating_widgets) == "table" then
    for _, fw in ipairs(Widget.floating_widgets) do
      remap_widget_theme_tree(fw, old_map, {})
    end
  end
end

local old_reload = core.reload_module
function core.reload_module(name)
  local is_color = type(name) == "string" and name:match("^colors%.")
  local old_map
  if is_color then
    old_map = {
      text = style.text,
      dim = style.dim,
      accent = style.accent,
      background = style.background,
      background2 = style.background2,
      background3 = style.background3,
      divider = style.divider,
      caret = style.caret,
      line_highlight = style.line_highlight,
    }
    style.mossy = nil
    style.theme_fx = nil
    style.tab_bar_background = nil
    style.titlebar_background = nil
    style.titlebar_text = nil
    style.scrollbar_track = nil
    style.good = nil
    style.warn = nil
    style.error = nil
    style.modified = nil
    style.nagbar = nil
    style.nagbar_text = nil
    style.nagbar_dim = nil
    style.drag_overlay = nil
    style.drag_overlay_tab = nil
  end
  local res = old_reload(name)
  if is_color then
    refresh_theme_dependents(old_map)
  end
  return res
end

function core.set_theme(theme_name)
  style.mossy = nil
  style.theme_fx = nil
  style.tab_bar_background = nil
  style.titlebar_background = nil
  style.titlebar_text = nil

  local ok, err = pcall(core.reload_module, "colors." .. theme_name)
  if not ok then
    core.error("Failed to load theme %q: %s", theme_name, tostring(err))
    return false
  end

  config.theme = theme_name

  local settings_ok, settings = pcall(require, "plugins.settings")
  if settings_ok and settings.config then
    settings.config.theme = theme_name
  end

  local ok_read, user_cfg = pcall(dofile, USERDIR .. "/user_settings.lua")
  if not ok_read or type(user_cfg) ~= "table" then
    user_cfg = { config = {} }
  end
  user_cfg.config = user_cfg.config or {}
  user_cfg.config.theme = theme_name

  local fp = io.open(USERDIR .. "/user_settings.lua", "w")
  if fp then
    fp:write("return " .. common.serialize(user_cfg) .. "\n")
    fp:close()
  end

  core.log("Switched theme to %q", theme_name)
  core.redraw = true
  return true
end

command.add(nil, {
  ["theme:select"] = function()
    local colors = {}
    local seen = {}
    for _, root in ipairs({ DATADIR, USERDIR }) do
      local dir = root .. "/colors"
      for _, file in ipairs(system.list_dir(dir) or {}) do
        local name = file:match("^(.-)%.lua$")
        if name and not seen[name] then
          seen[name] = true
          table.insert(colors, name)
        end
      end
    end
    table.sort(colors)

    core.command_view:enter("Select Theme", {
      submit = function(text, item)
        local theme_name = item and item.text or text
        if theme_name and theme_name ~= "" then
          core.set_theme(theme_name)
        end
      end,
      suggest = function(text)
        return common.fuzzy_match(colors, text)
      end
    })
  end
})

-- (Tab overflow arrows hidden in merged Node:draw_tabs wrapper above)
-- Preserve workspace.lua split layouts across restarts instead of merging editor splits on startup.

-- Window Opacity Setting
local settings_module = require "plugins.settings"
if settings_module then
  settings_module.add("Appearance", {
    {
      label = "Window Opacity",
      description = "Adjust the global transparency of the editor window (glass effect).",
      path = "window_opacity",
      type = settings_module.type.NUMBER,
      default = 1.0,
      min = 0.1,
      max = 1.0,
      step = 0.05,
      on_apply = function(value)
        if system.set_window_opacity then
          system.set_window_opacity(value)
        end
      end
    }
  })
end

core.add_thread(function()
  coroutine.yield()
  if config.window_opacity and config.window_opacity < 1.0 then
    if system.set_window_opacity then
      system.set_window_opacity(config.window_opacity)
    end
  end
end)

-- 14. Native OS Font on startup (applied by font_picker plugin)
core.add_thread(function()
  coroutine.yield(0.5) -- wait for plugins to load
  if config.native_code_font and config.native_code_font ~= "" then
    local f = core.create_font_fallback_group(config.native_code_font, 15 * SCALE)
    if f then
      style.code_font = f
      style.font = f
      core.redraw = true
    end
  end
end)


-- ── 15. System-Level UI Performance & Smoothness Enhancements ─────────────────
-- Match user_settings 60 FPS so coroutine frame budget stays generous (~12.7ms vs 4.3ms at 120 FPS)
config.fps = 60
config.animation_rate = 2.2

-- Tune the Lua Garbage Collector for high-frequency game loop rendering.
-- A lower pause (110 instead of 200) forces GC to run more frequently in tiny increments,
-- completely eliminating microscopic frame-drop stutters during heavy text scrolling.
collectgarbage("setpause", 150)
collectgarbage("setstepmul", 160)

-- Disable LSP autostart by default unless overridden in user_settings.lua
if config.plugins.lsp ~= false then
  if not config.plugins.lsp then config.plugins.lsp = {} end
  if config.plugins.lsp.autostart_server == nil then
    config.plugins.lsp.autostart_server = false
  end
end

-- [[ LazyLite API Fallback ]]
config.ai_sidebar = config.ai_sidebar or {}
if not config.ai_sidebar.active_tool then
  config.ai_sidebar.active_tool = "cloud_api"
end

-- ── 16. Global Touchpad & MouseWheel Scroll Reliability Guard ─────────────────
do
  local last_win_focus = system.window_has_focus and system.window_has_focus()

  local function clear_all_modkeys()
    if type(keymap.modkeys) == "table" then
      for k, _ in pairs(keymap.modkeys) do
        keymap.modkeys[k] = false
      end
    end
  end

  local suppress_altgr_text_until = 0
  local orig_core_on_event = core.on_event
  function core.on_event(ev_type, ...)
    if ev_type == "keypressed" then
      local mods = keymap.modkeys
      if mods and (mods["altgr"] or (mods["ctrl"] and mods["alt"])) then
        -- Windows sends a paired AltGr textinput (e.g. U+0325 '̥' on Ctrl+Alt+L); suppress it briefly
        suppress_altgr_text_until = system.get_time() + 0.08
      end
    elseif ev_type == "textinput" then
      local txt = ...
      if txt == "\u{0325}" or (system.get_time() <= suppress_altgr_text_until) then
        local mods = keymap.modkeys
        if txt == "\u{0325}" or (mods and (mods["altgr"] or (mods["ctrl"] and mods["alt"]))) then
          suppress_altgr_text_until = 0
          return true
        end
      end
    end
    if system.window_has_focus then
      local has_focus = system.window_has_focus()
      if has_focus ~= last_win_focus then
        last_win_focus = has_focus
        clear_all_modkeys()
        if core.root_view then
          core.root_view.dragged_divider = nil
          core.root_view.dragged_node = nil
        end
      end
      if not has_focus and (ev_type == "mousewheel" or ev_type == "mousemoved") then
        clear_all_modkeys()
      end
    end
    return orig_core_on_event(ev_type, ...)
  end

  local orig_keymap_on_mouse_wheel = keymap.on_mouse_wheel
  function keymap.on_mouse_wheel(delta_y, delta_x, ...)
    local res = orig_keymap_on_mouse_wheel(delta_y, delta_x, ...)
    if not res and type(keymap.modkeys) == "table" then
      -- Recover cleanly if alt / altgr got stuck from OS shortcuts (e.g. Alt+Tab / 3-finger swipe)
      if keymap.modkeys["alt"] or keymap.modkeys["altgr"] then
        keymap.modkeys["alt"] = false
        keymap.modkeys["altgr"] = false
        res = orig_keymap_on_mouse_wheel(delta_y, delta_x, ...)
      end
    end
    return res
  end

  local function resolve_scrollable_target()
    local rv = core.root_view
    local ov = rv and rv.overlapping_node and rv.overlapping_node.active_view
    if ov and ov.scrollable and not (ov == core.nag_view and not (core.nag_view and core.nag_view.visible)) then
      return ov
    end
    if not rv or not rv.overlapping_node
       or (rv.mouse and rv.mouse.x == 0 and rv.mouse.y == 0)
       or (ov == core.nag_view and not (core.nag_view and core.nag_view.visible)) then
      local av = core.active_view
      if av and av.scrollable then return av end
    end
    return ov or core.active_view
  end

  command.add(nil, {
    ["root:scroll"] = function(delta)
      local view = resolve_scrollable_target()
      if view and view.scrollable and delta and delta ~= 0 then
        view.scroll.to.y = view.scroll.to.y + delta * -config.mouse_wheel_scroll
        return true
      end
      return false
    end,
    ["root:horizontal-scroll"] = function(delta)
      local view = resolve_scrollable_target()
      if view and view.scrollable and delta and delta ~= 0 then
        view.scroll.to.x = view.scroll.to.x + delta * -config.mouse_wheel_scroll
        return true
      end
      return false
    end,
  })
end
-- [[ End LazyLite Configuration ]]
