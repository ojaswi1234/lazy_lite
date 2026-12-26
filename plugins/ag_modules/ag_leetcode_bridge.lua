-- plugins/ag_modules/ag_leetcode_bridge.lua
-- Zero-token-waste bridge between AI Interview Mode (DSA) and the existing LeetCode plugin
-- (local cached problem_tags.json / recent_oa_feed.json / company_tags.json + scripts/leetcode_api.py).
-- Lets the AI handpick real LeetCode / recent OA problems from a tiny 6-item shortlist (~70 tokens),
-- loads full problem statements + starter code into a .lc_meta-backed sandbox file so Alt+R / Alt+S
-- from leetcode.lua work natively inside the live coding interview.

local core = require "core"
local M = {}

local LANG_TO_LC = {
  python     = "python3",
  py         = "python3",
  cpp        = "cpp",
  ["c++"]    = "cpp",
  java       = "java",
  javascript = "javascript",
  js         = "javascript",
  typescript = "typescript",
  ts         = "typescript",
  go         = "golang",
  golang     = "golang",
  rust       = "rust",
  rs         = "rust",
  c          = "c",
  csharp     = "csharp",
  cs         = "csharp",
  ruby       = "ruby",
  rb         = "ruby",
  sql        = "mysql",
  mysql      = "mysql",
  postgresql = "postgresql",
  postgres   = "postgresql",
  mssql      = "mssql",
}

local EXT_TO_LC = {
  [".py"]   = "python3",
  [".cpp"]  = "cpp",
  [".cc"]   = "cpp",
  [".java"] = "java",
  [".js"]   = "javascript",
  [".ts"]   = "typescript",
  [".go"]   = "golang",
  [".rs"]   = "rust",
  [".c"]    = "c",
  [".cs"]   = "csharp",
  [".rb"]   = "ruby",
  [".sql"]  = "mysql",
}

local LC_TO_EXT = {
  python3    = ".py",
  cpp        = ".cpp",
  java       = ".java",
  javascript = ".js",
  typescript = ".ts",
  golang     = ".go",
  rust       = ".rs",
  c          = ".c",
  csharp     = ".cs",
  ruby       = ".rb",
  mysql      = ".sql",
  postgresql = ".sql",
  mssql      = ".sql",
}

-- Lazy in-memory cache (parsed once per Lite-XL session, zero ongoing disk/token cost)
local _tags_cache = nil
local _oa_cache = nil
local _seeded = false

local function ensure_seeded()
  if not _seeded then
    math.randomseed(os.time() + math.floor((system and system.get_time and system.get_time() or 0) * 1000))
    _seeded = true
  end
end

local function load_json_file(path)
  local ok_j, json = pcall(require, "plugins.lsp.json")
  if not ok_j or not json or not json.decode then return nil end
  local f = io.open(path, "r")
  if not f then return nil end
  local raw = f:read("*a")
  f:close()
  if not raw or raw == "" then return nil end
  local ok_d, data = pcall(json.decode, raw)
  if ok_d and type(data) == "table" then return data end
  return nil
end

local function get_problem_tags()
  if _tags_cache ~= nil then return _tags_cache end
  local sep = PATHSEP or "/"
  _tags_cache = load_json_file(USERDIR .. sep .. "plugins" .. sep .. "problem_tags.json") or {}
  return _tags_cache
end

local function get_oa_feed()
  if _oa_cache ~= nil then return _oa_cache end
  local sep = PATHSEP or "/"
  local raw = load_json_file(USERDIR .. sep .. "plugins" .. sep .. "recent_oa_feed.json")
  local list = {}
  if raw and type(raw.questions) == "table" then
    for _, q in ipairs(raw.questions) do
      if type(q) == "table" and q.lc_slug and q.lc_slug ~= "" then
        list[#list + 1] = {
          slug = q.lc_slug,
          title = q.title or q.lc_slug,
          difficulty = tostring(q.difficulty or "MEDIUM"):upper(),
          company = (type(q.company) == "table" and q.company[1]) or nil,
          source = "oa",
        }
      end
    end
  end
  _oa_cache = list
  return _oa_cache
end

local function humanize_slug(slug)
  local s = tostring(slug or ""):gsub("-", " ")
  return (s:gsub("(%a)([%w_']*)", function(a, b) return a:upper() .. b end))
end

local function diff_matches(prob_diff, target_diff)
  local pd = tostring(prob_diff or ""):upper()
  local td = tostring(target_diff or "medium"):lower()
  if td == "easy" then return pd == "EASY" end
  if td == "hard" then return pd == "MEDIUM" or pd == "HARD" end
  -- "medium" interview: mostly MEDIUM (plus EASY warmups)
  return pd == "MEDIUM" or pd == "EASY"
end

local function has_non_algo_only(topics)
  if type(topics) ~= "table" or #topics == 0 then return false end
  local only_non = true
  for _, t in ipairs(topics) do
    local lt = tostring(t):lower()
    if lt ~= "database" and lt ~= "shell" and lt ~= "concurrency" and lt ~= "pandas" and lt ~= "javascript" then
      only_non = false
      break
    end
  end
  return only_non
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
    if not system.get_file_info(cur) then
      pcall(system.mkdir, cur)
    end
  end
  local fi = system.get_file_info(norm)
  return fi ~= nil and fi.type == "dir"
end

local function utf8_safe_trunc(s, max_bytes)
  if #s <= max_bytes then return s end
  local j = max_bytes
  while j > 0 do
    local b = s:byte(j + 1)
    if not b or b < 0x80 or b >= 0xC0 then break end
    j = j - 1
  end
  return s:sub(1, j)
end

local function comment_prefix(ext)
  if ext == ".py" or ext == ".rb" then return "# " end
  if ext == ".sql" then return "-- " end
  return "// "
end

local function wrap_comment_block(text, prefix, width)
  width = width or 78
  local out = {}
  for raw in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
    local trimmed = raw:match("^%s*(.-)%s*$") or ""
    if trimmed == "" then
      out[#out + 1] = prefix:gsub("%s+$", "")
    else
      local cur = ""
      for word in trimmed:gmatch("%S+") do
        local try = (cur == "") and word or (cur .. " " .. word)
        if #try <= width then
          cur = try
        else
          out[#out + 1] = prefix .. cur
          cur = word
        end
      end
      if cur ~= "" then out[#out + 1] = prefix .. cur end
    end
  end
  return table.concat(out, "\n")
end

function M.normalize_lc_lang(lang_or_ext)
  if not lang_or_ext then return "python3" end
  local s = tostring(lang_or_ext):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if EXT_TO_LC[s] then return EXT_TO_LC[s] end
  if LANG_TO_LC[s] then return LANG_TO_LC[s] end
  if LANG_TO_LC[s:gsub("^%.", "")] then return LANG_TO_LC[s:gsub("^%.", "")] end
  return "python3"
end

function M.ext_for_lc_lang(lc_lang)
  return LC_TO_EXT[tostring(lc_lang or "python3"):lower()] or ".py"
end

-- Classic interview staples preferred when sampling so problems are clean & non-obscure
local CLASSIC_SLUGS = {
  "two-sum", "valid-parentheses", "merge-intervals", "lru-cache",
  "number-of-islands", "coin-change", "course-schedule", "trapping-rain-water",
  "longest-substring-without-repeating-characters", "search-in-rotated-sorted-array",
  "product-of-array-except-self", "group-anagrams", "top-k-frequent-elements",
  "lowest-common-ancestor-of-a-binary-tree", "validate-binary-search-tree",
  "kth-largest-element-in-an-array", "binary-tree-level-order-traversal",
  "minimum-window-substring", "word-break", "house-robber", "clone-graph",
  "find-median-from-data-stream", "serialize-and-deserialize-binary-tree",
  "sliding-window-maximum", "subarray-sum-equals-k", "3sum",
  "rotting-oranges", "implement-trie-prefix-tree",
  "longest-increasing-subsequence", "word-ladder", "merge-k-sorted-lists",
  "largest-rectangle-in-histogram", "container-with-most-water", "daily-temperatures",
}

function M.pick_candidate_slugs(opts)
  opts = opts or {}
  ensure_seeded()
  local source = tostring(opts.source or "mixed"):lower()
  local diff = tostring(opts.difficulty or "medium"):lower()
  local topic_f = opts.topic and tostring(opts.topic):lower() or nil
  local limit = math.max(1, math.min(10, tonumber(opts.limit) or 6))
  local exclude = opts.exclude or {}
  local seen = {}
  local pool = {}

  local tags = get_problem_tags()

  -- 1. Recent OA feed (LC-backed real interview sightings)
  if source == "oa" or source == "mixed" then
    local oa = get_oa_feed()
    for _, q in ipairs(oa) do
      if not exclude[q.slug] and not seen[q.slug] and diff_matches(q.difficulty, diff) then
        local tinfo = tags[q.slug]
        local topics = (tinfo and tinfo.topics) or {}
        if not (tinfo and tinfo.paid) and not has_non_algo_only(topics) then
          if not topic_f or table.concat(topics, ","):lower():find(topic_f, 1, true) then
            seen[q.slug] = true
            pool[#pool + 1] = {
              slug = q.slug,
              difficulty = q.difficulty,
              topics = topics,
              company = q.company,
              source = "OA",
            }
          end
        end
      end
    end
  end

  -- 2. Classic curated LeetCode staples (always great interview questions)
  if source == "leetcode" or source == "mixed" then
    for _, slug in ipairs(CLASSIC_SLUGS) do
      local tinfo = tags[slug]
      if tinfo and not tinfo.paid and not exclude[slug] and not seen[slug] and diff_matches(tinfo.difficulty, diff) then
        local topics = tinfo.topics or {}
        if not topic_f or table.concat(topics, ","):lower():find(topic_f, 1, true) then
          seen[slug] = true
          pool[#pool + 1] = {
            slug = slug,
            difficulty = tostring(tinfo.difficulty or "MEDIUM"):upper(),
            topics = topics,
            source = "LC",
          }
        end
      end
    end
  end

  -- 3. Fallback to full local problem_tags.json cache if pool is still small
  if #pool < limit and (source == "leetcode" or source == "mixed" or source == "oa") then
    local count_extra = 0
    for slug, tinfo in pairs(tags) do
      if not exclude[slug] and not seen[slug] and type(tinfo) == "table" and not tinfo.paid and diff_matches(tinfo.difficulty, diff) then
        local topics = tinfo.topics or {}
        if not has_non_algo_only(topics) then
          if not topic_f or table.concat(topics, ","):lower():find(topic_f, 1, true) then
            seen[slug] = true
            pool[#pool + 1] = {
              slug = slug,
              difficulty = tostring(tinfo.difficulty or "MEDIUM"):upper(),
              topics = topics,
              source = "LC",
            }
            count_extra = count_extra + 1
            if count_extra >= 120 then break end
          end
        end
      end
    end
  end

  -- Fisher-Yates shuffle
  for i = #pool, 2, -1 do
    local j = math.random(i)
    pool[i], pool[j] = pool[j], pool[i]
  end

  local out = {}
  for i = 1, math.min(limit, #pool) do
    out[i] = pool[i]
  end
  return out
end

function M.pick_one_slug(opts)
  local list = M.pick_candidate_slugs({
    source = opts and opts.source or "mixed",
    difficulty = opts and opts.difficulty or "medium",
    topic = opts and opts.topic or nil,
    limit = 1,
    exclude = opts and opts.exclude or {},
  })
  if list[1] then return list[1].slug end
  return "lru-cache"
end

-- Compact ~65-90 token shortlist injected into the DSA system prompt so the AI
-- handpicks real LeetCode / OA problems without dumping megabytes of JSON.
function M.format_shortlist_for_prompt(opts)
  local items = M.pick_candidate_slugs(opts)
  if #items == 0 then return "" end
  local lines = {
    "\n\nREAL LEETCODE / OA PROBLEM SHORTLIST (handpick one by slug when starting a coding round):",
  }
  for _, it in ipairs(items) do
    local t_str = ""
    if type(it.topics) == "table" and #it.topics > 0 then
      local t2 = {}
      for i = 1, math.min(2, #it.topics) do t2[i] = it.topics[i] end
      t_str = " (" .. table.concat(t2, ", ") .. ")"
    end
    local src = it.company and (" [" .. it.source .. "·" .. it.company .. "]") or (" [" .. it.source .. "]")
    lines[#lines + 1] = string.format("- %s [%s]%s%s", it.slug, it.difficulty, t_str, src)
  end
  lines[#lines + 1] = "To open a shortlisted problem (with real statement, starter code & Alt+R/Alt+S LeetCode runner) in the sandbox, append [START_CODING:<ext>|lc:<slug>] (or [START_CODING:<ext>|lc:auto] to pick a fresh problem automatically)."
  return table.concat(lines, "\n") .. "\n"
end

function M.format_sandbox_file(prob, lc_lang, ext)
  local pfx = comment_prefix(ext)
  local qid = tostring(prob.question_id or prob.id or "?")
  local title = tostring(prob.title or humanize_slug(prob.slug))
  local diff = tostring(prob.difficulty or "Medium")
  local url = "https://leetcode.com/problems/" .. tostring(prob.slug or "") .. "/"
  local header = table.concat({
    pfx .. qid .. ". " .. title .. " (" .. diff .. ")",
    pfx .. "Source: " .. url,
    pfx .. "LeetCode Shortcuts: [Alt+R] Run Tests | [Alt+S] Submit | [Ctrl+S] Save",
    pfx .. string.rep("-", 68),
  }, "\n")
  local stmt = tostring(prob.content_plain or ""):match("^%s*(.-)%s*$") or ""
  if #stmt > 2600 then
    stmt = utf8_safe_trunc(stmt, 2600) .. "\n... (truncated — full description on LeetCode link above)"
  end
  local stmt_blk = (stmt ~= "") and ("\n" .. wrap_comment_block(stmt, pfx, 76) .. "\n") or ""
  local starter = prob.starters and prob.starters[lc_lang] or nil
  if not starter or starter == "" then
    starter = pfx .. "Starter template for " .. tostring(lc_lang) .. " unavailable — write your solution below.\n"
  end
  return (header .. stmt_blk .. "\n" .. starter .. "\n"):gsub("\r\n", "\n")
end

-- Asynchronous fetch via existing scripts/leetcode_api.py (non-blocking, zero LLM tokens).
-- Writes sandbox file named leetcode_<slug>.<ext> + .lc_meta so existing leetcode.lua
-- Run (Alt+R) and Submit (Alt+S) commands work directly inside the interview sandbox!
function M.fetch_and_open_problem(slug, lang_or_ext, on_done)
  if not slug or slug == "" then
    if on_done then on_done(false, nil, nil, "Missing slug") end
    return
  end
  local ok_json, json = pcall(require, "plugins.lsp.json")
  if not ok_json or not json or not json.encode or not json.decode then
    if on_done then on_done(false, nil, nil, "JSON module unavailable") end
    return
  end
  local sep = PATHSEP or "/"
  local script = USERDIR .. sep .. "scripts" .. sep .. "leetcode_api.py"
  if not system.get_file_info(script) then
    if on_done then on_done(false, nil, nil, "scripts/leetcode_api.py not found") end
    return
  end
  local lc_lang = M.normalize_lc_lang(lang_or_ext)
  local ext = M.ext_for_lc_lang(lc_lang)
  local py_bin = (PLATFORM == "Windows") and "python" or "python3"
  local clean_userdir = USERDIR:gsub("[/\\]+$", "")

  core.add_thread(function()
    local proc, perr = process.start({ py_bin, script, clean_userdir }, {
      stdin = process.REDIRECT_PIPE,
      stdout = process.REDIRECT_PIPE,
      stderr = process.REDIRECT_DISCARD,
    })
    if not proc then
      if on_done then on_done(false, nil, nil, tostring(perr or "Failed to launch leetcode_api.py")) end
      return
    end
    local req = json.encode({ id = "1", cmd = "problem_detail", slug = tostring(slug) }) .. "\n"
    pcall(function() proc:write(req) end)

    local buf = ""
    local t0 = system.get_time()
    while (system.get_time() - t0) < 18 do
      local ch = proc:read_stdout(65536)
      if ch and #ch > 0 then
        buf = buf .. ch
        if buf:find("\n") then break end
      elseif not proc:running() then
        break
      end
      coroutine.yield(0.05)
    end
    pcall(function() proc:terminate() end)

    local last_json_line = ""
    for ln in (buf .. "\n"):gmatch("([^\r\n]+)") do
      if ln:match("^%s*{") then last_json_line = ln end
    end
    local ok_d, resp = pcall(json.decode, last_json_line)
    if not ok_d or type(resp) ~= "table" or not resp.ok or type(resp.data) ~= "table" then
      local emsg = (type(resp) == "table" and resp.error) or "Failed to fetch problem detail"
      if on_done then on_done(false, nil, nil, tostring(emsg)) end
      return
    end

    local prob = resp.data
    local dir = USERDIR .. sep .. "tempfiles" .. sep .. "interview_sandbox"
    ensure_dir(dir)
    -- Filename includes "leetcode" so existing leetcode.lua get_active_meta() accepts it natively!
    local safe_slug = tostring(prob.slug or slug):gsub("[^%w%-_]", "-")
    local fpath = dir .. sep .. "leetcode_" .. safe_slug .. ext
    local file_text = M.format_sandbox_file(prob, lc_lang, ext)
    local wf = io.open(fpath, "wb")
    if not wf then
      if on_done then on_done(false, prob, nil, "Could not write sandbox file") end
      return
    end
    wf:write(file_text)
    wf:close()

    -- Write .lc_meta sidecar so Alt+R (Run) / Alt+S (Submit) work natively via leetcode.lua
    local ok_enc, meta_json = pcall(json.encode, {
      slug         = prob.slug or slug,
      question_id  = prob.question_id or prob.id,
      lang         = lc_lang,
      title        = prob.title or humanize_slug(slug),
      difficulty   = prob.difficulty or "Medium",
      test_cases   = prob.test_cases or "",
      default_code = file_text,
    })
    if ok_enc and meta_json then
      local meta_f = io.open(fpath .. ".lc_meta", "wb")
      if meta_f then
        meta_f:write(meta_json)
        meta_f:close()
      end
    end

    if on_done then on_done(true, prob, fpath, nil) end
  end)
end

return M
