-- mod-version:3
--[[
  SQL Studio for Lite XL
  Multi-engine local & remote SQL workbench (SQLite, PostgreSQL, MySQL/MariaDB,
  DuckDB, MSSQL, and IndexedDB profile/store inspector) with capabilities beyond CRUD:
    - Interactive Table & Key-Relationship Visualizer (ER Canvas) inside Lite XL:
        * Declared Foreign Keys (incl. composite keys) + heuristic inferred *_id links
        * 1:1 / 1:N / N:M junction detection & badges
        * Hierarchical auto-layout, draggable cards (saved per connection), pan/zoom/fit
        * Hover/click highlight focus, N-hop filter, JOIN SQL generator, Mermaid export
    - Multi-statement SQL scratchpad (Ctrl+Enter) with sqlparse formatter & Safe-Mode Guard
    - Explicit Transaction Manager (Auto-Commit / BEGIN / COMMIT / ROLLBACK)
    - Paginated, sortable, inline-editable Tabular Results Grid + JSON/CSV/SQL export/import
    - EXPLAIN / Query Plan analyzer with full-scan warnings
    - Schema Diff & Migration SQL generator
    - Query History persistence & Schema-aware autocomplete integration
    - IndexedDB inspector (Firefox SQLite offline read + Chromium profile discovery)
]]

local core     = require "core"
local common   = require "core.common"
local config   = require "core.config"
local command  = require "core.command"
local keymap   = require "core.keymap"
local style    = require "core.style"
local system   = require "system"
local process  = require "process"
local View     = require "core.view"
local Doc      = require "core.doc"
local DocView  = require "core.docview"

if config.plugins.sql_studio == false then return end

local ok_json, json = pcall(require, "plugins.lsp.json")
if not ok_json then
  core.error("[SQL Studio] Missing JSON module (plugins.lsp.json)")
  return
end

-- ============================================================================
-- Configuration & Settings Panel
-- ============================================================================

config.plugins.sql_studio = common.merge({
  python_path         = (PLATFORM == "Windows") and "python" or "python3",
  page_size           = 100,
  query_timeout       = 30,
  safe_mode           = true,
  auto_commit         = true,
  schema_autocomplete = true,
  show_row_counts     = true,
  show_inferred_fks   = true,
  auto_practice_server = true,
  practice_engine     = "sqlite",
  max_history         = 100,
  view_width          = 290,
  config_spec = {
    name = "SQL Studio",
    {
      label       = "Python Executable",
      description = "Python binary used for the async SQL Studio bridge.",
      path        = "python_path",
      type        = "string",
      default     = (PLATFORM == "Windows") and "python" or "python3",
    },
    {
      label       = "Default Page Size",
      description = "Maximum rows fetched per table preview or query result.",
      path        = "page_size",
      type        = "number",
      default     = 100,
      min         = 10,
      max         = 2000,
    },
    {
      label       = "Safe-Mode Guard",
      description = "Require confirmation before DROP, TRUNCATE, or DELETE/UPDATE without WHERE.",
      path        = "safe_mode",
      type        = "toggle",
      default     = true,
    },
    {
      label       = "Auto-Commit by Default",
      description = "Automatically commit statements outside explicit BEGIN transactions.",
      path        = "auto_commit",
      type        = "toggle",
      default     = true,
    },
    {
      label       = "Schema-Aware Autocomplete",
      description = "Feed active connection tables and columns into Lite XL autocomplete for .sql files.",
      path        = "schema_autocomplete",
      type        = "toggle",
      default     = true,
    },
    {
      label       = "Show Row Count Badges",
      description = "Display table row counts in the sidebar explorer and ER cards.",
      path        = "show_row_counts",
      type        = "toggle",
      default     = true,
    },
    {
      label       = "Show Inferred FK Links",
      description = "Draw dashed heuristic *_id relationships in the ER Visualizer when foreign keys are omitted.",
      path        = "show_inferred_fks",
      type        = "toggle",
      default     = true,
    },
    {
      label       = "Default Practice SQL Server",
      description = "Provide a flexible Practice Sandbox (SQLite, DuckDB, PostgreSQL, MySQL, MSSQL) with sample tables, views, indexes, and N:M keys.",
      path        = "auto_practice_server",
      type        = "toggle",
      default     = true,
    },
    {
      label       = "Practice Sandbox Engine",
      description = "Active SQL dialect/engine for the Practice Sandbox (server engines use Podman/Docker on isolated localhost ports).",
      path        = "practice_engine",
      type        = "selection",
      default     = "sqlite",
      values      = {
        { "SQLite (Instant, Built-in)",    "sqlite" },
        { "DuckDB (Embedded Analytics)",   "duckdb" },
        { "PostgreSQL (Podman/Docker)",    "postgres" },
        { "MySQL / MariaDB (Podman/Docker)", "mysql" },
        { "SQL Server MSSQL (Podman/Docker)", "mssql" },
      },
    },
  },
}, config.plugins.sql_studio)

-- ============================================================================
-- Theme-Adaptive Color Helpers
-- ============================================================================

local function col_alpha(c, a)
  if type(c) ~= "table" then return { 128, 128, 128, a } end
  return { c[1] or 128, c[2] or 128, c[3] or 128, a }
end

-- Guard Lite-XL 2.1.x NagView bug: self.underline_progress stays nil when no option has default_yes=true,
-- causing view.lua:74 "attempt to perform arithmetic on a nil value (local 'val')" inside NagView:update().
local function show_nag(title, message, options, on_selected)
  if core.nag_view then
    if core.nag_view.underline_progress == nil then
      core.nag_view.underline_progress = 0
    end
  end
  return core.nag_view:show(title, message, options, on_selected)
end

-- Seed initial guard on startup too (covers other plugins calling core.nag_view:show without default_yes)
if core.nag_view and core.nag_view.underline_progress == nil then
  core.nag_view.underline_progress = 0
end

local function palette()
  local bg   = style.background or { 24, 26, 30, 255 }
  local bg2  = style.background2 or { 32, 35, 42, 255 }
  local bg3  = style.background3 or { 42, 46, 56, 255 }
  local txt  = style.text or { 220, 224, 232, 255 }
  local dim  = style.dim or { 130, 138, 152, 255 }
  local acc  = style.accent or { 86, 178, 255, 255 }
  local good = style.good or { 80, 200, 120, 255 }
  local warn = style.warn or { 240, 185, 65, 255 }
  local err  = style.error or { 240, 90, 90, 255 }
  local div  = style.divider or col_alpha(txt, 38)
  return {
    bg = bg, bg2 = bg2, bg3 = bg3, txt = txt, dim = dim,
    acc = acc, good = good, warn = warn, err = err, div = div,
    pk = warn,
    fk = acc,
    uq = { 175, 130, 245, 255 },
    junc = { 235, 150, 75, 255 },
    inferred = col_alpha(warn, 195),
    edge_decl = col_alpha(acc, 215),
    edge_dim = col_alpha(dim, 55),
    card_bg = bg2,
    card_hdr = bg3,
    sel_bg = col_alpha(acc, 48),
    hover_bg = col_alpha(txt, 18),
  }
end

-- ============================================================================
-- Persistence Paths & Store
-- ============================================================================

local CONN_FILE       = USERDIR .. PATHSEP .. "sql_connections.json"
local HIST_FILE       = USERDIR .. PATHSEP .. "sql_history.json"
local LAYOUT_FILE     = USERDIR .. PATHSEP .. "sql_er_layouts.json"
local PRACTICE_ID     = "sql_practice_default"
local PRACTICE_DB     = USERDIR .. PATHSEP .. "sql_practice_sandbox.sqlite"
local BRIDGE_PATH     = USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "sql_studio_bridge.py"

local function load_json_file(path, fallback)
  local fp = io.open(path, "r")
  if not fp then return fallback end
  local raw = fp:read("*a")
  fp:close()
  if not raw or #raw < 2 then return fallback end
  local ok, dec = pcall(json.decode, raw)
  if ok and type(dec) == "table" then return dec end
  return fallback
end

local function save_json_file(path, tbl)
  local ok, enc = pcall(json.encode, tbl)
  if not ok or not enc then return false end
  local tmp = path .. ".tmp"
  local fp = io.open(tmp, "w")
  if not fp then return false end
  fp:write(enc)
  fp:close()
  os.remove(path)
  if not os.rename(tmp, path) then
    pcall(os.remove, tmp)
    local dfp = io.open(path, "w")
    if not dfp then return false end
    dfp:write(enc)
    dfp:close()
  end
  return true
end

local store = {
  connections     = load_json_file(CONN_FILE, {}),
  history         = load_json_file(HIST_FILE, {}),
  er_layouts      = load_json_file(LAYOUT_FILE, {}),
  active_conn_id  = nil,
  connected       = {},  -- conn_id -> { engine, version, latency_ms, in_tx, auto_commit }
  schemas         = {},  -- conn_id -> schema table (with tables/views/indexes/triggers/relationships)
  expanded        = {},  -- key -> bool
  search_query    = "",
  selected_table  = nil,
  last_sql        = "",
  drivers         = nil,
  busy            = false,
  status_msg      = "",
  idb_stores      = {},
}

local function save_connections() save_json_file(CONN_FILE, store.connections) end
local function save_history() save_json_file(HIST_FILE, store.history) end
local function save_layouts() save_json_file(LAYOUT_FILE, store.er_layouts) end

local function find_conn(cid)
  for _, c in ipairs(store.connections) do
    if c.id == cid then return c end
  end
  return nil
end

local PRACTICE_ENGINES = {
  sqlite = {
    label = "SQLite", kind = "embedded", file = "sql_practice_sandbox.sqlite",
  },
  duckdb = {
    label = "DuckDB", kind = "embedded", file = "sql_practice_sandbox.duckdb",
  },
  postgres = {
    label = "PostgreSQL", kind = "container",
    host = "127.0.0.1", port = 5433, database = "practice", user = "sandbox", password = "sandbox_password",
    uri = "postgresql://sandbox:sandbox_password@127.0.0.1:5433/practice",
  },
  mysql = {
    label = "MySQL", kind = "container",
    host = "127.0.0.1", port = 3307, database = "practice", user = "sandbox", password = "sandbox_password",
    uri = "mysql://sandbox:sandbox_password@127.0.0.1:3307/practice",
  },
  mssql = {
    label = "MSSQL", kind = "container",
    host = "127.0.0.1", port = 14330, database = "practice", user = "sa", password = "Sandbox@2026!",
    uri = "mssql://sa:Sandbox%402026!@127.0.0.1:14330/practice",
  },
}

local function build_practice_entry(engine)
  local eng = (engine or config.plugins.sql_studio.practice_engine or "sqlite"):lower()
  local meta = PRACTICE_ENGINES[eng] or PRACTICE_ENGINES.sqlite
  if not PRACTICE_ENGINES[eng] then eng = "sqlite" end
  if meta.kind == "embedded" then
    local path = USERDIR .. PATHSEP .. meta.file
    return {
      id = PRACTICE_ID,
      name = "Sandbox (" .. meta.label .. ")",
      engine = eng,
      uri = path,
      database = path,
      is_practice = true,
    }
  end
  return {
    id = PRACTICE_ID,
    name = "Sandbox (" .. meta.label .. ")",
    engine = eng,
    host = meta.host,
    port = meta.port,
    user = meta.user,
    password = meta.password,
    database = meta.database,
    uri = meta.uri,
    is_practice = true,
  }
end

local function ensure_practice_connection()
  if config.plugins.sql_studio.auto_practice_server == false then return nil end
  local target_eng = (config.plugins.sql_studio.practice_engine or "sqlite"):lower()
  for i, c in ipairs(store.connections) do
    if c.id == PRACTICE_ID or c.is_practice then
      if (c.engine or "sqlite"):lower() ~= target_eng then
        store.connections[i] = build_practice_entry(target_eng)
        save_connections()
      end
      return store.connections[i]
    end
  end
  local entry = build_practice_entry(target_eng)
  table.insert(store.connections, 1, entry)
  save_connections()
  return entry
end

-- Seed default Practice Sandbox profile immediately (zero-cost; DB file is created lazily on first connect)
-- Preserve the user's previously selected sandbox engine from sql_connections.json across restarts
for _, c in ipairs(store.connections) do
  if (c.id == PRACTICE_ID or c.is_practice) and c.engine and PRACTICE_ENGINES[c.engine:lower()] then
    config.plugins.sql_studio.practice_engine = c.engine:lower()
    break
  end
end
ensure_practice_connection()
if not store.active_conn_id and find_conn(PRACTICE_ID) then
  store.active_conn_id = PRACTICE_ID
end

local function get_practice_exercises(engine)
  local eng = (engine or config.plugins.sql_studio.practice_engine or "sqlite"):lower()
  local agg_tags = (eng == "sqlite" or eng == "mysql")
    and "GROUP_CONCAT(t.name, ', ')"
    or "STRING_AGG(t.name, ', ')"
  if eng == "mysql" then agg_tags = "GROUP_CONCAT(t.name SEPARATOR ', ')" end
  local top_view = (eng == "mssql")
    and "SELECT TOP 10 * FROM v_order_summary ORDER BY computed_total DESC;"
    or "SELECT * FROM v_order_summary ORDER BY computed_total DESC LIMIT 10;"
  local explain_stmt = (eng == "sqlite")
    and "EXPLAIN QUERY PLAN\nSELECT * FROM orders WHERE customer_id = 1 AND status = 'shipped';"
    or ((eng == "mssql")
      and "-- Click 'Plan' button on the query below:\nSELECT * FROM orders WHERE customer_id = 1 AND status = 'shipped';"
      or "EXPLAIN\nSELECT * FROM orders WHERE customer_id = 1 AND status = 'shipped';")
  local hdr_label = (PRACTICE_ENGINES[eng] and PRACTICE_ENGINES[eng].label) or eng:upper()
  return string.format([[
-- ============================================================================
-- SQL Studio Practice Sandbox (%s) — Click '▶ Run' (or highlight a query!)
-- Tip: Click the engine badge in the Sandbox sidebar to switch between
--      SQLite, DuckDB, PostgreSQL, MySQL, and SQL Server (MSSQL).
-- Tables: departments, employees, customers, categories, products,
--         orders, order_items, tags, product_tags (N:M), reviews
-- View:   v_order_summary
-- ============================================================================

-- 1. Basic filtering & sorting
SELECT name, city, country, tier
FROM customers
WHERE country = 'India'
ORDER BY tier DESC, name ASC;

-- 2. JOIN + Aggregation (Revenue by customer tier)
SELECT
    c.tier,
    COUNT(DISTINCT o.id) AS orders_count,
    ROUND(SUM(o.total_amount), 2) AS total_revenue
FROM orders o
JOIN customers c ON c.id = o.customer_id
WHERE o.status IN ('paid', 'shipped')
GROUP BY c.tier
ORDER BY total_revenue DESC;

-- 3. Self-JOIN (Employee -> Manager hierarchy)
SELECT
    e.full_name AS employee,
    e.role,
    COALESCE(m.full_name, 'CEO / Top Level') AS manager
FROM employees e
LEFT JOIN employees m ON m.id = e.manager_id
ORDER BY manager, employee;

-- 4. Many-to-Many (N:M) through junction table `product_tags`
SELECT
    p.name AS product,
    %s AS tags
FROM products p
JOIN product_tags pt ON pt.product_id = p.id
JOIN tags t ON t.id = pt.tag_id
GROUP BY p.id, p.name
ORDER BY p.name;

-- 5. CTE + Window Function (Top-paid employee per department)
WITH ranked AS (
    SELECT
        d.name AS department,
        e.full_name,
        e.salary,
        RANK() OVER (PARTITION BY d.id ORDER BY e.salary DESC) AS rnk
    FROM employees e
    JOIN departments d ON d.id = e.department_id
)
SELECT department, full_name, salary
FROM ranked
WHERE rnk = 1
ORDER BY salary DESC;

-- 6. Practice View
%s

-- 7. Safe Transaction Practice (insert, verify, then ROLLBACK)
-- BEGIN;
-- INSERT INTO categories (slug, name) VALUES ('ai-tools', 'AI Tools');
-- SELECT * FROM categories;
-- ROLLBACK;

-- 8. Query Plan / Index Check
%s
]], hdr_label, agg_tags, top_view, explain_stmt)
end

local function add_history(conn_id, sql, ok_flag, elapsed_ms, rows, err_msg)
  local max_h = tonumber(config.plugins.sql_studio.max_history) or 100
  table.insert(store.history, 1, {
    ts = os.date("%Y-%m-%d %H:%M:%S"),
    conn_id = conn_id or "",
    sql = tostring(sql or ""):sub(1, 2000),
    ok = ok_flag == true,
    elapsed_ms = elapsed_ms or 0,
    rows = rows or 0,
    error = err_msg and tostring(err_msg):sub(1, 240) or nil,
  })
  while #store.history > max_h do
    table.remove(store.history)
  end
  save_history()
end

local function notify_sql(title, body, kind, elapsed_s)
  local ok_n, notif = pcall(require, "plugins.notifications")
  if ok_n and type(notif) == "table" and notif.notify_task then
    notif.notify_task({
      category = "background",
      title = title,
      message = body,
      kind = kind or "info",
      elapsed = elapsed_s or 0,
    })
  end
end

-- ============================================================================
-- Async Persistent Python JSONL Bridge Client
-- ============================================================================

local bridge = {
  proc = nil,
  buf = "",
  seq = 0,
  pending = {},   -- req_id -> callback
  reader_started = false,
}

local function stop_bridge()
  if bridge.proc then
    pcall(function() bridge.proc:terminate() end)
    bridge.proc = nil
  end
  bridge.buf = ""
  for id, cb in pairs(bridge.pending) do
    bridge.pending[id] = nil
    pcall(cb, { ok = false, error = "SQL bridge stopped." })
  end
end

local function start_reader_thread()
  if bridge.reader_started then return end
  bridge.reader_started = true
  core.add_thread(function()
    while true do
      if bridge.proc then
        local chunk = bridge.proc:read_stdout(65536)
        if chunk and #chunk > 0 then
          bridge.buf = bridge.buf .. chunk
          while true do
            local nl = bridge.buf:find("\n", 1, true)
            if not nl then break end
            local line = bridge.buf:sub(1, nl - 1):gsub("\r$", "")
            bridge.buf = bridge.buf:sub(nl + 1)
            if #line > 0 then
              local ok_d, resp = pcall(json.decode, line)
              if ok_d and type(resp) == "table" and resp.id and bridge.pending[resp.id] then
                local cb = bridge.pending[resp.id]
                bridge.pending[resp.id] = nil
                local ok_cb, cb_err = pcall(cb, resp)
                if not ok_cb then
                  core.error("[SQL Studio] Callback error: %s", tostring(cb_err))
                end
                core.redraw = true
              end
            end
          end
        elseif not bridge.proc:running() then
          local err_tail = ""
          pcall(function() err_tail = bridge.proc:read_stderr(4096) or "" end)
          stop_bridge()
          if #err_tail > 0 then
            core.log_quiet("[SQL Studio] Bridge exited: %s", err_tail:sub(1, 300))
          end
        end
        coroutine.yield(0.02)
      else
        coroutine.yield(0.25)
      end
    end
  end)
end

local function ensure_bridge()
  if bridge.proc and bridge.proc:running() then return true end
  local py = config.plugins.sql_studio.python_path or ((PLATFORM == "Windows") and "python" or "python3")
  if PLATFORM == "Windows" then
    for _, cand in ipairs({ py, "C:\\Python314\\python.exe", "C:\\Python313\\python.exe", "python.exe" }) do
      local ok, p = pcall(process.start, { cand, "-u", BRIDGE_PATH })
      if ok and p then
        bridge.proc = p
        bridge.buf = ""
        start_reader_thread()
        return true
      end
    end
  else
    local ok, p = pcall(process.start, { py, "-u", BRIDGE_PATH })
    if ok and p then
      bridge.proc = p
      bridge.buf = ""
      start_reader_thread()
      return true
    end
  end
  return false, "Could not launch SQL Studio Python bridge."
end

local function send_req(payload, callback)
  local ok_b, b_err = ensure_bridge()
  if not ok_b then
    if callback then callback({ ok = false, error = b_err }) end
    return
  end
  bridge.seq = bridge.seq + 1
  local id = bridge.seq
  payload.id = id
  bridge.pending[id] = callback or function() end
  local ok_e, enc = pcall(json.encode, payload)
  if not ok_e or not enc then
    bridge.pending[id] = nil
    if callback then callback({ ok = false, error = "JSON encode failed" }) end
    return
  end
  local ok_w = pcall(function() bridge.proc:write(enc .. "\n") end)
  if not ok_w then
    bridge.pending[id] = nil
    stop_bridge()
    if callback then callback({ ok = false, error = "Failed to write to SQL bridge" }) end
  end
end

-- ============================================================================
-- Schema-Aware Autocomplete Hook
-- ============================================================================

local function update_sql_autocomplete(schema)
  if config.plugins.sql_studio.schema_autocomplete == false then return end
  local ok_ac, ac = pcall(require, "plugins.autocomplete")
  if not ok_ac or not ac or not ac.add then return end
  local items = {}
  local keywords = {
    "SELECT", "FROM", "WHERE", "JOIN", "LEFT JOIN", "INNER JOIN", "RIGHT JOIN",
    "ON", "GROUP BY", "ORDER BY", "HAVING", "LIMIT", "OFFSET", "INSERT INTO",
    "VALUES", "UPDATE", "SET", "DELETE FROM", "CREATE TABLE", "ALTER TABLE",
    "DROP TABLE", "DISTINCT", "COUNT(*)", "SUM(", "AVG(", "MAX(", "MIN(",
    "AND", "OR", "NOT NULL", "PRIMARY KEY", "FOREIGN KEY", "REFERENCES",
    "EXPLAIN", "BEGIN", "COMMIT", "ROLLBACK", "AS", "UNION ALL", "CASE WHEN",
  }
  for _, kw in ipairs(keywords) do
    items[kw] = { info = "SQL" }
  end
  if schema and schema.tables then
    for _, tbl in ipairs(schema.tables) do
      items[tbl.name] = {
        info = "Table",
        desc = string.format("%s (%d cols%s)", tbl.name, #(tbl.columns or {}),
          tbl.row_count and (", " .. tostring(tbl.row_count) .. " rows") or ""),
      }
      for _, col in ipairs(tbl.columns or {}) do
        local flags = {}
        if col.pk then flags[#flags + 1] = "PK" end
        if col.fk then flags[#flags + 1] = "FK" end
        if col.unique then flags[#flags + 1] = "UQ" end
        items[col.name] = {
          info = col.pk and "PK" or (col.fk and "FK" or "Column"),
          desc = string.format("%s.%s : %s%s", tbl.name, col.name, tostring(col.type or ""),
            #flags > 0 and (" [" .. table.concat(flags, ",") .. "]") or ""),
        }
      end
    end
  end
  ac.add({ name = "sql-studio-schema", files = { "%.sql$" }, items = items })
end

-- ============================================================================
-- Helper: Center Pane View Management
-- ============================================================================

local function open_or_focus_view(view_instance)
  local node = core.root_view:get_active_node_default()
  if not node then return end
  for _, v in ipairs(node.views) do
    if v == view_instance then
      node:set_active_view(v)
      core.set_active_view(v)
      core.redraw = true
      return
    end
  end
  node:add_view(view_instance)
  core.set_active_view(view_instance)
  core.redraw = true
end

local function draw_btn(x, y, label, bg_col, txt_col, hover)
  local f = style.font
  local pad_x = math.floor(8 * SCALE)
  local h = f:get_height() + math.floor(8 * SCALE)
  local w = f:get_width(label) + pad_x * 2
  renderer.draw_rect(x, y, w, h, hover and col_alpha(style.accent or { 86, 178, 255 }, 220) or bg_col)
  common.draw_text(f, hover and (style.background or { 20, 20, 20 }) or txt_col, label, "center", x, y, w, h)
  return { x = x, y = y, w = w, h = h }
end

local function pt_in(r, x, y)
  return r and x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
end

local function copy_to_clipboard(text, label)
  system.set_clipboard(tostring(text or ""))
  core.log("[SQL Studio] Copied %s to clipboard.", label or "text")
end

-- Forward declarations
local sidebar_view, er_view, results_view, explain_view, history_view, idb_view, diff_view

-- ============================================================================
-- Interactive Table & Key-Relationship Visualizer (ER Canvas)
-- ============================================================================

local SQLERView = View:extend()

function SQLERView:new()
  SQLERView.super.new(self)
  self.name = "SQL ER Diagram"
  self.scrollable = false
  self.graph = nil
  self.conn_id = nil
  self.nodes = {}          -- table_name -> { table, x, y, w, h, col_h }
  self.node_order = {}
  self.edges = {}
  self.pan_x = 40
  self.pan_y = 60
  self.zoom = 1.0
  self.dragging_node = nil
  self.drag_off_x = 0
  self.drag_off_y = 0
  self.panning = false
  self.pan_start_x = 0
  self.pan_start_y = 0
  self.pan_orig_x = 0
  self.pan_orig_y = 0
  self.hover_node = nil
  self.selected_node = nil
  self.hover_edge = nil
  self.focus_mode = false   -- show only selected + direct neighbors
  self.search = ""
  self.btns = {}
  self.last_click_t = 0
  self.last_click_tbl = nil
end

function SQLERView:get_name()
  local c = self.conn_id and find_conn(self.conn_id)
  return c and ("ER: " .. (c.name or c.id)) or "SQL ER Diagram"
end

function SQLERView:set_graph(conn_id, graph)
  self.conn_id = conn_id
  self.graph = graph
  self.nodes = {}
  self.node_order = {}
  self.edges = (graph and graph.relationships) or {}
  if not graph or not graph.tables then return end

  local font = style.code_font or style.font
  local lh = math.floor(font:get_height() + 4 * SCALE)
  local hdr_h = math.floor(font:get_height() + 12 * SCALE)

  local saved = (conn_id and store.er_layouts[conn_id]) or {}
  local need_auto = false

  for _, tbl in ipairs(graph.tables) do
    local max_w = font:get_width(tbl.name) + 70
    local cols = tbl.columns or {}
    local vis_cols = math.min(#cols, 24)
    for i = 1, vis_cols do
      local c = cols[i]
      local line_w = font:get_width("PKFK " .. c.name .. "  " .. tostring(c.type or "")) + 36
      if line_w > max_w then max_w = line_w end
    end
    local w = math.max(190, math.min(310, max_w))
    local extra_row = (#cols > vis_cols) and 1 or 0
    local h = hdr_h + (vis_cols + extra_row) * lh + 10
    local pos = saved[tbl.name]
    if not pos then need_auto = true end
    self.nodes[tbl.name] = {
      tbl = tbl,
      x = pos and pos.x or 0,
      y = pos and pos.y or 0,
      w = w,
      h = h,
      hdr_h = hdr_h,
      lh = lh,
      vis_cols = vis_cols,
      col_y = {},
    }
    table.insert(self.node_order, tbl.name)
  end

  if need_auto then
    self:auto_layout(false)
  end
  self:fit_view()
  core.redraw = true
end

function SQLERView:auto_layout(save_after)
  if #self.node_order == 0 then return end
  -- Layered hierarchical layout: parents on left, children on right
  local in_deg = {}
  local children = {}
  for _, name in ipairs(self.node_order) do
    in_deg[name] = 0
    children[name] = {}
  end
  for _, e in ipairs(self.edges) do
    if self.nodes[e.from_table] and self.nodes[e.to_table] and e.from_table ~= e.to_table then
      -- to_table is the referenced parent; from_table depends on it
      in_deg[e.from_table] = (in_deg[e.from_table] or 0) + 1
      table.insert(children[e.to_table], e.from_table)
    end
  end

  local depth = {}
  local queue = {}
  for _, name in ipairs(self.node_order) do
    if (in_deg[name] or 0) == 0 then
      depth[name] = 0
      queue[#queue + 1] = name
    end
  end
  local qi = 1
  while qi <= #queue do
    local u = queue[qi]; qi = qi + 1
    for _, v in ipairs(children[u] or {}) do
      local nd = (depth[u] or 0) + 1
      if not depth[v] or (nd > depth[v] and nd < 8) then
        depth[v] = nd
        queue[#queue + 1] = v
      end
    end
  end
  for _, name in ipairs(self.node_order) do
    if not depth[name] then depth[name] = 0 end
  end

  -- Group by layer
  local layers = {}
  local max_layer = 0
  for _, name in ipairs(self.node_order) do
    local d = depth[name]
    if d > max_layer then max_layer = d end
    layers[d] = layers[d] or {}
    table.insert(layers[d], name)
  end

  local gap_x, gap_y = 85, 36
  local cur_x = 40
  for d = 0, max_layer do
    local lst = layers[d]
    if lst and #lst > 0 then
      table.sort(lst)
      local max_w = 0
      local cur_y = 40
      -- Wrap very tall layers into 2 columns
      local col_limit = 5
      for idx, name in ipairs(lst) do
        local n = self.nodes[name]
        n.x = cur_x
        n.y = cur_y
        if n.w > max_w then max_w = n.w end
        cur_y = cur_y + n.h + gap_y
        if idx % col_limit == 0 and idx < #lst then
          cur_x = cur_x + max_w + gap_x
          max_w = 0
          cur_y = 40
        end
      end
      cur_x = cur_x + max_w + gap_x
    end
  end

  if save_after and self.conn_id then
    self:persist_layout()
  end
  core.redraw = true
end

function SQLERView:persist_layout()
  if not self.conn_id then return end
  local map = {}
  for name, n in pairs(self.nodes) do
    map[name] = { x = math.floor(n.x), y = math.floor(n.y) }
  end
  store.er_layouts[self.conn_id] = map
  save_layouts()
end

function SQLERView:fit_view()
  if #self.node_order == 0 or not self.size or self.size.x < 100 then return end
  local min_x, min_y, max_x, max_y = 1e9, 1e9, -1e9, -1e9
  for _, name in ipairs(self.node_order) do
    local n = self.nodes[name]
    if n.x < min_x then min_x = n.x end
    if n.y < min_y then min_y = n.y end
    if n.x + n.w > max_x then max_x = n.x + n.w end
    if n.y + n.h > max_y then max_y = n.y + n.h end
  end
  local bw = math.max(100, max_x - min_x + 60)
  local bh = math.max(100, max_y - min_y + 60)
  local bar_h = 40 * SCALE
  local vw = math.max(100, self.size.x - 40)
  local vh = math.max(100, self.size.y - bar_h - 40)
  self.zoom = common.clamp(math.min(vw / bw, vh / bh), 0.35, 1.35)
  self.pan_x = (self.size.x - bw * self.zoom) / 2 - min_x * self.zoom + 30 * self.zoom
  self.pan_y = bar_h + (self.size.y - bar_h - bh * self.zoom) / 2 - min_y * self.zoom + 20 * self.zoom
  core.redraw = true
end

function SQLERView:visible_set()
  local vis = {}
  local q = (self.search or ""):lower()
  if self.focus_mode and self.selected_node and self.nodes[self.selected_node] then
    vis[self.selected_node] = true
    for _, e in ipairs(self.edges) do
      if e.inferred and not config.plugins.sql_studio.show_inferred_fks then goto skip end
      if e.from_table == self.selected_node then vis[e.to_table] = true end
      if e.to_table == self.selected_node then vis[e.from_table] = true end
      ::skip::
    end
  else
    for _, name in ipairs(self.node_order) do
      if q == "" or name:lower():find(q, 1, true) then
        vis[name] = true
      end
    end
  end
  return vis
end

function SQLERView:screen_to_world(sx, sy)
  return (sx - self.position.x - self.pan_x) / self.zoom,
         (sy - self.position.y - self.pan_y) / self.zoom
end

function SQLERView:world_to_screen(wx, wy)
  return self.position.x + self.pan_x + wx * self.zoom,
         self.position.y + self.pan_y + wy * self.zoom
end

local function draw_dashed_h(x1, x2, y, t, col, dash)
  local sx, ex = math.min(x1, x2), math.max(x1, x2)
  local x = sx
  while x < ex do
    local w = math.min(dash, ex - x)
    renderer.draw_rect(x, y - t / 2, w, t, col)
    x = x + dash * 2
  end
end

local function draw_dashed_v(x, y1, y2, t, col, dash)
  local sy, ey = math.min(y1, y2), math.max(y1, y2)
  local y = sy
  while y < ey do
    local h = math.min(dash, ey - y)
    renderer.draw_rect(x - t / 2, y, t, h, col)
    y = y + dash * 2
  end
end

function SQLERView:draw()
  self:draw_background(style.background)
  local P = palette()
  local x0, y0 = self.position.x, self.position.y
  local w0, h0 = self.size.x, self.size.y
  local bar_h = math.floor(38 * SCALE)
  local foot_h = math.floor(26 * SCALE)

  -- Subtle dot grid background
  local gstep = math.max(18, math.floor(32 * self.zoom))
  if gstep >= 18 then
    local ox = (self.pan_x % gstep)
    local oy = (self.pan_y % gstep)
    local dot_col = col_alpha(P.dim, 26)
    for gx = x0 + ox, x0 + w0, gstep do
      for gy = y0 + bar_h + oy, y0 + h0 - foot_h, gstep do
        renderer.draw_rect(gx, gy, 2, 2, dot_col)
      end
    end
  end

  if not self.graph or #self.node_order == 0 then
    common.draw_text(style.font, P.dim, "No tables loaded. Connect to a database in SQL Studio and click 'ER'.", "center", x0, y0 + bar_h, w0, h0 - bar_h - foot_h)
  else
    core.push_clip_rect(x0, y0 + bar_h, w0, h0 - bar_h - foot_h)
    local vis = self:visible_set()
    local active_tbl = self.hover_node or self.selected_node
    local show_inf = config.plugins.sql_studio.show_inferred_fks ~= false

    -- 1. Compute related tables when focusing/hovering
    local rel_tbls = {}
    if active_tbl then
      rel_tbls[active_tbl] = true
      for _, e in ipairs(self.edges) do
        if (not e.inferred or show_inf) and (e.from_table == active_tbl or e.to_table == active_tbl) then
          rel_tbls[e.from_table] = true
          rel_tbls[e.to_table] = true
        end
      end
    end

    -- 2. Draw orthogonal key-relationship edges
    for ei, e in ipairs(self.edges) do
      if e.inferred and not show_inf then goto next_edge end
      if not vis[e.from_table] or not vis[e.to_table] then goto next_edge end
      local fn = self.nodes[e.from_table]
      local tn = self.nodes[e.to_table]
      if not fn or not tn then goto next_edge end

      local is_hl = (self.hover_edge == ei) or (active_tbl and (e.from_table == active_tbl or e.to_table == active_tbl))
      local dimmed = active_tbl and not is_hl
      local ec = dimmed and P.edge_dim or (e.inferred and P.inferred or P.edge_decl)
      local t = is_hl and math.max(2, 2.5 * SCALE) or math.max(1, 1.5 * SCALE)

      -- Anchor on right/left side facing target
      local fcx, tcx = fn.x + fn.w / 2, tn.x + tn.w / 2
      local fx, tx
      local fy = fn.y + fn.hdr_h / 2
      local ty = tn.y + tn.hdr_h / 2
      if fcx < tcx then
        fx = fn.x + fn.w; tx = tn.x
      else
        fx = fn.x; tx = tn.x + tn.w
      end
      -- Offset vertically per edge index to reduce overlaps
      fy = math.min(fn.y + fn.h - 12, fy + ((ei % 5) - 2) * 14)
      ty = math.min(tn.y + tn.h - 12, ty + ((ei % 5) - 2) * 14)

      local sx1, sy1 = self:world_to_screen(fx, fy)
      local sx2, sy2 = self:world_to_screen(tx, ty)
      local mid_x = (sx1 + sx2) / 2
      if e.from_table == e.to_table then
        -- Self-referential FK loop
        local loop_w = 28 * self.zoom
        local loop_h = 26 * self.zoom
        sx1, sy1 = self:world_to_screen(fn.x + fn.w, fn.y + fn.hdr_h / 2)
        sx2, sy2 = self:world_to_screen(fn.x + fn.w, fn.y + fn.hdr_h + 18)
        renderer.draw_rect(sx1, sy1 - t/2, loop_w, t, ec)
        renderer.draw_rect(sx1 + loop_w - t/2, sy1, t, sy2 - sy1 + loop_h/3, ec)
        renderer.draw_rect(sx2, sy2 - t/2, loop_w, t, ec)
        mid_x = sx1 + loop_w
      elseif e.inferred then
        local dash = math.max(4, math.floor(6 * self.zoom))
        draw_dashed_h(sx1, mid_x, sy1, t, ec, dash)
        draw_dashed_v(mid_x, sy1, sy2, t, ec, dash)
        draw_dashed_h(mid_x, sx2, sy2, t, ec, dash)
      else
        renderer.draw_rect(math.min(sx1, mid_x), sy1 - t / 2, math.abs(mid_x - sx1) + t, t, ec)
        renderer.draw_rect(mid_x - t / 2, math.min(sy1, sy2), t, math.abs(sy2 - sy1) + t, ec)
        renderer.draw_rect(math.min(mid_x, sx2), sy2 - t / 2, math.abs(sx2 - mid_x) + t, t, ec)
      end

      -- Endpoint dots (PK side solid, FK side crow/diamond marker)
      local dot = math.max(4, 5 * self.zoom)
      renderer.draw_rect(sx1 - dot / 2, sy1 - dot / 2, dot, dot, ec)
      renderer.draw_rect(sx2 - dot / 2, sy2 - dot / 2, dot, dot, P.pk)

      -- Cardinality pill at midpoint (when zoomed in enough or highlighted)
      if self.zoom >= 0.55 or is_hl then
        local lbl = (e.cardinality or "1:N") .. (e.inferred and "?" or "") .. (e.composite and "*" or "")
        local f = style.font
        local pw = f:get_width(lbl) + 8
        local ph = f:get_height() + 2
        local py = (sy1 + sy2) / 2 - ph / 2
        renderer.draw_rect(mid_x - pw / 2, py, pw, ph, dimmed and P.bg or P.bg3)
        common.draw_text(f, ec, lbl, "center", mid_x - pw / 2, py, pw, ph)
      end
      ::next_edge::
    end

    -- 3. Draw Table Cards
    local font = style.code_font or style.font
    for _, name in ipairs(self.node_order) do
      if not vis[name] then goto next_node end
      local n = self.nodes[name]
      local sx, sy = self:world_to_screen(n.x, n.y)
      local sw, sh = n.w * self.zoom, n.h * self.zoom
      if sx + sw < x0 or sx > x0 + w0 or sy + sh < y0 + bar_h or sy > y0 + h0 then goto next_node end

      local is_sel = (self.selected_node == name)
      local is_hov = (self.hover_node == name)
      local is_dim = active_tbl and not rel_tbls[name]
      local border = is_sel and P.acc or (is_hov and P.txt or (n.tbl.is_junction and P.junc or P.div))

      -- Shadow & Card frame
      if not is_dim then
        renderer.draw_rect(sx + 3, sy + 3, sw, sh, { 0, 0, 0, 55 })
      end
      renderer.draw_rect(sx - 1, sy - 1, sw + 2, sh + 2, is_dim and col_alpha(P.div, 30) or border)
      renderer.draw_rect(sx, sy, sw, sh, is_dim and col_alpha(P.card_bg, 120) or P.card_bg)

      -- Header
      local shdr = n.hdr_h * self.zoom
      renderer.draw_rect(sx, sy, sw, shdr, is_dim and col_alpha(P.card_hdr, 120) or P.card_hdr)
      local stripe_col = n.tbl.is_junction and P.junc or P.acc
      renderer.draw_rect(sx, sy, sw, math.max(2, 3 * self.zoom), is_dim and col_alpha(stripe_col, 60) or stripe_col)

      if self.zoom >= 0.45 then
        local hdr_lbl = n.tbl.name .. (n.tbl.is_junction and " [N:M]" or "")
        core.push_clip_rect(sx + 4, sy, sw - 8, shdr)
        common.draw_text(font, is_dim and col_alpha(P.txt, 100) or P.txt, hdr_lbl, "left", sx + 8 * self.zoom, sy, sw - 48 * self.zoom, shdr)
        if config.plugins.sql_studio.show_row_counts and n.tbl.row_count ~= nil then
          common.draw_text(style.font, P.dim, tostring(n.tbl.row_count), "right", sx, sy, sw - 8 * self.zoom, shdr)
        end
        core.pop_clip_rect()

        -- Columns
        local cy = sy + shdr + 4 * self.zoom
        local slh = n.lh * self.zoom
        local cols = n.tbl.columns or {}
        for i = 1, n.vis_cols do
          local c = cols[i]
          if c then
            core.push_clip_rect(sx + 4, cy, sw - 8, slh)
            local badge, bcol = "  ", P.dim
            if c.pk and c.fk then badge, bcol = "PF", P.pk
            elseif c.pk then badge, bcol = "PK", P.pk
            elseif c.fk then badge, bcol = "FK", P.fk
            elseif c.unique then badge, bcol = "UQ", P.uq
            elseif c.indexed then badge, bcol = "IX", P.dim
            end
            common.draw_text(style.font, is_dim and col_alpha(bcol, 70) or bcol, badge, "left", sx + 6 * self.zoom, cy, 28 * self.zoom, slh)
            local cname = c.name .. (c.notnull and "*" or "")
            common.draw_text(font, is_dim and col_alpha(P.txt, 80) or P.txt, cname, "left", sx + 30 * self.zoom, cy, sw - 90 * self.zoom, slh)
            common.draw_text(style.font, is_dim and col_alpha(P.dim, 60) or P.dim, tostring(c.type or ""), "right", sx, cy, sw - 6 * self.zoom, slh)
            core.pop_clip_rect()
            cy = cy + slh
          end
        end
        if #cols > n.vis_cols then
          common.draw_text(style.font, P.dim, string.format("… +%d more cols", #cols - n.vis_cols), "center", sx, cy, sw, slh)
        end
      end
      ::next_node::
    end
    core.pop_clip_rect()
  end

  -- 4. Top Toolbar
  renderer.draw_rect(x0, y0, w0, bar_h, P.bg2)
  renderer.draw_rect(x0, y0 + bar_h - 1, w0, 1, P.div)
  self.btns = {}
  local bx = x0 + 8 * SCALE
  local by = y0 + 5 * SCALE
  local function add_tb(id, lbl, active)
    local r = draw_btn(bx, by, lbl, active and P.sel_bg or P.bg3, active and P.acc or P.txt, false)
    self.btns[id] = r
    bx = r.x + r.w + 5 * SCALE
  end
  add_tb("layout", "Auto-Layout", false)
  add_tb("fit", "Fit", false)
  add_tb("zin", "+", false)
  add_tb("zout", "-", false)
  add_tb("inferred", "Inferred", config.plugins.sql_studio.show_inferred_fks ~= false)
  add_tb("focus", "Focus", self.focus_mode)
  add_tb("join", "Copy JOIN", false)
  add_tb("mermaid", "Mermaid", false)
  add_tb("rows", "Preview Rows", false)
  add_tb("refresh", "Refresh", false)

  if self.graph then
    local stats = string.format("%d tables · %d FK · %d inferred · %.0f%%",
      #(self.graph.tables or {}), self.graph.declared_count or 0, self.graph.inferred_count or 0, self.zoom * 100)
    common.draw_text(style.font, P.dim, stats, "right", x0, y0, w0 - 10 * SCALE, bar_h)
  end

  -- 5. Bottom Info / Tooltip Bar
  local fy = y0 + h0 - foot_h
  renderer.draw_rect(x0, fy, w0, foot_h, P.bg2)
  renderer.draw_rect(x0, fy, w0, 1, P.div)
  local info_txt = "Drag card to move · Drag canvas to pan · Scroll to zoom · Double-click table to preview rows"
  if self.hover_edge and self.edges[self.hover_edge] then
    local e = self.edges[self.hover_edge]
    info_txt = string.format("%s.%s → %s.%s · %s · ON DELETE %s · ON UPDATE %s%s",
      e.from_table, table.concat(e.from_columns or {}, ","),
      e.to_table, table.concat(e.to_columns or {}, ","),
      e.cardinality or "1:N", e.on_delete or "?", e.on_update or "?",
      e.inferred and "  [inferred from column name]" or "  [declared FK]")
  elseif self.selected_node and self.nodes[self.selected_node] then
    local t = self.nodes[self.selected_node].tbl
    info_txt = string.format("Selected: %s (%d cols, PK: %s%s) — click 'Copy JOIN' or 'Preview Rows'",
      t.name, #(t.columns or {}),
      (#(t.pk_columns or {}) > 0) and table.concat(t.pk_columns, ", ") or "none",
      t.is_junction and ", N:M junction" or "")
  end
  common.draw_text(style.font, P.txt, info_txt, "left", x0 + 10 * SCALE, fy, w0 - 20 * SCALE, foot_h)
end

function SQLERView:hit_node(mx, my)
  local wx, wy = self:screen_to_world(mx, my)
  local vis = self:visible_set()
  for i = #self.node_order, 1, -1 do
    local name = self.node_order[i]
    if vis[name] then
      local n = self.nodes[name]
      if wx >= n.x and wx <= n.x + n.w and wy >= n.y and wy <= n.y + n.h then
        return name, n, wx, wy
      end
    end
  end
  return nil
end

function SQLERView:hit_edge(mx, my)
  local vis = self:visible_set()
  local show_inf = config.plugins.sql_studio.show_inferred_fks ~= false
  for ei, e in ipairs(self.edges) do
    if (not e.inferred or show_inf) and vis[e.from_table] and vis[e.to_table] then
      local fn, tn = self.nodes[e.from_table], self.nodes[e.to_table]
      if fn and tn then
        local fcx, tcx = fn.x + fn.w / 2, tn.x + tn.w / 2
        local fx = (fcx < tcx) and (fn.x + fn.w) or fn.x
        local tx = (fcx < tcx) and tn.x or (tn.x + tn.w)
        local fy = math.min(fn.y + fn.h - 12, fn.y + fn.hdr_h / 2 + ((ei % 5) - 2) * 14)
        local ty = math.min(tn.y + tn.h - 12, tn.y + tn.hdr_h / 2 + ((ei % 5) - 2) * 14)
        local sx1, sy1 = self:world_to_screen(fx, fy)
        local sx2, sy2 = self:world_to_screen(tx, ty)
        local mid_x = (sx1 + sx2) / 2
        local mid_y = (sy1 + sy2) / 2
        if math.abs(mx - mid_x) < 28 and math.abs(my - mid_y) < 16 then
          return ei
        end
      end
    end
  end
  return nil
end

function SQLERView:on_mouse_pressed(button, x, y, clicks)
  if button == "left" then
    for id, r in pairs(self.btns) do
      if pt_in(r, x, y) then
        if id == "layout" then self:auto_layout(true); self:fit_view()
        elseif id == "fit" then self:fit_view()
        elseif id == "zin" then self.zoom = common.clamp(self.zoom * 1.18, 0.35, 2.2)
        elseif id == "zout" then self.zoom = common.clamp(self.zoom / 1.18, 0.35, 2.2)
        elseif id == "inferred" then
          config.plugins.sql_studio.show_inferred_fks = not (config.plugins.sql_studio.show_inferred_fks ~= false)
        elseif id == "focus" then
          self.focus_mode = not self.focus_mode
        elseif id == "join" then
          if self.selected_node and self.conn_id then
            send_req({ action = "generate_join", conn_id = self.conn_id, table = self.selected_node, include_inferred = config.plugins.sql_studio.show_inferred_fks ~= false }, function(res)
              if res.ok and res.sql then copy_to_clipboard(res.sql, "JOIN SQL") end
            end)
          else
            core.log("[SQL Studio] Select a table card first.")
          end
        elseif id == "mermaid" then
          if self.conn_id then
            send_req({ action = "get_er_graph", conn_id = self.conn_id, include_counts = false, include_inferred = config.plugins.sql_studio.show_inferred_fks ~= false }, function(res)
              if res.ok and res.mermaid then copy_to_clipboard(res.mermaid, "Mermaid erDiagram") end
            end)
          end
        elseif id == "rows" then
          if self.selected_node and self.conn_id then
            command.perform("sql-studio:preview-table")
          end
        elseif id == "refresh" then
          command.perform("sql-studio:open-er-diagram")
        end
        core.redraw = true
        return true
      end
    end

    local name, n, wx, wy = self:hit_node(x, y)
    if name then
      self.selected_node = name
      store.selected_table = name
      local now = system.get_time()
      if self.last_click_tbl == name and (now - self.last_click_t) < 0.35 then
        command.perform("sql-studio:preview-table")
        self.last_click_t = 0
        return true
      end
      self.last_click_tbl = name
      self.last_click_t = now
      self.dragging_node = n
      self.drag_off_x = wx - n.x
      self.drag_off_y = wy - n.y
      core.redraw = true
      return true
    else
      self.panning = true
      self.pan_start_x = x; self.pan_start_y = y
      self.pan_orig_x = self.pan_x; self.pan_orig_y = self.pan_y
      return true
    end
  end
  return SQLERView.super.on_mouse_pressed(self, button, x, y, clicks)
end

function SQLERView:on_mouse_moved(x, y, dx, dy)
  if self.dragging_node then
    local wx, wy = self:screen_to_world(x, y)
    self.dragging_node.x = wx - self.drag_off_x
    self.dragging_node.y = wy - self.drag_off_y
    core.redraw = true
    return
  end
  if self.panning then
    self.pan_x = self.pan_orig_x + (x - self.pan_start_x)
    self.pan_y = self.pan_orig_y + (y - self.pan_start_y)
    core.redraw = true
    return
  end
  local name = self:hit_node(x, y)
  local edge = (not name) and self:hit_edge(x, y) or nil
  if name ~= self.hover_node or edge ~= self.hover_edge then
    self.hover_node = name
    self.hover_edge = edge
    core.redraw = true
  end
  SQLERView.super.on_mouse_moved(self, x, y, dx, dy)
end

function SQLERView:on_mouse_released(button, x, y)
  if self.dragging_node then
    self.dragging_node = nil
    self:persist_layout()
  end
  self.panning = false
  SQLERView.super.on_mouse_released(self, button, x, y)
end

function SQLERView:on_mouse_wheel(y)
  local factor = (y > 0) and 1.12 or (1 / 1.12)
  self.zoom = common.clamp(self.zoom * factor, 0.35, 2.2)
  core.redraw = true
  return true
end

-- ============================================================================
-- Tabular Results Grid View (Sorting, Pagination, Inline Edit, Export)
-- ============================================================================

local SQLResultsView = View:extend()

function SQLResultsView:new()
  SQLResultsView.super.new(self)
  self.name = "SQL Results"
  self.scrollable = false
  self.results = {}
  self.active_tab = 1
  self.scroll_y = 0
  self.scroll_x = 0
  self.tabs_scroll_x = 0
  self.sort_col = nil
  self.sort_asc = true
  self.sel_row = nil
  self.sel_col = nil
  self.source_table = nil
  self.conn_id = nil
  self.btns = {}
  self.tab_rects = {}
  self.col_rects = {}
  self.tab_nav = {}
  self._grid_geo = nil
  self._vscroll_rect = nil
  self._vthumb_rect = nil
  self._hscroll_rect = nil
  self._hthumb_rect = nil
  self._dragging_scroll = nil
  self._drag_start = 0
  self._drag_orig_scroll = 0
  self.actions_open = false
  self._actions_btn = nil
  self._actions_menu_rect = nil
  self._actions_items = {}
  self._actions_hover = nil
  self.row_h = math.floor(24 * SCALE)
end

function SQLResultsView:get_name()
  return "SQL Results"
end

function SQLResultsView:set_results(conn_id, results, source_table)
  self.conn_id = conn_id
  self.results = results or {}
  self.active_tab = 1
  self.scroll_y = 0
  self.scroll_x = 0
  self.tabs_scroll_x = 0
  self.sel_row = nil
  self.sel_col = nil
  self.sort_col = nil
  self.actions_open = false
  self.source_table = source_table
  core.redraw = true
end

function SQLResultsView:cur()
  return self.results[self.active_tab]
end

function SQLResultsView:get_pk_map(row_vals, cols)
  if not self.source_table or not self.conn_id then return nil end
  local sc = store.schemas[self.conn_id]
  if not sc or not sc.tables then return nil end
  local pk_cols = nil
  for _, t in ipairs(sc.tables) do
    if t.name == self.source_table then pk_cols = t.pk_columns; break end
  end
  if not pk_cols or #pk_cols == 0 then return nil end
  local pk_map = {}
  for _, pk in ipairs(pk_cols) do
    for ci, cn in ipairs(cols) do
      if cn == pk then pk_map[pk] = row_vals[ci] end
    end
  end
  return next(pk_map) and pk_map or nil
end

function SQLResultsView:draw()
  self:draw_background(style.background)
  local P = palette()
  local x0, y0, w0, h0 = self.position.x, self.position.y, self.size.x, self.size.y
  local bar_h = math.floor(34 * SCALE)
  local foot_h = math.floor(26 * SCALE)

  -- Top bar: single clean `Actions ▾` dropdown button on the right so `Res N` tabs have maximum space
  renderer.draw_rect(x0, y0, w0, bar_h, P.bg2)
  renderer.draw_rect(x0, y0 + bar_h - 1, w0, 1, P.div)
  self.tab_rects = {}
  self.tab_nav = {}
  self.btns = {}
  local act_lbl = self.actions_open and "Actions ▴" or "Actions ▾"
  local act_w = style.font:get_width(act_lbl) + 18 * SCALE
  local rx = x0 + w0 - 8 * SCALE - act_w
  self._actions_btn = draw_btn(
    rx, y0 + 4 * SCALE, act_lbl,
    self.actions_open and P.sel_bg or P.bg3,
    self.actions_open and P.acc or P.txt,
    false
  )
  self.btns["actions"] = self._actions_btn
  rx = rx - 6 * SCALE

  -- Scrollable `Res N` tab strip strictly clipped to [x0 + 8, rx - 4]
  local strip_x = x0 + math.floor(8 * SCALE)
  local strip_right = math.max(strip_x, rx - math.floor(4 * SCALE))
  local strip_w = strip_right - strip_x
  local tab_gap = math.floor(4 * SCALE)
  local total_tabs_w = 0
  local tab_widths = {}
  for i = 1, #self.results do
    local tw = math.floor(style.font:get_width(string.format("Res %d", i)) + 16 * SCALE)
    tab_widths[i] = tw
    total_tabs_w = total_tabs_w + tw + (i < #self.results and tab_gap or 0)
  end

  local nav_w = math.floor(20 * SCALE)
  local need_tab_scroll = total_tabs_w > strip_w and strip_w > nav_w * 2 + 20
  local view_tabs_x = strip_x
  local view_tabs_w = strip_w
  if need_tab_scroll then
    self.tab_nav.prev = draw_btn(strip_x, y0 + 4 * SCALE, "‹", P.bg3, P.acc, false)
    local next_x = strip_right - nav_w - 2 * SCALE
    self.tab_nav.next = draw_btn(next_x, y0 + 4 * SCALE, "›", P.bg3, P.acc, false)
    view_tabs_x = self.tab_nav.prev.x + self.tab_nav.prev.w + math.floor(4 * SCALE)
    view_tabs_w = math.max(0, self.tab_nav.next.x - math.floor(4 * SCALE) - view_tabs_x)
  end
  local max_tabs_scroll = math.max(0, total_tabs_w - view_tabs_w)
  self.tabs_scroll_x = common.clamp(self.tabs_scroll_x or 0, 0, max_tabs_scroll)
  self._tabs_strip = { x = strip_x, y = y0, w = strip_w, h = bar_h, max_scroll = max_tabs_scroll }

  if view_tabs_w > 4 then
    core.push_clip_rect(view_tabs_x, y0, view_tabs_w, bar_h)
    local bx = view_tabs_x - self.tabs_scroll_x
    for i = 1, #self.results do
      local lbl = string.format("Res %d", i)
      local r = draw_btn(bx, y0 + 4 * SCALE, lbl, (i == self.active_tab) and P.sel_bg or P.bg3, (i == self.active_tab) and P.acc or P.txt, false)
      -- Only register clickable region inside visible clipped strip
      local vis_x1 = math.max(r.x, view_tabs_x)
      local vis_x2 = math.min(r.x + r.w, view_tabs_x + view_tabs_w)
      if vis_x2 > vis_x1 then
        self.tab_rects[i] = { x = vis_x1, y = r.y, w = vis_x2 - vis_x1, h = r.h }
      end
      bx = bx + tab_widths[i] + tab_gap
    end
    core.pop_clip_rect()
  end

  local res = self:cur()
  self._grid_geo = nil
  self._vscroll_rect, self._vthumb_rect = nil, nil
  self._hscroll_rect, self._hthumb_rect = nil, nil
  if not res then
    common.draw_text(style.font, P.dim, "Run a query (Click '▶ Run') or click 'Rows' on a table.", "center", x0, y0 + bar_h, w0, h0 - bar_h - foot_h)
    return
  end

  local cols = res.columns or {}
  local rows = res.rows or {}
  if #cols == 0 then
    local msg = string.format("Statement OK · %d row(s) affected · %.2f ms", res.affected or 0, res.elapsed_ms or 0)
    common.draw_text(style.font, P.good, msg, "center", x0, y0 + bar_h, w0, h0 - bar_h - foot_h)
  else
    local sb_size = math.floor(11 * SCALE)
    local gy = y0 + bar_h
    local full_gh = math.max(0, h0 - bar_h - foot_h)

    -- Compute column width & determine if horizontal / vertical scrollbars are needed
    local col_w = math.max(115 * SCALE, math.min(240 * SCALE, math.floor((w0 - 20) / math.max(1, math.min(#cols, 8)))))
    local total_cols_w = #cols * col_w
    local total_rows_h = #rows * self.row_h

    local need_h = total_cols_w > w0
    local gh = need_h and math.max(self.row_h, full_gh - sb_size) or full_gh
    local data_h = math.max(1, gh - self.row_h)
    local need_v = total_rows_h > data_h
    local gw = need_v and math.max(80, w0 - sb_size) or w0
    -- Re-check horizontal need after vertical scrollbar takes width
    if need_v and not need_h and total_cols_w > gw then
      need_h = true
      gh = math.max(self.row_h, full_gh - sb_size)
      data_h = math.max(1, gh - self.row_h)
    end

    local max_scroll_x = math.max(0, total_cols_w - gw)
    local max_scroll_y = math.max(0, total_rows_h - data_h)
    self.scroll_x = common.clamp(self.scroll_x or 0, 0, max_scroll_x)
    self.scroll_y = common.clamp(self.scroll_y or 0, 0, max_scroll_y)

    self._grid_geo = {
      x = x0, y = gy, w = gw, h = gh, data_h = data_h,
      col_w = col_w, max_scroll_x = max_scroll_x, max_scroll_y = max_scroll_y,
      total_cols_w = total_cols_w, total_rows_h = total_rows_h,
    }

    core.push_clip_rect(x0, gy, gw, gh)

    -- Header row
    renderer.draw_rect(x0, gy, gw, self.row_h, P.bg3)
    self.col_rects = {}
    for ci, cname in ipairs(cols) do
      local cx = x0 + (ci - 1) * col_w - self.scroll_x
      if cx + col_w >= x0 and cx <= x0 + gw then
        local lbl = cname .. ((self.sort_col == ci) and (self.sort_asc and " ▲" or " ▼") or "")
        self.col_rects[ci] = { x = math.max(cx, x0), y = gy, w = math.min(cx + col_w, x0 + gw) - math.max(cx, x0), h = self.row_h }
        core.push_clip_rect(cx + 4, gy, col_w - 8, self.row_h)
        common.draw_text(style.font, P.acc, lbl, "left", cx + 6 * SCALE, gy, col_w - 10, self.row_h)
        core.pop_clip_rect()
        renderer.draw_rect(cx + col_w - 1, gy, 1, self.row_h, P.div)
      end
    end
    renderer.draw_rect(x0, gy + self.row_h - 1, gw, 1, P.div)

    -- Data rows
    local start_i = math.max(1, math.floor(self.scroll_y / self.row_h) + 1)
    local end_i = math.min(#rows, start_i + math.ceil(data_h / self.row_h) + 1)
    for ri = start_i, end_i do
      local ry = gy + self.row_h + (ri - 1) * self.row_h - self.scroll_y
      if ry + self.row_h >= gy + self.row_h and ry <= gy + gh then
        if ri == self.sel_row then
          renderer.draw_rect(x0, ry, gw, self.row_h, P.sel_bg)
        elseif ri % 2 == 0 then
          renderer.draw_rect(x0, ry, gw, self.row_h, col_alpha(P.bg2, 130))
        end
        local r = rows[ri]
        for ci = 1, #cols do
          local cx = x0 + (ci - 1) * col_w - self.scroll_x
          if cx + col_w >= x0 and cx <= x0 + gw then
            local v = r[ci]
            local txt = (v == nil) and "NULL" or tostring(v)
            local tcol = (v == nil) and P.dim or P.txt
            if ri == self.sel_row and ci == self.sel_col then
              renderer.draw_rect(cx, ry, col_w, self.row_h, col_alpha(P.acc, 65))
            end
            core.push_clip_rect(cx + 4, ry, col_w - 8, self.row_h)
            common.draw_text(style.code_font or style.font, tcol, txt, "left", cx + 6 * SCALE, ry, col_w - 10, self.row_h)
            core.pop_clip_rect()
          end
        end
        renderer.draw_rect(x0, ry + self.row_h - 1, gw, 1, col_alpha(P.div, 28))
      end
    end
    core.pop_clip_rect()

    -- Vertical scrollbar slider (right edge)
    if need_v then
      local vx = x0 + gw
      local vy = gy + self.row_h
      local vh = math.max(10, gh - self.row_h)
      self._vscroll_rect = { x = vx, y = vy, w = sb_size, h = vh }
      renderer.draw_rect(vx, gy, sb_size, gh, P.bg2)
      renderer.draw_rect(vx, gy, 1, gh, P.div)
      local thumb_h = math.max(math.floor(24 * SCALE), math.floor(vh * (data_h / math.max(1, total_rows_h))))
      local thumb_y = vy + math.floor(((vh - thumb_h) * self.scroll_y) / math.max(1, max_scroll_y))
      self._vthumb_rect = { x = vx + 2, y = thumb_y, w = sb_size - 4, h = thumb_h }
      local vcol = (self._dragging_scroll == "v") and P.acc or col_alpha(P.txt, 95)
      renderer.draw_rect(self._vthumb_rect.x, self._vthumb_rect.y, self._vthumb_rect.w, self._vthumb_rect.h, vcol)
    end

    -- Horizontal scrollbar slider (bottom edge, above footer)
    if need_h then
      local hx = x0
      local hy = gy + gh
      local hw = gw
      self._hscroll_rect = { x = hx, y = hy, w = hw, h = sb_size }
      renderer.draw_rect(hx, hy, w0, sb_size, P.bg2)
      renderer.draw_rect(hx, hy, w0, 1, P.div)
      local thumb_w = math.max(math.floor(32 * SCALE), math.floor(hw * (gw / math.max(1, total_cols_w))))
      local thumb_x = hx + math.floor(((hw - thumb_w) * self.scroll_x) / math.max(1, max_scroll_x))
      self._hthumb_rect = { x = thumb_x, y = hy + 2, w = thumb_w, h = sb_size - 4 }
      local hcol = (self._dragging_scroll == "h") and P.acc or col_alpha(P.txt, 95)
      renderer.draw_rect(self._hthumb_rect.x, self._hthumb_rect.y, self._hthumb_rect.w, self._hthumb_rect.h, hcol)
    end
  end

  -- Footer
  local fy = y0 + h0 - foot_h
  renderer.draw_rect(x0, fy, w0, foot_h, P.bg2)
  renderer.draw_rect(x0, fy, w0, 1, P.div)
  local detail = string.format("%d row(s)%s · %.2f ms%s",
    res.row_count or 0, res.truncated and " (truncated)" or "", res.elapsed_ms or 0,
    self.source_table and (" · table: " .. self.source_table) or "")
  if self.sel_row and self.sel_col and rows[self.sel_row] then
    detail = detail .. "  |  " .. tostring(cols[self.sel_col]) .. " = " .. tostring(rows[self.sel_row][self.sel_col])
  end
  common.draw_text(style.font, P.txt, detail, "left", x0 + 8 * SCALE, fy, w0 - 16 * SCALE, foot_h)

  -- Floating Actions dropdown menu (rendered last so it stays cleanly above the grid)
  self._actions_menu_rect = nil
  self._actions_items = {}
  if self.actions_open and self._actions_btn then
    local has_row = (self.sel_row ~= nil and rows[self.sel_row] ~= nil)
    local has_cell = (has_row and self.sel_col ~= nil)
    local specs = {
      { id = "copy", label = "Copy Row (JSON)", color = has_row and P.txt or P.dim },
      { id = "csv",  label = "Export CSV",      color = P.txt },
      { id = "json", label = "Export JSON",     color = P.txt },
      { id = "sql",  label = "Export SQL",      color = P.txt },
      { id = "edit", label = "Edit Cell",       color = has_cell and P.txt or P.dim, sep_before = true },
      { id = "del",  label = "Delete Row",      color = has_row and P.err or P.dim },
    }
    local item_h = math.floor(style.font:get_height() + 10 * SCALE)
    local menu_w = math.floor(156 * SCALE)
    local sep_h = math.floor(5 * SCALE)
    local menu_h = 8 * SCALE
    for _, s in ipairs(specs) do
      if s.sep_before then menu_h = menu_h + sep_h end
      menu_h = menu_h + item_h
    end
    local mx = math.max(x0 + 6 * SCALE, (self._actions_btn.x + self._actions_btn.w) - menu_w)
    local my = self._actions_btn.y + self._actions_btn.h + 3 * SCALE
    self._actions_menu_rect = { x = mx, y = my, w = menu_w, h = menu_h }

    renderer.draw_rect(mx, my, menu_w, menu_h, P.bg3)
    renderer.draw_rect(mx, my, menu_w, 1, P.div)
    renderer.draw_rect(mx, my + menu_h - 1, menu_w, 1, P.div)
    renderer.draw_rect(mx, my, 1, menu_h, P.div)
    renderer.draw_rect(mx + menu_w - 1, my, 1, menu_h, P.div)

    local iy = my + 4 * SCALE
    for _, s in ipairs(specs) do
      if s.sep_before then
        renderer.draw_rect(mx + 8 * SCALE, iy + math.floor(sep_h / 2), menu_w - 16 * SCALE, 1, P.div)
        iy = iy + sep_h
      end
      local rect = { id = s.id, x = mx + 2 * SCALE, y = iy, w = menu_w - 4 * SCALE, h = item_h }
      if self._actions_hover == s.id then
        renderer.draw_rect(rect.x, rect.y, rect.w, rect.h, P.sel_bg)
      end
      common.draw_text(style.font, s.color, s.label, "left", mx + 12 * SCALE, iy, menu_w - 20 * SCALE, item_h)
      self._actions_items[#self._actions_items + 1] = rect
      iy = iy + item_h
    end
  end
end

function SQLResultsView:perform_action(id)
  local res = self:cur()
  if not res then return end
  if id == "copy" then
    if not (self.sel_row and res.rows[self.sel_row]) then
      core.warn("[SQL Studio] Select a row first to copy.")
      return
    end
    local obj = {}
    for ci, cn in ipairs(res.columns) do obj[cn] = res.rows[self.sel_row][ci] end
    copy_to_clipboard(json.encode(obj), "row JSON")
  elseif id == "csv" or id == "json" or id == "sql" then
    local def_out = (core.project_dir or USERDIR) .. PATHSEP .. ("sql_export." .. id)
    core.command_view:enter("Export " .. id:upper() .. " path", {
      text = def_out,
      submit = function(out_path)
        send_req({ action = "export", conn_id = self.conn_id, target = self.source_table or res.sql, is_table = (self.source_table ~= nil), format = id, out_path = out_path }, function(er)
          if er.ok then core.log("[SQL Studio] Exported %d rows to %s", er.rows or 0, er.path)
          else core.warn("[SQL Studio] Export failed: %s", tostring(er.error)) end
        end)
      end
    })
  elseif id == "edit" then
    if not (self.sel_row and self.sel_col and res.rows[self.sel_row]) then
      core.warn("[SQL Studio] Select a cell first to edit.")
      return
    end
    local col_name = res.columns[self.sel_col]
    local pk_map = self:get_pk_map(res.rows[self.sel_row], res.columns)
    if not pk_map then
      core.warn("[SQL Studio] Safe inline editing requires a primary key on table preview.")
    else
      core.command_view:enter("New value for " .. col_name, {
        text = tostring(res.rows[self.sel_row][self.sel_col] or ""),
        submit = function(nv)
          send_req({ action = "update_cell", conn_id = self.conn_id, table = self.source_table, pk = pk_map, column = col_name, value = nv }, function(ur)
            if ur.ok then
              res.rows[self.sel_row][self.sel_col] = nv
              core.log("[SQL Studio] Updated %s.%s", self.source_table, col_name)
            else
              core.warn("[SQL Studio] Update failed: %s", tostring(ur.error))
            end
          end)
        end
      })
    end
  elseif id == "del" then
    if not (self.sel_row and res.rows[self.sel_row]) then
      core.warn("[SQL Studio] Select a row first to delete.")
      return
    end
    local pk_map = self:get_pk_map(res.rows[self.sel_row], res.columns)
    if not pk_map then
      core.warn("[SQL Studio] Safe delete requires a primary key on table preview.")
    else
      show_nag("Delete Row", "Delete selected row from " .. tostring(self.source_table) .. "?", {
        { text = "Delete", default_yes = false }, { text = "Cancel", default_no = true }
      }, function(opt)
        if opt.text == "Delete" then
          send_req({ action = "delete_row", conn_id = self.conn_id, table = self.source_table, pk = pk_map }, function(dr)
            if dr.ok then
              table.remove(res.rows, self.sel_row)
              res.row_count = #res.rows
              self.sel_row = nil
              core.log("[SQL Studio] Row deleted.")
            else
              core.warn("[SQL Studio] Delete failed: %s", tostring(dr.error))
            end
          end)
        end
      end)
    end
  end
end

function SQLResultsView:on_mouse_pressed(button, x, y, clicks)
  if button ~= "left" then return SQLResultsView.super.on_mouse_pressed(self, button, x, y, clicks) end
  -- Handle open Actions dropdown menu first
  if self.actions_open then
    for _, it in ipairs(self._actions_items or {}) do
      if pt_in(it, x, y) then
        self.actions_open = false
        self._actions_hover = nil
        core.redraw = true
        self:perform_action(it.id)
        return true
      end
    end
    if self._actions_btn and pt_in(self._actions_btn, x, y) then
      self.actions_open = false
      self._actions_hover = nil
      core.redraw = true
      return true
    end
    self.actions_open = false
    self._actions_hover = nil
    core.redraw = true
    return true
  end
  if self._actions_btn and pt_in(self._actions_btn, x, y) then
    if self:cur() then
      self.actions_open = true
      self._actions_hover = nil
      core.redraw = true
    end
    return true
  end
  -- Scroll arrows for overflowed `Res N` tab strip
  if self.tab_nav and self.tab_nav.prev and pt_in(self.tab_nav.prev, x, y) then
    self.tabs_scroll_x = math.max(0, (self.tabs_scroll_x or 0) - 90 * SCALE)
    core.redraw = true
    return true
  end
  if self.tab_nav and self.tab_nav.next and pt_in(self.tab_nav.next, x, y) then
    local ms = self._tabs_strip and self._tabs_strip.max_scroll or 0
    self.tabs_scroll_x = math.min(ms, (self.tabs_scroll_x or 0) + 90 * SCALE)
    core.redraw = true
    return true
  end
  for i, r in ipairs(self.tab_rects) do
    if pt_in(r, x, y) then
      self.active_tab = i; self.scroll_y = 0; self.scroll_x = 0; self.sel_row = nil; self.sel_col = nil; self.actions_open = false; core.redraw = true; return true
    end
  end
  -- Draggable scrollbar sliders (click-to-jump or drag thumb)
  local geo = self._grid_geo
  if geo and self._vscroll_rect and pt_in(self._vscroll_rect, x, y) then
    if self._vthumb_rect and pt_in(self._vthumb_rect, x, y) then
      self._dragging_scroll = "v"
      self._drag_start = y
      self._drag_orig_scroll = self.scroll_y
    else
      local ratio = common.clamp((y - self._vscroll_rect.y) / math.max(1, self._vscroll_rect.h), 0, 1)
      self.scroll_y = math.floor(ratio * geo.max_scroll_y)
    end
    core.redraw = true
    return true
  end
  if geo and self._hscroll_rect and pt_in(self._hscroll_rect, x, y) then
    if self._hthumb_rect and pt_in(self._hthumb_rect, x, y) then
      self._dragging_scroll = "h"
      self._drag_start = x
      self._drag_orig_scroll = self.scroll_x
    else
      local ratio = common.clamp((x - self._hscroll_rect.x) / math.max(1, self._hscroll_rect.w), 0, 1)
      self.scroll_x = math.floor(ratio * geo.max_scroll_x)
    end
    core.redraw = true
    return true
  end
  local res = self:cur()

  if res then
    for ci, r in ipairs(self.col_rects or {}) do
      if pt_in(r, x, y) then
        if self.sort_col == ci then self.sort_asc = not self.sort_asc
        else self.sort_col = ci; self.sort_asc = true end
        table.sort(res.rows, function(a, b)
          local av, bv = a[ci], b[ci]
          if av == nil then return false end
          if bv == nil then return true end
          local an, bn = tonumber(av), tonumber(bv)
          if an and bn then return self.sort_asc and (an < bn) or (an > bn) end
          return self.sort_asc and (tostring(av) < tostring(bv)) or (tostring(av) > tostring(bv))
        end)
        core.redraw = true
        return true
      end
    end
    local geo_c = self._grid_geo
    if geo_c and x >= geo_c.x and x <= geo_c.x + geo_c.w
       and y >= geo_c.y + self.row_h and y <= geo_c.y + geo_c.h then
      local ri = math.floor((y - (geo_c.y + self.row_h) + self.scroll_y) / self.row_h) + 1
      local ci = math.floor((x - geo_c.x + self.scroll_x) / geo_c.col_w) + 1
      if ri >= 1 and ri <= #(res.rows or {}) and ci >= 1 and ci <= #(res.columns or {}) then
        self.sel_row = ri; self.sel_col = ci; core.redraw = true; return true
      end
    end
  end
  return SQLResultsView.super.on_mouse_pressed(self, button, x, y, clicks)
end

function SQLResultsView:on_mouse_moved(x, y, dx, dy)
  self._last_mouse_y = y
  if self.actions_open then
    local hov = nil
    for _, it in ipairs(self._actions_items or {}) do
      if pt_in(it, x, y) then hov = it.id; break end
    end
    if hov ~= self._actions_hover then
      self._actions_hover = hov
      core.redraw = true
    end
    if hov then return end
  end
  local geo = self._grid_geo
  if self._dragging_scroll == "v" and geo and self._vscroll_rect and self._vthumb_rect then
    local track = math.max(1, self._vscroll_rect.h - self._vthumb_rect.h)
    local delta = (y - self._drag_start) / track
    self.scroll_y = common.clamp(self._drag_orig_scroll + delta * geo.max_scroll_y, 0, geo.max_scroll_y)
    core.redraw = true
    return
  elseif self._dragging_scroll == "h" and geo and self._hscroll_rect and self._hthumb_rect then
    local track = math.max(1, self._hscroll_rect.w - self._hthumb_rect.w)
    local delta = (x - self._drag_start) / track
    self.scroll_x = common.clamp(self._drag_orig_scroll + delta * geo.max_scroll_x, 0, geo.max_scroll_x)
    core.redraw = true
    return
  end
  SQLResultsView.super.on_mouse_moved(self, x, y, dx, dy)
end

function SQLResultsView:on_mouse_released(button, x, y)
  if self._dragging_scroll then
    self._dragging_scroll = nil
    core.redraw = true
  end
  SQLResultsView.super.on_mouse_released(self, button, x, y)
end

function SQLResultsView:on_mouse_wheel(y, x)
  -- Wheel over the top `Res N` bar scrolls result tabs horizontally
  if self._tabs_strip and self._last_mouse_y and self._last_mouse_y >= self._tabs_strip.y and self._last_mouse_y <= self._tabs_strip.y + self._tabs_strip.h then
    local d = (x and x ~= 0) and x or y
    self.tabs_scroll_x = common.clamp((self.tabs_scroll_x or 0) - d * 60 * SCALE, 0, self._tabs_strip.max_scroll or 0)
    core.redraw = true
    return true
  end
  local geo = self._grid_geo
  local max_y = geo and geo.max_scroll_y or 0
  local max_x = geo and geo.max_scroll_x or 0
  local keymap_mod = package.loaded["core.keymap"]
  local shift_down = keymap_mod and keymap_mod.modkeys and keymap_mod.modkeys["shift"]
  if shift_down then
    self.scroll_x = common.clamp((self.scroll_x or 0) - y * 80 * SCALE, 0, max_x)
  else
    self.scroll_y = common.clamp((self.scroll_y or 0) - y * self.row_h * 2, 0, max_y)
  end
  if x and x ~= 0 then
    self.scroll_x = common.clamp((self.scroll_x or 0) - x * 60 * SCALE, 0, max_x)
  end
  core.redraw = true
  return true
end

-- ============================================================================
-- Generic Text/List Inspector View (Explain / History / IndexedDB / Diff)
-- ============================================================================

local SQLInfoView = View:extend()
function SQLInfoView:new(title)
  SQLInfoView.super.new(self)
  self.name = title or "SQL Info"
  self.lines = {}
  self.scroll_y = 0
  self.on_row = nil
  self.row_data = {}
  self.btns = {}
  self.top_actions = {}
end
function SQLInfoView:get_name() return self.name end
function SQLInfoView:set_items(lines, row_data, top_actions)
  self.lines = lines or {}
  self.row_data = row_data or {}
  self.top_actions = top_actions or {}
  self.scroll_y = 0
  core.redraw = true
end
function SQLInfoView:draw()
  self:draw_background(style.background)
  local P = palette()
  local x0, y0, w0, h0 = self.position.x, self.position.y, self.size.x, self.size.y
  local bar_h = math.floor(36 * SCALE)
  renderer.draw_rect(x0, y0, w0, bar_h, P.bg2)
  renderer.draw_rect(x0, y0 + bar_h - 1, w0, 1, P.div)
  common.draw_text(style.font, P.acc, self.name, "left", x0 + 10 * SCALE, y0, 260, bar_h)
  self.btns = {}
  local bx = x0 + w0 - 8 * SCALE
  for _, act in ipairs(self.top_actions) do
    local w = style.font:get_width(act.label) + 16 * SCALE
    bx = bx - w
    self.btns[act.id] = { rect = draw_btn(bx, y0 + 5 * SCALE, act.label, P.bg3, P.txt, false), fn = act.fn }
    bx = bx - 6 * SCALE
  end
  local lh = math.floor((style.code_font or style.font):get_height() + 6 * SCALE)
  local sy = y0 + bar_h + 6 * SCALE - self.scroll_y
  core.push_clip_rect(x0, y0 + bar_h, w0, h0 - bar_h)
  for i, ln in ipairs(self.lines) do
    local txt = (type(ln) == "table") and ln.text or tostring(ln)
    local col = (type(ln) == "table" and ln.color) or P.txt
    if sy + lh >= y0 + bar_h and sy <= y0 + h0 then
      common.draw_text(style.code_font or style.font, col, txt, "left", x0 + 12 * SCALE, sy, w0 - 24 * SCALE, lh)
    end
    sy = sy + lh
  end
  core.pop_clip_rect()
end
local function y0_or(self, bar_h) return self.position.y + bar_h end
function SQLInfoView:on_mouse_pressed(button, x, y, clicks)
  if button == "left" then
    for _, b in pairs(self.btns) do
      if pt_in(b.rect, x, y) then b.fn(); return true end
    end
    local bar_h = math.floor(36 * SCALE)
    if self.on_row and y >= y0_or(self, bar_h) then
      local lh = math.floor((style.code_font or style.font):get_height() + 6 * SCALE)
      local idx = math.floor((y - (self.position.y + bar_h + 6 * SCALE) + self.scroll_y) / lh) + 1
      if idx >= 1 and idx <= #self.row_data and self.row_data[idx] ~= nil then
        self.on_row(self.row_data[idx], idx)
        return true
      end
    end
  end
  return SQLInfoView.super.on_mouse_pressed(self, button, x, y, clicks)
end
function SQLInfoView:on_mouse_wheel(y)
  self.scroll_y = math.max(0, self.scroll_y - y * 48)
  core.redraw = true
  return true
end

-- ============================================================================
-- Sidebar Explorer View
-- ============================================================================

local SQLStudioSidebar = View:extend()

function SQLStudioSidebar:new()
  SQLStudioSidebar.super.new(self)
  self.name = "SQL Studio"
  self.scrollable = false
  self.visible = false
  self.target_size = config.plugins.sql_studio.view_width * SCALE
  self.size.x = 0
  self.scroll_y = 0
  self.btns = {}
  self.row_hits = {}
end

function SQLStudioSidebar:get_name() return "SQL Studio" end

function SQLStudioSidebar:update()
  SQLStudioSidebar.super.update(self)
  local target = self.visible and (config.plugins.sql_studio.view_width * SCALE) or 0
  self:move_towards(self.size, "x", target)
end

function SQLStudioSidebar:draw()
  if not self.visible and self.size.x < 2 then return end
  local P = palette()
  local x0, y0, w0, h0 = self.position.x, self.position.y, self.size.x, self.size.y
  self:draw_background(P.bg2)
  core.push_clip_rect(x0, y0, w0, h0)

  -- Title bar
  local hdr_h = math.floor(34 * SCALE)
  renderer.draw_rect(x0, y0, w0, hdr_h, P.bg3)
  common.draw_text(style.font, P.acc, "SQL Studio", "left", x0 + 10 * SCALE, y0, w0 - 20, hdr_h)

  -- Toolbar row
  self.btns = {}
  local bx = x0 + 6 * SCALE
  local by = y0 + hdr_h + 6 * SCALE
  for _, spec in ipairs({
    { "add", "+Conn" }, { "er", "ER" }, { "pad", "SQL" },
    { "hist", "Hist" }, { "idb", "IDB" }, { "diff", "Diff" },
  }) do
    local r = draw_btn(bx, by, spec[2], P.bg3, P.txt, false)
    self.btns[spec[1]] = r
    bx = r.x + r.w + 4 * SCALE
  end

  -- Tx bar
  local ty = by + math.floor(30 * SCALE)
  local tx_info = store.active_conn_id and store.connected[store.active_conn_id]
  local tx_lbl = tx_info and (tx_info.in_tx and "TX: OPEN" or (tx_info.auto_commit and "AUTO" or "MANUAL")) or "No DB"
  common.draw_text(style.font, (tx_info and tx_info.in_tx) and P.warn or P.dim, tx_lbl, "left", x0 + 8 * SCALE, ty, 80, 22 * SCALE)
  local tbx = x0 + 82 * SCALE
  for _, spec in ipairs({ { "begin", "BGN" }, { "commit", "CMT" }, { "rollback", "RBK" }, { "refresh", "Ref" } }) do
    local r = draw_btn(tbx, ty - 2 * SCALE, spec[2], P.bg3, P.txt, false)
    self.btns[spec[1]] = r
    tbx = r.x + r.w + 3 * SCALE
  end

  -- Practice Sandbox quick bar (flexible engine switcher + exercises + reset)
  local list_y = ty + math.floor(28 * SCALE)
  local prac_conn = find_conn(PRACTICE_ID)
  if prac_conn then
    local py = list_y
    renderer.draw_rect(x0, py - 2, w0, 26 * SCALE, col_alpha(P.acc, 24))
    renderer.draw_rect(x0, py - 2, w0, 1, P.div)
    local eng_lbl = ((prac_conn.engine or "sqlite"):upper()) .. " ▾"
    local r0 = draw_btn(x0 + 6 * SCALE, py + 1 * SCALE, eng_lbl, P.bg3, P.acc, false)
    self.btns["practice_engine"] = r0
    local r1 = draw_btn(r0.x + r0.w + 4 * SCALE, py + 1 * SCALE, "Practice", P.bg3, P.good, false)
    self.btns["practice_pad"] = r1
    local r2 = draw_btn(r1.x + r1.w + 4 * SCALE, py + 1 * SCALE, "Reset", P.bg3, P.warn, false)
    self.btns["practice_reset"] = r2
    list_y = py + math.floor(28 * SCALE)
  end

  -- Connections + Schema Tree
  renderer.draw_rect(x0, list_y - 2, w0, 1, P.div)
  local lh = math.floor(style.font:get_height() + 7 * SCALE)
  local cy = list_y + 4 * SCALE - self.scroll_y
  self.row_hits = {}

  local function push_row(label, color, indent, payload, right_txt)
    if cy + lh >= list_y and cy <= y0 + h0 - 26 * SCALE then
      local is_sel = (payload and payload.kind == "table" and payload.name == store.selected_table)
      if is_sel then renderer.draw_rect(x0, cy, w0, lh, P.sel_bg) end
      common.draw_text(style.font, color, label, "left", x0 + (8 + indent * 14) * SCALE, cy, w0 - (16 + indent * 14) * SCALE, lh)
      if right_txt then
        common.draw_text(style.font, P.dim, right_txt, "right", x0, cy, w0 - 8 * SCALE, lh)
      end
      self.row_hits[#self.row_hits + 1] = { y = cy, h = lh, payload = payload }
    end
    cy = cy + lh
  end

  if #store.connections == 0 then
    push_row("No connections yet.", P.dim, 0)
    push_row("Click +Conn to add SQLite,", P.dim, 0)
    push_row("Postgres, MySQL, DuckDB...", P.dim, 0)
  else
    for _, c in ipairs(store.connections) do
      local is_on = store.connected[c.id] ~= nil
      local is_act = (store.active_conn_id == c.id)
      local tag = (c.engine or "sql"):upper()
      local prefix = is_on and "● " or "○ "
      push_row(prefix .. (c.name or c.id), is_act and P.acc or P.txt, 0, { kind = "conn", id = c.id }, tag)
      local sc = store.schemas[c.id]
      if sc and store.expanded["conn:" .. c.id] then
        local tables = sc.tables or {}
        push_row(string.format("Tables (%d)", #tables), P.dim, 1, { kind = "toggle", key = "tbls:" .. c.id })
        if store.expanded["tbls:" .. c.id] ~= false then
          for _, t in ipairs(tables) do
            local rc = (config.plugins.sql_studio.show_row_counts and t.row_count ~= nil) and tostring(t.row_count) or nil
            local nm = t.name .. (t.is_junction and " ⇄" or "")
            push_row(nm, t.is_junction and P.junc or P.txt, 2, { kind = "table", conn_id = c.id, name = t.name, tbl = t }, rc)
          end
        end
        if sc.views and #sc.views > 0 then
          push_row(string.format("Views (%d)", #sc.views), P.dim, 1, { kind = "toggle", key = "views:" .. c.id })
          if store.expanded["views:" .. c.id] then
            for _, v in ipairs(sc.views) do
              push_row(v, P.dim, 2, { kind = "view", conn_id = c.id, name = v })
            end
          end
        end
        if sc.indexes and #sc.indexes > 0 then
          push_row(string.format("Indexes (%d)", #sc.indexes), P.dim, 1, { kind = "toggle", key = "idxs:" .. c.id })
          if store.expanded["idxs:" .. c.id] then
            for _, ix in ipairs(sc.indexes) do
              push_row(ix.name, P.dim, 2)
            end
          end
        end
      end
    end
  end

  -- Bottom quick-action strip for selected table
  local fy = y0 + h0 - math.floor(28 * SCALE)
  renderer.draw_rect(x0, fy, w0, 28 * SCALE, P.bg3)
  renderer.draw_rect(x0, fy, w0, 1, P.div)
  local fx = x0 + 6 * SCALE
  for _, spec in ipairs({ { "rows", "Rows" }, { "join", "JOIN" }, { "ddl", "DDL" }, { "fmt", "Fmt" }, { "exp", "Plan" } }) do
    local r = draw_btn(fx, fy + 3 * SCALE, spec[2], P.bg2, P.txt, false)
    self.btns[spec[1]] = r
    fx = r.x + r.w + 4 * SCALE
  end

  renderer.draw_rect(x0 + w0 - 1, y0, 1, h0, P.div)
  core.pop_clip_rect()
end

function SQLStudioSidebar:on_mouse_pressed(button, x, y, clicks)
  if button ~= "left" then return SQLStudioSidebar.super.on_mouse_pressed(self, button, x, y, clicks) end
  for id, r in pairs(self.btns) do
    if pt_in(r, x, y) then
      if id == "add" then command.perform("sql-studio:new-connection")
      elseif id == "er" then command.perform("sql-studio:open-er-diagram")
      elseif id == "pad" then command.perform("sql-studio:new-scratchpad")
      elseif id == "hist" then command.perform("sql-studio:open-history")
      elseif id == "idb" then command.perform("sql-studio:open-indexeddb")
      elseif id == "diff" then command.perform("sql-studio:schema-diff")
      elseif id == "begin" then command.perform("sql-studio:tx-begin")
      elseif id == "commit" then command.perform("sql-studio:tx-commit")
      elseif id == "rollback" then command.perform("sql-studio:tx-rollback")
      elseif id == "refresh" then command.perform("sql-studio:refresh-schema")
      elseif id == "rows" then command.perform("sql-studio:preview-table")
      elseif id == "join" then command.perform("sql-studio:copy-join")
      elseif id == "ddl" then command.perform("sql-studio:show-ddl")
      elseif id == "fmt" then command.perform("sql-studio:format-sql")
      elseif id == "exp" then command.perform("sql-studio:explain-query")
      elseif id == "practice_engine" then command.perform("sql-studio:switch-sandbox-engine")
      elseif id == "practice_pad" then command.perform("sql-studio:practice-scratchpad")
      elseif id == "practice_reset" then command.perform("sql-studio:reset-practice-db")
      end
      return true
    end
  end
  for _, h in ipairs(self.row_hits) do
    if y >= h.y and y <= h.y + h.h and h.payload then
      local p = h.payload
      if p.kind == "conn" then
        store.active_conn_id = p.id
        if store.connected[p.id] then
          store.expanded["conn:" .. p.id] = not store.expanded["conn:" .. p.id]
        else
          command.perform("sql-studio:connect-active")
        end
      elseif p.kind == "toggle" then
        store.expanded[p.key] = (store.expanded[p.key] == false)
      elseif p.kind == "table" then
        store.active_conn_id = p.conn_id
        store.selected_table = p.name
        command.perform("sql-studio:preview-table")
      elseif p.kind == "view" then
        store.active_conn_id = p.conn_id
        store.selected_table = p.name
        command.perform("sql-studio:preview-table")
      end
      core.redraw = true
      return true
    end
  end
  return SQLStudioSidebar.super.on_mouse_pressed(self, button, x, y, clicks)
end

function SQLStudioSidebar:on_mouse_wheel(y)
  self.scroll_y = math.max(0, self.scroll_y - y * 36)
  core.redraw = true
  return true
end

-- Instantiate views
sidebar_view = SQLStudioSidebar()
er_view      = SQLERView()
results_view = SQLResultsView()
explain_view = SQLInfoView("SQL Explain Plan")
history_view = SQLInfoView("SQL Query History")
idb_view     = SQLInfoView("IndexedDB Inspector")
diff_view    = SQLInfoView("SQL Schema Diff")

history_view.on_row = function(item)
  if item and item.sql then
    copy_to_clipboard(item.sql, "SQL query")
    store.last_sql = item.sql
  end
end

idb_view.on_row = function(st)
  if st and st.readable_offline then
    send_req({ action = "indexeddb_inspect", path = st.path }, function(res)
      if res.ok then
        local lines = {
          { text = "Database: " .. tostring(res.database), color = palette().acc },
          { text = "Path: " .. tostring(res.path), color = palette().dim },
          "",
        }
        for _, os_item in ipairs(res.stores or {}) do
          lines[#lines + 1] = string.format("  • %s  (keyPath=%s, rows=%d)", os_item.name, tostring(os_item.key_path or "out-of-line"), os_item.row_count or 0)
        end
        idb_view:set_items(lines, {}, { { id = "back", label = "Back", fn = function() command.perform("sql-studio:open-indexeddb") end } })
      else
        core.warn("[SQL Studio] IndexedDB inspect error: %s", tostring(res.error))
      end
    end)
  elseif st then
    core.log("[SQL Studio] %s", tostring(st.note or "Chromium LevelDB requires DevTools CDP."))
  end
end

-- Attach sidebar to Lite XL left/sidebar node cleanly
local function ensure_sidebar_attached()
  local get_sb = rawget(_G, "get_sidebar_node")
  local node = (get_sb and get_sb()) or core.root_view:get_active_node_default()
  if not node then return end
  for _, v in ipairs(node.views) do
    if v == sidebar_view then return node end
  end
  node:add_view(sidebar_view)
  return node
end

-- ============================================================================
-- Query Execution Helper (Safe-Mode Guard + Timing + Notifications)
-- ============================================================================

local load_schema

local function execute_sql(conn_id, sql, source_table, force_unsafe)
  if not conn_id or not store.connected[conn_id] then
    core.warn("[SQL Studio] Connect to a database first.")
    return
  end
  if not sql or sql:match("^%s*$") then return end
  store.last_sql = sql
  local t0 = system.get_time()
  send_req({
    action = "query",
    conn_id = conn_id,
    sql = sql,
    max_rows = tonumber(config.plugins.sql_studio.page_size) or 100,
    safe_mode = config.plugins.sql_studio.safe_mode ~= false,
    force_unsafe = force_unsafe == true,
  }, function(res)
    local elapsed_s = system.get_time() - t0
    if not res.ok then
      if res.blocked_safety then
        show_nag("Safe-Mode Guard", tostring(res.error) .. "\n\nRun anyway?", {
          { text = "Run Anyway", default_yes = false },
          { text = "Cancel", default_no = true },
        }, function(opt)
          if opt.text == "Run Anyway" then execute_sql(conn_id, sql, source_table, true) end
        end)
        return
      end
      add_history(conn_id, sql, false, elapsed_s * 1000, 0, res.error)
      core.warn("[SQL Studio] %s", tostring(res.error))
      notify_sql("SQL Query Failed", tostring(res.error):sub(1, 140), "error", elapsed_s)
      return
    end
    local info = store.connected[conn_id]
    if info then
      info.in_tx = res.in_tx
      info.auto_commit = res.auto_commit
      if res.active_db and res.active_db ~= "" and res.active_db ~= info.database then
        info.database = res.active_db
      end
    end
    local r0 = res.results and res.results[1]
    add_history(conn_id, sql, true, r0 and r0.elapsed_ms or (elapsed_s * 1000), r0 and r0.row_count or 0, nil)
    results_view:set_results(conn_id, res.results, source_table)
    open_or_focus_view(results_view)
    -- Auto-refresh sidebar explorer, row counts, ER diagram & SQL autocomplete after DDL/DML/USE
    if res.schema_changed or res.data_changed then
      load_schema(conn_id)
      if res.schema_changed then
        core.log("[SQL Studio] Schema updated (%d statement(s)).", #(res.results or {}))
      end
    end
    if elapsed_s >= 5 then
      notify_sql("SQL Query Complete", string.format("%d result(s) in %.1fs", #(res.results or {}), elapsed_s), "success", elapsed_s)
    end
  end)
end

load_schema = function(conn_id, cb)
  send_req({
    action = "get_schema",
    conn_id = conn_id,
    include_counts = config.plugins.sql_studio.show_row_counts ~= false,
    include_inferred = config.plugins.sql_studio.show_inferred_fks ~= false,
  }, function(res)
    if res.ok and res.schema then
      local prev = store.schemas[conn_id]
      store.schemas[conn_id] = res.schema
      store.expanded["conn:" .. conn_id] = true
      if store.expanded["tbls:" .. conn_id] == nil then store.expanded["tbls:" .. conn_id] = true end
      -- Auto-expand Views / Indexes sections when new ones are created
      if prev and #(res.schema.views or {}) > #(prev.views or {}) then
        store.expanded["views:" .. conn_id] = true
      end
      if prev and #(res.schema.indexes or {}) > #(prev.indexes or {}) then
        store.expanded["idxs:" .. conn_id] = true
      end
      -- Keep an open ER diagram in sync live when schema changes
      if er_view and er_view.conn_id == conn_id and er_view.set_graph then
        er_view:set_graph(conn_id, res.schema)
      end
      update_sql_autocomplete(res.schema)
      if cb then cb(res.schema) end
    else
      core.warn("[SQL Studio] Schema load failed: %s", tostring(res.error))
    end
    core.redraw = true
  end)
end

local function get_active_sql_text()
  local av = core.active_view
  if av and av.doc and av:is(DocView) then
    if av.doc:has_selection() then
      return av.doc:get_text(av.doc:get_selection())
    end
    return table.concat(av.doc.lines)
  end
  return store.last_sql or ""
end

-- ============================================================================
-- Commands & Keybindings
-- ============================================================================

command.add(nil, {
  ["sql-studio:toggle"] = function()
    local node = ensure_sidebar_attached()
    sidebar_view.visible = not sidebar_view.visible
    if sidebar_view.visible then
      if node then
        node:set_active_view(sidebar_view)
        core.set_active_view(sidebar_view)
      end
      -- Auto-connect built-in Practice Sandbox when opening SQL Studio with nothing connected
      if next(store.connected) == nil then
        local prac = ensure_practice_connection()
        if prac then
          store.active_conn_id = prac.id
          command.perform("sql-studio:connect-active")
        end
      end
    end
    core.redraw = true
  end,

  ["sql-studio:new-connection"] = function()
    core.command_view:enter("Connection URI or SQLite file path (e.g. postgres://..., C:\\db.sqlite)", {
      submit = function(uri)
        if not uri or uri == "" then return end
        local def_name = uri:match("([^/\\]+)$") or "Database"
        core.command_view:enter("Connection name", {
          text = def_name,
          submit = function(name)
            local id = "sql_" .. tostring(os.time()) .. "_" .. tostring(math.random(100, 999))
            local eng = "sqlite"
            local low = uri:lower()
            if low:match("^postgres") then eng = "postgres"
            elseif low:match("^mysql") or low:match("^mariadb") then eng = "mysql"
            elseif low:match("^duckdb") or low:match("%.duckdb$") then eng = "duckdb"
            elseif low:match("^mssql") or low:match("^sqlserver") then eng = "mssql"
            end
            table.insert(store.connections, { id = id, name = (name ~= "" and name or def_name), engine = eng, uri = uri })
            save_connections()
            store.active_conn_id = id
            command.perform("sql-studio:connect-active")
          end
        })
      end
    })
  end,

  ["sql-studio:connect-active"] = function()
    local cid = store.active_conn_id
    local c = cid and find_conn(cid)
    if not c then core.warn("[SQL Studio] No connection selected."); return end
    local function do_connect()
      send_req({ action = "connect", conn_id = cid, config = c }, function(res)
        if not res.ok then
          core.warn("[SQL Studio] Connect failed: %s", tostring(res.error))
          return
        end
        store.connected[cid] = {
          engine = res.engine, version = res.version, latency_ms = res.latency_ms,
          in_tx = false, auto_commit = res.auto_commit,
        }
        core.log("[SQL Studio] Connected to %s (%s, %.1f ms)", c.name or cid, res.version, res.latency_ms or 0)
        if config.plugins.sql_studio.auto_commit == false then
          send_req({ action = "set_autocommit", conn_id = cid, enabled = false })
          store.connected[cid].auto_commit = false
        end
        load_schema(cid)
      end)
    end
    local eng = (c.engine or "sqlite"):lower()
    local meta = PRACTICE_ENGINES[eng]
    if c.is_practice and meta and meta.kind == "container" then
      core.log("[SQL Studio] Ensuring %s sandbox container is running on port %d...", meta.label, meta.port)
      send_req({ action = "start_sandbox_container", engine = eng }, function(sr)
        if not sr.ok then
          core.warn("[SQL Studio] %s sandbox unavailable: %s", meta.label, tostring(sr.error))
          return
        end
        send_req({ action = "seed_sandbox", engine = eng, config = c, reset = false }, function(seed_r)
          if not seed_r.ok then
            core.warn("[SQL Studio] %s sandbox seed failed: %s", meta.label, tostring(seed_r.error))
            return
          end
          do_connect()
        end)
      end)
    else
      do_connect()
    end
  end,

  ["sql-studio:refresh-schema"] = function()
    if store.active_conn_id and store.connected[store.active_conn_id] then
      load_schema(store.active_conn_id)
    end
  end,

  ["sql-studio:open-er-diagram"] = function()
    local cid = store.active_conn_id
    if not cid or not store.connected[cid] then
      core.warn("[SQL Studio] Connect to a database first.")
      return
    end
    send_req({
      action = "get_er_graph",
      conn_id = cid,
      include_counts = config.plugins.sql_studio.show_row_counts ~= false,
      include_inferred = config.plugins.sql_studio.show_inferred_fks ~= false,
    }, function(res)
      if res.ok and res.graph then
        store.schemas[cid] = res.graph
        er_view:set_graph(cid, res.graph)
        open_or_focus_view(er_view)
      else
        core.warn("[SQL Studio] ER Diagram failed: %s", tostring(res.error))
      end
    end)
  end,

  ["sql-studio:preview-table"] = function()
    local cid = store.active_conn_id
    local tbl = store.selected_table
    if not cid or not tbl then return end
    local eng = (store.connected[cid] and store.connected[cid].engine) or "sqlite"
    local q = (eng == "mysql") and ("`" .. tbl .. "`") or ('"' .. tbl .. '"')
    local lim = tonumber(config.plugins.sql_studio.page_size) or 100
    execute_sql(cid, string.format("SELECT * FROM %s LIMIT %d;", q, lim), tbl, false)
  end,

  ["sql-studio:copy-join"] = function()
    if not store.active_conn_id or not store.selected_table then return end
    send_req({ action = "generate_join", conn_id = store.active_conn_id, table = store.selected_table, include_inferred = config.plugins.sql_studio.show_inferred_fks ~= false }, function(res)
      if res.ok and res.sql then copy_to_clipboard(res.sql, "JOIN SQL") end
    end)
  end,

  ["sql-studio:show-ddl"] = function()
    local cid = store.active_conn_id
    local sc = cid and store.schemas[cid]
    if not sc or not store.selected_table then return end
    for _, t in ipairs(sc.tables or {}) do
      if t.name == store.selected_table then
        local doc = Doc()
        doc._sql_studio_scratchpad = true
        doc._sql_studio_tab_title = "DDL: " .. tostring(t.name)
        local ok_syn, syn = pcall(require, "core.syntax")
        if ok_syn and syn and syn.get then
          local s = syn.get("query.sql")
          if s then doc.syntax = s end
        end
        doc:insert(1, 1, (t.ddl and t.ddl ~= "") and t.ddl or ("-- DDL unavailable for " .. t.name))
        doc:clean()
        core.root_view:open_doc(doc)
        return
      end
    end
  end,

  ["sql-studio:new-scratchpad"] = function()
    local doc = core.open_doc()
    doc._sql_studio_scratchpad = true
    doc._sql_studio_tab_title = "SQL Scratchpad"
    local ok_syn, syn = pcall(require, "core.syntax")
    if ok_syn and syn and syn.get then
      local s = syn.get("query.sql")
      if s then doc.syntax = s end
    end
    doc.lines = { "-- SQL Studio Scratchpad (Click 'Run' button in top-right corner)\n", "SELECT 1;\n" }
    doc:clean()
    doc:set_selection(2, 1, 2, 1)
    core.root_view:open_doc(doc)
  end,

  ["sql-studio:practice-scratchpad"] = function()
    local prac = ensure_practice_connection()
    local eng = (prac and prac.engine) or config.plugins.sql_studio.practice_engine or "sqlite"
    if prac then
      store.active_conn_id = prac.id
      if not store.connected[prac.id] then
        command.perform("sql-studio:connect-active")
      end
    end
    local doc = core.open_doc()
    doc._sql_studio_scratchpad = true
    doc._sql_studio_tab_title = "Practice SQL (" .. eng:upper() .. ")"
    local ok_syn, syn = pcall(require, "core.syntax")
    if ok_syn and syn and syn.get then
      local s = syn.get("query.sql")
      if s then doc.syntax = s end
    end
    doc.lines = {}
    for l in (get_practice_exercises(eng) .. "\n"):gmatch("(.-)\n") do
      doc.lines[#doc.lines + 1] = l .. "\n"
    end
    doc:clean()
    doc:set_selection(11, 1, 11, 1)
    core.root_view:open_doc(doc)
  end,

  ["sql-studio:switch-sandbox-engine"] = function()
    local choices = { "sqlite", "duckdb", "postgres", "mysql", "mssql" }
    local labels = {}
    for _, e in ipairs(choices) do
      local m = PRACTICE_ENGINES[e]
      labels[#labels + 1] = string.format("%s — %s (%s)", e, m.label, m.kind == "embedded" and "embedded, instant" or ("Podman/Docker :" .. tostring(m.port)))
    end
    core.command_view:enter("Switch Practice Sandbox Engine", {
      suggest = function(text) return common.fuzzy_match(labels, text) end,
      submit = function(pick)
        local eng = (pick or ""):match("^(%a+)")
        if not eng or not PRACTICE_ENGINES[eng] then return end
        local meta = PRACTICE_ENGINES[eng]
        config.plugins.sql_studio.practice_engine = eng
        local entry = build_practice_entry(eng)
        -- Update stored connection entry cleanly
        local replaced = false
        for i, c in ipairs(store.connections) do
          if c.id == PRACTICE_ID or c.is_practice then
            store.connections[i] = entry; replaced = true; break
          end
        end
        if not replaced then table.insert(store.connections, 1, entry) end
        save_connections()
        store.active_conn_id = PRACTICE_ID
        send_req({ action = "disconnect", conn_id = PRACTICE_ID }, function()
          store.connected[PRACTICE_ID] = nil
          store.schemas[PRACTICE_ID] = nil
          if meta.kind == "container" then
            core.log("[SQL Studio] Starting %s sandbox container on port %d...", meta.label, meta.port)
            send_req({ action = "start_sandbox_container", engine = eng }, function(sr)
              if not sr.ok then
                core.warn("[SQL Studio] %s sandbox unavailable: %s", meta.label, tostring(sr.error))
                return
              end
              send_req({ action = "seed_sandbox", engine = eng, config = entry, reset = false }, function(seed_r)
                if not seed_r.ok then
                  core.warn("[SQL Studio] %s seed failed: %s", meta.label, tostring(seed_r.error))
                  return
                end
                command.perform("sql-studio:connect-active")
              end)
            end)
          else
            send_req({ action = "seed_sandbox", engine = eng, config = entry, reset = false }, function(seed_r)
              if not seed_r.ok then
                core.warn("[SQL Studio] %s sandbox unavailable: %s", meta.label, tostring(seed_r.error))
                return
              end
              command.perform("sql-studio:connect-active")
            end)
          end
        end)
      end
    })
  end,

  ["sql-studio:sandbox-status"] = function()
    send_req({ action = "sandbox_status" }, function(res)
      if not res.ok then core.warn("[SQL Studio] Status failed: %s", tostring(res.error)); return end
      local rt = res.runtime or {}
      local lines = {
        { text = "Container Runtime: " .. (rt.tool and (rt.tool .. (rt.running and " (running)" or " (stopped)")) or "not installed"), color = rt.running and palette().good or palette().warn },
      }
      if rt.hint then lines[#lines + 1] = { text = "Tip: " .. rt.hint, color = palette().dim } end
      lines[#lines + 1] = ""
      for _, e in ipairs({ "sqlite", "duckdb", "postgres", "mysql", "mssql" }) do
        local info = res.engines and res.engines[e]
        if info then
          local drv = info.driver_installed and "driver OK" or ("pip install " .. tostring(info.pip))
          local extra = (info.kind == "embedded") and (info.exists and "ready" or "auto-creates") or ("port " .. tostring(info.port) .. " (" .. (info.listening and "listening" or tostring(info.container_state)) .. ")")
          lines[#lines + 1] = { text = string.format("%-9s %-18s [%s] %s", e, info.label, drv, extra), color = info.driver_installed and palette().txt or palette().warn }
        end
      end
      explain_view:set_items(lines, {}, {})
      open_or_focus_view(explain_view)
    end)
  end,

  ["sql-studio:stop-sandbox-container"] = function()
    send_req({ action = "stop_sandbox_container" }, function(res)
      if not res.ok then core.warn("[SQL Studio] Stop failed: %s", tostring(res.error)); return end
      local stopped = res.stopped or {}
      if #stopped > 0 then
        core.log("[SQL Studio] Stopped sandbox container(s): %s", table.concat(stopped, ", "))
      else
        core.log("[SQL Studio] No running sandbox containers found.")
      end
    end)
  end,

  ["sql-studio:reset-practice-db"] = function()
    local prac = ensure_practice_connection()
    local eng = (prac and prac.engine) or config.plugins.sql_studio.practice_engine or "sqlite"
    show_nag(
      "Reset Practice Sandbox (" .. eng:upper() .. ")",
      "Reset the " .. eng:upper() .. " Practice Sandbox back to fresh sample tables and data? Your practice edits in this sandbox will be replaced.",
      {
        { text = "Reset", default_yes = false },
        { text = "Cancel", default_no = true },
      },
      function(item)
        if not item or item.text ~= "Reset" then return end
        send_req({ action = "disconnect", conn_id = PRACTICE_ID }, function()
          store.connected[PRACTICE_ID] = nil
          store.schemas[PRACTICE_ID] = nil
          send_req({ action = "seed_sandbox", engine = eng, config = prac or build_practice_entry(eng), reset = true }, function(res)
            if not res.ok then
              core.warn("[SQL Studio] Practice reset failed: %s", tostring(res.error))
              return
            end
            ensure_practice_connection()
            store.active_conn_id = PRACTICE_ID
            core.log("[SQL Studio] %s Practice Sandbox reset (%s tables, %s rows).", eng:upper(), tostring(res.tables or "?"), tostring(res.rows or "?"))
            command.perform("sql-studio:connect-active")
          end)
        end)
      end
    )
  end,

  ["sql-studio:run-query"] = function()
    execute_sql(store.active_conn_id, get_active_sql_text(), nil, false)
  end,

  ["sql-studio:format-sql"] = function()
    local av = core.active_view
    if not (av and av.doc and av:is(DocView)) then return end
    local has_sel = av.doc:has_selection()
    local sql = has_sel and av.doc:get_text(av.doc:get_selection()) or table.concat(av.doc.lines)
    send_req({ action = "format_sql", sql = sql }, function(res)
      if res.ok and res.sql then
        if has_sel then
          local l1, c1, l2, c2 = av.doc:get_selection(true)
          av.doc:remove(l1, c1, l2, c2)
          av.doc:insert(l1, c1, res.sql)
        else
          av.doc:remove(1, 1, #av.doc.lines, #av.doc.lines[#av.doc.lines] + 1)
          av.doc:insert(1, 1, res.sql)
        end
        core.log("[SQL Studio] Formatted SQL.")
      end
    end)
  end,

  ["sql-studio:explain-query"] = function()
    local cid = store.active_conn_id
    if not cid or not store.connected[cid] then core.warn("[SQL Studio] Connect first."); return end
    local sql = get_active_sql_text()
    local stripped = (sql or ""):gsub("%-%-[^\n]*", ""):gsub("/%*.-%*/", ""):gsub("%s+", "")
    if stripped == "" then
      core.warn("[SQL Studio] Select or enter a SQL query to explain first.")
      return
    end
    send_req({ action = "explain", conn_id = cid, sql = sql }, function(res)
      if not res.ok then core.warn("[SQL Studio] Explain failed: %s", tostring(res.error)); return end
      local lines = { { text = "Query Plan (" .. tostring(res.elapsed_ms or 0) .. " ms):", color = palette().acc }, "" }
      for _, w in ipairs(res.warnings or {}) do
        lines[#lines + 1] = { text = "⚠ " .. w, color = palette().warn }
      end
      if res.warnings and #res.warnings > 0 then lines[#lines + 1] = "" end
      for _, pl in ipairs(res.plan_lines or {}) do lines[#lines + 1] = pl end
      explain_view:set_items(lines, {}, {})
      open_or_focus_view(explain_view)
    end)
  end,

  ["sql-studio:tx-begin"] = function()
    if store.active_conn_id then send_req({ action = "begin", conn_id = store.active_conn_id }, function(r) if r.ok and store.connected[store.active_conn_id] then store.connected[store.active_conn_id].in_tx = r.in_tx; core.log("[SQL Studio] Transaction STARTED.") end end) end
  end,
  ["sql-studio:tx-commit"] = function()
    if store.active_conn_id then send_req({ action = "commit", conn_id = store.active_conn_id }, function(r) if r.ok and store.connected[store.active_conn_id] then store.connected[store.active_conn_id].in_tx = r.in_tx; core.log("[SQL Studio] Transaction COMMITTED.") end end) end
  end,
  ["sql-studio:tx-rollback"] = function()
    if store.active_conn_id then send_req({ action = "rollback", conn_id = store.active_conn_id }, function(r) if r.ok and store.connected[store.active_conn_id] then store.connected[store.active_conn_id].in_tx = r.in_tx; core.log("[SQL Studio] Transaction ROLLED BACK.") end end) end
  end,

  ["sql-studio:open-history"] = function()
    local lines, data = {}, {}
    for _, h in ipairs(store.history) do
      local status = h.ok and "OK" or "ERR"
      local txt = string.format("[%s] %s  %.1fms  %d rows  |  %s", h.ts, status, h.elapsed_ms or 0, h.rows or 0, (h.sql or ""):gsub("[\r\n]+", " "):sub(1, 90))
      lines[#lines + 1] = { text = txt, color = h.ok and palette().txt or palette().err }
      data[#data + 1] = h
    end
    if #lines == 0 then lines[1] = { text = "No query history yet.", color = palette().dim } end
    history_view:set_items(lines, data, {
      { id = "clear", label = "Clear", fn = function() store.history = {}; save_history(); command.perform("sql-studio:open-history") end }
    })
    open_or_focus_view(history_view)
  end,

  ["sql-studio:open-indexeddb"] = function()
    send_req({ action = "indexeddb_discover" }, function(res)
      if not res.ok then core.warn("[SQL Studio] IndexedDB scan failed: %s", tostring(res.error)); return end
      local lines, data = {}, {}
      for _, st in ipairs(res.stores or {}) do
        local mode = st.readable_offline and "SQLite (clickable)" or "LevelDB (CDP live)"
        local kb = math.floor((st.size_bytes or 0) / 1024)
        lines[#lines + 1] = {
          text = string.format("[%s/%s] %s — %s (%d KB)", st.browser, st.profile, st.origin, mode, kb),
          color = st.readable_offline and palette().good or palette().dim,
        }
        data[#data + 1] = st
      end
      if #lines == 0 then lines[1] = { text = "No local IndexedDB stores detected.", color = palette().dim } end
      idb_view:set_items(lines, data, { { id = "rescan", label = "Rescan", fn = function() command.perform("sql-studio:open-indexeddb") end } })
      open_or_focus_view(idb_view)
    end)
  end,

  ["sql-studio:schema-diff"] = function()
    local active = {}
    for cid, _ in pairs(store.connected) do active[#active + 1] = cid end
    if #active < 2 then
      core.warn("[SQL Studio] Connect at least 2 databases to run Schema Diff.")
      return
    end
    send_req({ action = "diff_schemas", conn_id_1 = active[1], conn_id_2 = active[2] }, function(res)
      if not res.ok then core.warn("[SQL Studio] Diff failed: %s", tostring(res.error)); return end
      local lines = {
        { text = "Added tables: " .. table.concat(res.added_tables or {}, ", "), color = palette().good },
        { text = "Removed tables: " .. table.concat(res.removed_tables or {}, ", "), color = palette().err },
        "",
        { text = "--- Generated Migration SQL ---", color = palette().acc },
      }
      for l in ((res.migration_sql or "") .. "\n"):gmatch("([^\n]*)\n") do
        lines[#lines + 1] = l
      end
      diff_view:set_items(lines, {}, {
        { id = "copy_mig", label = "Copy SQL", fn = function() copy_to_clipboard(res.migration_sql or "", "migration SQL") end }
      })
      open_or_focus_view(diff_view)
    end)
  end,
})

keymap.add {
  ["ctrl+enter"] = "sql-studio:run-query",
}

-- ============================================================================
-- Floating Editor Action Bar for SQL Files & Scratchpads (▶ Run | Plan | Fmt)
-- ============================================================================

local function is_sql_doc(doc)
  if not doc then return false end
  if doc._sql_studio_scratchpad then return true end
  local fn = (doc.filename or ""):lower()
  if fn:match("%.sql$") then return true end
  local syn_name = (doc.syntax and doc.syntax.name or ""):lower()
  if syn_name:find("sql", 1, true) then return true end
  return false
end

local function compute_sql_toolbar_layout(dv)
  local P = palette()
  local pad = math.floor(8 * SCALE)
  local gap = math.floor(5 * SCALE)
  local bh = math.floor(style.font:get_height() + 8 * SCALE)
  local bar_pad = math.floor(5 * SCALE)

  local conn = store.active_conn_id and find_conn(store.active_conn_id)
  local is_on = store.active_conn_id and store.connected[store.active_conn_id] ~= nil
  local db_label = conn and ((is_on and "● " or "○ ") .. (conn.name or conn.id)) or "No DB"

  local run_label = dv.doc:has_selection() and "▶ Run Selection" or "▶ Run"
  local specs = {
    { id = "run",  label = run_label, fg = P.good, bg = col_alpha(P.good, 34), cmd = "sql-studio:run-query" },
    { id = "plan", label = "Plan",    fg = P.txt,  bg = P.bg2,                 cmd = "sql-studio:explain-query" },
    { id = "fmt",  label = "Fmt",     fg = P.txt,  bg = P.bg2,                 cmd = "sql-studio:format-sql" },
  }

  local db_w = math.floor(style.font:get_width(db_label) + 12 * SCALE)
  local total_w = bar_pad * 2 + db_w + gap
  for i, s in ipairs(specs) do
    s.w = math.floor(style.font:get_width(s.label) + pad * 2)
    total_w = total_w + s.w + (i < #specs and gap or 0)
  end

  local bar_h = bh + bar_pad * 2
  local x0 = dv.position.x + dv.size.x - total_w - math.floor(18 * SCALE)
  local y0 = dv.position.y + math.floor(10 * SCALE)
  if x0 < dv.position.x + math.floor(48 * SCALE) then
    x0 = dv.position.x + math.floor(48 * SCALE)
  end

  local cx = x0 + bar_pad
  local by = y0 + bar_pad
  local btns = {}
  for _, s in ipairs(specs) do
    btns[#btns + 1] = {
      id = s.id, label = s.label, cmd = s.cmd, fg = s.fg, bg = s.bg,
      x = cx, y = by, w = s.w, h = bh,
    }
    cx = cx + s.w + gap
  end

  return {
    x = x0, y = y0, w = total_w, h = bar_h,
    db_label = db_label, db_x = cx + math.floor(4 * SCALE), db_y = by, db_w = db_w, db_h = bh,
    db_color = is_on and P.acc or P.dim,
    btns = btns,
  }
end

local orig_docview_draw = DocView.draw
function DocView:draw(...)
  orig_docview_draw(self, ...)
  if not is_sql_doc(self.doc) or self.size.x < 180 * SCALE or self.size.y < 80 * SCALE then
    self._sql_toolbar = nil
    return
  end
  local P = palette()
  local lay = compute_sql_toolbar_layout(self)
  self._sql_toolbar = lay

  core.push_clip_rect(self.position.x, self.position.y, self.size.x, self.size.y)
  renderer.draw_rect(lay.x, lay.y, lay.w, lay.h, col_alpha(P.bg3, 240))
  renderer.draw_rect(lay.x, lay.y, lay.w, 1, P.div)
  renderer.draw_rect(lay.x, lay.y + lay.h - 1, lay.w, 1, P.div)
  renderer.draw_rect(lay.x, lay.y, 1, lay.h, P.div)
  renderer.draw_rect(lay.x + lay.w - 1, lay.y, 1, lay.h, P.div)

  local hov = self._sql_toolbar_hover
  for _, b in ipairs(lay.btns) do
    local bg = (hov == b.id) and col_alpha(P.acc, 65) or b.bg
    renderer.draw_rect(b.x, b.y, b.w, b.h, bg)
    renderer.draw_rect(b.x, b.y, b.w, 1, P.div)
    renderer.draw_rect(b.x, b.y + b.h - 1, b.w, 1, P.div)
    common.draw_text(style.font, b.fg, b.label, "center", b.x, b.y, b.w, b.h)
  end
  common.draw_text(style.font, lay.db_color, lay.db_label, "left", lay.db_x, lay.db_y, lay.db_w, lay.db_h)
  core.pop_clip_rect()
end

local orig_docview_mouse_moved = DocView.on_mouse_moved
function DocView:on_mouse_moved(x, y, dx, dy)
  local lay = self._sql_toolbar
  if lay and is_sql_doc(self.doc) then
    local hov = nil
    for _, b in ipairs(lay.btns) do
      if pt_in(b, x, y) then hov = b.id; break end
    end
    if hov ~= self._sql_toolbar_hover then
      self._sql_toolbar_hover = hov
      core.redraw = true
    end
    if hov then
      self.cursor = "arrow"
      return
    end
  elseif self._sql_toolbar_hover then
    self._sql_toolbar_hover = nil
  end
  return orig_docview_mouse_moved(self, x, y, dx, dy)
end

local orig_docview_mouse_pressed = DocView.on_mouse_pressed
function DocView:on_mouse_pressed(button, x, y, clicks)
  local lay = self._sql_toolbar
  if button == "left" and lay and is_sql_doc(self.doc) and pt_in(lay, x, y) then
    for _, b in ipairs(lay.btns) do
      if pt_in(b, x, y) then
        core.set_active_view(self)
        command.perform(b.cmd)
        return true
      end
    end
    return true
  end
  return orig_docview_mouse_pressed(self, button, x, y, clicks)
end

-- Keep in-memory SQL scratchpads / practice / DDL tabs clean (no save prompt & no Ctrl+S crash)
local orig_doc_get_name = Doc.get_name
function Doc:get_name()
  if not self.filename and self._sql_studio_tab_title then
    return self._sql_studio_tab_title
  end
  return orig_doc_get_name(self)
end

local orig_doc_is_dirty = Doc.is_dirty
function Doc:is_dirty()
  if self._sql_studio_scratchpad and not self.filename then
    return false
  end
  return orig_doc_is_dirty(self)
end

local orig_doc_save = Doc.save
function Doc:save(filename, abs_filename)
  if self._sql_studio_scratchpad and not filename and not self.filename then
    core.log("[SQL Studio] Scratchpad is in-memory — click '▶ Run' to execute (use Save As to export a .sql file).")
    return
  end
  local res = orig_doc_save(self, filename, abs_filename)
  if filename and self.filename then
    self._sql_studio_scratchpad = nil
    self._sql_studio_tab_title = nil
  end
  return res
end

-- Clean bridge shutdown on exit
local orig_quit = core.quit
function core.quit(force)
  stop_bridge()
  return orig_quit(force)
end

return {
  sidebar = sidebar_view,
  er_view = er_view,
  results_view = results_view,
  store = store,
  bridge = bridge,
  execute_sql = execute_sql,
  ensure_practice_connection = ensure_practice_connection,
  build_practice_entry = build_practice_entry,
  get_practice_exercises = get_practice_exercises,
  is_sql_doc = is_sql_doc,
  PRACTICE_ENGINES = PRACTICE_ENGINES,
  PRACTICE_ID = PRACTICE_ID,
  PRACTICE_DB = PRACTICE_DB,
}
