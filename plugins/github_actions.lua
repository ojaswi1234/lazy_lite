
-- [AUTO-GENERATED CACHED COLORS FOR GC OPTIMIZATION]
local _COLOR_CACHE_0 = {220, 100, 220, 255}
local _COLOR_CACHE_1 = {220, 80,  80, 255}
local _COLOR_CACHE_2 = {100, 220, 100, 255}
local _COLOR_CACHE_3 = {255,255,255,30}
local _COLOR_CACHE_4 = {100, 180, 255, 255}
local _COLOR_CACHE_5 = {255, 255, 255, 10}
local _COLOR_CACHE_6 = {255, 200, 60, 255}
local _COLOR_CACHE_7 = {220,80,80,255}
local _COLOR_CACHE_8 = {100,180,255,255}
local _COLOR_CACHE_9 = {220, 80, 80, 255}
local _COLOR_CACHE_10 = {80, 200, 120, 255}
local _COLOR_CACHE_11 = {255,255,255,10}
local _COLOR_CACHE_12 = {160, 160, 160, 255}
local _COLOR_CACHE_13 = {255,255,255,15}
local _COLOR_CACHE_14 = {255, 180,  50, 255}
local _COLOR_CACHE_15 = {100, 200, 255, 255}
local _COLOR_CACHE_16 = {120, 120, 120, 200}
local _COLOR_CACHE_17 = {255, 120, 120, 255}
local _COLOR_CACHE_18 = {30,30,30,255}
local _COLOR_CACHE_19 = {255,255,255,255}
-- mod-version:3
-- GitHub Actions & Insights panels — injected into the terminal bottom sheet
-- Adds "Actions" and "Insights" tabs alongside the existing terminal sessions.
-- Clicking those tabs replaces the terminal content area with GitHub data.
-- Shell sessions are untouched; switching back to any shell tab restores the terminal.

local core    = require "core"
local config  = require "core.config"
local command = require "core.command"
local style   = require "core.style"
local process = require "process"
local common  = require "core.common"
local ui_smooth = require "libraries.ui_smooth"

-- ─── Tiny JSON helpers ────────────────────────────────────────────────────────

local function parse_json_array(text)
  local items = {}
  -- gh outputs arrays of objects; extract each { ... }
  -- We use a greedy approach: find balanced braces
  local depth, start = 0, nil
  for i = 1, #text do
    local c = text:byte(i)
    if c == 123 then  -- '{'
      depth = depth + 1
      if depth == 1 then start = i end
    elseif c == 125 then  -- '}'
      depth = depth - 1
      if depth == 0 and start then
        local obj_str = text:sub(start, i)
        local item = {}
        for k, v in obj_str:gmatch('"([^"]+)"%s*:%s*"([^"]*)"') do
          item[k] = v
        end
        for k, v in obj_str:gmatch('"([^"]+)"%s*:%s*(-?%d+)') do
          if not item[k] then item[k] = tonumber(v) end
        end
        if next(item) then table.insert(items, item) end
        start = nil
      end
    end
  end
  return items
end

local _CONTRAST_CACHE = {}
local function luminance(r,g,b) return r*.299+g*.587+b*.114 end
local function contrast_bg(base)
  if type(base)~="table" then return base end
  local r,g,b,a=base[1] or 0, base[2] or 0, base[3] or 0, base[4] or 255
  local key = r .. ":" .. g .. ":" .. b .. ":" .. a
  local cached = _CONTRAST_CACHE[key]
  if cached then return cached end
  local out
  if luminance(r,g,b)>128 then
    out = {math.max(0,math.floor(r*.92)),math.max(0,math.floor(g*.92)),math.max(0,math.floor(b*.92)),a}
  else
    out = {math.min(255,math.floor(r+(255-r)*.08)),math.min(255,math.floor(g+(255-g)*.08)),math.min(255,math.floor(b+(255-b)*.08)),a}
  end
  _CONTRAST_CACHE[key] = out
  return out
end

local _ALPHA_COLOR_CACHE = {}
local function with_alpha(col, alpha)
  if type(col) ~= "table" then return col end
  local r, g, b = col[1] or 120, col[2] or 120, col[3] or 120
  local key = r .. ":" .. g .. ":" .. b .. ":" .. alpha
  local cached = _ALPHA_COLOR_CACHE[key]
  if not cached then
    cached = { r, g, b, alpha }
    _ALPHA_COLOR_CACHE[key] = cached
  end
  return cached
end

local function get_actions_row_h(fh)
  return math.floor(fh * 2.1 + 10 * SCALE)
end

local function small_font()
  local ok,f=pcall(function()
    return renderer.font.load(
      style.code_font:get_path(),
      math.max(8,math.floor(style.code_font:get_size()*.82)),
      {antialiasing="subpixel",hinting="slight"})
  end)
  return (ok and f) or style.code_font
end

-- ─── Shared state ─────────────────────────────────────────────────────────────

-- Panel IDs (terminals use positive integers as session indices)
local PANEL_ACTIONS  = "actions"
local PANEL_INSIGHTS = "insights"

local gh_state = {
  -- active extra panel or nil (means show terminal session)
  active_panel   = nil,

  -- Actions data
  actions_items  = {},
  actions_loading= false,
  actions_error  = nil,
  actions_scroll = 0,
  actions_target_scroll = 0,
  actions_tab_rects = {},
  run_details_target_scroll = 0,

  -- Insights data  
  insights       = nil,  -- { stars, forks, watchers, open_issues, language, description }
  contrib_items  = {},   -- top contributors
  insights_loading = false,
  insights_error  = nil,
  insights_scroll = 0,
  insights_target_scroll = 0,
  -- rate limiting
  last_actions_refresh = 0,
  last_insights_refresh = 0,

  sf = nil,   -- small font (lazy init)

  -- extra tab button rects (drawn by our hook into TermView:draw)
  extra_tab_rects = {},
}

local function get_sf()
  if not gh_state.sf then gh_state.sf = small_font() end
  return gh_state.sf
end

-- ─── Data fetching ────────────────────────────────────────────────────────────

local gh_is_installing = false

local function auto_install_gh()
  if gh_is_installing then return end
  gh_is_installing = true
  core.log("GitHub CLI not found. Auto-installing in terminal...")
  local install_cmd
  if PLATFORM == "Windows" then
    install_cmd = 'winget install --id GitHub.cli -e --source winget'
  elseif PLATFORM == "Mac OS X" then
    install_cmd = 'brew install gh'
  else
    install_cmd = 'curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg && sudo chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg && echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null && sudo apt update && sudo apt install gh -y'
  end
  
  command.perform("terminal:toggle")
  core.add_thread(function()
    coroutine.yield(0.2)
    local term = nil
    for _, v in ipairs(core.root_view.root_node:get_children()) do
      if v.get_name and v:get_name() == "Terminal" then term = v break end
    end
    if term and term.run then
      term:run(install_cmd)
      core.add_thread(function() coroutine.yield(60) gh_is_installing = false end)
    else
      gh_is_installing = false
    end
  end)
end

local function run_gh(args, callback)
  local p_dir = core.project_dir or ""
  if core.notifications and core.notifications.begin_bg_task then
    core.notifications.begin_bg_task()
  end
  core.add_thread(function()
    local function finish(out, err)
      if core.notifications and core.notifications.end_bg_task then
        core.notifications.end_bg_task()
      end
      callback(out, err)
    end
    local p = process.start(args, {
      stdout = process.REDIRECT_PIPE,
      stderr = process.REDIRECT_PIPE,
      cwd    = p_dir ~= "" and p_dir or nil,
    })
    if not p then 
      auto_install_gh()
      finish(nil, "Failed to start gh") 
      return 
    end

    local out, err = "", ""
    while p:returncode() == nil do
      out = out .. (p:read_stdout(4096) or "")
      err = err .. (p:read_stderr(4096) or "")
      coroutine.yield(0.05)
    end
    while true do local c=p:read_stdout(4096) or ""; if c==""then break end; out=out..c end
    while true do local c=p:read_stderr(4096) or ""; if c==""then break end; err=err..c end

    if p:returncode() ~= 0 then
      finish(nil, err:match("%S") and err:gsub("[\r\n]+"," ") or "gh error")
    else
      finish(out, nil)
    end
  end)
end

local function fetch_actions()
  if gh_state.actions_loading then return end
  if os.time() - gh_state.last_actions_refresh < 30 then return end  -- refresh at most every 30s
  gh_state.last_actions_refresh = os.time()
  gh_state.actions_loading = true
  gh_state.actions_error   = nil
  core.redraw = true

  run_gh(
    {"gh", "run", "list",
     "--json", "databaseId,displayTitle,status,conclusion,workflowName,headBranch,createdAt",
     "--limit", "30"},
    function(out, err)
      gh_state.actions_loading = false
      if err then
        if err:match("HTTP 404") then
          gh_state.actions_error = "No GitHub Actions found for this repository."
        else
          gh_state.actions_error = err
        end
      else
        gh_state.actions_items = parse_json_array(out or "")
      end
      core.redraw = true
    end
  )
end

local function fetch_insights()
  if gh_state.insights_loading then return end
  if os.time() - gh_state.last_insights_refresh < 120 then return end  -- refresh at most every 2 min
  gh_state.last_insights_refresh = os.time()
  gh_state.insights_loading = true
  gh_state.insights_error   = nil
  core.redraw = true

  -- Fetch repo info using jq for a flat JSON struct
  run_gh(
    {"gh", "repo", "view", "--json",
     "name,description,stargazerCount,forkCount,watchers,primaryLanguage,createdAt,updatedAt,licenseInfo,issues,pullRequests,latestRelease",
     "--jq", '{"name":.name,"description":(.description//""),"stars":.stargazerCount,"forks":.forkCount,"watchers":.watchers.totalCount,"language":(.primaryLanguage.name//""),"created":.createdAt,"updated":.updatedAt,"license":(.licenseInfo.name//"None"),"issues":.issues.totalCount,"prs":.pullRequests.totalCount,"release":(.latestRelease.tagName//"None")}'},
    function(out, err)
      if err then
        gh_state.insights_error   = err
        gh_state.insights_loading = false
        core.redraw = true
        return
      end
      -- Parse flat JSON
      local info = {}
      if out then
        for k,v in out:gmatch('"([^"]+)"%s*:%s*"([^"]*)"') do info[k]=v end
        for k,v in out:gmatch('"([^"]+)"%s*:%s*(-?%d+)') do info[k]=tonumber(v) end
      end
      gh_state.insights = info

      -- Fetch top contributors
      run_gh(
        {"gh", "api", "repos/{owner}/{repo}/contributors",
         "--paginate", "--jq", ".[0:10] | .[] | {login:.login, contributions:.contributions}"},
        function(cout, cerr)
          if not cerr and cout then
            gh_state.contrib_items = {}
            for line in cout:gmatch("[^\r\n]+") do
              local item = {}
              for k,v in line:gmatch('"([^"]+)"%s*:%s*"([^"]*)"') do item[k]=v end
              for k,v in line:gmatch('"([^"]+)"%s*:%s*(-?%d+)') do if not item[k] then item[k]=tonumber(v) end end
              if item.login then table.insert(gh_state.contrib_items, item) end
            end
          end
          
          -- Fetch open issues (good for open source contributors)
          run_gh(
            {"gh", "issue", "list", "--state", "open", "--limit", "5", "--json", "title,number"},
            function(iout, ierr)
              gh_state.insights_loading = false
              if not ierr and iout then
                gh_state.insights_issues = parse_json_array(iout)
              end
              core.redraw = true
            end
          )
        end
      )
    end
  )
end

-- ─── Status/conclusion colors ─────────────────────────────────────────────────

local function conclusion_color(conclusion, status)
  status     = (status or ""):lower()
  conclusion = (conclusion or ""):lower()
  if status == "in_progress" or status == "queued" or status == "waiting" then
    return _COLOR_CACHE_6   -- yellow: running
  end
  if conclusion == "success"   then return _COLOR_CACHE_10  end  -- green
  if conclusion == "failure"   then return _COLOR_CACHE_1  end  -- red
  if conclusion == "cancelled" then return _COLOR_CACHE_12 end  -- grey
  if conclusion == "skipped"   then return _COLOR_CACHE_16 end
  return style.dim or _COLOR_CACHE_12
end

local function status_icon(conclusion, status)
  status     = (status or ""):lower()
  conclusion = (conclusion or ""):lower()
  if status == "in_progress" then return "[~]" end
  if status == "queued"      then return "[.]" end
  if conclusion == "success"   then return "[+]" end
  if conclusion == "failure"   then return "[x]" end
  if conclusion == "cancelled" then return "[-]" end
  return "[o]"
end

local function fmt_date(iso)
  if not iso or iso == "" then return "" end
  return iso:match("^(%d+%-%d+%-%d+)") or iso
end

-- ─── Panel rendering ──────────────────────────────────────────────────────────

local function draw_run_details(x, y, w, h)
  local sf = get_sf()
  local fh = math.floor(sf:get_height())
  local pad = 10 * SCALE
  local base = style.background or _COLOR_CACHE_18
  local bg = contrast_bg(base)
  
  renderer.draw_rect(x, y, w, h, bg)
  
  -- Header
  local hdr_h = fh + pad * 2
  renderer.draw_rect(x, y, w, hdr_h, _COLOR_CACHE_5)
  renderer.draw_text(sf, "← Back to Runs  |  Run #" .. tostring(gh_state.run_details_id), x + pad, math.floor(y + pad), style.text)
  
  y = y + hdr_h
  h = h - hdr_h
  
  if gh_state.run_details_loading then
    renderer.draw_text(sf, "Fetching workflow details and logs...", x + pad, y + pad, style.dim)
    return
  end
  
  local lines = gh_state.run_details_text
  if not lines then return end
  
  core.push_clip_rect(x, y, w, h)
  local line_h = math.floor(fh * 1.3)
  local oy = y - gh_state.run_details_scroll
  
  for i, line in ipairs(lines) do
    local ry = oy + (i - 1) * line_h
    if ry + line_h < y or ry > y + h then goto skip end
    
    local c = style.text
    if line:match("^#") then c = style.accent end
    if line:match("%[x%]") or line:match("Failed") then c = _COLOR_CACHE_9 end
    if line:match("%[%+%]") then c = _COLOR_CACHE_10 end
    
    renderer.draw_text(sf, line, x + pad, ry, c)
    ::skip::
  end
  core.pop_clip_rect()
  
  local total_h = #lines * line_h
  local max_s = math.max(0, total_h - h + pad * 2)
  gh_state.run_details_scroll = math.max(0, math.min(gh_state.run_details_scroll, max_s))
end

local function draw_actions_panel(x, y, w, h)
  local sf   = get_sf()
  local fh   = math.floor(sf:get_height())
  local row_h= get_actions_row_h(fh)
  local pad  = 10*SCALE
  local base = style.background or _COLOR_CACHE_18
  local bg   = contrast_bg(base)
  local hdr_bg = contrast_bg(bg)

  if gh_state.run_details_id then
    draw_run_details(x, y, w, h)
    return
  end

  renderer.draw_rect(x, y, w, h, bg)

  if gh_state.actions_loading then
    renderer.draw_text(sf, "Fetching workflow runs...", x+pad, y+pad, style.dim)
    return
  end
  if gh_state.actions_error then
    renderer.draw_text(sf, "Error: " .. gh_state.actions_error, x+pad, y+pad, _COLOR_CACHE_7)
    renderer.draw_text(sf, "(Is gh authenticated? Run: gh auth login)", x+pad, y+pad+fh+4*SCALE, style.dim)
    return
  end

  local items = gh_state.actions_items
  if #items == 0 then
    renderer.draw_text(sf, "No workflow runs found.", x+pad, y+pad, style.dim)
    return
  end

  core.push_clip_rect(x, y, w, h)

  local oy = y - gh_state.actions_scroll

  for i, run in ipairs(items) do
    local ry = oy + (i-1) * row_h
    if ry + row_h < y or ry > y + h then goto skip end

    -- row bg
    local row_bg = (gh_state.actions_hover == i) and _COLOR_CACHE_11 or style.background
    renderer.draw_rect(x, ry, w, row_h, row_bg)

    -- divider
    if i > 1 then
      renderer.draw_rect(x+pad, ry, w-pad*2, math.ceil(SCALE), _COLOR_CACHE_13)
    end

    -- Status icon + color + top/bottom line baselines
    local c   = conclusion_color(run.conclusion, run.status)
    local ico = status_icon(run.conclusion, run.status)
    local top_y = math.floor(ry + 4 * SCALE)
    local bot_y = math.floor(ry + fh + 6 * SCALE)
    renderer.draw_text(sf, ico, x+pad, top_y, c)
    local ico_w = sf:get_width(ico) + 8*SCALE

    -- Right-side metrics (Date + Conclusion badge)
    local date_str = fmt_date(run.createdAt or "")
    local date_w   = sf:get_width(date_str)
    local badge = (run.conclusion or run.status or "pending"):upper()
    badge = badge:gsub("_"," ")
    local badge_w = sf:get_width(badge) + 8*SCALE
    local badge_x = x + w - pad - date_w - badge_w - 8*SCALE
    local badge_y2 = math.floor(top_y - 2*SCALE)

    -- Workflow name (dim, small, clamped cleanly)
    local wf_name = run.workflowName or "Workflow"
    local max_wf_w = math.max(40 * SCALE, (badge_x - (x + pad + ico_w)) * 0.42)
    wf_name = ui_smooth.truncate_utf8(sf, wf_name, max_wf_w)
    local wf_w = sf:get_width(wf_name)
    renderer.draw_text(sf, wf_name, x+pad+ico_w, top_y, style.dim)

    -- Run title (main, clamped before badge_x so it never collides)
    local title = run.displayTitle or run.name or "Run"
    local title_x = x+pad+ico_w+wf_w+8*SCALE
    local title_max = badge_x - 8*SCALE - title_x
    if title_max > 20*SCALE then
      title = ui_smooth.truncate_utf8(sf, title, title_max)
      renderer.draw_text(sf, title, title_x, top_y, style.text)
    end

    -- Branch (second line, clipped before right edge)
    local branch = run.headBranch or ""
    if branch ~= "" then
      local branch_max = math.max(30*SCALE, w - pad*2 - ico_w)
      local btxt = ui_smooth.truncate_utf8(sf, "branch: " .. branch, branch_max)
      renderer.draw_text(sf, btxt, x+pad+ico_w, bot_y, with_alpha(style.dim, 180))
    end

    -- Date
    renderer.draw_text(sf, date_str, x+w-pad-date_w, top_y, with_alpha(style.dim, 140))

    -- Conclusion badge
    renderer.draw_rect(math.floor(badge_x), badge_y2, math.ceil(badge_w), math.ceil(fh+4*SCALE), with_alpha(c, 40))
    renderer.draw_text(sf, badge, math.floor(badge_x+4*SCALE), math.floor(badge_y2+2*SCALE), c)

    ::skip::
  end

  core.pop_clip_rect()

  -- Scroll clamp
  local total_h = #items * row_h
  local max_s   = math.max(0, total_h - h)
  gh_state.actions_scroll = math.max(0, math.min(gh_state.actions_scroll, max_s))
  gh_state.actions_target_scroll = math.max(0, math.min(gh_state.actions_target_scroll or gh_state.actions_scroll, max_s))
end

local function draw_stat_card(x, y, w, h, label, value, color, sf, fh)
  local bg = contrast_bg(contrast_bg(style.background or _COLOR_CACHE_18))
  renderer.draw_rect(math.floor(x), math.floor(y), math.ceil(w), math.ceil(h), bg)
  -- top accent bar
  renderer.draw_rect(math.floor(x), math.floor(y), math.ceil(w), math.ceil(3*SCALE), color)
  -- value (big)
  local val_str = tostring(value or "—")
  local val_w   = sf:get_width(val_str)
  renderer.draw_text(sf, val_str,
    math.floor(x + (w - val_w)*0.5),
    math.floor(y + h*0.3),
    color)
  -- label (small dim)
  local lbl_w = sf:get_width(label)
  renderer.draw_text(sf, label,
    math.floor(x + (w - lbl_w)*0.5),
    math.floor(y + h*0.6),
    style.dim)
end

local function draw_insights_panel(x, y, w, h)
  local sf  = get_sf()
  local fh  = math.floor(sf:get_height())
  local pad = 10*SCALE
  local base= style.background or _COLOR_CACHE_18
  local bg  = contrast_bg(base)

  renderer.draw_rect(x, y, w, h, bg)

  if gh_state.insights_loading then
    renderer.draw_text(sf, "Fetching repository insights...", x+pad, y+pad, style.dim)
    return
  end
  if gh_state.insights_error then
    renderer.draw_text(sf, "Error: " .. gh_state.insights_error, x+pad, y+pad, _COLOR_CACHE_7)
    renderer.draw_text(sf, "(Run: gh auth login)", x+pad, y+pad+fh+4*SCALE, style.dim)
    return
  end
  if not gh_state.insights then
    renderer.draw_text(sf, "No data.", x+pad, y+pad, style.dim)
    return
  end

  core.push_clip_rect(x, y, w, h)

  local info = gh_state.insights
  local cy   = y + pad - gh_state.insights_scroll

  -- Repo name + description
  local name = info.name or "Repository"
  renderer.draw_text(sf, name, x+pad, cy, style.text)
  cy = cy + fh + 4*SCALE
  if info.description and info.description ~= "" then
    -- word-wrap description
    local words = {}; for w in info.description:gmatch("%S+") do table.insert(words,w) end
    local line = ""; local max_w = w - pad*2
    for _, word in ipairs(words) do
      local test = line ~= "" and (line.." "..word) or word
      if sf:get_width(test) > max_w then
        if line ~= "" then
          renderer.draw_text(sf, line, x+pad, cy, style.dim)
          cy = cy + fh + 2*SCALE
        end
        line = word
      else
        line = test
      end
    end
    if line ~= "" then
      renderer.draw_text(sf, line, x+pad, cy, style.dim)
      cy = cy + fh + 2*SCALE
    end
  end
  cy = cy + 8*SCALE

  -- Stat cards row
  local card_gap  = 6*SCALE
  local n_cards   = 5
  local card_w    = math.floor((w - pad*2 - card_gap*(n_cards-1)) / n_cards)
  local card_h    = math.floor(fh * 3.5)
  local colors    = {
    _COLOR_CACHE_15,  -- stars: blue
    _COLOR_CACHE_2,  -- forks: green
    _COLOR_CACHE_14,  -- watchers: orange
    _COLOR_CACHE_0,  -- issues: purple
    _COLOR_CACHE_17,  -- prs: red
  }
  local cards = {
    {label="Stars",      value=info.stars},
    {label="Forks",      value=info.forks},
    {label="Watchers",   value=info.watchers},
    {label="Issues",     value=info.issues},
    {label="Pull Reqs",  value=info.prs},
  }
  for i, card in ipairs(cards) do
    local cx2 = x + pad + (i-1)*(card_w + card_gap)
    draw_stat_card(cx2, cy, card_w, card_h, card.label, card.value, colors[i], sf, fh)
  end
  cy = cy + card_h + 12*SCALE

  -- Details Row
  local lang_str = "Language: " .. (info.language or "—")
  local lic_str  = "License: " .. (info.license or "—")
  local rel_str  = "Latest: " .. (info.release or "—")
  renderer.draw_text(sf, lang_str .. "  •  " .. lic_str .. "  •  " .. rel_str, x+pad, cy, style.text)
  cy = cy + fh + 10*SCALE

  -- Top contributors
  renderer.draw_text(sf, "Top Contributors", x+pad, cy, style.accent or style.text)
  cy = cy + fh + 6*SCALE

  -- Simple bar chart of contributions
  local contribs = gh_state.contrib_items
  if #contribs == 0 then
    renderer.draw_text(sf, "(Loading contributors...)", x+pad, cy, style.dim)
    cy = cy + fh + 4*SCALE
  else
    local max_c = 1
    for _, c in ipairs(contribs) do
      if (c.contributions or 0) > max_c then max_c = c.contributions end
    end
    local bar_h = math.floor(fh * 0.7)
    local name_w = math.floor(w * 0.28)
    local count_w= math.floor(w * 0.12)
    local bar_max= w - pad*2 - name_w - count_w - 8*SCALE
    local bar_color = style.accent or _COLOR_CACHE_4

    for _, c in ipairs(contribs) do
      if cy > y + h then break end
      local login = c.login or "unknown"
      local contr = c.contributions or 0
      renderer.draw_text(sf, "@" .. login, x+pad, cy, style.text)
      local bar_w2 = math.floor(bar_max * contr / max_c)
      local bar_x  = x+pad+name_w
      renderer.draw_rect(bar_x, cy+math.floor((fh-bar_h)*0.5),
                         math.max(2*SCALE, bar_w2), bar_h,
                         {bar_color[1],bar_color[2],bar_color[3],180})
      renderer.draw_text(sf, tostring(contr),
        bar_x + bar_max + 4*SCALE, cy, style.dim)
      cy = cy + fh + 4*SCALE
    end
  end

  cy = cy + 10*SCALE
  renderer.draw_text(sf, "Recent Open Issues", x+pad, cy, style.accent or style.text)
  cy = cy + fh + 6*SCALE

  if gh_state.insights_issues and #gh_state.insights_issues > 0 then
    for _, issue in ipairs(gh_state.insights_issues) do
      if cy > y + h then break end
      local text = "#" .. (issue.number or "?") .. " " .. (issue.title or "Unknown")
      -- wrap issue text if needed (simplistic truncate for now)
      local max_w = w - pad*2
      if sf:get_width(text) > max_w then
        while #text > 5 and sf:get_width(text.."...") > max_w do text = text:sub(1, #text-1) end
        text = text .. "..."
      end
      renderer.draw_text(sf, text, x+pad, cy, style.text)
      cy = cy + fh + 4*SCALE
    end
  else
    renderer.draw_text(sf, "(No open issues or still loading)", x+pad, cy, style.dim)
    cy = cy + fh + 4*SCALE
  end

  core.pop_clip_rect()

  -- Scroll clamp
  local total_content = cy - (y - gh_state.insights_scroll) + pad
  local max_s = math.max(0, total_content - h)
  gh_state.insights_scroll = math.max(0, math.min(gh_state.insights_scroll, max_s))
  gh_state.insights_target_scroll = math.max(0, math.min(gh_state.insights_target_scroll or gh_state.insights_scroll, max_s))
end

-- ─── Hook into TermView:draw ──────────────────────────────────────────────────
-- We patch the TermView after it loads so we can inject our tabs and panels.

core.add_thread(function()
  -- Wait until toggle_terminal has loaded and 'instance' is accessible
  -- We hook via the module's TermView class
  coroutine.yield(0.5)

  -- Find TermView by inspecting loaded modules through core.root_view
  -- Strategy: hook into the draw method of whatever view is the terminal
  -- We detect it by get_name() == "Terminal"

  local function inject_into_term(term_view)
    local TermClass = getmetatable(term_view).__index
    if not TermClass or TermClass._gh_actions_injected then return end
    TermClass._gh_actions_injected = true

    -- Patch draw at the class level (affects all instances)
    local orig_class_draw = TermClass.draw

    TermClass.draw = function(self)
      -- Draw the terminal normally first (handles its own header with session tabs)
      orig_class_draw(self)

      self._gh_extra_tab_rects = {}
      if self.size.y < 2 then return end

      -- Inject extra tabs into the header strip
      local base   = style.background or _COLOR_CACHE_19
      local hdr_bg = base -- Match the newly updated terminal header!
      local bg     = contrast_bg(base)
      local hdr_h  = 26 * SCALE
      local x, y   = self.position.x, self.position.y
      local w, h   = self.size.x, self.size.y
      local sf     = get_sf()

      -- Find where session tabs end
      local tabs_end_x = x + 160 * SCALE
      if self.ports_tab_rect then
        tabs_end_x = math.max(tabs_end_x, self.ports_tab_rect.x + self.ports_tab_rect.w + 10 * SCALE)
      elseif self.terminal_tab_rect then
        tabs_end_x = math.max(tabs_end_x, self.terminal_tab_rect.x + self.terminal_tab_rect.w + 10 * SCALE)
      end
      if self.tab_rects and #self.tab_rects > 0 then
        local last = self.tab_rects[#self.tab_rects]
        tabs_end_x = math.max(tabs_end_x, last.x + last.w + 6 * SCALE)
      end

      local extra_tabs = {
        {id=PANEL_INSIGHTS, label="Insights", icon=""},
        {id=PANEL_ACTIONS,  label="Actions",  icon=""},
      }

      -- Anchor from the rightmost buttons while guarding against left tab collision
      local right_edge = x + w - 80 * SCALE
      if self.right_btns and #self.right_btns > 0 then
        right_edge = self.right_btns[#self.right_btns].x
      elseif self.btn_rect then
        right_edge = self.btn_rect.x
      end
      local cur_x = right_edge - 12 * SCALE
      local leftmost_x = cur_x

      for _, tab in ipairs(extra_tabs) do
        local is_active = (gh_state.active_panel == tab.id)
        local icon_w = style.icon_font:get_width(tab.icon)
        local lbl_w = icon_w + sf:get_width(tab.label) + 14*SCALE

        if cur_x - lbl_w - 2*SCALE < tabs_end_x + 6*SCALE then
          break
        end
        cur_x = cur_x - lbl_w - 2*SCALE
        leftmost_x = cur_x

        local is_mossy_hdr = (style.mossy and style.mossy.sidebar_text ~= nil)
        local active_fg = (style.mossy and (style.mossy.terminal_text or style.mossy.sidebar_text)) or style.text
        local muted_fg  = is_mossy_hdr and (style.mossy.sidebar_muted or style.mossy.sidebar_text) or (style.dim or style.text)
        local tab_fg    = is_active and active_fg or muted_fg

        if is_active then
          local ac = style.accent or _COLOR_CACHE_8
          renderer.draw_rect(math.floor(cur_x), y + hdr_h - 2*SCALE, math.ceil(lbl_w), math.ceil(2*SCALE), ac)
        end

        renderer.draw_text(style.icon_font, tab.icon,
          math.floor(cur_x + 5*SCALE),
          y + math.floor((hdr_h - style.icon_font:get_height())*0.5),
          tab_fg)

        renderer.draw_text(sf, tab.label,
          math.floor(cur_x + 5*SCALE + icon_w + 4*SCALE),
          y + math.floor((hdr_h - sf:get_height())*0.5),
          tab_fg)

        table.insert(self._gh_extra_tab_rects, {
          x=cur_x, y=y, w=lbl_w, h=hdr_h, id=tab.id
        })
      end

      if #self._gh_extra_tab_rects > 0 then
        local sep_x = leftmost_x - 6*SCALE
        local sep_c = (style.mossy and style.mossy.border) or style.divider or _COLOR_CACHE_3
        renderer.draw_rect(math.floor(sep_x), y + 6*SCALE,
                           math.ceil(SCALE), math.ceil(hdr_h - 12*SCALE),
                           sep_c)
      end

      -- If an extra panel is active, OVERDRAW the content area
      if gh_state.active_panel then
        local out_top = y + hdr_h + 3*SCALE
        local out_h   = h - hdr_h - 3*SCALE
        if out_h > 4 then
          if gh_state.active_panel == PANEL_ACTIONS then
            draw_actions_panel(x, out_top, w, out_h)
          elseif gh_state.active_panel == PANEL_INSIGHTS then
            draw_insights_panel(x, out_top, w, out_h)
          end
        end
      end
    end

    -- Patch on_mouse_pressed at class level
    local orig_mouse_press = TermClass.on_mouse_pressed
    TermClass.on_mouse_pressed = function(self, button, mx, my, clicks)
      -- Check extra tabs first
      if button == "left" then
        for _, tr in ipairs(self._gh_extra_tab_rects or {}) do
          if mx>=tr.x and mx<tr.x+tr.w and my>=tr.y and my<tr.y+tr.h then
            if gh_state.active_panel == tr.id then
              -- Toggle off → back to terminal
              gh_state.active_panel = nil
            else
              gh_state.active_panel = tr.id
              if tr.id == PANEL_ACTIONS and #gh_state.actions_items == 0 then
                fetch_actions()
              end
              if tr.id == PANEL_INSIGHTS and not gh_state.insights then
                fetch_insights()
              end
            end
            core.redraw = true
            return true
          end
        end
        -- If a top header tab (TERMINAL / PORT MANAGER) is clicked while extra panel is active, close panel
        -- (Never check occluded content-area sess.tab_rect pills here!)
        if gh_state.active_panel then
          local clicked_tab = false
          if self.terminal_tab_rect and mx >= self.terminal_tab_rect.x and mx < self.terminal_tab_rect.x + self.terminal_tab_rect.w and my >= self.terminal_tab_rect.y and my < self.terminal_tab_rect.y + self.terminal_tab_rect.h then
            clicked_tab = true
          end
          if self.ports_tab_rect and mx >= self.ports_tab_rect.x and mx < self.ports_tab_rect.x + self.ports_tab_rect.w and my >= self.ports_tab_rect.y and my < self.ports_tab_rect.y + self.ports_tab_rect.h then
            clicked_tab = true
          end
          if clicked_tab then
            gh_state.active_panel = nil
            core.redraw = true
            -- intentionally do not return true so that the terminal's native handler can process the tab switch!
          end
        end
      end
      -- If extra panel is active, swallow scroll/interaction in content area
      if gh_state.active_panel then
        local hdr_h  = 26 * SCALE
        local out_top= self.position.y + hdr_h + 3*SCALE
        
        if my >= out_top then
          if button ~= "left" then return true end
          if gh_state.active_panel == PANEL_ACTIONS then
            if gh_state.run_details_id then
               local sf = get_sf()
               local det_hdr_h = math.floor(sf:get_height()) + 20 * SCALE
               if my >= out_top and my < out_top + det_hdr_h then
                 gh_state.run_details_id = nil
                 core.redraw = true
               end
               return true
            end
            if gh_state.actions_loading or gh_state.actions_error then
              return true
            end

            local sf = get_sf()
            local fh = math.floor(sf:get_height())
            local row_h = get_actions_row_h(fh)
            local run_idx = math.floor((my + gh_state.actions_scroll - out_top) / row_h) + 1
            if run_idx >= 1 and run_idx <= #gh_state.actions_items then
            local run = gh_state.actions_items[run_idx]
            if run and run.databaseId then
              gh_state.run_details_id = run.databaseId
              gh_state.run_details_loading = true
              gh_state.run_details_text = {}
              gh_state.run_details_scroll = 0
              core.redraw = true
              
              local p_dir = core.project_dir or ""
              local run_fetch_start = system.get_time()
              if core.notifications and core.notifications.begin_bg_task then
                core.notifications.begin_bg_task()
              end
              core.add_thread(function()
                local md = "# Workflow Run " .. tostring(run.databaseId) .. "\n\n"
                
                -- Helper to run gh commands synchronously in this thread
                local function exec_gh(args)
                  if core.active_codespace then
                     local quoted_args = {}
                     for _, v in ipairs(args) do
                       table.insert(quoted_args, "'" .. tostring(v):gsub("'", "'\\''") .. "'")
                     end
                     local safe = table.concat(quoted_args, " ")
                     args = {"gh", "cs", "ssh", "-c", core.active_codespace.name, "--", "sh", "-c", safe}
                  end
                  local p = process.start(args, { stdout = process.REDIRECT_PIPE, stderr = process.REDIRECT_PIPE, cwd = p_dir ~= "" and p_dir or nil })
                  if not p then return "" end
                  local out_tbl = {}
                  while p:returncode() == nil do
                    local c = p:read_stdout(8192) or ""
                    if c ~= "" then table.insert(out_tbl, c) end
                    coroutine.yield(0.05)
                  end
                  while true do 
                    local c = p:read_stdout(8192) or ""
                    if c == "" then break end
                    table.insert(out_tbl, c)
                  end
                  local out = table.concat(out_tbl)
                  return out:gsub("\x1b%[[%d;]*[a-zA-Z]", "")
                end
                
                -- Fetch jobs for flowchart & resource utilization
                local jq_expr = '.jobs[]? | "JOB|" + .name + "|" + (.conclusion // "") + "|" + (.startedAt // "") + "|" + (.completedAt // ""), (.steps[]? | "STEP|" + .name + "|" + (.conclusion // "") + "|" + (.startedAt // "") + "|" + (.completedAt // ""))'
                local jobs_out = exec_gh({"gh", "run", "view", tostring(run.databaseId), "--json", "jobs", "--jq", jq_expr})
                
                local function parse_iso(s)
                  if not s or s == "" or s == "null" then return 0 end
                  local y, m, d, h, min, sec = s:match("^(%d+)%-(%d+)%-(%d+)T(%d+):(%d+):(%d+)Z$")
                  if not y then return 0 end
                  return os.time({year=y, month=m, day=d, hour=h, min=min, sec=sec})
                end
                
                local function format_dur(d)
                  if d <= 0 then return "" end
                  if d < 60 then return d .. "s" end
                  return string.format("%dm %ds", math.floor(d/60), d%60)
                end
                
                if jobs_out and jobs_out ~= "" then
                  md = md .. "## Phases and Resource Utilization\n\n"
                  for line in jobs_out:gmatch("[^\r\n]+") do
                    local t, name, concl, started, completed = line:match("^(%w+)|([^|]*)|([^|]*)|([^|]*)|(.*)$")
                    if t then
                      local icon = concl == "success" and "[+]" or concl == "failure" and "[x]" or "[o]"
                      local dstr = format_dur(parse_iso(completed) - parse_iso(started))
                      if dstr ~= "" then dstr = " *(" .. dstr .. ")*" end
                      if t == "JOB" then
                        md = md .. "- " .. icon .. " **" .. name .. "**" .. dstr .. "\n"
                      elseif t == "STEP" then
                        md = md .. "  - " .. icon .. " " .. name .. dstr .. "\n"
                      end
                    end
                  end
                  md = md .. "\n"
                end
                
                -- Fetch failed logs
                local fail_out = exec_gh({"gh", "run", "view", tostring(run.databaseId), "--log-failed"})
                if fail_out and fail_out ~= "" and fail_out:match("%S") then
                  md = md .. "## Detailed Logs (Failed Steps)\n" .. fail_out .. "\n\n"
                end
                
                -- Fetch full logs as fallback
                local full_log = exec_gh({"gh", "run", "view", tostring(run.databaseId), "--log"})
                if full_log and full_log ~= "" then
                  md = md .. "## Full Logs\n" .. full_log .. "\n"
                end
                
                local lines = {}
                for line in string.gmatch(md .. "\n", "([^\n]*)\n") do
                   table.insert(lines, (line:gsub("\r", "")))
                end
                gh_state.run_details_text = lines
                gh_state.run_details_loading = false
                if core.notifications and core.notifications.end_bg_task then
                  core.notifications.end_bg_task()
                end
                if core.notify_task_complete then
                  core.notify_task_complete({
                    title = "Workflow Logs Loaded",
                    message = "Workflow run #" .. tostring(run.databaseId) .. " details are ready.",
                    kind = "success",
                    source = "GitHub Actions",
                    category = "background",
                    elapsed = system.get_time() - run_fetch_start,
                  })
                end
                core.redraw = true
              end)
            end
          end
          end
          return true
        end
      end
      return orig_mouse_press and orig_mouse_press(self, button, mx, my, clicks)
    end

    -- Patch on_mouse_moved to block occluded terminal cursor/URL bleed and update actions_hover
    local orig_mouse_moved = TermClass.on_mouse_moved
    TermClass.on_mouse_moved = function(self, mx, my, dx, dy)
      if gh_state.active_panel then
        local hdr_h = 26 * SCALE
        local out_top = self.position.y + hdr_h + 3 * SCALE
        for _, tr in ipairs(self._gh_extra_tab_rects or {}) do
          if mx >= tr.x and mx < tr.x + tr.w and my >= tr.y and my < tr.y + tr.h then
            self.cursor = "hand"
            core.request_cursor("hand")
            return true
          end
        end
        if my >= out_top then
          local prev_hov = gh_state.actions_hover
          gh_state.actions_hover = nil
          local hand = false
          if gh_state.active_panel == PANEL_ACTIONS and not gh_state.actions_loading and not gh_state.actions_error then
            if gh_state.run_details_id then
              local sf = get_sf()
              local det_hdr_h = math.floor(sf:get_height()) + 20 * SCALE
              if my >= out_top and my < out_top + det_hdr_h then hand = true end
            else
              local sf = get_sf()
              local fh = math.floor(sf:get_height())
              local row_h = get_actions_row_h(fh)
              local run_idx = math.floor((my + gh_state.actions_scroll - out_top) / row_h) + 1
              if run_idx >= 1 and run_idx <= #gh_state.actions_items then
                gh_state.actions_hover = run_idx
                hand = true
              end
            end
          end
          if gh_state.actions_hover ~= prev_hov then core.redraw = true end
          self.cursor = hand and "hand" or "arrow"
          core.request_cursor(self.cursor)
          return true
        end
      elseif gh_state.actions_hover then
        gh_state.actions_hover = nil
      end
      return orig_mouse_moved and orig_mouse_moved(self, mx, my, dx, dy)
    end

    local orig_mouse_left = TermClass.on_mouse_left
    TermClass.on_mouse_left = function(self)
      if gh_state.actions_hover then
        gh_state.actions_hover = nil
        core.redraw = true
      end
      if orig_mouse_left then return orig_mouse_left(self) end
    end

    -- Patch on_mouse_wheel & update for smooth scroll
    local orig_wheel = TermClass.on_mouse_wheel
    TermClass.on_mouse_wheel = function(self, dy, ...)
      if gh_state.active_panel == PANEL_ACTIONS then
        if gh_state.run_details_id then
          local base_s = gh_state.run_details_target_scroll or gh_state.run_details_scroll or 0
          gh_state.run_details_target_scroll = math.max(0, base_s - dy * 45 * SCALE)
        else
          local base_s = gh_state.actions_target_scroll or gh_state.actions_scroll or 0
          gh_state.actions_target_scroll = math.max(0, base_s - dy * 45 * SCALE)
        end
        core.redraw = true
        return true
      elseif gh_state.active_panel == PANEL_INSIGHTS then
        local base_s = gh_state.insights_target_scroll or gh_state.insights_scroll or 0
        gh_state.insights_target_scroll = math.max(0, base_s - dy * 45 * SCALE)
        core.redraw = true
        return true
      end
      return orig_wheel and orig_wheel(self, dy, ...)
    end

    local orig_gh_update = TermClass.update
    TermClass.update = function(self, ...)
      if orig_gh_update then orig_gh_update(self, ...) end
      if not gh_state.active_panel then return end
      local dt = core.frame_delta or (1 / (config.fps or 60))
      if gh_state.active_panel == PANEL_ACTIONS then
        if gh_state.run_details_id then
          local t = gh_state.run_details_target_scroll or 0
          local c = gh_state.run_details_scroll or 0
          if math.abs(t - c) > 0.3 then
            gh_state.run_details_scroll = ui_smooth.lerp(c, t, dt, 18)
            core.redraw = true
          else
            gh_state.run_details_scroll = t
          end
        else
          local t = gh_state.actions_target_scroll or 0
          local c = gh_state.actions_scroll or 0
          if math.abs(t - c) > 0.3 then
            gh_state.actions_scroll = ui_smooth.lerp(c, t, dt, 18)
            core.redraw = true
          else
            gh_state.actions_scroll = t
          end
        end
      elseif gh_state.active_panel == PANEL_INSIGHTS then
        local t = gh_state.insights_target_scroll or 0
        local c = gh_state.insights_scroll or 0
        if math.abs(t - c) > 0.3 then
          gh_state.insights_scroll = ui_smooth.lerp(c, t, dt, 18)
          core.redraw = true
        else
          gh_state.insights_scroll = t
        end
      end
    end
  end

  -- Poll until terminal instance appears in view tree.
  local function find_term(node)
    if not node then return nil end
    if node.views then
      for _, v in ipairs(node.views) do
        if v.get_name and v:get_name() == "Terminal" then return v end
      end
    end
    if node.a then
      local v = find_term(node.a)
      if v then return v end
    end
    if node.b then
      local v = find_term(node.b)
      if v then return v end
    end
    return nil
  end

  while true do
    if core.root_view and core.root_view.root_node then
      local term = find_term(core.root_view.root_node)
      if term then
        inject_into_term(term)
        break
      end
    end
    coroutine.yield(1.5)
  end
end)

-- ─── Commands ─────────────────────────────────────────────────────────────────

command.add(nil, {
  ["github-actions:show"] = function()
    -- Make sure terminal is open
    command.perform "terminal:toggle"
    core.add_thread(function()
      coroutine.yield(0.3)
      gh_state.active_panel = PANEL_ACTIONS
      if #gh_state.actions_items == 0 then fetch_actions() end
      core.redraw = true
    end)
  end,

  ["github-actions:refresh"] = function()
    fetch_actions()
  end,

  ["github-insights:show"] = function()
    command.perform "terminal:toggle"
    core.add_thread(function()
      coroutine.yield(0.3)
      gh_state.active_panel = PANEL_INSIGHTS
      if not gh_state.insights then fetch_insights() end
      core.redraw = true
    end)
  end,

  ["github-insights:refresh"] = function()
    fetch_insights()
  end,
})

return {
  name        = "GitHub Actions & Insights",
  description = "Adds Actions and Insights panels to the terminal bottom sheet",
  version     = "1.0.0",
}
