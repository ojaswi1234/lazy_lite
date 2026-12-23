-- mod-version:3
-- plugins/ai_branch_isolation.lua — Developer-Friendly Permission-Gated Git Worktree Isolation
-- Lets AI work inside an isolated `ai/<task>` Git worktree without touching the user's
-- active branch, uncommitted changes, open tabs, or dev servers.

local core     = require "core"
local common   = require "core.common"
local command  = require "core.command"
local config   = require "core.config"
local style    = require "core.style"
local system   = require "system"
local renderer = require "renderer"
local process  = require "process"
local RootView = require "core.rootview"

config.ai_sidebar = config.ai_sidebar or {}
if config.ai_sidebar.branch_isolation == nil then
  config.ai_sidebar.branch_isolation = "ask" -- "ask" | "always" | "off"
end

local AIBranch = {
  prompt_modal  = nil,  -- { repo_info, prompt, remember, on_choose, _rect, _btns }
  diff_modal    = nil,  -- { wt_info, selected_file, diff_scroll, on_change, _rect, _btns }
  _next_seq     = 0,
  _on_status_cbs = {},
}

local function resolve_python_bin()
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
  end
  return "python"
end

local function bridge_script()
  return USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "ai_worktree_bridge.py"
end

local function run_wt_bridge(args, callback)
  local script = bridge_script()
  if not system.get_file_info(script) then
    if callback then callback(nil, "ai_worktree_bridge.py not found") end
    return
  end
  local full = { resolve_python_bin(), "-u", script }
  for _, a in ipairs(args) do
    full[#full + 1] = tostring(a)
  end
  local p, err = process.start(full, {
    stdin = process.REDIRECT_DISCARD,
    stdout = process.REDIRECT_PIPE,
    stderr = process.REDIRECT_PIPE,
  })
  if not p then
    if callback then callback(nil, tostring(err or "Failed to launch worktree bridge")) end
    return
  end
  core.add_thread(function()
    local out, err_b = "", ""
    while p:running() do
      local ch = p:read_stdout(32768)
      if ch and #ch > 0 then out = out .. ch end
      local ech = p:read_stderr(8192)
      if ech and #ech > 0 then err_b = err_b .. ech end
      coroutine.yield(0.02)
    end
    while true do local ch = p:read_stdout(32768); if not ch or #ch == 0 then break end; out = out .. ch end
    while true do local ech = p:read_stderr(8192); if not ech or #ech == 0 then break end; err_b = err_b .. ech end
    local ok_j, json = pcall(require, "plugins.lsp.json")
    local parsed = nil
    if ok_j and json and json.decode and out:match("%S") then
      local pok, res = pcall(json.decode, out)
      if pok and type(res) == "table" then parsed = res end
    end
    local rc = p:returncode() or 0
    if rc ~= 0 or not parsed or parsed.ok == false then
      local msg = (parsed and parsed.error) or (err_b:match("%S") and err_b) or ("Worktree bridge failed (rc=" .. tostring(rc) .. ")")
      if callback then callback(nil, msg) end
    else
      if callback then callback(parsed, nil) end
    end
  end)
end

local function reload_open_docs_after_merge(files)
  if type(files) ~= "table" then return end
  local map = {}
  for _, f in ipairs(files) do
    if f.abs_path then
      local np = common.normalize_path(f.abs_path)
      if np then map[PLATFORM == "Windows" and np:lower() or np] = f end
    end
  end
  for _, doc in ipairs(core.docs or {}) do
    if doc.abs_filename then
      local np = common.normalize_path(doc.abs_filename)
      local info = np and map[PLATFORM == "Windows" and np:lower() or np]
      if info and not doc:is_dirty() then
        pcall(function() doc:reload() end)
      end
    end
  end
  core.redraw = true
end

-- Heuristic: avoid bothering developer with branch isolation prompts on pure Q&A questions
function AIBranch.should_offer_isolation(prompt_text, is_autopilot)
  if is_autopilot then return true end
  local low = tostring(prompt_text or ""):lower():match("^%s*(.-)%s*$") or ""
  if low == "" or low:sub(1, 1) == "/" then return false end
  -- Explicit conversational/read-only queries skip isolation prompt
  if low:match("^what%s") or low:match("^why%s") or low:match("^how%s+does%s") or low:match("^explain%s") or low:match("^summarize%s") then
    if not low:find("fix", 1, true) and not low:find("edit", 1, true) and not low:find("implement", 1, true) and not low:find("refactor", 1, true) then
      return false
    end
  end
  local code_verbs = {
    "fix", "implement", "create", "add ", "refactor", "update", "modify", "edit",
    "build", "write", "rewrite", "remove", "delete", "migrate", "convert", "setup", "feature",
    "change", "patch", "upgrade", "replace",
  }
  for _, v in ipairs(code_verbs) do
    if low:find(v, 1, true) then
      return true
    end
  end
  return false
end

function AIBranch.on_status(cb)
  if type(cb) == "function" then
    AIBranch._on_status_cbs[#AIBranch._on_status_cbs + 1] = cb
  end
end

local function emit_status(wt_id, new_status)
  for _, cb in ipairs(AIBranch._on_status_cbs) do
    pcall(cb, wt_id, new_status)
  end
end

function AIBranch.create(workspace, prompt, callback)
  AIBranch._next_seq = AIBranch._next_seq + 1
  local wt_id = string.format("wt_%d_%d", os.time(), AIBranch._next_seq)
  run_wt_bridge({
    "--create",
    "--workspace", workspace or ".",
    "--worktree-id", wt_id,
    "--prompt", tostring(prompt or ""):sub(1, 160),
  }, callback)
end

function AIBranch.diff(wt_id, workspace, callback)
  run_wt_bridge({ "--diff", "--worktree-id", wt_id, "--workspace", workspace or "." }, callback)
end

function AIBranch.merge(wt_id, workspace, callback)
  run_wt_bridge({ "--merge", "--worktree-id", wt_id, "--workspace", workspace or "." }, function(res, err)
    if not res then
      core.error("[AI Branch] Merge failed: %s", tostring(err or "unknown error"))
      if callback then callback(nil, err) end
      return
    end
    reload_open_docs_after_merge(res.files)
    emit_status(wt_id, "merged")
    core.log("[AI Branch] Merged %d file(s) from '%s' onto '%s'.", res.merged_count or 0, tostring(res.branch), tostring(res.base_branch))
    if core.notify then
      core.notify({
        title = string.format("Merged AI Branch → %s", tostring(res.base_branch)),
        message = string.format("Applied %d file(s) (+%d / -%d).", res.merged_count or 0, res.total_added or 0, res.total_removed or 0),
        kind = "success",
        source = "Git Branch",
      })
    end
    if callback then callback(res, nil) end
  end)
end

function AIBranch.discard(wt_id, workspace, callback)
  run_wt_bridge({ "--discard", "--worktree-id", wt_id, "--workspace", workspace or "." }, function(res, err)
    if not res then
      core.error("[AI Branch] Discard failed: %s", tostring(err or "unknown error"))
      if callback then callback(nil, err) end
      return
    end
    emit_status(wt_id, "discarded")
    core.log("[AI Branch] Discarded isolated branch '%s' — main workspace untouched.", tostring(res.branch))
    if callback then callback(res, nil) end
  end)
end

-- Permission-gated entry point called before launching an AI task
function AIBranch.request_execution_mode(project_dir, prompt_text, is_autopilot, on_ready)
  local mode = (config.ai_sidebar and config.ai_sidebar.branch_isolation) or "ask"
  if mode == "off" or not AIBranch.should_offer_isolation(prompt_text, is_autopilot) then
    on_ready({ isolated = false, workspace = project_dir })
    return
  end

  run_wt_bridge({ "--probe", "--workspace", project_dir or "." }, function(probe)
    if not probe or not probe.is_git or not probe.has_commits then
      on_ready({ isolated = false, workspace = project_dir })
      return
    end

    if mode == "always" then
      AIBranch.create(project_dir, prompt_text, function(wt, err)
        if not wt then
          core.log("[AI Branch] Could not isolate (%s) — running directly with AI Undo.", tostring(err))
          on_ready({ isolated = false, workspace = project_dir })
        else
          on_ready({ isolated = true, worktree = wt, workspace = wt.worktree_path })
        end
      end)
      return
    end

    -- mode == "ask": show sleek permission prompt cleanly
    AIBranch.prompt_modal = {
      repo = probe,
      project_dir = project_dir,
      prompt = prompt_text,
      remember = false,
      _rect = nil,
      _btns = {},
      on_choose = function(decision)
        AIBranch.prompt_modal = nil
        core.redraw = true
        if decision == "cancel" then
          on_ready({ cancelled = true })
        elseif decision == "isolate" then
          AIBranch.create(project_dir, prompt_text, function(wt, err)
            if not wt then
              core.log("[AI Branch] Isolation fallback (%s) — running directly with AI Undo.", tostring(err))
              on_ready({ isolated = false, workspace = project_dir })
            else
              on_ready({ isolated = true, worktree = wt, workspace = wt.worktree_path })
            end
          end)
        else
          on_ready({ isolated = false, workspace = project_dir })
        end
      end,
    }
    core.redraw = true
  end)
end

function AIBranch.open_diff_modal(wt_info, workspace)
  if not wt_info then return end
  AIBranch.diff_modal = {
    wt = wt_info,
    workspace = workspace or ".",
    selected_file = wt_info.files and wt_info.files[1] and wt_info.files[1].path or nil,
    diff_scroll = 0,
    _rect = nil,
    _btns = {},
  }
  if not wt_info.files and wt_info.worktree_id then
    AIBranch.diff(wt_info.worktree_id, workspace, function(fresh)
      if fresh and AIBranch.diff_modal and AIBranch.diff_modal.wt.worktree_id == wt_info.worktree_id then
        AIBranch.diff_modal.wt = fresh
        AIBranch.diff_modal.selected_file = fresh.files and fresh.files[1] and fresh.files[1].path or nil
        core.redraw = true
      end
    end)
  end
  core.redraw = true
end

-- ── UI Helpers & Modal Renderers ─────────────────────────────────────────────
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

local function trunc(font, s, max_w)
  s = tostring(s or "")
  if font:get_width(s) <= max_w then return s end
  while #s > 3 and font:get_width(s .. "...") > max_w do
    s = s:sub(1, -2)
  end
  return s .. "..."
end

local function draw_permission_modal(root_w, root_h)
  local pm = AIBranch.prompt_modal
  if not pm then return end

  local m = style.mossy
  local bg = (m and m.card_bg) or style.background2 or style.background
  local hdr = (m and m.sidebar_bg) or style.background3 or style.background2 or style.background
  local fg = style.text
  local muted = style.dim or style.text
  local border = (m and m.border) or style.divider or style.line_highlight
  local accent = style.accent or { 100, 175, 255, 255 }
  local good = style.good or { 80, 210, 130, 255 }
  local warn = style.warn or { 240, 185, 65, 255 }
  local btn_bg = style.background3 or style.line_highlight or style.background

  renderer.draw_rect(0, 0, root_w, root_h, { 0, 0, 0, 135 })

  local font = style.font
  local lh = font:get_height() + 4 * SCALE
  local pad = 14 * SCALE
  local mw = math.min(470 * SCALE, math.max(300 * SCALE, root_w - 32 * SCALE))
  local mh = lh * 5 + 78 * SCALE
  local mx = math.floor((root_w - mw) / 2)
  local my = math.floor((root_h - mh) / 2)

  pm._rect = { x = mx, y = my, w = mw, h = mh }
  pm._btns = {}

  renderer.draw_rect(mx, my, mw, mh, bg)
  draw_outline(mx, my, mw, mh, accent)

  local hdr_h = lh + 10 * SCALE
  renderer.draw_rect(mx, my, mw, hdr_h, hdr)
  renderer.draw_rect(mx, my + hdr_h - 1, mw, 1, border)
  renderer.draw_text(font, "Isolate AI Task in New Git Branch?", mx + pad, my + 5 * SCALE, fg)

  local y = my + hdr_h + 10 * SCALE
  local br = (pm.repo and pm.repo.branch) or "main"
  local dirty = (pm.repo and pm.repo.dirty_count) or 0
  local info_line = string.format("Current branch: %s (%s)", br, dirty > 0 and (tostring(dirty) .. " uncommitted change(s) protected") or "clean tree")
  renderer.draw_text(font, trunc(font, info_line, mw - pad * 2), mx + pad, y, dirty > 0 and warn or good)
  y = y + lh + 2 * SCALE
  renderer.draw_text(font, trunc(font, "Creates an isolated 'ai/...' worktree branch without touching your active branch or tabs.", mw - pad * 2), mx + pad, y, muted)
  y = y + lh + 8 * SCALE

  -- Remember checkbox row
  local cb_sz = 14 * SCALE
  renderer.draw_rect(mx + pad, y + 2 * SCALE, cb_sz, cb_sz, pm.remember and accent or btn_bg)
  draw_outline(mx + pad, y + 2 * SCALE, cb_sz, cb_sz, pm.remember and accent or border)
  if pm.remember then
    renderer.draw_text(font, "v", mx + pad + 3 * SCALE, y, bg)
  end
  renderer.draw_text(font, "Remember my choice for future coding tasks", mx + pad + cb_sz + 8 * SCALE, y, fg)
  table.insert(pm._btns, { kind = "toggle_remember", x = mx + pad, y = y, w = mw - pad * 2, h = lh })
  y = y + lh + 12 * SCALE

  -- Action buttons
  local bh = lh + 8 * SCALE
  local b1 = "Isolate Branch (Safe)"
  local b2 = "Run on " .. br
  local b3 = "Cancel"
  local w1 = font:get_width(b1) + 18 * SCALE
  local w2 = font:get_width(b2) + 16 * SCALE
  local w3 = font:get_width(b3) + 16 * SCALE

  local bx = mx + pad
  renderer.draw_rect(bx, y, w1, bh, btn_bg)
  draw_outline(bx, y, w1, bh, good)
  renderer.draw_text(font, b1, bx + 9 * SCALE, y + 4 * SCALE, good)
  table.insert(pm._btns, { kind = "isolate", x = bx, y = y, w = w1, h = bh })
  bx = bx + w1 + 8 * SCALE

  renderer.draw_rect(bx, y, w2, bh, btn_bg)
  draw_outline(bx, y, w2, bh, border)
  renderer.draw_text(font, b2, bx + 8 * SCALE, y + 4 * SCALE, fg)
  table.insert(pm._btns, { kind = "direct", x = bx, y = y, w = w2, h = bh })

  local x3 = mx + mw - pad - w3
  renderer.draw_rect(x3, y, w3, bh, bg)
  draw_outline(x3, y, w3, bh, border)
  renderer.draw_text(font, b3, x3 + 8 * SCALE, y + 4 * SCALE, muted)
  table.insert(pm._btns, { kind = "cancel", x = x3, y = y, w = w3, h = bh })
end

local function draw_branch_diff_modal(root_w, root_h)
  local dm = AIBranch.diff_modal
  if not dm then return end

  local m = style.mossy
  local bg = (m and m.card_bg) or style.background2 or style.background
  local hdr = (m and m.sidebar_bg) or style.background3 or style.background2 or style.background
  local fg = style.text
  local muted = style.dim or style.text
  local border = (m and m.border) or style.divider or style.line_highlight
  local accent = style.accent or { 100, 175, 255, 255 }
  local good = style.good or { 80, 210, 130, 255 }
  local bad = style.error or { 235, 85, 85, 255 }
  local warn = style.warn or { 240, 185, 65, 255 }
  local btn_bg = style.background3 or style.line_highlight or style.background

  renderer.draw_rect(0, 0, root_w, root_h, { 0, 0, 0, 135 })
  local mw = math.min(860 * SCALE, math.max(440 * SCALE, math.floor(root_w * 0.80)))
  local mh = math.min(580 * SCALE, math.max(300 * SCALE, math.floor(root_h * 0.78)))
  local mx = math.floor((root_w - mw) / 2)
  local my = math.floor((root_h - mh) / 2)

  dm._rect = { x = mx, y = my, w = mw, h = mh }
  dm._btns = {}
  renderer.draw_rect(mx, my, mw, mh, bg)
  draw_outline(mx, my, mw, mh, border)

  local font = style.font
  local cfont = style.code_font or style.font
  local lh = font:get_height() + 4 * SCALE
  local clh = cfont:get_height() + 2 * SCALE
  local pad = 12 * SCALE

  local wt = dm.wt
  local hdr_h = lh + 14 * SCALE
  renderer.draw_rect(mx, my, mw, hdr_h, hdr)
  renderer.draw_rect(mx, my + hdr_h - 1, mw, 1, border)
  local title_s = string.format("Branch %s → %s (+%d -%d)", tostring(wt.branch or "ai"), tostring(wt.base_branch or "main"), wt.total_added or 0, wt.total_removed or 0)
  renderer.draw_text(font, trunc(font, title_s, mw - 240 * SCALE), mx + pad, my + 7 * SCALE, fg)

  local cx = mx + mw - pad - 24 * SCALE
  renderer.draw_rect(cx, my + 5 * SCALE, 24 * SCALE, hdr_h - 10 * SCALE, btn_bg)
  renderer.draw_text(font, "x", cx + 8 * SCALE, my + 7 * SCALE, muted)
  table.insert(dm._btns, { kind = "close", x = cx, y = my + 5 * SCALE, w = 24 * SCALE, h = hdr_h - 10 * SCALE })

  if wt.status ~= "merged" and wt.status ~= "discarded" then
    local dlbl = "Discard"
    local dw = font:get_width(dlbl) + 14 * SCALE
    local dx = cx - dw - 8 * SCALE
    renderer.draw_rect(dx, my + 5 * SCALE, dw, hdr_h - 10 * SCALE, btn_bg)
    draw_outline(dx, my + 5 * SCALE, dw, hdr_h - 10 * SCALE, bad)
    renderer.draw_text(font, dlbl, dx + 7 * SCALE, my + 7 * SCALE, bad)
    table.insert(dm._btns, { kind = "discard", x = dx, y = my + 5 * SCALE, w = dw, h = hdr_h - 10 * SCALE })

    local mlbl = "Merge to " .. tostring(wt.base_branch or "main")
    local mlw = font:get_width(mlbl) + 16 * SCALE
    local mlx = dx - mlw - 6 * SCALE
    renderer.draw_rect(mlx, my + 5 * SCALE, mlw, hdr_h - 10 * SCALE, btn_bg)
    draw_outline(mlx, my + 5 * SCALE, mlw, hdr_h - 10 * SCALE, good)
    renderer.draw_text(font, mlbl, mlx + 8 * SCALE, my + 7 * SCALE, good)
    table.insert(dm._btns, { kind = "merge", x = mlx, y = my + 5 * SCALE, w = mlw, h = hdr_h - 10 * SCALE })
  end

  local fy = my + hdr_h + 8 * SCALE
  local fx = mx + pad
  local fw = mw - pad * 2
  local active_diff = ""
  for _, cf in ipairs(wt.files or {}) do
    local is_sel = (cf.path == dm.selected_file)
    if is_sel then active_diff = cf.diff or "" end
    local rh = lh + 4 * SCALE
    renderer.draw_rect(fx, fy, fw, rh, is_sel and btn_bg or hdr)
    draw_outline(fx, fy, fw, rh, is_sel and accent or border)
    local tag = (cf.status == "created" and "NEW") or (cf.status == "deleted" and "DEL") or "MOD"
    local tcol = (cf.status == "created" and good) or (cf.status == "deleted" and bad) or warn
    renderer.draw_text(font, tag, fx + 6 * SCALE, fy + 2 * SCALE, tcol)
    local st_s = string.format("+%d -%d", cf.added or 0, cf.removed or 0)
    local sw = font:get_width(st_s)
    renderer.draw_text(font, trunc(font, cf.path, fw - 60 * SCALE - sw), fx + 44 * SCALE, fy + 2 * SCALE, fg)
    renderer.draw_text(font, st_s, fx + fw - sw - 8 * SCALE, fy + 2 * SCALE, muted)
    table.insert(dm._btns, { kind = "select_file", path = cf.path, x = fx, y = fy, w = fw, h = rh })
    fy = fy + rh + 4 * SCALE
  end

  local dy0 = fy + 4 * SCALE
  local dh = math.max(80 * SCALE, (my + mh - pad) - dy0)
  renderer.draw_rect(fx, dy0, fw, dh, style.background)
  draw_outline(fx, dy0, fw, dh, border)
  core.push_clip_rect(fx + 2 * SCALE, dy0 + 2 * SCALE, fw - 4 * SCALE, dh - 4 * SCALE)
  local dy = dy0 + 6 * SCALE - (dm.diff_scroll or 0)
  if active_diff == "" then
    renderer.draw_text(cfont, "(No text diff available)", fx + 8 * SCALE, dy, muted)
  else
    for line in (active_diff .. "\n"):gmatch("([^\r\n]*)\n") do
      if dy + clh >= dy0 and dy <= dy0 + dh then
        local lcol = muted
        if line:sub(1, 1) == "+" and not line:match("^%+%+%+") then lcol = good
        elseif line:sub(1, 1) == "-" and not line:match("^%-%-%-") then lcol = bad
        elseif line:match("^@@") then lcol = accent end
        renderer.draw_text(cfont, line, fx + 8 * SCALE, dy, lcol)
      end
      dy = dy + clh
    end
  end
  core.pop_clip_rect()
end

-- ── RootView Overlay Hooks ───────────────────────────────────────────────────
local orig_root_draw = RootView.draw
function RootView:draw(...)
  orig_root_draw(self, ...)
  if AIBranch.diff_modal then
    draw_branch_diff_modal(self.size.x, self.size.y)
  elseif AIBranch.prompt_modal then
    draw_permission_modal(self.size.x, self.size.y)
  end
end

local orig_root_pressed = RootView.on_mouse_pressed
function RootView:on_mouse_pressed(button, x, y, clicks, ...)
  if AIBranch.diff_modal then
    local dm = AIBranch.diff_modal
    if not pt_in(dm._rect, x, y) then
      AIBranch.diff_modal = nil
      core.redraw = true
      return true
    end
    for _, b in ipairs(dm._btns) do
      if pt_in(b, x, y) then
        if b.kind == "close" then
          AIBranch.diff_modal = nil
          core.redraw = true
        elseif b.kind == "select_file" then
          dm.selected_file = b.path
          dm.diff_scroll = 0
          core.redraw = true
        elseif b.kind == "merge" then
          local wtid, ws = dm.wt.worktree_id, dm.workspace
          AIBranch.diff_modal = nil
          AIBranch.merge(wtid, ws)
        elseif b.kind == "discard" then
          local wtid, ws = dm.wt.worktree_id, dm.workspace
          AIBranch.diff_modal = nil
          AIBranch.discard(wtid, ws)
        end
        return true
      end
    end
    return true
  end

  if AIBranch.prompt_modal then
    local pm = AIBranch.prompt_modal
    if not pt_in(pm._rect, x, y) then
      pm.on_choose("cancel")
      return true
    end
    for _, b in ipairs(pm._btns) do
      if pt_in(b, x, y) then
        if b.kind == "toggle_remember" then
          pm.remember = not pm.remember
          core.redraw = true
        elseif b.kind == "isolate" then
          if pm.remember then config.ai_sidebar.branch_isolation = "always" end
          pm.on_choose("isolate")
        elseif b.kind == "direct" then
          if pm.remember then config.ai_sidebar.branch_isolation = "off" end
          pm.on_choose("direct")
        elseif b.kind == "cancel" then
          pm.on_choose("cancel")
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
  if AIBranch.diff_modal and pt_in(AIBranch.diff_modal._rect, self.mouse.x, self.mouse.y) then
    AIBranch.diff_modal.diff_scroll = math.max(0, (AIBranch.diff_modal.diff_scroll or 0) - y * 36 * SCALE)
    core.redraw = true
    return true
  end
  return orig_root_wheel(self, y, x, dx, dy, ...)
end

-- ── Commands & Settings ──────────────────────────────────────────────────────
command.add(nil, {
  ["ai-branch:cycle-mode"] = function()
    local order = { "ask", "always", "off" }
    local cur = config.ai_sidebar.branch_isolation or "ask"
    local idx = 1
    for i, m in ipairs(order) do
      if m == cur then idx = i break end
    end
    local nxt = order[(idx % #order) + 1]
    config.ai_sidebar.branch_isolation = nxt
    local lbls = {
      ask = "Ask Permission Before Coding (Recommended)",
      always = "Always Isolate in Git Worktree",
      off = "Direct Mode (Uses AI Undo Checkpoints)",
    }
    core.log("[AI Branch] Isolation Mode: %s", lbls[nxt] or nxt)
    core.redraw = true
  end,
})

local ok_s, settings = pcall(require, "plugins.settings")
if ok_s and type(settings) == "table" and settings.add then
  settings.add("AI Branch Isolation", {
    {
      label = "AI Git Branch Isolation Mode",
      description = "Run coding AI tasks in an isolated 'ai/...' Git worktree so your active branch stays untouched.",
      path = "ai_sidebar.branch_isolation",
      type = settings.type.SELECTION,
      default = "ask",
      values = {
        { "Ask Permission Before Coding (Recommended)", "ask" },
        { "Always Isolate Coding Tasks",                "always" },
        { "Off — Edit Directly (Uses AI Undo)",         "off" },
      },
    },
  })
end

core.ai_branch = AIBranch
return AIBranch
