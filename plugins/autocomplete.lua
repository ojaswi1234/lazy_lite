-- mod-version:3
-- Premium Autocomplete, LSP, Snippets & Tailwind IntelliSense Engine for Lite XL
local core = require "core"

-- [AUTO-GENERATED CACHED COLORS FOR GC OPTIMIZATION]
local _COLOR_CACHE_0 = { 255, 255, 255, 120 }
local _COLOR_CACHE_1 = { 45, 212, 191 }
local _COLOR_CACHE_2 = { 245, 158, 11 }
local _COLOR_CACHE_3 = { 35, 45, 38 }
local _COLOR_CACHE_4 = { 244, 63, 94 }
local _COLOR_CACHE_5 = { 24, 32, 26 }
local _COLOR_CACHE_6 = { 104, 193, 113 }
local _COLOR_CACHE_7 = { 110, 210, 160 }
local _COLOR_CACHE_8 = { 32, 42, 35 }
local _COLOR_CACHE_9 = { 56, 189, 248 }
local _COLOR_CACHE_10 = { 100, 180, 110 }
local _COLOR_CACHE_11 = { 80, 110, 85 }
local _COLOR_CACHE_12 = { 48, 65, 50 }
local common = require "core.common"
local config = require "core.config"
local command = require "core.command"
local style = require "core.style"
local keymap = require "core.keymap"
local translate = require "core.doc.translate"
local RootView = require "core.rootview"
local DocView = require "core.docview"
local Doc = require "core.doc"
local ml_ranker = nil
if config.plugins.intellisense_ranker ~= false then
  local ok_ml, ml_mod = pcall(require, "plugins.intellisense_ranker")
  if ok_ml then ml_ranker = ml_mod end
end
local import_ac = nil
if config.plugins.import_autocomplete ~= false then
  local ok_imp, imp_mod = pcall(require, "plugins.import_autocomplete")
  if ok_imp then import_ac = imp_mod end
end

config.plugins.autocomplete = common.merge({
  min_len = 1,
  max_height = 9,
  max_suggestions = 100,
  max_symbols = 4000,
  desc_font_size = 12,
  ml_ranking = true,
  ml_stars = true,
  import_autocomplete = true,
  follow_lsp_state = true,
  snippets_on_manual_only = true,
  config_spec = {
    name = "Autocomplete",
    {
      label = "Lightweight ML Ranking",
      description = "Re-rank IntelliSense suggestions using a tiny on-device Naive Bayes / n-gram + recency learner (<50 KB).",
      path = "ml_ranking",
      type = "toggle",
      default = true,
    },
    {
      label = "Star Top ML Suggestions",
      description = "Show a ★ indicator next to your top learned completions in context.",
      path = "ml_stars",
      type = "toggle",
      default = true,
    },
    {
      label = "Project Import Autocomplete",
      description = "Suggest project files, exports, auto-imports, and import templates for Python and JS/TS.",
      path = "import_autocomplete",
      type = "toggle",
      default = true,
    },
    {
      label = "Pause When LSP Is Stopped",
      description = "Automatically close and suppress autocomplete popup and snippets when LSP is shut down.",
      path = "follow_lsp_state",
      type = "toggle",
      default = true,
    },
    {
      label = "Show Snippets Only on Ctrl+Space",
      description = "Hide snippet suggestions during normal typing and show them when you press Ctrl+Space (VS Code-style).",
      path = "snippets_on_manual_only",
      type = "toggle",
      default = true,
    },
  },
}, config.plugins.autocomplete)

local autocomplete = {}

autocomplete.map = {}
autocomplete.map_manually = {}
autocomplete.icons = {}
autocomplete.on_close = nil

local triggered_manually = false
local manual_snippet_session = false
local partial = ""
local suggestions_offset = 1
local suggestions_idx = 1
local suggestions = {}
local last_line, last_col
local box_rect = { x = 0, y = 0, w = 0, h = 0 }
local desc_rect = { x = 0, y = 0, w = 0, h = 0 }

local function point_in_rect(x, y, r)
  return r and r.w > 0 and r.h > 0 and x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
end

local mt = { __tostring = function(t) return t.text or "" end }

function autocomplete.add_icon(name, icon, font, color)
  autocomplete.icons[name] = { icon = icon, font = font, color = color }
end

function autocomplete.add(t, manually_triggered)
  local items = {}
  for text, info in pairs(t.items or {}) do
    if type(info) == "table" then
      local label = (type(text) == "string" and not tonumber(text)) and text or info.text or info.label or ""
      table.insert(
        items,
        setmetatable(
          {
            text = label,
            info = info.info or "Snippet",
            desc = info.desc,
            color = info.color,
            onhover = info.onhover,
            onselect = info.onselect,
            data = info.data,
            preselect = info.preselect,
            deprecated = info.deprecated,
            sort_text = info.sort_text,
            lsp_rank = info.lsp_rank,
            is_lsp = info.is_lsp,
            is_snippet = info.is_snippet,
            is_auto_import = info.is_auto_import,
            _is_import = info._is_import,
          },
          mt
        )
      )
    elseif type(text) == "number" and type(info) == "string" then
      table.insert(items, setmetatable({ text = info, info = nil }, mt))
    else
      local label = (type(text) == "string" and not tonumber(text)) and text or tostring(info)
      local info_str = (type(info) == "string" and type(text) == "string" and text ~= info) and info or nil
      table.insert(items, setmetatable({ text = label, info = info_str }, mt))
    end
  end

  local target_map = manually_triggered and autocomplete.map_manually or autocomplete.map
  target_map[t.name] = { files = t.files or ".*", items = items }
end

-- Canonical language grouping for strict per-language filtering & open-docs isolation
local EXT_TO_CANON = {
  c = "c", h = "c",
  cpp = "cpp", cc = "cpp", cxx = "cpp", hpp = "cpp", hxx = "cpp", hh = "cpp", ["c++"] = "cpp", ["h++"] = "cpp", inl = "cpp",
  py = "python", pyw = "python", pyi = "python",
  js = "javascript", mjs = "javascript", cjs = "javascript", jsx = "javascript",
  ts = "typescript", mts = "typescript", cts = "typescript", tsx = "typescript",
  go = "go",
  java = "java",
  rs = "rust",
  lua = "lua",
  php = "php",
  html = "html", htm = "html",
  css = "css", scss = "css", sass = "css", less = "css",
  json = "json", jsonc = "json",
  yml = "yaml", yaml = "yaml",
  sh = "bash", bash = "bash", zsh = "bash",
  cs = "csharp",
  xml = "xml",
  sql = "sql",
  vue = "vue",
  svelte = "svelte",
  md = "markdown", markdown = "markdown",
  dockerfile = "docker",
  tf = "terraform", hcl = "terraform",
}

local SYN_TO_CANON = {
  c = "c",
  ["c++"] = "cpp", cpp = "cpp",
  python = "python",
  javascript = "javascript", javascriptreact = "javascript",
  typescript = "typescript", typescriptreact = "typescript",
  go = "go",
  java = "java",
  rust = "rust",
  lua = "lua",
  php = "php",
  html = "html",
  css = "css", scss = "css", sass = "css", less = "css",
  json = "json", jsonc = "json",
  yaml = "yaml",
  sh = "bash", bash = "bash", shell = "bash", zsh = "bash",
  ["c#"] = "csharp", csharp = "csharp",
  xml = "xml",
  sql = "sql",
  vue = "vue",
  svelte = "svelte",
  markdown = "markdown",
  docker = "docker", dockerfile = "docker",
  terraform = "terraform", hcl = "terraform",
}

local CANON_TO_FILES = {
  c = { "%.c$", "%.h$" },
  cpp = { "%.cpp$", "%.cc$", "%.cxx$", "%.hpp$", "%.hxx$", "%.hh$", "%.c%+%+$", "%.h%+%+$", "%.inl$" },
  python = { "%.py$", "%.pyw$", "%.pyi$" },
  javascript = { "%.js$", "%.mjs$", "%.cjs$", "%.jsx$" },
  typescript = { "%.ts$", "%.mts$", "%.cts$", "%.tsx$" },
  go = { "%.go$" },
  java = { "%.java$" },
  rust = { "%.rs$" },
  lua = { "%.lua$" },
  php = { "%.php$" },
  html = { "%.html$", "%.htm$" },
  css = { "%.css$", "%.scss$", "%.sass$", "%.less$" },
  json = { "%.json$", "%.jsonc$" },
  yaml = { "%.ya?ml$" },
  bash = { "%.sh$", "%.bash$", "%.zsh$" },
  csharp = { "%.cs$" },
  xml = { "%.xml$" },
  sql = { "%.sql$" },
  vue = { "%.vue$" },
  svelte = { "%.svelte$" },
  markdown = { "%.md$", "%.markdown$" },
  docker = { "Dockerfile", "%.dockerfile$", "docker%-compose%.ya?ml$" },
  terraform = { "%.tf$", "%.hcl$" },
}

local function doc_lang_key(filename, syntax_name)
  if filename and filename ~= "" then
    local base = filename:match("([^/\\]+)$") or filename
    local base_low = base:lower()
    if base_low == "dockerfile" or base_low:match("^dockerfile%.") or base_low:match("%.dockerfile$") then
      return "docker"
    end
    local ext = base_low:match("%.([^%.]+)$")
    if ext and ext ~= "" then
      return EXT_TO_CANON[ext] or ("ext:" .. ext)
    end
  end
  if syntax_name and syntax_name ~= "" and syntax_name:lower() ~= "plain text" then
    local s = syntax_name:lower()
    return SYN_TO_CANON[s] or ("syn:" .. s)
  end
  return "plain"
end

-- Open Document Symbol Indexer (strictly isolated per language/extension!)
local max_symbols = config.plugins.autocomplete.max_symbols

core.add_thread(function()
  local cache = setmetatable({}, { __mode = "k" })
  local active_buckets = {}

  local function get_syntax_symbols(syms, doc)
    if doc.syntax and doc.syntax.symbols then
      for sym in pairs(doc.syntax.symbols) do
        syms[sym] = true
      end
    end
  end

  local function get_symbols(doc)
    local s = {}
    get_syntax_symbols(s, doc)
    if doc.disable_symbols then return s end
    local i = 1
    local symbols_count = 0
    while i <= #doc.lines do
      for sym in doc.lines[i]:gmatch(config.symbol_pattern) do
        if not s[sym] then
          symbols_count = symbols_count + 1
          if symbols_count > max_symbols then
            doc.disable_symbols = true
            return {}
          end
          s[sym] = true
        end
      end
      i = i + 1
      if i % 100 == 0 then coroutine.yield() end
    end
    return s
  end

  local function cache_is_valid(doc)
    local c = cache[doc]
    return c and c.last_change_id == doc:get_change_id()
             and c.lang == doc_lang_key(doc.filename, doc.syntax and doc.syntax.name)
  end

  while true do
    local by_lang = {}
    for _, doc in ipairs(core.docs) do
      local lkey = doc_lang_key(doc.filename, doc.syntax and doc.syntax.name)
      if not cache_is_valid(doc) then
        cache[doc] = {
          last_change_id = doc:get_change_id(),
          lang = lkey,
          symbols = get_symbols(doc)
        }
      end
      local bucket = by_lang[lkey]
      if not bucket then
        bucket = {}
        by_lang[lkey] = bucket
      end
      for sym in pairs(cache[doc].symbols) do
        bucket[sym] = true
      end
      coroutine.yield()
    end

    -- Clear stale language buckets when all tabs of that language close
    for old_name in pairs(active_buckets) do
      local lkey = old_name:sub(#"open-docs:" + 1)
      if not by_lang[lkey] then
        autocomplete.map[old_name] = nil
        active_buckets[old_name] = nil
      end
    end

    -- Register each language's symbols strictly scoped to that language
    for lkey, syms in pairs(by_lang) do
      local bucket_name = "open-docs:" .. lkey
      local filter = CANON_TO_FILES[lkey]
      if not filter then
        local ext = lkey:match("^ext:(.+)$")
        if ext then
          filter = { "%." .. ext:gsub("(%W)", "%%%1") .. "$" }
        else
          filter = { "__lang_key__:" .. lkey }
        end
      end
      autocomplete.add { name = bucket_name, files = filter, items = syms }
      active_buckets[bucket_name] = true
    end
    autocomplete.map["open-docs"] = nil

    local valid = true
    while valid do
      coroutine.yield(1)
      for _, doc in ipairs(core.docs) do
        if not cache_is_valid(doc) then
          valid = false
          break
        end
      end
    end
  end
end)

local CommandView_ok, CommandView = pcall(require, "core.commandview")

local function is_command_view_active()
  if not core.active_view then return false end
  if core.command_view and core.active_view == core.command_view then
    return true
  end
  if CommandView_ok and core.active_view:is(CommandView) then
    return true
  end
  return false
end

local function is_editor_docview(view)
  if not view then return false end
  if is_command_view_active() then return false end
  if core.command_view and view == core.command_view then return false end
  if not (view:is(DocView) or (DocView and view:extends(DocView))) then
    return false
  end
  local doc = view.doc
  if not doc then return false end
  if core.command_view and doc == core.command_view.doc then
    return false
  end
  return true
end

local function get_active_view()
  local av = core.active_view
  if is_editor_docview(av) then
    return av
  end
  return nil
end

local function get_partial_symbol(opt_line, opt_col)
  local av = get_active_view()
  if not av or not av.doc then return "" end
  local doc = av.doc
  local line, col
  if opt_line and opt_col then
    line, col = opt_line, opt_col
  else
    line, col = doc:get_selection()
  end
  local line_text = doc.lines[line] or ""
  local before = line_text:sub(1, math.max(0, col - 1))
  local sym = before:match("([%a_!%$][%w_%-%$]*)$") or before:match("([%w_%-%$]+)$") or ""
  return sym
end

local function is_member_access_at(doc, line, col, partial_str)
  local before = (doc.lines[line] or ""):sub(1, math.max(0, col - 1))
  local prefix = before:sub(1, math.max(0, #before - #(partial_str or "")))
  if prefix:match("%.%s*$") or prefix:match("->%s*$") or prefix:match("::%s*$") then
    return true
  end
  local syn = (doc.syntax and doc.syntax.name or ""):lower()
  if syn == "lua" and prefix:match("[%w_%)%]]%s*:$") then
    return true
  end
  return false
end

local function is_snippet_item(it)
  if type(it) ~= "table" then return false end
  local info = type(it.info) == "string" and it.info:lower() or ""
  -- Never hide real LSP methods/functions/types that merely use snippet parameter placeholders
  if info == "method" or info == "function" or info == "constructor"
     or info == "class" or info == "field" or info == "property"
     or info == "variable" or info == "module" or info == "interface"
     or info == "struct" or info == "enum" or info == "constant" then
    return false
  end
  if info == "snippet" or info:find("snippet", 1, true) then return true end
  if it.is_snippet == true then return true end
  if it.snippet_fn ~= nil then return true end
  return false
end

local function reset_suggestions()
  local had_suggestions = #suggestions > 0
  suggestions_offset = 1
  suggestions_idx = 1
  suggestions = {}
  triggered_manually = false
  manual_snippet_session = false
  box_rect = { x = 0, y = 0, w = 0, h = 0 }

  local av = get_active_view()
  local doc = av and av.doc
  if autocomplete.on_close then
    autocomplete.on_close(doc, nil)
    autocomplete.on_close = nil
  end

  if had_suggestions then
    core.redraw = true
  end
end

local function pattern_to_canon(pattern)
  if type(pattern) ~= "string" then return nil end
  local p = pattern:lower()
  if p == "%.ya?ml$" or p == "%.ya%?ml$" or p == "%.yml$" or p == "%.yaml$" then
    return "yaml"
  end
  if p:find("dockerfile", 1, true) or p:find("docker%-compose", 1, true) then
    return "docker"
  end
  -- Extract literal extension from patterns like "%.cpp$", "%.py$", "%.c%+%+$"
  local ext = p:match("^%%%.([%a%d_]+)%$$")
  if ext and EXT_TO_CANON[ext] then
    return EXT_TO_CANON[ext]
  end
  if p == "%.c%+%+%$" or p == "%.h%+%+%$" then return "cpp" end
  local lk = p:match("^__lang_key__:(.+)$")
  if lk then return lk end
  return nil
end

local function matches_filter(filename, syntax_name, pattern)
  if not pattern or pattern == ".*" then return true end
  if type(pattern) == "table" then
    for _, p in ipairs(pattern) do
      if matches_filter(filename, syntax_name, p) then return true end
    end
    return false
  end

  local fn = filename or ""
  local fn_low = fn:lower()
  local has_ext = false
  local file_ext = nil
  if fn_low ~= "" then
    local base = fn_low:match("([^/\\]+)$") or fn_low
    file_ext = base:match("%.([^%.]+)$")
    has_ext = (file_ext ~= nil and file_ext ~= "") or base == "dockerfile"
  end

  -- Special internal open-docs bucket tag for extensionless / custom syntaxes
  if type(pattern) == "string" and pattern:sub(1, 13) == "__lang_key__:" then
    return doc_lang_key(filename, syntax_name) == pattern:sub(14)
  end

  -- 1. Case-insensitive exact Lua pattern match on filename
  if fn_low ~= "" then
    local pat_low = pattern:lower()
    -- Handle unescaped `ya?ml` in legacy patterns safely
    local ok, hit = pcall(function() return fn_low:find(pat_low) end)
    if ok and hit then return true end
    -- If file has a known extension, strictly reject non-matching extension patterns
    -- (Never let canonical alias fallback cross-contaminate e.g. C++ `%.h$` into `.c` files!)
    if has_ext and (EXT_TO_CANON[file_ext or ""] or fn_low:match("dockerfile$")) then
      return false
    end
  end

  -- 2. Strict canonical syntax fallback ONLY for unsaved / extensionless buffers
  if syntax_name and syntax_name ~= "" then
    local s_canon = SYN_TO_CANON[syntax_name:lower()]
    local p_canon = pattern_to_canon(pattern)
    if s_canon and p_canon then
      return s_canon == p_canon
    end
  end
  return false
end

autocomplete.matches_filter = matches_filter
autocomplete.doc_lang_key = doc_lang_key

local function update_suggestions(opt_line, opt_col)
  local av = get_active_view()
  if not av or not av.doc then return end
  local doc = av.doc
  local filename = doc.filename or ""
  local syntax_name = doc.syntax and doc.syntax.name or ""

  -- Detect member access (`.`, `->`, `::`, Lua `:`) and import contexts
  local line, col
  if opt_line and opt_col then
    line, col = opt_line, opt_col
  else
    line, col = doc:get_selection()
  end
  local import_ctx = (import_ac and config.plugins.autocomplete.import_autocomplete ~= false)
    and import_ac.detect_context(doc, line, col) or nil
  local is_strict_import = import_ctx ~= nil and import_ctx.strict == true
  if import_ctx and import_ctx.partial ~= nil then
    partial = import_ctx.partial
  end
  local is_member_access = (not import_ctx) and is_member_access_at(doc, line, col, partial)

  local all_items = {}
  local has_lsp_items = false
  local allow_snippets = (config.plugins.autocomplete.snippets_on_manual_only == false) or manual_snippet_session

  -- 0. Project-local import & export helper (instant, works before LSP warms up)
  if import_ac and config.plugins.autocomplete.import_autocomplete ~= false then
    local imp_items, _ = import_ac.get_suggestions(doc, line, col, import_ctx)
    for _, it in ipairs(imp_items) do
      table.insert(all_items, it)
    end
  end

  -- 1. LSP completions first (authoritative semantic results from Pyright / TSServer / etc.)
  for _, v in pairs(autocomplete.map_manually) do
    if matches_filter(filename, syntax_name, v.files) then
      for _, item in pairs(v.items) do
        if allow_snippets or not is_snippet_item(item) then
          table.insert(all_items, item)
        end
        has_lsp_items = true
      end
    end
  end

  if is_strict_import then
    -- In import statements (`from X import `, `import { } from "./X"`, `"./"`), never mix keywords or buffer noise
    if #all_items == 0 then
      suggestions = {}
      core.redraw = true
      return
    end
  elseif is_member_access then
    -- After '.', never fall back to syntax keywords (dict/list/str) or arbitrary buffer words
    if not has_lsp_items then
      suggestions = {}
      core.redraw = true
      return
    end
  else
    -- 2. Direct syntax keyword symbols for instantaneous matching
    if doc.syntax and doc.syntax.symbols then
      for sym, sym_type in pairs(doc.syntax.symbols) do
        local label = (type(sym_type) == "string" and #sym_type > 0) and sym_type or "Keyword"
        table.insert(all_items, setmetatable({ text = sym, info = label }, mt))
      end
    end

    -- 3. Registered plugins, snippets (manual Ctrl+Space by default), and open-docs symbols
    for _, v in pairs(autocomplete.map) do
      if matches_filter(filename, syntax_name, v.files) then
        for _, item in pairs(v.items) do
          if allow_snippets or not is_snippet_item(item) then
            table.insert(all_items, item)
          end
        end
      end
    end
  end

  if #all_items == 0 then
    suggestions = {}
    core.redraw = true
    return
  end

  local use_ml = ml_ranker ~= nil and config.plugins.autocomplete.ml_ranking ~= false
  local ml_ctx = use_ml and ml_ranker.extract_context(doc, line, col, partial, {
    is_import = is_strict_import or (import_ctx ~= nil),
    is_member = is_member_access,
  }) or nil

  local needle = partial or ""
  local max_sug = config.plugins.autocomplete.max_suggestions or 100
  local filtered = {}

  if #needle == 0 then
    filtered = all_items
    if use_ml then
      ml_ranker.rank(filtered, ml_ctx)
    end
  else
    local lower_needle = needle:lower()
    local exact = {}
    local prefix = {}
    local substr = {}
    local rest = {}

    for _, it in ipairs(all_items) do
      local text = tostring(it.text or it)
      local ltext = it._ltext
      if not ltext then
        ltext = text:lower()
        if type(it) == "table" then it._ltext = ltext end
      end
      if ltext == lower_needle then
        table.insert(exact, it)
      elseif ltext:sub(1, #lower_needle) == lower_needle then
        table.insert(prefix, it)
      elseif ltext:find(lower_needle, 1, true) then
        table.insert(substr, it)
      else
        table.insert(rest, it)
      end
    end

    if use_ml then
      ml_ranker.rank(exact, ml_ctx)
      ml_ranker.rank(prefix, ml_ctx)
      ml_ranker.rank(substr, ml_ctx)
    else
      local function sort_snippets_first(a, b)
        local a_is_snip = (a.info == "Snippet" or a.info == "Tailwind") and 1 or 0
        local b_is_snip = (b.info == "Snippet" or b.info == "Tailwind") and 1 or 0
        if a_is_snip ~= b_is_snip then return a_is_snip > b_is_snip end
        return (a._ltext or tostring(a.text):lower()) < (b._ltext or tostring(b.text):lower())
      end

      table.sort(exact, sort_snippets_first)
      table.sort(prefix, sort_snippets_first)
      table.sort(substr, sort_snippets_first)
    end

    for _, it in ipairs(exact) do table.insert(filtered, it) end
    for _, it in ipairs(prefix) do table.insert(filtered, it) end
    for _, it in ipairs(substr) do table.insert(filtered, it) end

    if #rest > 0 and #filtered < max_sug then
      local fuzzy_res = common.fuzzy_match(rest, needle)
      for _, it in ipairs(fuzzy_res) do
        table.insert(filtered, it)
      end
    end
  end

  suggestions = {}
  local seen = {}
  local count = 0

  for _, it in ipairs(filtered) do
    local text = tostring(it.text or it)
    if not seen[text] then
      seen[text] = true
      count = count + 1
      table.insert(suggestions, it)
      if count >= max_sug then break end
    end
  end

  suggestions_idx = 1
  suggestions_offset = 1
  core.redraw = true
end

local function get_suggestions_rect(av)
  if #suggestions == 0 then
    return 0, 0, 0, 0
  end

  local line, col = av.doc:get_selection()
  local start_col = math.max(1, col - #partial)
  local lx, ly = av:get_line_screen_position(line)
  local col_x = av:get_col_x_offset(line, start_col)
  local x = lx + col_x
  local y = ly
  local lh = av:get_line_height()
  local font = av:get_font()
  local th = font:get_height()

  local ah = config.plugins.autocomplete.max_height or 9
  local show_count = math.min(#suggestions, ah)

  -- Calculate dynamic width strictly according to the length of visible suggestions and selected item
  local max_width = 0
  local start_index = suggestions_offset
  local end_index = math.min(#suggestions, start_index + show_count - 1)
  for i = start_index, end_index do
    local s = suggestions[i]
    if s then
      local text = tostring(s.text or s)
      local item_w = font:get_width(text) + (s.color and 18 * SCALE or 0)
      local info_lbl = s.info and tostring(s.info) or ""
      if s._ml_star then
        info_lbl = (#info_lbl > 0) and ("★ " .. info_lbl) or "★"
      end
      if #info_lbl > 0 then
        item_w = item_w + style.font:get_width(info_lbl) + (style.padding.x * 4) + (10 * SCALE)
      else
        item_w = item_w + (style.padding.x * 3) + (8 * SCALE)
      end
      max_width = math.max(max_width, item_w)
    end
  end

  local cur_s = suggestions[suggestions_idx]
  if cur_s then
    local text = tostring(cur_s.text or cur_s)
    local item_w = font:get_width(text) + (cur_s.color and 18 * SCALE or 0)
    if cur_s.info and #tostring(cur_s.info) > 0 then
      item_w = item_w + style.font:get_width(tostring(cur_s.info)) + (style.padding.x * 4) + (10 * SCALE)
    else
      item_w = item_w + (style.padding.x * 3) + (8 * SCALE)
    end
    max_width = math.max(max_width, item_w)
  end

  -- Dynamic floor based on footer text to prevent overlap while remaining compact
  local footer_text = "Suggestions " .. tostring(suggestions_idx) .. "/" .. tostring(#suggestions)
  local min_footer_w = style.font:get_width(footer_text) + (style.padding.x * 4) + (16 * SCALE)
  local dynamic_min = math.max(100 * SCALE, min_footer_w)
  max_width = math.max(dynamic_min, max_width)

  local max_allowed = math.max(dynamic_min, core.root_view.size.x - 20)
  if max_width > max_allowed then
    max_width = max_allowed
  end

  local item_h = th + style.padding.y
  local total_height = show_count * item_h + item_h + (style.padding.y * 2)

  local bottom_margin = ((core.status_view and core.status_view.visible and core.status_view.size.y) or 0) + 10 * SCALE
  local left_margin = 10
  if package.loaded["plugins.activity_bar"] then
    left_margin = math.max(left_margin, 48 * SCALE + 6 * SCALE)
  end

  local final_x = x - style.padding.x
  if final_x + max_width > core.root_view.size.x - 10 then
    final_x = math.max(left_margin, core.root_view.size.x - max_width - 10)
  end
  if final_x < left_margin then final_x = left_margin end

  local final_y = y + lh + 2
  if final_y + total_height > core.root_view.size.y - bottom_margin then
    final_y = math.max(10, y - total_height - 2)
  end

  box_rect.x = final_x
  box_rect.y = final_y
  box_rect.w = max_width
  box_rect.h = total_height

  return box_rect.x, box_rect.y, box_rect.w, box_rect.h
end

local function wrap_line(line, max_chars)
  max_chars = math.max(1, math.floor(tonumber(max_chars) or 15))
  if #line <= max_chars then return line end
  local lines = {}
  local pos = 1
  local len = #line
  local indent = line:match("^%s+") or ""
  if #indent >= max_chars - 2 then indent = "" end
  local step = math.max(1, max_chars - #indent)
  while pos <= len do
    local chunk_len = (pos == 1) and max_chars or step
    local end_pos = math.min(len, pos + chunk_len - 1)
    local seg = line:sub(pos, end_pos)
    if end_pos < len then
      local last_ch = seg:sub(-1)
      local next_ch = line:sub(end_pos + 1, end_pos + 1)
      if not last_ch:match("%s") and not next_ch:match("%s") then
        seg = seg .. "-"
      end
    end
    lines[#lines + 1] = (pos == 1) and seg or (indent .. seg)
    pos = end_pos + 1
  end
  return lines
end

local previous_scale = SCALE
local desc_font = style.code_font:copy(
  (config.plugins.autocomplete.desc_font_size or 12) * SCALE
)
local function draw_description_box(text, av, sx, sy, sw, sh)
  if previous_scale ~= SCALE then
    desc_font = style.code_font:copy(
      (config.plugins.autocomplete.desc_font_size or 12) * SCALE
    )
    previous_scale = SCALE
  end

  local font = desc_font
  local lh = font:get_height()
  local y = sy + style.padding.y
  local x = sx + sw + style.padding.x / 2
  local width = 0
  local char_width = font:get_width(" ")
  if not char_width or char_width <= 0 then char_width = 7 * SCALE end
  local draw_left = false

  local max_chars = 0
  if sx - av.position.x < av.size.x - (sx - av.position.x) - sw then
    max_chars = (((av.size.x + av.position.x) - x) / char_width) - 4
  else
    draw_left = true
    max_chars = ((sx - av.position.x - style.padding.x - style.scrollbar_size) / char_width) - 4
  end
  max_chars = math.max(15, math.floor(max_chars))

  local lines = {}
  for line in string.gmatch(text .. "\n", "(.-)\n") do
    local wrapper_lines = wrap_line(line, max_chars)
    if type(wrapper_lines) == "table" then
      for _, wrapped_line in pairs(wrapper_lines) do
        width = math.max(width, font:get_width(wrapped_line))
        table.insert(lines, wrapped_line)
      end
    else
      width = math.max(width, font:get_width(line))
      table.insert(lines, line)
    end
  end

  if draw_left then
    x = sx - width - (style.padding.x * 2) - 4
  end

  local left_limit = 10
  if package.loaded["plugins.activity_bar"] then
    left_limit = math.max(left_limit, 48 * SCALE + 6 * SCALE)
  end
  if x < left_limit then x = left_limit end
  if x + width + style.padding.x * 2 > core.root_view.size.x - 10 then
    x = math.max(left_limit, core.root_view.size.x - width - style.padding.x * 2 - 10)
  end

  local desc_box_h = #lines * lh + (style.padding.y * 2)
  local desc_y = sy
  local bottom_limit = core.root_view.size.y - (((core.status_view and core.status_view.visible and core.status_view.size.y) or 0) + 10 * SCALE)
  if desc_y + desc_box_h > bottom_limit then
    desc_y = math.max(10, bottom_limit - desc_box_h)
  end
  y = desc_y + style.padding.y

  local bg_color = style.background2 or style.background3 or _COLOR_CACHE_3
  local border_color = style.divider or _COLOR_CACHE_11

  desc_rect.x = x - 1
  desc_rect.y = desc_y - 1
  desc_rect.w = width + (style.padding.x * 2) + 2
  desc_rect.h = desc_box_h + 2
  renderer.draw_rect(desc_rect.x, desc_rect.y, desc_rect.w, desc_rect.h, border_color)
  renderer.draw_rect(x, desc_y, width + (style.padding.x * 2), desc_box_h, bg_color)

  for _, line in pairs(lines) do
    common.draw_text(font, style.text, line, "left", x + style.padding.x, y, width, lh)
    y = y + lh
  end
end

local function draw_suggestions_box(av)
  if #suggestions <= 0 then return end

  -- Direct unclipped overlay rendering
  desc_rect.x, desc_rect.y, desc_rect.w, desc_rect.h = 0, 0, 0, 0
  core.push_clip_rect(0, 0, core.root_view.size.x, core.root_view.size.y)

  local ok, err = pcall(function()
  local ah = config.plugins.autocomplete.max_height or 9
  local rx, ry, rw, rh = get_suggestions_rect(av)
  local bg_color = style.background3 or _COLOR_CACHE_8
  local border_color = style.divider or style.accent or _COLOR_CACHE_10

  -- Drop shadow & card container
  renderer.draw_rect(rx - 1, ry - 1, rw + 2, rh + 2, border_color)
  renderer.draw_rect(rx, ry, rw, rh, bg_color)

  local font = av:get_font()
  local lh = font:get_height() + style.padding.y
  local y = ry + style.padding.y / 2
  local show_count = math.min(#suggestions, ah)
  local start_index = suggestions_offset

  for i = start_index, start_index + show_count - 1 do
    if not suggestions[i] then break end
    local s = suggestions[i]
    local info_text = s.info or ""
    if s._ml_star then
      info_text = (#info_text > 0) and ("★ " .. info_text) or "★"
    end
    local info_size = #info_text > 0 and (style.font:get_width(info_text) + style.padding.x * 2) or style.padding.x
    local is_selected = (i == suggestions_idx)
    local color = is_selected and (style.accent or _COLOR_CACHE_6) or style.text

    if is_selected then
      local hl_color = style.line_highlight or style.background or _COLOR_CACHE_12
      renderer.draw_rect(rx, y, rw, lh, hl_color)
      renderer.draw_rect(rx, y, 3 * SCALE, lh, style.accent or _COLOR_CACHE_6)
    end

    local item_start_x = rx + style.padding.x + (is_selected and 3 * SCALE or 0)

    -- Render Color Swatch (e.g. for Tailwind CSS colors)
    if s.color then
      local swatch_size = 11 * SCALE
      local swatch_y = y + (lh - swatch_size) / 2
      renderer.draw_rect(item_start_x - 1, swatch_y - 1, swatch_size + 2, swatch_size + 2, style.divider or _COLOR_CACHE_0)
      renderer.draw_rect(item_start_x, swatch_y, swatch_size, swatch_size, s.color)
      item_start_x = item_start_x + swatch_size + 6 * SCALE
    end

    local max_item_text_w = math.max(0, (rx + rw - info_size - style.padding.x / 2) - item_start_x)
    core.push_clip_rect(item_start_x, y, max_item_text_w, lh)
    local x_adv = common.draw_text(font, color, s.text, "left", item_start_x, y, max_item_text_w, lh)
    core.pop_clip_rect()

    if x_adv > rx + rw - info_size then
      local ellipsis_size = font:get_width("…")
      local ell_x = rx + rw - info_size - ellipsis_size
      renderer.draw_rect(ell_x, y, ellipsis_size, lh, is_selected and (style.line_highlight or style.background) or bg_color)
      common.draw_text(font, color, "…", "left", ell_x, y, ellipsis_size, lh)
    end

    if #info_text > 0 then
      local badge_color = style.dim
      if s._ml_star then
        badge_color = style.warn or _COLOR_CACHE_2
      elseif info_text:lower():find("snippet") then
        badge_color = is_selected and (style.accent or _COLOR_CACHE_6) or _COLOR_CACHE_7
      elseif info_text:lower():find("tailwind") or info_text:lower():find("color") then
        badge_color = _COLOR_CACHE_9
      elseif info_text:lower():find("func") or info_text:lower():find("method") then
        badge_color = _COLOR_CACHE_2
      elseif info_text:lower():find("keyword") then
        badge_color = _COLOR_CACHE_4
      elseif info_text:lower():find("type") or info_text:lower():find("struct") then
        badge_color = _COLOR_CACHE_1
      end
      common.draw_text(style.font, badge_color, info_text, "right", rx, y, rw - style.padding.x, lh)
    end

    y = y + lh

    if is_selected then
      if s.onhover then
        s.onhover(suggestions_idx, s)
        s.onhover = nil
      end
      if s.desc and #s.desc > 0 then
        draw_description_box(s.desc, av, rx, ry, rw, rh)
      end
    end
  end

  -- Status Footer
  renderer.draw_rect(rx, y, rw, 1, style.caret or style.accent)
  renderer.draw_rect(rx, y + 1, rw, lh, style.background or _COLOR_CACHE_5)
  common.draw_text(style.font, style.accent or _COLOR_CACHE_6, "Suggestions", "left", rx + style.padding.x, y + 1, rw, lh)
    common.draw_text(
      style.font,
      style.accent or _COLOR_CACHE_6,
      tostring(suggestions_idx) .. "/" .. tostring(#suggestions),
      "right",
      rx, y + 1, rw - style.padding.x, lh
    )
  end)
  core.pop_clip_rect()
  if not ok then
    core.log_quiet("autocomplete draw error: %s", tostring(err))
  end
end

local _cached_assessment_mod = nil
local _assessment_checked = false
local function is_assessment_active()
  if not _assessment_checked then
    _assessment_checked = true
    local ok, mod = pcall(require, "plugins.leetcode_assessment")
    if ok and mod then _cached_assessment_mod = mod end
  end
  return _cached_assessment_mod ~= nil and _cached_assessment_mod.is_active and _cached_assessment_mod.is_active() or false
end

local function is_lsp_disabled()
  if config.plugins.autocomplete.follow_lsp_state == false then return false end
  return config.plugins.lsp ~= nil and config.plugins.lsp.is_enabled == false
end

local function show_autocomplete(opt_line, opt_col)
  if is_lsp_disabled() then
    if #suggestions > 0 then reset_suggestions() end
    return
  end
  local av = get_active_view()
  if av and av.doc and not is_command_view_active() and not is_assessment_active() then
    local line, col
    if opt_line and opt_col then
      line, col = opt_line, opt_col
    else
      line, col = av.doc:get_selection()
    end
    local import_ctx = (import_ac and config.plugins.autocomplete.import_autocomplete ~= false)
      and import_ac.detect_context(av.doc, line, col) or nil
    if import_ctx and import_ctx.strict then
      partial = import_ctx.partial or ""
      update_suggestions(line, col)
      last_line, last_col = line, col
      return
    end
    partial = get_partial_symbol(line, col)
    local is_member_access = is_member_access_at(av.doc, line, col, partial)
    if is_member_access and not triggered_manually then
      -- Clear stale non-LSP popup; LSP completion will reopen with real member symbols
      reset_suggestions()
      return
    end
    local min_len = config.plugins.autocomplete.min_len or 1

    if #partial >= min_len or triggered_manually then
      update_suggestions(line, col)
      last_line, last_col = line, col
    else
      reset_suggestions()
    end
  else
    reset_suggestions()
  end
end

-- Input hooks
local on_text_input = RootView.on_text_input
RootView.on_text_input = function(self, text)
  on_text_input(self, text)
  -- Note: Doc:raw_insert already triggers show_autocomplete() on keystroke,
  -- so we only need to reset when command view is entered, avoiding duplicate runs.
  if is_command_view_active() and #suggestions > 0 then
    reset_suggestions()
  end
end

-- Intercept mouse pressed on RootView to select suggestions or prevent click-through (including over tabs/dividers)
local old_root_view_on_mouse_pressed = RootView.on_mouse_pressed
RootView.on_mouse_pressed = function(self, button, x, y, clicks)
  if #suggestions > 0 and box_rect.w > 0 and box_rect.h > 0 then
    if point_in_rect(x, y, box_rect) then
      if button == "left" then
        local av = get_active_view()
        local font = av and av:get_font() or style.font
        local lh = font:get_height() + style.padding.y
        local rel_y = y - (box_rect.y + style.padding.y / 2)
        local idx_offset = math.floor(rel_y / lh)
        local ah = config.plugins.autocomplete.max_height or 9
        local show_count = math.min(#suggestions, ah)
        local clicked_idx = suggestions_offset + idx_offset
        if idx_offset >= 0 and idx_offset < show_count and clicked_idx >= 1 and clicked_idx <= #suggestions then
          suggestions_idx = clicked_idx
          command.perform("autocomplete:complete")
          return true
        end
      end
      -- Intercept all other mouse clicks inside box_rect (right/middle/header/footer) to prevent clicking through
      return true
    elseif point_in_rect(x, y, desc_rect) then
      -- Consume clicks inside description popup instead of clicking background view/tabs
      return true
    else
      -- Click was outside autocomplete & description popups: dismiss cleanly
      reset_suggestions()
      desc_rect.x, desc_rect.y, desc_rect.w, desc_rect.h = 0, 0, 0, 0
    end
  end
  return old_root_view_on_mouse_pressed(self, button, x, y, clicks)
end

-- Intercept mouse wheel on RootView to scroll autocomplete list without scrolling underlying document
local old_root_view_on_mouse_wheel = RootView.on_mouse_wheel
RootView.on_mouse_wheel = function(self, y_delta, x_delta, ...)
  if #suggestions > 0 and box_rect.w > 0 and box_rect.h > 0 then
    local mx, my = self.mouse.x, self.mouse.y
    if point_in_rect(mx, my, desc_rect) then
      return true
    end
    if point_in_rect(mx, my, box_rect) then
      local ah = config.plugins.autocomplete.max_height or 9
      if y_delta > 0 then
        -- Scroll up
        if suggestions_idx > 1 then
          suggestions_idx = suggestions_idx - 1
          if suggestions_idx < suggestions_offset then
            suggestions_offset = suggestions_idx
          end
          core.redraw = true
        end
      elseif y_delta < 0 then
        -- Scroll down
        if suggestions_idx < #suggestions then
          suggestions_idx = suggestions_idx + 1
          if suggestions_idx >= suggestions_offset + ah then
            suggestions_offset = suggestions_offset + 1
          end
          core.redraw = true
        end
      end
      return true -- Consumed! Do not scroll underlying docview
    end
  end
  return old_root_view_on_mouse_wheel(self, y_delta, x_delta, ...)
end

-- Intercept mouse move on RootView to highlight hovered suggestion without hover bleed-through
local old_root_view_on_mouse_moved = RootView.on_mouse_moved
RootView.on_mouse_moved = function(self, x, y, dx, dy)
  if #suggestions > 0 and box_rect.w > 0 and box_rect.h > 0 then
    if point_in_rect(x, y, box_rect) then
      self.mouse.x, self.mouse.y = x, y
      local av = get_active_view()
      local font = av and av:get_font() or style.font
      local lh = font:get_height() + style.padding.y
      local rel_y = y - (box_rect.y + style.padding.y / 2)
      local idx_offset = math.floor(rel_y / lh)
      local ah = config.plugins.autocomplete.max_height or 9
      local show_count = math.min(#suggestions, ah)
      if idx_offset >= 0 and idx_offset < show_count then
        local hovered_idx = suggestions_offset + idx_offset
        if hovered_idx >= 1 and hovered_idx <= #suggestions and hovered_idx ~= suggestions_idx then
          suggestions_idx = hovered_idx
          core.redraw = true
        end
      end
      core.request_cursor("arrow")
      return true
    elseif point_in_rect(x, y, desc_rect) then
      self.mouse.x, self.mouse.y = x, y
      core.request_cursor("arrow")
      return true
    end
  end
  return old_root_view_on_mouse_moved(self, x, y, dx, dy)
end

local function advance_insert_pos(line, col, text)
  if not text or text == "" then return line, col end
  local nl, last_nl = 0, 0
  for pos in text:gmatch("()\n") do
    nl = nl + 1
    last_nl = pos
  end
  if nl == 0 then
    return line, col + #text
  end
  return line + nl, (#text - last_nl) + 1
end

local doc_raw_insert = Doc.raw_insert
function Doc:raw_insert(line, col, text, undo_stack, time)
  doc_raw_insert(self, line, col, text, undo_stack, time)
  if core.active_view and core.active_view.doc ~= self then return end
  local av = get_active_view()
  if av and av.doc == self and not is_command_view_active() then
    -- Doc:raw_insert runs BEFORE Doc:text_input calls move_to_cursor; pass exact post-insert cursor!
    local l_after, c_after = advance_insert_pos(line, col, text)
    show_autocomplete(l_after, c_after)
  end
end

local doc_raw_remove = Doc.raw_remove
function Doc:raw_remove(line1, col1, line2, col2, undo_stack, time)
  doc_raw_remove(self, line1, col1, line2, col2, undo_stack, time)
  if core.active_view and core.active_view.doc ~= self then return end
  local av = get_active_view()
  if av and av.doc == self and not is_command_view_active() then
    -- Doc:raw_remove runs BEFORE cursor updates; pass exact post-remove cursor!
    show_autocomplete(line1, col1)
  elseif #suggestions > 0 then
    reset_suggestions()
  end
end

local root_view_update = RootView.update
RootView.update = function(self, ...)
  root_view_update(self, ...)
  local av = get_active_view()
  if not av or is_command_view_active() or is_assessment_active() then
    if #suggestions > 0 then
      reset_suggestions()
      desc_rect.x, desc_rect.y, desc_rect.w, desc_rect.h = 0, 0, 0, 0
    end
    return
  end
  if av and av.doc and #suggestions > 0 then
    local line, col = av.doc:get_selection()
    if last_line and last_col then
      if line ~= last_line or col < last_col - #partial - 1 or col > last_col + 20 then
        reset_suggestions()
        desc_rect.x, desc_rect.y, desc_rect.w, desc_rect.h = 0, 0, 0, 0
      end
    end
  end
end

-- Guaranteed Overlay Draw (Runs immediately after full RootView renders)
local root_view_draw = RootView.draw
RootView.draw = function(self, ...)
  root_view_draw(self, ...)
  local av = get_active_view()
  if av and #suggestions > 0 and not is_command_view_active() and not is_assessment_active() then
    draw_suggestions_box(av)
  elseif #suggestions > 0 and (is_command_view_active() or is_assessment_active()) then
    reset_suggestions()
    desc_rect.x, desc_rect.y, desc_rect.w, desc_rect.h = 0, 0, 0, 0
  end
end

if CommandView_ok and CommandView.enter then
  local old_cv_enter = CommandView.enter
  function CommandView:enter(...)
    reset_suggestions()
    return old_cv_enter(self, ...)
  end
end

-- Public APIs
function autocomplete.open(on_close)
  if is_lsp_disabled() then
    reset_suggestions()
    return
  end
  triggered_manually = true
  if on_close then
    autocomplete.on_close = on_close
  end

  local av = get_active_view()
  if av and av.doc and not is_command_view_active() then
    partial = get_partial_symbol()
    last_line, last_col = av.doc:get_selection()
    update_suggestions()
  end
end

function autocomplete.close()
  reset_suggestions()
end

function autocomplete.is_open()
  return #suggestions > 0
end

function autocomplete.complete(completions, on_close)
  if is_lsp_disabled() then
    reset_suggestions()
    return
  end
  local keep_manual = manual_snippet_session
  reset_suggestions()
  manual_snippet_session = keep_manual
  autocomplete.map_manually = {}
  autocomplete.add(completions, true)
  autocomplete.open(on_close)
end

function autocomplete.can_complete()
  if is_lsp_disabled() then return false end
  if #partial >= (config.plugins.autocomplete.min_len or 1) then return true end
  local av = get_active_view()
  if av and av.doc and import_ac and config.plugins.autocomplete.import_autocomplete ~= false then
    local line, col = av.doc:get_selection()
    local ctx = import_ac.detect_context(av.doc, line, col)
    if ctx and ctx.strict then return true end
  end
  return false
end

-- Key Commands
local function predicate()
  local av = get_active_view()
  return av ~= nil and #suggestions > 0 and not is_command_view_active(), av
end


command.add(nil, {
  ["autocomplete:trigger"] = function()
    if is_lsp_disabled() then
      reset_suggestions()
      return
    end
    manual_snippet_session = true
    autocomplete.open()
    local av = core.active_view
    if av and av.doc then
      -- If LSP is installed, explicitly command it to fetch and append its items to the menu
      if command.is_valid("lsp:complete") then
        command.perform("lsp:complete")
      end
    end
  end,
  ["autocomplete:reset-ml-model"] = function()
    if ml_ranker and ml_ranker.reset then
      ml_ranker.reset()
      core.log("[IntelliSense ML] Model cleared.")
    end
  end,
  ["autocomplete:ml-stats"] = function()
    if ml_ranker and ml_ranker.stats then
      local st = ml_ranker.stats()
      core.log("[IntelliSense ML] %d languages, %d symbols, %d contexts (dirty=%s)", st.langs, st.symbols, st.contexts, tostring(st.dirty))
    end
  end,
})

command.add(predicate, {
  ["autocomplete:complete"] = function(dv)
    local doc = dv.doc
    local item = suggestions[suggestions_idx]
    if not item then return end
    if ml_ranker and config.plugins.autocomplete.ml_ranking ~= false then
      local ml_line, ml_col = doc:get_selection()
      local ml_ctx = ml_ranker.extract_context(doc, ml_line, ml_col, get_partial_symbol())
      ml_ranker.record(item.text, ml_ctx)
    end
    local inserted = false
    if item.onselect then
      inserted = item.onselect(suggestions_idx, item)
    end
    if not inserted then
      local current_partial = get_partial_symbol()
      local sz = #current_partial

      for _, line1, col1, line2, _ in doc:get_selections(true) do
        local n = col1 - 1
        local line = doc.lines[line1]
        for i = 1, sz + 1 do
          local j = sz - i
          local subline = line:sub(n - j, n)
          local subpartial = current_partial:sub(i, -1)
          if subpartial == subline then
            doc:remove(line1, col1, line2, n - j)
            break
          end
        end
      end

      doc:text_input(item.text)
    end
    reset_suggestions()
  end,

  ["autocomplete:previous"] = function()
    if #suggestions == 0 then return end
    suggestions_idx = (suggestions_idx - 2) % #suggestions + 1
    local ah = math.min(config.plugins.autocomplete.max_height or 9, #suggestions)
    if suggestions_offset > suggestions_idx then
      suggestions_offset = suggestions_idx
    elseif suggestions_offset + ah < suggestions_idx + 1 then
      suggestions_offset = suggestions_idx - ah + 1
    end
    core.redraw = true
  end,

  ["autocomplete:next"] = function()
    if #suggestions == 0 then return end
    suggestions_idx = (suggestions_idx % #suggestions) + 1
    local ah = math.min(config.plugins.autocomplete.max_height or 9, #suggestions)
    if suggestions_offset + ah < suggestions_idx + 1 then
      suggestions_offset = suggestions_idx - ah + 1
    elseif suggestions_offset > suggestions_idx then
      suggestions_offset = suggestions_idx
    end
    core.redraw = true
  end,

  ["autocomplete:cancel"] = function()
    reset_suggestions()
  end,
})

keymap.add {
  ["ctrl+space"] = "autocomplete:trigger",
  ["tab"]    = "autocomplete:complete",
  ["return"] = "autocomplete:complete",
  ["up"]     = "autocomplete:previous",
  ["down"]   = "autocomplete:next",
  ["escape"] = "autocomplete:cancel",
}

-- Test/introspection hooks (lightweight, read-only)
autocomplete._is_snippet_item = is_snippet_item
autocomplete._get_suggestions = function() return suggestions end

return autocomplete
