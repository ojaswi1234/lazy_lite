-- plugins/ag_modules/ag_interview_room.lua
-- Dedicated Zoom-style Meeting Room View for AI Interview Mode (Single & Team Panel).
-- Uses AGView (AI sidebar) as initializer & STT/TTS/LLM engine; renders a full-width
-- gallery/speaker stage, live waveforms, WordBoundary CC subtitles, transcript drawer,
-- inline text reply, smooth stall banner, and Zoom-style bottom control dock.

local core   = require "core"
local common = require "core.common"
local config = require "core.config"
local style  = require "core.style"
local View    = require "core.view"
local DocView = require "core.docview"
local command = require "core.command"
local keymap  = require "core.keymap"

local M = {}

local InterviewRoom = View:extend()

local C_CANVAS      = { 15,  17,  22,  255 }
local C_TOPBAR      = { 21,  24,  31,  255 }
local C_DOCK        = { 24,  27,  35,  255 }
local C_TILE        = { 30,  34,  44,  255 }
local C_TILE_SELF   = { 26,  33,  44,  255 }
local C_TILE_OBS    = { 24,  26,  33,  255 }
local C_BORDER      = { 58,  64,  80,  255 }
local C_SPEAKING    = { 46,  204, 113, 255 }
local C_THINKING    = { 250, 189, 47,  255 }
local C_LIVE_RED    = { 229, 57,  53,  255 }
local C_END_BG      = { 217, 48,  37,  255 }
local C_END_HV      = { 238, 68,  58,  255 }
local C_BTN         = { 42,  47,  60,  255 }
local C_BTN_HV      = { 56,  63,  80,  255 }
local C_BTN_ON      = { 38,  84,  58,  255 }
local C_BTN_MUTED   = { 105, 40,  40,  255 }
local C_FG          = { 236, 240, 246, 255 }
local C_MUTED       = { 152, 162, 179, 255 }
local C_DIM         = { 108, 118, 136, 255 }
local C_NAME_BG     = { 10,  12,  16,  195 }
local C_CAPTION_BG  = { 10,  12,  16,  220 }
local C_CYAN        = { 112, 214, 255, 255 }
local C_AMBER_BG    = { 54,  42,  18,  230 }

local AVATAR_COLORS = {
  { 52,  120, 246, 255 }, -- Technical / Blue
  { 142, 92,  246, 255 }, -- Behavioral / Violet
  { 26,  166, 154, 255 }, -- HR / Teal
  { 226, 132, 62,  255 }, -- Extra / Amber
  { 219, 84,  134, 255 }, -- Extra / Rose
}
local SELF_AVATAR_COL = { 62, 142, 108, 255 }

local function point_in(r, mx, my)
  return r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h
end

local function draw_outline(x, y, w, h, col)
  renderer.draw_rect(x, y, w, 1, col)
  renderer.draw_rect(x, y + h - 1, w, 1, col)
  renderer.draw_rect(x, y, 1, h, col)
  renderer.draw_rect(x + w - 1, y, 1, h, col)
end

local function draw_corner_badge(x, y, w, h, bg, bd)
  renderer.draw_rect(x, y, w, h, bg)
  if bd then draw_outline(x, y, w, h, bd) end
end

local function utf8_safe_sub(s, i, j)
  if not s or #s == 0 then return "" end
  local len = #s
  j = math.min(len, j or len)
  if j <= 0 then return "" end
  while j > 0 do
    local nxt = s:byte(j + 1)
    if not nxt or nxt < 0x80 or nxt >= 0xC0 then break end
    j = j - 1
  end
  return s:sub(i, j)
end

local function truncate(font, text, max_w)
  text = tostring(text or "")
  if max_w <= 12 or text == "" then return "" end
  if font:get_width(text) <= max_w then return text end
  local ell = "..."
  local ew = font:get_width(ell)
  if max_w <= ew then return "" end
  local lo, hi, best = 1, #text, ""
  while lo <= hi do
    local mid = math.floor((lo + hi) / 2)
    local sub = utf8_safe_sub(text, 1, mid)
    if font:get_width(sub) + ew <= max_w then
      best = sub
      lo = mid + 1
    else
      hi = mid - 1
    end
  end
  return best .. ell
end

local function wrap_lines(font, text, max_w, max_lines)
  local out = {}
  max_w = math.max(40, max_w or 200)
  for raw in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
    local cur = ""
    for word in raw:gmatch("%S+") do
      local try = (cur == "") and word or (cur .. " " .. word)
      if font:get_width(try) <= max_w then
        cur = try
      else
        if cur ~= "" then out[#out + 1] = cur end
        if font:get_width(word) > max_w then
          cur = truncate(font, word, max_w)
        else
          cur = word
        end
      end
    end
    if cur ~= "" then out[#out + 1] = cur end
  end
  if max_lines and #out > max_lines then
    local trimmed = {}
    local start_i = #out - max_lines + 1
    for i = start_i, #out do trimmed[#trimmed + 1] = out[i] end
    return trimmed
  end
  return out
end

local function initials_of(name)
  local out = {}
  for w in tostring(name or "I"):gmatch("%S+") do
    out[#out + 1] = w:sub(1, 1):upper()
    if #out >= 2 then break end
  end
  return (#out > 0) and table.concat(out) or "AI"
end

local function fmt_clock(sec)
  local s = math.max(0, math.floor(tonumber(sec) or 0))
  local m = math.floor(s / 60)
  return string.format("%02d:%02d", m, s % 60)
end

local function ensure_dir(path)
  local sep = PATHSEP or "/"
  local norm = path:gsub("[/\\]", sep)
  local info = system.get_file_info(norm)
  if info and info.type == "dir" then return true end
  local cur = ""
  if norm:match("^[A-Za-z]:") then
    cur = norm:sub(1, 2)
    norm = norm:sub(3)
  elseif norm:sub(1, 1) == sep then
    cur = sep
    norm = norm:sub(2)
  end
  for part in norm:gmatch("[^" .. (sep == "\\" and "\\\\" or sep) .. "]+") do
    cur = (cur == "" or cur:sub(-1) == sep) and (cur .. part) or (cur .. sep .. part)
    local ci = system.get_file_info(cur)
    if not ci then
      pcall(system.mkdir, cur)
    end
  end
  local fi = system.get_file_info(path)
  return fi and fi.type == "dir"
end

local CODING_STRONG_PATTERNS = {
  "write a function", "write a method", "write a class", "write a program",
  "write a script", "write a query", "write an algorithm", "write the code",
  "write code", "implement a ", "implement an ", "implement the ",
  "implement this", "coding exercise", "coding challenge", "coding problem",
  "coding task", "coding assessment", "live coding", "pair programming",
  "solve this problem", "debug this", "refactor this", "fix this bug",
  "complete the function", "in the editor", "code it up", "leetcode",
  "hackerrank", "opened a sandbox", "use the sandbox", "coding round",
}

local CODING_PAST_PATTERNS = {
  "tell me about a time", "describe a time", "walk me through your experience",
  "how have you", "have you ever", "what was the most challenging",
}

local function parse_lang_ext(raw_lang)
  if not raw_lang then return nil end
  local low = raw_lang:lower():gsub("^%.", "")
  local map = {
    py = ".py", python = ".py", python3 = ".py",
    js = ".js", javascript = ".js", node = ".js",
    ts = ".ts", typescript = ".ts",
    cpp = ".cpp", ["c++"] = ".cpp", cc = ".cpp",
    c = ".c",
    rs = ".rs", rust = ".rs",
    go = ".go", golang = ".go",
    java = ".java",
    sql = ".sql", postgres = ".sql", mysql = ".sql", sqlite = ".sql",
    cs = ".cs", csharp = ".cs",
    rb = ".rb", ruby = ".rb",
  }
  return map[low]
end

function M.parse_coding_directive(text)
  if type(text) ~= "string" or text == "" then return nil, nil, nil end
  -- Explicit AI-decided tags ONLY (skip literal <ext> placeholders, case-insensitive lc:)
  for body in text:gmatch("%[START_CODING%s*:%s*([^%]]+)%]") do
    if not body:find("<", 1, true) then
      local low_body = body:lower()
      local lang_part, lc_slug
      local p1, p2 = low_body:match("^(.-)%s*|%s*lc%s*:%s*([%w%-_]+)%s*$")
      if p1 and p1 ~= "" then
        lang_part = p1:match("^%s*(.-)%s*$")
        lc_slug = p2
      else
        lang_part = low_body:match("^%s*(.-)%s*$")
      end
      local ext = parse_lang_ext(lang_part) or M.detect_sandbox_ext(lang_part)
      return "start", ext, lc_slug
    end
  end
  if text:find("[START_CODING]", 1, true) then
    return "start", ".py", nil
  end
  if text:find("[END_CODING]", 1, true) then
    return "end", nil, nil
  end
  return nil, nil, nil
end

function M.strip_coding_directives(text)
  if type(text) ~= "string" or text == "" then return text end
  local s = text:gsub("%s*%[START_CODING[^%]]*%]", "")
  s = s:gsub("%s*%[START_CODING[^\r\n]*$", "")
  s = s:gsub("%s*%[END_CODING%]", "")
  return s
end

-- Extract optional AI Teacher Whiteboard block: [TUTOR_BOARD:<ext>]...[/TUTOR_BOARD]
-- Supports ASCII diagrams (.txt / .md) or worked code examples (.py, .cpp, .java, etc.)
-- without overwriting the candidate's own solution file.
function M.extract_tutor_board(text)
  if type(text) ~= "string" or text == "" then return nil, nil end
  local raw_ext, body = text:match("%[TUTOR_BOARD%s*:%s*([%w%+%#%.%-]+)%s*%](.-)%[/TUTOR_BOARD%]")
  if not raw_ext then
    body = text:match("%[TUTOR_BOARD%](.-)%[/TUTOR_BOARD%]")
    if body then raw_ext = "txt" end
  end
  if not body then
    -- Gracefully handle truncated/unclosed block at EOF instead of silently discarding content
    raw_ext, body = text:match("%[TUTOR_BOARD%s*:%s*([%w%+%#%.%-]+)%s*%]([%s%S]*)$")
    if not raw_ext then
      body = text:match("%[TUTOR_BOARD%]([%s%S]*)$")
      if body then raw_ext = "txt" end
    end
  end
  if not body then return nil, nil end
  body = body:gsub("^%s*```[%w%+%#%-]*\r?\n", ""):gsub("\r?\n```%s*$", "")
  body = body:gsub("^\r?\n+", ""):gsub("%s+$", "")
  if body == "" then return nil, nil end
  local low = tostring(raw_ext or "txt"):lower():gsub("^%.", "")
  local ext = parse_lang_ext(low)
  if not ext then
    if low == "md" or low == "markdown" then ext = ".md"
    elseif low == "ascii" or low == "diagram" or low == "text" or low == "txt" then ext = ".txt"
    else ext = ".txt" end
  end
  return ext, body
end

function M.strip_tutor_board(text)
  if type(text) ~= "string" or text == "" then return text end
  local s = text:gsub("\r?\n?%s*%[TUTOR_BOARD[^%]]*%][%s%S]-%[/TUTOR_BOARD%]%s*\r?\n?", "\n")
  s = s:gsub("\r?\n?%s*%[TUTOR_BOARD[^%]]*%][%s%S]-$", "")
  return (s:gsub("\n\n\n+", "\n\n"):gsub("^%s+", ""):gsub("%s+$", ""))
end

function M.is_coding_prompt(text)
  -- Deprecated heuristic: coding rounds are now strictly AI-decided via [START_CODING:<ext>].
  local action = M.parse_coding_directive(text)
  return action == "start"
end

function M.detect_sandbox_ext(text)
  if type(text) ~= "string" or text == "" then return ".py" end
  local low = text:lower()
  if low:find("typescript", 1, true) or low:match("%f[%w]ts%f[%W]") then return ".ts" end
  if low:find("javascript", 1, true) or low:find("node.js", 1, true) or low:match("%f[%w]js%f[%W]") or low:match("%f[%w]react%f[%W]") then return ".js" end
  if low:find("python", 1, true) or low:find("pandas", 1, true) or low:find("fastapi", 1, true) or low:find("django", 1, true) or low:match("%f[%w]py%f[%W]") then return ".py" end
  if low:find("c++", 1, true) or low:match("%f[%w]cpp%f[%W]") then return ".cpp" end
  if low:match("%f[%w]rust%f[%W]") then return ".rs" end
  if low:find("golang", 1, true) or low:match("in go%f[%W]") or low:match("using go%f[%W]") or low:match("go code") or low:match("go function") then return ".go" end
  if low:match("%f[%w]java%f[%W]") then return ".java" end
  if low:match("%f[%w]sql%f[%W]") or low:find("postgres", 1, true) or low:find("mysql", 1, true) or low:find("sqlite", 1, true) or low:match("select%s+") then return ".sql" end
  if low:find("c#", 1, true) or low:find("csharp", 1, true) or low:find(".net", 1, true) then return ".cs" end
  if low:match("%f[%w]ruby%f[%W]") then return ".rb" end
  return ".py"
end

local function starter_comment_for(ext)
  if ext == ".sql" then
    return "-- Interview Live Coding Sandbox\n-- Write your SQL solution below. Your interviewer reviews changes in real time.\n\n"
  elseif ext == ".py" or ext == ".rb" then
    return "# Interview Live Coding Sandbox\n# Write your solution below. Your interviewer reviews changes in real time.\n\n"
  else
    return "// Interview Live Coding Sandbox\n// Write your solution below. Your interviewer reviews changes in real time.\n\n"
  end
end

function InterviewRoom:new(ag_view)
  InterviewRoom.super.new(self)
  self.ag = ag_view
  self.layout_mode = "gallery"   -- "gallery" | "speaker"
  self.minimized = false         -- true when docked as far-right Google Meet coding strip
  self.target_size = math.floor(236 * SCALE)
  self.sandbox_path = nil
  self.sandbox_doc = nil
  self._sandbox_ext = nil
  self.active_lc = nil
  self.lc_loading = false
  self._tutor_board_ext = nil
  self._tutor_board_updated_at = nil
  self.show_captions = true
  self.show_transcript = false
  self.show_type_bar = false
  self.typed_input = ""
  self.ended = false
  self.ended_at = nil
  self.ended_elapsed = 0
  self.ended_questions = 0
  self.spotlight_idx = nil
  self.hover_id = nil
  self.btn_rects = {}
  self.tile_rects = {}
  self.stall_rects = {}
  self.transcript_scroll = 0
  self.transcript_max_scroll = 0
  self._last_anim = 0
  self.scrollable = false
  self.size.x = 0
  self.size.y = 0
end

function InterviewRoom:set_target_size(axis, value)
  if axis == "x" and self.minimized then
    local clamped = common.clamp(value, math.floor(190 * SCALE), math.floor(400 * SCALE))
    self.target_size = clamped
    self.size.x = clamped
    return true
  end
  return false
end

function InterviewRoom:get_name()
  if self.ended then return "Interview Ended" end
  if self.minimized then return "Interview" end
  local ag = self.ag
  if ag and ag.interview_active then
    local is_team = config.ai_sidebar and config.ai_sidebar.use_teams_for_interview == true
    return is_team and "Panel Interview" or "AI Interview"
  end
  return "Interview Room"
end

function InterviewRoom:_ensure_sandbox_file(ext_or_prompt)
  local ag = self.ag
  local pref_ext = ag and ag.interview_config and ag.interview_config.supports_lang and ag.interview_config.preferred_ext or nil
  local ext
  if type(ext_or_prompt) == "string" and ext_or_prompt:match("^%.[%w]+$") then
    -- Respect explicit user-selected DSA language over accidental tag fallback if supports_lang is on
    ext = (pref_ext and ag.interview_config.supports_lang) and pref_ext or ext_or_prompt:lower()
  elseif pref_ext then
    ext = pref_ext:lower()
  else
    ext = M.detect_sandbox_ext(ext_or_prompt)
  end
  local sep = PATHSEP or "/"
  local dir = USERDIR .. sep .. "tempfiles" .. sep .. "interview_sandbox"
  ensure_dir(dir)

  -- Reuse existing open sandbox doc if it matches extension (or when manually toggled without prompt)
  if not ext_or_prompt and not pref_ext and self.sandbox_doc and self.sandbox_path then
    ext = self._sandbox_ext or ext
  end
  local path = dir .. sep .. "solution" .. ext
  local exists = system.get_file_info(path)
  if not exists or (not self.sandbox_doc) then
    local f = io.open(path, "w")
    if f then
      f:write(starter_comment_for(ext))
      f:close()
    end
  end
  self.sandbox_path = path
  self._sandbox_ext = ext

  local ok_doc, doc = pcall(core.open_doc, path)
  if not ok_doc or not doc then return nil end
  self.sandbox_doc = doc
  if ag then
    ag._interview_sandbox_doc = doc
    ag._interview_editor_file = path
    ag._interview_editor_snap = table.concat(doc.lines)
    ag._interview_editor_changed_at = system.get_time()
    ag._interview_sandbox_synced_at = system.get_time()
  end
  return doc
end

function InterviewRoom:_open_doc_in_primary(doc)
  if not doc then return end
  local pnode = core.root_view:get_primary_node()
  if not pnode then return end
  local existing_dv = nil
  for _, v in ipairs(pnode.views or {}) do
    if v.doc == doc then existing_dv = v; break end
  end
  local dv = existing_dv or DocView(doc)
  if not existing_dv then
    pnode:add_view(dv)
  end
  pnode:set_active_view(dv)
  core.set_active_view(dv)
end

function InterviewRoom:_dock_minimized()
  local ag = self.ag
  if ag then ag.visible = false end
  local root = core.root_view.root_node
  local cur_node = root:get_node_for_view(self)
  if self.minimized and cur_node and cur_node.locked then
    return true
  end
  local pnode = core.root_view:get_primary_node()
  if not (pnode and pnode.type == "leaf") then
    return false
  end
  if cur_node and not cur_node.locked and cur_node ~= root then
    cur_node:remove_view(root, self)
    pnode = core.root_view:get_primary_node()
  end
  if pnode and pnode.type == "leaf" and not (cur_node and cur_node.locked) then
    self.minimized = true
    self.show_transcript = false
    self.target_size = math.floor(236 * SCALE)
    self.size.x = self.target_size
    pnode:split("right", self, { x = true }, true)
    return true
  end
  return false
end

function InterviewRoom:enter_coding_mode(prompt_text, lc_slug)
  local ag = self.ag
  self._lc_fetch_gen = (self._lc_fetch_gen or 0) + 1
  local my_gen = self._lc_fetch_gen

  -- 1. Hide AI Sidebar & dock room into far-right single-column strip safely
  self:_dock_minimized()

  -- 2. If AI handpicked a LeetCode / OA problem slug, fetch it asynchronously via leetcode_api.py
  local ok_lcb, lcb = pcall(require, "plugins.ag_modules.ag_leetcode_bridge")
  if lc_slug and lc_slug ~= "" and ok_lcb and lcb and lcb.fetch_and_open_problem then
    local cfg = (ag and ag.interview_config) or {}
    local target_slug = lc_slug
    if target_slug == "auto" then
      target_slug = lcb.pick_one_slug({
        source = cfg.dsa_source or "mixed",
        difficulty = cfg.difficulty or "medium",
        exclude = (ag and ag._interview_used_lc_slugs) or {},
      })
    end
    if ag then
      ag._interview_used_lc_slugs = ag._interview_used_lc_slugs or {}
      ag._interview_used_lc_slugs[target_slug] = true
    end
    local pref_lang = (cfg.supports_lang and (cfg.preferred_lang or cfg.preferred_ext)) or prompt_text or "python"
    self.lc_loading = true
    core.redraw = true
    lcb.fetch_and_open_problem(target_slug, pref_lang, function(ok_f, prob, fpath, ferr)
      -- Guard against stale callback after interview ended or new coding round started
      if self._lc_fetch_gen ~= my_gen or self.ended or not (ag and ag.interview_active) then
        return
      end
      self.lc_loading = false
      if ok_f and fpath then
        local ok_d, doc = pcall(core.open_doc, fpath)
        if ok_d and doc then
          self.sandbox_path = fpath
          self.sandbox_doc = doc
          self._sandbox_ext = fpath:match("%.[%w]+$") or self._sandbox_ext
          self.active_lc = prob
          if ag then
            ag._interview_sandbox_doc = doc
            ag._interview_editor_file = fpath
            ag._interview_editor_snap = table.concat(doc.lines)
            ag._interview_editor_changed_at = system.get_time()
            ag._interview_sandbox_synced_at = system.get_time()
            ag._interview_active_lc = prob
          end
          self:_open_doc_in_primary(doc)
          core.log("[Interview] Loaded LeetCode #%s: %s (%s) — [Alt+R] Run | [Alt+S] Submit",
            tostring(prob.question_id or "?"), tostring(prob.title or target_slug), tostring(prob.difficulty or "Medium"))
          core.redraw = true
          return
        end
      end
      if core.log_quiet then
        core.log_quiet("[Interview] LeetCode fetch failed (%s): %s — falling back to plain sandbox", tostring(target_slug), tostring(ferr))
      end
      local fallback_doc = self:_ensure_sandbox_file(prompt_text)
      self:_open_doc_in_primary(fallback_doc)
      core.redraw = true
    end)
    return
  end

  -- 3. Standard blank sandbox file
  self.active_lc = nil
  local doc = self:_ensure_sandbox_file(prompt_text)
  self:_open_doc_in_primary(doc)
  core.redraw = true
end

function InterviewRoom:show_tutor_board(ext, content)
  if type(content) ~= "string" or not content:match("%S") then return nil end
  local ag = self.ag
  local safe_ext = (type(ext) == "string" and ext:match("^%.[%w]+$")) and ext:lower() or ".txt"
  local sep = PATHSEP or "/"
  local dir = USERDIR .. sep .. "tempfiles" .. sep .. "interview_sandbox"
  ensure_dir(dir)

  -- Dedicated whiteboard file so the AI tutor NEVER overwrites the candidate's solution!
  local fpath = dir .. sep .. "tutor_board" .. safe_ext
  local norm_content = content:gsub("\r\n", "\n")
  local banner
  if safe_ext == ".txt" or safe_ext == ".md" then
    banner = "# AI Tutor Visual Board (ASCII Diagram / Walkthrough)\n" ..
             "# Generated live by your interview coach — your solution file is untouched.\n" ..
             string.rep("=", 72) .. "\n\n"
  elseif safe_ext == ".py" or safe_ext == ".rb" then
    banner = "# AI Tutor Code Board (Worked Example — solution file untouched)\n\n"
  elseif safe_ext == ".sql" then
    banner = "-- AI Tutor SQL Board (Worked Example — solution file untouched)\n\n"
  else
    banner = "// AI Tutor Code Board (Worked Example — solution file untouched)\n\n"
  end
  local full_txt = banner .. norm_content .. "\n"

  -- Never overwrite unsaved edits the user made on an already-open tutor_board!
  local existing_doc = nil
  for _, d in ipairs(core.docs or {}) do
    if d.abs_filename and d.abs_filename:lower() == fpath:lower() then
      existing_doc = d
      break
    end
  end
  if existing_doc and existing_doc:is_dirty() then
    self._tutor_board_seq = (self._tutor_board_seq or 0) + 1
    fpath = dir .. sep .. "tutor_board_" .. self._tutor_board_seq .. safe_ext
    existing_doc = nil
  end

  local wf = io.open(fpath, "wb")
  if wf then
    wf:write(full_txt)
    wf:close()
  end

  -- Hide AI sidebar & dock Meeting Room into far-right strip safely
  self:_dock_minimized()

  local ok_d, doc = pcall(core.open_doc, fpath)
  if ok_d and doc then
    pcall(function()
      local cur_txt = table.concat(doc.lines)
      if cur_txt ~= full_txt then
        if #doc.lines > 0 then
          doc:remove(1, 1, #doc.lines, #doc.lines[#doc.lines] + 1)
        end
        doc:insert(1, 1, full_txt)
        doc:set_selection(1, 1, 1, 1)
        doc:clean()
      end
    end)
    self:_open_doc_in_primary(doc)
  end
  self._tutor_board_ext = safe_ext
  self._tutor_board_updated_at = system.get_time()
  core.log("[Interview Tutor] Updated visual board: %s", fpath:match("[^/\\]+$") or ("tutor_board" .. safe_ext))
  core.redraw = true
  return fpath
end

function InterviewRoom:exit_coding_mode()
  local root = core.root_view.root_node
  local cur_node = root:get_node_for_view(self)
  if cur_node and cur_node.locked then
    cur_node:remove_view(root, self)
  end
  self.minimized = false
  local pnode = core.root_view:get_primary_node()
  if pnode then
    local already = false
    for _, v in ipairs(pnode.views or {}) do
      if v == self then already = true; break end
    end
    if not already then
      pnode:add_view(self)
    end
    pnode:set_active_view(self)
    core.set_active_view(self)
  end
  core.redraw = true
end

function InterviewRoom:on_ended(elapsed_sec, questions_asked)
  self._lc_fetch_gen = (self._lc_fetch_gen or 0) + 1
  self.lc_loading = false
  self.ended = true
  self.ended_at = system.get_time()
  self.ended_elapsed = elapsed_sec or self.ended_elapsed or 0
  self.ended_questions = questions_asked or self.ended_questions or 0
  self.show_type_bar = false
  core.redraw = true
end

function InterviewRoom:reset_for_active()
  self._lc_fetch_gen = (self._lc_fetch_gen or 0) + 1
  self.ended = false
  self.ended_at = nil
  self.ended_elapsed = 0
  self.ended_questions = 0
  self.spotlight_idx = nil
  self.transcript_scroll = 0
  self.transcript_max_scroll = 0
  self.show_type_bar = false
  self.typed_input = ""
  self.show_transcript = false
  self.show_captions = true
  self.layout_mode = "gallery"
  self.hover_id = nil
  self.btn_rects = {}
  self.tile_rects = {}
  self.stall_rects = {}
  self.sandbox_doc = nil
  self.sandbox_path = nil
  self._sandbox_ext = nil
  self.active_lc = nil
  self.lc_loading = false
  self._tutor_board_ext = nil
  self._tutor_board_updated_at = nil
  if self.minimized then
    self:exit_coding_mode()
  end
  core.redraw = true
end

function InterviewRoom:_build_participants()
  local ag = self.ag
  local is_team = ag and config.ai_sidebar and config.ai_sidebar.use_teams_for_interview == true
  local last_spk = (ag and ag._interview_last_speaker or ""):lower()
  local iv_tab = ag and ag.interview_tab
  local ai_running = (iv_tab and iv_tab.status == "running") or false
  local tts_speaking = (ag and ag.tts_speaking == true) or false
  local tts_synth = (ag and ag._tts_synthesizing == true) or false
  local mic_active = (ag and ag.voice_active == true) or false
  local mic_speaking = (ag and ag.voice_speaking == true) or false
  local mic_level = (ag and tonumber(ag.voice_level)) or 0

  local list = {}
  if is_team and ag and ag.interview_team and #ag.interview_team > 0 then
    local active_found = false
    for idx, p in ipairs(ag.interview_team) do
      local pname = p.name or ("Panelist " .. idx)
      local is_obs = pname:find("Synthesizer", 1, true) ~= nil
      local is_cur = (not is_obs) and (pname:lower() == last_spk)
      if is_cur then active_found = true end
      list[#list + 1] = {
        id = "p_" .. idx,
        name = pname,
        role = p.role or "",
        initials = initials_of(pname),
        color = AVATAR_COLORS[((idx - 1) % #AVATAR_COLORS) + 1],
        is_self = false,
        is_observer = is_obs,
        is_cur = is_cur,
        speaking = is_cur and tts_speaking,
        thinking = is_cur and (ai_running or tts_synth) and not tts_speaking,
        level = (is_cur and tts_speaking) and 0.85 or 0,
      }
    end
    if not active_found then
      for _, p in ipairs(list) do
        if not p.is_observer then
          p.is_cur = true
          p.speaking = tts_speaking
          p.thinking = (ai_running or tts_synth) and not tts_speaking
          p.level = tts_speaking and 0.85 or 0
          break
        end
      end
    end
  else
    local cfg = (ag and ag.interview_config) or {}
    local t_lbl = tostring(cfg.interview_type or "mixed")
    t_lbl = t_lbl:sub(1, 1):upper() .. t_lbl:sub(2) .. " Interviewer"
    list[#list + 1] = {
      id = "single_ai",
      name = t_lbl,
      role = "AI Interviewer",
      initials = "AI",
      color = AVATAR_COLORS[1],
      is_self = false,
      is_observer = false,
      is_cur = true,
      speaking = tts_speaking,
      thinking = (ai_running or tts_synth) and not tts_speaking,
      level = tts_speaking and 0.85 or 0,
    }
  end

  local norm_lvl = math.min(1.0, math.max(0.0, (mic_level - 180) / 1400))
  list[#list + 1] = {
    id = "self",
    name = "You",
    role = mic_active and (mic_speaking and "Speaking" or "Listening") or "Mic muted",
    initials = "YO",
    color = SELF_AVATAR_COL,
    is_self = true,
    is_observer = false,
    is_cur = false,
    speaking = mic_active and mic_speaking,
    thinking = ag and ag._voice_processing == true,
    muted = not mic_active,
    level = mic_active and norm_lvl or 0,
  }
  return list
end

function InterviewRoom:_current_caption()
  local ag = self.ag
  if not ag then return nil, nil end
  local iv_tab = ag.interview_tab
  -- Show user's live interim/processing draft when speaking
  if ag.voice_active and ag.voice_speaking and iv_tab and iv_tab.input and iv_tab.input:match("%S") then
    return "You", iv_tab.input
  end
  if ag._voice_processing then
    return "You", "Transcribing your answer..."
  end
  -- Show interviewer's WordBoundary-synced live subtitle
  if iv_tab and iv_tab.sessions and #iv_tab.sessions > 0 then
    local last = iv_tab.sessions[#iv_tab.sessions]
    if last and last.role == "ai" and last.text and last.text:match("%S") then
      local spk = ag._interview_last_speaker or "Interviewer"
      return spk, last.text
    end
  end
  if ag._tts_synthesizing or (iv_tab and iv_tab.status == "running") then
    return ag._interview_last_speaker or "Interviewer", "Preparing response..."
  end
  return nil, nil
end

function InterviewRoom:_submit_typed_reply()
  local q = (self.typed_input or ""):match("^%s*(.-)%s*$")
  if not q or q == "" then return end
  local ag = self.ag
  if not ag or not ag.interview_active or not ag.interview_system_prompt then return end
  local ttab = ag.interview_tab or ag:state()
  if ttab and ttab.status == "running" then
    core.log("[Interview] Wait for the interviewer to finish responding before sending.")
    return
  end
  self.typed_input = ""
  self.show_type_bar = false
  if ag.voice_active then ag:stop_voice(true) end
  if ag.tts_speaking then ag:stop_tts() end
  if ttab and ttab.sessions then
    table.insert(ttab.sessions, { role = "user", text = q })
    ttab.scroll_to_bottom = true
  end
  local wrapped = ag:_wrap_interview_turn(q)
  ag:_submit_on_tab(ttab, wrapped, false, nil, true, false)
  if ag._schedule_interview_mic_reopen then
    ag:_schedule_interview_mic_reopen(ttab, false)
  end
  core.redraw = true
end

function InterviewRoom:update()
  InterviewRoom.super.update(self)
  local now = system.get_time()
  if not self.ended and self.ag and self.ag.interview_active then
    -- Smooth 30fps live waveform / timer updates (60fps when stall banner active)
    local has_stall = self.ag._get_stall_info and (self.ag:_get_stall_info(now) ~= nil)
    if has_stall or not self._last_anim or (now - self._last_anim) >= 0.033 then
      self._last_anim = now
      core.redraw = true
    end
  end
end

function InterviewRoom:_draw_waveform(cx, cy, n_bars, bar_w, gap, max_h, level, color, now_t, active)
  local total_w = n_bars * bar_w + (n_bars - 1) * gap
  local start_x = cx - total_w * 0.5
  for i = 1, n_bars do
    local center_bias = 1.0 - math.abs(i - (n_bars + 1) * 0.5) / ((n_bars + 1) * 0.5)
    local h_px
    if active then
      local wave = (math.sin(now_t * 9.5 + i * 1.15) + 1.0) * 0.5
      local amp = math.max(0.28, level) * (0.42 + 0.58 * center_bias)
      h_px = math.max(3 * SCALE, math.floor(max_h * amp * (0.45 + 0.55 * wave)))
    else
      h_px = math.max(2 * SCALE, math.floor(3 * SCALE))
    end
    local bx = start_x + (i - 1) * (bar_w + gap)
    local by = cy - h_px * 0.5
    renderer.draw_rect(bx, by, bar_w, h_px, active and color or C_DIM)
  end
end

function InterviewRoom:_draw_tile(p, tx, ty, tw, th, now_t, compact)
  local sf = style.small_font or style.font
  local bf = style.big_font or style.font
  local bg = p.is_observer and C_TILE_OBS or (p.is_self and C_TILE_SELF or C_TILE)
  renderer.draw_rect(tx, ty, tw, th, bg)

  -- Active speaker / thinking / idle border (Zoom emerald glow!)
  if p.speaking then
    local pulse = (math.sin(now_t * 6.0) + 1.0) * 0.5
    local ga = math.floor(145 + 110 * pulse)
    local gcol = { C_SPEAKING[1], C_SPEAKING[2], C_SPEAKING[3], ga }
    draw_outline(tx, ty, tw, th, gcol)
    draw_outline(tx + 1, ty + 1, tw - 2, th - 2, C_SPEAKING)
    draw_outline(tx + 2, ty + 2, tw - 4, th - 4, { C_SPEAKING[1], C_SPEAKING[2], C_SPEAKING[3], 120 })
  elseif p.thinking then
    local pulse = (math.sin(now_t * 4.2) + 1.0) * 0.5
    draw_outline(tx, ty, tw, th, { C_THINKING[1], C_THINKING[2], C_THINKING[3], math.floor(120 + 110 * pulse) })
    draw_outline(tx + 1, ty + 1, tw - 2, th - 2, { C_THINKING[1], C_THINKING[2], C_THINKING[3], 100 })
  elseif p.is_cur then
    draw_outline(tx, ty, tw, th, { 112, 165, 255, 165 })
  else
    draw_outline(tx, ty, tw, th, C_BORDER)
  end

  -- Centered Avatar Disc (layered soft rings — clean geometric Zoom avatar)
  local min_dim = math.min(tw, th)
  local av_sz = math.floor(math.max(36 * SCALE, math.min(compact and 48 * SCALE or 104 * SCALE, min_dim * (compact and 0.48 or 0.36))))
  local cx = tx + tw * 0.5
  local cy = ty + th * 0.5 - (compact and 6 * SCALE or 10 * SCALE)

  if p.speaking then
    local pulse = (math.sin(now_t * 7.5) + 1.0) * 0.5
    local halo = math.floor((6 + 6 * pulse + 8 * p.level) * SCALE)
    renderer.draw_rect(cx - av_sz * 0.5 - halo, cy - av_sz * 0.5 - halo, av_sz + halo * 2, av_sz + halo * 2,
      { C_SPEAKING[1], C_SPEAKING[2], C_SPEAKING[3], math.floor(32 + 40 * pulse) })
  end
  renderer.draw_rect(cx - av_sz * 0.5, cy - av_sz * 0.5, av_sz, av_sz, p.is_observer and { 52, 56, 68, 255 } or p.color)
  draw_outline(cx - av_sz * 0.5, cy - av_sz * 0.5, av_sz, av_sz, { 255, 255, 255, 40 })

  local af = (av_sz >= 72 * SCALE) and bf or style.font
  local init_txt = p.initials
  renderer.draw_text(af, init_txt,
    cx - af:get_width(init_txt) * 0.5,
    cy - af:get_height() * 0.5,
    C_FG)

  -- Live waveform bars below avatar (when active or enough room)
  if not compact and th >= 110 * SCALE then
    local wy = cy + av_sz * 0.5 + 16 * SCALE
    if p.speaking then
      self:_draw_waveform(cx, wy, 9, math.max(3, math.floor(3 * SCALE)), math.max(2, math.floor(3 * SCALE)), 18 * SCALE, p.level, C_SPEAKING, now_t, true)
    elseif p.thinking then
      self:_draw_waveform(cx, wy, 5, math.max(3, math.floor(3 * SCALE)), math.max(2, math.floor(4 * SCALE)), 10 * SCALE, 0.5, C_THINKING, now_t, true)
    elseif p.is_self and not p.muted then
      self:_draw_waveform(cx, wy, 7, math.max(2, math.floor(2 * SCALE)), math.max(2, math.floor(3 * SCALE)), 12 * SCALE, p.level, { 112, 214, 255, 190 }, now_t, p.level > 0.08)
    end
  end

  -- Top-left status badge (Observer / Thinking / Speaking)
  if not compact and (p.is_observer or p.thinking) then
    local btxt = p.is_observer and "OBSERVER" or "THINKING..."
    local bcol = p.is_observer and C_MUTED or C_THINKING
    local bw = sf:get_width(btxt) + 12 * SCALE
    local bh = sf:get_height() + 4 * SCALE
    draw_corner_badge(tx + 10 * SCALE, ty + 10 * SCALE, bw, bh, C_NAME_BG, bcol)
    renderer.draw_text(sf, btxt, tx + 16 * SCALE, ty + 12 * SCALE, bcol)
  end

  -- Bottom-left Zoom-style Nameplate Pill
  local nm_font = compact and sf or style.font
  local state_dot_c = p.speaking and C_SPEAKING or (p.muted and C_LIVE_RED or (p.thinking and C_THINKING or C_DIM))
  local nm_h = nm_font:get_height() + 6 * SCALE
  local max_nm_w = math.max(40 * SCALE, tw - 24 * SCALE)
  local label = p.name
  if not compact and p.role ~= "" and p.role ~= p.name and tw >= 220 * SCALE then
    label = p.name .. " · " .. p.role
  end
  local dot_sz = math.floor(6 * SCALE)
  local txt_max = math.max(20 * SCALE, max_nm_w - dot_sz - 18 * SCALE)
  local disp_lbl = truncate(nm_font, label, txt_max)
  local nm_w = dot_sz + 18 * SCALE + nm_font:get_width(disp_lbl)
  local nx = tx + 8 * SCALE
  local ny = ty + th - nm_h - 8 * SCALE
  renderer.draw_rect(nx, ny, nm_w, nm_h, C_NAME_BG)
  renderer.draw_rect(nx + 7 * SCALE, ny + (nm_h - dot_sz) * 0.5, dot_sz, dot_sz, state_dot_c)
  renderer.draw_text(nm_font, disp_lbl, nx + 7 * SCALE + dot_sz + 6 * SCALE, ny + 3 * SCALE, C_FG)
end

function InterviewRoom:_draw_ended(x, y, w, h)
  local bf = style.big_font or style.font
  local sf = style.small_font or style.font
  local cx = x + w * 0.5
  local cy = y + h * 0.5
  local cw = math.min(w - 40 * SCALE, 440 * SCALE)
  local ch = 220 * SCALE
  local rx, ry = cx - cw * 0.5, cy - ch * 0.5
  renderer.draw_rect(rx, ry, cw, ch, C_TILE)
  draw_outline(rx, ry, cw, ch, C_BORDER)

  local title = "Interview Meeting Ended"
  renderer.draw_text(bf, title, cx - bf:get_width(title) * 0.5, ry + 34 * SCALE, C_FG)
  local meta = string.format("Duration: %s  ·  Questions: %d", fmt_clock(self.ended_elapsed), self.ended_questions or 0)
  renderer.draw_text(style.font, meta, cx - style.font:get_width(meta) * 0.5, ry + 78 * SCALE, C_MUTED)
  local hint = "Your Review Synthesizer report is compiling in the AI Sidebar."
  local hdisp = truncate(sf, hint, cw - 36 * SCALE)
  renderer.draw_text(sf, hdisp, cx - sf:get_width(hdisp) * 0.5, ry + 112 * SCALE, C_DIM)

  local bw = 148 * SCALE
  local bh = 34 * SCALE
  local gap = 12 * SCALE
  local bx1 = cx - bw - gap * 0.5
  local bx2 = cx + gap * 0.5
  local by = ry + ch - bh - 30 * SCALE

  local h1 = (self.hover_id == "view_report")
  renderer.draw_rect(bx1, by, bw, bh, h1 and C_SPEAKING or C_BTN_ON)
  draw_outline(bx1, by, bw, bh, C_SPEAKING)
  local l1 = "View Report"
  renderer.draw_text(style.font, l1, bx1 + (bw - style.font:get_width(l1)) * 0.5, by + (bh - style.font:get_height()) * 0.5, h1 and { 15, 22, 18, 255 } or C_FG)
  self.btn_rects["view_report"] = { x = bx1, y = by, w = bw, h = bh }

  local h2 = (self.hover_id == "close_room")
  renderer.draw_rect(bx2, by, bw, bh, h2 and C_BTN_HV or C_BTN)
  draw_outline(bx2, by, bw, bh, C_BORDER)
  local l2 = "Close Tab"
  renderer.draw_text(style.font, l2, bx2 + (bw - style.font:get_width(l2)) * 0.5, by + (bh - style.font:get_height()) * 0.5, C_FG)
  self.btn_rects["close_room"] = { x = bx2, y = by, w = bw, h = bh }
end

function InterviewRoom:_draw_transcript_drawer(dx, dy, dw, dh)
  local sf = style.small_font or style.font
  renderer.draw_rect(dx, dy, dw, dh, C_TOPBAR)
  renderer.draw_rect(dx, dy, 1, dh, C_BORDER)
  local hdr_h = 36 * SCALE
  renderer.draw_rect(dx, dy, dw, hdr_h, C_DOCK)
  renderer.draw_rect(dx, dy + hdr_h - 1, dw, 1, C_BORDER)
  renderer.draw_text(style.font, "Transcript", dx + 12 * SCALE, dy + (hdr_h - style.font:get_height()) * 0.5, C_FG)

  local pad = 12 * SCALE
  local body_y = dy + hdr_h + 8 * SCALE
  local body_h = math.max(10, dh - hdr_h - 16 * SCALE)
  local inner_w = math.max(40, dw - pad * 2)
  local lh = sf:get_height() + 3 * SCALE

  local entries = {}
  local ag = self.ag
  if ag and ag.interview_responses then
    for i, r in ipairs(ag.interview_responses) do
      if r.q and r.q ~= "" then
        entries[#entries + 1] = { spk = "You", col = C_CYAN, text = r.q }
      end
      if r.a and r.a ~= "" then
        entries[#entries + 1] = { spk = r.speaker or "Interviewer", col = C_SPEAKING, text = r.a }
      end
    end
  end
  if #entries == 0 then
    renderer.draw_text(sf, "Transcript appears here as you talk.", dx + pad, body_y + 8 * SCALE, C_DIM)
    return
  end

  local total_h = 0
  local rendered = {}
  for _, e in ipairs(entries) do
    local lines = wrap_lines(sf, e.text, inner_w)
    rendered[#rendered + 1] = { spk = e.spk, col = e.col, lines = lines }
    total_h = total_h + sf:get_height() + 2 * SCALE + (#lines * lh) + 12 * SCALE
  end
  self.transcript_max_scroll = math.max(0, total_h - body_h)
  local sc = math.max(0, math.min(self.transcript_max_scroll, self.transcript_scroll or 0))
  self.transcript_scroll = sc

  core.push_clip_rect(dx + 1, body_y, dw - 2, body_h)
  local cy = body_y - sc
  for _, blk in ipairs(rendered) do
    renderer.draw_text(sf, blk.spk, dx + pad, cy, blk.col)
    cy = cy + sf:get_height() + 2 * SCALE
    for _, ln in ipairs(blk.lines) do
      if cy + lh >= body_y and cy <= body_y + body_h then
        renderer.draw_text(sf, ln, dx + pad, cy, C_FG)
      end
      cy = cy + lh
    end
    cy = cy + 12 * SCALE
  end
  core.pop_clip_rect()
end

function InterviewRoom:_draw_minimized_strip(x, y, w, h, now)
  local ag = self.ag
  local sf = style.small_font or style.font
  local ifont = style.icon_font or style.font
  local pad = math.floor(8 * SCALE)

  -- Left hairline separator between code editor and Google Meet strip
  renderer.draw_rect(x, y, 1, h, C_BORDER)

  -- Compact ended state inside strip
  if self.ended or not (ag and ag.interview_active) then
    local cx = x + w * 0.5
    local cy = y + h * 0.5
    local t1 = "Ended"
    renderer.draw_text(style.font, t1, cx - style.font:get_width(t1) * 0.5, cy - 64 * SCALE, C_FG)
    local meta = string.format("%s · %d Qs", fmt_clock(self.ended_elapsed), self.ended_questions or 0)
    renderer.draw_text(sf, meta, cx - sf:get_width(meta) * 0.5, cy - 38 * SCALE, C_MUTED)
    local bw = math.max(80, w - pad * 4)
    local bh = math.floor(30 * SCALE)
    local bx = x + (w - bw) * 0.5
    local by1 = cy - 4 * SCALE
    local h1 = (self.hover_id == "view_report")
    renderer.draw_rect(bx, by1, bw, bh, h1 and C_SPEAKING or C_BTN_ON)
    draw_outline(bx, by1, bw, bh, C_SPEAKING)
    local l1 = "View Report"
    renderer.draw_text(sf, l1, bx + (bw - sf:get_width(l1)) * 0.5, by1 + (bh - sf:get_height()) * 0.5, h1 and { 15, 22, 18, 255 } or C_FG)
    self.btn_rects["view_report"] = { x = bx, y = by1, w = bw, h = bh }

    local by2 = by1 + bh + 8 * SCALE
    local h2 = (self.hover_id == "close_room")
    renderer.draw_rect(bx, by2, bw, bh, h2 and C_BTN_HV or C_BTN)
    draw_outline(bx, by2, bw, bh, C_BORDER)
    local l2 = "Close"
    renderer.draw_text(sf, l2, bx + (bw - sf:get_width(l2)) * 0.5, by2 + (bh - sf:get_height()) * 0.5, C_FG)
    self.btn_rects["close_room"] = { x = bx, y = by2, w = bw, h = bh }
    return
  end

  -- 1. Compact Header (LIVE badge + timer + Expand button)
  local top_h = math.floor(36 * SCALE)
  renderer.draw_rect(x + 1, y, w - 1, top_h, C_TOPBAR)
  renderer.draw_rect(x + 1, y + top_h - 1, w - 1, 1, C_BORDER)

  local pulse = (math.sin(now * 4.0) + 1.0) * 0.5
  local dot_sz = math.floor(7 * SCALE)
  renderer.draw_rect(x + pad, y + (top_h - dot_sz) * 0.5, dot_sz, dot_sz,
    { C_LIVE_RED[1], C_LIVE_RED[2], C_LIVE_RED[3], math.floor(150 + 105 * pulse) })
  local elapsed = now - (ag.interview_start_time or now)
  local t_lbl = "LIVE " .. fmt_clock(elapsed)
  renderer.draw_text(sf, t_lbl, x + pad + dot_sz + 5 * SCALE, y + (top_h - sf:get_height()) * 0.5, C_FG)

  local ex_sz = math.floor(24 * SCALE)
  local ex_x = x + w - pad - ex_sz
  local ex_y = y + (top_h - ex_sz) * 0.5
  local ehv = (self.hover_id == "expand_top")
  renderer.draw_rect(ex_x, ex_y, ex_sz, ex_sz, ehv and C_BTN_HV or C_BTN)
  draw_outline(ex_x, ex_y, ex_sz, ex_sz, ehv and C_FG or C_BORDER)
  local eico = "\u{f065}" -- expand icon
  renderer.draw_text(ifont, eico, ex_x + (ex_sz - ifont:get_width(eico)) * 0.5, ex_y + (ex_sz - ifont:get_height()) * 0.5, C_FG)
  self.btn_rects["expand_top"] = { x = ex_x, y = ex_y, w = ex_sz, h = ex_sz }

  -- 2. Live Sandbox Sync pill directly under header
  local sync_y = y + top_h + 6 * SCALE
  local sync_h = math.floor(20 * SCALE)
  local sync_w = math.max(60, w - pad * 2)
  local changed_age = ag._interview_editor_changed_at and (now - ag._interview_editor_changed_at) or 999
  local is_editing = (changed_age < 3.0)
  local s_col = self.lc_loading and C_CYAN
    or ((self._tutor_board_updated_at and (now - self._tutor_board_updated_at) < 8.0) and C_CYAN)
    or (is_editing and C_THINKING or C_SPEAKING)
  local s_lbl
  if self.lc_loading then
    s_lbl = "Loading LeetCode..."
  elseif self._tutor_board_updated_at and (now - self._tutor_board_updated_at) < 8.0 then
    s_lbl = "Tutor Board (" .. tostring(self._tutor_board_ext or ".txt") .. ")"
  elseif self.active_lc and self.active_lc.title then
    s_lbl = string.format("LC #%s · %s", tostring(self.active_lc.question_id or "?"), tostring(self.active_lc.title))
  else
    s_lbl = is_editing and "Editing · Live" or "Sandbox · Synced"
    if self._sandbox_ext then s_lbl = s_lbl .. " (" .. self._sandbox_ext .. ")" end
  end
  renderer.draw_rect(x + pad, sync_y, sync_w, sync_h, { 22, 26, 34, 255 })
  draw_outline(x + pad, sync_y, sync_w, sync_h, s_col)
  local sdot = math.floor(5 * SCALE)
  renderer.draw_rect(x + pad + 6 * SCALE, sync_y + (sync_h - sdot) * 0.5, sdot, sdot, s_col)
  renderer.draw_text(sf, truncate(sf, s_lbl, sync_w - 20 * SCALE), x + pad + 15 * SCALE, sync_y + (sync_h - sf:get_height()) * 0.5, s_col)

  -- 3. Bottom Strip Dock (compact controls + prominent red END INTERVIEW button)
  local end_h = math.floor(32 * SCALE)
  local icon_row_h = math.floor(34 * SCALE)
  local dock_pad = math.floor(7 * SCALE)
  local dock_h = dock_pad * 3 + icon_row_h + end_h
  local dock_y = y + h - dock_h
  renderer.draw_rect(x + 1, dock_y, w - 1, dock_h, C_DOCK)
  renderer.draw_rect(x + 1, dock_y, w - 1, 1, C_BORDER)

  local mic_on = (ag.voice_active == true)
  local tts_on = (config.ai_sidebar and config.ai_sidebar.voice_tts == true)
  local row_btns = {
    { id = "mic",     icon = mic_on and "\u{f130}" or "\u{f131}", bg = mic_on and C_BTN_ON or C_BTN_MUTED },
    { id = "speaker", icon = tts_on and "\u{f028}" or "\u{f026}", bg = tts_on and C_BTN_ON or C_BTN },
    { id = "type",    icon = "\u{f11c}",                          bg = self.show_type_bar and C_BTN_ON or C_BTN },
    { id = "expand",  icon = "\u{f065}",                          bg = C_BTN },
  }
  local gap = math.floor(5 * SCALE)
  local rbw = math.floor((w - pad * 2 - gap * (#row_btns - 1)) / #row_btns)
  local rbx = x + pad
  local rby = dock_y + dock_pad
  for _, b in ipairs(row_btns) do
    local hov = (self.hover_id == b.id)
    renderer.draw_rect(rbx, rby, rbw, icon_row_h, hov and C_BTN_HV or b.bg)
    draw_outline(rbx, rby, rbw, icon_row_h, hov and C_FG or { 255, 255, 255, 28 })
    renderer.draw_text(ifont, b.icon, rbx + (rbw - ifont:get_width(b.icon)) * 0.5, rby + (icon_row_h - ifont:get_height()) * 0.5, C_FG)
    self.btn_rects[b.id] = { x = rbx, y = rby, w = rbw, h = icon_row_h }
    rbx = rbx + rbw + gap
  end

  local end_y = rby + icon_row_h + dock_pad
  local end_w = w - pad * 2
  local end_hv = (self.hover_id == "end")
  renderer.draw_rect(x + pad, end_y, end_w, end_h, end_hv and C_END_HV or C_END_BG)
  draw_outline(x + pad, end_y, end_w, end_h, end_hv and C_FG or { 255, 160, 155, 90 })
  local end_lbl = "End Interview"
  renderer.draw_text(style.font, end_lbl, x + pad + (end_w - style.font:get_width(end_lbl)) * 0.5, end_y + (end_h - style.font:get_height()) * 0.5, C_FG)
  self.btn_rects["end"] = { x = x + pad, y = end_y, w = end_w, h = end_h }

  -- Optional inline Type bar above strip dock
  local cur_bottom = dock_y
  if self.show_type_bar then
    local th = math.floor(32 * SCALE)
    local ty = cur_bottom - th
    renderer.draw_rect(x + 1, ty, w - 1, th, C_TOPBAR)
    renderer.draw_rect(x + 1, ty, w - 1, 1, C_BORDER)
    local sw = math.floor(40 * SCALE)
    local iw = math.max(50, w - pad * 2 - sw - 4 * SCALE)
    renderer.draw_rect(x + pad, ty + 4 * SCALE, iw, th - 8 * SCALE, C_TILE)
    draw_outline(x + pad, ty + 4 * SCALE, iw, th - 8 * SCALE, C_SPEAKING)
    local show_t = (self.typed_input ~= "") and self.typed_input or "Type..."
    renderer.draw_text(sf, truncate(sf, show_t, iw - 10 * SCALE), x + pad + 5 * SCALE, ty + (th - sf:get_height()) * 0.5, (self.typed_input ~= "") and C_FG or C_DIM)
    local sx = x + pad + iw + 4 * SCALE
    renderer.draw_rect(sx, ty + 4 * SCALE, sw, th - 8 * SCALE, (self.hover_id == "send_typed") and C_SPEAKING or C_BTN_ON)
    renderer.draw_text(sf, "Send", sx + (sw - sf:get_width("Send")) * 0.5, ty + (th - sf:get_height()) * 0.5, C_FG)
    self.btn_rects["send_typed"] = { x = sx, y = ty + 4 * SCALE, w = sw, h = th - 8 * SCALE }
    cur_bottom = ty
  end

  -- Compact Stall pill inside strip (if active)
  local stall_info = ag._get_stall_info and ag:_get_stall_info(now) or nil
  if stall_info then
    local sh = math.floor(22 * SCALE)
    local sy = cur_bottom - sh - 6 * SCALE
    local ac = stall_info.is_stall and C_THINKING or { 112, 165, 255, 255 }
    renderer.draw_rect(x + pad, sy, w - pad * 2, sh, stall_info.is_stall and C_AMBER_BG or C_TOPBAR)
    draw_outline(x + pad, sy, w - pad * 2, sh, ac)
    local sl = truncate(sf, stall_info.label, w - pad * 2 - 12 * SCALE)
    renderer.draw_text(sf, sl, x + pad + 6 * SCALE, sy + (sh - sf:get_height()) * 0.5, stall_info.is_stall and C_THINKING or C_FG)
    cur_bottom = sy
  end

  -- Compact CC caption card above dock
  if self.show_captions then
    local cap_spk, cap_txt = self:_current_caption()
    if cap_txt and cap_txt:match("%S") then
      local c_lines = wrap_lines(sf, cap_spk .. ": " .. cap_txt, w - pad * 2 - 12 * SCALE, 3)
      local c_lh = sf:get_height() + 2 * SCALE
      local c_h = #c_lines * c_lh + 10 * SCALE
      local c_y = cur_bottom - c_h - 6 * SCALE
      renderer.draw_rect(x + pad, c_y, w - pad * 2, c_h, C_CAPTION_BG)
      draw_outline(x + pad, c_y, w - pad * 2, c_h, { 255, 255, 255, 34 })
      local ly = c_y + 5 * SCALE
      local ccol = (cap_spk == "You") and C_CYAN or C_FG
      for _, ln in ipairs(c_lines) do
        renderer.draw_text(sf, ln, x + pad + 6 * SCALE, ly, ccol)
        ly = ly + c_lh
      end
      cur_bottom = c_y
    end
  end

  -- 4. Single Vertical Column of Participant Tiles
  local col_y = sync_y + sync_h + 8 * SCALE
  local col_h = math.max(60, cur_bottom - col_y - 6 * SCALE)
  local parts = self:_build_participants()
  local n = #parts
  local tgap = math.floor(6 * SCALE)
  local max_tile_h = math.floor(118 * SCALE)
  local th = math.max(math.floor(48 * SCALE), math.min(max_tile_h, math.floor((col_h - tgap * math.max(0, n - 1)) / math.max(1, n))))
  local tw = w - pad * 2
  local ty = col_y
  for i, p in ipairs(parts) do
    if ty + 32 * SCALE > cur_bottom then break end
    local actual_th = math.min(th, cur_bottom - ty - 2)
    self:_draw_tile(p, x + pad, ty, tw, actual_th, now, true)
    self.tile_rects[i] = { x = x + pad, y = ty, w = tw, h = actual_th, idx = i }
    ty = ty + actual_th + tgap
  end
end

function InterviewRoom:draw()
  self:draw_background(C_CANVAS)
  local x, y = self.position.x, self.position.y
  local w, h = self.size.x, self.size.y
  local now = system.get_time()
  local sf = style.small_font or style.font
  local ifont = style.icon_font or style.font
  self.btn_rects = {}
  self.tile_rects = {}
  self.stall_rects = {}

  if self.minimized then
    self:_draw_minimized_strip(x, y, w, h, now)
    return
  end

  if self.ended or not (self.ag and self.ag.interview_active) then
    self:_draw_ended(x, y, w, h)
    return
  end

  local ag = self.ag
  local cfg = ag.interview_config or {}
  local is_team = config.ai_sidebar and config.ai_sidebar.use_teams_for_interview == true

  -- 1. Top Meeting Header Bar
  local top_h = math.floor(40 * SCALE)
  renderer.draw_rect(x, y, w, top_h, C_TOPBAR)
  renderer.draw_rect(x, y + top_h - 1, w, 1, C_BORDER)

  local pulse = (math.sin(now * 4.0) + 1.0) * 0.5
  local live_x = x + 14 * SCALE
  local live_w = math.floor(54 * SCALE)
  local live_h = math.floor(20 * SCALE)
  local live_y = y + (top_h - live_h) * 0.5
  renderer.draw_rect(live_x, live_y, live_w, live_h, { 88, 28, 28, 255 })
  draw_outline(live_x, live_y, live_w, live_h, C_LIVE_RED)
  renderer.draw_rect(live_x + 7 * SCALE, live_y + 6 * SCALE, 8 * SCALE, 8 * SCALE,
    { C_LIVE_RED[1], C_LIVE_RED[2], C_LIVE_RED[3], math.floor(160 + 95 * pulse) })
  renderer.draw_text(sf, "LIVE", live_x + 19 * SCALE, live_y + (live_h - sf:get_height()) * 0.5, C_FG)

  local title_x = live_x + live_w + 12 * SCALE
  local mode_txt = is_team and "Panel Interview" or "Interview Meeting"
  local type_txt = tostring(cfg.interview_type or "mixed")
  type_txt = type_txt:sub(1, 1):upper() .. type_txt:sub(2)
  local diff_txt = tostring(cfg.difficulty or "medium")
  diff_txt = diff_txt:sub(1, 1):upper() .. diff_txt:sub(2)
  local title_full = string.format("%s  ·  %s  ·  %s", mode_txt, type_txt, diff_txt)
  if cfg.no_resume and cfg.teacher_mode then
    title_full = title_full .. "  ·  TEACHER"
  end

  -- Timer pill (right side of header)
  local elapsed = now - (ag.interview_start_time or now)
  local dur_min = tonumber(cfg.duration_minutes) or 30
  local dur_sec = dur_min * 60
  local t_lbl = fmt_clock(elapsed) .. " / " .. fmt_clock(dur_sec)
  local t_col = (elapsed >= dur_sec) and C_LIVE_RED or ((elapsed >= dur_sec * 0.8) and C_THINKING or C_MUTED)
  local t_w = sf:get_width(t_lbl) + 18 * SCALE
  local t_x = x + w - 14 * SCALE - t_w
  draw_corner_badge(t_x, live_y, t_w, live_h, C_BTN, C_BORDER)
  renderer.draw_text(sf, t_lbl, t_x + 9 * SCALE, live_y + (live_h - sf:get_height()) * 0.5, t_col)

  local title_disp = truncate(style.font, title_full, math.max(40, t_x - title_x - 12 * SCALE))
  renderer.draw_text(style.font, title_disp, title_x, y + (top_h - style.font:get_height()) * 0.5, C_FG)

  -- 2. Bottom Zoom-Style Control Dock
  local dock_h = math.floor(62 * SCALE)
  local dock_y = y + h - dock_h
  renderer.draw_rect(x, dock_y, w, dock_h, C_DOCK)
  renderer.draw_rect(x, dock_y, w, 1, C_BORDER)

  -- Optional inline Type Reply bar directly above dock
  local type_h = 0
  if self.show_type_bar then
    type_h = math.floor(38 * SCALE)
    local ty = dock_y - type_h
    renderer.draw_rect(x, ty, w, type_h, C_TOPBAR)
    renderer.draw_rect(x, ty, w, 1, C_BORDER)
    local inp_x = x + 16 * SCALE
    local send_w = 70 * SCALE
    local inp_w = math.max(80, w - 32 * SCALE - send_w - 8 * SCALE)
    renderer.draw_rect(inp_x, ty + 6 * SCALE, inp_w, type_h - 12 * SCALE, C_TILE)
    draw_outline(inp_x, ty + 6 * SCALE, inp_w, type_h - 12 * SCALE, C_SPEAKING)
    local show_t = (self.typed_input ~= "") and self.typed_input or "Type your answer and press Enter..."
    local t_c = (self.typed_input ~= "") and C_FG or C_DIM
    local caret = (self.typed_input ~= "" and math.floor(now * 2) % 2 == 0) and "|" or ""
    renderer.draw_text(style.font, truncate(style.font, show_t .. caret, inp_w - 16 * SCALE), inp_x + 8 * SCALE, ty + (type_h - style.font:get_height()) * 0.5, t_c)
    local sx = inp_x + inp_w + 8 * SCALE
    local shv = (self.hover_id == "send_typed")
    renderer.draw_rect(sx, ty + 6 * SCALE, send_w, type_h - 12 * SCALE, shv and C_SPEAKING or C_BTN_ON)
    renderer.draw_text(sf, "Send", sx + (send_w - sf:get_width("Send")) * 0.5, ty + (type_h - sf:get_height()) * 0.5, shv and { 15, 22, 18, 255 } or C_FG)
    self.btn_rects["send_typed"] = { x = sx, y = ty + 6 * SCALE, w = send_w, h = type_h - 12 * SCALE }
  end

  -- Optional Transcript Drawer on right side of stage
  local drawer_w = self.show_transcript and math.min(math.floor(w * 0.32), math.floor(320 * SCALE)) or 0
  local stage_x = x
  local stage_y = y + top_h
  local stage_w = math.max(120, w - drawer_w)
  local stage_h = math.max(120, dock_y - type_h - stage_y)

  if drawer_w > 0 then
    self:_draw_transcript_drawer(x + stage_w, stage_y, drawer_w, stage_h)
  end

  -- 3. Smooth Scoped Stall Banner inside stage (reuses AGView:_get_stall_info)
  local bottom_used = 0
  local stall_info = ag._get_stall_info and ag:_get_stall_info(now) or nil
  if stall_info then
    local sb_h = math.floor(28 * SCALE)
    local sb_w = math.min(stage_w - 32 * SCALE, 540 * SCALE)
    local sb_x = stage_x + (stage_w - sb_w) * 0.5
    local sb_y = stage_y + stage_h - sb_h - 12 * SCALE
    bottom_used = sb_h + 18 * SCALE
    local ac = stall_info.is_stall and C_THINKING or { 112, 165, 255, 255 }
    renderer.draw_rect(sb_x, sb_y, sb_w, sb_h, stall_info.is_stall and C_AMBER_BG or C_TOPBAR)
    draw_outline(sb_x, sb_y, sb_w, sb_h, ac)
    local bar_w = math.floor(sb_w * 0.32)
    local cyc = (now % 1.45) / 1.45
    local eased = (cyc < 0.5) and (4 * cyc * cyc * cyc) or (1 - ((-2 * cyc + 2) ^ 3) / 2)
    core.push_clip_rect(sb_x, sb_y, sb_w, 2)
    renderer.draw_rect(sb_x - bar_w + (sb_w + bar_w) * eased, sb_y, bar_w, 2, ac)
    core.pop_clip_rect()

    local bx = sb_x + sb_w - 8 * SCALE
    for ai = #(stall_info.actions or {}), 1, -1 do
      local act = stall_info.actions[ai]
      local abw = sf:get_width(act.label) + 14 * SCALE
      local abh = 18 * SCALE
      bx = bx - abw
      local aby = sb_y + (sb_h - abh) * 0.5
      local hov = (self.hover_id == "stall_" .. act.id)
      renderer.draw_rect(bx, aby, abw, abh, hov and C_BTN_HV or C_BTN)
      draw_outline(bx, aby, abw, abh, hov and ac or C_BORDER)
      renderer.draw_text(sf, act.label, bx + 7 * SCALE, aby + (abh - sf:get_height()) * 0.5, hov and ac or C_FG)
      self.stall_rects[act.id] = { x = bx, y = aby, w = abw, h = abh }
      bx = bx - 6 * SCALE
    end
    local lbl = truncate(sf, stall_info.label, math.max(30, bx - sb_x - 16 * SCALE))
    renderer.draw_text(sf, lbl, sb_x + 12 * SCALE, sb_y + (sb_h - sf:get_height()) * 0.5, stall_info.is_stall and C_THINKING or C_FG)
  end

  -- 4. Live Synchronized Closed-Caption Bar (WordBoundary-accurate!)
  if self.show_captions then
    local cap_spk, cap_txt = self:_current_caption()
    if cap_txt and cap_txt:match("%S") then
      local cap_max_w = math.min(stage_w - 40 * SCALE, 760 * SCALE)
      local cap_lines = wrap_lines(style.font, cap_spk .. ": " .. cap_txt, cap_max_w - 28 * SCALE, 2)
      local cap_lh = style.font:get_height() + 4 * SCALE
      local cap_h = #cap_lines * cap_lh + 12 * SCALE
      local cap_x = stage_x + (stage_w - cap_max_w) * 0.5
      local cap_y = stage_y + stage_h - bottom_used - cap_h - 10 * SCALE
      renderer.draw_rect(cap_x, cap_y, cap_max_w, cap_h, C_CAPTION_BG)
      draw_outline(cap_x, cap_y, cap_max_w, cap_h, { 255, 255, 255, 36 })
      local ly = cap_y + 6 * SCALE
      for li, ln in ipairs(cap_lines) do
        local col = (cap_spk == "You") and C_CYAN or C_FG
        renderer.draw_text(style.font, ln, cap_x + (cap_max_w - style.font:get_width(ln)) * 0.5, ly, col)
        ly = ly + cap_lh
      end
      bottom_used = bottom_used + cap_h + 14 * SCALE
    end
  end

  -- 5. Video Participant Grid / Active Speaker Stage
  local pad = math.floor(14 * SCALE)
  local gx = stage_x + pad
  local gy = stage_y + pad
  local gw = math.max(80, stage_w - pad * 2)
  local gh = math.max(80, stage_h - pad * 2 - bottom_used)
  local parts = self:_build_participants()

  if #parts == 2 and self.layout_mode == "speaker" then
    -- Single-interview Spotlight + floating "You" PiP corner tile
    self:_draw_tile(parts[1], gx, gy, gw, gh, now, false)
    self.tile_rects[1] = { x = gx, y = gy, w = gw, h = gh, idx = 1 }
    local pip_w = math.min(math.floor(gw * 0.24), math.floor(210 * SCALE))
    local pip_h = math.min(math.floor(gh * 0.28), math.floor(130 * SCALE))
    local pip_x = gx + gw - pip_w - 12 * SCALE
    local pip_y = gy + 12 * SCALE
    self:_draw_tile(parts[2], pip_x, pip_y, pip_w, pip_h, now, true)
    self.tile_rects[2] = { x = pip_x, y = pip_y, w = pip_w, h = pip_h, idx = 2 }
  elseif self.layout_mode == "speaker" and #parts > 2 then
    -- Team Speaker Spotlight + top filmstrip thumbnails
    local strip_h = math.min(math.floor(gh * 0.22), math.floor(96 * SCALE))
    local others = {}
    local spot = self.spotlight_idx
    if not spot or not parts[spot] then
      spot = 1
      for i, p in ipairs(parts) do
        if p.speaking or p.is_cur then spot = i; break end
      end
    end
    for i, p in ipairs(parts) do
      if i ~= spot then others[#others + 1] = { idx = i, p = p } end
    end
    local gap = 8 * SCALE
    local tw = math.floor((gw - gap * math.max(0, #others - 1)) / math.max(1, #others))
    for k, it in ipairs(others) do
      local tx = gx + (k - 1) * (tw + gap)
      self:_draw_tile(it.p, tx, gy, tw, strip_h, now, true)
      self.tile_rects[it.idx] = { x = tx, y = gy, w = tw, h = strip_h, idx = it.idx }
    end
    local my = gy + strip_h + gap
    local mh = math.max(60, gh - strip_h - gap)
    self:_draw_tile(parts[spot], gx, my, gw, mh, now, false)
    self.tile_rects[spot] = { x = gx, y = my, w = gw, h = mh, idx = spot }
  else
    -- Responsive Gallery Grid (2 cols side-by-side for single, 2x2 / 3x2 for team)
    local n = #parts
    local cols = (n <= 2) and ((gw >= 420 * SCALE) and 2 or 1) or ((n <= 4) and 2 or 3)
    local rows = math.ceil(n / cols)
    local gap = 10 * SCALE
    local tw = math.floor((gw - gap * (cols - 1)) / cols)
    local th = math.floor((gh - gap * (rows - 1)) / rows)
    for i, p in ipairs(parts) do
      local r = math.floor((i - 1) / cols)
      local c = (i - 1) % cols
      local tx = gx + c * (tw + gap)
      local ty = gy + r * (th + gap)
      self:_draw_tile(p, tx, ty, tw, th, now, false)
      self.tile_rects[i] = { x = tx, y = ty, w = tw, h = th, idx = i }
    end
  end

  -- 6. Draw Control Dock Buttons (centered)
  local mic_on = (ag.voice_active == true)
  local tts_on = (config.ai_sidebar and config.ai_sidebar.voice_tts == true)
  local btns = {
    { id = "mic",        icon = mic_on and "\u{f130}" or "\u{f131}", label = mic_on and "Mute" or "Unmute",     bg = mic_on and C_BTN_ON or C_BTN_MUTED, fg = C_FG },
    { id = "speaker",    icon = tts_on and "\u{f028}" or "\u{f026}", label = tts_on and "Audio" or "Muted",     bg = tts_on and C_BTN_ON or C_BTN,       fg = C_FG },
    { id = "cc",         icon = "\u{f20a}",                          label = self.show_captions and "CC On" or "CC", bg = self.show_captions and C_BTN_ON or C_BTN, fg = C_FG },
    { id = "type",       icon = "\u{f11c}",                          label = "Type",                            bg = self.show_type_bar and C_BTN_ON or C_BTN, fg = C_FG },
    { id = "code",       icon = "\u{f121}",                          label = "Code",                            bg = C_BTN, fg = C_FG },
    { id = "layout",     icon = "\u{f009}",                          label = (self.layout_mode == "gallery") and "Speaker" or "Gallery", bg = C_BTN, fg = C_FG },
    { id = "transcript", icon = "\u{f03a}",                          label = "Chat",                            bg = self.show_transcript and C_BTN_ON or C_BTN, fg = C_FG },
    { id = "end",        icon = "\u{f011}",                          label = "End",                             bg = C_END_BG, hover_bg = C_END_HV, fg = C_FG },
  }
  local compact_dock = (w < 620 * SCALE)
  local bgap = math.floor(8 * SCALE)
  local max_bw = compact_dock and math.floor(46 * SCALE) or math.floor(68 * SCALE)
  local bw = math.min(max_bw, math.max(math.floor(30 * SCALE), math.floor((w - 24 * SCALE - bgap * (#btns - 1)) / math.max(1, #btns))))
  local bh = math.floor(42 * SCALE)
  local total_bw = #btns * bw + (#btns - 1) * bgap
  local bx = x + (w - total_bw) * 0.5
  local by = dock_y + (dock_h - bh) * 0.5
  for _, b in ipairs(btns) do
    local hov = (self.hover_id == b.id)
    local fill = hov and (b.hover_bg or C_BTN_HV) or b.bg
    renderer.draw_rect(bx, by, bw, bh, fill)
    draw_outline(bx, by, bw, bh, hov and C_FG or { 255, 255, 255, 28 })
    if compact_dock then
      renderer.draw_text(ifont, b.icon, bx + (bw - ifont:get_width(b.icon)) * 0.5, by + (bh - ifont:get_height()) * 0.5, b.fg)
    else
      renderer.draw_text(ifont, b.icon, bx + (bw - ifont:get_width(b.icon)) * 0.5, by + 6 * SCALE, b.fg)
      renderer.draw_text(sf, b.label, bx + (bw - sf:get_width(b.label)) * 0.5, by + bh - sf:get_height() - 4 * SCALE, C_FG)
    end
    self.btn_rects[b.id] = { x = bx, y = by, w = bw, h = bh }
    bx = bx + bw + bgap
  end
end

function InterviewRoom:on_mouse_moved(mx, my, dx, dy)
  InterviewRoom.super.on_mouse_moved(self, mx, my, dx, dy)
  local prev = self.hover_id
  self.hover_id = nil
  local hand = false
  for id, r in pairs(self.btn_rects) do
    if point_in(r, mx, my) then self.hover_id = id; hand = true; break end
  end
  if not self.hover_id then
    for sid, r in pairs(self.stall_rects) do
      if point_in(r, mx, my) then self.hover_id = "stall_" .. sid; hand = true; break end
    end
  end
  if not self.hover_id then
    for _, r in pairs(self.tile_rects) do
      if point_in(r, mx, my) then hand = true; break end
    end
  end
  if point_in({ x = self.position.x, y = self.position.y, w = self.size.x, h = self.size.y }, mx, my) then
    core.request_cursor(hand and "hand" or "arrow")
  end
  if self.hover_id ~= prev then core.redraw = true end
end

function InterviewRoom:on_mouse_pressed(button, mx, my, clicks)
  if InterviewRoom.super.on_mouse_pressed(self, button, mx, my, clicks) then return true end
  if button ~= "left" then return false end
  local ag = self.ag

  for sid, r in pairs(self.stall_rects) do
    if point_in(r, mx, my) then
      if ag and ag._handle_stall_action then ag:_handle_stall_action(sid) end
      return true
    end
  end

  for id, r in pairs(self.btn_rects) do
    if point_in(r, mx, my) then
      if id == "mic" and ag then
        ag:toggle_voice()
      elseif id == "speaker" and ag then
        ag:toggle_voice_tts()
      elseif id == "cc" then
        self.show_captions = not self.show_captions
      elseif id == "type" then
        self.show_type_bar = not self.show_type_bar
      elseif id == "code" then
        self:enter_coding_mode()
      elseif id == "expand" or id == "expand_top" then
        self:exit_coding_mode()
      elseif id == "layout" then
        self.layout_mode = (self.layout_mode == "gallery") and "speaker" or "gallery"
      elseif id == "transcript" then
        self.show_transcript = not self.show_transcript
      elseif id == "send_typed" then
        self:_submit_typed_reply()
      elseif id == "end" and ag then
        local elapsed = system.get_time() - (ag.interview_start_time or system.get_time())
        local qs = ag.interview_questions_asked or 0
        self:on_ended(elapsed, qs)
        ag:_end_interview()
      elseif id == "view_report" then
        if ag then
          if self.minimized then
            pcall(function() self:exit_coding_mode() end)
          end
          ag._closing_after_slide = nil
          ag.show_interview_modal = false
          local ag_node = core.root_view.root_node:get_node_for_view(ag)
          local ai_is_open = ag_node and (ag_node.active_view == ag) and ag.visible
          if not ai_is_open then
            pcall(function() command.perform("antigravity:toggle") end)
            ag_node = core.root_view.root_node:get_node_for_view(ag)
          end
          if ag_node then
            ag_node:set_active_view(ag)
          end
          ag.visible = true
          if ag._last_interview_tab and ag.chats then
            for ci, ctab in ipairs(ag.chats) do
              if ctab == ag._last_interview_tab then
                ag.active_idx = ci
                ctab.scroll_to_bottom = true
                break
              end
            end
          end
          core.set_active_view(ag)
          core.log("[Interview] Opened AI Sidebar to view your interview report.")
        end
      elseif id == "close_room" then
        local node = core.root_view.root_node:get_node_for_view(self)
        if node then node:close_view(core.root_view.root_node, self) end
      end
      core.redraw = true
      return true
    end
  end

  -- Click any participant tile to spotlight it in Speaker View
  for _, r in pairs(self.tile_rects) do
    if point_in(r, mx, my) then
      self.spotlight_idx = r.idx
      self.layout_mode = "speaker"
      core.redraw = true
      return true
    end
  end
  return true
end

function InterviewRoom:on_mouse_wheel(y, x)
  if self.show_transcript then
    self.transcript_scroll = math.max(0, math.min(self.transcript_max_scroll or 0, (self.transcript_scroll or 0) - y * 36 * SCALE))
    core.redraw = true
    return true
  end
  return false
end

function InterviewRoom:on_text_input(text)
  if self.show_type_bar and not self.ended then
    self.typed_input = (self.typed_input or "") .. text
    core.redraw = true
    return true
  end
  return false
end

function InterviewRoom:on_key_pressed(k)
  if self.show_type_bar and not self.ended then
    if k == "escape" then
      self.show_type_bar = false
      core.redraw = true
      return true
    elseif k == "return" or k == "keypad enter" then
      self:_submit_typed_reply()
      return true
    elseif k == "backspace" then
      if #(self.typed_input or "") > 0 then
        self.typed_input = utf8_safe_sub(self.typed_input, 1, #self.typed_input - 1)
      end
      core.redraw = true
      return true
    end
  end
  return false
end

function M.open(ag_view)
  local existing = ag_view and ag_view._interview_room
  if existing then
    local node = core.root_view.root_node:get_node_for_view(existing)
    if node then
      existing:reset_for_active()
      node:set_active_view(existing)
      core.set_active_view(existing)
      core.redraw = true
      return existing
    end
  end
  local room = InterviewRoom(ag_view)
  if ag_view then ag_view._interview_room = room end
  local pnode = core.root_view:get_primary_node()
  pnode:add_view(room)
  pnode:set_active_view(room)
  core.set_active_view(room)
  core.redraw = true
  return room
end

M.InterviewRoom = InterviewRoom
return M
