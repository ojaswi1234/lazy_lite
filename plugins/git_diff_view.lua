-- mod-version:3
local core     = require "core"
local style    = require "core.style"
local common   = require "core.common"
local DocView  = require "core.docview"
local Doc      = require "core.doc"
local renderer = require "renderer"
local git_core = require "libraries.git_core"

-- Cached immutable colors for GC safety
local _COLOR_CACHE_0 = { 150, 255, 150, 255 }
local _COLOR_CACHE_1 = {  40, 120,  40,  50 }
local _COLOR_CACHE_2 = { 250,  80,  80, 255 }
local _COLOR_CACHE_3 = { 255, 150, 150, 255 }
local _COLOR_CACHE_4 = { 180,  40,  40,  50 }
local _COLOR_CACHE_5 = {  80, 200,  80, 255 }
local _COLOR_CACHE_6 = {  40,  80, 180,  40 }
local _PR_BAR_BG     = {  24,  28,  36, 238 }
local _PR_BAR_BD     = {  70,  82, 102, 220 }
local _PR_GREEN      = {  75, 205, 125, 255 }
local _PR_GREEN_BG   = {  50, 165,  95,  55 }
local _PR_ORANGE     = { 245, 175,  65, 255 }
local _PR_ORANGE_BG  = { 215, 140,  45,  55 }
local _PR_BLUE       = {  95, 175, 255, 255 }
local _PR_BLUE_BG    = {  60, 130, 215,  55 }
local _PR_PURPLE     = { 185, 135, 250, 255 }
local _PR_PURPLE_BG  = { 155, 100, 225,  55 }
local _PR_HOV_BG     = { 255, 255, 255,  32 }
local _COMMENT_BADGE = {  95, 185, 255, 255 }

local GitDiffView = DocView:extend()

function GitDiffView:new(diff_text, filename, opts)
  local doc = Doc()
  local orig_name = (filename or "Git Diff"):match("^(.+) %(Diff%)$")
    or (filename or ""):match("^(.+) %(Current vs Incoming%)$")
    or filename
  doc.filename = nil
  pcall(function()
    local syntax = require "core.syntax"
    local syn = syntax.get(orig_name)
    if syn then doc.syntax = syn end
  end)

  self.opts = opts or {}
  self.pr_number = self.opts.pr_number
  self.pr_cwd = self.opts.cwd
  self.commented_lines = {}
  self._pr_btn_rects = {}
  self._pr_hover_id = nil
  self.hovered_gutter_line = nil

  self.line_status = {}
  local lines = {}

  local cur_file = nil
  local old_ln = 0
  local new_ln = 0
  local in_hunk = false

  for line in ((diff_text or "") .. "\n"):gmatch("([^\r\n]*)\r?\n") do
    local diff_hdr = line:match("^diff %-%-git a/.+ b/(.+)$")
    local plus_hdr = line:match("^%+%+%+ b/(.+)$")
    if diff_hdr then
      cur_file = diff_hdr
      in_hunk = false
      table.insert(lines, "FILE: " .. cur_file)
      table.insert(self.line_status, { status = "file", old = "", new = "", file = cur_file })
    elseif plus_hdr then
      cur_file = plus_hdr
    elseif not in_hunk then
      local o, n = line:match("^@@ %-(%d+),?%d* %+(%d+),?%d* @@")
      if o and n then
        old_ln = tonumber(o)
        new_ln = tonumber(n)
        in_hunk = true
        table.insert(lines, string.rep("-", 60))
        table.insert(self.line_status, { status = "header", old = "", new = "", file = cur_file })
      end
    else
      local o, n = line:match("^@@ %-(%d+),?%d* %+(%d+),?%d* @@")
      if o and n then
        old_ln = tonumber(o)
        new_ln = tonumber(n)
        table.insert(lines, string.rep("-", 60))
        table.insert(self.line_status, { status = "header", old = "", new = "", file = cur_file })
      elseif line:sub(1, 1) == "+" then
        table.insert(lines, line)
        table.insert(self.line_status, { status = "added", old = "", new = tostring(new_ln), file = cur_file, line_num = new_ln, side = "RIGHT" })
        new_ln = new_ln + 1
      elseif line:sub(1, 1) == "-" then
        table.insert(lines, line)
        table.insert(self.line_status, { status = "deleted", old = tostring(old_ln), new = "", file = cur_file, line_num = old_ln, side = "LEFT" })
        old_ln = old_ln + 1
      elseif line:sub(1, 1) == " " then
        table.insert(lines, line)
        table.insert(self.line_status, { status = "normal", old = tostring(old_ln), new = tostring(new_ln), file = cur_file, line_num = new_ln, side = "RIGHT" })
        old_ln = old_ln + 1
        new_ln = new_ln + 1
      elseif line == "\\ No newline at end of file" then
        -- skip marker
      elseif line == "" then
        table.insert(lines, "")
        table.insert(self.line_status, { status = "normal", old = tostring(old_ln), new = tostring(new_ln), file = cur_file, line_num = new_ln, side = "RIGHT" })
        old_ln = old_ln + 1
        new_ln = new_ln + 1
      else
        in_hunk = false
      end
    end
  end

  local final_text = table.concat(lines, "\n")
  if final_text == "" then final_text = "No changes or binary file." end
  doc:insert(1, 1, final_text)
  doc:clean()

  -- Keep diff views strictly read-only
  doc.read_only = true
  doc.insert = function() end
  doc.remove = function() end
  doc.save = function() end
  doc.abs_filename = ""

  GitDiffView.super.new(self, doc)
  self.name = filename or "Git Diff"
end

function GitDiffView:get_name()
  return self.name
end

function GitDiffView:supports_text_input()
  return false
end

function GitDiffView:draw_cursor(x, y)
end

function GitDiffView:draw_line_body(line, x, y)
  local st = self.line_status[line]
  if st then
    local status = st.status
    if status == "added" then
      renderer.draw_rect(0, y, self.size.x, self:get_line_height(), _COLOR_CACHE_1)
    elseif status == "deleted" then
      renderer.draw_rect(0, y, self.size.x, self:get_line_height(), _COLOR_CACHE_4)
    elseif status == "header" or status == "file" then
      renderer.draw_rect(0, y, self.size.x, self:get_line_height(), _COLOR_CACHE_6)
    end
  end
  GitDiffView.super.draw_line_body(self, line, x, y)
end

function GitDiffView:get_gutter_width()
  local font = self:get_font()
  return font:get_width(" 9999 | 9999 ") + style.padding.x * 2
end

function GitDiffView:draw_line_gutter(line, x, y, width)
  local st = self.line_status[line]
  if not st then return GitDiffView.super.draw_line_gutter(self, line, x, y, width) end

  local lh = self:get_line_height()
  local status = st.status
  if status == "added" then
    renderer.draw_rect(x, y, width, lh, _COLOR_CACHE_1)
    renderer.draw_rect(x + width - 4 * SCALE, y, 4 * SCALE, lh, _COLOR_CACHE_5)
  elseif status == "deleted" then
    renderer.draw_rect(x, y, width, lh, _COLOR_CACHE_4)
    renderer.draw_rect(x + width - 4 * SCALE, y, 4 * SCALE, lh, _COLOR_CACHE_2)
  elseif status == "header" or status == "file" then
    renderer.draw_rect(x, y, width, lh, _COLOR_CACHE_6)
  end

  local color = style.dim
  if status == "added" then color = _COLOR_CACHE_0
  elseif status == "deleted" then color = _COLOR_CACHE_3 end

  local old_text = st.old or ""
  local new_text = st.new or ""
  local hw = width / 2
  local font = self:get_font()
  common.draw_text(font, color, old_text, "right", x, y, hw - 4 * SCALE, lh)
  common.draw_text(font, color, new_text, "right", x + hw, y, hw - 4 * SCALE, lh)

  -- PR Inline Review Comment gutter badge (`+` on hover, `*` when commented)
  if self.pr_number and st.file and st.line_num then
    if self.commented_lines[line] then
      common.draw_text(font, _COMMENT_BADGE, "💬", "left", x + 2 * SCALE, y, width, lh)
    elseif self.hovered_gutter_line == line then
      common.draw_text(font, _PR_BLUE, "+", "left", x + 3 * SCALE, y, width, lh)
    end
  end
end

function GitDiffView:draw()
  self._pr_btn_rects = {}
  GitDiffView.super.draw(self)

  -- Top PR Review Bar when viewing a GitHub Pull Request Diff
  if self.pr_number then
    local font = style.font
    local h = math.floor(font:get_height() + 10 * SCALE)
    local by = self.position.y + 8 * SCALE
    local pad_x = math.floor(8 * SCALE)

    local buttons = {
      { id = "pr:approve", lbl = "✓ Approve",         fg = _PR_GREEN,  bg = _PR_GREEN_BG,  act = "approve" },
      { id = "pr:req",     lbl = "! Request Changes", fg = _PR_ORANGE, bg = _PR_ORANGE_BG, act = "request_changes" },
      { id = "pr:cmt",     lbl = "💬 Review Comment",  fg = _PR_BLUE,   bg = _PR_BLUE_BG,   act = "comment" },
      { id = "pr:merge",   lbl = "Merge PR",          fg = _PR_PURPLE, bg = _PR_PURPLE_BG, act = "merge" },
    }
    local title_lbl = "PR #" .. tostring(self.pr_number) .. "  |  Click gutter + to comment"
    local tot_w = font:get_width(title_lbl) + pad_x * 2
    for _, b in ipairs(buttons) do
      b.w = math.ceil(font:get_width(b.lbl) + 12 * SCALE)
      tot_w = tot_w + b.w + 6 * SCALE
    end
    local bx = math.max(self.position.x + 12 * SCALE, self.position.x + self.size.x - tot_w - 22 * SCALE)

    renderer.draw_rect(bx - 1, by - 1, tot_w + 2, h + 2, _PR_BAR_BD)
    renderer.draw_rect(bx, by, tot_w, h, _PR_BAR_BG)

    local cx = bx + pad_x
    renderer.draw_text(font, title_lbl, cx, by + math.floor((h - font:get_height()) * 0.5), style.dim)
    cx = cx + font:get_width(title_lbl) + pad_x
    for _, b in ipairs(buttons) do
      local bg = (self._pr_hover_id == b.id) and _PR_HOV_BG or b.bg
      renderer.draw_rect(cx, by + 2 * SCALE, b.w, h - 4 * SCALE, bg)
      common.draw_text(font, b.fg, b.lbl, "center", cx, by + 2 * SCALE, b.w, h - 4 * SCALE)
      self._pr_btn_rects[#self._pr_btn_rects + 1] = { id = b.id, x = cx, y = by + 2 * SCALE, w = b.w, h = h - 4 * SCALE, act = b.act }
      cx = cx + b.w + 6 * SCALE
    end
  end
end

function GitDiffView:on_mouse_moved(x, y, dx, dy)
  local gw = self:get_gutter_width()
  if self.pr_number and x >= self.position.x and x <= (self.position.x + gw) and y >= self.position.y then
    local line = self:resolve_screen_position(x, y)
    if self.hovered_gutter_line ~= line then
      self.hovered_gutter_line = line
      core.redraw = true
    end
  elseif self.hovered_gutter_line then
    self.hovered_gutter_line = nil
    core.redraw = true
  end

  local prev = self._pr_hover_id
  self._pr_hover_id = nil
  for _, r in ipairs(self._pr_btn_rects or {}) do
    if x >= r.x and x <= (r.x + r.w) and y >= r.y and y <= (r.y + r.h) then
      self._pr_hover_id = r.id
      self.cursor = "arrow"
      break
    end
  end
  if self._pr_hover_id ~= prev then core.redraw = true end
  if self._pr_hover_id then return end

  return GitDiffView.super.on_mouse_moved(self, x, y, dx, dy)
end

function GitDiffView:on_mouse_pressed(button, x, y, clicks)
  if button == "left" then
    for _, r in ipairs(self._pr_btn_rects or {}) do
      if x >= r.x and x <= (r.x + r.w) and y >= r.y and y <= (r.y + r.h) then
        local cwd = self.pr_cwd or core.project_dir or ""
        local pr_num = self.pr_number
        if r.act == "approve" then
          core.command_view:enter("Approval Comment (optional) for PR #" .. pr_num, {
            submit = function(body)
              git_core.submit_pr_review(cwd, pr_num, "approve", body, function(_, err)
                if err then core.error("[PR Review] %s", err) else core.log("[PR Review] Approved PR #%s", pr_num) end
              end)
            end,
          })
        elseif r.act == "request_changes" or r.act == "comment" then
          local title = (r.act == "request_changes") and "Request Changes Comment" or "Review Comment"
          core.command_view:enter(title .. " for PR #" .. pr_num, {
            submit = function(body)
              git_core.submit_pr_review(cwd, pr_num, r.act, body, function(_, err)
                if err then core.error("[PR Review] %s", err) else core.log("[PR Review] Submitted %s on PR #%s", r.act, pr_num) end
              end)
            end,
          })
        elseif r.act == "merge" then
          core.command_view:enter("Merge Method for PR #" .. pr_num .. " (squash / merge / rebase)", {
            text = "squash",
            submit = function(method)
              git_core.merge_pr(cwd, pr_num, method, false, function(_, err)
                if err then core.error("[PR Merge] %s", err)
                else
                  core.log("[PR Merge] Merged PR #%s (%s)", pr_num, method)
                  local command = require "core.command"
                  if command.map["git-timeline:refresh"] then pcall(command.perform, "git-timeline:refresh") end
                end
              end)
            end,
          })
        end
        return true
      end
    end

    -- Gutter click on PR diff line posts an inline GitHub PR review comment
    local gw = self:get_gutter_width()
    if self.pr_number and x >= self.position.x and x <= (self.position.x + gw) then
      local line = self:resolve_screen_position(x, y)
      local st = self.line_status[line]
      if st and st.file and st.line_num then
        local cwd = self.pr_cwd or core.project_dir or ""
        local pr_num = self.pr_number
        core.command_view:enter(string.format("Inline Comment (%s:%d)", st.file, st.line_num), {
          submit = function(body)
            git_core.submit_pr_line_comment(cwd, pr_num, st.file, st.line_num, st.side, body, function(_, err)
              if err then
                core.error("[PR Line Comment] %s", err)
              else
                self.commented_lines[line] = true
                core.log("[PR Line Comment] Posted on %s:%d", st.file, st.line_num)
                core.redraw = true
              end
            end)
          end,
        })
        return true
      end
    end
  end
  return GitDiffView.super.on_mouse_pressed(self, button, x, y, clicks)
end

return GitDiffView
