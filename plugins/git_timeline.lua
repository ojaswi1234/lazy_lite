-- mod-version:3
-- Full Git Source Control, Upstream/Downstream Sync, Commit Graph, Branches/Remotes,
-- and GitHub Issues & PRs panel for Lite XL.

local core     = require "core"
local common   = require "core.common"
local command  = require "core.command"
local style    = require "core.style"
local View     = require "core.view"
local config   = require "core.config"
local treeview = nil
if config.plugins.treeview ~= false then
  local ok_tv, tv_mod = pcall(require, "plugins.treeview")
  if ok_tv then treeview = tv_mod end
end
local git_core = require "libraries.git_core"

-- Read-only cached color palette (never mutate these tables!)
local C_DARK = {
  red       = { 240, 100, 100, 255 },
  red_bg    = { 220,  75,  75,  45 },
  purple    = { 175, 130, 245, 255 },
  purple_bg = { 160, 110, 235,  42 },
  orange    = { 245, 175,  65, 255 },
  orange_bg = { 235, 155,  50,  45 },
  cyan      = {  80, 205, 215, 255 },
  yellow    = { 245, 210,  75, 255 },
  blue      = {  95, 175, 255, 255 },
  blue_bg   = {  75, 145, 235,  45 },
  green     = {  85, 210, 130, 255 },
  green_bg  = {  65, 185, 105,  45 },
  muted     = { 160, 168, 182, 255 },
  white     = { 255, 255, 255, 255 },
  row_hover = { 255, 255, 255,  14 },
  row_div   = { 255, 255, 255,  22 },
  pill_bg   = { 255, 255, 255,  18 },
  pill_hov  = { 255, 255, 255,  36 },
  black     = {   0,   0,   0, 255 },
}

local C_LIGHT = {
  red       = { 185,  32,  32, 255 },
  red_bg    = { 220,  55,  55,  32 },
  purple    = { 112,  52, 178, 255 },
  purple_bg = { 130,  70, 195,  30 },
  orange    = { 175,  88,   8, 255 },
  orange_bg = { 205, 115,  20,  32 },
  cyan      = {  12, 115, 132, 255 },
  yellow    = { 145, 105,   0, 255 },
  blue      = {  16,  92, 178, 255 },
  blue_bg   = {  45, 120, 205,  30 },
  green     = {  24, 126,  58, 255 },
  green_bg  = {  40, 155,  80,  32 },
  muted     = {  82,  92, 108, 255 },
  white     = {  24,  30,  40, 255 },
  row_hover = {   0,   0,   0,  14 },
  row_div   = {   0,   0,   0,  26 },
  pill_bg   = {   0,   0,   0,  18 },
  pill_hov  = {   0,   0,   0,  36 },
  black     = { 255, 255, 255, 255 },
}

-- Mutable view colors synchronized automatically with active theme luminance
local C = {}
for k, v in pairs(C_DARK) do
  C[k] = { v[1], v[2], v[3], v[4] }
end
local _last_gt_is_light = nil
local function sync_git_timeline_palette()
  local bg = style.background2 or style.background
  local is_light = type(bg) == "table" and (0.299 * (bg[1] or 0) + 0.587 * (bg[2] or 0) + 0.114 * (bg[3] or 0)) > 128
  if is_light == _last_gt_is_light then return end
  _last_gt_is_light = is_light
  local src = is_light and C_LIGHT or C_DARK
  for k, v in pairs(src) do
    local dst = C[k]
    dst[1], dst[2], dst[3], dst[4] = v[1], v[2], v[3], v[4]
  end
end

local BRANCH_COLORS = {
  C.blue, C.green, C.orange, C.purple, C.red, C.cyan, C.yellow,
}

local _STATUS_BG_CACHE = {}
local function get_status_bg(col)
  local key = (col[1] or 0) .. ":" .. (col[2] or 0) .. ":" .. (col[3] or 0)
  local c = _STATUS_BG_CACHE[key]
  if not c then
    c = { col[1], col[2], col[3], 42 }
    _STATUS_BG_CACHE[key] = c
  end
  return c
end

local _LBL_COLOR_CACHE = {}
local function get_label_colors(hex)
  hex = tostring(hex or "888888")
  local entry = _LBL_COLOR_CACHE[hex]
  if not entry then
    local r = tonumber(hex:sub(1, 2), 16) or 140
    local g = tonumber(hex:sub(3, 4), 16) or 140
    local b = tonumber(hex:sub(5, 6), 16) or 140
    entry = { fg = { r, g, b, 240 }, bg = { r, g, b, 45 } }
    _LBL_COLOR_CACHE[hex] = entry
  end
  return entry.fg, entry.bg
end

local function split_ws(str)
  local res = {}
  for w in str:gmatch("%S+") do res[#res + 1] = w end
  return res
end

local function make_small_font()
  local emoji_font = nil
  pcall(function()
    local sz = math.max(9, math.floor(style.code_font:get_size() * 0.84))
    local candidates = {}
    if PLATFORM == "Windows" then
      local windir = os.getenv("WINDIR") or "C:\\Windows"
      candidates = {
        windir .. "\\Fonts\\seguisym.ttf",
        windir .. "\\Fonts\\seguiemj.ttf",
        windir .. "\\Fonts\\arialuni.ttf",
      }
    else
      candidates = {
        "/usr/share/fonts/truetype/ancient-scripts/Symbola.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        USERDIR .. "/fonts/NotoEmoji-Regular.ttf",
      }
    end
    local loaded = {}
    for _, path in ipairs(candidates) do
      local f = io.open(path, "rb")
      if f then
        f:close()
        local ok, fnt = pcall(renderer.font.load, path, sz)
        if ok and fnt then
          loaded[#loaded + 1] = fnt
          if #loaded >= 2 then break end
        end
      end
    end
    if #loaded > 0 then emoji_font = loaded end
  end)

  local ok, f = pcall(function()
    local sz = math.max(9, math.floor(style.code_font:get_size() * 0.84))
    local primary = renderer.font.load(style.code_font:get_path(), sz, { antialiasing = "subpixel", hinting = "slight" })
    if emoji_font then
      local list = { primary }
      for _, ef in ipairs(emoji_font) do list[#list + 1] = ef end
      local ok_grp, grp = pcall(renderer.font.group, list)
      if ok_grp and grp then return grp end
    end
    return primary
  end)
  return (ok and f) or style.code_font
end

local function time_ago(iso)
  if not iso or iso == "" then return "" end
  return iso:match("^(%d+%-%d+%-%d+)") or iso
end

local function truncate_text(font, txt, max_w)
  if not txt or txt == "" or max_w <= 12 * SCALE then return "" end
  if font:get_width(txt) <= max_w then return txt end
  local dots = "..."
  local budget = max_w - font:get_width(dots)
  if budget <= 0 then return "" end
  local s = txt
  while #s > 0 and font:get_width(s) > budget do
    s = s:sub(1, -2)
  end
  return s ~= "" and (s .. dots) or ""
end

local function status_color(state)
  state = (state or ""):lower()
  if state == "open"   then return C.green  end
  if state == "closed" then return C.red    end
  if state == "merged" then return C.purple end
  return style.text
end

local function open_url(url)
  if not url or url == "" then return end
  if PLATFORM == "Windows" then
    system.exec('start "" "' .. url:gsub('"', "") .. '"')
  elseif PLATFORM == "Mac OS X" then
    system.exec("open " .. string.format("%q", url))
  else
    system.exec("xdg-open " .. string.format("%q", url))
  end
end

local GitTimelineView = View:extend()

local cfg = {
  max_commits    = 120,
  col_w          = 16,
  node_size      = 4,
  line_thickness = 2,
  margin_left    = 8,
  margin_right   = 8,
  margin_top     = 4,
  pad_h          = 6,
  pad_v          = 2,
  row_extra_px   = 6,
  max_columns    = 8,
}

function GitTimelineView:new()
  GitTimelineView.super.new(self)
  self.scrollable = true
  self.sf = make_small_font()
  self.small_font = self.sf
  self.fh = self.sf:get_height()
  self.row_height = math.floor(self.fh + cfg.row_extra_px * SCALE)
  self.size.y = 320 * SCALE

  self.tabs = { "Changes", "Commits", "Branches", "Issues", "PRs" }
  self.active_tab = 2 -- Default to Commits while keeping Changes right beside it
  self.scroll_pos = {}
  self._tab_scroll_h = {}
  self.hit_rects = {}
  self.hover_id = nil

  -- Repo tracking, upstream/downstream, worktrees, preflight & working tree state
  self.summary = nil
  self.busy_action = nil
  self.action_feedback = nil
  self.branches = {}
  self.worktrees = {}
  self.preflight = {}

  -- Commit graph state
  self.commits = {}
  self.commit_by_hash = {}
  self.selected_commit = nil
  self.loading = true
  self.error_msg = nil
  self.total_columns = 1

  -- GitHub Issues (index 1) & PRs (index 2) state
  self.gh_items        = { {}, {} }
  self.gh_loading      = { false, false }
  self.gh_error        = { nil, nil }
  self.gh_states       = { "open", "open" } -- "open" | "closed" | "merged" | "all"
  self.gh_author_modes = { "all", "all" }   -- "all" | "me" | "triage"
  self.gh_filters      = { "", "" }
  self.gh_hovered      = nil

  self:refresh_all()
end

function GitTimelineView:get_name()
  return "Git Graph"
end

function GitTimelineView:set_feedback(msg, is_err)
  self.action_feedback = { msg = msg, is_err = is_err, at = system.get_time() }
  if is_err then
    -- Use core.warn (not core.error) so expected Git rejections don't trigger Lua crash/healer dialogs
    core.warn("[Git] %s", tostring(msg))
  else
    core.log("[Git] %s", tostring(msg))
  end
  core.redraw = true
end

function GitTimelineView:refresh_summary()
  local p_dir = core.project_dir or ""
  if p_dir == "" then return end
  git_core.get_repo_summary(p_dir, function(summary, err)
    if summary then
      self.summary = summary
      local base = summary.repo_root or p_dir
      local cmap = {}
      for _, c in ipairs(summary.conflicts or {}) do
        local abs = (base:gsub("[/\\]+$", "") .. PATHSEP .. c.path:gsub("[/\\]+", PATHSEP)):lower()
        cmap[abs] = c.code
      end
      core.git_conflict_files = cmap
      if core.refresh_git_status_indicator then
        core.refresh_git_status_indicator()
      end
      git_core.run_preflight_checks(p_dir, summary, function(findings)
        self.preflight = findings or {}
        core.redraw = true
      end)
    elseif err then
      self.summary = nil
    end
    core.redraw = true
  end)
  git_core.list_branches(p_dir, function(branches)
    if branches then
      self.branches = branches
      core.redraw = true
    end
  end)
  git_core.list_worktrees(p_dir, function(wts)
    if wts then
      self.worktrees = wts
      core.redraw = true
    end
  end)
end

function GitTimelineView:refresh_all()
  self:refresh_summary()
  self:update_commits()
  self:fetch_gh(1)
  self:fetch_gh(2)
end

function GitTimelineView:update()
  GitTimelineView.super.update(self)
  if (self.size.x ~= self.last_width or self.position.x ~= self.last_pos_x) and #self.commits > 0 then
    self.last_width    = self.size.x
    self.last_pos_x    = self.position.x
    self.cached_layout = self:calculate_layout(self.size.x)
    core.redraw = true
  end
  if self.action_feedback and (system.get_time() - self.action_feedback.at) > 6 then
    self.action_feedback = nil
    core.redraw = true
  end
end

--------------------------------------------------------------------------------
-- GitHub CLI Fetching (with full nested JSON decoding & state filtering)
--------------------------------------------------------------------------------

function GitTimelineView:fetch_gh(gh_idx)
  self.gh_loading[gh_idx] = true
  self.gh_error[gh_idx]   = nil
  core.redraw = true

  local p_dir = core.project_dir or ""
  local state_arg = self.gh_states[gh_idx] or "open"
  local amode = self.gh_author_modes[gh_idx] or "all"
  local cmd
  if gh_idx == 1 then
    cmd = {
      "issue", "list",
      "--json", "number,title,state,author,labels,comments,createdAt,url",
      "--limit", "50",
      "--state", state_arg,
    }
    if amode == "me" then
      cmd[#cmd + 1] = "--author"; cmd[#cmd + 1] = "@me"
    elseif amode == "triage" then
      cmd[#cmd + 1] = "--assignee"; cmd[#cmd + 1] = "@me"
    end
  else
    cmd = {
      "pr", "list",
      "--json", "number,title,state,author,labels,headRefName,baseRefName,headRepositoryOwner,isCrossRepository,isDraft,mergeable,reviewDecision,statusCheckRollup,createdAt,url",
      "--limit", "50",
      "--state", state_arg,
    }
    if amode == "me" then
      cmd[#cmd + 1] = "--author"; cmd[#cmd + 1] = "@me"
    elseif amode == "triage" then
      cmd[#cmd + 1] = "--search"; cmd[#cmd + 1] = "review-requested:@me"
    end
  end

  git_core.run_gh(cmd, p_dir, function(out, err)
    if err then
      self.gh_error[gh_idx] = err
    else
      local parsed, perr = git_core.decode_json(out or "[]")
      if type(parsed) == "table" then
        self.gh_items[gh_idx] = parsed
      else
        self.gh_items[gh_idx] = {}
        self.gh_error[gh_idx] = perr or "Invalid JSON from gh"
      end
    end
    self.gh_loading[gh_idx] = false
    core.redraw = true
  end)
end

--------------------------------------------------------------------------------
-- Commit Graph Fetching & Layout
--------------------------------------------------------------------------------

function GitTimelineView:update_commits()
  self.loading       = true
  self.error_msg     = nil
  self.cached_layout = nil
  core.redraw = true

  local p_dir = core.project_dir or ""
  local git_format = "%H|%P|%D|%s|%an|%ar"
  git_core.run_git(
    { "log", "--all", "--pretty=format:" .. git_format, "-n", tostring(cfg.max_commits) },
    p_dir,
    function(out, err)
      if err then
        self.error_msg = err
        self.loading   = false
        core.redraw    = true
        return
      end

      self:parse_and_build_graph(out or "")
      git_core.run_git({ "status", "--porcelain" }, p_dir, function(stat_out, s_err)
        if not s_err and stat_out and stat_out:match("%S") then
          table.insert(self.commits, 1, {
            hash       = "UNCOMMITTED",
            short_hash = "Working",
            parents    = {},
            refs       = nil,
            message    = "Working Tree Changes",
            author     = "You",
            date       = "now",
            color      = C.orange,
            row_index  = 1,
            column     = 0,
          })
          for i = 2, #self.commits do
            self.commits[i].row_index = i
          end
        end
        self.loading = false
        core.redraw  = true
      end)
    end
  )
end

function GitTimelineView:parse_and_build_graph(output)
  self.commits = {}
  self.commit_by_hash = {}
  for line in output:gmatch("[^\r\n]+") do
    local hash, parents_str, refs, msg, author, date =
      line:match("^([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|(.*)$")
    if hash and #hash >= 40 then
      local parsed_refs = (refs ~= "") and self:parse_branches(refs) or {}
      local c_obj = {
        hash        = hash,
        short_hash  = hash:sub(1, 7),
        parents     = (parents_str ~= "") and split_ws(parents_str) or {},
        refs        = (refs ~= "") and refs or nil,
        parsed_refs = parsed_refs,
        message     = msg or "",
        author      = author or "",
        date        = date or "",
        row_index   = #self.commits + 1,
        column      = 0,
        color       = BRANCH_COLORS[1],
      }
      table.insert(self.commits, c_obj)
      self.commit_by_hash[hash] = c_obj
    end
  end
  self:assign_graph_columns()
  self.fh = self.small_font:get_height()
  self.row_height = math.floor(self.fh + cfg.row_extra_px * SCALE)
end

function GitTimelineView:assign_graph_columns()
  local active_cols, used_cols, max_col = {}, {}, -1
  local function alloc_col()
    local c = 0
    while used_cols[c] do c = c + 1 end
    used_cols[c] = true
    if c > max_col then max_col = c end
    return c
  end

  for _, commit in ipairs(self.commits) do
    local col = active_cols[commit.hash]
    if col then
      active_cols[commit.hash] = nil
    else
      col = alloc_col()
    end
    commit.column = col
    commit.color  = BRANCH_COLORS[(col % #BRANCH_COLORS) + 1]

    local first_assigned = false
    for j, ph in ipairs(commit.parents) do
      if not active_cols[ph] then
        if j == 1 then
          active_cols[ph] = col
          first_assigned  = true
        else
          active_cols[ph] = alloc_col()
        end
      end
    end
    if not first_assigned or #commit.parents == 0 then
      used_cols[col] = nil
    end
  end

  local real_max = 0
  for _, c in ipairs(self.commits) do
    if c.column > real_max then real_max = c.column end
  end
  self.total_columns = real_max + 1
end

function GitTimelineView:parse_branches(ref_string)
  if type(ref_string) ~= "string" then return {} end
  local branches = {}
  for part in ref_string:gmatch("[^,]+") do
    part = part:match("^%s*(.-)%s*$")
    local name = part:match("^HEAD %-> (.+)$")
    if name then
      branches[#branches + 1] = { name = name, is_head = true }
    elseif not part:match("^HEAD$") and not part:match("^tag: ") and part ~= "" then
      branches[#branches + 1] = { name = part, is_head = false }
    end
  end
  return branches
end

function GitTimelineView:calculate_layout(view_width)
  local sf = self.small_font
  local ml = cfg.margin_left  * SCALE
  local mr = cfg.margin_right * SCALE
  local ph = cfg.pad_h        * SCALE

  local compact     = view_width < 320 * SCALE
  local max_cols    = compact and 4 or cfg.max_columns
  local eff_cols    = math.min(self.total_columns, max_cols)
  local col_w       = (compact and 12 or cfg.col_w) * SCALE
  local graph_w     = col_w * math.max(1, eff_cols)
  local hash_w      = sf:get_width("a1b2c3d") + ph
  local date_w      = sf:get_width("12 months ago") + ph
  local author_w    = sf:get_width("W. Shakespeare") + ph

  local graph_abs_x  = self.position.x + ml
  local hash_abs_x   = graph_abs_x + graph_w + ph
  local show_hash    = view_width >= 260 * SCALE
  local msg_abs_x    = show_hash and (hash_abs_x + hash_w) or (graph_abs_x + graph_w + ph)
  local right_edge   = self.position.x + view_width - mr
  local date_abs_x   = right_edge - date_w
  local author_abs_x = date_abs_x - author_w

  local msg_max_w
  local show_meta = (author_abs_x - msg_abs_x) > sf:get_width("short msg") * 2
  if show_meta then
    msg_max_w = author_abs_x - msg_abs_x - ph
  else
    msg_max_w = right_edge - msg_abs_x
    show_meta = false
  end

  return {
    col_w = col_w, eff_cols = eff_cols, graph_abs_x = graph_abs_x,
    show_hash = show_hash, hash_abs_x = hash_abs_x, hash_w = hash_w, msg_abs_x = msg_abs_x,
    msg_max_w = math.max(msg_max_w, 30 * SCALE), show_meta = show_meta,
    author_abs_x = author_abs_x, author_w = author_w,
    date_abs_x = date_abs_x, date_w = date_w, right_edge = right_edge,
  }
end

--------------------------------------------------------------------------------
-- Drawing Helpers (Responsive Flex-Wrapping)
--------------------------------------------------------------------------------

function GitTimelineView:add_btn(id, label, x, y, h, fg, bg, payload)
  local sf = self.sf
  local pad = math.floor(7 * SCALE)
  local w = math.ceil(sf:get_width(label) + pad * 2)
  local is_hov = (self.hover_id == id)
  local draw_bg = is_hov and C.pill_hov or (bg or C.pill_bg)
  renderer.draw_rect(math.floor(x), math.floor(y), w, math.ceil(h), draw_bg)
  renderer.draw_text(sf, label, math.floor(x + pad), math.floor(y + (h - self.fh) * 0.5), fg or style.text)
  self.hit_rects[#self.hit_rects + 1] = { id = id, x = x, y = y, w = w, h = h, payload = payload }
  return x + w + math.floor(4 * SCALE), w
end

function GitTimelineView:draw_badge(label, x, y, h, fg, bg)
  local sf = self.sf
  local pad = math.floor(5 * SCALE)
  local w = math.ceil(sf:get_width(label) + pad * 2)
  renderer.draw_rect(math.floor(x), math.floor(y), w, math.ceil(h), bg or C.pill_bg)
  renderer.draw_text(sf, label, math.floor(x + pad), math.floor(y + (h - self.fh) * 0.5), fg or style.text)
  return x + w + math.floor(4 * SCALE)
end

-- Flows badges & buttons left-to-right within [start_x, max_x], wrapping cleanly onto new rows
function GitTimelineView:draw_flow_chips(items, start_x, start_y, max_x, chip_h, gap_x, gap_y, draw_visible)
  local sf = self.sf
  gap_x = gap_x or math.floor(4 * SCALE)
  gap_y = gap_y or math.floor(4 * SCALE)
  local cx, cy = start_x, start_y
  local max_avail = math.max(40 * SCALE, max_x - start_x)

  for _, it in ipairs(items) do
    local pad = (it.kind == "badge") and math.floor(5 * SCALE) or math.floor(7 * SCALE)
    local lbl = it.label or ""
    if sf:get_width(lbl) + pad * 2 > max_avail then
      lbl = truncate_text(sf, lbl, max_avail - pad * 2)
    end
    local cw = math.ceil(sf:get_width(lbl) + pad * 2)
    if cx > start_x and (cx + cw) > max_x then
      cx = start_x
      cy = cy + chip_h + gap_y
    end
    if draw_visible ~= false then
      if it.kind == "badge" then
        self:draw_badge(lbl, cx, cy, chip_h, it.fg, it.bg)
      else
        self:add_btn(it.id, lbl, cx, cy, chip_h, it.fg, it.bg, it.payload)
      end
    end
    cx = cx + cw + gap_x
  end
  return cy + chip_h
end

function GitTimelineView:filtered_gh_items(gh_idx)
  local raw = self.gh_items[gh_idx] or {}
  local q = (self.gh_filters[gh_idx] or ""):lower()
  if q == "" then return raw end
  local out = {}
  for _, item in ipairs(raw) do
    local num = "#" .. tostring(item.number or "")
    local ttl = tostring(item.title or ""):lower()
    local auth = (type(item.author) == "table" and tostring(item.author.login or "") or tostring(item.author or "")):lower()
    if num:find(q, 1, true) or ttl:find(q, 1, true) or auth:find(q, 1, true) then
      out[#out + 1] = item
    end
  end
  return out
end

function GitTimelineView:get_scrollable_size()
  if self._last_scroll_h and self._last_scroll_h > 0 then
    return self._last_scroll_h
  end
  local fh = self.fh
  if self.active_tab == 2 then
    return #self.commits * self.row_height + 50 * SCALE
  end
  return 400 * SCALE
end

function GitTimelineView:draw()
  sync_git_timeline_palette()
  self:draw_background(style.background2 or style.background)
  self.hit_rects = {}
  self.fh = self.sf:get_height()

  local sf = self.sf
  local fh = self.fh
  local x, y, w, h = self.position.x, self.position.y, self.size.x, self.size.y
  local pad = math.floor(8 * SCALE)
  local sum = self.summary
  local chip_h = math.floor(fh + 8 * SCALE)

  -- 1. Responsive Top Header: Branch/Tracking Pills + Wrapped Sync Controls
  local hdr_items = {}
  local branch_lbl = (sum and sum.branch) and ("⌥ " .. sum.branch) or "GIT"
  hdr_items[#hdr_items + 1] = { kind = "badge", label = branch_lbl, fg = C.blue, bg = C.blue_bg }
  if sum then
    if sum.upstream then
      local tr_lbl = string.format("%s ↑%d ↓%d", sum.upstream, sum.ahead or 0, sum.behind or 0)
      local tr_col = ((sum.behind or 0) > 0) and C.orange or (((sum.ahead or 0) > 0) and C.cyan or C.muted)
      hdr_items[#hdr_items + 1] = { kind = "badge", label = tr_lbl, fg = tr_col, bg = C.pill_bg }
    else
      hdr_items[#hdr_items + 1] = { kind = "badge", label = "no upstream", fg = C.orange, bg = C.orange_bg }
    end
    if sum.fork_upstream_ref then
      local fk_lbl = string.format("fork %s ↑%d ↓%d", sum.fork_upstream_ref, sum.fork_ahead or 0, sum.fork_behind or 0)
      local fk_col = ((sum.fork_behind or 0) > 0) and C.yellow or C.green
      hdr_items[#hdr_items + 1] = { kind = "badge", label = fk_lbl, fg = fk_col, bg = C.pill_bg }
    end
  end

  local sync_btns = {
    { kind = "btn", id = "hdr:fetch", label = "↻ Fetch", fg = style.text, payload = { kind = "fetch" } },
  }
  if sum and sum.upstream then
    sync_btns[#sync_btns + 1] = { kind = "btn", id = "hdr:pull", label = "↓ Pull", fg = C.blue, payload = { kind = "pull" } }
    sync_btns[#sync_btns + 1] = { kind = "btn", id = "hdr:push", label = "↑ Push", fg = C.cyan, payload = { kind = "push" } }
    if (sum.ahead or 0) > 0 and (sum.behind or 0) > 0 and sum.branch ~= "main" and sum.branch ~= "master" then
      sync_btns[#sync_btns + 1] = { kind = "btn", id = "hdr:push_lease", label = "↑f Lease", fg = C.orange, bg = C.orange_bg, payload = { kind = "push_lease" } }
    end
    sync_btns[#sync_btns + 1] = { kind = "btn", id = "hdr:sync", label = "⇅ Sync", fg = C.green, bg = C.green_bg, payload = { kind = "sync" } }
  elseif sum and sum.branch and not sum.detached then
    sync_btns[#sync_btns + 1] = { kind = "btn", id = "hdr:publish", label = "☁ Publish", fg = C.green, bg = C.green_bg, payload = { kind = "publish" } }
  end
  if sum and sum.remotes and sum.remotes.upstream then
    sync_btns[#sync_btns + 1] = { kind = "btn", id = "hdr:sync_fork", label = "Sync Fork", fg = C.purple, bg = C.purple_bg, payload = { kind = "sync_fork" } }
  end

  local all_hdr = {}
  for _, it in ipairs(hdr_items) do all_hdr[#all_hdr + 1] = it end
  for _, it in ipairs(sync_btns) do all_hdr[#all_hdr + 1] = it end

  local hdr_end_y = self:draw_flow_chips(all_hdr, x + pad, y + math.floor(4 * SCALE), x + w - pad, chip_h, 4 * SCALE, 3 * SCALE, false)
  local hdr_h = (hdr_end_y - y) + math.floor(4 * SCALE)
  renderer.draw_rect(x, y, w, hdr_h, style.background3 or style.background)
  self:draw_flow_chips(all_hdr, x + pad, y + math.floor(4 * SCALE), x + w - pad, chip_h, 4 * SCALE, 3 * SCALE, true)

  -- 2. Responsive Wrapping Tab Strip (always fits at narrow & wide widths + pinned Refresh)
  local tab_y = y + hdr_h
  local tab_h_row = math.floor(fh + 10 * SCALE)
  local c_count = (sum and sum.conflicts) and #sum.conflicts or 0
  local chg_count = (sum and (#sum.staged + #sum.unstaged + #sum.untracked + #sum.conflicts)) or 0
  local ref_w = math.ceil(sf:get_width("↺") + 16 * SCALE)
  local tab_max_x = x + w - ref_w - 6 * SCALE

  -- Pre-measure tab wrapping so background rect covers all wrapped tab rows cleanly
  local tab_layouts = {}
  local tx, ty_cur = x + 4 * SCALE, tab_y
  for i, label in ipairs(self.tabs) do
    local disp = label
    if i == 1 and chg_count > 0 then
      disp = string.format("Changes (%d)", chg_count)
    elseif i == 4 and #(self.gh_items[1] or {}) > 0 then
      disp = string.format("Issues (%d)", #self.gh_items[1])
    elseif i == 5 and #(self.gh_items[2] or {}) > 0 then
      disp = string.format("PRs (%d)", #self.gh_items[2])
    end
    local tw = math.ceil(sf:get_width(disp) + 14 * SCALE)
    if tx > (x + 4 * SCALE) and (tx + tw) > tab_max_x then
      tx = x + 4 * SCALE
      ty_cur = ty_cur + tab_h_row
    end
    tab_layouts[#tab_layouts + 1] = { idx = i, disp = disp, tx = tx, ty = ty_cur, tw = tw }
    tx = tx + tw + 2 * SCALE
  end

  local total_tab_h = (ty_cur - tab_y) + tab_h_row
  local bg = style.background2 or style.background
  renderer.draw_rect(x, tab_y, w, total_tab_h, bg)
  renderer.draw_rect(x, tab_y + total_tab_h - 1, w, 1, C.row_div)

  for _, tl in ipairs(tab_layouts) do
    local is_active = (tl.idx == self.active_tab)
    renderer.draw_rect(math.floor(tl.tx), tl.ty, tl.tw, tab_h_row - 1, is_active and style.selection or bg)
    if is_active then
      renderer.draw_rect(math.floor(tl.tx), tl.ty + tab_h_row - math.ceil(2 * SCALE), tl.tw, math.ceil(2 * SCALE), style.accent or C.blue)
    end
    local fg = (tl.idx == 1 and c_count > 0) and C.orange or (is_active and style.text or style.dim)
    renderer.draw_text(sf, tl.disp, math.floor(tl.tx + 7 * SCALE), math.floor(tl.ty + (tab_h_row - fh) * 0.5), fg)
    self.hit_rects[#self.hit_rects + 1] = { id = "tab:" .. tl.idx, x = tl.tx, y = tl.ty, w = tl.tw, h = tab_h_row, payload = { kind = "tab", idx = tl.idx } }
  end

  self:add_btn("hdr:refresh", "↺", x + w - ref_w - 2 * SCALE, tab_y + 2, tab_h_row - 4, style.dim, nil, { kind = "refresh" })
  local content_y = tab_y + total_tab_h

  -- Dedicated slim feedback strip (zero collision with tabs at narrow widths)
  if self.busy_action or self.action_feedback then
    local fb_h = math.floor(fh + 6 * SCALE)
    local is_err = self.action_feedback and self.action_feedback.is_err
    renderer.draw_rect(x, content_y, w, fb_h, is_err and C.red_bg or (style.background3 or bg))
    local fcol = self.busy_action and C.yellow or (is_err and C.red or C.green)
    local msg = self.busy_action and (self.busy_action .. "...") or self.action_feedback.msg
    renderer.draw_text(sf, truncate_text(sf, msg, w - pad * 2), x + pad, math.floor(content_y + (fb_h - fh) * 0.5), fcol)
    content_y = content_y + fb_h
  end

  -- 3. Optional In-Progress Merge / Rebase Banner (wraps cleanly when narrow)
  if sum and sum.op_state then
    local ban_items = {
      { kind = "badge", label = string.format("⚠ %s (%d conflict%s)", sum.op_state:upper(), c_count, c_count == 1 and "" or "s"), fg = C.orange, bg = C.orange_bg },
    }
    if c_count == 0 then
      ban_items[#ban_items + 1] = { kind = "btn", id = "op:continue", label = "Continue", fg = C.green, bg = C.green_bg, payload = { kind = "op_continue" } }
    end
    ban_items[#ban_items + 1] = { kind = "btn", id = "op:abort", label = "Abort", fg = C.red, bg = C.red_bg, payload = { kind = "op_abort" } }
    local ban_end = self:draw_flow_chips(ban_items, x + pad, content_y + 3 * SCALE, x + w - pad, chip_h, 4 * SCALE, 3 * SCALE, false)
    local ban_h = (ban_end - content_y) + 3 * SCALE
    renderer.draw_rect(x, content_y, w, ban_h, C.orange_bg)
    self:draw_flow_chips(ban_items, x + pad, content_y + 3 * SCALE, x + w - pad, chip_h, 4 * SCALE, 3 * SCALE, true)
    content_y = content_y + ban_h
  end

  local content_h = math.max(0, y + h - content_y)
  self._content_y = content_y
  core.push_clip_rect(x, content_y, w, content_h)

  if self.active_tab == 1 then
    self:draw_changes_tab(x, content_y, w, content_h)
  elseif self.active_tab == 2 then
    self:draw_commits_tab(x, content_y, w, content_h)
  elseif self.active_tab == 3 then
    self:draw_branches_tab(x, content_y, w, content_h)
  else
    self:draw_gh_tab(self.active_tab - 3, x, content_y, w, content_h)
  end

  core.pop_clip_rect()
  self._tab_scroll_h[self.active_tab] = self._last_scroll_h
  self:draw_scrollbar()
end

--------------------------------------------------------------------------------
-- Tab 1: Changes & Merge Conflicts
--------------------------------------------------------------------------------

function GitTimelineView:draw_changes_tab(x, content_y, w, content_h)
  local sf = self.sf
  local fh = self.fh
  local pad = 8 * SCALE
  local sum = self.summary
  if not sum then
    renderer.draw_text(sf, "No Git repository detected.", x + pad, content_y + pad, style.dim)
    self._last_scroll_h = 100 * SCALE
    return
  end

  local chip_h = math.floor(fh + 8 * SCALE)
  local top_y = content_y + 6 * SCALE - self.scroll.y
  local cy = self:draw_flow_chips({
    { kind = "btn", id = "chg:commit",      label = "✓ Commit Staged", fg = C.green,  bg = C.green_bg, payload = { kind = "commit_prompt", signoff = false } },
    { kind = "btn", id = "chg:commit_sign", label = "✓ Sign (-s)",     fg = C.purple, payload = { kind = "commit_prompt", signoff = true } },
    { kind = "btn", id = "chg:stage_all",   label = "+ Stage All",     fg = C.cyan,   payload = { kind = "stage_all" } },
    { kind = "btn", id = "chg:unstage_all", label = "- Unstage All",   fg = C.muted,  payload = { kind = "unstage_all" } },
  }, x + pad, top_y, x + w - pad, chip_h, 4 * SCALE, 4 * SCALE, true) + 6 * SCALE

  -- Contributor Preflight Hygiene Strip
  local pf_list = self.preflight or {}
  local row_h = math.floor(fh + 8 * SCALE)
  if #pf_list > 0 then
    for _, pf in ipairs(pf_list) do
      if cy + row_h >= content_y and cy <= content_y + content_h then
        local pcol = (pf.level == "err" and C.red) or (pf.level == "warn" and C.orange) or (pf.level == "ok" and C.green) or C.cyan
        local pfx  = (pf.level == "err" and "✕ ") or (pf.level == "warn" and "⚠ ") or (pf.level == "ok" and "✓ ") or "ℹ "
        renderer.draw_text(sf, truncate_text(sf, pfx .. pf.text, w - pad * 2), x + pad, math.floor(cy + (row_h - fh) * 0.5), pcol)
      end
      cy = cy + row_h
    end
    cy = cy + 4 * SCALE
  end

  local compact = (w < 410 * SCALE)
  local function draw_group(title, col, items, group_kind)
    if #items == 0 then return end
    if cy + row_h >= content_y and cy <= content_y + content_h then
      renderer.draw_text(sf, string.format("%s (%d)", title, #items), x + pad, math.floor(cy + (row_h - fh) * 0.5), col)
    end
    cy = cy + row_h
    for i, item in ipairs(items) do
      local item_h = compact and (row_h + chip_h + 4 * SCALE) or row_h
      if cy + item_h >= content_y and cy <= content_y + content_h then
        local rid = group_kind .. ":" .. i .. ":" .. item.path
        if self.hover_id == rid then
          renderer.draw_rect(x, cy, w, item_h, C.row_hover)
        end
        local ty = math.floor(cy + (row_h - fh) * 0.5)
        renderer.draw_text(sf, item.code, x + pad + 4 * SCALE, ty, col)
        local lbl_x = x + pad + 30 * SCALE

        local row_btns = {}
        if group_kind == "conflict" then
          row_btns = {
            { kind = "btn", id = "cf_ou:" .. i, label = "Ours",   fg = C.cyan,  payload = { kind = "ours", path = item.path } },
            { kind = "btn", id = "cf_th:" .. i, label = "Theirs", fg = C.blue,  bg = C.blue_bg,  payload = { kind = "theirs", path = item.path } },
            { kind = "btn", id = "cf_st:" .. i, label = "Stage",  fg = C.green, bg = C.green_bg, payload = { kind = "stage_conflict", path = item.path } },
          }
        elseif group_kind == "staged" then
          row_btns = {
            { kind = "btn", id = "unstage:" .. i, label = "Unstage", fg = C.orange, payload = { kind = "unstage", path = item.path } },
          }
        else
          row_btns = {
            { kind = "btn", id = "stage:" .. i, label = "Stage", fg = C.green, payload = { kind = "stage", path = item.path } },
          }
        end

        if compact then
          renderer.draw_text(sf, truncate_text(sf, item.path, math.max(40, x + w - pad - lbl_x)), lbl_x, ty, style.text)
          self.hit_rects[#self.hit_rects + 1] = {
            id = rid, x = x + pad, y = cy, w = math.max(20, w - pad * 2), h = row_h,
            payload = { kind = "open_file", path = item.path, is_conflict = (group_kind == "conflict") },
          }
          self:draw_flow_chips(row_btns, lbl_x, cy + row_h, x + w - pad, chip_h - 2, 4 * SCALE, 2 * SCALE, true)
        else
          local rx = x + w - pad
          for bi = #row_btns, 1, -1 do
            local rb = row_btns[bi]
            local bw = math.ceil(sf:get_width(rb.label) + 14 * SCALE)
            rx = rx - bw
            self:add_btn(rb.id, rb.label, rx, cy + 2, row_h - 4, rb.fg, rb.bg, rb.payload)
            rx = rx - 4 * SCALE
          end
          renderer.draw_text(sf, truncate_text(sf, item.path, math.max(40, rx - lbl_x - 8 * SCALE)), lbl_x, ty, style.text)
          self.hit_rects[#self.hit_rects + 1] = {
            id = rid, x = x + pad, y = cy, w = math.max(20, rx - x - pad - 4 * SCALE), h = row_h,
            payload = { kind = "open_file", path = item.path, is_conflict = (group_kind == "conflict") },
          }
        end
      end
      cy = cy + item_h
    end
    cy = cy + 4 * SCALE
  end

  draw_group("⚠ MERGE CONFLICTS", C.red, sum.conflicts or {}, "conflict")
  draw_group("+ STAGED CHANGES", C.green, sum.staged or {}, "staged")
  draw_group("● MODIFIED", C.orange, sum.unstaged or {}, "unstaged")
  draw_group("? UNTRACKED", C.muted, sum.untracked or {}, "untracked")

  if #(sum.conflicts or {}) + #(sum.staged or {}) + #(sum.unstaged or {}) + #(sum.untracked or {}) == 0 then
    renderer.draw_text(sf, "Working tree clean — no uncommitted changes.", x + pad, cy + 8 * SCALE, style.dim)
    cy = cy + row_h
  end
  self._last_scroll_h = (cy - top_y) + 24 * SCALE
end

--------------------------------------------------------------------------------
-- Tab 2: Commits & Action Bar
--------------------------------------------------------------------------------

function GitTimelineView:draw_branch_line(x1, y1, x2, y2, color)
  local t = math.max(1, cfg.line_thickness * SCALE)
  local c = { color[1], color[2], color[3], 200 }
  local half = t * 0.5
  if math.abs(x1 - x2) < 1 then
    renderer.draw_rect(math.floor(x1 - half), math.floor(y1), math.ceil(t), math.ceil(y2 - y1), c)
  else
    local mid_y = math.floor(y1 + (y2 - y1) * 0.5)
    renderer.draw_rect(math.floor(x1 - half), math.floor(y1), math.ceil(t), mid_y - math.floor(y1), c)
    local lx = math.floor(math.min(x1, x2) - half)
    renderer.draw_rect(lx, math.floor(mid_y - half), math.ceil(math.abs(x2 - x1) + t), math.ceil(t), c)
    renderer.draw_rect(math.floor(x2 - half), mid_y, math.ceil(t), math.ceil(y2 - mid_y), c)
  end
end

function GitTimelineView:find_commit(hash)
  if self.commit_by_hash and self.commit_by_hash[hash] then
    return self.commit_by_hash[hash]
  end
  for _, c in ipairs(self.commits) do
    if c.hash == hash then return c end
  end
  return nil
end

function GitTimelineView:draw_commits_tab(x, content_y, w, content_h)
  local sf = self.sf
  local fh = self.fh
  if self.loading then
    renderer.draw_text(sf, "Loading commits...", x + 10 * SCALE, content_y + 8 * SCALE, style.text)
    return
  elseif self.error_msg then
    renderer.draw_text(sf, self.error_msg, x + 10 * SCALE, content_y + 8 * SCALE, C.red)
    return
  elseif #self.commits == 0 then
    renderer.draw_text(sf, "No commits found.", x + 10 * SCALE, content_y + 8 * SCALE, style.dim)
    return
  end

  local list_y = content_y
  local list_h = content_h

  -- Selected Commit Action Strip (auto-wraps cleanly across narrow sidebars)
  if self.selected_commit then
    local sc = self.selected_commit
    local chip_h = math.floor(fh + 8 * SCALE)
    local cm_items = {
      { kind = "badge", label = sc.short_hash, fg = C.blue, bg = C.blue_bg },
    }
    if sc.hash ~= "UNCOMMITTED" then
      cm_items[#cm_items + 1] = { kind = "btn", id = "cm:diff", label = "Diff Files",  fg = C.cyan,   payload = { kind = "commit_diff", commit = sc } }
      cm_items[#cm_items + 1] = { kind = "btn", id = "cm:cp",   label = "Cherry-Pick", fg = C.green,  payload = { kind = "cherry_pick", commit = sc } }
      cm_items[#cm_items + 1] = { kind = "btn", id = "cm:br",   label = "Branch Here", fg = C.purple, payload = { kind = "branch_from", commit = sc } }
      cm_items[#cm_items + 1] = { kind = "btn", id = "cm:co",   label = "Checkout",    fg = C.orange, payload = { kind = "checkout_ref", ref = sc.hash } }
      cm_items[#cm_items + 1] = { kind = "btn", id = "cm:copy", label = "Copy SHA",    fg = style.text, payload = { kind = "copy", text = sc.hash } }
    else
      cm_items[#cm_items + 1] = { kind = "btn", id = "cm:open_chg", label = "Inspect Changes →", fg = C.orange, bg = C.orange_bg, payload = { kind = "tab", idx = 1 } }
    end
    local act_end = self:draw_flow_chips(cm_items, x + 8 * SCALE, content_y + 3 * SCALE, x + w - 8 * SCALE, chip_h, 4 * SCALE, 3 * SCALE, false)
    local act_h = (act_end - content_y) + 3 * SCALE
    renderer.draw_rect(x, content_y, w, act_h, style.background3 or style.background)
    self:draw_flow_chips(cm_items, x + 8 * SCALE, content_y + 3 * SCALE, x + w - 8 * SCALE, chip_h, 4 * SCALE, 3 * SCALE, true)
    list_y = content_y + act_h
    list_h = math.max(0, content_h - act_h)
  end

  if not self.cached_layout or self.last_width ~= w or self.last_pos_x ~= x then
    self.cached_layout = self:calculate_layout(w)
    self.last_width = w
    self.last_pos_x = x
  end
  local layout = self.cached_layout
  local col_w, gx, eff_cols = layout.col_w, layout.graph_abs_x, layout.eff_cols
  local rh, mt, ph = self.row_height, cfg.margin_top * SCALE, cfg.pad_h * SCALE
  local content_bot = list_y + list_h
  self._last_scroll_h = #self.commits * rh + (list_y - content_y) + 24 * SCALE

  for i, commit in ipairs(self.commits) do
    local cy = list_y + mt + (i - 1) * rh + rh * 0.5 - self.scroll.y
    if cy + rh * 0.5 < list_y or cy - rh * 0.5 > content_bot then goto skip_commit end

    local row_top = math.floor(cy - rh * 0.5)
    local is_sel = (self.selected_commit and self.selected_commit.hash == commit.hash) or (core.git_active_commit == commit.hash)
    renderer.draw_rect(x, row_top, w, math.ceil(rh), is_sel and (style.line_highlight or C.row_hover) or style.background)

    local cx = gx + math.min(commit.column, eff_cols - 1) * col_w
    for _, ph_hash in ipairs(commit.parents) do
      local parent = self:find_commit(ph_hash)
      if parent then
        local px = gx + math.min(parent.column, eff_cols - 1) * col_w
        local py = list_y + mt + (parent.row_index - 1) * rh + rh * 0.5 - self.scroll.y
        self:draw_branch_line(cx, cy, px, py, commit.color)
      end
    end

    local ns = cfg.node_size * SCALE
    if #commit.parents > 1 then
      renderer.draw_rect(math.floor(cx - ns), math.floor(cy - ns * 0.5), math.ceil(ns * 2), math.ceil(ns), commit.color)
    else
      renderer.draw_rect(math.floor(cx - ns * 0.5), math.floor(cy - ns * 0.5), math.ceil(ns), math.ceil(ns), commit.color)
    end

    local ty = math.floor(cy - fh * 0.5)
    if layout.show_hash then
      renderer.draw_text(sf, commit.short_hash, math.floor(layout.hash_abs_x), ty, style.dim)
    end

    local tx = layout.msg_abs_x
    for _, br in ipairs(commit.parsed_refs or self:parse_branches(commit.refs)) do
      local bw = sf:get_width(br.name) + ph
      if tx + bw > layout.msg_abs_x + layout.msg_max_w * 0.45 then break end
      local b_bg = br.is_head and commit.color or C.pill_bg
      local b_fg = br.is_head and C.white or style.text
      renderer.draw_rect(math.floor(tx), math.floor(cy - (fh + 4 * SCALE) * 0.5), math.ceil(bw), math.ceil(fh + 4 * SCALE), b_bg)
      renderer.draw_text(sf, br.name, math.floor(tx + ph * 0.5), ty, b_fg)
      tx = tx + bw + math.floor(ph * 0.5)
    end

    local msg = truncate_text(sf, commit.message, layout.msg_abs_x + layout.msg_max_w - tx)
    if msg ~= "" then renderer.draw_text(sf, msg, math.floor(tx), ty, style.text) end

    if layout.show_meta then
      renderer.draw_text(sf, truncate_text(sf, commit.author, layout.author_w - ph), math.floor(layout.author_abs_x), ty, style.dim)
      renderer.draw_text(sf, commit.date, math.floor(layout.date_abs_x), ty, style.dim)
    end

    local cy1, cy2 = math.max(list_y, row_top), math.min(content_bot, row_top + rh)
    if cy2 > cy1 then
      self.hit_rects[#self.hit_rects + 1] = {
        id = "commit:" .. commit.hash, x = x, y = cy1, w = w, h = cy2 - cy1,
        payload = { kind = "select_commit", commit = commit },
      }
    end
    ::skip_commit::
  end
end

--------------------------------------------------------------------------------
-- Tab 3: Branches & Remotes (Upstream / Downstream Management)
--------------------------------------------------------------------------------

function GitTimelineView:draw_branches_tab(x, content_y, w, content_h)
  local sf, fh, pad = self.sf, self.fh, 8 * SCALE
  local chip_h = math.floor(fh + 8 * SCALE)
  local row_h = math.floor(fh + 10 * SCALE)
  local top_y = content_y + 6 * SCALE - self.scroll.y
  local compact = (w < 430 * SCALE)

  local br_toolbar = {
    { kind = "btn", id = "br:new",      label = "+ Create Branch", fg = C.green,  bg = C.green_bg,  payload = { kind = "create_branch" } },
    { kind = "btn", id = "rem:add_up",  label = "+ Add Upstream",  fg = C.purple, bg = C.purple_bg, payload = { kind = "add_upstream" } },
  }
  if not (self.summary and self.summary.remotes and self.summary.remotes.upstream) then
    br_toolbar[#br_toolbar + 1] = { kind = "btn", id = "rem:fork", label = "Fork Repo", fg = C.orange, bg = C.orange_bg, payload = { kind = "fork_repo" } }
  end
  br_toolbar[#br_toolbar + 1] = { kind = "btn", id = "rel:draft", label = "Release Draft", fg = C.cyan, payload = { kind = "draft_release" } }

  local cy = self:draw_flow_chips(br_toolbar, x + pad, top_y, x + w - pad, chip_h, 4 * SCALE, 4 * SCALE, true) + 8 * SCALE

  renderer.draw_text(sf, "LOCAL BRANCHES & UPSTREAM TRACKING", x + pad, cy, C.blue)
  cy = cy + row_h
  for i, br in ipairs(self.branches) do
    local label = (br.is_current and "* " or "  ") .. br.name
    if br.upstream then
      label = label .. string.format("  →  %s (↑%d ↓%d)", br.upstream, br.ahead, br.behind)
    else
      label = label .. "  (no upstream)"
    end
    local br_btns = {}
    if not br.is_current then
      br_btns = {
        { kind = "btn", id = "br_co:" .. i, label = "Checkout", fg = C.green,  payload = { kind = "checkout_ref", ref = br.name } },
        { kind = "btn", id = "br_mg:" .. i, label = "Merge",    fg = C.cyan,   payload = { kind = "merge_branch", branch = br.name } },
        { kind = "btn", id = "br_rb:" .. i, label = "Rebase",   fg = C.purple, payload = { kind = "rebase_branch", branch = br.name } },
      }
    else
      br_btns = {
        { kind = "btn", id = "br_up:" .. i, label = "Set Upstream", fg = C.orange, payload = { kind = "set_upstream", branch = br.name } },
      }
    end
    local item_h = compact and (row_h + chip_h + 4 * SCALE) or row_h
    if cy + item_h >= content_y and cy <= content_y + content_h then
      local ty = math.floor(cy + (row_h - fh) * 0.5)
      if compact then
        renderer.draw_text(sf, truncate_text(sf, label, w - pad * 2), x + pad, ty, br.is_current and C.green or style.text)
        self:draw_flow_chips(br_btns, x + pad + 10 * SCALE, cy + row_h, x + w - pad, chip_h - 2, 4 * SCALE, 2 * SCALE, true)
      else
        local rx = x + w - pad
        for bi = #br_btns, 1, -1 do
          local bb = br_btns[bi]
          local bw = math.ceil(sf:get_width(bb.label) + 14 * SCALE)
          rx = rx - bw
          self:add_btn(bb.id, bb.label, rx, cy + 2, row_h - 4, bb.fg, bb.bg, bb.payload)
          rx = rx - 4 * SCALE
        end
        renderer.draw_text(sf, truncate_text(sf, label, math.max(40, rx - x - pad - 8 * SCALE)), x + pad, ty, br.is_current and C.green or style.text)
      end
    end
    cy = cy + item_h
  end

  cy = cy + 8 * SCALE
  renderer.draw_text(sf, "CONFIGURED REMOTES", x + pad, cy, C.purple)
  cy = cy + row_h
  if self.summary and self.summary.remotes then
    for name, r in pairs(self.summary.remotes) do
      if cy + row_h >= content_y and cy <= content_y + content_h then
        local line = string.format("%s  →  %s", name, r.url)
        renderer.draw_text(sf, truncate_text(sf, line, w - pad * 2), x + pad + 6 * SCALE, math.floor(cy + (row_h - fh) * 0.5), name == "upstream" and C.purple or style.text)
      end
      cy = cy + row_h
    end
  end

  local wts = self.worktrees or {}
  if #wts > 0 then
    cy = cy + 8 * SCALE
    renderer.draw_text(sf, "ISOLATED WORKTREES", x + pad, cy, C.cyan)
    cy = cy + row_h
    for i, wt in ipairs(wts) do
      local is_cur_wt = core.project_dir and (wt.path:lower():gsub("[/\\]+$", "") == core.project_dir:lower():gsub("[/\\]+$", ""))
      local wt_btns = is_cur_wt and {} or {
        { kind = "btn", id = "wt_op:" .. i, label = "Open",   fg = C.green, payload = { kind = "wt_open", path = wt.path } },
        { kind = "btn", id = "wt_rm:" .. i, label = "Remove", fg = C.red, bg = C.red_bg, payload = { kind = "wt_remove", path = wt.path } },
      }
      local item_h = (compact and #wt_btns > 0) and (row_h + chip_h + 4 * SCALE) or row_h
      if cy + item_h >= content_y and cy <= content_y + content_h then
        local ty = math.floor(cy + (row_h - fh) * 0.5)
        local lbl = string.format("%s [%s]  %s", wt.branch or "HEAD", wt.head or "", wt.path)
        if compact and #wt_btns > 0 then
          renderer.draw_text(sf, truncate_text(sf, lbl, w - pad * 2 - 6 * SCALE), x + pad + 6 * SCALE, ty, is_cur_wt and C.green or style.text)
          self:draw_flow_chips(wt_btns, x + pad + 10 * SCALE, cy + row_h, x + w - pad, chip_h - 2, 4 * SCALE, 2 * SCALE, true)
        else
          local rx = x + w - pad
          for bi = #wt_btns, 1, -1 do
            local wb = wt_btns[bi]
            local bw = math.ceil(sf:get_width(wb.label) + 14 * SCALE)
            rx = rx - bw
            self:add_btn(wb.id, wb.label, rx, cy + 2, row_h - 4, wb.fg, wb.bg, wb.payload)
            rx = rx - 4 * SCALE
          end
          renderer.draw_text(sf, truncate_text(sf, lbl, math.max(40, rx - x - pad - 12 * SCALE)), x + pad + 6 * SCALE, ty, is_cur_wt and C.green or style.text)
        end
      end
      cy = cy + item_h
    end
  end
  self._last_scroll_h = (cy - top_y) + 24 * SCALE
end

--------------------------------------------------------------------------------
-- Tab 4 & 5: GitHub Issues & PRs (100% Width-Flexible Cards)
--------------------------------------------------------------------------------

function GitTimelineView:draw_gh_tab(gh_idx, x, content_y, w, content_h)
  local sf, fh, pad = self.sf, self.fh, 8 * SCALE
  local is_pr = (gh_idx == 2)
  local chip_h = math.floor(fh + 8 * SCALE)

  -- Responsive Wrapping Top Filter & Create Bar
  local flt_items = {}
  local states = is_pr and { "open", "merged", "closed", "all" } or { "open", "closed", "all" }
  for _, st in ipairs(states) do
    local active = (self.gh_states[gh_idx] == st)
    flt_items[#flt_items + 1] = {
      kind = "btn", id = "gh_st:" .. gh_idx .. ":" .. st,
      label = st:sub(1, 1):upper() .. st:sub(2),
      fg = active and C.white or style.dim, bg = active and C.blue_bg or nil,
      payload = { kind = "gh_state", gh_idx = gh_idx, state = st },
    }
  end
  local modes = is_pr
    and { { id = "all", lbl = "All" }, { id = "me", lbl = "@me" }, { id = "triage", lbl = "Reviews" } }
    or  { { id = "all", lbl = "All" }, { id = "me", lbl = "@me" }, { id = "triage", lbl = "Assigned" } }
  for _, m in ipairs(modes) do
    local active = (self.gh_author_modes[gh_idx] == m.id)
    flt_items[#flt_items + 1] = {
      kind = "btn", id = "gh_am:" .. gh_idx .. ":" .. m.id,
      label = m.lbl, fg = active and C.white or style.dim, bg = active and C.purple_bg or nil,
      payload = { kind = "gh_author_mode", gh_idx = gh_idx, mode = m.id },
    }
  end
  local filter_txt = (self.gh_filters[gh_idx] ~= "") and ("Filter: " .. self.gh_filters[gh_idx]) or "🔍 Search"
  flt_items[#flt_items + 1] = { kind = "btn", id = "gh_flt:" .. gh_idx, label = filter_txt, fg = C.cyan, payload = { kind = "gh_filter", gh_idx = gh_idx } }
  flt_items[#flt_items + 1] = { kind = "btn", id = "gh_new:" .. gh_idx, label = is_pr and "+ New PR" or "+ New Issue", fg = C.green, bg = C.green_bg, payload = { kind = is_pr and "new_pr" or "new_issue" } }

  local fbar_end = self:draw_flow_chips(flt_items, x + pad, content_y + 4 * SCALE, x + w - pad, chip_h, 4 * SCALE, 4 * SCALE, false)
  local fbar_h = (fbar_end - content_y) + 4 * SCALE
  renderer.draw_rect(x, content_y, w, fbar_h, style.background3 or style.background)
  self:draw_flow_chips(flt_items, x + pad, content_y + 4 * SCALE, x + w - pad, chip_h, 4 * SCALE, 4 * SCALE, true)

  local list_y = content_y + fbar_h
  local list_h = math.max(0, content_h - fbar_h)
  core.push_clip_rect(x, list_y, w, list_h)

  if self.gh_loading[gh_idx] then
    renderer.draw_text(sf, "Loading...", x + pad, list_y + pad, style.dim)
    self._last_scroll_h = 80 * SCALE
    core.pop_clip_rect()
    return
  elseif self.gh_error[gh_idx] then
    renderer.draw_text(sf, truncate_text(sf, self.gh_error[gh_idx], w - pad * 2), x + pad, list_y + pad, C.red)
    self._last_scroll_h = 80 * SCALE
    core.pop_clip_rect()
    return
  end

  local items = self:filtered_gh_items(gh_idx)
  if #items == 0 then
    renderer.draw_text(sf, "No matching items.", x + pad, list_y + pad, style.dim)
    self._last_scroll_h = 80 * SCALE
    core.pop_clip_rect()
    return
  end

  local row_top_y = list_y + 4 * SCALE - self.scroll.y
  local cy = row_top_y
  local badge_h = math.floor(fh + 4 * SCALE)
  local act_h = math.floor(fh + 6 * SCALE)

  for i, item in ipairs(items) do
    local date_str = item._date_str
    if not date_str then
      date_str = time_ago(item.createdAt or "")
      item._date_str = date_str
    end

    if not item._gh_chips or item._gh_w ~= w or item._gh_fh ~= fh or item._gh_idx ~= i then
      local state = item.state or "OPEN"
      local st_col = status_color(state)
      local top_badges = {
        { kind = "badge", label = state, fg = st_col, bg = get_status_bg(st_col) },
        { kind = "badge", label = "#" .. tostring(item.number or "?"), fg = style.dim, bg = C.pill_bg },
      }
      if is_pr and item.isDraft then
        top_badges[#top_badges + 1] = { kind = "badge", label = "Draft", fg = C.muted, bg = C.pill_bg }
      end
      if is_pr and item.mergeable == "CONFLICTING" then
        top_badges[#top_badges + 1] = { kind = "badge", label = "⚠ Conflicts", fg = C.red, bg = C.red_bg }
      end
      if is_pr and type(item.statusCheckRollup) == "table" and #item.statusCheckRollup > 0 then
        local has_fail, has_pend = false, false
        for _, chk in ipairs(item.statusCheckRollup) do
          local st = tostring(chk.conclusion or chk.status or chk.state or ""):lower()
          if st == "failure" or st == "timed_out" or st == "error" then has_fail = true
          elseif st == "in_progress" or st == "queued" or st == "pending" or st == "expected" then has_pend = true end
        end
        local ci_lbl = has_fail and "✕ CI" or (has_pend and "● CI" or "✓ CI")
        local ci_fg  = has_fail and C.red or (has_pend and C.yellow or C.green)
        local ci_bg  = has_fail and C.red_bg or (has_pend and C.orange_bg or C.green_bg)
        top_badges[#top_badges + 1] = { kind = "btn", id = "pr_ci:" .. i, label = ci_lbl, fg = ci_fg, bg = ci_bg, payload = { kind = "pr_checks", number = item.number } }
      end

      local meta_chips = {}
      local author_login = type(item.author) == "table" and item.author.login or item.author
      if author_login and author_login ~= "" then
        meta_chips[#meta_chips + 1] = { kind = "badge", label = "@" .. tostring(author_login), fg = C.cyan, bg = C.pill_bg }
      end
      if is_pr and item.headRefName and item.baseRefName then
        local owner = (item.isCrossRepository and type(item.headRepositoryOwner) == "table" and item.headRepositoryOwner.login)
          and (item.headRepositoryOwner.login .. ":") or ""
        meta_chips[#meta_chips + 1] = { kind = "badge", label = owner .. item.headRefName .. " → " .. item.baseRefName, fg = C.blue, bg = C.blue_bg }
      end
      if type(item.labels) == "table" then
        for _, lbl in ipairs(item.labels) do
          if type(lbl) == "table" and lbl.name then
            local lfg, lbg = get_label_colors(lbl.color)
            meta_chips[#meta_chips + 1] = { kind = "badge", label = lbl.name, fg = lfg, bg = lbg }
          end
        end
      end

      local act_chips = {}
      if is_pr and item.number then
        act_chips[#act_chips + 1] = { kind = "btn", id = "gh_co:" .. i, label = "Checkout", fg = C.green, bg = C.green_bg, payload = { kind = "pr_checkout", number = item.number } }
        act_chips[#act_chips + 1] = { kind = "btn", id = "gh_df:" .. i, label = "Diff",     fg = C.cyan,  payload = { kind = "pr_diff", number = item.number } }
        act_chips[#act_chips + 1] = { kind = "btn", id = "gh_wt:" .. i, label = "Worktree", fg = C.purple, bg = C.purple_bg, payload = { kind = "pr_worktree", number = item.number } }
      elseif (not is_pr) and item.number then
        act_chips[#act_chips + 1] = { kind = "btn", id = "gh_ib:" .. i, label = "Branch",   fg = C.purple, bg = C.purple_bg, payload = { kind = "issue_branch", number = item.number, title = item.title } }
      end
      act_chips[#act_chips + 1] = { kind = "btn", id = "gh_web:" .. i, label = "Browser", fg = style.dim, payload = { kind = "open_url", url = item.url } }

      local date_w = sf:get_width(date_str)
      local b1_end = self:draw_flow_chips(top_badges, x + pad, cy + 5 * SCALE, x + w - pad - date_w - 6 * SCALE, badge_h, 4 * SCALE, 3 * SCALE, false)
      local ttl_off = (b1_end - cy) + 4 * SCALE
      local meta_off = ttl_off + fh + 4 * SCALE
      local meta_end = (#meta_chips > 0) and self:draw_flow_chips(meta_chips, x + pad, cy + meta_off, x + w - pad, badge_h, 4 * SCALE, 3 * SCALE, false) or (cy + meta_off - 3 * SCALE)
      local act_off = (meta_end - cy) + 4 * SCALE
      local act_end = self:draw_flow_chips(act_chips, x + pad, cy + act_off, x + w - pad, act_h, 4 * SCALE, 3 * SCALE, false)
      local card_h = (act_end - cy) + 6 * SCALE

      item._gh_chips = {
        top = top_badges,
        meta = meta_chips,
        act = act_chips,
        date_w = date_w,
        ttl_off = ttl_off,
        meta_off = meta_off,
        act_off = act_off,
        card_h = card_h,
        trunc_title = truncate_text(sf, item.title or "(no title)", math.max(20, w - pad * 2)),
      }
      item._gh_w = w
      item._gh_fh = fh
      item._gh_idx = i
    end

    local ch = item._gh_chips
    local card_h = ch.card_h
    if cy + card_h >= list_y and cy <= list_y + list_h then
      local is_hov = (self.gh_hovered == i)
      renderer.draw_rect(x, cy, w, card_h, is_hov and C.row_hover or style.background)
      if i > 1 then
        renderer.draw_rect(x + pad, cy, w - pad * 2, 1, C.row_div)
      end

      -- Card hitbox (buttons drawn afterwards cleanly win priority in reverse hit_rects scan!)
      local iy1, iy2 = math.max(list_y, cy), math.min(list_y + list_h, cy + card_h)
      if iy2 > iy1 then
        self.hit_rects[#self.hit_rects + 1] = {
          id = "gh_row:" .. i, x = x, y = iy1, w = w, h = iy2 - iy1,
          payload = { kind = "gh_open", item = item, is_pr = is_pr, idx = i },
        }
      end

      renderer.draw_text(sf, date_str, x + w - pad - ch.date_w, cy + 6 * SCALE, style.dim)
      self:draw_flow_chips(ch.top, x + pad, cy + 5 * SCALE, x + w - pad - ch.date_w - 6 * SCALE, badge_h, 4 * SCALE, 3 * SCALE, true)
      renderer.draw_text(sf, ch.trunc_title, x + pad, cy + ch.ttl_off, style.text)
      if #ch.meta > 0 then
        self:draw_flow_chips(ch.meta, x + pad, cy + ch.meta_off, x + w - pad, badge_h, 4 * SCALE, 3 * SCALE, true)
      end
      self:draw_flow_chips(ch.act, x + pad, cy + ch.act_off, x + w - pad, act_h, 4 * SCALE, 3 * SCALE, true)
    end
    cy = cy + card_h
  end
  core.pop_clip_rect()
  self._last_scroll_h = (cy - row_top_y) + 24 * SCALE
end

--------------------------------------------------------------------------------
-- Readers & Actions
--------------------------------------------------------------------------------

function GitTimelineView:open_in_editor(item, is_pr)
  local Doc = require "core.doc"
  local doc = Doc()
  local title = (is_pr and "PR #" or "Issue #") .. tostring(item.number) .. ".md"
  doc.filename, doc.abs_filename = title, title
  doc:insert(1, 1, "Loading " .. title .. "...\n")
  doc:clean()
  pcall(function()
    local syntax = require "core.syntax"
    local syn = syntax.get("dummy.md")
    if syn then doc.syntax = syn end
  end)
  table.insert(core.docs, doc)
  local MarkdownView = require "plugins.markdown_view"
  core.root_view:get_primary_node():add_view(MarkdownView(doc))

  local tpl = "# {{.title}} (#{{.number}})\n**Status:** {{.state}} | **Author:** @{{.author.login}} | **Created:** {{timeago .createdAt}}\n**URL:** {{.url}}\n\n---\n\n{{if .body}}{{.body}}{{else}}*No description provided.*{{end}}\n\n---\n## Comments\n{{range .comments}}\n**@{{.author.login}}** ({{timeago .createdAt}})\n{{.body}}\n\n{{end}}"
  git_core.run_gh({
    is_pr and "pr" or "issue", "view", tostring(item.number),
    "--json", "title,number,state,author,createdAt,url,body,comments",
    "--template", tpl,
  }, core.project_dir or "", function(out)
    local txt = (out or ""):gsub("\x1b%[[%d;]*[a-zA-Z]", "")
    if txt == "" then txt = "Failed to load content." end
    doc:remove(1, 1, math.huge, math.huge)
    doc:insert(1, 1, txt)
    doc:clean()
    core.redraw = true
  end)
end

function GitTimelineView:open_diff_for(args, title)
  git_core.run_git(args, core.project_dir or "", function(out, err)
    if err or not out or out == "" then
      self:set_feedback(err or "No diff output", err ~= nil)
      return
    end
    local GitDiffView = require "plugins.git_diff_view"
    core.root_view:get_primary_node():add_view(GitDiffView(out, title))
    core.redraw = true
  end)
end

function GitTimelineView:inspect_commit(commit)
  self.selected_commit = commit
  local p_dir = core.project_dir or ""
  local hash = commit.hash
  if core.git_active_commit == hash then
    if core.set_git_ghost_files then core.set_git_ghost_files({}, nil, nil) end
    core.redraw = true
    return
  end

  local cmd = (hash == "UNCOMMITTED") and { "status", "--porcelain" }
    or { "diff-tree", "--no-commit-id", "--name-status", "-r", hash }

  git_core.run_git(cmd, p_dir, function(out, err)
    if err or not out then return end
    local status_map = {}
    if hash == "UNCOMMITTED" then
      for sc, fp in out:gmatch("([%s%u%?][%u%?])%s+([^\r\n]+)") do
        fp = fp:gsub('^"(.*)"$', "%1"):gsub("[/\\]+", PATHSEP)
        local full = ((p_dir ~= "" and p_dir or "") .. PATHSEP .. fp):gsub("[/\\]+", PATHSEP)
        if sc == "UU" or sc == "AA" or sc == "DD" or sc == "DU" or sc == "UD" or sc == "AU" or sc == "UA" then
          status_map[full] = "conflict"
        elseif sc:match("A") or sc == "??" then status_map[full] = "added"
        elseif sc:match("D") then status_map[full] = "deleted"
        elseif sc:match("M") then status_map[full] = "modified" end
      end
    else
      for sc, fp in out:gmatch("([ADM])%s+([^\r\n]+)") do
        fp = fp:gsub('^"(.*)"$', "%1"):gsub("[/\\]+", PATHSEP)
        local full = ((p_dir ~= "" and p_dir or "") .. PATHSEP .. fp):gsub("[/\\]+", PATHSEP)
        if sc == "A" then status_map[full] = "added"
        elseif sc == "D" then status_map[full] = "deleted"
        elseif sc == "M" then status_map[full] = "modified" end
      end
    end
    if core.set_git_ghost_files then core.set_git_ghost_files(status_map, hash, p_dir) end
    core.redraw = true
  end)
end

function GitTimelineView:exec_action(p)
  local p_dir = core.project_dir or ""
  local repo_dir = (self.summary and self.summary.repo_root) or p_dir
  local function wrap_op(label, runner, skip_commits)
    self.busy_action = label
    core.redraw = true
    return function(_, err)
      self.busy_action = nil
      if err then
        self:set_feedback(label .. " failed: " .. tostring(err), true)
      else
        self:set_feedback(label .. " completed", false)
      end
      self:refresh_summary()
      if not skip_commits then self:update_commits() end
    end
  end

  if p.kind == "tab" then
    if self.active_tab ~= p.idx then
      self.scroll_pos[self.active_tab] = self.scroll.y
      self._tab_scroll_h[self.active_tab] = self._last_scroll_h
      self.active_tab = p.idx
      self._last_scroll_h = self._tab_scroll_h[self.active_tab]
      self.scroll.y = self.scroll_pos[self.active_tab] or 0
      self.scroll.to.y = self.scroll.y
      core.redraw = true
    end
  elseif p.kind == "refresh" then
    self:refresh_all()
  elseif p.kind == "fetch" then
    self.busy_action = "Fetching"
    git_core.fetch_all(p_dir, wrap_op("Fetch"))
  elseif p.kind == "pull" then
    self.busy_action = "Pulling"
    git_core.pull_branch(p_dir, false, wrap_op("Pull"))
  elseif p.kind == "push" then
    self.busy_action = "Pushing"
    local cb = wrap_op("Push")
    git_core.push_branch(p_dir, {}, function(out, err)
      if err and (err:find("non%-fast%-forward", 1, false) or err:find("fetch first", 1, true)) then
        self.busy_action = nil
        git_core.fetch_all(p_dir, function()
          self:set_feedback("Push rejected (behind/diverged) — Pull or use ↑f Lease.", true)
          self:refresh_summary()
          self:update_commits()
        end)
        return
      end
      cb(out, err)
    end)
  elseif p.kind == "push_lease" then
    self.busy_action = "Force-pushing (lease)"
    git_core.push_branch(p_dir, { force_with_lease = true }, wrap_op("Push --force-with-lease"))
  elseif p.kind == "publish" and self.summary and self.summary.branch then
    local br = self.summary.branch
    self.busy_action = "Publishing"
    local cb = wrap_op("Publish")
    git_core.push_branch(p_dir, { set_upstream = true, branch = br }, function(out, err)
      if err and (err:find("non%-fast%-forward", 1, false) or err:find("fetch first", 1, true)) then
        -- Remote branch already exists; fetch and link upstream tracking so Pull / ↑f Lease become available
        git_core.run_git({ "fetch", "origin", br }, p_dir, function()
          git_core.run_git({ "branch", "--set-upstream-to=origin/" .. br, br }, p_dir, function()
            self.busy_action = nil
            self:set_feedback("Remote origin/" .. br .. " diverged — linked upstream. Use ↓ Pull or ↑f Lease.", true)
            self:refresh_summary()
            self:update_commits()
          end)
        end)
        return
      end
      cb(out, err)
    end)
  elseif p.kind == "sync" then
    self.busy_action = "Syncing"
    git_core.sync_branch(p_dir, wrap_op("Sync"))
  elseif p.kind == "sync_fork" and self.summary then
    local br = self.summary.branch or "main"
    local ref = self.summary.fork_upstream_ref or ("upstream/" .. br)
    self.busy_action = "Syncing fork"
    git_core.sync_upstream_fork(p_dir, br, ref, false, self.summary.upstream ~= nil, wrap_op("Sync Fork"))
  elseif p.kind == "op_abort" and self.summary and self.summary.op_state then
    git_core.abort_in_progress(p_dir, self.summary.op_state, wrap_op("Abort"))
  elseif p.kind == "op_continue" and self.summary and self.summary.op_state then
    git_core.continue_in_progress(p_dir, self.summary.op_state, wrap_op("Continue"))
  elseif p.kind == "stage_conflict" then
    local abs = (repo_dir:gsub("[/\\]+$", "")) .. PATHSEP .. p.path:gsub("[/\\]+", PATHSEP)
    local abs_low = abs:lower()
    for _, d in ipairs(core.docs or {}) do
      if d.abs_filename and d.abs_filename:lower() == abs_low then
        if #git_core.parse_conflicts(d.lines) > 0 then
          self:set_feedback("Resolve markers in " .. p.path .. " first", true)
          return
        end
        if d:is_dirty() then pcall(function() d:save() end) end
        d._had_merge_conflicts = false
        break
      end
    end
    if git_core.file_has_conflict_markers(repo_dir, p.path) then
      self:set_feedback("Resolve markers in " .. p.path .. " first", true)
    else
      git_core.stage_file(repo_dir, p.path, wrap_op("Stage " .. p.path, nil, true))
    end
  elseif p.kind == "ours" then
    git_core.resolve_ours(repo_dir, p.path, wrap_op("Keep Ours", nil, true))
  elseif p.kind == "theirs" then
    git_core.resolve_theirs(repo_dir, p.path, wrap_op("Keep Theirs", nil, true))
  elseif p.kind == "stage" then
    git_core.stage_file(repo_dir, p.path, wrap_op("Stage", nil, true))
  elseif p.kind == "unstage" then
    git_core.unstage_file(repo_dir, p.path, wrap_op("Unstage", nil, true))
  elseif p.kind == "stage_all" then
    git_core.run_git({ "add", "-A" }, repo_dir, wrap_op("Stage All", nil, true))
  elseif p.kind == "unstage_all" then
    git_core.run_git({ "restore", "--staged", "." }, repo_dir, wrap_op("Unstage All", nil, true))
  elseif p.kind == "commit_prompt" then
    local sign_lbl = p.signoff and "Commit Message (Signed-Off-By)" or "Commit Message"
    core.command_view:enter(sign_lbl, {
      submit = function(msg)
        git_core.commit_staged(repo_dir, msg, { signoff = p.signoff }, wrap_op(p.signoff and "Commit -s" or "Commit"))
      end,
    })
  elseif p.kind == "open_file" then
    local abs = (repo_dir:gsub("[/\\]+$", "")) .. PATHSEP .. p.path:gsub("[/\\]+", PATHSEP)
    local doc = core.open_doc(abs)
    if doc then
      local dv = core.root_view:open_doc(doc)
      if p.is_conflict and dv then
        local cs = git_core.parse_conflicts(doc.lines)
        if #cs > 0 then
          doc:set_selection(cs[1].head_line, 1, cs[1].head_line, 1)
          dv:scroll_to_line(cs[1].head_line, false, false)
        end
      end
    end
  elseif p.kind == "select_commit" then
    self:inspect_commit(p.commit)
  elseif p.kind == "commit_diff" then
    self:open_diff_for({ "show", p.commit.hash }, p.commit.short_hash .. " (Diff)")
  elseif p.kind == "cherry_pick" then
    git_core.run_git({ "cherry-pick", p.commit.hash }, p_dir, wrap_op("Cherry-Pick " .. p.commit.short_hash))
  elseif p.kind == "branch_from" then
    core.command_view:enter("New Branch Name from " .. p.commit.short_hash, {
      submit = function(name)
        if name ~= "" then
          git_core.run_git({ "checkout", "-b", name, p.commit.hash }, p_dir, wrap_op("Create Branch " .. name))
        end
      end,
    })
  elseif p.kind == "checkout_ref" then
    git_core.run_git({ "checkout", p.ref }, p_dir, wrap_op("Checkout " .. p.ref))
  elseif p.kind == "merge_branch" then
    git_core.run_git({ "merge", p.branch }, p_dir, wrap_op("Merge " .. p.branch))
  elseif p.kind == "rebase_branch" then
    git_core.run_git({ "rebase", p.branch }, p_dir, wrap_op("Rebase " .. p.branch))
  elseif p.kind == "create_branch" then
    core.command_view:enter("Create & Checkout Branch", {
      submit = function(name)
        if name ~= "" then git_core.run_git({ "checkout", "-b", name }, p_dir, wrap_op("Create Branch " .. name)) end
      end,
    })
  elseif p.kind == "set_upstream" then
    core.command_view:enter("Set Upstream (e.g. origin/" .. p.branch .. ")", {
      text = "origin/" .. p.branch,
      submit = function(up)
        if up ~= "" then git_core.run_git({ "branch", "--set-upstream-to=" .. up, p.branch }, p_dir, wrap_op("Set Upstream", nil, true)) end
      end,
    })
  elseif p.kind == "add_upstream" then
    core.command_view:enter("Upstream Repository URL", {
      submit = function(url)
        if url ~= "" then
          git_core.run_git({ "remote", "add", "upstream", url }, p_dir, function(_, err)
            if err then
              self:set_feedback("Add upstream failed: " .. err, true)
            else
              git_core.fetch_all(p_dir, wrap_op("Add Upstream & Fetch", nil, true))
            end
          end)
        end
      end,
    })
  elseif p.kind == "copy" then
    system.set_clipboard(p.text)
    self:set_feedback("Copied: " .. p.text, false)
  elseif p.kind == "gh_state" then
    self.gh_states[p.gh_idx] = p.state
    self.scroll.y, self.scroll.to.y = 0, 0
    self:fetch_gh(p.gh_idx)
  elseif p.kind == "gh_author_mode" then
    self.gh_author_modes[p.gh_idx] = p.mode
    self.scroll.y, self.scroll.to.y = 0, 0
    self:fetch_gh(p.gh_idx)
  elseif p.kind == "gh_filter" then
    core.command_view:enter("Filter " .. (p.gh_idx == 1 and "Issues" or "PRs"), {
      text = self.gh_filters[p.gh_idx] or "",
      submit = function(txt)
        self.gh_filters[p.gh_idx] = txt or ""
        core.redraw = true
      end,
    })
  elseif p.kind == "fork_repo" then
    self.busy_action = "Forking repo"
    git_core.fork_and_setup_upstream(p_dir, wrap_op("Fork & Setup Upstream"))
  elseif p.kind == "wt_open" then
    if core.open_folder_project then
      core.open_folder_project(p.path)
    end
  elseif p.kind == "wt_remove" then
    git_core.remove_worktree(p_dir, p.path, wrap_op("Remove Worktree", nil, true))
  elseif p.kind == "draft_release" then
    git_core.generate_release_notes(p_dir, function(log_out, last_tag)
      local Doc = require "core.doc"
      local doc = Doc()
      local feats, fixes, docs_chores, other, authors, seen_a = {}, {}, {}, {}, {}, {}
      for line in (log_out or ""):gmatch("[^\r\n]+") do
        local sha, subj, auth = line:match("^([^|]+)|([^|]+)|(.*)$")
        if sha and subj then
          if auth ~= "" and not seen_a[auth] then seen_a[auth] = true; authors[#authors + 1] = auth end
          local entry = string.format("- %s (`%s` by %s)", subj, sha, auth)
          local low = subj:lower()
          if low:match("^feat") then feats[#feats + 1] = entry
          elseif low:match("^fix") then fixes[#fixes + 1] = entry
          elseif low:match("^docs?") or low:match("^chore") or low:match("^ci") or low:match("^style") then docs_chores[#docs_chores + 1] = entry
          else other[#other + 1] = entry end
        end
      end
      local out_lines = {
        "# Release Notes Draft" .. (last_tag and (" (since `" .. last_tag .. "`)") or ""),
        "",
      }
      local function add_sec(title, list)
        if #list > 0 then
          out_lines[#out_lines + 1] = "## " .. title
          for _, item in ipairs(list) do out_lines[#out_lines + 1] = item end
          out_lines[#out_lines + 1] = ""
        end
      end
      add_sec("Features", feats)
      add_sec("Bug Fixes", fixes)
      add_sec("Documentation & Maintenance", docs_chores)
      add_sec("Other Changes", other)
      if #authors > 0 then
        out_lines[#out_lines + 1] = "## Contributors"
        out_lines[#out_lines + 1] = table.concat(authors, ", ")
      end
      doc.filename, doc.abs_filename = "RELEASE_NOTES.md", "RELEASE_NOTES.md"
      doc:insert(1, 1, table.concat(out_lines, "\n") .. "\n")
      doc:clean()
      table.insert(core.docs, doc)
      local MarkdownView = require "plugins.markdown_view"
      core.root_view:get_primary_node():add_view(MarkdownView(doc))
      core.redraw = true
    end)
  elseif p.kind == "new_issue" then
    core.command_view:enter("New GitHub Issue Title", {
      submit = function(title)
        if title and title:match("%S") then
          git_core.run_gh({ "issue", "create", "--title", title, "--body", "" }, p_dir, function(out, err)
            if err then self:set_feedback("Issue create failed: " .. err, true)
            else self:set_feedback("Created issue: " .. (out or ""), false); self:fetch_gh(1) end
          end)
        end
      end,
    })
  elseif p.kind == "new_pr" then
    core.command_view:enter("New Pull Request Title (prefix 'draft:' for Draft PR)", {
      submit = function(raw_title)
        if raw_title and raw_title:match("%S") then
          local is_draft = false
          local title = raw_title:match("^%s*(.-)%s*$")
          if title:lower():match("^draft:") then
            is_draft = true
            title = title:sub(7):match("^%s*(.-)%s*$")
          end
          local _, tpl_body = git_core.read_pr_template(p_dir)
          local args = { "pr", "create", "--title", title, "--body", tpl_body or "" }
          if is_draft then args[#args + 1] = "--draft" end
          git_core.run_gh(args, p_dir, function(out, err)
            if err then self:set_feedback("PR create failed: " .. err, true)
            else self:set_feedback("Created PR: " .. (out or ""), false); self:fetch_gh(2) end
          end)
        end
      end,
    })
  elseif p.kind == "gh_open" then
    if p.item.number then self:open_in_editor(p.item, p.is_pr) end
  elseif p.kind == "open_url" then
    open_url(p.url)
  elseif p.kind == "pr_checkout" then
    self.busy_action = "Checking out PR #" .. tostring(p.number)
    git_core.run_gh({ "pr", "checkout", tostring(p.number) }, p_dir, wrap_op("Checkout PR #" .. tostring(p.number)))
  elseif p.kind == "pr_worktree" then
    self.busy_action = "Creating PR #" .. tostring(p.number) .. " worktree"
    git_core.test_pr_worktree(p_dir, p.number, function(wt_path, err)
      self.busy_action = nil
      if err then
        self:set_feedback("Worktree failed: " .. err, true)
      else
        self:set_feedback("PR #" .. p.number .. " worktree ready: " .. wt_path, false)
        self:refresh_summary()
        self.active_tab = 3
      end
      core.redraw = true
    end)
  elseif p.kind == "pr_checks" then
    git_core.get_pr_checks(p_dir, p.number, function(checks, err)
      local Doc = require "core.doc"
      local doc = Doc()
      local out_l = { "# CI Checks — PR #" .. tostring(p.number), "" }
      if err then
        out_l[#out_l + 1] = "Error: " .. tostring(err)
      elseif not checks or #checks == 0 then
        out_l[#out_l + 1] = "*No status checks reported for this PR.*"
      else
        for _, chk in ipairs(checks) do
          local ico = (chk.bucket == "pass" and "✅") or (chk.bucket == "fail" and "❌") or "⏳"
          local ln = string.format("- %s **%s** (`%s`)", ico, tostring(chk.name or "Check"), tostring(chk.state or chk.bucket or ""))
          if chk.link and chk.link ~= "" then ln = ln .. " — " .. chk.link end
          out_l[#out_l + 1] = ln
        end
      end
      local fname = "PR #" .. tostring(p.number) .. " Checks.md"
      doc.filename, doc.abs_filename = fname, fname
      doc:insert(1, 1, table.concat(out_l, "\n") .. "\n")
      doc:clean()
      table.insert(core.docs, doc)
      local MarkdownView = require "plugins.markdown_view"
      core.root_view:get_primary_node():add_view(MarkdownView(doc))
      core.redraw = true
    end)
  elseif p.kind == "pr_diff" then
    git_core.run_gh({ "pr", "diff", tostring(p.number) }, p_dir, function(out, err)
      if err or not out or out == "" then
        self:set_feedback(err or "No PR diff", err ~= nil)
      else
        local GitDiffView = require "plugins.git_diff_view"
        core.root_view:get_primary_node():add_view(GitDiffView(out, "PR #" .. tostring(p.number) .. " (Diff)", { pr_number = p.number, cwd = p_dir }))
        core.redraw = true
      end
    end)
  elseif p.kind == "issue_branch" then
    local slug = tostring(p.title or "issue"):lower():gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", ""):sub(1, 24)
    local bname = string.format("issue-%d-%s", p.number, slug ~= "" and slug or "work")
    git_core.run_git({ "checkout", "-b", bname }, p_dir, wrap_op("Branch " .. bname))
  end
end

function GitTimelineView:on_mouse_pressed(button, mx, my, clicks)
  if button ~= "left" then return false end
  if GitTimelineView.super.on_mouse_pressed(self, button, mx, my, clicks) then
    return true
  end
  -- Check rects in reverse order so top-most buttons take priority over background row hitboxes
  for i = #(self.hit_rects or {}), 1, -1 do
    local r = self.hit_rects[i]
    if mx >= r.x and mx < (r.x + r.w) and my >= r.y and my < (r.y + r.h) then
      if r.payload then self:exec_action(r.payload) end
      return true
    end
  end
  return true
end

function GitTimelineView:on_mouse_moved(mx, my, dx, dy)
  local prev = self.hover_id
  self.hover_id = nil
  self.gh_hovered = nil
  for i = #(self.hit_rects or {}), 1, -1 do
    local r = self.hit_rects[i]
    if mx >= r.x and mx < (r.x + r.w) and my >= r.y and my < (r.y + r.h) then
      self.hover_id = r.id
      if r.payload and r.payload.kind == "gh_open" then
        self.gh_hovered = r.payload.idx
      end
      break
    end
  end
  if self.hover_id ~= prev then core.redraw = true end
  return GitTimelineView.super.on_mouse_moved(self, mx, my, dx, dy)
end

function GitTimelineView:on_mouse_left()
  if GitTimelineView.super.on_mouse_left then GitTimelineView.super.on_mouse_left(self) end
  if self.hover_id or self.gh_hovered then
    self.hover_id, self.gh_hovered = nil, nil
    core.redraw = true
  end
end

local timeline_view = nil

command.add(nil, {
  ["git-timeline:toggle"] = function()
    if timeline_view then
      local node = core.root_view.root_node:get_node_for_view(timeline_view)
      if node then node:close_view(core.root_view.root_node, timeline_view) end
      timeline_view = nil
    else
      timeline_view = GitTimelineView()
      local node = treeview and core.root_view.root_node:get_node_for_view(treeview) or nil
      if node then
        node:split("down", timeline_view, { y = true }, true)
      else
        core.root_view:get_primary_node():split("down", timeline_view, { y = true }, true)
      end
    end
  end,
  ["git-timeline:refresh"] = function()
    if timeline_view then timeline_view:refresh_all() end
  end,
  ["git-timeline:sync"] = function()
    if timeline_view then timeline_view:exec_action({ kind = "sync" }) end
  end,
  ["git-timeline:sync-fork"] = function()
    if timeline_view then timeline_view:exec_action({ kind = "sync_fork" }) end
  end,
  ["git-timeline:fork-repo"] = function()
    if timeline_view then timeline_view:exec_action({ kind = "fork_repo" }) end
  end,
  ["git-timeline:draft-release"] = function()
    if timeline_view then timeline_view:exec_action({ kind = "draft_release" }) end
  end,
})

return {
  name = "Git Timeline",
  description = "Git Source Control, Upstream/Downstream Sync, Commit Graph, and GitHub Issues & PRs.",
  version = "3.0",
}
