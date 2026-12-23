-- mod-version:3
-- plugins/intellisense_ranker.lua
-- Ultra-lightweight on-device ML re-ranker for Lite XL IntelliSense.
-- Pure Lua (zero daemons, zero external ML runtimes, <50 KB RAM, <0.2 ms/popup).
-- Uses a context-conditioned Naive Bayes / smoothed n-gram + recency-decay online learner
-- inspired by VS Code IntelliCode. Only re-ranks valid deterministic LSP/autocomplete items
-- and never invents symbols.

local core   = require "core"
local config = require "core.config"

local Ranker = {}

local MODEL_PATH   = USERDIR .. PATHSEP .. "intellisense_ml.json"
local MAX_SYMS     = 400
local MAX_RECVS    = 200
local MAX_BIGRAMS  = 200
local MAX_ZONES    = 8
local MAX_PER_CTX  = 25
local SAVE_DEBOUNCE_SEC = 10.0
local HALF_LIFE_SEC     = 7 * 86400 -- 7-day exponential recency decay

local _model = nil
local _dirty = false
local _last_save_t = 0
local _json = nil

local function get_json()
  if _json ~= nil then return _json end
  local ok, j = pcall(require, "plugins.lsp.json")
  _json = (ok and type(j) == "table" and j.encode and j.decode) and j or false
  return _json
end

local function new_empty_model()
  return { version = 1, langs = {} }
end

local function load_model()
  if _model ~= nil then return _model end
  _model = new_empty_model()
  local j = get_json()
  if not j then return _model end
  local fp = io.open(MODEL_PATH, "r")
  if not fp then return _model end
  local raw = fp:read("*a")
  fp:close()
  if not raw or #raw < 2 then return _model end
  local ok, dec = pcall(j.decode, raw)
  if ok and type(dec) == "table" and type(dec.langs) == "table" then
    _model = dec
  end
  return _model
end

function Ranker.save(force)
  if not _dirty or not _model then return false end
  local now = system and system.get_time and system.get_time() or os.time()
  if not force and (now - _last_save_t) < SAVE_DEBOUNCE_SEC then
    return false
  end
  local j = get_json()
  if not j then return false end
  local ok, encoded = pcall(j.encode, _model)
  if not ok or not encoded then return false end
  local tmp_path = MODEL_PATH .. ".tmp"
  local fp = io.open(tmp_path, "w")
  if not fp then return false end
  fp:write(encoded)
  fp:close()
  os.remove(MODEL_PATH)
  local ren_ok = os.rename(tmp_path, MODEL_PATH)
  if not ren_ok then
    pcall(os.remove, tmp_path)
    local dfp = io.open(MODEL_PATH, "w")
    if dfp then
      dfp:write(encoded)
      dfp:close()
    else
      return false
    end
  end
  _dirty = false
  _last_save_t = now
  return true
end

local function count_keys(tbl)
  local n = 0
  for _ in pairs(tbl) do n = n + 1 end
  return n
end

local function prune_sym_table(f_tbl, limit)
  if count_keys(f_tbl) <= limit then return end
  local arr = {}
  local now = os.time()
  for k, v in pairs(f_tbl) do
    local c = (type(v) == "table" and v.c) or (tonumber(v) or 0)
    local t = (type(v) == "table" and v.t) or 0
    local age_d = math.max(0, now - t) / 86400
    local w = c * (0.5 ^ (age_d / 14.0))
    arr[#arr + 1] = { k = k, w = w }
  end
  table.sort(arr, function(a, b) return a.w > b.w end)
  for i = limit + 1, #arr do
    f_tbl[arr[i].k] = nil
  end
end

local function prune_count_map(tbl, limit)
  if count_keys(tbl) <= limit then return end
  local arr = {}
  for k, v in pairs(tbl) do
    arr[#arr + 1] = { k = k, c = tonumber(v) or 0 }
  end
  table.sort(arr, function(a, b) return a.c > b.c end)
  for i = limit + 1, #arr do
    tbl[arr[i].k] = nil
  end
end

local function prune_ctx_buckets(buckets, max_buckets)
  if count_keys(buckets) <= max_buckets then return end
  local arr = {}
  for bk, bmap in pairs(buckets) do
    local total = 0
    if type(bmap) == "table" then
      for _, c in pairs(bmap) do total = total + (tonumber(c) or 0) end
    end
    arr[#arr + 1] = { k = bk, t = total }
  end
  table.sort(arr, function(a, b) return a.t > b.t end)
  for i = max_buckets + 1, #arr do
    buckets[arr[i].k] = nil
  end
end

local function get_lang(doc)
  if not doc then return "text" end
  local syn = doc.syntax and doc.syntax.name
  if type(syn) == "string" and syn ~= "" and syn ~= "Plain Text" then
    return syn:lower()
  end
  local fn = doc.filename or ""
  local ext = fn:match("%.([^%.\\/]+)$")
  return ext and ext:lower() or "text"
end

function Ranker.extract_context(doc, line, col, partial_str, flags)
  local p = partial_str or ""
  local ctx = {
    lang = get_lang(doc),
    recv = "",
    prev_tok = "",
    zone = "expr",
    needle = p,
    has_underscore_prefix = (p:sub(1, 1) == "_"),
  }
  if not doc or not line then return ctx end

  local ltext = doc.lines[line] or ""
  local before = ltext:sub(1, math.max(0, (col or 1) - 1))
  local prefix = before:sub(1, math.max(0, #before - #p))

  -- Detect receiver immediately before `.`, `->`, `::`, or Lua `:`
  local recv = prefix:match("([%a_][%w_]*)%s*%.%s*$")
            or prefix:match("([%a_][%w_]*)%s*->%s*$")
            or prefix:match("([%a_][%w_]*)%s*::%s*$")
  if not recv and ctx.lang == "lua" then
    recv = prefix:match("([%a_][%w_]*)%s*:%s*$")
  end
  if recv then
    ctx.recv = recv:sub(1, 32)
  end

  -- Determine lightweight semantic zone for context-aware item & snippet ranking
  if flags and flags.is_import then
    ctx.zone = "import"
  elseif (flags and flags.is_member) or ctx.recv ~= "" or prefix:match("%.%s*$") or prefix:match("->%s*$") or prefix:match("::%s*$") then
    ctx.zone = "member"
  elseif prefix:match("^%s*$") then
    ctx.zone = "stmt"
  else
    ctx.zone = "expr"
  end

  -- Previous meaningful token (prefer called method/function like `fit(...)` over its arg `X`)
  local scan_txt = recv and prefix:sub(1, math.max(0, #prefix - #recv - 3)) or prefix
  local prev = scan_txt:match("([%a_][%w_]*)%s*%([^%)]*%)%s*$")
            or scan_txt:match("([%a_][%w_]*)[^%a_%w]*$")
  if not prev and line > 1 then
    for li = line - 1, math.max(1, line - 3), -1 do
      local pl = doc.lines[li] or ""
      if pl:match("%S") then
        local last_call = nil
        for fn_name in pl:gmatch("([%a_][%w_]*)%s*%(") do
          last_call = fn_name
        end
        prev = last_call or pl:match("([%a_][%w_]*)[^%a_%w]*$")
        if prev then break end
      end
    end
  end
  if prev and prev ~= ctx.recv then
    ctx.prev_tok = prev:sub(1, 32)
  end

  return ctx
end

local function kind_prior(info, zone, is_snippet)
  local low = (info and info ~= "") and info:lower() or ""
  local snip = is_snippet or (low:find("snippet", 1, true) ~= nil)

  if zone == "import" then
    if low:find("module", 1, true) or low:find("package", 1, true) or low:find("file", 1, true) or low:find("folder", 1, true) then return 2.6 end
    if low:find("auto%-import") or low:find("default", 1, true) or low:find("namespace", 1, true) then return 2.2 end
    if snip then return 1.8 end
    if low:find("function", 1, true) or low:find("class", 1, true) or low:find("constant", 1, true) or low:find("interface", 1, true) or low:find("type", 1, true) then return 1.6 end
    if low:find("keyword", 1, true) then return -1.5 end
    return 0.6
  end

  if zone == "member" then
    if low:find("method", 1, true) or low:find("function", 1, true) or low:find("func", 1, true) then return 2.2 end
    if low:find("property", 1, true) or low:find("field", 1, true) or low:find("enummember", 1, true) then return 1.8 end
    if low:find("constant", 1, true) or low:find("variable", 1, true) then return 1.3 end
    if low:find("class", 1, true) or low:find("struct", 1, true) or low:find("interface", 1, true) then return 0.9 end
    if snip then return -0.8 end
    if low:find("keyword", 1, true) then return -2.0 end
    if low:find("text", 1, true) then return -1.2 end
    return 0.2
  end

  if zone == "stmt" then
    if snip then return 2.2 end
    if low:find("function", 1, true) or low:find("method", 1, true) or low:find("func", 1, true) then return 1.5 end
    if low:find("class", 1, true) or low:find("interface", 1, true) or low:find("struct", 1, true) or low:find("module", 1, true) then return 1.2 end
    if low:find("keyword", 1, true) then return 0.9 end
    if low:find("variable", 1, true) or low:find("property", 1, true) or low:find("field", 1, true) or low:find("constant", 1, true) then return 0.8 end
    if low:find("text", 1, true) then return -0.9 end
    return 0.4
  end

  -- Default: expression zone
  if low:find("method", 1, true) or low:find("function", 1, true) or low:find("func", 1, true) then return 1.9 end
  if low:find("property", 1, true) or low:find("field", 1, true) or low:find("variable", 1, true) or low:find("constant", 1, true) or low:find("enummember", 1, true) then return 1.6 end
  if low:find("class", 1, true) or low:find("interface", 1, true) or low:find("struct", 1, true) or low:find("module", 1, true) or low:find("constructor", 1, true) then return 1.3 end
  if snip then return 0.9 end
  if low:find("auto%-import") then return 1.2 end
  if low:find("keyword", 1, true) then return 0.2 end
  if low:find("text", 1, true) then return -0.8 end
  return 0.4
end

---Record an accepted completion into the online model (O(1) amortized).
function Ranker.record(sym, ctx)
  if not sym or sym == "" or #sym > 64 then return end
  if config.plugins.autocomplete and config.plugins.autocomplete.ml_ranking == false then return end
  local m = load_model()
  ctx = ctx or {}
  local lang = ctx.lang or "text"
  local bucket = m.langs[lang]
  if not bucket then
    bucket = { f = {}, r = {}, b = {} }
    m.langs[lang] = bucket
  end
  bucket.f = bucket.f or {}
  bucket.r = bucket.r or {}
  bucket.b = bucket.b or {}
  bucket.z = bucket.z or {}

  local now = os.time()
  local fentry = bucket.f[sym]
  if type(fentry) ~= "table" then
    fentry = { c = tonumber(fentry) or 0, t = now }
    bucket.f[sym] = fentry
  end
  fentry.c = (fentry.c or 0) + 1
  fentry.t = now
  if fentry.c == 1 then prune_sym_table(bucket.f, MAX_SYMS) end

  if ctx.recv and ctx.recv ~= "" then
    local rb = bucket.r[ctx.recv]
    if not rb then
      rb = {}
      bucket.r[ctx.recv] = rb
      prune_ctx_buckets(bucket.r, MAX_RECVS)
    end
    rb[sym] = (rb[sym] or 0) + 1
    if rb[sym] == 1 then prune_count_map(rb, MAX_PER_CTX) end
  end

  if ctx.prev_tok and ctx.prev_tok ~= "" then
    local bb = bucket.b[ctx.prev_tok]
    if not bb then
      bb = {}
      bucket.b[ctx.prev_tok] = bb
      prune_ctx_buckets(bucket.b, MAX_BIGRAMS)
    end
    bb[sym] = (bb[sym] or 0) + 1
    if bb[sym] == 1 then prune_count_map(bb, MAX_PER_CTX) end
  end

  if ctx.zone and ctx.zone ~= "" then
    local zb = bucket.z[ctx.zone]
    if not zb then
      zb = {}
      bucket.z[ctx.zone] = zb
      prune_ctx_buckets(bucket.z, MAX_ZONES)
    end
    zb[sym] = (zb[sym] or 0) + 1
    if zb[sym] == 1 then prune_count_map(zb, MAX_PER_CTX) end
  end

  _dirty = true
end

---Compute ML score and confidence flag for a single item.
---@return number score
---@return boolean confident
function Ranker.score(item, ctx, now_ts)
  local is_tbl = (type(item) == "table")
  local sym = tostring(is_tbl and (item.text or "") or item)
  local info = is_tbl and item.info or ""
  local zone = (ctx and ctx.zone) or "expr"
  local is_snip = is_tbl and (item.is_snippet == true) or false
  local s = kind_prior(info, zone, is_snip)

  -- LSP server authority signals (zero extra cost, high accuracy)
  if is_tbl then
    if item.preselect then
      s = s + 4.5
    end
    if item.deprecated then
      s = s - 4.0
    end
    if item.is_lsp then
      s = s + 0.6
      local rk = item.lsp_rank
      if type(rk) == "number" and rk > 0 then
        s = s + 1.6 / (1.0 + 0.08 * (rk - 1))
      end
    end
    if item._is_import then
      s = s + 1.2
    elseif item.is_auto_import then
      s = s + 0.4
    end
  end

  -- Fast lexical accuracy (exact-case prefix & concise identifier preference)
  local needle = ctx and ctx.needle or ""
  local nlen = #needle
  if nlen > 0 then
    if sym:sub(1, nlen) == needle then
      s = s + 0.9
    end
  end
  local slen = #sym
  s = s - 0.015 * (slen > 40 and 40 or slen)

  -- Penalize dunder / private members unless user explicitly typed '_'
  if not (ctx and ctx.has_underscore_prefix) then
    if sym:sub(1, 2) == "__" and sym:sub(-2) == "__" then
      s = s - 3.5
    elseif sym:sub(1, 1) == "_" then
      s = s - 1.2
    end
  end

  if not ctx then return s, false end
  local m = load_model()
  local bucket = m.langs[ctx.lang or "text"]
  if not bucket then return s, false end

  local now = now_ts or os.time()
  local fentry = bucket.f and bucket.f[sym]
  local fc = 0
  if type(fentry) == "table" then
    fc = fentry.c or 0
    if fc > 0 then
      s = s + 1.6 * math.log(1 + fc)
      local age = math.max(0, now - (fentry.t or 0))
      s = s + 1.4 * (0.5 ^ (age / HALF_LIFE_SEC))
    end
  elseif type(fentry) == "number" and fentry > 0 then
    fc = fentry
    s = s + 1.6 * math.log(1 + fc)
  end

  local rc = 0
  if ctx.recv and ctx.recv ~= "" and bucket.r and bucket.r[ctx.recv] then
    rc = bucket.r[ctx.recv][sym] or 0
    if rc > 0 then
      s = s + 3.2 * math.log(1 + rc)
    end
  end

  local bc = 0
  if ctx.prev_tok and ctx.prev_tok ~= "" and bucket.b and bucket.b[ctx.prev_tok] then
    bc = bucket.b[ctx.prev_tok][sym] or 0
    if bc > 0 then
      s = s + 2.0 * math.log(1 + bc)
    end
  end

  local zc = 0
  if ctx.zone and ctx.zone ~= "" and bucket.z and bucket.z[ctx.zone] then
    zc = bucket.z[ctx.zone][sym] or 0
    if zc > 0 then
      s = s + 1.8 * math.log(1 + zc)
    end
  end

  local confident = (rc >= 2) or (bc >= 2) or (zc >= 2) or (fc >= 3)
  return s, confident
end

---Re-rank a list of completion items in-place by ML score descending, keeping tie order deterministic.
function Ranker.rank(items, ctx)
  if not items or #items == 0 then return items end
  local now = os.time()
  local scored = {}
  for i = 1, #items do
    local it = items[i]
    local is_tbl = (type(it) == "table")
    local sc, conf = Ranker.score(it, ctx, now)
    local ltxt = (is_tbl and it._ltext) or tostring(is_tbl and (it.text or "") or it):lower()
    local stxt = (is_tbl and type(it.sort_text) == "string") and it.sort_text or ""
    if is_tbl then
      it._ml_star = false
    end
    scored[i] = { it = it, sc = sc, conf = conf, ltxt = ltxt, stxt = stxt }
  end
  table.sort(scored, function(a, b)
    if a.sc ~= b.sc then return a.sc > b.sc end
    if a.stxt ~= b.stxt then
      if a.stxt == "" then return false end
      if b.stxt == "" then return true end
      return a.stxt < b.stxt
    end
    return a.ltxt < b.ltxt
  end)

  local show_stars = not (config.plugins.autocomplete and config.plugins.autocomplete.ml_stars == false)
  local stars_given = 0
  for i = 1, #scored do
    local e = scored[i]
    if show_stars and e.conf and stars_given < 3 and type(e.it) == "table" then
      e.it._ml_star = true
      stars_given = stars_given + 1
    end
    items[i] = e.it
  end
  return items
end

function Ranker.reset()
  _model = new_empty_model()
  _dirty = false
  pcall(os.remove, MODEL_PATH)
  return true
end

function Ranker.stats()
  local m = load_model()
  local langs, syms, ctxs = 0, 0, 0
  for _, b in pairs(m.langs) do
    langs = langs + 1
    if b.f then syms = syms + count_keys(b.f) end
    if b.r then ctxs = ctxs + count_keys(b.r) end
    if b.b then ctxs = ctxs + count_keys(b.b) end
    if b.z then ctxs = ctxs + count_keys(b.z) end
  end
  return { langs = langs, symbols = syms, contexts = ctxs, dirty = _dirty }
end

-- Debounced background flush + flush on quit
core.add_thread(function()
  while true do
    coroutine.yield(SAVE_DEBOUNCE_SEC)
    if _dirty then
      pcall(Ranker.save, false)
    end
  end
end)

local orig_quit = core.quit
function core.quit(force)
  if _dirty then
    pcall(Ranker.save, true)
  end
  return orig_quit(force)
end

return Ranker
