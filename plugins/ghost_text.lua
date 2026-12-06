--- mod-version:3
--
-- Ghost Text (Inline Multi-line Code Autocompletion) for Lite-XL
-- Behaves exactly like VS Code / Copilot inline ghost text:
--   - Renders dim/ghost text and multi-line snippets directly in-place at cursor
--   - Press <Tab> to ACCEPT and insert the ghost text
--   - Press <Escape> to REJECT and dismiss the ghost text
--

local core = require "core"

-- [AUTO-GENERATED CACHED COLORS FOR GC OPTIMIZATION]
local _COLOR_CACHE_0 = { 140, 140, 140, 160 }
local common = require "core.common"
local config = require "core.config"
local style = require "core.style"
local command = require "core.command"
local keymap = require "core.keymap"
local Doc = require "core.doc"
local DocView = require "core.docview"
local translate = require "core.doc.translate"

config.plugins.ghost_text = common.merge({
  enabled = true,
  min_trigger_len = 1,
  color = nil, -- uses style.syntax["comment"] or dimmed gray
  config_spec = {
    name = "Ghost Text Autocomplete",
    {
      label = "Enable Ghost Text",
      description = "Shows inline ghost text & multi-line code completions.",
      path = "enabled",
      type = "toggle",
      default = true
    }
  }
}, config.plugins.ghost_text)

local ghost = {
  doc = nil,
  line = 0,
  col = 0,
  text = nil,      -- full ghost text string
  lines = {},     -- array of ghost text lines
  active = false
}

-- Built-in intelligent multi-line code patterns for common languages
local PATTERNS = {
  go = {
    { prefix = "if err", text = " != nil {\n\treturn err\n}" },
    { prefix = "if err !=", text = " nil {\n\treturn err\n}" },
    { prefix = "func main", text = "() {\n\t\n}" },
    { prefix = "for i", text = " := 0; i < n; i++ {\n\t\n}" },
    { prefix = "for _,", text = " v := range items {\n\t\n}" },
    { prefix = "type ", text = "struct {\n\t\n}" },
    { prefix = "package main", text = "\n\nimport (\n\t\"fmt\"\n)\n\nfunc main() {\n\tfmt.Println(\"Hello, World!\")\n}" },
    { prefix = "fmt.P", text = "rintln()" },
    { prefix = "fmt.Print", text = "ln()" },
    { prefix = "fmt.Printf", text = "(\"%v\\n\", )" },
    { prefix = "fmt.Sp", text = "rintf(\"%v\", )" }
  },
  python = {
    { prefix = "def __init__", text = "(self):\n    " },
    { prefix = "if __name__", text = " == \"__main__\":\n    main()" },
    { prefix = "try:", text = "\n    pass\nexcept Exception as e:\n    print(e)" },
    { prefix = "with open", text = "(\"file.txt\", \"r\") as f:\n    content = f.read()" },
    { prefix = "for i in", text = " range(len(items)):\n    " },
    { prefix = "print(", text = "\"\"" }
  },
  javascript = {
    { prefix = "console.l", text = "og()" },
    { prefix = "console.log", text = "()" },
    { prefix = "function", text = " name() {\n  \n}" },
    { prefix = "const [", text = "state, setState] = useState();" },
    { prefix = "useEffect(", text = "() => {\n  \n}, []);" },
    { prefix = "async function", text = "() {\n  try {\n    \n  } catch (err) {\n    console.error(err);\n  }\n}" },
    { prefix = "if (err", text = ") {\n  console.error(err);\n}" }
  },
  rust = {
    { prefix = "fn main", text = "() {\n    println!(\"Hello, World!\");\n}" },
    { prefix = "println!", text = "(\"{}\", );" },
    { prefix = "match ", text = "result {\n    Ok(val) => val,\n    Err(e) => return Err(e),\n}" },
    { prefix = "if let Some(", text = "val) = opt {\n    \n}" }
  }
}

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

local function clear_ghost()
  if ghost.active then
    ghost.active = false
    ghost.text = nil
    ghost.lines = {}
    ghost.doc = nil
    core.redraw = true
  end
end

local function get_file_lang(doc)
  if not doc or not doc.filename then return "generic" end
  local ext = doc.filename:match("%.([a-zA-Z0-9]+)$")
  if not ext then return "generic" end
  ext = ext:lower()
  if ext == "go" then return "go" end
  if ext == "py" then return "python" end
  if ext == "js" or ext == "jsx" or ext == "ts" or ext == "tsx" then return "javascript" end
  if ext == "rs" then return "rust" end
  if ext == "lua" then return "lua" end
  return ext
end

-- Find best ghost text match
local function compute_ghost_text(doc, line, col)
  if not config.plugins.ghost_text.enabled then return nil end
  if not is_editor_doc(doc) then return nil end
  if not doc or not doc.lines[line] then return nil end

  local line_text = doc.lines[line]
  local prefix_on_line = line_text:sub(1, col - 1)
  
  -- Don't show ghost if autocomplete dropdown is currently open
  local ac = package.loaded["plugins.autocomplete"]
  if ac and ac.is_open and ac.is_open() then
    return nil
  end

  local lang = get_file_lang(doc)
  local patterns = PATTERNS[lang] or {}

  -- 1. Check language block snippets
  for _, p in ipairs(patterns) do
    if prefix_on_line:sub(-#p.prefix) == p.prefix then
      return p.text
    end
  end

  -- Extract current word at cursor
  local word_start_l, word_start_c = translate.start_of_word(doc, line, col)
  local current_word = doc:get_text(word_start_l, word_start_c, line, col)

  -- 2. Check LSP completion cache for active language server
  local ac = package.loaded["plugins.autocomplete"]
  if ac and #current_word >= config.plugins.ghost_text.min_trigger_len then
    local maps = { ac.map_manually, ac.map }
    for _, m in ipairs(maps) do
      if m then
        for _, v in pairs(m) do
          if v.items then
            for _, item in pairs(v.items) do
              local text = type(item) == "table" and (item.text or item.label) or tostring(item)
              if text:sub(1, #current_word) == current_word and #text > #current_word then
                local suffix = text:sub(#current_word + 1)
                -- If text immediately after cursor already equals suffix, do not duplicate
                if line_text:sub(col, col + #suffix - 1) ~= suffix then
                  return suffix
                end
              end
            end
          end
        end
      end
    end
  end

  -- 3. Check word tokens locally in current buffer within a bounded window (±60 lines)
  -- This provides instant word completions without hanging the UI on large files.
  if #current_word >= config.plugins.ghost_text.min_trigger_len then
    local word_pat = "^" .. current_word:gsub("(%W)", "%%%1") .. "([%w_]+)$"
    local min_l = math.max(1, line - 20)
    local max_l = math.min(#doc.lines, line + 20)
    for l = min_l, max_l do
      local lstr = doc.lines[l]
      if lstr then
        for w in lstr:gmatch("[%w_]+") do
          local suffix = w:match(word_pat)
          if suffix and #suffix > 0 then
            if line_text:sub(col, col + #suffix - 1) ~= suffix then
              return suffix
            end
          end
        end
      end
    end
  end

  return nil
end

local function update_ghost(doc)
  if not doc then
    clear_ghost()
    return
  end
  local line1, col1, line2, col2 = doc:get_selection()
  if line1 ~= line2 or col1 ~= col2 then
    clear_ghost()
    return
  end

  local candidate = compute_ghost_text(doc, line1, col1)
  if candidate and #candidate > 0 then
    ghost.doc = doc
    ghost.line = line1
    ghost.col = col1
    ghost.text = candidate
    ghost.lines = {}
    for l in (candidate .. "\n"):gmatch("(.-)\n") do
      table.insert(ghost.lines, l)
    end
    ghost.active = true
    core.redraw = true
  else
    clear_ghost()
  end
end

-- Debounced document change scheduling so rapid typing doesn't spawn a thread + scan maps per char
local ghost_gen = 0
local ghost_pending_doc = nil
local ghost_pending_time = 0
local ghost_worker_running = false

local function schedule_ghost_update(doc)
  ghost_gen = ghost_gen + 1
  ghost_pending_doc = doc
  ghost_pending_time = system.get_time() + 0.12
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

-- Hook Document changes to update ghost text
local doc_raw_insert = Doc.raw_insert
function Doc:raw_insert(line, col, text, undo_stack, time)
  doc_raw_insert(self, line, col, text, undo_stack, time)
  if is_editor_doc(self) and self == (core.active_view and core.active_view.doc) then
    schedule_ghost_update(self)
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
  if ghost.active and (ghost.line ~= line1 or ghost.col ~= col1 or ghost.doc ~= self or not is_editor_doc(self)) then
    clear_ghost()
  end
end

-- Render Ghost Text Inline with space preservation (exactly like VS Code)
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
    local ghost_color = config.plugins.ghost_text.color or style.syntax["comment"] or _COLOR_CACHE_0
    local gline = ghost.lines[1] or ""
    local ghost_drawn = false
    local cur_col = 1

    for tidx, type, text in self.doc.highlighter:each_token(line) do
      local color = style.syntax[type]
      local font = style.syntax_fonts[type] or default_font
      if tidx == last_token then text = text:sub(1, -2) end
      local token_len = #text

      if not ghost_drawn and ghost.col >= cur_col and ghost.col <= cur_col + token_len then
        -- Split token at ghost.col
        local split_idx = ghost.col - cur_col
        local part_before = text:sub(1, split_idx)
        local part_after = text:sub(split_idx + 1)

        if #part_before > 0 then
          tx = renderer.draw_text(font, part_before, tx, ty, color)
        end

        -- Draw ghost text inline, giving space dynamically advancing tx!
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

    -- If cursor is at or past end of line
    if not ghost_drawn and #gline > 0 then
      renderer.draw_text(default_font, gline, tx, ty, ghost_color)
    end

    return self:get_line_height()
  end)

  if ok and res then
    return res
  end
  return old_draw_line_text(self, line, x, y)
end

-- Render Multi-Line continuation only on empty lines below (never over existing code)
local old_draw_overlay = DocView.draw_overlay
function DocView:draw_overlay()
  old_draw_overlay(self)

  if ghost.active and ghost.doc == self.doc and core.active_view == self and is_editor_doc(self.doc) and ghost.lines and #ghost.lines > 1 then
    local line1, col1 = self.doc:get_selection()
    if line1 == ghost.line and col1 == ghost.col then
      local font = self:get_font()
      local lh = self:get_line_height()
      local y_off = self.get_line_text_y_offset and self:get_line_text_y_offset() or 0
      local ghost_color = config.plugins.ghost_text.color or style.syntax["comment"] or _COLOR_CACHE_0
      local _, sy = self:get_line_screen_position(ghost.line, ghost.col)

      core.push_clip_rect(self.position.x, self.position.y, self.size.x, self.size.y)
      for i = 2, #ghost.lines do
        local target_line = ghost.line + i - 1
        -- Only draw continuation if target line is beyond EOF or entirely whitespace
        local existing = self.doc.lines[target_line]
        if not existing or existing:match("^%s*$") then
          local gline = ghost.lines[i]
          local next_y = sy + (i - 1) * lh + y_off
          local line_base_x = self:get_line_screen_position(ghost.line)
          renderer.draw_text(font, gline, line_base_x, next_y, ghost_color)
        end
      end
      core.pop_clip_rect()
    end
  end
end

-- Commands & Predicates for Tab Accept / Esc Reject
local function has_ghost()
  local av = core.active_view
  if not av or not is_editor_doc(av.doc) then
    return false
  end
  local ac = package.loaded["plugins.autocomplete"]
  if ac and ac.is_open and ac.is_open() then
    return false
  end
  return ghost.active 
     and (av:is(DocView) or av:extends(DocView))
     and av.doc == ghost.doc
     and ghost.text ~= nil
end

command.add(has_ghost, {
  ["ghost-text:accept"] = function()
    if has_ghost() then
      local text = ghost.text
      local doc = ghost.doc
      clear_ghost()
      doc:text_input(text)
    end
  end,

  ["ghost-text:reject"] = function()
    if has_ghost() then
      clear_ghost()
    end
  end
})

-- Keybindings: Priority mapping for Tab (Accept) and Esc (Reject)
keymap.add {
  ["tab"]    = "ghost-text:accept",
  ["escape"] = "ghost-text:reject"
}

return {
  clear = clear_ghost,
  update = update_ghost,
  get_ghost = function() return ghost end
}
