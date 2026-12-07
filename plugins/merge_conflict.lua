-- mod-version:3
-- VS Code-style Inline Merge Conflict Markers, Highlights & Resolution Actions
-- Detects Git conflict blocks (<<<<<<<, optional ||||||| diff3/zdiff3, =======, >>>>>>>),
-- highlights Current / Base / Incoming blocks, and draws clickable Accept Current,
-- Accept Incoming, and Accept Both CodeLens actions directly at conflict markers.

local core     = require "core"
local common   = require "core.common"
local command  = require "core.command"
local keymap   = require "core.keymap"
local style    = require "core.style"
local system   = require "system"
local Doc      = require "core.doc"
local DocView  = require "core.docview"
local git_core = require "libraries.git_core"

local function lum(c)
  if type(c) ~= "table" then return 0 end
  return (c[1] or 0) * 0.299 + (c[2] or 0) * 0.587 + (c[3] or 0) * 0.114
end

-- Theme-aware translucent lane colors (cached, zero per-frame allocations)
local COLORS = {
  cur_header_dark  = { 46, 160, 120, 92 },
  cur_body_dark    = { 46, 160, 120, 40 },
  cur_gutter       = { 63, 185, 132, 235 },

  base_header_dark = { 185, 145, 55, 72 },
  base_body_dark   = { 185, 145, 55, 32 },
  base_gutter      = { 215, 175, 70, 220 },

  sep_dark         = { 130, 140, 160, 55 },

  inc_header_dark  = { 60, 135, 225, 92 },
  inc_body_dark    = { 60, 135, 225, 40 },
  inc_gutter       = { 88, 166, 255, 235 },

  cur_header_light = { 32, 148, 102, 58 },
  cur_body_light   = { 32, 148, 102, 26 },
  inc_header_light = { 42, 118, 210, 58 },
  inc_body_light   = { 42, 118, 210, 26 },

  lens_bg_dark     = { 24, 28, 36, 238 },
  lens_border_dark = { 70, 82, 102, 220 },
  lens_bg_light    = { 242, 245, 250, 242 },
  lens_border_light= { 185, 195, 210, 230 },

  btn_cur          = { 63, 185, 132, 255 },
  btn_cur_bg       = { 46, 160, 120, 48 },
  btn_inc          = { 88, 166, 255, 255 },
  btn_inc_bg       = { 60, 135, 225, 48 },
  btn_both         = { 188, 140, 255, 255 },
  btn_both_bg      = { 155, 105, 230, 46 },
  btn_cmp          = { 210, 175, 90, 255 },
  btn_stage        = { 72, 195, 115, 255 },
  btn_warn         = { 240, 160, 65, 255 },
  hover_bg         = { 255, 255, 255, 36 },
  hover_bg_light   = { 0, 0, 0, 24 },
  white            = { 255, 255, 255, 255 },
}

-- Weak-keyed conflict cache per Doc keyed by change_id + line count
local _doc_conflict_cache = setmetatable({}, { __mode = "k" })
local _doc_status_probe   = setmetatable({}, { __mode = "k" })

local UNMERGED_CODES = {
  UU = true, AA = true, DD = true, DU = true, UD = true, AU = true, UA = true,
}

local function is_unmerged_code(code)
  return code ~= nil and UNMERGED_CODES[code] == true
end

local function norm_abs(p)
  if not p then return "" end
  return p:lower():gsub("[/\\]+", PATHSEP)
end

local function get_doc_conflicts(doc)
  if not doc or not doc.lines then return {} end
  local cid = doc.get_change_id and doc:get_change_id() or 0
  local nlines = #doc.lines
  local cached = _doc_conflict_cache[doc]
  if cached and cached.cid == cid and cached.nlines == nlines then
    return cached.conflicts
  end
  local conflicts = git_core.parse_conflicts(doc.lines)
  if #conflicts > 0 then
    doc._had_merge_conflicts = true
  end
  _doc_conflict_cache[doc] = { cid = cid, nlines = nlines, conflicts = conflicts }
  return conflicts
end

local function ensure_doc_git_status(doc, force)
  if not doc or not doc.abs_filename or doc.abs_filename == "" then return end
  local now = system.get_time()
  local cid = doc.get_change_id and doc:get_change_id() or 0
  local st = _doc_status_probe[doc]
  if st and st.pending then return end
  if not force and st and st.cid == cid and (now - st.at) < 4.0 then return end

  _doc_status_probe[doc] = { pending = true, cid = cid, at = now }
  local abs = doc.abs_filename
  git_core.get_file_git_status(abs, function(code)
    _doc_status_probe[doc] = { pending = false, cid = doc.get_change_id and doc:get_change_id() or cid, at = system.get_time() }
    doc._git_file_code = code
    local key = norm_abs(abs)
    core.git_conflict_files = core.git_conflict_files or {}
    if is_unmerged_code(code) then
      core.git_conflict_files[key] = code
      doc._had_merge_conflicts = true
    else
      core.git_conflict_files[key] = nil
      -- Clear sticky resolved state once staged or clean in git and saved
      if not doc:is_dirty() and (not code or code:sub(2, 2) == " ") then
        doc._had_merge_conflicts = false
      end
    end
    core.redraw = true
  end)
end

-- Returns role + conflict object for a specific line number inside `conflicts`
local function classify_line(conflicts, line)
  if not conflicts or #conflicts == 0 then return nil, nil end
  for _, c in ipairs(conflicts) do
    if line >= c.head_line and line <= c.end_line then
      if line == c.head_line then return "cur_head", c
      elseif c.base_line and line == c.base_line then return "base_head", c
      elseif line == c.sep_line then return "sep", c
      elseif line == c.end_line then return "inc_head", c
      elseif c.base_line and line > c.base_line and line < c.sep_line then return "base_body", c
      elseif line < (c.base_line or c.sep_line) then return "cur_body", c
      else return "inc_body", c end
    elseif line < c.head_line then
      break
    end
  end
  return nil, nil
end

local function active_conflict_at_cursor(doc, conflicts)
  if not doc or not conflicts or #conflicts == 0 then return nil, 1 end
  local line = doc:get_selection()
  for idx, c in ipairs(conflicts) do
    if line >= c.head_line and line <= c.end_line then
      return c, idx
    end
  end
  -- Otherwise pick next upcoming conflict after cursor, or first
  for idx, c in ipairs(conflicts) do
    if c.head_line >= line then
      return c, idx
    end
  end
  return conflicts[1], 1
end

local function refresh_git_ecosystem(cwd)
  if cwd and cwd ~= "" then
    git_core.get_repo_summary(cwd, function(summary)
      if not summary then return end
      local base = summary.repo_root or cwd
      local c_map = {}
      for _, entry in ipairs(summary.conflicts or {}) do
        local full = norm_abs(base .. PATHSEP .. entry.path:gsub("[/\\]+", PATHSEP))
        c_map[full] = entry.code
      end
      core.git_conflict_files = c_map
      if core.refresh_git_status_indicator then
        core.refresh_git_status_indicator()
      end
      core.redraw = true
    end)
  end
  if command.map["git-timeline:refresh"] then
    pcall(command.perform, "git-timeline:refresh")
  end
end

local function open_compare_diff(doc, conflict)
  if not doc or not conflict then return end
  local diff_text = git_core.build_compare_diff(doc, conflict)
  local ok_dv, GitDiffView = pcall(require, "plugins.git_diff_view")
  if not ok_dv or not GitDiffView then
    core.warn("Compare diff view plugin not available")
    return
  end
  for _, v in ipairs(core.root_view.root_node:get_children()) do
    if v:is(GitDiffView) and v._is_conflict_compare then
      local v_node = core.root_view.root_node:get_node_for_view(v)
      if v_node then v_node:close_view(core.root_view.root_node, v) end
    end
  end
  local base_name = (doc.filename or doc.abs_filename or "Conflict"):match("[^/\\]+$") or "Conflict"
  local view = GitDiffView(diff_text, base_name .. " (Current vs Incoming)")
  view._is_conflict_compare = true
  local node = core.root_view:get_primary_node()
  node:add_view(view)
  core.redraw = true
end

local function jump_to_conflict(dv, delta)
  if not dv or not dv.doc then return end
  local conflicts = get_doc_conflicts(dv.doc)
  if #conflicts == 0 then
    core.log("No merge conflicts in this file")
    return
  end
  local line = dv.doc:get_selection()
  local target = nil
  if delta > 0 then
    for _, c in ipairs(conflicts) do
      if c.head_line > line then target = c; break end
    end
    target = target or conflicts[1]
  else
    for i = #conflicts, 1, -1 do
      if conflicts[i].head_line < line then target = conflicts[i]; break end
    end
    target = target or conflicts[#conflicts]
  end
  if target then
    dv.doc:set_selection(target.head_line, 1, target.head_line, 1)
    dv:scroll_to_line(target.head_line, false, false)
    core.redraw = true
  end
end

local function stage_doc_resolved(doc)
  if not doc or not doc.abs_filename then return end

  if doc:is_dirty() then
    pcall(function() doc:save() end)
  end

  local conflicts = get_doc_conflicts(doc)
  if #conflicts > 0 then
    core.warn("Resolve all %d remaining conflict marker(s) before staging.", #conflicts)
    return
  end

  -- Run `git add` in the file's own parent directory using its basename so
  -- nested repos, UNC/WSL paths, or multi-folder workspaces always stage reliably.
  local file_dir  = doc.abs_filename:match("^(.*)[/\\][^/\\]+$") or core.project_dir or ""
  local file_name = doc.abs_filename:match("[^/\\]+$") or doc.abs_filename
  git_core.stage_file(file_dir, file_name, function(_, err)
    if err then
      core.error("Failed to stage %s: %s", file_name, tostring(err))
    else
      core.log("Staged resolved file: %s", file_name)
      doc._had_merge_conflicts = false
      doc._git_file_code = "M "
      _doc_status_probe[doc] = { pending = false, cid = doc.get_change_id and doc:get_change_id() or 0, at = system.get_time() }
      if core.git_conflict_files then
        core.git_conflict_files[norm_abs(doc.abs_filename)] = nil
      end
      refresh_git_ecosystem(core.project_dir or file_dir)
      core.redraw = true
    end
  end)
end

local function resolve_unmerged_whole_file(doc, side)
  if not doc or not doc.abs_filename then return end
  local file_dir  = doc.abs_filename:match("^(.*)[/\\][^/\\]+$") or core.project_dir or ""
  local file_name = doc.abs_filename:match("[^/\\]+$") or doc.abs_filename
  local fn = (side == "ours") and git_core.resolve_ours or git_core.resolve_theirs
  fn(file_dir, file_name, function(_, err)
    if err then
      core.error("Failed to apply --%s on %s: %s", side, file_name, tostring(err))
    else
      pcall(function() doc:reload() end)
      doc._had_merge_conflicts = false
      doc._git_file_code = "M "
      core.log("Resolved %s using --%s and staged.", file_name, side)
      refresh_git_ecosystem(core.project_dir or file_dir)
    end
  end)
end

--------------------------------------------------------------------------------
-- UI Drawing & CodeLens Pills inside DocView
--------------------------------------------------------------------------------

local function get_lens_font(dv)
  local base = dv:get_font()
  local sz = math.max(9, math.floor(((base.get_size and base:get_size()) or 14) * 0.84))
  if dv._conflict_lens_font and dv._conflict_lens_sz == sz then
    return dv._conflict_lens_font
  end
  local f = base
  pcall(function()
    if base.copy then f = base:copy(sz) end
  end)
  dv._conflict_lens_font = f
  dv._conflict_lens_sz = sz
  return f
end

local function draw_pill_btn(rects, hover_id, id, font, label, x, y, h, fg, bg, is_light, payload)
  local pad_x = math.floor(6 * SCALE)
  local w = math.ceil(font:get_width(label) + pad_x * 2)
  local is_hov = (hover_id == id)
  local draw_bg = is_hov and (is_light and COLORS.hover_bg_light or COLORS.hover_bg) or bg
  if draw_bg then
    renderer.draw_rect(x, y, w, h, draw_bg)
  end
  renderer.draw_text(font, label, x + pad_x, y + math.floor((h - font:get_height()) * 0.5), fg)
  rects[#rects + 1] = { id = id, x = x, y = y, w = w, h = h, payload = payload }
  return x + w
end

local orig_draw = DocView.draw
function DocView:draw(...)
  self._conflict_btn_rects = {}
  return orig_draw(self, ...)
end

local orig_draw_line_body = DocView.draw_line_body
function DocView:draw_line_body(line, x, y, ...)
  local conflicts = get_doc_conflicts(self.doc)
  local role = classify_line(conflicts, line)
  if role then
    local is_light = lum(style.background) > 128
    local lh = self:get_line_height()
    local gw = self:get_gutter_width()
    local bx = self.position.x + gw
    local bw = math.max(0, self.size.x - gw)
    local col = nil
    if role == "cur_head" then
      col = is_light and COLORS.cur_header_light or COLORS.cur_header_dark
    elseif role == "cur_body" then
      col = is_light and COLORS.cur_body_light or COLORS.cur_body_dark
    elseif role == "base_head" then
      col = COLORS.base_header_dark
    elseif role == "base_body" then
      col = COLORS.base_body_dark
    elseif role == "sep" then
      col = COLORS.sep_dark
    elseif role == "inc_head" then
      col = is_light and COLORS.inc_header_light or COLORS.inc_header_dark
    elseif role == "inc_body" then
      col = is_light and COLORS.inc_body_light or COLORS.inc_body_dark
    end
    if col then
      renderer.draw_rect(bx, y, bw, lh, col)
    end
  end
  return orig_draw_line_body(self, line, x, y, ...)
end

local orig_draw_line_gutter = DocView.draw_line_gutter
function DocView:draw_line_gutter(line, x, y, width, ...)
  local lh = orig_draw_line_gutter(self, line, x, y, width, ...)
  local conflicts = get_doc_conflicts(self.doc)
  local role = classify_line(conflicts, line)
  if role then
    local bar_c
    if role == "cur_head" or role == "cur_body" then
      bar_c = COLORS.cur_gutter
    elseif role == "base_head" or role == "base_body" then
      bar_c = COLORS.base_gutter
    elseif role == "inc_head" or role == "inc_body" then
      bar_c = COLORS.inc_gutter
    else
      bar_c = COLORS.sep_dark
    end
    renderer.draw_rect(self.position.x, y, math.max(2, math.floor(3 * SCALE)), lh or self:get_line_height(), bar_c)
  end
  return lh
end

local orig_draw_overlay = DocView.draw_overlay
function DocView:draw_overlay(...)
  orig_draw_overlay(self, ...)
  if not self.doc then return end

  local conflicts = get_doc_conflicts(self.doc)
  ensure_doc_git_status(self.doc, false)

  local abs_k = self.doc.abs_filename and norm_abs(self.doc.abs_filename) or nil
  local unmerged_code = (abs_k and core.git_conflict_files and core.git_conflict_files[abs_k])
    or (is_unmerged_code(self.doc._git_file_code) and self.doc._git_file_code or nil)
  local show_resolved_bar = (#conflicts == 0) and (unmerged_code ~= nil or self.doc._had_merge_conflicts == true)

  if #conflicts == 0 and not show_resolved_bar then return end

  local is_light = lum(style.background) > 128
  local lens_bg = is_light and COLORS.lens_bg_light or COLORS.lens_bg_dark
  local lens_bd = is_light and COLORS.lens_border_light or COLORS.lens_border_dark
  local font = get_lens_font(self)
  local lh = self:get_line_height()
  local pill_h = math.max(math.floor(lh * 0.86), math.floor(font:get_height() + 4 * SCALE))
  local rects = self._conflict_btn_rects
  local hov = self._conflict_hover_id
  local gw = self:get_gutter_width()
  local view_left = self.position.x + gw + 4 * SCALE
  local view_right = self.position.x + self.size.x - 14 * SCALE

  -- 1. Render inline CodeLens action strip directly at each visible conflict's `<<<<<<<` header line
  if #conflicts > 0 then
    local minline, maxline = self:get_visible_line_range()
    local sep_w = font:get_width("|")
    local w_cur  = math.ceil(font:get_width("Accept Current")  + 12 * SCALE)
    local w_inc  = math.ceil(font:get_width("Accept Incoming") + 12 * SCALE)
    local w_both = math.ceil(font:get_width("Accept Both")     + 12 * SCALE)
    local w_cmp  = math.ceil(font:get_width("Compare")         + 10 * SCALE)
    local bar_w = w_cur + w_inc + w_both + w_cmp + sep_w * 3 + 8 * SCALE

    for idx, c in ipairs(conflicts) do
      if c.head_line >= minline and c.head_line <= maxline then
        local lx, ly = self:get_line_screen_position(c.head_line)
        local line_txt = (self.doc.lines[c.head_line] or ""):gsub("[\r\n]+$", "")
        local text_w = self:get_font():get_width(line_txt)
        local start_x = lx + text_w + 14 * SCALE
        if start_x + bar_w > view_right then
          start_x = math.max(view_left, view_right - bar_w)
        end
        local py = ly + math.floor((lh - pill_h) * 0.5)

        -- Framed backdrop strip so inline CodeLens stays crisp over long header lines
        renderer.draw_rect(start_x - 1, py - 1, bar_w + 2, pill_h + 2, lens_bd)
        renderer.draw_rect(start_x, py, bar_w, pill_h, lens_bg)

        local cx = start_x + 4 * SCALE
        cx = draw_pill_btn(rects, hov, "inline:cur:" .. idx, font, "Accept Current", cx, py, pill_h, COLORS.btn_cur, COLORS.btn_cur_bg, is_light, { action = "accept", mode = "current", conflict = c })
        renderer.draw_text(font, "|", cx, py + math.floor((pill_h - font:get_height()) * 0.5), style.dim)
        cx = cx + sep_w
        cx = draw_pill_btn(rects, hov, "inline:inc:" .. idx, font, "Accept Incoming", cx, py, pill_h, COLORS.btn_inc, COLORS.btn_inc_bg, is_light, { action = "accept", mode = "incoming", conflict = c })
        renderer.draw_text(font, "|", cx, py + math.floor((pill_h - font:get_height()) * 0.5), style.dim)
        cx = cx + sep_w
        cx = draw_pill_btn(rects, hov, "inline:both:" .. idx, font, "Accept Both", cx, py, pill_h, COLORS.btn_both, COLORS.btn_both_bg, is_light, { action = "accept", mode = "both", conflict = c })
        renderer.draw_text(font, "|", cx, py + math.floor((pill_h - font:get_height()) * 0.5), style.dim)
        cx = cx + sep_w
        draw_pill_btn(rects, hov, "inline:cmp:" .. idx, font, "Compare", cx, py, pill_h, COLORS.btn_cmp, nil, is_light, { action = "compare", conflict = c })
      end
    end
  end

  -- 2. Render compact Sticky Top Conflict Action Bar (always reachable during long/nested blocks or after final fix)
  local active_c, active_idx = active_conflict_at_cursor(self.doc, conflicts)
  local bar_top = self.position.y + math.floor(8 * SCALE)
  local bh = math.floor(font:get_height() + 10 * SCALE)
  local by = bar_top

  if #conflicts > 0 and active_c then
    local summary = string.format("⚡ %d/%d", active_idx, #conflicts)
    local w_sum  = math.ceil(font:get_width(summary) + 12 * SCALE)
    local w_prev = math.ceil(font:get_width("▲") + 10 * SCALE)
    local w_next = math.ceil(font:get_width("▼") + 10 * SCALE)
    local w_c1   = math.ceil(font:get_width("Current")  + 12 * SCALE)
    local w_c2   = math.ceil(font:get_width("Incoming") + 12 * SCALE)
    local w_c3   = math.ceil(font:get_width("Both")     + 12 * SCALE)
    local tot_w = w_sum + w_prev + w_next + w_c1 + w_c2 + w_c3 + 18 * SCALE
    local bx = math.max(view_left, view_right - tot_w)

    renderer.draw_rect(bx - 1, by - 1, tot_w + 2, bh + 2, lens_bd)
    renderer.draw_rect(bx, by, tot_w, bh, lens_bg)

    local cx = bx + 4 * SCALE
    local btn_y = by + 2 * SCALE
    local btn_h = bh - 4 * SCALE
    renderer.draw_text(font, summary, cx + 4 * SCALE, by + math.floor((bh - font:get_height()) * 0.5), COLORS.btn_cmp)
    cx = cx + w_sum + 2 * SCALE
    cx = draw_pill_btn(rects, hov, "bar:prev", font, "▲", cx, btn_y, btn_h, style.text, nil, is_light, { action = "prev" })
    cx = draw_pill_btn(rects, hov, "bar:next", font, "▼", cx, btn_y, btn_h, style.text, nil, is_light, { action = "next" })
    cx = cx + 4 * SCALE
    cx = draw_pill_btn(rects, hov, "bar:cur", font, "Current", cx, btn_y, btn_h, COLORS.btn_cur, COLORS.btn_cur_bg, is_light, { action = "accept", mode = "current", conflict = active_c })
    cx = cx + 2 * SCALE
    cx = draw_pill_btn(rects, hov, "bar:inc", font, "Incoming", cx, btn_y, btn_h, COLORS.btn_inc, COLORS.btn_inc_bg, is_light, { action = "accept", mode = "incoming", conflict = active_c })
    cx = cx + 2 * SCALE
    draw_pill_btn(rects, hov, "bar:both", font, "Both", cx, btn_y, btn_h, COLORS.btn_both, COLORS.btn_both_bg, is_light, { action = "accept", mode = "both", conflict = active_c })
  elseif show_resolved_bar then
    if unmerged_code == "DU" or unmerged_code == "UD" then
      local lbl = "⚠ Unmerged (" .. unmerged_code .. ")"
      local w_lbl  = math.ceil(font:get_width(lbl) + 12 * SCALE)
      local w_ours = math.ceil(font:get_width("Keep Ours") + 12 * SCALE)
      local w_thrs = math.ceil(font:get_width("Keep Theirs") + 12 * SCALE)
      local tot_w = w_lbl + w_ours + w_thrs + 14 * SCALE
      local bx = math.max(view_left, view_right - tot_w)
      renderer.draw_rect(bx - 1, by - 1, tot_w + 2, bh + 2, lens_bd)
      renderer.draw_rect(bx, by, tot_w, bh, lens_bg)
      local cx = bx + 6 * SCALE
      renderer.draw_text(font, lbl, cx, by + math.floor((bh - font:get_height()) * 0.5), COLORS.btn_warn)
      cx = cx + w_lbl
      local btn_y = by + 2 * SCALE
      local btn_h = bh - 4 * SCALE
      cx = draw_pill_btn(rects, hov, "bar:ours", font, "Keep Ours", cx, btn_y, btn_h, COLORS.btn_cur, COLORS.btn_cur_bg, is_light, { action = "ours" })
      cx = cx + 2 * SCALE
      draw_pill_btn(rects, hov, "bar:theirs", font, "Keep Theirs", cx, btn_y, btn_h, COLORS.btn_inc, COLORS.btn_inc_bg, is_light, { action = "theirs" })
    else
      local lbl = "✓ All markers resolved"
      local btn_lbl = self.doc:is_dirty() and "Save & Stage File" or "Stage Resolved File"
      local w_lbl = math.ceil(font:get_width(lbl) + 12 * SCALE)
      local w_btn = math.ceil(font:get_width(btn_lbl) + 14 * SCALE)
      local tot_w = w_lbl + w_btn + 12 * SCALE
      local bx = math.max(view_left, view_right - tot_w)
      renderer.draw_rect(bx - 1, by - 1, tot_w + 2, bh + 2, lens_bd)
      renderer.draw_rect(bx, by, tot_w, bh, lens_bg)
      local cx = bx + 6 * SCALE
      renderer.draw_text(font, lbl, cx, by + math.floor((bh - font:get_height()) * 0.5), COLORS.btn_stage)
      cx = cx + w_lbl
      draw_pill_btn(rects, hov, "bar:stage", font, btn_lbl, cx, by + 2 * SCALE, bh - 4 * SCALE, COLORS.btn_stage, COLORS.btn_cur_bg, is_light, { action = "stage" })
    end
  end
end

local function find_hit_rect(rects, x, y)
  if not rects then return nil end
  for _, r in ipairs(rects) do
    if x >= r.x and x <= (r.x + r.w) and y >= r.y and y <= (r.y + r.h) then
      return r
    end
  end
  return nil
end

local orig_on_mouse_moved = DocView.on_mouse_moved
function DocView:on_mouse_moved(x, y, dx, dy, ...)
  if not self.mouse_selecting and self._conflict_btn_rects and #self._conflict_btn_rects > 0 then
    local hit = find_hit_rect(self._conflict_btn_rects, x, y)
    if hit then
      self.cursor = "arrow"
      if self._conflict_hover_id ~= hit.id then
        self._conflict_hover_id = hit.id
        core.redraw = true
      end
      return
    elseif self._conflict_hover_id then
      self._conflict_hover_id = nil
      core.redraw = true
    end
  end
  return orig_on_mouse_moved(self, x, y, dx, dy, ...)
end

local orig_on_mouse_pressed = DocView.on_mouse_pressed
function DocView:on_mouse_pressed(button, x, y, clicks, ...)
  if button == "left" and self._conflict_btn_rects and #self._conflict_btn_rects > 0 then
    local hit = find_hit_rect(self._conflict_btn_rects, x, y)
    if hit and hit.payload then
      local p = hit.payload
      if p.action == "accept" then
        self.doc._had_merge_conflicts = true
        git_core.resolve_conflict(self.doc, p.conflict, p.mode)
        ensure_doc_git_status(self.doc, true)
        core.redraw = true
      elseif p.action == "compare" then
        open_compare_diff(self.doc, p.conflict)
      elseif p.action == "prev" then
        jump_to_conflict(self, -1)
      elseif p.action == "next" then
        jump_to_conflict(self, 1)
      elseif p.action == "stage" then
        stage_doc_resolved(self.doc)
      elseif p.action == "ours" then
        resolve_unmerged_whole_file(self.doc, "ours")
      elseif p.action == "theirs" then
        resolve_unmerged_whole_file(self.doc, "theirs")
      end
      return true
    end
  end
  return orig_on_mouse_pressed(self, button, x, y, clicks, ...)
end

-- Initial & periodic background refresh of repository conflict set so unmerged status stays current
core.add_thread(function()
  coroutine.yield(0.8)
  if core.project_dir then
    refresh_git_ecosystem(core.project_dir)
  end
end)

--------------------------------------------------------------------------------
-- Commands & Keybindings
--------------------------------------------------------------------------------

local function resolve_at_cursor(mode)
  local dv = core.active_view
  if not dv or not dv:is(DocView) or not dv.doc then return end
  local conflicts = get_doc_conflicts(dv.doc)
  if #conflicts == 0 then
    core.log("No merge conflicts found in active file")
    return
  end
  local c = active_conflict_at_cursor(dv.doc, conflicts)
  if c then
    dv.doc._had_merge_conflicts = true
    git_core.resolve_conflict(dv.doc, c, mode)
    ensure_doc_git_status(dv.doc, true)
    core.redraw = true
  end
end

local function resolve_all(mode)
  local dv = core.active_view
  if not dv or not dv:is(DocView) or not dv.doc then return end
  local conflicts = get_doc_conflicts(dv.doc)
  if #conflicts == 0 then
    core.log("No merge conflicts found in active file")
    return
  end
  dv.doc._had_merge_conflicts = true
  local n = git_core.resolve_all_conflicts(dv.doc, conflicts, mode)
  ensure_doc_git_status(dv.doc, true)
  core.log("Resolved %d merge conflict(s) (%s)", n, mode)
  core.redraw = true
end

-- Re-probe git status immediately after manual Ctrl+S save so Stage button reacts accurately
local orig_doc_save = Doc.save
function Doc:save(...)
  local res = { orig_doc_save(self, ...) }
  ensure_doc_git_status(self, true)
  return table.unpack(res)
end

command.add(function()
  return core.active_view and core.active_view:is(DocView)
end, {
  ["merge-conflict:accept-current"]      = function() resolve_at_cursor("current") end,
  ["merge-conflict:accept-incoming"]     = function() resolve_at_cursor("incoming") end,
  ["merge-conflict:accept-both"]         = function() resolve_at_cursor("both") end,
  ["merge-conflict:accept-all-current"]  = function() resolve_all("current") end,
  ["merge-conflict:accept-all-incoming"] = function() resolve_all("incoming") end,
  ["merge-conflict:accept-all-both"]     = function() resolve_all("both") end,
  ["merge-conflict:next-conflict"]       = function() jump_to_conflict(core.active_view, 1) end,
  ["merge-conflict:previous-conflict"]   = function() jump_to_conflict(core.active_view, -1) end,
  ["merge-conflict:compare"] = function()
    local dv = core.active_view
    local conflicts = get_doc_conflicts(dv.doc)
    local c = active_conflict_at_cursor(dv.doc, conflicts)
    if c then open_compare_diff(dv.doc, c) end
  end,
  ["merge-conflict:stage-resolved"] = function()
    stage_doc_resolved(core.active_view.doc)
  end,
})

keymap.add({
  ["alt+f9"]       = "merge-conflict:next-conflict",
  ["shift+alt+f9"] = "merge-conflict:previous-conflict",
})

return {
  get_doc_conflicts = get_doc_conflicts,
  refresh_git_ecosystem = refresh_git_ecosystem,
}
