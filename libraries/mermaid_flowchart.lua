-- libraries/mermaid_flowchart.lua
-- Pure-Lua MermaidJS Flowchart / Graph Compiler, Layout Engine, and Interactive Renderer
-- Supports flowchart / graph (TD, TB, BT, LR, RL), subgraphs, all major node shapes,
-- chained & fan-out/fan-in edges, custom style / classDef colors, interactive path
-- highlighting, node inspection, pan/zoom, and crisp Lite XL primitive drawing.

local common = require "core.common"

local M = {}

-- ── String & Color Utilities ─────────────────────────────────────────────────
local function trim(s)
  return (tostring(s or ""):match("^%s*(.-)%s*$")) or ""
end

local function unquote(s)
  s = trim(s)
  if (#s >= 2) and ((s:sub(1, 1) == '"' and s:sub(-1) == '"') or (s:sub(1, 1) == "'" and s:sub(-1) == "'")) then
    s = s:sub(2, -2)
  end
  return s
end

local function normalize_label(raw, fallback)
  local s = unquote(raw or "")
  s = s:gsub("<[bB][rR]%s*/?>", "\n")
  s = s:gsub("\\n", "\n")
  s = s:gsub("&nbsp;", " "):gsub("&amp;", "&"):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"')
  s = trim(s)
  if s == "" then return fallback or "" end
  return s
end

local function parse_hex_color(hex)
  if type(hex) ~= "string" then return nil end
  local h = hex:match("^%s*#([%da-fA-F]+)%s*$")
  if not h then return nil end
  if #h == 3 then
    local r = tonumber(h:sub(1, 1) .. h:sub(1, 1), 16)
    local g = tonumber(h:sub(2, 2) .. h:sub(2, 2), 16)
    local b = tonumber(h:sub(3, 3) .. h:sub(3, 3), 16)
    return { r, g, b, 255 }
  elseif #h == 6 or #h == 8 then
    local r = tonumber(h:sub(1, 2), 16)
    local g = tonumber(h:sub(3, 4), 16)
    local b = tonumber(h:sub(5, 6), 16)
    local a = (#h == 8) and tonumber(h:sub(7, 8), 16) or 255
    return { r, g, b, a }
  end
  return nil
end

local NAMED_COLORS = {
  red = { 220, 75, 75, 255 }, green = { 65, 175, 105, 255 }, blue = { 70, 145, 235, 255 },
  yellow = { 230, 185, 55, 255 }, orange = { 235, 140, 55, 255 }, purple = { 165, 105, 225, 255 },
  pink = { 225, 105, 165, 255 }, cyan = { 60, 190, 210, 255 }, teal = { 50, 165, 155, 255 },
  gray = { 130, 136, 146, 255 }, grey = { 130, 136, 146, 255 },
  white = { 245, 245, 248, 255 }, black = { 25, 28, 34, 255 },
}

local function parse_css_props(prop_str)
  local res = {}
  for part in tostring(prop_str or ""):gmatch("([^,;]+)") do
    local k, v = part:match("^%s*([%w%-]+)%s*:%s*(.-)%s*$")
    if k and v then
      k = k:lower()
      local col = parse_hex_color(v) or NAMED_COLORS[v:lower()]
      if k == "fill" and col then
        res.fill = col
      elseif k == "stroke" and col then
        res.stroke = col
      elseif k == "color" and col then
        res.color = col
      elseif k == "stroke-width" then
        res.stroke_width = tonumber(v:match("(%d+)"))
      elseif k == "stroke-dasharray" then
        res.dashed = true
      end
    end
  end
  return res
end

local function split_top_level_edges(stmt)
  -- Splits statements separated by semicolons outside quotes/brackets
  local out = {}
  local cur = {}
  local in_q = nil
  local depth_sq, depth_pr, depth_cr = 0, 0, 0
  local i = 1
  local n = #stmt
  while i <= n do
    local ch = stmt:sub(i, i)
    if in_q then
      table.insert(cur, ch)
      if ch == in_q and stmt:sub(i - 1, i - 1) ~= "\\" then in_q = nil end
    else
      if ch == '"' or ch == "'" then
        in_q = ch
        table.insert(cur, ch)
      elseif ch == "[" then depth_sq = depth_sq + 1; table.insert(cur, ch)
      elseif ch == "]" then depth_sq = math.max(0, depth_sq - 1); table.insert(cur, ch)
      elseif ch == "(" then depth_pr = depth_pr + 1; table.insert(cur, ch)
      elseif ch == ")" then depth_pr = math.max(0, depth_pr - 1); table.insert(cur, ch)
      elseif ch == "{" then depth_cr = depth_cr + 1; table.insert(cur, ch)
      elseif ch == "}" then depth_cr = math.max(0, depth_cr - 1); table.insert(cur, ch)
      elseif ch == ";" and depth_sq == 0 and depth_pr == 0 and depth_cr == 0 then
        local part = trim(table.concat(cur))
        if part ~= "" then table.insert(out, part) end
        cur = {}
      else
        table.insert(cur, ch)
      end
    end
    i = i + 1
  end
  local tail = trim(table.concat(cur))
  if tail ~= "" then table.insert(out, tail) end
  return out
end

-- ── Node Token & Shape Parser ────────────────────────────────────────────────
local SHAPE_PATTERNS = {
  { open = "(((",  close = ")))", shape = "double_circle" },
  { open = "([",   close = "])",  shape = "stadium" },
  { open = "[(",   close = ")]",  shape = "cylinder" },
  { open = "[[",   close = "]]",  shape = "subroutine" },
  { open = "{{",   close = "}}",  shape = "hexagon" },
  { open = "((",   close = "))",  shape = "circle" },
  { open = "[/",   close = "/]",  shape = "parallelogram" },
  { open = "[\\",  close = "\\]", shape = "parallelogram_alt" },
  { open = "[/",   close = "\\]", shape = "trapezoid" },
  { open = "[\\",  close = "/]",  shape = "trapezoid_alt" },
  { open = "[",    close = "]",   shape = "rect" },
  { open = "(",    close = ")",   shape = "round" },
  { open = "{",    close = "}",   shape = "diamond" },
  { open = ">",    close = "]",   shape = "asymmetric" },
}

local function find_matching_close(s, start_idx, close_tok)
  local in_q = nil
  local i = start_idx
  local n = #s
  local clen = #close_tok
  while i <= n - clen + 1 do
    local ch = s:sub(i, i)
    if in_q then
      if ch == in_q and s:sub(i - 1, i - 1) ~= "\\" then in_q = nil end
      i = i + 1
    else
      if ch == '"' or ch == "'" then
        in_q = ch
        i = i + 1
      elseif s:sub(i, i + clen - 1) == close_tok then
        return i
      else
        i = i + 1
      end
    end
  end
  return nil
end

local function parse_node_token(tok, graph, src_line, cur_sub)
  tok = trim(tok)
  if tok == "" then return nil end

  -- Extract optional trailing :::className
  local class_tag = nil
  local base_tok, cls = tok:match("^(.-):::([%w_%-%s]+)$")
  if base_tok and trim(base_tok) ~= "" then
    tok = trim(base_tok)
    class_tag = trim(cls)
  end

  local id, shape, label = nil, nil, nil
  local raw_id, rest = tok:match("^([%w_%-%.]+)%s*(.*)$")
  if not raw_id then return nil end
  id = raw_id

  if rest ~= "" then
    for _, sp in ipairs(SHAPE_PATTERNS) do
      if rest:sub(1, #sp.open) == sp.open then
        local cpos = find_matching_close(rest, 1 + #sp.open, sp.close)
        if cpos then
          local inner = rest:sub(1 + #sp.open, cpos - 1)
          shape = sp.shape
          label = normalize_label(inner, id)
          local tail_cls = trim(rest:sub(cpos + #sp.close)):match("^:::([%w_%-]+)$")
          if tail_cls then class_tag = tail_cls end
          break
        end
      end
    end
  end

  local node = graph.nodes[id]
  if not node then
    graph.node_order[#graph.node_order + 1] = id
    node = {
      id = id,
      label = label or id,
      shape = shape or "rect",
      subgraph = cur_sub,
      src_line = src_line,
      classes = {},
    }
    graph.nodes[id] = node
  else
    if label and label ~= "" then node.label = label end
    if shape then node.shape = shape end
    if cur_sub and not node.subgraph then node.subgraph = cur_sub end
    if not node.src_line then node.src_line = src_line end
  end

  if class_tag then
    for cn in class_tag:gmatch("[%w_%-]+") do
      node.classes[cn] = true
    end
  end
  return node
end

-- ── Edge Chain Tokenizer ─────────────────────────────────────────────────────
local EDGE_PREFIXES = {
  -- Dotted links (labeled / arrow / plain)
  { pat = "^(%-%.-%->)%s*|([^|]*)|",  style = "dotted", arrow_end = "arrow", arrow_start = "none" },
  { pat = "^(%-%.-%-)%s*|([^|]*)|",   style = "dotted", arrow_end = "none",  arrow_start = "none" },
  { pat = "^(%-%.)%s*(.-)%s*(%.%->)", style = "dotted", arrow_end = "arrow", arrow_start = "none", mid_label = true },
  { pat = "^(%-%.-%->)",              style = "dotted", arrow_end = "arrow", arrow_start = "none" },
  { pat = "^(%-%.-%-)",               style = "dotted", arrow_end = "none",  arrow_start = "none" },
  -- Thick links
  { pat = "^(===+>)%s*|([^|]*)|",     style = "thick",  arrow_end = "arrow", arrow_start = "none" },
  { pat = "^(===+)%s*|([^|]*)|",      style = "thick",  arrow_end = "none",  arrow_start = "none" },
  { pat = "^(==)%s+([^=>][^=]*)%s+(==+>)", style = "thick", arrow_end = "arrow", arrow_start = "none", mid_label = true },
  { pat = "^(==+>)",                  style = "thick",  arrow_end = "arrow", arrow_start = "none" },
  { pat = "^(===+)",                  style = "thick",  arrow_end = "none",  arrow_start = "none" },
  -- Bidirectional / Special ends
  { pat = "^(<%-%-+>)%s*|([^|]*)|",   style = "solid",  arrow_end = "arrow", arrow_start = "arrow" },
  { pat = "^(<%-%-+>)",               style = "solid",  arrow_end = "arrow", arrow_start = "arrow" },
  { pat = "^(o%-%-+o)%s*|([^|]*)|",    style = "solid",  arrow_end = "circle", arrow_start = "circle" },
  { pat = "^(o%-%-+o)",               style = "solid",  arrow_end = "circle", arrow_start = "circle" },
  { pat = "^(%-%-+o)%s*|([^|]*)|",    style = "solid",  arrow_end = "circle", arrow_start = "none" },
  { pat = "^(%-%-+o)",                style = "solid",  arrow_end = "circle", arrow_start = "none" },
  { pat = "^(%-%-+x)%s*|([^|]*)|",    style = "solid",  arrow_end = "cross", arrow_start = "none" },
  { pat = "^(%-%-+x)",                style = "solid",  arrow_end = "cross", arrow_start = "none" },
  -- Solid arrows & lines
  { pat = "^(%-%-+>)%s*|([^|]*)|",    style = "solid",  arrow_end = "arrow", arrow_start = "none" },
  { pat = "^(%-%-%-+)%s*|([^|]*)|",   style = "solid",  arrow_end = "none",  arrow_start = "none" },
  { pat = "^(%-%-)%s+([^%->][^%-\r\n]-)%s+(%-%-+>)", style = "solid", arrow_end = "arrow", arrow_start = "none", mid_label = true },
  { pat = "^(%-%-)%s+([^%->][^%-\r\n]-)%s+(%-%-%-+)", style = "solid", arrow_end = "none", arrow_start = "none", mid_label = true },
  { pat = "^(%-%-+>)",                style = "solid",  arrow_end = "arrow", arrow_start = "none" },
  { pat = "^(%-%-%-+)",               style = "solid",  arrow_end = "none",  arrow_start = "none" },
}

local function match_edge_at(s, pos)
  local sub = s:sub(pos)
  for _, ep in ipairs(EDGE_PREFIXES) do
    local a, b, c = sub:match(ep.pat)
    if a then
      local matched_str = sub:match(ep.pat .. "()")
      -- Re-find end position cleanly
      local end_pos = select(2, sub:find(ep.pat))
      local lbl = ""
      if ep.mid_label then
        lbl = trim(b or "")
      elseif b then
        lbl = trim(b)
      end
      return {
        style = ep.style,
        arrow_end = ep.arrow_end,
        arrow_start = ep.arrow_start,
        label = normalize_label(lbl, ""),
        next_pos = pos + end_pos,
      }
    end
  end
  return nil
end

local function parse_chain_statement(stmt, graph, src_line, cur_sub)
  -- Walk left-to-right separating node groups (supporting '&') and edge operators
  local groups = {}
  local edges = {}
  local buf = {}
  local in_q = nil
  local sq, pr, cr = 0, 0, 0
  local i = 1
  local n = #stmt

  while i <= n do
    local ch = stmt:sub(i, i)
    if in_q then
      table.insert(buf, ch)
      if ch == in_q and stmt:sub(i - 1, i - 1) ~= "\\" then in_q = nil end
      i = i + 1
    else
      if ch == '"' or ch == "'" then
        in_q = ch
        table.insert(buf, ch)
        i = i + 1
      elseif ch == "[" then sq = sq + 1; table.insert(buf, ch); i = i + 1
      elseif ch == "]" then sq = math.max(0, sq - 1); table.insert(buf, ch); i = i + 1
      elseif ch == "(" then pr = pr + 1; table.insert(buf, ch); i = i + 1
      elseif ch == ")" then pr = math.max(0, pr - 1); table.insert(buf, ch); i = i + 1
      elseif ch == "{" then cr = cr + 1; table.insert(buf, ch); i = i + 1
      elseif ch == "}" then cr = math.max(0, cr - 1); table.insert(buf, ch); i = i + 1
      elseif sq == 0 and pr == 0 and cr == 0 and (ch == "-" or ch == "=" or ch == "<" or ch == "o") then
        local em = match_edge_at(stmt, i)
        if em then
          table.insert(groups, trim(table.concat(buf)))
          table.insert(edges, em)
          buf = {}
          i = em.next_pos
        else
          table.insert(buf, ch)
          i = i + 1
        end
      else
        table.insert(buf, ch)
        i = i + 1
      end
    end
  end
  local last_g = trim(table.concat(buf))
  if last_g ~= "" then table.insert(groups, last_g) end

  if #groups == 0 then return false end

  local function parse_group(g_str)
    local ids = {}
    -- Split by '&' outside quotes/brackets
    local parts = {}
    local cur = {}
    local gq, gsq, gpr, gcr = nil, 0, 0, 0
    for k = 1, #g_str do
      local c = g_str:sub(k, k)
      if gq then
        table.insert(cur, c)
        if c == gq and g_str:sub(k - 1, k - 1) ~= "\\" then gq = nil end
      else
        if c == '"' or c == "'" then gq = c; table.insert(cur, c)
        elseif c == "[" then gsq = gsq + 1; table.insert(cur, c)
        elseif c == "]" then gsq = math.max(0, gsq - 1); table.insert(cur, c)
        elseif c == "(" then gpr = gpr + 1; table.insert(cur, c)
        elseif c == ")" then gpr = math.max(0, gpr - 1); table.insert(cur, c)
        elseif c == "{" then gcr = gcr + 1; table.insert(cur, c)
        elseif c == "}" then gcr = math.max(0, gcr - 1); table.insert(cur, c)
        elseif c == "&" and gsq == 0 and gpr == 0 and gcr == 0 then
          table.insert(parts, trim(table.concat(cur)))
          cur = {}
        else
          table.insert(cur, c)
        end
      end
    end
    local tail = trim(table.concat(cur))
    if tail ~= "" then table.insert(parts, tail) end

    for _, p in ipairs(parts) do
      local nd = parse_node_token(p, graph, src_line, cur_sub)
      if nd then table.insert(ids, nd.id) end
    end
    return ids
  end

  local parsed_groups = {}
  for _, g in ipairs(groups) do
    table.insert(parsed_groups, parse_group(g))
  end

  for idx = 1, #edges do
    local from_ids = parsed_groups[idx] or {}
    local to_ids = parsed_groups[idx + 1] or {}
    local ed = edges[idx]
    for _, fid in ipairs(from_ids) do
      for _, tid in ipairs(to_ids) do
        table.insert(graph.edges, {
          from = fid,
          to = tid,
          label = ed.label or "",
          style = ed.style or "solid",
          arrow_end = ed.arrow_end or "arrow",
          arrow_start = ed.arrow_start or "none",
          src_line = src_line,
        })
      end
    end
  end
  return true
end

-- ── Main Mermaid Parser ──────────────────────────────────────────────────────
function M.parse(raw_text)
  if type(raw_text) ~= "string" then return nil, "empty" end

  -- Strip optional %%{init:...}%% blocks
  local cleaned = raw_text:gsub("%%%%%b{}%%%%", "")
  local raw_lines = {}
  for line in (cleaned .. "\n"):gmatch("([^\r\n]*)\r?\n") do
    table.insert(raw_lines, line)
  end

  local graph = {
    kind = nil,
    direction = "TD",
    nodes = {},
    node_order = {},
    edges = {},
    subgraphs = {},
    class_defs = {},
    styles = {},
    link_styles = {},
    raw_lines = raw_lines,
  }

  local sub_stack = {}
  local found_header = false

  for line_no, orig_line in ipairs(raw_lines) do
    -- Strip line comments (%% ... )
    local line = orig_line:gsub("%%%%.*$", "")
    line = trim(line)
    if line == "" then goto next_line end

    if not found_header then
      local kw, dir = line:match("^([%a]+)%s+([A-Za-z]+)%s*;?$")
      if not kw then kw = line:match("^([%a]+)%s*;?$") end
      if kw then
        local lkw = kw:lower()
        if lkw == "flowchart" or lkw == "graph" then
          found_header = true
          graph.kind = "flowchart"
          local d = (dir or "TD"):upper()
          if d == "TB" then d = "TD" end
          if d == "TD" or d == "BT" or d == "LR" or d == "RL" then
            graph.direction = d
          end
          goto next_line
        else
          return nil, "Unsupported diagram type: " .. kw
        end
      end
      goto next_line
    end

    for _, stmt in ipairs(split_top_level_edges(line)) do
      local low = stmt:lower()
      local cur_sub = (#sub_stack > 0) and sub_stack[#sub_stack].id or nil

      if low:match("^subgraph%s+") or low == "subgraph" then
        local rest = trim(stmt:sub(9))
        local sg_id, sg_title = rest:match("^([%w_%-%.]+)%s*%[(.-)%]$")
        if not sg_id then
          sg_id = trim(rest)
          sg_title = sg_id
        end
        sg_id = (sg_id ~= "" and sg_id) or ("sg_" .. tostring(#graph.subgraphs + 1))
        sg_title = normalize_label(sg_title, sg_id)
        local sg = {
          id = sg_id,
          title = sg_title,
          parent = cur_sub,
          src_line = line_no,
          nodes = {},
        }
        table.insert(graph.subgraphs, sg)
        table.insert(sub_stack, sg)
      elseif low == "end" then
        if #sub_stack > 0 then table.remove(sub_stack) end
      elseif low:match("^direction%s+") then
        local d = trim(stmt:sub(10)):upper()
        if d == "TB" then d = "TD" end
        if #sub_stack > 0 then sub_stack[#sub_stack].direction = d end
      elseif low:match("^classdef%s+") then
        local cname, props = stmt:match("^[cC][lL][aA][sS][sS][dD][eE][fF]%s+([%w_%-]+)%s+(.+)$")
        if cname then
          graph.class_defs[cname] = parse_css_props(props)
        end
      elseif low:match("^class%s+") then
        local nlist, cname = stmt:match("^[cC][lL][aA][sS][sS]%s+([^%s]+)%s+([%w_%-]+)$")
        if nlist and cname then
          for nid in nlist:gmatch("[^,]+") do
            nid = trim(nid)
            local nd = parse_node_token(nid, graph, line_no, cur_sub)
            if nd then nd.classes[cname] = true end
          end
        end
      elseif low:match("^style%s+") then
        local nid, props = stmt:match("^[sS][tT][yY][lL][eE]%s+([%w_%-%.]+)%s+(.+)$")
        if nid then
          graph.styles[nid] = parse_css_props(props)
        end
      elseif low:match("^linkstyle%s+") or low:match("^click%s+") or low:match("^acc") then
        -- Gracefully ignore click/accessibility/linkStyle directives without dropping valid nodes
      else
        parse_chain_statement(stmt, graph, line_no, cur_sub)
      end
    end

    ::next_line::
  end

  if not found_header then
    return nil, "No flowchart/graph header"
  end
  if #graph.node_order == 0 then
    return nil, "Empty flowchart"
  end

  -- Apply classDef + explicit style overrides to each node & populate subgraph node sets
  local sg_map = {}
  for _, sg in ipairs(graph.subgraphs) do sg_map[sg.id] = sg end

  for _, id in ipairs(graph.node_order) do
    local nd = graph.nodes[id]
    local resolved_style = {}
    for cn in pairs(nd.classes or {}) do
      local cdef = graph.class_defs[cn]
      if cdef then
        for k, v in pairs(cdef) do resolved_style[k] = v end
      end
    end
    local st = graph.styles[id]
    if st then
      for k, v in pairs(st) do resolved_style[k] = v end
    end
    nd.custom_style = resolved_style
    if nd.subgraph and sg_map[nd.subgraph] then
      table.insert(sg_map[nd.subgraph].nodes, id)
    end
  end

  return graph
end

-- ── Text Wrapping & Measurement Helpers ──────────────────────────────────────
local function wrap_node_text(text, font, max_text_w)
  local lines = {}
  for para in (tostring(text or "") .. "\n"):gmatch("([^\n]*)\n") do
    if para == "" then
      table.insert(lines, "")
    else
      local cur = ""
      for word in para:gmatch("%S+") do
        local cand = (cur == "") and word or (cur .. " " .. word)
        if font:get_width(cand) <= max_text_w or cur == "" then
          cur = cand
        else
          table.insert(lines, cur)
          cur = word
        end
      end
      if cur ~= "" then table.insert(lines, cur) end
    end
  end
  if #lines == 0 then lines = { "" } end
  local max_w = 0
  for _, l in ipairs(lines) do
    local w = font:get_width(l)
    if w > max_w then max_w = w end
  end
  return lines, max_w
end

-- ── Cycle-Safe Hierarchical Sugiyama Layout ──────────────────────────────────
function M.layout(graph, fonts, avail_w, sc)
  sc = sc or 1
  local node_font = (fonts and fonts.normal) or require("core.style").font
  local small_font = (fonts and fonts.small) or node_font
  local lh = math.floor(node_font:get_height() + 3 * sc)
  local pad_x = math.floor(14 * sc)
  local pad_y = math.floor(9 * sc)
  local max_label_w = math.max(110 * sc, math.min(220 * sc, (avail_w or 600) * 0.42))

  -- Build adjacency + cycle-free spanning DAG for rank assignment
  local out_adj = {}
  local in_adj = {}
  for _, id in ipairs(graph.node_order) do
    out_adj[id] = {}
    in_adj[id] = {}
  end
  for ei, e in ipairs(graph.edges) do
    table.insert(out_adj[e.from], { to = e.to, edge_idx = ei })
    table.insert(in_adj[e.to], { from = e.from, edge_idx = ei })
  end

  -- Mark back-edges via DFS so layout ranking never deadlocks on cycles
  local visit_state = {} -- 0=unvisited, 1=visiting, 2=done
  local dag_out = {}
  local back_edge = {}
  for _, id in ipairs(graph.node_order) do
    dag_out[id] = {}
    visit_state[id] = 0
  end

  local function dfs(u)
    visit_state[u] = 1
    for _, item in ipairs(out_adj[u]) do
      local v = item.to
      if u == v then
        back_edge[item.edge_idx] = true
      elseif visit_state[v] == 1 then
        back_edge[item.edge_idx] = true
      else
        table.insert(dag_out[u], v)
        if visit_state[v] == 0 then dfs(v) end
      end
    end
    visit_state[u] = 2
  end
  for _, id in ipairs(graph.node_order) do
    if visit_state[id] == 0 then dfs(id) end
  end

  -- Topological longest-path ranking
  local rank = {}
  local indeg = {}
  for _, id in ipairs(graph.node_order) do
    rank[id] = 1
    indeg[id] = 0
  end
  for _, id in ipairs(graph.node_order) do
    for _, v in ipairs(dag_out[id]) do
      indeg[v] = indeg[v] + 1
    end
  end
  local q = {}
  for _, id in ipairs(graph.node_order) do
    if indeg[id] == 0 then table.insert(q, id) end
  end
  local qi = 1
  while qi <= #q do
    local u = q[qi]; qi = qi + 1
    for _, v in ipairs(dag_out[u]) do
      if rank[u] + 1 > rank[v] then rank[v] = rank[u] + 1 end
      indeg[v] = indeg[v] - 1
      if indeg[v] == 0 then table.insert(q, v) end
    end
  end

  local max_rank = 1
  local layers = {}
  for _, id in ipairs(graph.node_order) do
    local r = rank[id] or 1
    if r > max_rank then max_rank = r end
    layers[r] = layers[r] or {}
    table.insert(layers[r], id)
  end

  -- Barycenter crossing minimization (4 passes forward/backward)
  local pos_in_layer = {}
  local function refresh_pos()
    for r = 1, max_rank do
      for idx, id in ipairs(layers[r] or {}) do
        pos_in_layer[id] = idx
      end
    end
  end
  refresh_pos()

  for _ = 1, 3 do
    for r = 2, max_rank do
      local lay = layers[r] or {}
      table.sort(lay, function(a, b)
        local sa, ca, sb, cb = 0, 0, 0, 0
        for _, p in ipairs(in_adj[a]) do
          if not back_edge[p.edge_idx] then sa = sa + (pos_in_layer[p.from] or 1); ca = ca + 1 end
        end
        for _, p in ipairs(in_adj[b]) do
          if not back_edge[p.edge_idx] then sb = sb + (pos_in_layer[p.from] or 1); cb = cb + 1 end
        end
        local ba = (ca > 0) and (sa / ca) or (pos_in_layer[a] or 1)
        local bb = (cb > 0) and (sb / cb) or (pos_in_layer[b] or 1)
        if math.abs(ba - bb) > 1e-4 then return ba < bb end
        return (pos_in_layer[a] or 0) < (pos_in_layer[b] or 0)
      end)
      refresh_pos()
    end
    for r = max_rank - 1, 1, -1 do
      local lay = layers[r] or {}
      table.sort(lay, function(a, b)
        local sa, ca, sb, cb = 0, 0, 0, 0
        for _, c in ipairs(out_adj[a]) do
          if not back_edge[c.edge_idx] then sa = sa + (pos_in_layer[c.to] or 1); ca = ca + 1 end
        end
        for _, c in ipairs(out_adj[b]) do
          if not back_edge[c.edge_idx] then sb = sb + (pos_in_layer[c.to] or 1); cb = cb + 1 end
        end
        local ba = (ca > 0) and (sa / ca) or (pos_in_layer[a] or 1)
        local bb = (cb > 0) and (sb / cb) or (pos_in_layer[b] or 1)
        if math.abs(ba - bb) > 1e-4 then return ba < bb end
        return (pos_in_layer[a] or 0) < (pos_in_layer[b] or 0)
      end)
      refresh_pos()
    end
  end

  -- Measure every node box
  local boxes = {}
  for _, id in ipairs(graph.node_order) do
    local nd = graph.nodes[id]
    local wrapped, tw = wrap_node_text(nd.label, node_font, max_label_w)
    local w = math.max(math.floor(72 * sc), tw + pad_x * 2)
    local h = math.max(math.floor(34 * sc), #wrapped * lh + pad_y * 2)
    if nd.shape == "diamond" then
      w = math.floor(w * 1.38 + 16 * sc)
      h = math.floor(h * 1.48 + 10 * sc)
    elseif nd.shape == "circle" or nd.shape == "double_circle" then
      local side = math.max(w, h) + math.floor(8 * sc)
      w, h = side, side
    elseif nd.shape == "hexagon" or nd.shape == "subroutine" or nd.shape == "stadium" then
      w = w + math.floor(14 * sc)
    elseif nd.shape == "cylinder" then
      h = h + math.floor(10 * sc)
    elseif nd.shape == "parallelogram" or nd.shape == "parallelogram_alt" or nd.shape == "trapezoid" or nd.shape == "trapezoid_alt" then
      w = w + math.floor(18 * sc)
    end
    boxes[id] = {
      id = id,
      node = nd,
      wrapped = wrapped,
      text_w = tw,
      w = w,
      h = h,
      rank = rank[id],
      x = 0,
      y = 0,
    }
  end

  -- Check if any edge carries label text to increase inter-rank gap smoothly
  local has_edge_labels = false
  for _, e in ipairs(graph.edges) do
    if e.label and e.label ~= "" then has_edge_labels = true; break end
  end

  local dir = graph.direction or "TD"
  local is_horiz = (dir == "LR" or dir == "RL")
  local is_rev = (dir == "BT" or dir == "RL")

  local node_gap = math.floor(28 * sc)
  local rank_gap = math.floor((has_edge_labels and 56 or 42) * sc)
  local margin = math.floor(28 * sc)
  local back_lane_pad = math.floor(26 * sc)

  -- Assign coordinates in virtual orientation (rank axis + cross axis)
  local layer_major = {}
  local layer_cross_total = {}
  local max_cross = 0

  for r = 1, max_rank do
    local lay = layers[r] or {}
    local max_maj = 0
    local sum_cross = 0
    for idx, id in ipairs(lay) do
      local b = boxes[id]
      local maj = is_horiz and b.w or b.h
      local crs = is_horiz and b.h or b.w
      if maj > max_maj then max_maj = maj end
      sum_cross = sum_cross + crs
      if idx > 1 then sum_cross = sum_cross + node_gap end
    end
    layer_major[r] = max_maj
    layer_cross_total[r] = sum_cross
    if sum_cross > max_cross then max_cross = sum_cross end
  end

  local rank_pos = {}
  local cur_maj = margin
  for idx = 1, max_rank do
    local r = is_rev and (max_rank - idx + 1) or idx
    rank_pos[r] = cur_maj
    cur_maj = cur_maj + (layer_major[r] or 0) + rank_gap
  end
  local total_maj = cur_maj - rank_gap + margin

  -- Keep extra cross-axis gutter on the right/bottom for back-edge loop channels
  local has_back = false
  for _, is_b in pairs(back_edge) do if is_b then has_back = true; break end end
  local total_cross = max_cross + margin * 2 + (has_back and back_lane_pad or 0)

  for r = 1, max_rank do
    local lay = layers[r] or {}
    local start_c = margin + math.floor((max_cross - (layer_cross_total[r] or 0)) / 2)
    local cur_c = start_c
    for _, id in ipairs(lay) do
      local b = boxes[id]
      local maj_center_off = math.floor(((layer_major[r] or 0) - (is_horiz and b.w or b.h)) / 2)
      if is_horiz then
        b.x = rank_pos[r] + maj_center_off
        b.y = cur_c
        cur_c = cur_c + b.h + node_gap
      else
        b.x = cur_c
        b.y = rank_pos[r] + maj_center_off
        cur_c = cur_c + b.w + node_gap
      end
    end
  end

  local world_w = is_horiz and total_maj or total_cross
  local world_h = is_horiz and total_cross or total_maj

  -- Compute Subgraph bounding rectangles BEFORE edge routing and normalize origin >= margin
  local sg_boxes = {}
  local sg_pad_x = math.floor(14 * sc)
  local sg_pad_top = math.floor(24 * sc)
  local sg_pad_bot = math.floor(12 * sc)
  local min_wx, min_wy = math.huge, math.huge
  for _, id in ipairs(graph.node_order) do
    local b = boxes[id]
    if b.x < min_wx then min_wx = b.x end
    if b.y < min_wy then min_wy = b.y end
  end
  for _, sg in ipairs(graph.subgraphs or {}) do
    local minx, miny, maxx, maxy = math.huge, math.huge, -math.huge, -math.huge
    local count = 0
    for _, nid in ipairs(sg.nodes or {}) do
      local b = boxes[nid]
      if b then
        count = count + 1
        if b.x < minx then minx = b.x end
        if b.y < miny then miny = b.y end
        if b.x + b.w > maxx then maxx = b.x + b.w end
        if b.y + b.h > maxy then maxy = b.y + b.h end
      end
    end
    if count > 0 then
      local sx = minx - sg_pad_x
      local sy = miny - sg_pad_top
      local sw = (maxx - minx) + sg_pad_x * 2
      local sh = (maxy - miny) + sg_pad_top + sg_pad_bot
      local min_title_w = small_font:get_width(sg.title or "") + math.floor(24 * sc)
      if sw < min_title_w then
        sx = sx - math.floor((min_title_w - sw) / 2)
        sw = min_title_w
      end
      if sx < min_wx then min_wx = sx end
      if sy < min_wy then min_wy = sy end
      table.insert(sg_boxes, {
        id = sg.id, title = sg.title,
        x = sx, y = sy, w = sw, h = sh,
      })
    end
  end

  local shift_x = (min_wx < margin) and (margin - min_wx) or 0
  local shift_y = (min_wy < margin) and (margin - min_wy) or 0
  if shift_x ~= 0 or shift_y ~= 0 then
    for _, id in ipairs(graph.node_order) do
      local b = boxes[id]
      b.x = b.x + shift_x
      b.y = b.y + shift_y
    end
    for _, sg in ipairs(sg_boxes) do
      sg.x = sg.x + shift_x
      sg.y = sg.y + shift_y
    end
    world_w = world_w + shift_x
    world_h = world_h + shift_y
  end
  for _, sg in ipairs(sg_boxes) do
    if sg.x + sg.w + margin > world_w then world_w = sg.x + sg.w + margin end
    if sg.y + sg.h + margin > world_h then world_h = sg.y + sg.h + margin end
  end

  -- Route edges cleanly with boundary ports & collision-free channel offsets
  local routed_edges = {}
  local back_lane_idx = 0

  -- Group edges by (from, port) so multiple outgoing/incoming edges spread cleanly
  local out_counts, in_counts = {}, {}
  local out_seen, in_seen = {}, {}
  for _, e in ipairs(graph.edges) do
    out_counts[e.from] = (out_counts[e.from] or 0) + 1
    in_counts[e.to] = (in_counts[e.to] or 0) + 1
  end

  local function is_pointed_shape(sh)
    return sh == "diamond" or sh == "circle" or sh == "double_circle" or sh == "hexagon"
  end

  for ei, e in ipairs(graph.edges) do
    local fb = boxes[e.from]
    local tb = boxes[e.to]
    if fb and tb then
      out_seen[e.from] = (out_seen[e.from] or 0) + 1
      in_seen[e.to] = (in_seen[e.to] or 0) + 1
      local o_frac = is_pointed_shape(fb.node.shape) and 0 or ((out_seen[e.from] - (out_counts[e.from] + 1) * 0.5) / math.max(2, out_counts[e.from]))
      local i_frac = is_pointed_shape(tb.node.shape) and 0 or ((in_seen[e.to] - (in_counts[e.to] + 1) * 0.5) / math.max(2, in_counts[e.to]))

      local pts = {}
      local is_b = back_edge[ei] == true or (fb == tb)
      local lx, ly = 0, 0

      if is_horiz then
        local forward = (tb.x >= fb.x)
        if is_b or (not forward) then
          back_lane_idx = back_lane_idx + 1
          local sx = fb.x + math.floor(fb.w / 2)
          local sy = fb.y + fb.h
          local tx = tb.x + math.floor(tb.w / 2)
          local ty = tb.y + tb.h
          local lane_y = math.max(sy, ty) + math.floor((14 + back_lane_idx * 12) * sc)
          if lane_y + margin > world_h then world_h = lane_y + margin end
          pts = { { sx, sy }, { sx, lane_y }, { tx, lane_y }, { tx, ty } }
          lx, ly = math.floor((sx + tx) / 2), lane_y
        else
          local going_right = (tb.x >= fb.x)
          local sx = going_right and (fb.x + fb.w) or fb.x
          local sy = math.floor(fb.y + fb.h * (0.5 + o_frac * 0.45))
          local tx = going_right and tb.x or (tb.x + tb.w)
          local ty = math.floor(tb.y + tb.h * (0.5 + i_frac * 0.45))
          local mid_x = math.floor((sx + tx) / 2)
          if math.abs(sy - ty) < 2 then
            pts = { { sx, sy }, { tx, ty } }
          else
            pts = { { sx, sy }, { mid_x, sy }, { mid_x, ty }, { tx, ty } }
          end
          lx, ly = mid_x, math.floor((sy + ty) / 2)
        end
      else
        local forward = (dir == "BT") and (tb.y <= fb.y) or (tb.y >= fb.y)
        if is_b or (not forward) then
          back_lane_idx = back_lane_idx + 1
          local sx = fb.x + fb.w
          local sy = fb.y + math.floor(fb.h / 2)
          local tx = tb.x + tb.w
          local ty = tb.y + math.floor(tb.h / 2)
          local lane_x = math.max(sx, tx) + math.floor((16 + back_lane_idx * 12) * sc)
          if lane_x + margin > world_w then world_w = lane_x + margin end
          pts = { { sx, sy }, { lane_x, sy }, { lane_x, ty }, { tx, ty } }
          lx, ly = lane_x, math.floor((sy + ty) / 2)
        else
          local going_down = (tb.y >= fb.y)
          local sx = math.floor(fb.x + fb.w * (0.5 + o_frac * 0.45))
          local sy = going_down and (fb.y + fb.h) or fb.y
          local tx = math.floor(tb.x + tb.w * (0.5 + i_frac * 0.45))
          local ty = going_down and tb.y or (tb.y + tb.h)
          local mid_y = math.floor((sy + ty) / 2)
          if math.abs(sx - tx) < 2 then
            pts = { { sx, sy }, { tx, ty } }
          else
            pts = { { sx, sy }, { sx, mid_y }, { tx, mid_y }, { tx, ty } }
          end
          lx, ly = math.floor((sx + tx) / 2), mid_y
        end
      end

      local lbl_w, lbl_h = 0, 0
      if e.label and e.label ~= "" then
        lbl_w = small_font:get_width(e.label) + math.floor(10 * sc)
        lbl_h = small_font:get_height() + math.floor(4 * sc)
      end

      table.insert(routed_edges, {
        idx = ei,
        from = e.from,
        to = e.to,
        label = e.label,
        style = e.style,
        arrow_end = e.arrow_end,
        arrow_start = e.arrow_start,
        pts = pts,
        lx = lx,
        ly = ly,
        lbl_w = lbl_w,
        lbl_h = lbl_h,
        is_back = is_b,
      })
    end
  end

  return {
    graph = graph,
    boxes = boxes,
    node_order = graph.node_order,
    subgraphs = sg_boxes,
    edges = routed_edges,
    world_w = math.max(120 * sc, world_w),
    world_h = math.max(80 * sc, world_h),
    node_count = #graph.node_order,
    edge_count = #routed_edges,
  }
end

-- ── Primitive Shape & Orthogonal Connector Drawing ───────────────────────────
local function draw_rect_outline(x, y, w, h, t, col)
  renderer.draw_rect(x, y, w, t, col)
  renderer.draw_rect(x, y + h - t, w, t, col)
  renderer.draw_rect(x, y, t, h, col)
  renderer.draw_rect(x + w - t, y, t, h, col)
end

local function draw_dashed_h(x1, x2, y, t, col)
  local sx, ex = math.min(x1, x2), math.max(x1, x2)
  local x = sx
  while x < ex do
    local seg = math.min(5, ex - x)
    renderer.draw_rect(x, y - math.floor(t / 2), seg, t, col)
    x = x + 9
  end
end

local function draw_dashed_v(y1, y2, x, t, col)
  local sy, ey = math.min(y1, y2), math.max(y1, y2)
  local y = sy
  while y < ey do
    local seg = math.min(5, ey - y)
    renderer.draw_rect(x - math.floor(t / 2), y, t, seg, col)
    y = y + 9
  end
end

local function draw_segment(p1, p2, t, col, dashed)
  local x1, y1 = math.floor(p1[1]), math.floor(p1[2])
  local x2, y2 = math.floor(p2[1]), math.floor(p2[2])
  if math.abs(y1 - y2) <= 1 then
    if dashed then
      draw_dashed_h(x1, x2, y1, t, col)
    else
      local sx = math.min(x1, x2)
      renderer.draw_rect(sx, y1 - math.floor(t / 2), math.max(t, math.abs(x2 - x1)), t, col)
    end
  elseif math.abs(x1 - x2) <= 1 then
    if dashed then
      draw_dashed_v(y1, y2, x1, t, col)
    else
      local sy = math.min(y1, y2)
      renderer.draw_rect(x1 - math.floor(t / 2), sy, t, math.max(t, math.abs(y2 - y1)), col)
    end
  else
    -- Clean L-step fallback if non-axis-aligned
    local mx = math.floor((x1 + x2) / 2)
    draw_segment({ x1, y1 }, { mx, y1 }, t, col, dashed)
    draw_segment({ mx, y1 }, { mx, y2 }, t, col, dashed)
    draw_segment({ mx, y2 }, { x2, y2 }, t, col, dashed)
  end
end

local function draw_arrowhead(from_pt, to_pt, kind, sz, col)
  local dx = to_pt[1] - from_pt[1]
  local dy = to_pt[2] - from_pt[2]
  local tx, ty = math.floor(to_pt[1]), math.floor(to_pt[2])
  if kind == "circle" then
    local r = math.max(3, math.floor(sz * 0.45))
    renderer.draw_rect(tx - r, ty - r, r * 2, r * 2, col)
    return
  elseif kind == "cross" then
    local r = math.max(3, math.floor(sz * 0.5))
    renderer.draw_rect(tx - r, ty - 1, r * 2, 2, col)
    renderer.draw_rect(tx - 1, ty - r, 2, r * 2, col)
    return
  elseif kind ~= "arrow" then
    return
  end

  local horiz = math.abs(dx) >= math.abs(dy)
  local steps = math.max(4, math.floor(sz))
  if horiz then
    local sgn = (dx >= 0) and 1 or -1
    for i = 0, steps - 1 do
      local half_h = math.floor(i * 0.65)
      renderer.draw_rect(tx - sgn * (i + 1), ty - half_h, 1, half_h * 2 + 1, col)
    end
  else
    local sgn = (dy >= 0) and 1 or -1
    for i = 0, steps - 1 do
      local half_w = math.floor(i * 0.65)
      renderer.draw_rect(tx - half_w, ty - sgn * (i + 1), half_w * 2 + 1, 1, col)
    end
  end
end

local function draw_shape_box(shape, x, y, w, h, fill_col, border_col, border_t)
  x, y, w, h = math.floor(x), math.floor(y), math.max(8, math.floor(w)), math.max(8, math.floor(h))
  border_t = math.max(1, math.floor(border_t or 1))

  if shape == "diamond" then
    local cx = x + math.floor(w / 2)
    local mid_y = math.floor(h / 2)
    for dy = 0, h - 1 do
      local dist_center = math.abs(dy - mid_y)
      local span = math.max(1, math.floor((w * 0.5) * (1 - dist_center / math.max(1, mid_y))))
      renderer.draw_rect(cx - span, y + dy, span * 2, 1, border_col)
      local inner = span - border_t * 2
      if inner > 0 and dy >= border_t and dy < h - border_t then
        renderer.draw_rect(cx - inner, y + dy, inner * 2, 1, fill_col)
      end
    end
  elseif shape == "circle" or shape == "double_circle" then
    local r = math.floor(math.min(w, h) / 2)
    local cx = x + math.floor(w / 2)
    local cy = y + math.floor(h / 2)
    for dy = -r, r do
      local span = math.floor(math.sqrt(math.max(0, r * r - dy * dy)))
      renderer.draw_rect(cx - span, cy + dy, span * 2, 1, border_col)
      local ir = math.max(0, r - border_t)
      local ispan = math.floor(math.sqrt(math.max(0, ir * ir - dy * dy)))
      if ispan > 0 then
        renderer.draw_rect(cx - ispan, cy + dy, ispan * 2, 1, fill_col)
      end
    end
    if shape == "double_circle" and r > border_t * 5 then
      local r2 = r - border_t * 3
      for dy = -r2, r2 do
        local span2 = math.floor(math.sqrt(math.max(0, r2 * r2 - dy * dy)))
        local span3 = math.floor(math.sqrt(math.max(0, (r2 - border_t) * (r2 - border_t) - dy * dy)))
        renderer.draw_rect(cx - span2, cy + dy, math.max(1, span2 - span3), 1, border_col)
        renderer.draw_rect(cx + span3, cy + dy, math.max(1, span2 - span3), 1, border_col)
      end
    end
  elseif shape == "hexagon" then
    local cut = math.min(math.floor(w * 0.18), math.floor(h * 0.45))
    local mid_y = math.floor(h / 2)
    for dy = 0, h - 1 do
      local inset = math.floor(cut * (math.abs(dy - mid_y) / math.max(1, mid_y)))
      local rw = w - inset * 2
      renderer.draw_rect(x + inset, y + dy, rw, 1, border_col)
      if dy >= border_t and dy < h - border_t and rw > border_t * 2 then
        renderer.draw_rect(x + inset + border_t, y + dy, rw - border_t * 2, 1, fill_col)
      end
    end
  elseif shape == "stadium" or shape == "round" then
    local rad = (shape == "stadium") and math.floor(h / 2) or math.min(math.floor(h * 0.28), math.floor(10))
    for dy = 0, h - 1 do
      local inset = 0
      if dy < rad then
        local d = rad - dy
        inset = rad - math.floor(math.sqrt(math.max(0, rad * rad - d * d)))
      elseif dy >= h - rad then
        local d = dy - (h - 1 - rad)
        inset = rad - math.floor(math.sqrt(math.max(0, rad * rad - d * d)))
      end
      local rw = math.max(2, w - inset * 2)
      renderer.draw_rect(x + inset, y + dy, rw, 1, border_col)
      if dy >= border_t and dy < h - border_t and rw > border_t * 2 then
        renderer.draw_rect(x + inset + border_t, y + dy, rw - border_t * 2, 1, fill_col)
      end
    end
  elseif shape == "cylinder" then
    local cap = math.max(5, math.floor(h * 0.14))
    renderer.draw_rect(x, y + cap, w, h - cap * 2, fill_col)
    renderer.draw_rect(x, y, w, cap, border_col)
    renderer.draw_rect(x + border_t, y + border_t, math.max(0, w - border_t * 2), math.max(1, cap - border_t * 2), fill_col)
    renderer.draw_rect(x, y + h - cap, w, cap, border_col)
    renderer.draw_rect(x + border_t, y + h - cap + border_t, math.max(0, w - border_t * 2), math.max(1, cap - border_t * 2), fill_col)
    renderer.draw_rect(x, y + cap, border_t, h - cap * 2, border_col)
    renderer.draw_rect(x + w - border_t, y + cap, border_t, h - cap * 2, border_col)
  elseif shape == "parallelogram" or shape == "parallelogram_alt" then
    local skew = math.min(math.floor(h * 0.38), math.floor(w * 0.2))
    local alt = (shape == "parallelogram_alt")
    for dy = 0, h - 1 do
      local t_ratio = dy / math.max(1, h - 1)
      local off = alt and math.floor(skew * t_ratio) or math.floor(skew * (1 - t_ratio))
      local rw = math.max(4, w - skew)
      renderer.draw_rect(x + off, y + dy, rw, 1, border_col)
      if dy >= border_t and dy < h - border_t and rw > border_t * 2 then
        renderer.draw_rect(x + off + border_t, y + dy, rw - border_t * 2, 1, fill_col)
      end
    end
  elseif shape == "trapezoid" or shape == "trapezoid_alt" then
    local skew = math.min(math.floor(w * 0.16), math.floor(h * 0.4))
    local alt = (shape == "trapezoid_alt")
    for dy = 0, h - 1 do
      local t_ratio = dy / math.max(1, h - 1)
      local inset = alt and math.floor(skew * t_ratio) or math.floor(skew * (1 - t_ratio))
      local rw = math.max(4, w - inset * 2)
      renderer.draw_rect(x + inset, y + dy, rw, 1, border_col)
      if dy >= border_t and dy < h - border_t and rw > border_t * 2 then
        renderer.draw_rect(x + inset + border_t, y + dy, rw - border_t * 2, 1, fill_col)
      end
    end
  elseif shape == "asymmetric" then
    local notch = math.min(math.floor(w * 0.14), math.floor(h * 0.45))
    local mid_y = math.floor(h / 2)
    for dy = 0, h - 1 do
      local inset = math.floor(notch * (1 - math.abs(dy - mid_y) / math.max(1, mid_y)))
      local rw = math.max(4, w - inset)
      renderer.draw_rect(x + inset, y + dy, rw, 1, border_col)
      if dy >= border_t and dy < h - border_t and rw > border_t * 2 then
        renderer.draw_rect(x + inset + border_t, y + dy, rw - border_t * 2, 1, fill_col)
      end
    end
  elseif shape == "subroutine" then
    renderer.draw_rect(x, y, w, h, fill_col)
    draw_rect_outline(x, y, w, h, border_t, border_col)
    local bar_off = math.max(5, math.floor(w * 0.08))
    renderer.draw_rect(x + bar_off, y, border_t, h, border_col)
    renderer.draw_rect(x + w - bar_off - border_t, y, border_t, h, border_col)
  else
    renderer.draw_rect(x, y, w, h, fill_col)
    draw_rect_outline(x, y, w, h, border_t, border_col)
  end
end

local function scale_alpha(col, mul)
  if type(col) ~= "table" then return col end
  return { col[1] or 200, col[2] or 200, col[3] or 200, math.floor((col[4] or 255) * mul) }
end

local function pick_contrast_text(bg_col, fallback)
  if type(bg_col) ~= "table" then return fallback end
  local lum = (bg_col[1] or 0) * 0.299 + (bg_col[2] or 0) * 0.587 + (bg_col[3] or 0) * 0.114
  return (lum > 145) and { 24, 28, 36, 255 } or { 242, 245, 250, 255 }
end

-- Compute adjacent nodes + connected edge sets for interactive focus/trace
local function get_connected_sets(layout, active_id)
  if not active_id then return nil, nil end
  local rel_nodes = { [active_id] = true }
  local rel_edges = {}
  for _, e in ipairs(layout.edges) do
    if e.from == active_id or e.to == active_id then
      rel_edges[e.idx] = true
      rel_nodes[e.from] = true
      rel_nodes[e.to] = true
    end
  end
  return rel_nodes, rel_edges
end

function M.hit_test(layout, state, canvas_x, canvas_y, mx, my)
  if not layout then return nil end
  local zoom = (state and state.zoom) or 1
  local pan_x = (state and state.pan_x) or 0
  local pan_y = (state and state.pan_y) or 0
  local wx = (mx - canvas_x - pan_x) / zoom
  local wy = (my - canvas_y - pan_y) / zoom
  for i = #layout.node_order, 1, -1 do
    local id = layout.node_order[i]
    local b = layout.boxes[id]
    if b and wx >= b.x and wx <= b.x + b.w and wy >= b.y and wy <= b.y + b.h then
      return id, b
    end
  end
  return nil
end

function M.draw(layout, state, canvas_rect, style, fonts, sc)
  if not layout or not canvas_rect then return end
  sc = sc or 1
  local zoom = (state and state.zoom) or 1
  local pan_x = (state and state.pan_x) or 0
  local pan_y = (state and state.pan_y) or 0
  local ox = canvas_rect.x + pan_x
  local oy = canvas_rect.y + pan_y

  local accent = style.accent or { 95, 165, 255, 255 }
  local syn = style.syntax or {}
  local good_col = style.good or syn.string or { 80, 200, 120, 255 }
  local warn_col = style.warn or syn.number or { 235, 175, 65, 255 }
  local base_fill = style.background or { 28, 30, 36, 255 }
  local base_border = style.divider or style.dim or { 110, 118, 132, 255 }
  local edge_base = style.dim or { 150, 158, 172, 255 }

  local focus_id = (state and (state.hovered_node or state.selected_node)) or nil
  local rel_nodes, rel_edges = get_connected_sets(layout, focus_id)

  local node_font = (fonts and fonts.normal) or style.font
  local small_font = (fonts and fonts.small) or node_font
  local lh = math.floor(node_font:get_height() + 3 * sc)

  -- 1. Subgraph containers
  for _, sg in ipairs(layout.subgraphs or {}) do
    local sx = ox + sg.x * zoom
    local sy = oy + sg.y * zoom
    local sw = sg.w * zoom
    local sh = sg.h * zoom
    local sg_bg = style.background3 or style.line_highlight or base_fill
    renderer.draw_rect(sx, sy, sw, sh, scale_alpha(sg_bg, focus_id and 0.45 or 0.72))
    draw_rect_outline(sx, sy, sw, sh, math.max(1, math.floor(sc)), scale_alpha(accent, 0.45))
    renderer.draw_text(small_font, sg.title or "", sx + math.floor(8 * sc), sy + math.floor(4 * sc), accent)
  end

  -- 2. Edges & Arrowheads (draw dimmed edges first, highlighted edges on top)
  local function draw_single_edge(e, is_hi)
    local alpha = 1.0
    if focus_id then alpha = is_hi and 1.0 or 0.22 end
    local col = edge_base
    if is_hi then
      if e.from == focus_id then col = accent
      elseif e.to == focus_id then col = good_col
      else col = warn_col end
    elseif e.is_back then
      col = syn.keyword or edge_base
    end
    col = scale_alpha(col, alpha)

    local thick_mul = (e.style == "thick") and 2.2 or 1.4
    if is_hi then thick_mul = thick_mul + 0.7 end
    local t = math.max(1, math.floor(thick_mul * sc))
    local dashed = (e.style == "dotted")

    local pts = e.pts
    if #pts >= 2 then
      for k = 1, #pts - 1 do
        local p1 = { ox + pts[k][1] * zoom, oy + pts[k][2] * zoom }
        local p2 = { ox + pts[k + 1][1] * zoom, oy + pts[k + 1][2] * zoom }
        draw_segment(p1, p2, t, col, dashed)
      end
      local asz = math.floor((is_hi and 7 or 6) * sc)
      if e.arrow_end ~= "none" then
        local p_prev = { ox + pts[#pts - 1][1] * zoom, oy + pts[#pts - 1][2] * zoom }
        local p_end  = { ox + pts[#pts][1] * zoom,     oy + pts[#pts][2] * zoom }
        draw_arrowhead(p_prev, p_end, e.arrow_end, asz, col)
      end
      if e.arrow_start ~= "none" then
        local p_nxt   = { ox + pts[2][1] * zoom, oy + pts[2][2] * zoom }
        local p_start = { ox + pts[1][1] * zoom, oy + pts[1][2] * zoom }
        draw_arrowhead(p_nxt, p_start, e.arrow_start, asz, col)
      end
    end

    if e.label and e.label ~= "" then
      local lw = small_font:get_width(e.label) + math.floor(10 * sc)
      local lh_l = small_font:get_height() + math.floor(4 * sc)
      local px = math.floor(ox + e.lx * zoom - lw / 2)
      local py = math.floor(oy + e.ly * zoom - lh_l / 2)
      local pbg = style.background2 or base_fill
      renderer.draw_rect(px, py, lw, lh_l, scale_alpha(pbg, math.max(0.85, alpha)))
      draw_rect_outline(px, py, lw, lh_l, 1, scale_alpha(is_hi and col or base_border, alpha))
      renderer.draw_text(small_font, e.label, px + math.floor(5 * sc), py + math.floor(2 * sc), scale_alpha(is_hi and style.text or (style.dim or style.text), alpha))
    end
  end

  for _, e in ipairs(layout.edges) do
    local is_hi = rel_edges and rel_edges[e.idx] == true
    if not is_hi then draw_single_edge(e, false) end
  end
  if rel_edges then
    for _, e in ipairs(layout.edges) do
      if rel_edges[e.idx] then draw_single_edge(e, true) end
    end
  end

  -- 3. Nodes
  for _, id in ipairs(layout.node_order) do
    local b = layout.boxes[id]
    local nd = b.node
    local nx = ox + b.x * zoom
    local ny = oy + b.y * zoom
    local nw = b.w * zoom
    local nh = b.h * zoom

    local is_selected = (state and state.selected_node == id)
    local is_hovered = (state and state.hovered_node == id)
    local is_rel = (not focus_id) or (rel_nodes and rel_nodes[id] == true)
    local alpha = is_rel and 1.0 or 0.30

    local cs = nd.custom_style or {}
    local fill = cs.fill or base_fill
    if nd.shape == "diamond" and not cs.fill then
      fill = style.background3 or base_fill
    elseif (nd.shape == "stadium" or nd.shape == "circle" or nd.shape == "double_circle") and not cs.fill then
      fill = style.background2 or base_fill
    end

    local border = cs.stroke or base_border
    local border_t = math.floor((cs.stroke_width or 1.5) * sc)
    if is_selected or is_hovered then
      border = accent
      border_t = math.max(2, math.floor(2.2 * sc))
    elseif rel_nodes and rel_nodes[id] and id ~= focus_id then
      border = good_col
      border_t = math.max(2, math.floor(1.8 * sc))
    end

    draw_shape_box(nd.shape, nx, ny, nw, nh, scale_alpha(fill, alpha), scale_alpha(border, alpha), border_t)

    local tcol = cs.color or (cs.fill and pick_contrast_text(cs.fill, style.text)) or style.text
    tcol = scale_alpha(tcol, alpha)

    local draw_font = (zoom < 0.82) and small_font or node_font
    local draw_lh = math.floor(draw_font:get_height() + 2 * sc)
    local block_h = #b.wrapped * draw_lh
    local ty = math.floor(ny + (nh - block_h) / 2)
    for _, line in ipairs(b.wrapped) do
      local lw = draw_font:get_width(line)
      local tx = math.floor(nx + (nw - lw) / 2)
      renderer.draw_text(draw_font, line, tx, ty, tcol)
      ty = ty + draw_lh
    end
  end
end

return M
