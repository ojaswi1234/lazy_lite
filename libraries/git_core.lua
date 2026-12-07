-- Shared Git & GitHub Engine + Recursive JSON Decoder + Merge Conflict Solver
-- Used by plugins/merge_conflict.lua, plugins/git_timeline.lua,
-- plugins/mossy_statusbar.lua, plugins/git_tree_integration.lua, and plugins/git_diff_view.lua.

local core    = require "core"
local system  = require "system"
local process = require "process"

local M = {}

--------------------------------------------------------------------------------
-- 1. Pure-Lua Recursive-Descent JSON Decoder
--------------------------------------------------------------------------------

local function decode_unicode_escape(cp)
  if cp < 0x80 then
    return string.char(cp)
  elseif cp < 0x800 then
    return string.char(
      0xC0 + math.floor(cp / 64),
      0x80 + (cp % 64)
    )
  elseif cp < 0x10000 then
    return string.char(
      0xE0 + math.floor(cp / 4096),
      0x80 + (math.floor(cp / 64) % 64),
      0x80 + (cp % 64)
    )
  else
    return string.char(
      0xF0 + math.floor(cp / 262144),
      0x80 + (math.floor(cp / 4096) % 64),
      0x80 + (math.floor(cp / 64) % 64),
      0x80 + (cp % 64)
    )
  end
end

function M.decode_json(str)
  if type(str) ~= "string" then return nil, "expected string" end
  local len = #str
  local pos = 1

  -- Skip UTF-8 BOM if present
  if str:sub(1, 3) == "\239\187\191" then pos = 4 end

  local function skip_ws()
    while pos <= len do
      local b = str:byte(pos)
      if b == 32 or b == 9 or b == 10 or b == 13 then
        pos = pos + 1
      else
        break
      end
    end
  end

  local parse_val

  local function parse_str()
    pos = pos + 1 -- skip opening '"'
    local buf = {}
    local chunk_start = pos
    while pos <= len do
      local b = str:byte(pos)
      if b == 34 then -- '"'
        if pos > chunk_start then buf[#buf + 1] = str:sub(chunk_start, pos - 1) end
        pos = pos + 1
        return table.concat(buf)
      elseif b == 92 then -- '\'
        if pos > chunk_start then buf[#buf + 1] = str:sub(chunk_start, pos - 1) end
        pos = pos + 1
        local esc = str:sub(pos, pos)
        if esc == '"' or esc == "\\" or esc == "/" then
          buf[#buf + 1] = esc
        elseif esc == "b" then buf[#buf + 1] = "\b"
        elseif esc == "f" then buf[#buf + 1] = "\f"
        elseif esc == "n" then buf[#buf + 1] = "\n"
        elseif esc == "r" then buf[#buf + 1] = "\r"
        elseif esc == "t" then buf[#buf + 1] = "\t"
        elseif esc == "u" then
          local hex = str:sub(pos + 1, pos + 4)
          local cp = tonumber(hex, 16)
          if cp then
            pos = pos + 4
            if cp >= 0xD800 and cp <= 0xDBFF and str:sub(pos + 1, pos + 2) == "\\u" then
              local hex2 = str:sub(pos + 3, pos + 6)
              local low = tonumber(hex2, 16)
              if low and low >= 0xDC00 and low <= 0xDFFF then
                cp = 0x10000 + (cp - 0xD800) * 0x400 + (low - 0xDC00)
                pos = pos + 6
              end
            end
            buf[#buf + 1] = decode_unicode_escape(cp)
          else
            buf[#buf + 1] = "u"
          end
        else
          buf[#buf + 1] = esc
        end
        pos = pos + 1
        chunk_start = pos
      else
        pos = pos + 1
      end
    end
    return nil, "unterminated string"
  end

  local function parse_num()
    local s, e = str:find("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
    if not s then return nil, "invalid number" end
    pos = e + 1
    return tonumber(str:sub(s, e))
  end

  local function parse_arr()
    pos = pos + 1
    local arr = {}
    skip_ws()
    if str:byte(pos) == 93 then pos = pos + 1; return arr end -- ']'
    while pos <= len do
      skip_ws()
      local val, err = parse_val()
      if err then return nil, err end
      arr[#arr + 1] = val
      skip_ws()
      local b = str:byte(pos)
      if b == 44 then -- ','
        pos = pos + 1
      elseif b == 93 then -- ']'
        pos = pos + 1
        return arr
      else
        return nil, "expected ',' or ']'"
      end
    end
    return nil, "unterminated array"
  end

  local function parse_obj()
    pos = pos + 1
    local obj = {}
    skip_ws()
    if str:byte(pos) == 125 then pos = pos + 1; return obj end -- '}'
    while pos <= len do
      skip_ws()
      if str:byte(pos) ~= 34 then return nil, "expected object key string" end
      local key, kerr = parse_str()
      if kerr then return nil, kerr end
      skip_ws()
      if str:byte(pos) ~= 58 then return nil, "expected ':'" end -- ':'
      pos = pos + 1
      skip_ws()
      local val, verr = parse_val()
      if verr then return nil, verr end
      if val ~= nil then obj[key] = val end
      skip_ws()
      local b = str:byte(pos)
      if b == 44 then -- ','
        pos = pos + 1
      elseif b == 125 then -- '}'
        pos = pos + 1
        return obj
      else
        return nil, "expected ',' or '}'"
      end
    end
    return nil, "unterminated object"
  end

  parse_val = function()
    skip_ws()
    if pos > len then return nil, "unexpected EOF" end
    local b = str:byte(pos)
    if b == 34 then
      return parse_str()
    elseif b == 123 then
      return parse_obj()
    elseif b == 91 then
      return parse_arr()
    elseif b == 116 and str:sub(pos, pos + 3) == "true" then
      pos = pos + 4
      return true
    elseif b == 102 and str:sub(pos, pos + 4) == "false" then
      pos = pos + 5
      return false
    elseif b == 110 and str:sub(pos, pos + 3) == "null" then
      pos = pos + 4
      return nil
    elseif b == 45 or (b >= 48 and b <= 57) then
      return parse_num()
    end
    return nil, "unexpected token at pos " .. tostring(pos)
  end

  skip_ws()
  if pos > len then return nil, "empty json" end
  return parse_val()
end

--------------------------------------------------------------------------------
-- 2. Merge Conflict Parser & Atomic Resolution Engine
--------------------------------------------------------------------------------

local function strip_eol(line)
  return (line or ""):gsub("[\r\n]+$", "")
end

-- Deterministic finite-state scanner for Git conflict blocks:
-- Supports standard 2-way (<<<<<<< .. ======= .. >>>>>>>),
-- diff3 / zdiff3 3-way (with ||||||| common ancestor), and custom marker widths (>= 4).
function M.parse_conflicts(lines)
  local conflicts = {}
  if type(lines) ~= "table" or #lines == 0 then return conflicts end

  local cur = nil
  for idx, raw in ipairs(lines) do
    local s = strip_eol(raw)
    local b1 = s:byte(1)

    if b1 == 60 then -- '<'
      local marks, label = s:match("^(<<<<+)%s*(.-)%s*$")
      if marks then
        -- If a previous block never hit =======/>>>>>>>, restart cleanly at inner opener
        cur = {
          head_line  = idx,
          base_line  = nil,
          sep_line   = nil,
          end_line   = nil,
          head_label = (label ~= "" and label or "Current"),
          base_label = nil,
          end_label  = "Incoming",
          marker_len = #marks,
        }
      end
    elseif cur and b1 == 124 and not cur.sep_line and not cur.base_line then -- '|'
      local marks, label = s:match("^(||||+)%s*(.-)%s*$")
      if marks and #marks >= 4 then
        cur.base_line = idx
        cur.base_label = (label ~= "" and label or "Base")
      end
    elseif cur and b1 == 61 and not cur.sep_line then -- '='
      local marks = s:match("^(=+)%s*$")
      if marks and #marks >= 4 then
        cur.sep_line = idx
      end
    elseif cur and b1 == 62 and cur.sep_line then -- '>'
      local marks, label = s:match("^(>>>>+)%s*(.-)%s*$")
      if marks and #marks >= 4 then
        cur.end_line = idx
        cur.end_label = (label ~= "" and label or "Incoming")
        cur.index = #conflicts + 1
        conflicts[#conflicts + 1] = cur
        cur = nil
      end
    end
  end

  return conflicts
end

local function collect_chunk_lines(lines, from_line, to_line)
  local res = {}
  for i = from_line, to_line do
    res[#res + 1] = strip_eol(lines[i])
  end
  return res
end

function M.get_conflict_slices(lines, c)
  local cur_end = (c.base_line or c.sep_line) - 1
  local cur_lines = collect_chunk_lines(lines, c.head_line + 1, cur_end)
  local inc_lines = collect_chunk_lines(lines, c.sep_line + 1, c.end_line - 1)
  local base_lines = {}
  if c.base_line then
    base_lines = collect_chunk_lines(lines, c.base_line + 1, c.sep_line - 1)
  end
  return cur_lines, inc_lines, base_lines
end

-- Applies a single conflict resolution directly on `doc` using a shared timestamp so
-- `raw_remove` + `raw_insert` collapse into ONE single-step Ctrl+Z undo entry.
local function apply_single_resolution(doc, c, mode, undo_time)
  if not doc or not doc.lines or not c then return false end
  if c.end_line > #doc.lines then return false end

  local cur_lines, inc_lines = M.get_conflict_slices(doc.lines, c)
  local kept = {}
  if mode == "current" then
    kept = cur_lines
  elseif mode == "incoming" then
    kept = inc_lines
  elseif mode == "both" then
    for _, l in ipairs(cur_lines) do kept[#kept + 1] = l end
    for _, l in ipairs(inc_lines) do kept[#kept + 1] = l end
  elseif mode == "both_reverse" then
    for _, l in ipairs(inc_lines) do kept[#kept + 1] = l end
    for _, l in ipairs(cur_lines) do kept[#kept + 1] = l end
  else
    return false
  end

  local t = undo_time or system.get_time()
  doc.redo_stack = { idx = 1 }
  if doc.get_change_id and doc.clean_change_id and doc:get_change_id() < doc.clean_change_id then
    doc.clean_change_id = -1
  end

  if #kept == 0 then
    -- Empty kept block: delete the marker lines cleanly without leaving blank lines
    if c.end_line < #doc.lines then
      doc:raw_remove(c.head_line, 1, c.end_line + 1, 1, doc.undo_stack, t)
    elseif c.head_line > 1 then
      local prev_end_col = #doc.lines[c.head_line - 1]
      local last_end_col = #doc.lines[c.end_line]
      doc:raw_remove(c.head_line - 1, prev_end_col, c.end_line, last_end_col, doc.undo_stack, t)
    else
      doc:raw_remove(1, 1, c.end_line, #doc.lines[c.end_line], doc.undo_stack, t)
    end
    doc:on_text_change("remove")
  else
    local end_col = #doc.lines[c.end_line]
    local replacement = table.concat(kept, "\n")
    doc:raw_remove(c.head_line, 1, c.end_line, end_col, doc.undo_stack, t)
    doc:raw_insert(c.head_line, 1, replacement, doc.undo_stack, t)
    doc:on_text_change("insert")
  end

  if doc.set_selection then
    local target_line = math.min(c.head_line, #doc.lines)
    doc:set_selection(target_line, 1, target_line, 1)
  end
  return true
end

function M.resolve_conflict(doc, conflict, mode)
  return apply_single_resolution(doc, conflict, mode, system.get_time())
end

-- Resolves every conflict bottom-to-top under one undo timestamp so one Ctrl+Z reverts all.
function M.resolve_all_conflicts(doc, conflicts, mode)
  if not doc or not conflicts or #conflicts == 0 then return 0 end
  local ordered = {}
  for i, c in ipairs(conflicts) do ordered[i] = c end
  table.sort(ordered, function(a, b) return a.head_line > b.head_line end)

  local t = system.get_time()
  local count = 0
  for _, c in ipairs(ordered) do
    if apply_single_resolution(doc, c, mode, t) then
      count = count + 1
    end
  end
  return count
end

-- Produces unified diff text comparing Current vs Incoming for `[Compare]` view.
function M.build_compare_diff(doc, c)
  if not doc or not c then return "" end
  local cur_lines, inc_lines = M.get_conflict_slices(doc.lines, c)
  local header = string.format(
    "@@ -%d,%d +%d,%d @@ %s vs %s",
    c.head_line + 1, #cur_lines, c.sep_line + 1, #inc_lines,
    c.head_label or "Current", c.end_label or "Incoming"
  )
  local out = { header }
  for _, l in ipairs(cur_lines) do out[#out + 1] = "-" .. l end
  for _, l in ipairs(inc_lines) do out[#out + 1] = "+" .. l end
  return table.concat(out, "\n")
end

--------------------------------------------------------------------------------
-- 3. Async Git / GitHub Runner & Repository State Inspector
--------------------------------------------------------------------------------

local function shell_quote_single(s)
  return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function build_cmd(cmd, cwd)
  if core.active_codespace then
    local parts = {}
    for _, arg in ipairs(cmd) do
      parts[#parts + 1] = shell_quote_single(arg)
    end
    local remote_dir = core.active_codespace.remote_dir or "."
    local inner = "cd " .. shell_quote_single(remote_dir) .. " && " .. table.concat(parts, " ")
    return {"gh", "cs", "ssh", "-c", core.active_codespace.name, "--", "sh", "-c", shell_quote_single(inner)}, nil
  end
  return cmd, (cwd and cwd ~= "" and cwd or nil)
end

function M.run_process(cmd, cwd, callback)
  core.add_thread(function()
    local final_cmd, work_dir = build_cmd(cmd, cwd)
    local p = process.start(final_cmd, {
      stdout = process.REDIRECT_PIPE,
      stderr = process.REDIRECT_PIPE,
      cwd    = work_dir,
    })
    if not p then
      if callback then callback(nil, "Failed to start: " .. tostring(cmd[1]), -1) end
      return
    end
    local out_t, err_t = {}, {}
    while p:returncode() == nil do
      local so = p:read_stdout(8192) or ""
      local se = p:read_stderr(8192) or ""
      if so ~= "" then out_t[#out_t + 1] = so end
      if se ~= "" then err_t[#err_t + 1] = se end
      coroutine.yield(0.03)
    end
    while true do
      local c = p:read_stdout(8192) or ""
      if c == "" then break end
      out_t[#out_t + 1] = c
    end
    while true do
      local c = p:read_stderr(8192) or ""
      if c == "" then break end
      err_t[#err_t + 1] = c
    end
    local code = p:returncode()
    local out = table.concat(out_t)
    local err = table.concat(err_t)
    if callback then
      if code ~= 0 then
        local clean_err = (err:match("%S") and err or out):gsub("[\r\n]+", " "):match("^%s*(.-)%s*$")
        callback(out, clean_err ~= "" and clean_err or ("exit code " .. tostring(code)), code)
      else
        callback(out, nil, 0)
      end
    end
  end)
end

function M.run_git(args, cwd, callback)
  local cmd = { "git", "--no-pager" }
  for _, a in ipairs(args) do cmd[#cmd + 1] = a end
  M.run_process(cmd, cwd, callback)
end

function M.run_gh(args, cwd, callback)
  local cmd = { "gh" }
  for _, a in ipairs(args) do cmd[#cmd + 1] = a end
  M.run_process(cmd, cwd, callback)
end

-- Parses git status `--porcelain=v1 -b` output into branch/ahead/behind + file buckets.
local UNMERGED_CODES = {
  UU = true, AA = true, DD = true, AU = true, UA = true, DU = true, UD = true,
}

function M.parse_porcelain_v1_b(raw)
  local info = {
    branch = nil,
    upstream = nil,
    ahead = 0,
    behind = 0,
    no_commits = false,
    detached = false,
    conflicts = {},
    staged = {},
    unstaged = {},
    untracked = {},
  }
  if not raw or raw == "" then return info end

  for line in raw:gmatch("[^\r\n]+") do
    if line:sub(1, 3) == "## " then
      local rest = line:sub(4)
      if rest:find("^HEAD %(no branch%)") then
        info.branch = "HEAD (detached)"
        info.detached = true
      elseif rest:find("^No commits yet on ") then
        info.no_commits = true
        info.branch = rest:match("^No commits yet on ([^%.]+)") or "main"
      else
        local br, track = rest:match("^([^%.]+)(.*)$")
        info.branch = (br or rest):gsub("%s*%[.*$", "")
        local up_part = track:match("^%.%.%.(%S+)")
        if up_part then
          info.upstream = up_part:gsub("%s*%[.*$", "")
        end
        local bracket = rest:match("%[(.-)%]%s*$")
        if bracket then
          info.ahead  = tonumber(bracket:match("ahead (%d+)"))  or 0
          info.behind = tonumber(bracket:match("behind (%d+)")) or 0
        end
      end
    elseif #line >= 4 then
      local x = line:sub(1, 1)
      local y = line:sub(2, 2)
      local xy = x .. y
      local path = line:sub(4):gsub('^"(.*)"$', "%1")
      -- Handle rename notation `old -> new`
      local rename_to = path:match("^.- %-> (.+)$")
      local display_path = rename_to or path
      local entry = { code = xy, x = x, y = y, path = display_path, raw_path = path }

      if UNMERGED_CODES[xy] then
        info.conflicts[#info.conflicts + 1] = entry
      elseif xy == "??" then
        info.untracked[#info.untracked + 1] = entry
      else
        if x ~= " " and x ~= "?" then
          info.staged[#info.staged + 1] = entry
        end
        if y ~= " " and y ~= "?" then
          info.unstaged[#info.unstaged + 1] = entry
        end
      end
    end
  end

  return info
end

local function parse_remotes(raw)
  local remotes = {}
  local seen = {}
  for line in (raw or ""):gmatch("[^\r\n]+") do
    local name, url, kind = line:match("^(%S+)%s+(%S+)%s*%((%a+)%)")
    if name and not seen[name] then
      seen[name] = true
      remotes[name] = { name = name, url = url, kind = kind }
    end
  end
  return remotes
end

local function detect_git_op_state(cwd)
  if not cwd or cwd == "" then return nil end
  local git_dir = cwd .. PATHSEP .. ".git"
  local gi = system.get_file_info(git_dir)
  if not gi then return nil end
  if gi.type ~= "dir" then
    local fp = io.open(git_dir, "r")
    if fp then
      local txt = fp:read("*a") or ""
      fp:close()
      local rel = txt:match("gitdir:%s*(.-)%s*$")
      if rel and rel ~= "" then
        git_dir = rel:match("^%a:[/\\]") and rel or (cwd .. PATHSEP .. rel)
      end
    end
  end
  if system.get_file_info(git_dir .. PATHSEP .. "MERGE_HEAD") then return "merge" end
  if system.get_file_info(git_dir .. PATHSEP .. "rebase-merge")
     or system.get_file_info(git_dir .. PATHSEP .. "rebase-apply") then return "rebase" end
  if system.get_file_info(git_dir .. PATHSEP .. "CHERRY_PICK_HEAD") then return "cherry-pick" end
  return nil
end

function M.get_repo_summary(cwd, callback)
  M.run_git({"rev-parse", "--show-toplevel"}, cwd, function(top_out, top_err)
    local repo_root = (not top_err and top_out) and top_out:match("^%s*(.-)%s*$") or nil
    if repo_root == "" then repo_root = nil end
    if repo_root then
      repo_root = repo_root:gsub("[/\\]+$", ""):gsub("/", PATHSEP)
    end
    local git_cwd = repo_root or cwd

    M.run_git({"status", "--porcelain=v1", "-b"}, git_cwd, function(stat_out, stat_err)
      if stat_err then
        if callback then callback(nil, stat_err) end
        return
      end
      local summary = M.parse_porcelain_v1_b(stat_out)
      summary.repo_root = repo_root or cwd
      summary.op_state = detect_git_op_state(git_cwd)

      M.run_git({"remote", "-v"}, git_cwd, function(rem_out)
        summary.remotes = parse_remotes(rem_out)
        if summary.remotes.upstream and summary.branch and not summary.detached then
          local up_ref = "upstream/" .. summary.branch
          M.run_git({"rev-list", "--left-right", "--count", up_ref .. "...HEAD"}, git_cwd, function(rev_out, rev_err)
            if not rev_err and rev_out then
              local behind, ahead = rev_out:match("(%d+)%s+(%d+)")
              if behind and ahead then
                summary.fork_upstream_ref = up_ref
                summary.fork_behind = tonumber(behind) or 0
                summary.fork_ahead  = tonumber(ahead) or 0
              end
            else
              M.run_git({"rev-list", "--left-right", "--count", "upstream/HEAD...HEAD"}, git_cwd, function(r2, e2)
                if not e2 and r2 then
                  local b2, a2 = r2:match("(%d+)%s+(%d+)")
                  if b2 and a2 then
                    summary.fork_upstream_ref = "upstream/HEAD"
                    summary.fork_behind = tonumber(b2) or 0
                    summary.fork_ahead  = tonumber(a2) or 0
                  end
                end
                if callback then callback(summary, nil) end
              end)
              return
            end
            if callback then callback(summary, nil) end
          end)
        else
          if callback then callback(summary, nil) end
        end
      end)
    end)
  end)
end

-- Queries exact porcelain status code (e.g. "UU", " M", "M ") for a single file path
-- inside its own parent directory so nested repos / multi-folder workspaces always resolve cleanly.
function M.get_file_git_status(abs_path, callback)
  if not abs_path or abs_path == "" then
    if callback then callback(nil) end
    return
  end
  local dir = abs_path:match("^(.*)[/\\][^/\\]+$")
  local name = abs_path:match("[^/\\]+$")
  if not dir or not name then
    if callback then callback(nil) end
    return
  end
  M.run_git({"status", "--porcelain=v1", "--", name}, dir, function(out, err)
    if err or not out or not out:match("%S") then
      if callback then callback(nil) end
      return
    end
    local line = out:match("([^\r\n]+)")
    if line and #line >= 2 then
      if callback then callback(line:sub(1, 2)) end
    elseif callback then
      callback(nil)
    end
  end)
end

-- Checks whether a working tree file still contains raw conflict markers.
function M.file_has_conflict_markers(cwd, rel_path)
  if not cwd or not rel_path then return false end
  local full = cwd .. PATHSEP .. rel_path:gsub("[/\\]+", PATHSEP)
  local fp = io.open(full, "rb")
  if not fp then return false end
  local txt = fp:read("*a") or ""
  fp:close()
  local lines = {}
  for line in (txt .. "\n"):gmatch("([^\n]*)\n") do
    lines[#lines + 1] = line
  end
  return #M.parse_conflicts(lines) > 0
end

function M.stage_file(cwd, rel_path, cb)
  M.run_git({"add", "--", rel_path}, cwd, cb)
end

function M.unstage_file(cwd, rel_path, cb)
  M.run_git({"restore", "--staged", "--", rel_path}, cwd, function(out, err)
    if err then
      -- Fallback for initial commits with no HEAD yet
      M.run_git({"rm", "--cached", "--", rel_path}, cwd, cb)
    elseif cb then
      cb(out, nil)
    end
  end)
end

function M.resolve_ours(cwd, rel_path, cb)
  M.run_git({"checkout", "--ours", "--", rel_path}, cwd, function(_, err)
    if err then if cb then cb(nil, err) end; return end
    M.stage_file(cwd, rel_path, cb)
  end)
end

function M.resolve_theirs(cwd, rel_path, cb)
  M.run_git({"checkout", "--theirs", "--", rel_path}, cwd, function(_, err)
    if err then if cb then cb(nil, err) end; return end
    M.stage_file(cwd, rel_path, cb)
  end)
end

function M.fetch_all(cwd, cb)
  M.run_git({"fetch", "--all", "--prune"}, cwd, cb)
end

function M.pull_branch(cwd, use_rebase, cb)
  local args = use_rebase and {"pull", "--rebase"} or {"pull"}
  M.run_git(args, cwd, cb)
end

function M.push_branch(cwd, opts, cb)
  opts = opts or {}
  local args = { "push" }
  if opts.set_upstream and opts.branch then
    args = { "push", "-u", opts.remote or "origin", opts.branch }
  elseif opts.force_with_lease then
    args = { "push", "--force-with-lease" }
  end
  M.run_git(args, cwd, cb)
end

function M.sync_branch(cwd, cb)
  M.pull_branch(cwd, false, function(_, pull_err)
    if pull_err then if cb then cb(nil, pull_err) end; return end
    M.push_branch(cwd, {}, cb)
  end)
end

function M.sync_upstream_fork(cwd, branch, target_ref, use_rebase, push_origin, cb)
  local upstream_ref = target_ref or ("upstream/" .. (branch or "main"))
  M.run_git({"fetch", "upstream", "--prune"}, cwd, function(_, ferr)
    if ferr then if cb then cb(nil, ferr) end; return end
    local op = use_rebase and {"rebase", upstream_ref} or {"merge", upstream_ref}
    M.run_git(op, cwd, function(mout, merr)
      if merr then if cb then cb(nil, merr) end; return end
      if push_origin then
        M.push_branch(cwd, {}, cb)
      elseif cb then
        cb(mout, nil)
      end
    end)
  end)
end

function M.commit_staged(cwd, message, opts_or_cb, cb)
  local opts = type(opts_or_cb) == "table" and opts_or_cb or {}
  local done = (type(opts_or_cb) == "function") and opts_or_cb or cb
  if not message or not message:match("%S") then
    if done then done(nil, "Commit message cannot be empty") end
    return
  end
  local args = { "commit" }
  if opts.signoff then args[#args + 1] = "-s" end
  args[#args + 1] = "-m"
  args[#args + 1] = message
  M.run_git(args, cwd, done)
end

function M.abort_in_progress(cwd, op_state, cb)
  if op_state == "rebase" then
    M.run_git({"rebase", "--abort"}, cwd, cb)
  elseif op_state == "cherry-pick" then
    M.run_git({"cherry-pick", "--abort"}, cwd, cb)
  else
    M.run_git({"merge", "--abort"}, cwd, cb)
  end
end

function M.continue_in_progress(cwd, op_state, cb)
  if op_state == "rebase" then
    M.run_git({"-c", "core.editor=true", "rebase", "--continue"}, cwd, cb)
  elseif op_state == "cherry-pick" then
    M.run_git({"-c", "core.editor=true", "cherry-pick", "--continue"}, cwd, cb)
  else
    M.run_git({"commit", "--no-edit"}, cwd, cb)
  end
end

function M.list_branches(cwd, cb)
  M.run_git({
    "for-each-ref",
    "--format=%(if)%(HEAD)%(then)*%(else) %(end)|%(refname:short)|%(upstream:short)|%(upstream:track,nobracket)",
    "refs/heads",
  }, cwd, function(out, err)
    if err then if cb then cb(nil, err) end; return end
    local branches = {}
    for line in (out or ""):gmatch("[^\r\n]+") do
      local head, name, up, track = line:match("^(.)|([^|]*)|([^|]*)|(.*)$")
      if name and name ~= "" then
        branches[#branches + 1] = {
          is_current = (head == "*"),
          name       = name,
          upstream   = (up ~= "" and up or nil),
          ahead      = tonumber(track:match("ahead (%d+)"))  or 0,
          behind     = tonumber(track:match("behind (%d+)")) or 0,
        }
      end
    end
    if cb then cb(branches, nil) end
  end)
end

--------------------------------------------------------------------------------
-- 4. Open-Source Contributor & Maintainer Productivity Helpers
--------------------------------------------------------------------------------

local function read_first_existing(cwd, candidates)
  if not cwd or cwd == "" then return nil, nil end
  local base = cwd:gsub("[/\\]+$", "")
  for _, rel in ipairs(candidates) do
    local full = base .. PATHSEP .. rel:gsub("/", PATHSEP)
    local fp = io.open(full, "r")
    if fp then
      local txt = fp:read("*a") or ""
      fp:close()
      return rel, txt
    end
  end
  return nil, nil
end

function M.read_pr_template(cwd)
  return read_first_existing(cwd, {
    ".github/PULL_REQUEST_TEMPLATE.md",
    ".github/pull_request_template.md",
    "PULL_REQUEST_TEMPLATE.md",
    "docs/pull_request_template.md",
  })
end

function M.fork_and_setup_upstream(cwd, cb)
  M.run_gh({"repo", "fork", "--remote"}, cwd, function(out, err)
    if err then if cb then cb(nil, err) end; return end
    M.fetch_all(cwd, function(_, ferr)
      if cb then cb(out, ferr) end
    end)
  end)
end

-- Checks contributor hygiene before committing or opening a PR
function M.run_preflight_checks(cwd, summary, cb)
  local findings = {}
  if not cwd or cwd == "" then
    if cb then cb(findings) end
    return
  end
  local s = summary or {}
  if s.branch == "main" or s.branch == "master" then
    findings[#findings + 1] = {
      level = "warn",
      text  = "Working directly on `" .. s.branch .. "` — consider cutting a feature branch (`fix/...` or `feat/...`).",
    }
  end
  if s.conflicts and #s.conflicts > 0 then
    findings[#findings + 1] = {
      level = "err",
      text  = string.format("%d unresolved merge conflict(s) in working tree.", #s.conflicts),
    }
  end
  if s.fork_behind and s.fork_behind > 0 then
    findings[#findings + 1] = {
      level = "warn",
      text  = string.format("Branch is %d commit(s) behind upstream (`Sync Fork` recommended before PR).", s.fork_behind),
    }
  end
  local contrib_rel = read_first_existing(cwd, {
    "CONTRIBUTING.md", ".github/CONTRIBUTING.md", "docs/CONTRIBUTING.md",
  })
  local tpl_rel = M.read_pr_template(cwd)
  if contrib_rel then
    findings[#findings + 1] = { level = "ok", text = "Found " .. contrib_rel }
  end
  if tpl_rel then
    findings[#findings + 1] = { level = "ok", text = "PR template ready: " .. tpl_rel }
  end

  M.run_git({"log", "-n", "12", "--pretty=format:%s"}, cwd, function(out)
    local conv_hits, total = 0, 0
    for subj in (out or ""):gmatch("[^\r\n]+") do
      total = total + 1
      if subj:match("^[a-z]+%s*%(?[^:]*%)?!?:%s+") then
        conv_hits = conv_hits + 1
      end
    end
    if total >= 3 and conv_hits >= math.ceil(total * 0.5) then
      findings[#findings + 1] = {
        level = "info",
        text  = "Repo follows Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`).",
      }
    end
    if cb then cb(findings) end
  end)
end

function M.get_pr_checks(cwd, pr_number, cb)
  M.run_gh({
    "pr", "checks", tostring(pr_number),
    "--json", "name,state,bucket,link,workflow",
  }, cwd, function(out, err)
    if not err and out then
      local decoded, derr = M.decode_json(out)
      if type(decoded) == "table" then
        if cb then cb(decoded, nil) end
        return
      elseif derr and cb then
        cb(nil, derr)
        return
      end
    end
    -- Fallback for older gh or empty checks
    M.run_gh({
      "pr", "view", tostring(pr_number),
      "--json", "statusCheckRollup",
    }, cwd, function(vout, verr)
      if verr then if cb then cb(nil, verr) end; return end
      local vdec = M.decode_json(vout or "{}")
      local items = {}
      if type(vdec) == "table" and type(vdec.statusCheckRollup) == "table" then
        for _, c in ipairs(vdec.statusCheckRollup) do
          local concl = (c.conclusion or c.state or ""):lower()
          local b = (concl == "success" or concl == "neutral") and "pass"
            or ((concl == "failure" or concl == "timed_out" or concl == "error") and "fail" or "pending")
          items[#items + 1] = {
            name   = c.name or c.context or "Check",
            state  = c.conclusion or c.status or c.state or "PENDING",
            bucket = b,
            link   = c.detailsUrl or c.targetUrl,
          }
        end
      end
      if cb then cb(items, nil) end
    end)
  end)
end

function M.submit_pr_review(cwd, pr_number, event, body, cb)
  local flag = "--comment"
  if event == "approve" then flag = "--approve"
  elseif event == "request_changes" then flag = "--request-changes" end
  local args = { "pr", "review", tostring(pr_number), flag }
  if body and body:match("%S") then
    args[#args + 1] = "--body"
    args[#args + 1] = body
  elseif flag ~= "--approve" then
    if cb then cb(nil, "Review comment body is required") end
    return
  end
  M.run_gh(args, cwd, cb)
end

function M.submit_pr_line_comment(cwd, pr_number, rel_path, line_num, side, body, cb)
  if not body or not body:match("%S") then
    if cb then cb(nil, "Comment cannot be empty") end
    return
  end
  -- Resolve latest PR head commit OID cleanly before creating line review comment
  M.run_gh({
    "pr", "view", tostring(pr_number),
    "--json", "headRefOid",
    "--jq", ".headRefOid",
  }, cwd, function(sha_out, serr)
    local sha = sha_out and sha_out:match("([%x]+)") or nil
    if serr or not sha then
      if cb then cb(nil, serr or "Could not resolve PR head commit SHA") end
      return
    end
    local endpoint = string.format("repos/{owner}/{repo}/pulls/%s/comments", tostring(pr_number))
    M.run_gh({
      "api", endpoint,
      "-X", "POST",
      "-f", "body=" .. body,
      "-f", "commit_id=" .. sha,
      "-f", "path=" .. rel_path,
      "-F", "line=" .. tostring(line_num),
      "-f", "side=" .. (side == "LEFT" and "LEFT" or "RIGHT"),
    }, cwd, cb)
  end)
end

function M.merge_pr(cwd, pr_number, method, delete_branch, cb)
  local flag = "--merge"
  if method == "squash" then flag = "--squash"
  elseif method == "rebase" then flag = "--rebase" end
  local args = { "pr", "merge", tostring(pr_number), flag }
  if delete_branch then args[#args + 1] = "--delete-branch" end
  M.run_gh(args, cwd, cb)
end

function M.set_pr_ready(cwd, pr_number, to_draft, cb)
  local args = { "pr", "ready", tostring(pr_number) }
  if to_draft then args[#args + 1] = "--undo" end
  M.run_gh(args, cwd, cb)
end

function M.list_worktrees(cwd, cb)
  M.run_git({"worktree", "list", "--porcelain"}, cwd, function(out, err)
    if err then if cb then cb({}, err) end; return end
    local wts, cur = {}, nil
    for line in (out or ""):gmatch("[^\r\n]+") do
      local wt_p = line:match("^worktree (.+)$")
      if wt_p then
        if cur then wts[#wts + 1] = cur end
        cur = { path = wt_p, head = "", branch = nil, prunable = false }
      elseif cur then
        local hd = line:match("^HEAD (%S+)")
        local br = line:match("^branch refs/heads/(.+)$")
        if hd then cur.head = hd:sub(1, 7)
        elseif br then cur.branch = br
        elseif line == "detached" then cur.branch = "(detached)"
        elseif line:match("^prunable") then cur.prunable = true end
      end
    end
    if cur then wts[#wts + 1] = cur end
    if cb then cb(wts, nil) end
  end)
end

function M.test_pr_worktree(cwd, pr_number, cb)
  if not cwd or cwd == "" then
    if cb then cb(nil, "No workspace directory") end
    return
  end
  local norm_cwd = cwd:gsub("[/\\]+$", "")
  local parent_dir = norm_cwd:match("^(.*)[/\\][^/\\]+$") or norm_cwd
  local repo_name = norm_cwd:match("[^/\\]+$") or "repo"
  local wt_root = parent_dir .. PATHSEP .. ".worktrees"
  local wt_path = wt_root .. PATHSEP .. string.format("%s-pr-%s", repo_name, tostring(pr_number))
  local branch_name = "pr-test-" .. tostring(pr_number)

  M.run_git({"fetch", "origin", string.format("pull/%s/head:%s", tostring(pr_number), branch_name), "--force"}, cwd, function(_, ferr)
    if ferr then if cb then cb(nil, ferr) end; return end
    M.run_git({"worktree", "add", "--force", wt_path, branch_name}, cwd, function(_, werr)
      if werr then if cb then cb(nil, werr) end; return end
      if cb then cb(wt_path, nil) end
    end)
  end)
end

function M.remove_worktree(cwd, wt_path, cb)
  M.run_git({"worktree", "remove", "--force", wt_path}, cwd, cb)
end

function M.generate_release_notes(cwd, cb)
  M.run_git({"describe", "--tags", "--abbrev=0"}, cwd, function(tag_out, tag_err)
    local last_tag = (not tag_err and tag_out) and tag_out:match("^%s*(.-)%s*$") or nil
    if last_tag == "" then last_tag = nil end
    local rev_range = last_tag and (last_tag .. "..HEAD") or "HEAD~30..HEAD"
    M.run_git({"log", rev_range, "--pretty=format:%h|%s|%an"}, cwd, function(log_out, log_err)
      if log_err then
        -- Fallback if repo has fewer than 30 commits and no tags
        M.run_git({"log", "--pretty=format:%h|%s|%an", "-n", "50"}, cwd, function(fb_out)
          cb(fb_out or "", last_tag)
        end)
        return
      end
      cb(log_out or "", last_tag)
    end)
  end)
end

return M
