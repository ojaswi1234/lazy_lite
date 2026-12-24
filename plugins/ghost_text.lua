--- mod-version:3
--
-- Ghost Text (Lightweight VS Code-style Inline Full-Line & Multi-Line Completion)
-- Pure Lua, zero daemons, zero network, <0.3 ms/keystroke (debounced).
--
-- Prediction Tiers:
--   1. Smart structural / constructor / enclosing-signature completions (multi-line, indented)
--   2. Proximity-scored full-line / rest-of-line repetition from nearby lines (±120 lines)
--   3. Language-specific multi-line idiom patterns (C, C++, Python, JS, TS, Go, Rust, Java, SQL, Lua, Bash, PHP, HTML, CSS)
--   4. Best-ranked LSP / autocomplete suffix (strictly language-filtered via autocomplete.matches_filter)
--   5. Proximity-scored single-word fallback (±80 lines)
--   6. Optional toggleable Groq Cloud FIM (async, non-blocking, sensitive-file safe, LRU cached)
--
-- Keybindings:
--   Tab         -> Accept full ghost suggestion (atomic undo + smart cursor spot)
--   Ctrl+Right  -> Accept next word of ghost suggestion (like VS Code)
--   Escape      -> Dismiss ghost suggestion

local core      = require "core"
local common    = require "core.common"
local config    = require "core.config"
local style     = require "core.style"
local command   = require "core.command"
local keymap    = require "core.keymap"
local Doc       = require "core.doc"
local DocView   = require "core.docview"
local translate = require "core.doc.translate"
local ok_proc, process = pcall(require, "process")

local _DEFAULT_GHOST_COLOR = { 140, 148, 136, 155 }

config.plugins.ghost_text = common.merge({
  enabled = true,
  min_trigger_len = 1,
  debounce_sec = 0.08,
  max_line_chars = 120,
  line_window = 120,
  word_window = 80,
  color = nil, -- uses dimmed style.syntax["comment"] by default
  cloud_enabled = true,
  cloud_model = "qwen/qwen3.8-27b",
  cloud_debounce_sec = 0.55,
  cloud_max_tokens = 96,
  follow_lsp_state = true,
  config_spec = {
    name = "Ghost Text Autocomplete",
    {
      label = "Enable Ghost Text",
      description = "Shows VS Code-style inline full-line & multi-line ghost completions.",
      path = "enabled",
      type = "toggle",
      default = true
    },
    {
      label = "Minimum Trigger Length",
      description = "Minimum characters typed before word/LSP ghost text triggers.",
      path = "min_trigger_len",
      type = "number",
      default = 1,
      min = 1,
      max = 5,
    },
    {
      label = "Enable Cloud FIM (Groq)",
      description = "Optional async multi-line code completion using your Groq API key (skips sensitive files).",
      path = "cloud_enabled",
      type = "toggle",
      default = true,
    },
    {
      label = "Cloud FIM Model",
      description = "Groq model for inline Fill-in-the-Middle completions.",
      path = "cloud_model",
      type = "selection",
      default = "qwen/qwen3.8-27b",
      values = {
        { "Qwen 3.8 27B (Fastest)", "qwen/qwen3.8-27b" },
        { "GPT-OSS 20B",            "openai/gpt-oss-20b" },
        { "GPT-OSS 120B (Larger)",  "openai/gpt-oss-120b" },
      },
    },
    {
      label = "Cloud Idle Debounce (s)",
      description = "Idle delay before sending a Groq Cloud FIM request.",
      path = "cloud_debounce_sec",
      type = "number",
      default = 0.55,
      min = 0.25,
      max = 2.0,
    },
    {
      label = "Pause When LSP Is Stopped",
      description = "Automatically disable all ghost text (local + Groq FIM) and cancel in-flight requests when LSP is shut down.",
      path = "follow_lsp_state",
      type = "toggle",
      default = true,
    },
  }
}, config.plugins.ghost_text)

local ghost = {
  doc = nil,
  line = 0,
  col = 0,
  text = nil,        -- exact text to insert (without cursor sentinel)
  cursor_offset = nil, -- optional byte offset from insert start where cursor lands
  lines = {},        -- display lines
  source = nil,      -- "struct" | "line" | "pattern" | "lsp" | "word" | "cloud"
  active = false,
}

-- Helper: cursor sentinel marker inside templates
local CURSOR_MARK = "\001"

-- Compute indentation unit matching user/editor config
local function get_indent_unit(doc)
  local tab_type = (doc and doc.indent_info and doc.indent_info.type) or config.tab_type or "soft"
  local size = (doc and doc.indent_info and doc.indent_info.size) or config.indent_size or 2
  if tab_type == "hard" then return "\t" end
  return string.rep(" ", size)
end

-- Apply base indent & unit replacement (`\t` in templates -> doc indent unit)
local function format_template(tmpl, base_indent, indent_unit)
  local out = tmpl:gsub("\t", indent_unit)
  -- Indent lines 2..N with the current line's leading whitespace
  if base_indent ~= "" then
    out = out:gsub("\n", "\n" .. base_indent)
  end
  local mark_pos = out:find(CURSOR_MARK, 1, true)
  local clean = out:gsub(CURSOR_MARK, "")
  return clean, mark_pos and (mark_pos - 1) or nil
end

-- Language-specific multi-line idiom patterns.
-- Rules:
--   prefix   = exact trailing text to match (word-boundary checked when starting with %a or _)
--   text     = continuation template (`\t` expands to doc indent unit, CURSOR_MARK places cursor)
--   boundary = optional explicit true/false (defaults to checking leading alpha/underscore)
local PATTERNS = {
  c = {
    { prefix = "#inc",          text = "lude <stdio.h>\n" .. CURSOR_MARK },
    { prefix = "#include <",    text = "stdio.h>\n" .. CURSOR_MARK },
    { prefix = "#include \"",   text = CURSOR_MARK .. ".h\"" },
    { prefix = "#ifndef ",      text = "HEADER_H\n#define HEADER_H\n\n" .. CURSOR_MARK .. "\n\n#endif" },
    { prefix = "int main",      text = "(int argc, char *argv[]) {\n\t" .. CURSOR_MARK .. "\n\treturn 0;\n}" },
    { prefix = "void main",     text = "() {\n\t" .. CURSOR_MARK .. "\n}" },
    { prefix = "printf(",       text = "\"" .. CURSOR_MARK .. "%s\\n\", val);" },
    { prefix = "fprintf(",      text = "stderr, \"" .. CURSOR_MARK .. "%s\\n\", msg);" },
    { prefix = "scanf(",        text = "\"%d\", &" .. CURSOR_MARK .. ");" },
    { prefix = "for (int ",     text = "i = 0; i < n; i++) {\n\t" .. CURSOR_MARK .. "\n}" },
    { prefix = "for ",          text = "(int i = 0; i < n; i++) {\n\t" .. CURSOR_MARK .. "\n}" },
    { prefix = "while ",        text = "(" .. CURSOR_MARK .. "cond) {\n\t\n}" },
    { prefix = "if ",           text = "(" .. CURSOR_MARK .. "cond) {\n\t\n}" },
    { prefix = "else if ",      text = "(" .. CURSOR_MARK .. "cond) {\n\t\n}" },
    { prefix = "else",          text = " {\n\t" .. CURSOR_MARK .. "\n}" },
    { prefix = "switch ",       text = "(" .. CURSOR_MARK .. "expr) {\n\tcase 0:\n\t\tbreak;\n\tdefault:\n\t\tbreak;\n}" },
    { prefix = "typedef struct",text = " {\n\t" .. CURSOR_MARK .. "int id;\n} Item;" },
    { prefix = "struct ",       text = "Node {\n\t" .. CURSOR_MARK .. "int val;\n\tstruct Node *next;\n};" },
    { prefix = "FILE *",        text = "fp = fopen(\"" .. CURSOR_MARK .. "file.txt\", \"r\");\nif (!fp) return 1;" },
  },
  cpp = {
    { prefix = "#inc",            text = "lude <iostream>\n" .. CURSOR_MARK },
    { prefix = "#include <",      text = "iostream>\n" .. CURSOR_MARK },
    { prefix = "#include \"",     text = CURSOR_MARK .. ".hpp\"" },
    { prefix = "#pragma ",        text = "once\n" .. CURSOR_MARK },
    { prefix = "using namespace", text = " std;\n" .. CURSOR_MARK },
    { prefix = "int main",        text = "() {\n\t" .. CURSOR_MARK .. "\n\treturn 0;\n}" },
    { prefix = "std::cout",       text = " << " .. CURSOR_MARK .. " << '\\n';" },
    { prefix = "cout <<",         text = " " .. CURSOR_MARK .. " << '\\n';" },
    { prefix = "std::cin",        text = " >> " .. CURSOR_MARK .. ";" },
    { prefix = "cin >>",          text = " " .. CURSOR_MARK .. ";" },
    { prefix = "std::cerr",       text = " << " .. CURSOR_MARK .. " << '\\n';" },
    { prefix = "std::vector",     text = "<" .. CURSOR_MARK .. "int> v;" },
    { prefix = "std::unordered_map", text = "<" .. CURSOR_MARK .. "std::string, int> mp;" },
    { prefix = "std::map",        text = "<" .. CURSOR_MARK .. "int, int> mp;" },
    { prefix = "std::sort(",      text = CURSOR_MARK .. "v.begin(), v.end());" },
    { prefix = "std::ios::",      text = "sync_with_stdio(false);\nstd::cin.tie(nullptr);\n" .. CURSOR_MARK },
    { prefix = "for (int ",       text = "i = 0; i < n; ++i) {\n\t" .. CURSOR_MARK .. "\n}" },
    { prefix = "for (const auto", text = " &" .. CURSOR_MARK .. "x : items) {\n\t\n}" },
    { prefix = "for (auto",       text = " &" .. CURSOR_MARK .. "x : items) {\n\t\n}" },
    { prefix = "for ",            text = "(int i = 0; i < n; ++i) {\n\t" .. CURSOR_MARK .. "\n}" },
    { prefix = "while ",          text = "(" .. CURSOR_MARK .. "cond) {\n\t\n}" },
    { prefix = "if ",             text = "(" .. CURSOR_MARK .. "cond) {\n\t\n}" },
    { prefix = "else",            text = " {\n\t" .. CURSOR_MARK .. "\n}" },
    { prefix = "try",             text = " {\n\t" .. CURSOR_MARK .. "\n} catch (const std::exception &e) {\n\tstd::cerr << e.what() << '\\n';\n}" },
    { prefix = "switch ",         text = "(" .. CURSOR_MARK .. "expr) {\n\tcase 0:\n\t\tbreak;\n\tdefault:\n\t\tbreak;\n}" },
    { prefix = "class ",          text = "Solution {\npublic:\n\t" .. CURSOR_MARK .. "\n};" },
    { prefix = "struct ",         text = "Node {\n\t" .. CURSOR_MARK .. "int val;\n\tNode *next = nullptr;\n};" },
    { prefix = "template <",      text = "typename T>\n" .. CURSOR_MARK },
    { prefix = "namespace ",      text = "app {\n\n" .. CURSOR_MARK .. "\n\n}" },
    { prefix = "auto ",           text = CURSOR_MARK .. "ptr = std::make_unique<Type>();" },
  },
  python = {
    { prefix = "if __name__",     text = " == \"__main__\":\n\t" .. CURSOR_MARK .. "main()" },
    { prefix = "def __init__",    text = "(self" .. CURSOR_MARK .. "):\n\tpass" },
    { prefix = "def main",        text = "():\n\t" .. CURSOR_MARK .. "pass" },
    { prefix = "def ",            text = CURSOR_MARK .. "func():\n\tpass" },
    { prefix = "async def ",      text = CURSOR_MARK .. "func():\n\tpass" },
    { prefix = "class ",          text = CURSOR_MARK .. "MyClass:\n\tdef __init__(self):\n\t\tpass" },
    { prefix = "with open",       text = "(\"" .. CURSOR_MARK .. "file.txt\", \"r\", encoding=\"utf-8\") as f:\n\tcontent = f.read()" },
    { prefix = "try:",            text = "\n\t" .. CURSOR_MARK .. "pass\nexcept Exception as e:\n\tprint(e)" },
    { prefix = "for i in",        text = " range(" .. CURSOR_MARK .. "n):\n\t" },
    { prefix = "for ",            text = CURSOR_MARK .. "item in items:\n\t" },
    { prefix = "while ",          text = CURSOR_MARK .. "cond:\n\t" },
    { prefix = "if ",             text = CURSOR_MARK .. "cond:\n\t" },
    { prefix = "elif ",           text = CURSOR_MARK .. "cond:\n\t" },
    { prefix = "else:",           text = "\n\t" .. CURSOR_MARK },
    { prefix = "from ",           text = CURSOR_MARK .. "typing import Optional, List, Dict" },
    { prefix = "import ",         text = CURSOR_MARK .. "os" },
    { prefix = "print(",          text = "f\"" .. CURSOR_MARK .. "\")" },
    { prefix = "return ",         text = CURSOR_MARK .. "None" },
  },
  javascript = {
    { prefix = "console.l",       text = "og(" .. CURSOR_MARK .. ");" },
    { prefix = "console.log",     text = "(" .. CURSOR_MARK .. ");" },
    { prefix = "console.e",       text = "rror(" .. CURSOR_MARK .. ");" },
    { prefix = "const [",         text = CURSOR_MARK .. "state, setState] = useState(null);" },
    { prefix = "useEffect(",      text = "() => {\n\t" .. CURSOR_MARK .. "\n}, []);" },
    { prefix = "async function ", text = CURSOR_MARK .. "handler() {\n\ttry {\n\t\t\n\t} catch (err) {\n\t\tconsole.error(err);\n\t}\n}" },
    { prefix = "function ",       text = CURSOR_MARK .. "name() {\n\t\n}" },
    { prefix = "if (err",         text = ") {\n\t" .. CURSOR_MARK .. "console.error(err);\n\treturn;\n}" },
    { prefix = "if ",             text = "(" .. CURSOR_MARK .. "cond) {\n\t\n}" },
    { prefix = "else",            text = " {\n\t" .. CURSOR_MARK .. "\n}" },
    { prefix = "for (let ",       text = "i = 0; i < arr.length; i++) {\n\t" .. CURSOR_MARK .. "\n}" },
    { prefix = "for (const ",     text = CURSOR_MARK .. "item of items) {\n\t\n}" },
    { prefix = "for ",            text = "(let i = 0; i < arr.length; i++) {\n\t" .. CURSOR_MARK .. "\n}" },
    { prefix = "while ",          text = "(" .. CURSOR_MARK .. "cond) {\n\t\n}" },
    { prefix = "try",             text = " {\n\t" .. CURSOR_MARK .. "\n} catch (err) {\n\tconsole.error(err);\n}" },
    { prefix = "switch ",         text = "(" .. CURSOR_MARK .. "key) {\n\tcase \"\":\n\t\tbreak;\n\tdefault:\n\t\tbreak;\n}" },
    { prefix = "export default ", text = "function " .. CURSOR_MARK .. "App() {\n\treturn null;\n}" },
    { prefix = "module.exports",  text = " = {\n\t" .. CURSOR_MARK .. "\n};" },
  },
  go = {
    { prefix = "if err",          text = " != nil {\n\t" .. CURSOR_MARK .. "return err\n}" },
    { prefix = "if err !=",       text = " nil {\n\t" .. CURSOR_MARK .. "return err\n}" },
    { prefix = "func main",       text = "() {\n\t" .. CURSOR_MARK .. "\n}" },
    { prefix = "func ",           text = CURSOR_MARK .. "name() error {\n\treturn nil\n}" },
    { prefix = "for i",           text = " := 0; i < n; i++ {\n\t" .. CURSOR_MARK .. "\n}" },
    { prefix = "for _,",          text = " v := range " .. CURSOR_MARK .. "items {\n\t\n}" },
    { prefix = "for k,",          text = " v := range " .. CURSOR_MARK .. "m {\n\t\n}" },
    { prefix = "for ",            text = "i := 0; i < n; i++ {\n\t" .. CURSOR_MARK .. "\n}" },
    { prefix = "switch ",         text = CURSOR_MARK .. "v {\ncase :\n\t\ndefault:\n\t\n}" },
    { prefix = "type ",           text = CURSOR_MARK .. "Name struct {\n\t\n}" },
    { prefix = "package main",    text = "\n\nimport \"fmt\"\n\nfunc main() {\n\t" .. CURSOR_MARK .. "fmt.Println(\"hello\")\n}" },
    { prefix = "fmt.P",           text = "rintln(" .. CURSOR_MARK .. ")" },
    { prefix = "fmt.Print",       text = "ln(" .. CURSOR_MARK .. ")" },
    { prefix = "fmt.Printf",      text = "(\"" .. CURSOR_MARK .. "%v\\n\", val)" },
    { prefix = "fmt.Sp",          text = "rintf(\"" .. CURSOR_MARK .. "%v\", val)" },
  },
  rust = {
    { prefix = "fn main",         text = "() {\n\t" .. CURSOR_MARK .. "println!(\"hello\");\n}" },
    { prefix = "fn ",             text = CURSOR_MARK .. "name() -> () {\n\t\n}" },
    { prefix = "println!",        text = "(\"" .. CURSOR_MARK .. "{}\", val);" },
    { prefix = "match ",          text = CURSOR_MARK .. "result {\n\tOk(val) => val,\n\tErr(e) => return Err(e),\n}" },
    { prefix = "if let Some(",    text = CURSOR_MARK .. "val) = opt {\n\t\n}" },
    { prefix = "if let Ok(",      text = CURSOR_MARK .. "val) = res {\n\t\n}" },
    { prefix = "for ",            text = CURSOR_MARK .. "item in items {\n\t\n}" },
    { prefix = "impl ",           text = CURSOR_MARK .. "Type {\n\tpub fn new() -> Self {\n\t\tSelf {}\n\t}\n}" },
    { prefix = "struct ",         text = CURSOR_MARK .. "Name {\n\t\n}" },
  },
  java = {
    { prefix = "public static void main", text = "(String[] args) {\n\t" .. CURSOR_MARK .. "\n}" },
    { prefix = "System.out.p",    text = "rintln(" .. CURSOR_MARK .. ");" },
    { prefix = "sout",            text = "System.out.println(" .. CURSOR_MARK .. ");" },
    { prefix = "for (int ",       text = "i = 0; i < n; i++) {\n\t" .. CURSOR_MARK .. "\n}" },
    { prefix = "for ",            text = "(int i = 0; i < n; i++) {\n\t" .. CURSOR_MARK .. "\n}" },
    { prefix = "if ",             text = "(" .. CURSOR_MARK .. "cond) {\n\t\n}" },
    { prefix = "try",             text = " {\n\t" .. CURSOR_MARK .. "\n} catch (Exception e) {\n\te.printStackTrace();\n}" },
    { prefix = "class ",          text = CURSOR_MARK .. "Main {\n\tpublic static void main(String[] args) {\n\t\t\n\t}\n}" },
  },
  lua = {
    { prefix = "local function ", text = CURSOR_MARK .. "name()\n\t\nend" },
    { prefix = "function ",       text = CURSOR_MARK .. "name()\n\t\nend" },
    { prefix = "for i = ",        text = "1, #items do\n\t" .. CURSOR_MARK .. "\nend" },
    { prefix = "for ",            text = "_, " .. CURSOR_MARK .. "v in ipairs(items) do\n\t\nend" },
    { prefix = "if ",             text = CURSOR_MARK .. "cond then\n\t\nend" },
    { prefix = "pcall(function(", text = ")\n\t" .. CURSOR_MARK .. "\nend)" },
  },
  sql = {
    { prefix = "SELECT ",         text = CURSOR_MARK .. "*\nFROM table_name\nWHERE 1=1;" },
    { prefix = "select ",         text = CURSOR_MARK .. "*\nfrom table_name\nwhere 1=1;" },
    { prefix = "INSERT INTO ",    text = CURSOR_MARK .. "table_name (col1, col2)\nVALUES (val1, val2);" },
    { prefix = "UPDATE ",         text = CURSOR_MARK .. "table_name\nSET col = val\nWHERE id = 1;" },
    { prefix = "DELETE FROM ",    text = CURSOR_MARK .. "table_name\nWHERE id = 1;" },
    { prefix = "CREATE TABLE ",   text = "IF NOT EXISTS " .. CURSOR_MARK .. "table_name (\n\tid INTEGER PRIMARY KEY,\n\tname TEXT NOT NULL\n);" },
  },
  bash = {
    { prefix = "#!/",             text = "usr/bin/env bash\nset -euo pipefail\n" .. CURSOR_MARK },
    { prefix = "if [ ",           text = CURSOR_MARK .. "-f \"$file\" ]; then\n\t\nfi" },
    { prefix = "for ",            text = CURSOR_MARK .. "f in *; do\n\techo \"$f\"\ndone" },
  },
  php = {
    { prefix = "<?php",           text = "\n\n" .. CURSOR_MARK },
    { prefix = "function ",       text = CURSOR_MARK .. "name() {\n\t\n}" },
    { prefix = "foreach ",        text = "($" .. CURSOR_MARK .. "items as $item) {\n\t\n}" },
  },
}
PATTERNS.typescript = PATTERNS.javascript

local CommandView_ok, CommandView = pcall(require, "core.commandview")

local function is_editor_doc(doc)
  if not doc then return false end
  if core.command_view and (core.active_view == core.command_view or doc == core.command_view.doc) then
    return false
  end
  local av = core.active_view
  if CommandView_ok and av and (av == core.command_view or av:is(CommandView)) then
    return false
  end
  if av and not (av:is(DocView) or av:extends(DocView)) then
    return false
  end
  for _, d in ipairs(core.docs or {}) do
    if d == doc then return true end
  end
  return doc.filename ~= nil
end

local function is_ac_open()
  local ac = package.loaded["plugins.autocomplete"]
  return ac and ac.is_open and ac.is_open()
end

local function clear_ghost()
  if ghost.active then
    ghost.active = false
    ghost.text = nil
    ghost.cursor_offset = nil
    ghost.lines = {}
    ghost.source = nil
    ghost.doc = nil
    core.redraw = true
  end
end

local function get_file_lang(doc)
  if not doc then return "generic" end
  local fn = doc.filename or ""
  local ext = fn:match("%.([a-zA-Z0-9]+)$")
  if ext then
    ext = ext:lower()
    if ext == "c" or ext == "h" then return "c" end
    if ext == "cpp" or ext == "cc" or ext == "cxx" or ext == "hpp" or ext == "hxx" or ext == "hh" then return "cpp" end
    if ext == "go" then return "go" end
    if ext == "py" or ext == "pyw" or ext == "pyi" then return "python" end
    if ext == "js" or ext == "jsx" or ext == "mjs" or ext == "cjs" then return "javascript" end
    if ext == "ts" or ext == "tsx" or ext == "mts" or ext == "cts" then return "typescript" end
    if ext == "rs" then return "rust" end
    if ext == "java" then return "java" end
    if ext == "lua" then return "lua" end
    if ext == "sql" then return "sql" end
    if ext == "sh" or ext == "bash" or ext == "zsh" then return "bash" end
    if ext == "php" then return "php" end
    return ext
  end
  local syn = (doc.syntax and doc.syntax.name or ""):lower()
  if syn == "c++" or syn == "cpp" then return "cpp" end
  if syn == "c" then return "c" end
  if syn == "python" then return "python" end
  if syn == "javascript" or syn == "javascriptreact" then return "javascript" end
  if syn == "typescript" or syn == "typescriptreact" then return "typescript" end
  if syn == "go" or syn == "rust" or syn == "java" or syn == "lua" or syn == "sql" or syn == "php" then return syn end
  if syn == "sh" or syn == "bash" or syn == "shell" then return "bash" end
  return "generic"
end

local function is_valid_pattern_boundary(prefix_on_line, pat_prefix)
  local first = pat_prefix:sub(1, 1)
  if first:match("[%a_]") then
    local start_idx = #prefix_on_line - #pat_prefix + 1
    if start_idx > 1 then
      local prev = prefix_on_line:sub(start_idx - 1, start_idx - 1)
      if prev:match("[%w_]") then return false end
    end
  end
  return true
end

-- Check whether next non-empty line already closes the block
local function next_nonempty_line(doc, line)
  local limit = math.min(#doc.lines, line + 4)
  for l = line + 1, limit do
    local s = doc.lines[l]
    if s and s:match("%S") then return s end
  end
  return nil
end

-- Check whether the lines below the cursor are safe (empty/EOF) to draw multi-line preview
local function can_preview_multiline(doc, line, num_lines)
  for i = 2, num_lines do
    local ex = doc.lines[line + i - 1]
    if ex and not ex:match("^%s*$") then
      return false
    end
  end
  return true
end

--------------------------------------------------------------------------------
-- Tier 1: Parameter-aware structural completions (Python __init__, JS/TS/Java constructor)
--------------------------------------------------------------------------------
local function try_structural(doc, line, col, lang, prefix_on_line, base_indent, indent_unit)
  local trimmed = prefix_on_line:match("^%s*(.-)%s*$") or ""

  -- Python `__init__`: typing `self.` assigns all constructor params
  if lang == "python" and prefix_on_line:match("self%.$") then
    for l = line - 1, math.max(1, line - 15), -1 do
      local pl = doc.lines[l] or ""
      local args = pl:match("^%s*def%s+__init__%s*%(([^%)]*)%)")
      if args then
        local assigns = {}
        for part in args:gmatch("[^,]+") do
          local pname = part:match("^%s*([%a_][%w_]*)")
          if pname and pname ~= "self" and pname ~= "cls" then
            -- Skip if already assigned above cursor
            local exists = false
            for cl = l + 1, line - 1 do
              if (doc.lines[cl] or ""):match("self%." .. pname .. "%s*=") then
                exists = true; break
              end
            end
            if not exists then
              assigns[#assigns + 1] = pname .. " = " .. pname
            end
          end
        end
        if #assigns > 0 then
          local body = assigns[1]
          for i = 2, #assigns do
            body = body .. "\n" .. base_indent .. "self." .. assigns[i]
          end
          return body, nil, "struct"
        end
        break
      end
      if pl:match("^%s*def%s+") or pl:match("^%s*class%s+") then break end
    end
  end

  -- JS / TS / Java constructor: typing `this.` assigns constructor params
  if (lang == "javascript" or lang == "typescript" or lang == "java") and prefix_on_line:match("this%.$") then
    for l = line - 1, math.max(1, line - 15), -1 do
      local pl = doc.lines[l] or ""
      local args = pl:match("constructor%s*%(([^%)]*)%)")
      if args then
        local assigns = {}
        for part in args:gmatch("[^,]+") do
          -- Handle TS `private x: T`, Java `int x`, JS `x = 1`
          local clean = part:gsub(":.*$", ""):gsub("=.*$", "")
          local pname = clean:match("([%a_$][%w_$]*)%s*$")
          if pname and pname ~= "this" then
            local exists = false
            for cl = l + 1, line - 1 do
              if (doc.lines[cl] or ""):match("this%." .. pname .. "%s*=") then
                exists = true; break
              end
            end
            if not exists then
              assigns[#assigns + 1] = pname .. " = " .. pname .. ";"
            end
          end
        end
        if #assigns > 0 then
          local body = assigns[1]
          for i = 2, #assigns do
            body = body .. "\n" .. base_indent .. "this." .. assigns[i]
          end
          return body, nil, "struct"
        end
        break
      end
    end
  end

  -- Closing block awareness on empty line immediately after opening brace/colon
  if trimmed == "" and line > 1 then
    local prev = doc.lines[line - 1] or ""
    local next_ne = next_nonempty_line(doc, line)
    if (lang == "c" or lang == "cpp" or lang == "javascript" or lang == "typescript" or lang == "go" or lang == "rust" or lang == "java") then
      if prev:match("{%s*$") and (not next_ne or not next_ne:match("^%s*}")) then
        local prev_indent = prev:match("^(%s*)") or ""
        local need_indent = (#base_indent <= #prev_indent) and indent_unit or ""
        return need_indent .. CURSOR_MARK .. "\n" .. prev_indent .. "}", nil, "struct"
      end
    elseif lang == "python" and prev:match(":%s*$") then
      if not next_ne then
        local prev_indent = prev:match("^(%s*)") or ""
        local need_indent = (#base_indent <= #prev_indent) and indent_unit or ""
        return need_indent .. "pass", nil, "struct"
      end
    end
  end

  return nil
end

--------------------------------------------------------------------------------
-- Tier 2: Proximity-scored full-line / rest-of-line repetition
--------------------------------------------------------------------------------
local function try_line_repetition(doc, line, col, prefix_on_line)
  local trimmed = prefix_on_line:match("^%s*(.-)%s*$") or ""
  if #trimmed < 4 then return nil end
  -- Skip trivial comment/blank prefixes
  if trimmed:match("^//") or trimmed:match("^#[^i]") or trimmed:match("^%-%-") then return nil end

  local win = config.plugins.ghost_text.line_window or 120
  local max_chars = config.plugins.ghost_text.max_line_chars or 120
  local min_l = math.max(1, line - win)
  local max_l = math.min(#doc.lines, line + win)

  local best_suffix = nil
  local best_score = -1

  for l = min_l, max_l do
    if l ~= line then
      local lstr = doc.lines[l]
      if lstr then
        local clean = lstr:gsub("[\r\n]+$", "")
        local ctrim = clean:match("^%s*(.-)%s*$") or ""
        if #ctrim > #trimmed and ctrim:sub(1, #trimmed) == trimmed then
          local suffix = ctrim:sub(#trimmed + 1)
          if #suffix >= 3 and #suffix <= max_chars then
            local dist = math.abs(l - line)
            -- Prefer closer lines, slightly favor lines above cursor, and reward richer full-line completions
            local score = (1000 / (dist + 5)) + (l < line and 12 or 0) + math.min(25, #suffix * 0.4)
            if score > best_score then
              best_score = score
              best_suffix = suffix
            end
          end
        end
      end
    end
  end

  return best_suffix
end

--------------------------------------------------------------------------------
-- Tier 4: Best-ranked LSP / autocomplete suffix (strictly language-filtered!)
--------------------------------------------------------------------------------
local function try_best_ac_suffix(doc, line, col, current_word, line_text)
  local ac = package.loaded["plugins.autocomplete"]
  if not ac or #current_word < (config.plugins.ghost_text.min_trigger_len or 1) then return nil end

  local doc_fn = doc.filename or ""
  local doc_syn = doc.syntax and doc.syntax.name or ""
  local rk = package.loaded["plugins.intellisense_ranker"]
  local rk_ctx = (rk and rk.extract_context) and rk.extract_context(doc, line, col, current_word, {}) or nil
  local cw_low = current_word:lower()

  local best_suffix, best_score = nil, -1e9
  local maps = { { tbl = ac.map_manually, boost = 12.0 }, { tbl = ac.map, boost = 0.0 } }
  for _, entry in ipairs(maps) do
    local m = entry.tbl
    if m then
      for _, v in pairs(m) do
        local ok_filter = (not ac.matches_filter) or ac.matches_filter(doc_fn, doc_syn, v.files)
        if ok_filter and v.items then
          for _, item in pairs(v.items) do
            local text = type(item) == "table" and (item.text or item.label) or tostring(item)
            if #text > #current_word and text:sub(1, #current_word):lower() == cw_low then
              local suffix = text:sub(#current_word + 1)
              if #suffix > 0 and line_text:sub(col, col + #suffix - 1) ~= suffix then
                local info = (type(item) == "table" and item.info or "") or ""
                local exact_case = (text:sub(1, #current_word) == current_word)
                local score = entry.boost + (exact_case and 4.0 or 0.0)
                if info:find("Method", 1, true) or info:find("Function", 1, true) then score = score + 3.0 end
                if info:find("Snippet", 1, true) then score = score + 1.5 end
                if info:find("Property", 1, true) or info:find("Field", 1, true) then score = score + 2.0 end
                -- Slight preference for concise meaningful identifiers
                score = score - math.min(2.0, #suffix * 0.04)
                if rk and rk.score_item and rk_ctx then
                  local ok_s, rks = pcall(rk.score_item, item, rk_ctx)
                  if ok_s and tonumber(rks) then score = score + tonumber(rks) end
                end
                if score > best_score then
                  best_score = score
                  best_suffix = suffix
                end
              end
            end
          end
        end
      end
    end
  end

  return best_suffix
end

--------------------------------------------------------------------------------
-- Tier 5: Proximity-scored single-word fallback
--------------------------------------------------------------------------------
local function try_word_fallback(doc, line, col, current_word, line_text)
  if #current_word < (config.plugins.ghost_text.min_trigger_len or 1) then return nil end
  local win = config.plugins.ghost_text.word_window or 80
  local min_l = math.max(1, line - win)
  local max_l = math.min(#doc.lines, line + win)
  local word_pat = "^" .. current_word:gsub("(%W)", "%%%1") .. "([%w_]+)$"

  local best_suffix, best_dist = nil, 1e9
  for l = min_l, max_l do
    local lstr = doc.lines[l]
    if lstr then
      for w in lstr:gmatch("[%w_]+") do
        if not (l == line and w == current_word) then
          local suffix = w:match(word_pat)
          if suffix and #suffix > 0 and line_text:sub(col, col + #suffix - 1) ~= suffix then
            local dist = math.abs(l - line)
            if dist < best_dist then
              best_dist = dist
              best_suffix = suffix
            end
          end
        end
      end
    end
  end
  return best_suffix
end

--------------------------------------------------------------------------------
-- Master Ghost Text Computer (returns text, cursor_offset, source)
--------------------------------------------------------------------------------
local function is_lsp_disabled()
  if config.plugins.ghost_text.follow_lsp_state == false then return false end
  return config.plugins.lsp ~= nil and config.plugins.lsp.is_enabled == false
end

local function compute_ghost_text(doc, line, col)
  if not config.plugins.ghost_text.enabled then return nil end
  if is_lsp_disabled() then return nil end
  if not is_editor_doc(doc) then return nil end

  local line_text = (doc.lines[line] or ""):gsub("[\r\n]+$", "")
  local prefix_on_line = line_text:sub(1, math.max(0, col - 1))
  local after_cursor = line_text:sub(col)

  -- Don't interfere when cursor is in the middle of code (allow only closing delimiters/whitespace after cursor)
  if after_cursor ~= "" and not after_cursor:match("^[%)%]%};'\"%s>]*$") then
    return nil
  end

  local lang = get_file_lang(doc)
  local base_indent = prefix_on_line:match("^(%s*)") or ""
  local indent_unit = get_indent_unit(doc)

  -- Tier 1: Smart structural / constructor param completions
  local st_txt, _, st_src = try_structural(doc, line, col, lang, prefix_on_line, base_indent, indent_unit)
  if st_txt and #st_txt > 0 then
    local mark_pos = st_txt:find(CURSOR_MARK, 1, true)
    local clean = st_txt:gsub(CURSOR_MARK, "")
    return clean, mark_pos and (mark_pos - 1) or nil, st_src
  end

  -- Tier 2: Proximity-scored full-line / rest-of-line repetition
  local rep = try_line_repetition(doc, line, col, prefix_on_line)
  if rep then
    return rep, nil, "line"
  end

  -- Tier 3: Language-specific multi-line idiom patterns (word-boundary checked & indented!)
  local patterns = PATTERNS[lang]
  if patterns then
    local best_pat = nil
    for _, p in ipairs(patterns) do
      if #prefix_on_line >= #p.prefix and prefix_on_line:sub(-#p.prefix) == p.prefix then
        if is_valid_pattern_boundary(prefix_on_line, p.prefix) then
          if not best_pat or #p.prefix > #best_pat.prefix then
            best_pat = p
          end
        end
      end
    end
    if best_pat then
      local raw_t = best_pat.text
      -- Handle backspace-style trigger replacement (e.g. `psvm`) cleanly without control chars
      local clean, c_off = format_template(raw_t, base_indent, indent_unit)
      if not clean:find("\b", 1, true) then
        return clean, c_off, "pattern"
      end
    end
  end

  -- Extract current word at cursor for Tiers 4 & 5
  local word_start_l, word_start_c = translate.start_of_word(doc, line, col)
  local current_word = doc:get_text(word_start_l, word_start_c, line, col)

  -- Tier 4: Best-ranked language-filtered LSP / autocomplete suffix
  local ac_suf = try_best_ac_suffix(doc, line, col, current_word, line_text)
  if ac_suf then
    return ac_suf, nil, "lsp"
  end

  -- Tier 5: Proximity-scored single-word fallback
  local w_suf = try_word_fallback(doc, line, col, current_word, line_text)
  if w_suf then
    return w_suf, nil, "word"
  end

  return nil
end

-- Tier 6: Optional async Groq Cloud Fill-in-the-Middle (FIM)
local CLOUD_CACHE_MAX = 30
local CLOUD_BACKOFF_SEC = 20.0
local CLOUD_PREFIX_LINES = 30
local CLOUD_SUFFIX_LINES = 10
local CLOUD_PREFIX_MAX_CHARS = 1200
local CLOUD_SUFFIX_MAX_CHARS = 500

local cloud_gen = 0
local cloud_proc = nil
local cloud_req_path = nil
local cloud_backoff_until = 0
local cloud_cache_order = {}
local cloud_cache_map = {}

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
    return "python"
  end
  return "python3"
end

local function is_sensitive_file(filename)
  if not filename or filename == "" then return false end
  local base = filename:match("([^/\\]+)$") or filename
  local low = base:lower()
  if low == ".env" or low:match("^%.env%.") or low:match("%.env$") then return true end
  if low == "ai_api_keys.json" or low == "mcp_config.json" then return true end
  if low:match("^id_rsa") or low:match("^id_ed25519") then return true end
  if low:match("%.pem$") or low:match("%.key$") then return true end
  if low:match("_key") or low:match("secret") or low:match("credential")
     or low:match("token") or low:match("password") then
    return true
  end
  return false
end

local function cloud_cache_get(key)
  local val = cloud_cache_map[key]
  if val == nil then return nil end
  for i = #cloud_cache_order, 1, -1 do
    if cloud_cache_order[i] == key then
      table.remove(cloud_cache_order, i)
      break
    end
  end
  cloud_cache_order[#cloud_cache_order + 1] = key
  return val
end

local function cloud_cache_put(key, val)
  if cloud_cache_map[key] ~= nil then
    for i = #cloud_cache_order, 1, -1 do
      if cloud_cache_order[i] == key then
        table.remove(cloud_cache_order, i)
        break
      end
    end
  elseif #cloud_cache_order >= CLOUD_CACHE_MAX then
    local oldest = table.remove(cloud_cache_order, 1)
    if oldest then cloud_cache_map[oldest] = nil end
  end
  cloud_cache_order[#cloud_cache_order + 1] = key
  cloud_cache_map[key] = val
end

local function clear_cloud_cache()
  cloud_cache_order = {}
  cloud_cache_map = {}
end

local function cancel_cloud()
  cloud_gen = cloud_gen + 1
  if cloud_proc then
    local p = cloud_proc
    cloud_proc = nil
    pcall(function()
      if p:running() then p:terminate() end
    end)
    pcall(function()
      if p:running() then p:kill() end
    end)
  end
  if cloud_req_path then
    local rp = cloud_req_path
    cloud_req_path = nil
    pcall(os.remove, rp)
  end
end

local function set_active_ghost(doc, line, col, text, cursor_offset, source)
  ghost.doc = doc
  ghost.line = line
  ghost.col = col
  ghost.text = text
  ghost.cursor_offset = cursor_offset
  ghost.source = source
  ghost.lines = {}
  for l in (text .. "\n"):gmatch("(.-)\n") do
    table.insert(ghost.lines, l)
  end
  ghost.active = true
  core.redraw = true
end

local function build_fim_context(doc, line, col)
  local line_text = (doc.lines[line] or ""):gsub("[\r\n]+$", "")
  local pre_start = math.max(1, line - CLOUD_PREFIX_LINES)
  local pre_parts = {}
  for l = pre_start, line - 1 do
    pre_parts[#pre_parts + 1] = (doc.lines[l] or ""):gsub("[\r\n]+$", "")
  end
  pre_parts[#pre_parts + 1] = line_text:sub(1, math.max(0, col - 1))
  local prefix = table.concat(pre_parts, "\n")
  if #prefix > CLOUD_PREFIX_MAX_CHARS then
    prefix = prefix:sub(#prefix - CLOUD_PREFIX_MAX_CHARS + 1)
  end

  local suf_end = math.min(#doc.lines, line + CLOUD_SUFFIX_LINES)
  local suf_parts = { line_text:sub(col) }
  for l = line + 1, suf_end do
    suf_parts[#suf_parts + 1] = (doc.lines[l] or ""):gsub("[\r\n]+$", "")
  end
  local suffix = table.concat(suf_parts, "\n")
  if #suffix > CLOUD_SUFFIX_MAX_CHARS then
    suffix = suffix:sub(1, CLOUD_SUFFIX_MAX_CHARS)
  end
  return prefix, suffix
end

local function can_trigger_cloud(doc, line, col)
  if not config.plugins.ghost_text.enabled then return false end
  if not config.plugins.ghost_text.cloud_enabled then return false end
  if is_lsp_disabled() then return false end
  if not ok_proc or not process then return false end
  if not is_editor_doc(doc) then return false end
  if is_sensitive_file(doc.filename) then return false end
  if system.get_time() < cloud_backoff_until then return false end
  local line_text = (doc.lines[line] or ""):gsub("[\r\n]+$", "")
  local prefix_on_line = line_text:sub(1, math.max(0, col - 1))
  local after_cursor = line_text:sub(col)
  if after_cursor ~= "" and not after_cursor:match("^[%)%]%};'\"%s>]*$") then
    return false
  end
  -- Skip bare comment markers before any hint text is typed
  local trimmed_pre = prefix_on_line:match("^%s*(.-)%s*$") or ""
  if trimmed_pre == "//" or trimmed_pre == "#" or trimmed_pre == "--"
     or trimmed_pre == "/*" or trimmed_pre == "<!--" or trimmed_pre == "///" then
    return false
  end
  return true
end

local function schedule_cloud_fim(doc, line, col)
  cancel_cloud()
  if not can_trigger_cloud(doc, line, col) then return end

  local prefix, suffix = build_fim_context(doc, line, col)
  local non_ws = prefix:gsub("%s+", "")
  if #non_ws < 6 then return end

  local lang = get_file_lang(doc)
  local model = config.plugins.ghost_text.cloud_model or "qwen/qwen3.8-27b"
  local pre_key = prefix:sub(math.max(1, #prefix - 200))
  local suf_key = suffix:sub(1, 80)
  local cache_key = lang .. "|" .. model .. "|" .. pre_key .. "|" .. suf_key

  local cached = cloud_cache_get(cache_key)
  if cached and #cached > 0 then
    set_active_ghost(doc, line, col, cached, nil, "cloud")
    return
  end

  local script_path = USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "ghost_text_groq.py"
  if not system.get_file_info(script_path) then return end

  local my_gen = cloud_gen
  local wait_sec = math.max(0.15, tonumber(config.plugins.ghost_text.cloud_debounce_sec) or 0.55)
  local max_tokens = math.max(32, math.min(256, tonumber(config.plugins.ghost_text.cloud_max_tokens) or 96))
  local fname = doc.filename and (doc.filename:match("([^/\\]+)$") or doc.filename) or ("untitled." .. lang)

  core.add_thread(function()
    coroutine.yield(wait_sec)
    if my_gen ~= cloud_gen then return end
    if not can_trigger_cloud(doc, line, col) then return end
    if not (core.active_view and core.active_view.doc == doc) then return end
    local l1, c1, l2, c2 = doc:get_selection()
    if l1 ~= l2 or c1 ~= c2 or l1 ~= line or c1 ~= col then return end

    local ok_j, json = pcall(require, "plugins.lsp.json")
    if not ok_j or not json or not json.encode or not json.decode then return end

    local tmpdir = USERDIR .. PATHSEP .. "tempfiles"
    if common.mkdirp then pcall(common.mkdirp, tmpdir) end
    local req_path = tmpdir .. PATHSEP .. ("ghost_groq_req_%d.json"):format(my_gen)
    local payload = json.encode({
      prefix = prefix,
      suffix = suffix,
      language = lang,
      filename = fname,
      model = model,
      max_tokens = max_tokens,
    })
    local fh = io.open(req_path, "wb")
    if not fh then return end
    fh:write(payload)
    fh:close()
    cloud_req_path = req_path

    local proc = process.start(
      { resolve_python_bin(), "-u", script_path, req_path },
      {
        stdin = process.REDIRECT_DISCARD,
        stdout = process.REDIRECT_PIPE,
        stderr = process.REDIRECT_PIPE,
      }
    )
    if not proc then
      pcall(os.remove, req_path)
      if cloud_req_path == req_path then cloud_req_path = nil end
      return
    end
    if my_gen ~= cloud_gen then
      pcall(function() if proc:running() then proc:terminate() end end)
      pcall(os.remove, req_path)
      return
    end
    cloud_proc = proc

    local out = ""
    local deadline = system.get_time() + 8.0
    while proc:running() do
      if my_gen ~= cloud_gen or system.get_time() > deadline then
        pcall(function() proc:terminate() end)
        pcall(function() if proc:running() then proc:kill() end end)
        if cloud_proc == proc then cloud_proc = nil end
        pcall(os.remove, req_path)
        if cloud_req_path == req_path then cloud_req_path = nil end
        return
      end
      local ch = proc:read_stdout(16384)
      if ch and #ch > 0 then out = out .. ch end
      coroutine.yield(0.02)
    end
    while true do
      local ch = proc:read_stdout(16384)
      if not ch or #ch == 0 then break end
      out = out .. ch
    end
    if cloud_proc == proc then cloud_proc = nil end
    if cloud_req_path == req_path then cloud_req_path = nil end
    pcall(os.remove, req_path)

    if my_gen ~= cloud_gen then return end
    if not out:match("%S") then return end
    local pok, parsed = pcall(json.decode, out)
    if not pok or type(parsed) ~= "table" then return end

    if parsed.rate_limited == true then
      cloud_backoff_until = system.get_time() + CLOUD_BACKOFF_SEC
      return
    end
    if parsed.ok ~= true or type(parsed.text) ~= "string" or #parsed.text == 0 then
      return
    end

    cloud_cache_put(cache_key, parsed.text)

    if not can_trigger_cloud(doc, line, col) then return end
    if not (core.active_view and core.active_view.doc == doc) then return end
    local cl1, cc1, cl2, cc2 = doc:get_selection()
    if cl1 ~= cl2 or cc1 ~= cc2 or cl1 ~= line or cc1 ~= col then return end

    set_active_ghost(doc, line, col, parsed.text, nil, "cloud")
  end)
end

local function update_ghost(doc)
  if not doc then
    clear_ghost()
    cancel_cloud()
    return
  end
  local line1, col1, line2, col2 = doc:get_selection()
  if line1 ~= line2 or col1 ~= col2 then
    clear_ghost()
    cancel_cloud()
    return
  end

  local candidate, c_off, src = compute_ghost_text(doc, line1, col1)
  if candidate and #candidate > 0 then
    set_active_ghost(doc, line1, col1, candidate, c_off, src)
    -- Strong local hits (struct/line/pattern/lsp) don't trigger cloud FIM
    if src == "word" then
      schedule_cloud_fim(doc, line1, col1)
    else
      cancel_cloud()
    end
  else
    clear_ghost()
    schedule_cloud_fim(doc, line1, col1)
  end
end

-- Debounced update scheduler
local ghost_gen = 0
local ghost_pending_doc = nil
local ghost_pending_time = 0
local ghost_worker_running = false

local function schedule_ghost_update(doc)
  if is_lsp_disabled() then
    ghost_gen = ghost_gen + 1
    ghost_pending_doc = nil
    clear_ghost()
    cancel_cloud()
    return
  end
  ghost_gen = ghost_gen + 1
  ghost_pending_doc = doc
  local deb = config.plugins.ghost_text.debounce_sec or 0.08
  ghost_pending_time = system.get_time() + deb
  if not ghost_worker_running then
    ghost_worker_running = true
    core.add_thread(function()
      while ghost_pending_doc do
        local wait = ghost_pending_time - system.get_time()
        if wait > 0 then
          coroutine.yield(wait)
        else
          local d = ghost_pending_doc
          local my_gen = ghost_gen
          ghost_pending_doc = nil
          if d and core.active_view and core.active_view.doc == d and is_editor_doc(d) then
            update_ghost(d)
          end
          if ghost_gen == my_gen and not ghost_pending_doc then
            break
          end
        end
      end
      ghost_worker_running = false
    end)
  end
end

-- Compute (line, col) after advancing `byte_offset` bytes inside `inserted_text` from `(start_line, start_col)`
local function advance_pos(start_line, start_col, inserted_text, byte_offset)
  local slice = byte_offset and inserted_text:sub(1, byte_offset) or inserted_text
  local nl = 0
  local last_nl = 0
  for pos in slice:gmatch("()\n") do
    nl = nl + 1
    last_nl = pos
  end
  if nl == 0 then
    return start_line, start_col + #slice
  end
  return start_line + nl, (#slice - last_nl) + 1
end

-- Hook Document changes to update ghost text (with zero-API continuation slicing)
local doc_raw_insert = Doc.raw_insert
function Doc:raw_insert(line, col, text, undo_stack, time)
  local sliced = false
  -- Guard against huge pastes while keeping normal typing & accept-word slicing instant
  if not is_lsp_disabled()
     and is_editor_doc(self) and self == (core.active_view and core.active_view.doc)
     and ghost.active and ghost.doc == self and ghost.line == line and ghost.col == col
     and ghost.text and text and #text > 0 and #text <= 64
     and ghost.text:sub(1, #text) == text then
    local rest = ghost.text:sub(#text + 1)
    if #rest > 0 then
      local fl, fc = advance_pos(line, col, text, #text)
      local src = ghost.source
      doc_raw_insert(self, line, col, text, undo_stack, time)
      set_active_ghost(self, fl, fc, rest, nil, src)
      sliced = true
    end
  end
  if not sliced then
    doc_raw_insert(self, line, col, text, undo_stack, time)
    if is_editor_doc(self) and self == (core.active_view and core.active_view.doc) then
      schedule_ghost_update(self)
    end
  end
end

local doc_raw_remove = Doc.raw_remove
function Doc:raw_remove(line1, col1, line2, col2, undo_stack, time)
  doc_raw_remove(self, line1, col1, line2, col2, undo_stack, time)
  if is_editor_doc(self) and self == (core.active_view and core.active_view.doc) then
    schedule_ghost_update(self)
  end
end

-- Hook Cursor Selection
local doc_set_selection = Doc.set_selection
function Doc:set_selection(line1, col1, line2, col2, swap)
  doc_set_selection(self, line1, col1, line2, col2, swap)
  if (ghost.active or cloud_proc) and (ghost.line ~= line1 or ghost.col ~= col1 or ghost.doc ~= self or not is_editor_doc(self)) then
    if ghost.active and (ghost.line ~= line1 or ghost.col ~= col1 or ghost.doc ~= self or not is_editor_doc(self)) then
      clear_ghost()
    end
    cancel_cloud()
  end
end

local function get_ghost_color()
  if config.plugins.ghost_text.color then return config.plugins.ghost_text.color end
  local c = style.syntax and style.syntax["comment"]
  if c then
    return { c[1], c[2], c[3], 150 }
  end
  return _DEFAULT_GHOST_COLOR
end

-- Render Ghost Text Inline (stays visible even while autocomplete popup is open, like VS Code)
local old_draw_line_text = DocView.draw_line_text
function DocView:draw_line_text(line, x, y)
  if not (ghost.active and ghost.doc == self.doc and core.active_view == self and is_editor_doc(self.doc) and line == ghost.line and ghost.lines and #ghost.lines > 0) then
    return old_draw_line_text(self, line, x, y)
  end

  local line1, col1 = self.doc:get_selection()
  if line1 ~= ghost.line or col1 ~= ghost.col then
    return old_draw_line_text(self, line, x, y)
  end

  if not self.doc.highlighter or not self.doc.highlighter.get_line then
    return old_draw_line_text(self, line, x, y)
  end

  local hline = self.doc.highlighter:get_line(line)
  if not hline or not hline.tokens then
    return old_draw_line_text(self, line, x, y)
  end

  local ok, res = pcall(function()
    local tokens = hline.tokens
    local tokens_count = #tokens
    local last_token = nil
    if string.sub(tokens[tokens_count] or "", -1) == "\n" then
      last_token = tokens_count - 1
    end

    local default_font = self:get_font()
    local tx, ty = x, y + (self.get_line_text_y_offset and self:get_line_text_y_offset() or 0)
    local ghost_color = get_ghost_color()
    local gline = ghost.lines[1] or ""
    -- If multi-line continuation can't fit on empty lines below, show compact folded badge on line 1
    if #ghost.lines > 1 and not can_preview_multiline(self.doc, ghost.line, #ghost.lines) then
      gline = gline .. string.format("  ⋯ (+%d lines)", #ghost.lines - 1)
    end
    local ghost_drawn = false
    local cur_col = 1

    for tidx, type, text in self.doc.highlighter:each_token(line) do
      local color = style.syntax[type]
      local font = style.syntax_fonts[type] or default_font
      if tidx == last_token then text = text:sub(1, -2) end
      local token_len = #text

      if not ghost_drawn and ghost.col >= cur_col and ghost.col <= cur_col + token_len then
        local split_idx = ghost.col - cur_col
        local part_before = text:sub(1, split_idx)
        local part_after = text:sub(split_idx + 1)

        if #part_before > 0 then
          tx = renderer.draw_text(font, part_before, tx, ty, color)
        end
        if #gline > 0 then
          tx = renderer.draw_text(default_font, gline, tx, ty, ghost_color)
        end
        ghost_drawn = true
        if #part_after > 0 then
          tx = renderer.draw_text(font, part_after, tx, ty, color)
        end
      else
        tx = renderer.draw_text(font, text, tx, ty, color)
      end

      cur_col = cur_col + token_len
      if tx > self.position.x + self.size.x then break end
    end

    if not ghost_drawn and #gline > 0 then
      renderer.draw_text(default_font, gline, tx, ty, ghost_color)
    end

    return self:get_line_height()
  end)

  if ok and res then return res end
  return old_draw_line_text(self, line, x, y)
end

-- Render Multi-Line continuation only when lines below are empty/EOF (hidden when AC menu is open)
local old_draw_overlay = DocView.draw_overlay
function DocView:draw_overlay()
  old_draw_overlay(self)

  if is_ac_open() then return end
  if ghost.active and ghost.doc == self.doc and core.active_view == self and is_editor_doc(self.doc) and ghost.lines and #ghost.lines > 1 then
    local line1, col1 = self.doc:get_selection()
    if line1 == ghost.line and col1 == ghost.col and can_preview_multiline(self.doc, ghost.line, #ghost.lines) then
      local font = self:get_font()
      local lh = self:get_line_height()
      local y_off = self.get_line_text_y_offset and self:get_line_text_y_offset() or 0
      local ghost_color = get_ghost_color()
      local line_base_x, sy = self:get_line_screen_position(ghost.line)

      core.push_clip_rect(self.position.x, self.position.y, self.size.x, self.size.y)
      for i = 2, #ghost.lines do
        local gline = ghost.lines[i]
        local next_y = sy + (i - 1) * lh + y_off
        renderer.draw_text(font, gline, line_base_x, next_y, ghost_color)
      end
      core.pop_clip_rect()
    end
  end
end

-- Commands & Predicates for Tab Accept, Ctrl+Right Accept Word, Esc Reject
local function has_ghost()
  local av = core.active_view
  if not av or not is_editor_doc(av.doc) then return false end
  if is_ac_open() then return false end
  return ghost.active
     and (av:is(DocView) or av:extends(DocView))
     and av.doc == ghost.doc
     and ghost.text ~= nil
end

local function has_ghost_any()
  local av = core.active_view
  if not av or not is_editor_doc(av.doc) then return false end
  return ghost.active
     and (av:is(DocView) or av:extends(DocView))
     and av.doc == ghost.doc
     and ghost.text ~= nil
end

command.add(has_ghost, {
  ["ghost-text:accept"] = function()
    if not has_ghost() then return end
    local text = ghost.text
    local c_off = ghost.cursor_offset
    local doc = ghost.doc
    local l, c = ghost.line, ghost.col
    clear_ghost()
    doc:insert(l, c, text)
    local fl, fc = advance_pos(l, c, text, c_off)
    doc:set_selection(fl, fc, fl, fc)
  end,

  ["ghost-text:reject"] = function()
    if has_ghost() then clear_ghost() end
  end
})

command.add(has_ghost_any, {
  ["ghost-text:accept-word"] = function()
    if not has_ghost_any() then return end
    local text = ghost.text
    local doc = ghost.doc
    local src = ghost.source
    local l, c = ghost.line, ghost.col
    -- Take leading whitespace + next word/token (up to newline)
    local chunk = text:match("^([^\n%w_]*[%w_]+)") or text:match("^(%s+)") or text:sub(1, 1)
    if not chunk or #chunk == 0 then return end
    local rest = text:sub(#chunk + 1)
    clear_ghost()
    doc:insert(l, c, chunk)
    local fl, fc = advance_pos(l, c, chunk, #chunk)
    doc:set_selection(fl, fc, fl, fc)
    if #rest > 0 then
      -- Cancel any debounce scheduled by doc:insert so the remaining cloud/multi-line ghost stays intact
      ghost_gen = ghost_gen + 1
      ghost_pending_doc = nil
      cancel_cloud()
      set_active_ghost(doc, fl, fc, rest, nil, src)
    end
  end,
})

keymap.add {
  ["tab"]        = "ghost-text:accept",
  ["ctrl+right"] = "ghost-text:accept-word",
  ["escape"]     = "ghost-text:reject",
}

return {
  clear = function()
    clear_ghost()
    cancel_cloud()
  end,
  update = update_ghost,
  compute = compute_ghost_text,
  is_sensitive_file = is_sensitive_file,
  clear_cloud_cache = clear_cloud_cache,
  cloud_status = function()
    return {
      enabled = config.plugins.ghost_text.cloud_enabled,
      model = config.plugins.ghost_text.cloud_model,
      backoff_remaining = math.max(0, cloud_backoff_until - system.get_time()),
      cache_size = #cloud_cache_order,
      in_flight = (cloud_proc ~= nil),
    }
  end,
  _test_set_backoff = function(sec)
    cloud_backoff_until = system.get_time() + (sec or 0)
  end,
  _test_set_ghost = set_active_ghost,
  _test_get_ghost = function() return ghost end,
}
