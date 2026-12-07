-- mod-version:3
-- Full Git Source Control, Upstream/Downstream Sync, Commit Graph, Branches/Remotes,
-- and GitHub Issues & PRs panel for Lite XL.

local core     = require "core"
local common   = require "core.common"
local command  = require "core.command"
local style    = require "core.style"
local View     = require "core.view"
local treeview = require "plugins.treeview"
local git_core = require "libraries.git_core"

-- Read-only cached color palette (never mutate these tables!)
local C = {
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

local BRANCH_COLORS = {
  C.blue, C.green, C.orange, C.purple, C.red, C.cyan, C.yellow,
}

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
  if self.size.x ~= self.last_width and #self.commits > 0 then
    self.last_width    = self.size.x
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
  for line in output:gmatch("[^\r\n]+") do
    local hash, parents_str, refs, msg, author, date =
      line:match("^([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|(.*)$")
    if hash and #hash >= 40 then
      table.insert(self.commits, {
        hash       = hash,
        short_hash = hash:sub(1, 7),
        parents    = (parents_str ~= "") and split_ws(parents_str) or {},
        refs       = (refs ~= "") and refs or nil,
        message    = msg or "",
        author     = author or "",
        date       = date or "",
        row_index  = #self.commits + 1,
        column     = 0,
        color      = BRANCH_COLORS[1],
      })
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

  local eff_cols    = math.min(self.total_columns, cfg.max_columns)
  local col_w       = cfg.col_w * SCALE
  local graph_w     = col_w * math.max(1, eff_cols)
  local hash_w      = sf:get_width("a1b2c3d") + ph
  local date_w      = sf:get_width("12 months ago") + ph
  local author_w    = sf:get_width("W. Shakespeare") + ph

  local graph_abs_x  = self.position.x + ml
  local hash_abs_x   = graph_abs_x + graph_w + ph
  local msg_abs_x    = hash_abs_x + hash_w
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
    hash_abs_x = hash_abs_x, hash_w = hash_w, msg_abs_x = msg_abs_x,
    msg_max_w = math.max(msg_max_w, 30 * SCALE), show_meta = show_meta,
    author_abs_x = author_abs_x, author_w = author_w,
    date_abs_x = date_abs_x, date_w = date_w, right_edge = right_edge,
  }
end

--------------------------------------------------------------------------------
-- Drawing Helpers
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
  local fh = self.fh
  if self.active_tab == 1 then
    local sum = self.summary
    if not sum then return 200 * SCALE end
    local rows = 4 + #(self.preflight or {}) + #(sum.conflicts or {}) + #(sum.staged or {}) + #(sum.unstaged or {}) + #(sum.untracked or {})
    return rows * (fh + 10 * SCALE) + 70 * SCALE
  elseif self.active_tab == 2 then
    return #self.commits * self.row_height + 44 * SCALE
  elseif self.active_tab == 3 then
    local rem_count = 0
    if self.summary and self.summary.remotes then
      for _ in pairs(self.summary.remotes) do rem_count = rem_count + 1 end
    end
    return (#self.branches + rem_count + #(self.worktrees or {}) + 7) * (fh + 12 * SCALE) + 50 * SCALE
  else
    local items = self:filtered_gh_items(self.active_tab - 3)
    local row_h = math.floor(fh * 2.7 + 10 * SCALE)
    return #items * row_h + 60 * SCALE
  end
end

function GitTimelineView:draw()
  self:draw_background(style.background2 or style.background)
  self.hit_rects = {}
  self.fh = self.sf:get_height()

  local sf = self.sf
  local fh = self.fh
  local x, y, w, h = self.position.x, self.position.y, self.size.x, self.size.y

  -- 1. Persistent Top Header: Branch + Upstream/Downstream Sync Bar
  local hdr_h = math.floor(fh + 12 * SCALE)
  renderer.draw_rect(x, y, w, hdr_h, style.background3 or style.background)

  local cx = x + 8 * SCALE
  local cy_btn = y + math.floor(2 * SCALE)
  local btn_h = hdr_h - math.floor(4 * SCALE)
  local sum = self.summary

  local branch_lbl = (sum and sum.branch) and ("⌥ " .. sum.branch) or "GIT"
  cx = self:draw_badge(branch_lbl, cx, cy_btn, btn_h, C.blue, C.blue_bg)

  if sum then
    if sum.upstream then
      local tr_lbl = string.format("%s ↑%d ↓%d", sum.upstream, sum.ahead or 0, sum.behind or 0)
      local tr_col = ((sum.behind or 0) > 0) and C.orange or (((sum.ahead or 0) > 0) and C.cyan or C.muted)
      cx = self:draw_badge(tr_lbl, cx, cy_btn, btn_h, tr_col, C.pill_bg)
    else
      cx = self:draw_badge("no upstream", cx, cy_btn, btn_h, C.orange, C.orange_bg)
    end

    if sum.fork_upstream_ref then
      local fk_lbl = string.format("fork %s ↑%d ↓%d", sum.fork_upstream_ref, sum.fork_ahead or 0, sum.fork_behind or 0)
      local fk_col = ((sum.fork_behind or 0) > 0) and C.yellow or C.green
      cx = self:draw_badge(fk_lbl, cx, cy_btn, btn_h, fk_col, C.pill_bg)
    end
  end

  -- Right-aligned Sync Buttons in Top Header
  local rx = x + w - 8 * SCALE
  local function add_right_btn(id, lbl, fg, bg, payload)
    local bw = math.ceil(sf:get_width(lbl) + 14 * SCALE)
    rx = rx - bw
    if rx > cx + 4 * SCALE then
      self:add_btn(id, lbl, rx, cy_btn, btn_h, fg, bg, payload)
    end
    rx = rx - 4 * SCALE
  end

  if sum and sum.remotes and sum.remotes.upstream then
    add_right_btn("hdr:sync_fork", "Sync Fork", C.purple, C.purple_bg, { kind = "sync_fork" })
  end
  if sum and sum.upstream then
    add_right_btn("hdr:sync", "⇅ Sync", C.green, C.green_bg, { kind = "sync" })
    if (sum.ahead or 0) > 0 and (sum.behind or 0) > 0 and sum.branch ~= "main" and sum.branch ~= "master" then
      add_right_btn("hdr:push_lease", "↑f Lease", C.orange, C.orange_bg, { kind = "push_lease" })
    end
    add_right_btn("hdr:push", "↑ Push", C.cyan, nil, { kind = "push" })
    add_right_btn("hdr:pull", "↓ Pull", C.blue, nil, { kind = "pull" })
  elseif sum and sum.branch and not sum.detached then
    add_right_btn("hdr:publish", "☁ Publish", C.green, C.green_bg, { kind = "publish" })
  end
  add_right_btn("hdr:fetch", "↻ Fetch", style.text, nil, { kind = "fetch" })

  -- 2. Tab Strip
  local tab_h = math.floor(fh + 10 * SCALE)
  local tab_y = y + hdr_h
  local bg = style.background2 or style.background
  renderer.draw_rect(x, tab_y, w, tab_h, bg)

  local c_count = (sum and sum.conflicts) and #sum.conflicts or 0
  local chg_count = (sum and (#sum.staged + #sum.unstaged + #sum.untracked + #sum.conflicts)) or 0

  local tx = x + 6 * SCALE
  for i, label in ipairs(self.tabs) do
    local disp = label
    if i == 1 and chg_count > 0 then
      disp = string.format("Changes (%d)", chg_count)
    elseif i == 4 and #(self.gh_items[1] or {}) > 0 then
      disp = string.format("Issues (%d)", #self.gh_items[1])
    elseif i == 5 and #(self.gh_items[2] or {}) > 0 then
      disp = string.format("PRs (%d)", #self.gh_items[2])
    end

    local is_active = (i == self.active_tab)
    local tw = math.ceil(sf:get_width(disp) + 16 * SCALE)
    renderer.draw_rect(math.floor(tx), tab_y, tw, tab_h, is_active and style.selection or bg)
    if is_active then
      renderer.draw_rect(math.floor(tx), tab_y + tab_h - math.ceil(2 * SCALE), tw, math.ceil(2 * SCALE), style.accent or C.blue)
    end
    local fg = (i == 1 and c_count > 0) and C.orange or (is_active and style.text or style.dim)
    renderer.draw_text(sf, disp, math.floor(tx + 8 * SCALE), math.floor(tab_y + (tab_h - fh) * 0.5), fg)
    self.hit_rects[#self.hit_rects + 1] = { id = "tab:" .. i, x = tx, y = tab_y, w = tw, h = tab_h, payload = { kind = "tab", idx = i } }
    tx = tx + tw + 2 * SCALE
  end

  -- Refresh icon + optional feedback status on right of tab bar
  local ref_x = x + w - math.ceil(sf:get_width("↺") + 16 * SCALE)
  self:add_btn("hdr:refresh", "↺", ref_x, tab_y + 1, tab_h - 2, style.dim, nil, { kind = "refresh" })
  if self.busy_action then
    renderer.draw_text(sf, self.busy_action .. "...", tx + 8 * SCALE, math.floor(tab_y + (tab_h - fh) * 0.5), C.yellow)
  elseif self.action_feedback then
    local fcol = self.action_feedback.is_err and C.red or C.green
    local msg = truncate_text(sf, self.action_feedback.msg, math.max(40, ref_x - tx - 12 * SCALE))
    if msg ~= "" then
      renderer.draw_text(sf, msg, tx + 8 * SCALE, math.floor(tab_y + (tab_h - fh) * 0.5), fcol)
    end
  end

  local content_y = tab_y + tab_h

  -- 3. Optional In-Progress Merge / Rebase Banner
  if sum and sum.op_state then
    local ban_h = math.floor(fh + 10 * SCALE)
    renderer.draw_rect(x, content_y, w, ban_h, C.orange_bg)
    local btxt = string.format("⚠ %s IN PROGRESS (%d conflict%s)", sum.op_state:upper(), c_count, c_count == 1 and "" or "s")
    renderer.draw_text(sf, btxt, x + 10 * SCALE, math.floor(content_y + (ban_h - fh) * 0.5), C.orange)
    local bx = x + w - 8 * SCALE
    local ab_w = math.ceil(sf:get_width("Abort") + 14 * SCALE)
    bx = bx - ab_w
    self:add_btn("op:abort", "Abort", bx, content_y + 2, ban_h - 4, C.red, C.red_bg, { kind = "op_abort" })
    if c_count == 0 then
      local ct_w = math.ceil(sf:get_width("Continue") + 14 * SCALE)
      bx = bx - ct_w - 6 * SCALE
      self:add_btn("op:continue", "Continue", bx, content_y + 2, ban_h - 4, C.green, C.green_bg, { kind = "op_continue" })
    end
    content_y = content_y + ban_h
  end

  local content_h = math.max(0, y + h - content_y)
  self._content_y = content_y
  renderer.set_clip_rect(x, content_y, w, content_h)

  if self.active_tab == 1 then
    self:draw_changes_tab(x, content_y, w, content_h)
  elseif self.active_tab == 2 then
    self:draw_commits_tab(x, content_y, w, content_h)
  elseif self.active_tab == 3 then
    self:draw_branches_tab(x, content_y, w, content_h)
  else
    self:draw_gh_tab(self.active_tab - 3, x, content_y, w, content_h)
  end

  renderer.set_clip_rect(x, y, w, h)
  self:draw_scrollbar()
end

--------------------------------------------------------------------------------
-- Tab 1: Changes & Merge Conflicts
--------------------------------------------------------------------------------

function GitTimelineView:draw_changes_tab(x, content_y, w, content_h)
  local sf = self.sf
  local fh = self.fh
  local pad = 10 * SCALE
  local sum = self.summary
  if not sum then
    renderer.draw_text(sf, "No Git repository detected.", x + pad, content_y + pad, style.dim)
    return
  end

  -- Action toolbar (Commit Staged | Commit+Sign -s | Stage All | Unstage All)
  local bar_h = math.floor(fh + 10 * SCALE)
  local cy = content_y + 6 * SCALE - self.scroll.y
  local bx = x + pad
  bx = self:add_btn("chg:commit", "✓ Commit Staged", bx, cy, bar_h, C.green, C.green_bg, { kind = "commit_prompt", signoff = false })
  bx = self:add_btn("chg:commit_sign", "✓ Sign (-s)", bx, cy, bar_h, C.purple, nil, { kind = "commit_prompt", signoff = true })
  bx = self:add_btn("chg:stage_all", "+ Stage All", bx, cy, bar_h, C.cyan, nil, { kind = "stage_all" })
  self:add_btn("chg:unstage_all", "- Unstage All", bx, cy, bar_h, C.muted, nil, { kind = "unstage_all" })
  cy = cy + bar_h + 6 * SCALE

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
  local function draw_group(title, col, items, group_kind)
    if #items == 0 then return end
    if cy + row_h >= content_y and cy <= content_y + content_h then
      renderer.draw_text(sf, string.format("%s (%d)", title, #items), x + pad, math.floor(cy + (row_h - fh) * 0.5), col)
    end
    cy = cy + row_h
    for i, item in ipairs(items) do
      if cy + row_h >= content_y and cy <= content_y + content_h then
        local rid = group_kind .. ":" .. i .. ":" .. item.path
        if self.hover_id == rid then
          renderer.draw_rect(x, cy, w, row_h, C.row_hover)
        end
        local ty = math.floor(cy + (row_h - fh) * 0.5)
        renderer.draw_text(sf, item.code, x + pad + 6 * SCALE, ty, col)
        local rx = x + w - pad
        if group_kind == "conflict" then
          local sw = math.ceil(sf:get_width("Stage") + 14 * SCALE)
          rx = rx - sw
          self:add_btn("cf_st:" .. i, "Stage", rx, cy + 2, row_h - 4, C.green, C.green_bg, { kind = "stage_conflict", path = item.path })
          rx = rx - 4 * SCALE
          local tw = math.ceil(sf:get_width("Theirs") + 14 * SCALE)
          rx = rx - tw
          self:add_btn("cf_th:" .. i, "Theirs", rx, cy + 2, row_h - 4, C.blue, C.blue_bg, { kind = "theirs", path = item.path })
          rx = rx - 4 * SCALE
          local ow = math.ceil(sf:get_width("Ours") + 14 * SCALE)
          rx = rx - ow
          self:add_btn("cf_ou:" .. i, "Ours", rx, cy + 2, row_h - 4, C.cyan, nil, { kind = "ours", path = item.path })
        elseif group_kind == "staged" then
          local uw = math.ceil(sf:get_width("Unstage") + 14 * SCALE)
          rx = rx - uw
          self:add_btn("unstage:" .. i, "Unstage", rx, cy + 2, row_h - 4, C.orange, nil, { kind = "unstage", path = item.path })
        else
          local sw = math.ceil(sf:get_width("Stage") + 14 * SCALE)
          rx = rx - sw
          self:add_btn("stage:" .. i, "Stage", rx, cy + 2, row_h - 4, C.green, nil, { kind = "stage", path = item.path })
        end
        local lbl_x = x + pad + 34 * SCALE
        local disp = truncate_text(sf, item.path, math.max(40, rx - lbl_x - 8 * SCALE))
        renderer.draw_text(sf, disp, lbl_x, ty, style.text)
        self.hit_rects[#self.hit_rects + 1] = {
          id = rid, x = x + pad, y = cy, w = math.max(20, rx - x - pad - 4 * SCALE), h = row_h,
          payload = { kind = "open_file", path = item.path, is_conflict = (group_kind == "conflict") },
        }
      end
      cy = cy + row_h
    end
    cy = cy + 4 * SCALE
  end

  draw_group("⚠ MERGE CONFLICTS", C.red, sum.conflicts or {}, "conflict")
  draw_group("+ STAGED CHANGES", C.green, sum.staged or {}, "staged")
  draw_group("● MODIFIED", C.orange, sum.unstaged or {}, "unstaged")
  draw_group("? UNTRACKED", C.muted, sum.untracked or {}, "untracked")

  if #(sum.conflicts or {}) + #(sum.staged or {}) + #(sum.unstaged or {}) + #(sum.untracked or {}) == 0 then
    renderer.draw_text(sf, "Working tree clean — no uncommitted changes.", x + pad, cy + 8 * SCALE, style.dim)
  end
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

  -- Selected Commit Action Strip docked at top of Commits area
  if self.selected_commit then
    local act_h = math.floor(fh + 10 * SCALE)
    renderer.draw_rect(x, content_y, w, act_h, style.background3 or style.background)
    local sc = self.selected_commit
    local cx = x + 8 * SCALE
    cx = self:draw_badge(sc.short_hash, cx, content_y + 2, act_h - 4, C.blue, C.blue_bg)
    if sc.hash ~= "UNCOMMITTED" then
      cx = self:add_btn("cm:diff", "Diff Files", cx, content_y + 2, act_h - 4, C.cyan, nil, { kind = "commit_diff", commit = sc })
      cx = self:add_btn("cm:cp", "Cherry-Pick", cx, content_y + 2, act_h - 4, C.green, nil, { kind = "cherry_pick", commit = sc })
      cx = self:add_btn("cm:br", "Branch Here", cx, content_y + 2, act_h - 4, C.purple, nil, { kind = "branch_from", commit = sc })
      cx = self:add_btn("cm:co", "Checkout", cx, content_y + 2, act_h - 4, C.orange, nil, { kind = "checkout_ref", ref = sc.hash })
      self:add_btn("cm:copy", "Copy SHA", cx, content_y + 2, act_h - 4, style.text, nil, { kind = "copy", text = sc.hash })
    else
      self:add_btn("cm:open_chg", "Inspect Changes →", cx, content_y + 2, act_h - 4, C.orange, C.orange_bg, { kind = "tab", idx = 1 })
    end
    list_y = content_y + act_h
    list_h = math.max(0, content_h - act_h)
  end

  if not self.cached_layout or self.last_width ~= w then
    self.cached_layout = self:calculate_layout(w)
    self.last_width = w
  end
  local layout = self.cached_layout
  local col_w, gx, eff_cols = layout.col_w, layout.graph_abs_x, layout.eff_cols
  local rh, mt, ph = self.row_height, cfg.margin_top * SCALE, cfg.pad_h * SCALE
  local content_bot = list_y + list_h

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
    renderer.draw_text(sf, commit.short_hash, math.floor(layout.hash_abs_x), ty, style.dim)

    local tx = layout.msg_abs_x
    for _, br in ipairs(self:parse_branches(commit.refs)) do
      local bw = sf:get_width(br.name) + ph
      if tx + bw > layout.msg_abs_x + layout.msg_max_w * 0.45 then break end
      local b_bg = br.is_head and commit.color or C.pill_bg
      renderer.draw_rect(math.floor(tx), math.floor(cy - (fh + 4 * SCALE) * 0.5), math.ceil(bw), math.ceil(fh + 4 * SCALE), b_bg)
      renderer.draw_text(sf, br.name, math.floor(tx + ph * 0.5), ty, C.white)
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
  local sf, fh, pad = self.sf, self.fh, 10 * SCALE
  local bar_h = math.floor(fh + 10 * SCALE)
  local row_h = math.floor(fh + 10 * SCALE)
  local cy = content_y + 6 * SCALE - self.scroll.y

  local bx = x + pad
  bx = self:add_btn("br:new", "+ Create Branch", bx, cy, bar_h, C.green, C.green_bg, { kind = "create_branch" })
  bx = self:add_btn("rem:add_up", "+ Add Upstream", bx, cy, bar_h, C.purple, C.purple_bg, { kind = "add_upstream" })
  if not (self.summary and self.summary.remotes and self.summary.remotes.upstream) then
    bx = self:add_btn("rem:fork", "Fork Repo", bx, cy, bar_h, C.orange, C.orange_bg, { kind = "fork_repo" })
  end
  self:add_btn("rel:draft", "Release Draft", bx, cy, bar_h, C.cyan, nil, { kind = "draft_release" })
  cy = cy + bar_h + 8 * SCALE

  renderer.draw_text(sf, "LOCAL BRANCHES & UPSTREAM TRACKING", x + pad, cy, C.blue)
  cy = cy + row_h
  for i, br in ipairs(self.branches) do
    if cy + row_h >= content_y and cy <= content_y + content_h then
      local ty = math.floor(cy + (row_h - fh) * 0.5)
      local label = (br.is_current and "* " or "  ") .. br.name
      if br.upstream then
        label = label .. string.format("  →  %s (↑%d ↓%d)", br.upstream, br.ahead, br.behind)
      else
        label = label .. "  (no upstream)"
      end
      local rx = x + w - pad
      if not br.is_current then
        local rb_w = math.ceil(sf:get_width("Rebase") + 14 * SCALE)
        rx = rx - rb_w
        self:add_btn("br_rb:" .. i, "Rebase", rx, cy + 2, row_h - 4, C.purple, nil, { kind = "rebase_branch", branch = br.name })
        rx = rx - 4 * SCALE
        local mg_w = math.ceil(sf:get_width("Merge") + 14 * SCALE)
        rx = rx - mg_w
        self:add_btn("br_mg:" .. i, "Merge", rx, cy + 2, row_h - 4, C.cyan, nil, { kind = "merge_branch", branch = br.name })
        rx = rx - 4 * SCALE
        local co_w = math.ceil(sf:get_width("Checkout") + 14 * SCALE)
        rx = rx - co_w
        self:add_btn("br_co:" .. i, "Checkout", rx, cy + 2, row_h - 4, C.green, nil, { kind = "checkout_ref", ref = br.name })
      else
        local up_w = math.ceil(sf:get_width("Set Upstream") + 14 * SCALE)
        rx = rx - up_w
        self:add_btn("br_up:" .. i, "Set Upstream", rx, cy + 2, row_h - 4, C.orange, nil, { kind = "set_upstream", branch = br.name })
      end
      renderer.draw_text(sf, truncate_text(sf, label, math.max(40, rx - x - pad - 8 * SCALE)), x + pad, ty, br.is_current and C.green or style.text)
    end
    cy = cy + row_h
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
      if cy + row_h >= content_y and cy <= content_y + content_h then
        local ty = math.floor(cy + (row_h - fh) * 0.5)
        local is_cur_wt = core.project_dir and (wt.path:lower():gsub("[/\\]+$", "") == core.project_dir:lower():gsub("[/\\]+$", ""))
        local rx = x + w - pad
        if not is_cur_wt then
          local rm_w = math.ceil(sf:get_width("Remove") + 14 * SCALE)
          rx = rx - rm_w
          self:add_btn("wt_rm:" .. i, "Remove", rx, cy + 2, row_h - 4, C.red, C.red_bg, { kind = "wt_remove", path = wt.path })
          rx = rx - 4 * SCALE
          local op_w = math.ceil(sf:get_width("Open") + 14 * SCALE)
          rx = rx - op_w
          self:add_btn("wt_op:" .. i, "Open", rx, cy + 2, row_h - 4, C.green, nil, { kind = "wt_open", path = wt.path })
        end
        local lbl = string.format("%s [%s]  %s", wt.branch or "HEAD", wt.head or "", wt.path)
        renderer.draw_text(sf, truncate_text(sf, lbl, math.max(40, rx - x - pad - 12 * SCALE)), x + pad + 6 * SCALE, ty, is_cur_wt and C.green or style.text)
      end
      cy = cy + row_h
    end
  end
end

--------------------------------------------------------------------------------
-- Tab 4 & 5: GitHub Issues & PRs
--------------------------------------------------------------------------------

function GitTimelineView:draw_gh_tab(gh_idx, x, content_y, w, content_h)
  local sf, fh, pad = self.sf, self.fh, 10 * SCALE
  local is_pr = (gh_idx == 2)
  local bar_h = math.floor(fh + 10 * SCALE)

  -- Top Filter & Create Bar
  renderer.draw_rect(x, content_y, w, bar_h + 6 * SCALE, style.background3 or style.background)
  local fx = x + pad
  local fy = content_y + 3 * SCALE
  local states = is_pr and { "open", "merged", "closed", "all" } or { "open", "closed", "all" }
  for _, st in ipairs(states) do
    local active = (self.gh_states[gh_idx] == st)
    fx = self:add_btn("gh_st:" .. gh_idx .. ":" .. st, st:sub(1, 1):upper() .. st:sub(2), fx, fy, bar_h,
      active and C.white or style.dim, active and C.blue_bg or nil, { kind = "gh_state", gh_idx = gh_idx, state = st })
  end

  local modes = is_pr
    and { { id = "all", lbl = "All" }, { id = "me", lbl = "@me" }, { id = "triage", lbl = "Reviews" } }
    or  { { id = "all", lbl = "All" }, { id = "me", lbl = "@me" }, { id = "triage", lbl = "Assigned" } }
  for _, m in ipairs(modes) do
    local active = (self.gh_author_modes[gh_idx] == m.id)
    fx = self:add_btn("gh_am:" .. gh_idx .. ":" .. m.id, m.lbl, fx, fy, bar_h,
      active and C.white or style.dim, active and C.purple_bg or nil, { kind = "gh_author_mode", gh_idx = gh_idx, mode = m.id })
  end

  local filter_txt = (self.gh_filters[gh_idx] ~= "") and ("Filter: " .. self.gh_filters[gh_idx]) or "🔍 Search"
  fx = self:add_btn("gh_flt:" .. gh_idx, filter_txt, fx, fy, bar_h, C.cyan, nil, { kind = "gh_filter", gh_idx = gh_idx })
  self:add_btn("gh_new:" .. gh_idx, is_pr and "+ New PR" or "+ New Issue", x + w - pad - math.ceil(sf:get_width(is_pr and "+ New PR" or "+ New Issue") + 14 * SCALE),
    fy, bar_h, C.green, C.green_bg, { kind = is_pr and "new_pr" or "new_issue" })

  local list_y = content_y + bar_h + 6 * SCALE
  local list_h = math.max(0, content_h - (bar_h + 6 * SCALE))

  if self.gh_loading[gh_idx] then
    renderer.draw_text(sf, "Loading...", x + pad, list_y + pad, style.dim)
    return
  elseif self.gh_error[gh_idx] then
    renderer.draw_text(sf, self.gh_error[gh_idx], x + pad, list_y + pad, C.red)
    return
  end

  local items = self:filtered_gh_items(gh_idx)
  if #items == 0 then
    renderer.draw_text(sf, "No matching items.", x + pad, list_y + pad, style.dim)
    return
  end

  local row_h = math.floor(fh * 2.7 + 10 * SCALE)
  for i, item in ipairs(items) do
    local iy = list_y + (i - 1) * row_h - self.scroll.y
    if iy + row_h < list_y or iy > list_y + list_h then goto skip_gh end

    local is_hov = (self.gh_hovered == i)
    renderer.draw_rect(x, iy, w, row_h, is_hov and C.row_hover or style.background)
    if i > 1 then
      renderer.draw_rect(x + pad, iy, w - pad * 2, 1, C.row_div)
    end

    local top_y = iy + 4 * SCALE
    local bot_y = iy + fh + 9 * SCALE
    local lx = x + pad

    -- State pill
    local state = item.state or "OPEN"
    lx = self:draw_badge(state, lx, top_y, fh + 4 * SCALE, status_color(state), { status_color(state)[1], status_color(state)[2], status_color(state)[3], 42 })

    if is_pr and item.isDraft then
      lx = self:draw_badge("Draft", lx, top_y, fh + 4 * SCALE, C.muted, C.pill_bg)
    end
    if is_pr and item.mergeable == "CONFLICTING" then
      lx = self:draw_badge("⚠ Conflicts", lx, top_y, fh + 4 * SCALE, C.red, C.red_bg)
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
      lx = self:add_btn("pr_ci:" .. i, ci_lbl, lx, top_y, fh + 4 * SCALE, ci_fg, ci_bg, { kind = "pr_checks", number = item.number })
    end

    local num_str = "#" .. tostring(item.number or "?")
    renderer.draw_text(sf, num_str, lx, top_y + 2 * SCALE, style.dim)
    lx = lx + sf:get_width(num_str) + 6 * SCALE

    -- Right-aligned action pills on hovered/selected row + date
    local date_str = time_ago(item.createdAt or "")
    local rx = x + w - pad - sf:get_width(date_str)
    renderer.draw_text(sf, date_str, rx, top_y + 2 * SCALE, style.dim)

    local ttl = truncate_text(sf, item.title or "(no title)", math.max(20, rx - lx - 8 * SCALE))
    if ttl ~= "" then renderer.draw_text(sf, ttl, lx, top_y + 2 * SCALE, style.text) end

    -- Second row: Author, branch info (PRs), Labels, + Quick Actions
    local blx = x + pad
    local author_login = type(item.author) == "table" and item.author.login or item.author
    if author_login and author_login ~= "" then
      local auth = "@" .. tostring(author_login)
      renderer.draw_text(sf, auth, blx, bot_y, C.cyan)
      blx = blx + sf:get_width(auth) + 8 * SCALE
    end

    if is_pr and item.headRefName and item.baseRefName then
      local owner = (item.isCrossRepository and type(item.headRepositoryOwner) == "table" and item.headRepositoryOwner.login)
        and (item.headRepositoryOwner.login .. ":") or ""
      local br_info = owner .. item.headRefName .. " → " .. item.baseRefName
      blx = self:draw_badge(truncate_text(sf, br_info, 220 * SCALE), blx, bot_y - 1, fh + 3 * SCALE, C.blue, C.blue_bg)
    end

    if type(item.labels) == "table" then
      for _, lbl in ipairs(item.labels) do
        if type(lbl) == "table" and lbl.name then
          local hex = tostring(lbl.color or "888888")
          local r = tonumber(hex:sub(1, 2), 16) or 140
          local g = tonumber(hex:sub(3, 4), 16) or 140
          local b = tonumber(hex:sub(5, 6), 16) or 140
          if blx < x + w - 210 * SCALE then
            blx = self:draw_badge(lbl.name, blx, bot_y - 1, fh + 3 * SCALE, { r, g, b, 240 }, { r, g, b, 45 })
          end
        end
      end
    end

    -- Right-side row action pills
    local ax = x + w - pad
    local function put_row_act(aid, lbl, fg, bg, payload)
      local bw = math.ceil(sf:get_width(lbl) + 12 * SCALE)
      ax = ax - bw
      if ax > blx + 4 * SCALE then
        self:add_btn(aid, lbl, ax, bot_y - 2, fh + 5 * SCALE, fg, bg, payload)
      end
      ax = ax - 4 * SCALE
    end
    put_row_act("gh_web:" .. i, "Browser", style.dim, nil, { kind = "open_url", url = item.url })
    if is_pr and item.number then
      put_row_act("gh_wt:" .. i, "Worktree", C.purple, C.purple_bg, { kind = "pr_worktree", number = item.number })
      put_row_act("gh_df:" .. i, "Diff", C.cyan, nil, { kind = "pr_diff", number = item.number })
      put_row_act("gh_co:" .. i, "Checkout", C.green, C.green_bg, { kind = "pr_checkout", number = item.number })
    elseif (not is_pr) and item.number then
      put_row_act("gh_ib:" .. i, "Branch", C.purple, C.purple_bg, { kind = "issue_branch", number = item.number, title = item.title })
    end

    local iy1, iy2 = math.max(list_y, iy), math.min(list_y + list_h, iy + row_h)
    if iy2 > iy1 then
      self.hit_rects[#self.hit_rects + 1] = {
        id = "gh_row:" .. i, x = x, y = iy1, w = math.max(20, ax - x), h = iy2 - iy1,
        payload = { kind = "gh_open", item = item, is_pr = is_pr, idx = i },
      }
    end
    ::skip_gh::
  end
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
      self.active_tab = p.idx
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
      local node = core.root_view.root_node:get_node_for_view(treeview)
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
