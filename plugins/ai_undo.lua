-- mod-version:3
-- plugins/ai_undo.lua — Universal AI Coding Checkpoints, Diff Viewer & Rollback UI
-- Tracks pre/post file edits for ALL AI tools (Cloud API, CLI agents, Apply button),
-- restores files safely, reloads open Lite XL buffers, and offers 1-click Undo / Redo.

local core     = require "core"
local common   = require "core.common"
local command  = require "core.command"
local config   = require "core.config"
local style    = require "core.style"
local system   = require "system"
local renderer = require "renderer"
local process  = require "process"
local keymap   = require "core.keymap"
local RootView = require "core.rootview"

local AIUndo = {
  checkpoints     = {},    -- cached summary list (newest first) for current project
  detailed_cache  = {},    -- cp_id -> detailed checkpoint table with diffs
  show_modal      = false,
  selected_cp_id  = nil,
  selected_file   = nil,
  diff_scroll     = 0,
  cp_scroll       = 0,
  busy            = false,
  _modal_rect     = nil,
  _btns           = {},
  _turn_counter   = 0,
  _on_change_cbs  = {},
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
  return USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "ai_checkpoint_bridge.py"
end

local function run_bridge(args, callback)
  local script = bridge_script()
  if not system.get_file_info(script) then
    if callback then callback(nil, "ai_checkpoint_bridge.py not found") end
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
    if callback then callback(nil, tostring(err or "Failed to launch checkpoint bridge")) end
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
    while true do
      local ch = p:read_stdout(32768)
      if not ch or #ch == 0 then break end
      out = out .. ch
    end
    while true do
      local ech = p:read_stderr(8192)
      if not ech or #ech == 0 then break end
      err_b = err_b .. ech
    end
    local ok_j, json = pcall(require, "plugins.lsp.json")
    local parsed = nil
    if ok_j and json and json.decode and out:match("%S") then
      local pok, res = pcall(json.decode, out)
      if pok and type(res) == "table" then parsed = res end
    end
    local rc = p:returncode() or 0
    if rc ~= 0 or not parsed then
      local msg = (parsed and parsed.error) or (err_b:match("%S") and err_b) or ("Checkpoint bridge failed (rc=" .. tostring(rc) .. ")")
      if callback then callback(nil, msg) end
    else
      if callback then callback(parsed, nil) end
    end
  end)
end

local function sync_open_docs_after_disk_change(files_list)
  if type(files_list) ~= "table" then return end
  local by_abs = {}
  for _, f in ipairs(files_list) do
    if f.abs_path then
      local np = common.normalize_path(f.abs_path)
      if np then
        by_abs[PLATFORM == "Windows" and np:lower() or np] = f
      end
    end
  end
  for _, doc in ipairs(core.docs or {}) do
    if doc.abs_filename then
      local np = common.normalize_path(doc.abs_filename)
      local key = np and (PLATFORM == "Windows" and np:lower() or np) or nil
      local info = key and by_abs[key]
      if info then
        if info.action == "deleted" then
          -- File created by AI was removed during undo: close clean view or mark empty
          if not doc:is_dirty() then
            doc:remove(1, 1, math.huge, math.huge)
            doc:clean()
          end
        else
          pcall(function() doc:reload() end)
        end
      end
    end
  end
  core.redraw = true
end

function AIUndo.on_change(cb)
  if type(cb) == "function" then
    AIUndo._on_change_cbs[#AIUndo._on_change_cbs + 1] = cb
  end
end

local function emit_changed(cp_id, is_undone)
  for _, cb in ipairs(AIUndo._on_change_cbs) do
    pcall(cb, cp_id, is_undone)
  end
end

function AIUndo.next_turn_id()
  AIUndo._turn_counter = AIUndo._turn_counter + 1
  return string.format("cp_%d_%d", os.time(), AIUndo._turn_counter)
end

function AIUndo.begin_turn(project_dir, tool_id, prompt, callback)
  local turn_id = AIUndo.next_turn_id()
  local ws = (project_dir and project_dir ~= "") and project_dir or (core.project_dir or ".")
  run_bridge({ "--begin", "--workspace", ws, "--turn-id", turn_id }, function(res, err)
    if callback then callback(turn_id, res, err) end
  end)
  return turn_id
end

function AIUndo.finalize_turn(turn_id, project_dir, tool_id, prompt, callback)
  if not turn_id or turn_id == "" then
    if callback then callback(nil, nil) end
    return
  end
  local ws = (project_dir and project_dir ~= "") and project_dir or (core.project_dir or ".")
  run_bridge({
    "--finalize",
    "--workspace", ws,
    "--turn-id", turn_id,
    "--tool", tool_id or "ai",
    "--prompt", tostring(prompt or ""):sub(1, 180),
  }, function(res, err)
    if res and res.checkpoint_id and (res.changed_count or 0) > 0 then
      AIUndo.detailed_cache[res.checkpoint_id] = nil
      AIUndo.refresh_list(ws)
    end
    if callback then callback(res, err) end
  end)
end

function AIUndo.record_manual_edit(project_dir, abs_file, before_text, tool_id, prompt, callback)
  if not abs_file or abs_file == "" then
    if callback then callback(nil, "No file path") end
    return
  end
  local ws = (project_dir and project_dir ~= "") and project_dir or (core.project_dir or ".")
  local turn_id = AIUndo.next_turn_id()
  local tmp_dir = USERDIR .. PATHSEP .. "tempfiles"
  pcall(system.mkdir, tmp_dir)
  local tmp_before = tmp_dir .. PATHSEP .. "undo_before_" .. turn_id .. ".tmp"
  local f = io.open(tmp_before, "wb")
  if f then
    f:write(before_text or "")
    f:close()
  end
  run_bridge({
    "--record-manual",
    "--workspace", ws,
    "--turn-id", turn_id,
    "--file", abs_file,
    "--before-file", tmp_before,
    "--tool", tool_id or "apply",
    "--prompt", tostring(prompt or "Applied AI code edit"):sub(1, 180),
  }, function(res, err)
    pcall(os.remove, tmp_before)
    if res and res.checkpoint_id and (res.changed_count or 0) > 0 then
      AIUndo.refresh_list(ws)
    end
    if callback then callback(res, err) end
  end)
end

function AIUndo.refresh_list(project_dir, callback)
  local ws = (project_dir and project_dir ~= "") and project_dir or (core.project_dir or ".")
  run_bridge({ "--list", "--workspace", ws }, function(res, err)
    if res and type(res.checkpoints) == "table" then
      AIUndo.checkpoints = res.checkpoints
      core.redraw = true
    end
    if callback then callback(res and res.checkpoints or AIUndo.checkpoints, err) end
  end)
end

function AIUndo.load_detail(cp_id, callback)
  if not cp_id then return end
  if AIUndo.detailed_cache[cp_id] then
    if callback then callback(AIUndo.detailed_cache[cp_id], nil) end
    return
  end
  run_bridge({ "--diff", "--checkpoint", cp_id, "--workspace", core.project_dir or "." }, function(res, err)
    if res and res.checkpoint then
      AIUndo.detailed_cache[cp_id] = res.checkpoint
      core.redraw = true
      if callback then callback(res.checkpoint, nil) end
    else
      if callback then callback(nil, err) end
    end
  end)
end

function AIUndo.latest_active_checkpoint()
  for _, cp in ipairs(AIUndo.checkpoints) do
    if not cp.undone and (cp.changed_count or 0) > 0 then
      return cp
    end
  end
  return nil
end

function AIUndo.latest_undone_checkpoint()
  for _, cp in ipairs(AIUndo.checkpoints) do
    if cp.undone and (cp.changed_count or 0) > 0 then
      return cp
    end
  end
  return nil
end

function AIUndo.undo_checkpoint(cp_id, rel_path, callback)
  if AIUndo.busy or not cp_id then return end
  AIUndo.busy = true
  local args = { "--undo", "--checkpoint", cp_id, "--workspace", core.project_dir or "." }
  if rel_path and rel_path ~= "" then
    table.insert(args, "--file")
    table.insert(args, rel_path)
  end
  run_bridge(args, function(res, err)
    AIUndo.busy = false
    if not res or not res.ok then
      core.error("[AI Undo] Rollback failed: %s", tostring(err or "unknown error"))
      if callback then callback(nil, err) end
      return
    end
    sync_open_docs_after_disk_change(res.files)
    AIUndo.detailed_cache[cp_id] = nil
    for _, cp in ipairs(AIUndo.checkpoints) do
      if cp.id == cp_id and not rel_path then
        cp.undone = res.cp_undone == true
      end
    end
    if AIUndo.show_modal then
      AIUndo.load_detail(cp_id)
    end
    AIUndo.refresh_list(core.project_dir or ".")
    emit_changed(cp_id, res.cp_undone == true)

    local n = res.acted_count or #(res.files or {})
    core.log("[AI Undo] Reverted %d file(s) from checkpoint %s.", n, cp_id)
    if core.notify then
      core.notify({
        title = rel_path and ("Reverted " .. common.basename(rel_path)) or string.format("Reverted %d AI Edit%s", n, n == 1 and "" or "s"),
        message = "Workspace files restored to pre-AI state.",
        kind = "info",
        source = "AI Undo",
        action = {
          label = "Redo",
          callback = function()
            AIUndo.redo_checkpoint(cp_id, rel_path)
          end
        }
      })
    end
    if callback then callback(res, nil) end
  end)
end

function AIUndo.redo_checkpoint(cp_id, rel_path, callback)
  if AIUndo.busy or not cp_id then return end
  AIUndo.busy = true
  local args = { "--redo", "--checkpoint", cp_id, "--workspace", core.project_dir or "." }
  if rel_path and rel_path ~= "" then
    table.insert(args, "--file")
    table.insert(args, rel_path)
  end
  run_bridge(args, function(res, err)
    AIUndo.busy = false
    if not res or not res.ok then
      core.error("[AI Undo] Redo failed: %s", tostring(err or "unknown error"))
      if callback then callback(nil, err) end
      return
    end
    sync_open_docs_after_disk_change(res.files)
    AIUndo.detailed_cache[cp_id] = nil
    if AIUndo.show_modal then
      AIUndo.load_detail(cp_id)
    end
    AIUndo.refresh_list(core.project_dir or ".")
    emit_changed(cp_id, res.cp_undone == true)

    local n = res.acted_count or #(res.files or {})
    core.log("[AI Undo] Re-applied %d file(s) from checkpoint %s.", n, cp_id)
    if core.notify then
      core.notify({
        title = rel_path and ("Restored " .. common.basename(rel_path)) or string.format("Re-applied %d AI Edit%s", n, n == 1 and "" or "s"),
        message = "AI edits restored cleanly.",
        kind = "success",
        source = "AI Undo",
      })
    end
    if callback then callback(res, nil) end
  end)
end

function AIUndo.open_review_modal(cp_id)
  AIUndo.show_modal = true
  AIUndo.diff_scroll = 0
  AIUndo.cp_scroll = 0
  if cp_id then
    AIUndo.selected_cp_id = cp_id
    AIUndo.selected_file = nil
    AIUndo.load_detail(cp_id)
  end
  AIUndo.refresh_list(core.project_dir or ".", function(list)
    if not AIUndo.selected_cp_id and list and list[1] then
      AIUndo.selected_cp_id = list[1].id
      AIUndo.load_detail(list[1].id)
    elseif AIUndo.selected_cp_id then
      AIUndo.load_detail(AIUndo.selected_cp_id)
    end
  end)
  core.redraw = true
end

-- ── Theme & Modal Review Renderer ────────────────────────────────────────────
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

local function draw_review_modal(root_w, root_h)
  if not AIUndo.show_modal then
    AIUndo._modal_rect = nil
    AIUndo._btns = {}
    return
  end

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

  local mw = math.min(920 * SCALE, math.max(460 * SCALE, math.floor(root_w * 0.84)))
  local mh = math.min(620 * SCALE, math.max(320 * SCALE, math.floor(root_h * 0.82)))
  local mx = math.floor((root_w - mw) / 2)
  local my = math.floor((root_h - mh) / 2)

  AIUndo._modal_rect = { x = mx, y = my, w = mw, h = mh }
  AIUndo._btns = {}

  renderer.draw_rect(mx, my, mw, mh, bg)
  draw_outline(mx, my, mw, mh, border)

  local font = style.font
  local cfont = style.code_font or style.font
  local lh = font:get_height() + 4 * SCALE
  local clh = cfont:get_height() + 2 * SCALE
  local pad = 12 * SCALE

  -- Header
  local hdr_h = lh + 12 * SCALE
  renderer.draw_rect(mx, my, mw, hdr_h, hdr)
  renderer.draw_rect(mx, my + hdr_h - 1, mw, 1, border)
  renderer.draw_text(font, "AI Coding Checkpoints & Rollback", mx + pad, my + 6 * SCALE, fg)

  local close_w = 24 * SCALE
  local close_x = mx + mw - pad - close_w
  renderer.draw_rect(close_x, my + 4 * SCALE, close_w, hdr_h - 8 * SCALE, btn_bg)
  renderer.draw_text(font, "x", close_x + 8 * SCALE, my + 6 * SCALE, muted)
  table.insert(AIUndo._btns, { kind = "close", x = close_x, y = my + 4 * SCALE, w = close_w, h = hdr_h - 8 * SCALE })

  -- Split left checkpoint list / right diff + actions
  local body_y = my + hdr_h
  local body_h = mh - hdr_h
  local left_w = math.floor(mw * 0.34)
  local right_x = mx + left_w
  local right_w = mw - left_w

  renderer.draw_rect(mx, body_y, left_w, body_h, hdr)
  renderer.draw_rect(right_x, body_y, 1, body_h, border)

  -- Left: Checkpoints
  core.push_clip_rect(mx + 4 * SCALE, body_y + 4 * SCALE, left_w - 8 * SCALE, body_h - 8 * SCALE)
  local cy = body_y + 8 * SCALE - (AIUndo.cp_scroll or 0)
  if #AIUndo.checkpoints == 0 then
    renderer.draw_text(font, "No AI edits recorded yet.", mx + pad, body_y + 20 * SCALE, muted)
  else
    for _, cp in ipairs(AIUndo.checkpoints) do
      local is_sel = (cp.id == AIUndo.selected_cp_id)
      local item_h = lh * 2 + 12 * SCALE
      if cy + item_h >= body_y and cy <= body_y + body_h then
        renderer.draw_rect(mx + 6 * SCALE, cy, left_w - 12 * SCALE, item_h, is_sel and btn_bg or bg)
        draw_outline(mx + 6 * SCALE, cy, left_w - 12 * SCALE, item_h, is_sel and accent or border)
        local st_lbl = cp.undone and "[UNDONE]" or string.format("%d file%s", cp.changed_count or 0, (cp.changed_count == 1) and "" or "s")
        local st_col = cp.undone and muted or accent
        local p_str = trunc(font, cp.prompt ~= "" and cp.prompt or (cp.tool .. " edit"), left_w - 28 * SCALE)
        renderer.draw_text(font, p_str, mx + 12 * SCALE, cy + 5 * SCALE, fg)
        local sub = string.format("%s · +%d -%d", st_lbl, cp.total_added or 0, cp.total_removed or 0)
        renderer.draw_text(font, trunc(font, sub, left_w - 24 * SCALE), mx + 12 * SCALE, cy + 7 * SCALE + lh, st_col)
        table.insert(AIUndo._btns, {
          kind = "select_cp", cp_id = cp.id,
          x = mx + 6 * SCALE, y = cy, w = left_w - 12 * SCALE, h = item_h
        })
      end
      cy = cy + item_h + 6 * SCALE
    end
  end
  core.pop_clip_rect()

  -- Right: Details + Diff
  local detail = AIUndo.selected_cp_id and AIUndo.detailed_cache[AIUndo.selected_cp_id]
  if not detail then
    local msg = AIUndo.selected_cp_id and "Loading checkpoint diff..." or "Select a checkpoint to inspect or undo AI changes."
    renderer.draw_text(font, msg, right_x + pad, body_y + pad, muted)
    return
  end

  local rx = right_x + pad
  local rw = right_w - pad * 2
  local ry = body_y + pad

  -- Whole-turn Undo / Redo button
  local turn_btn_lbl = detail.undone and "Redo Entire Turn" or "Undo Entire Turn"
  local turn_btn_col = detail.undone and good or bad
  local tw = font:get_width(turn_btn_lbl) + 18 * SCALE
  local th = lh + 4 * SCALE
  local tx = right_x + right_w - pad - tw
  renderer.draw_rect(tx, ry, tw, th, btn_bg)
  draw_outline(tx, ry, tw, th, turn_btn_col)
  renderer.draw_text(font, turn_btn_lbl, tx + 9 * SCALE, ry + 2 * SCALE, turn_btn_col)
  table.insert(AIUndo._btns, {
    kind = detail.undone and "redo_cp" or "undo_cp",
    cp_id = detail.id,
    x = tx, y = ry, w = tw, h = th
  })

  local hdr_info = string.format("%s · +%d / -%d lines", tostring(detail.tool or "AI"), detail.total_added or 0, detail.total_removed or 0)
  renderer.draw_text(font, hdr_info, rx, ry + 2 * SCALE, fg)
  ry = ry + th + 8 * SCALE

  -- File list
  local files = detail.files or {}
  if not AIUndo.selected_file and files[1] then
    AIUndo.selected_file = files[1].path
  end

  local active_diff = ""
  for _, cf in ipairs(files) do
    local is_f_sel = (cf.path == AIUndo.selected_file)
    if is_f_sel then active_diff = cf.diff or "" end

    local row_h = lh + 4 * SCALE
    renderer.draw_rect(rx, ry, rw, row_h, is_f_sel and btn_bg or hdr)
    draw_outline(rx, ry, rw, row_h, is_f_sel and accent or border)

    local tag = (cf.status == "created" and "NEW") or (cf.status == "deleted" and "DEL") or "MOD"
    local tcol = (cf.status == "created" and good) or (cf.status == "deleted" and bad) or warn
    renderer.draw_text(font, tag, rx + 6 * SCALE, ry + 2 * SCALE, tcol)

    local act_lbl = cf.undone and "Redo" or "Undo"
    local act_col = cf.undone and good or bad
    local aw = font:get_width(act_lbl) + 14 * SCALE
    local ax = rx + rw - aw - 4 * SCALE
    renderer.draw_rect(ax, ry + 2 * SCALE, aw, row_h - 4 * SCALE, bg)
    draw_outline(ax, ry + 2 * SCALE, aw, row_h - 4 * SCALE, act_col)
    renderer.draw_text(font, act_lbl, ax + 7 * SCALE, ry + 2 * SCALE, act_col)
    table.insert(AIUndo._btns, {
      kind = cf.undone and "redo_file" or "undo_file",
      cp_id = detail.id, rel_path = cf.path,
      x = ax, y = ry + 2 * SCALE, w = aw, h = row_h - 4 * SCALE
    })

    local fstat = string.format(" +%d -%d", cf.added or 0, cf.removed or 0)
    local sw = font:get_width(fstat) + 8 * SCALE
    local fname_max = math.max(60 * SCALE, ax - (rx + 42 * SCALE) - sw)
    renderer.draw_text(font, trunc(font, cf.path, fname_max), rx + 42 * SCALE, ry + 2 * SCALE, cf.undone and muted or fg)
    renderer.draw_text(font, fstat, ax - sw, ry + 2 * SCALE, muted)
    table.insert(AIUndo._btns, {
      kind = "select_file", path = cf.path,
      x = rx, y = ry, w = ax - rx - 4 * SCALE, h = row_h
    })

    ry = ry + row_h + 4 * SCALE
  end

  -- Diff viewer area
  ry = ry + 4 * SCALE
  local diff_h = math.max(60 * SCALE, (my + mh - pad) - ry)
  renderer.draw_rect(rx, ry, rw, diff_h, style.background)
  draw_outline(rx, ry, rw, diff_h, border)

  core.push_clip_rect(rx + 2 * SCALE, ry + 2 * SCALE, rw - 4 * SCALE, diff_h - 4 * SCALE)
  local dy = ry + 6 * SCALE - (AIUndo.diff_scroll or 0)
  if active_diff == "" then
    renderer.draw_text(cfont, "(No text diff available)", rx + 8 * SCALE, dy, muted)
  else
    for line in (active_diff .. "\n"):gmatch("([^\r\n]*)\n") do
      if dy + clh >= ry and dy <= ry + diff_h then
        local lcol = muted
        if line:sub(1, 1) == "+" and not line:match("^%+%+%+") then
          lcol = good
        elseif line:sub(1, 1) == "-" and not line:match("^%-%-%-") then
          lcol = bad
        elseif line:match("^@@") then
          lcol = accent
        end
        renderer.draw_text(cfont, line, rx + 8 * SCALE, dy, lcol)
      end
      dy = dy + clh
    end
  end
  core.pop_clip_rect()
end

-- ── RootView Modal Interception ──────────────────────────────────────────────
local orig_root_draw = RootView.draw
function RootView:draw(...)
  orig_root_draw(self, ...)
  if AIUndo.show_modal then
    draw_review_modal(self.size.x, self.size.y)
  end
end

local orig_root_pressed = RootView.on_mouse_pressed
function RootView:on_mouse_pressed(button, x, y, clicks, ...)
  if AIUndo.show_modal then
    if not pt_in(AIUndo._modal_rect, x, y) then
      AIUndo.show_modal = false
      core.redraw = true
      return true
    end
    for _, b in ipairs(AIUndo._btns) do
      if pt_in(b, x, y) then
        if b.kind == "close" then
          AIUndo.show_modal = false
          core.redraw = true
        elseif b.kind == "select_cp" then
          AIUndo.selected_cp_id = b.cp_id
          AIUndo.selected_file = nil
          AIUndo.diff_scroll = 0
          AIUndo.load_detail(b.cp_id)
          core.redraw = true
        elseif b.kind == "select_file" then
          AIUndo.selected_file = b.path
          AIUndo.diff_scroll = 0
          core.redraw = true
        elseif b.kind == "undo_cp" then
          AIUndo.undo_checkpoint(b.cp_id)
        elseif b.kind == "redo_cp" then
          AIUndo.redo_checkpoint(b.cp_id)
        elseif b.kind == "undo_file" then
          AIUndo.undo_checkpoint(b.cp_id, b.rel_path)
        elseif b.kind == "redo_file" then
          AIUndo.redo_checkpoint(b.cp_id, b.rel_path)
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
  if AIUndo.show_modal and pt_in(AIUndo._modal_rect, self.mouse.x, self.mouse.y) then
    local r = AIUndo._modal_rect
    local left_edge = r.x + math.floor(r.w * 0.34)
    if self.mouse.x < left_edge then
      AIUndo.cp_scroll = math.max(0, (AIUndo.cp_scroll or 0) - y * 28 * SCALE)
    else
      AIUndo.diff_scroll = math.max(0, (AIUndo.diff_scroll or 0) - y * 36 * SCALE)
    end
    core.redraw = true
    return true
  end
  return orig_root_wheel(self, y, x, dx, dy, ...)
end

-- ── Commands & Keybindings ───────────────────────────────────────────────────
command.add(nil, {
  ["ai-undo:undo-last"] = function()
    local cp = AIUndo.latest_active_checkpoint()
    if cp then
      AIUndo.undo_checkpoint(cp.id)
    else
      AIUndo.refresh_list(core.project_dir or ".", function()
        local fresh = AIUndo.latest_active_checkpoint()
        if fresh then
          AIUndo.undo_checkpoint(fresh.id)
        else
          core.log("[AI Undo] No active AI code edits to undo.")
        end
      end)
    end
  end,

  ["ai-undo:redo-last"] = function()
    local cp = AIUndo.latest_undone_checkpoint()
    if cp then
      AIUndo.redo_checkpoint(cp.id)
    else
      core.log("[AI Undo] No undone AI code edits to redo.")
    end
  end,

  ["ai-undo:review-changes"] = function()
    AIUndo.open_review_modal()
  end,
})

keymap.add({
  ["ctrl+alt+z"] = "ai-undo:undo-last",
  ["ctrl+alt+y"] = "ai-undo:redo-last",
})

-- Initial lightweight refresh once editor boots
core.add_thread(function()
  coroutine.yield(0.5)
  AIUndo.refresh_list(core.project_dir or ".")
end)

core.ai_undo = AIUndo
return AIUndo
