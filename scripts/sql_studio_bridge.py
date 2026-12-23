#!/usr/bin/env python3
"""
SQL Studio Bridge for Lite XL
Lightweight persistent JSON-Lines (stdio) worker supporting:
  - SQLite (stdlib sqlite3 — ready out of the box)
  - PostgreSQL (psycopg2 — ready out of the box)
  - MySQL / MariaDB (optional pymysql)
  - DuckDB (optional duckdb)
  - SQL Server / MSSQL (optional pyodbc)
  - IndexedDB (Firefox SQLite offline read + Chromium profile discovery)

Beyond-CRUD capabilities:
  - Full schema introspection (tables, views, indexes, triggers, PK/FK/UQ/NOT NULL)
  - Rich ER relationship graph (declared + composite FKs, 1:1 / 1:N / N:M junction
    detection, heuristic inferred *_id links, JOIN SQL generator, Mermaid export)
  - Safe-mode classifier (DROP, TRUNCATE, DELETE/UPDATE without WHERE)
  - Multi-statement query runner w/ timing, pagination, and affected rows
  - Explicit transactions (BEGIN / COMMIT / ROLLBACK / auto-commit)
  - sqlparse SQL formatter
  - EXPLAIN / EXPLAIN QUERY PLAN analyzer
  - Inline row insert/update/delete via primary key
  - Export (CSV, JSON, JSONL, SQL INSERT dump, DDL dump) & Import (CSV, JSON)
  - Schema Diff & Migration SQL generator
"""

from __future__ import annotations

import csv
import datetime
import decimal
import io
import json
import os
import re
import sqlite3
import sys
import time
import urllib.parse
import uuid
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

try:
    import sqlparse  # type: ignore
    HAS_SQLPARSE = True
except Exception:
    sqlparse = None
    HAS_SQLPARSE = False

try:
    import psycopg2  # type: ignore
    import psycopg2.extras  # type: ignore
    HAS_PSYCOPG2 = True
except Exception:
    psycopg2 = None
    HAS_PSYCOPG2 = False

try:
    import pymysql  # type: ignore
    HAS_PYMYSQL = True
except Exception:
    pymysql = None
    HAS_PYMYSQL = False

try:
    import duckdb  # type: ignore
    HAS_DUCKDB = True
except Exception:
    duckdb = None
    HAS_DUCKDB = False

try:
    import pyodbc  # type: ignore
    HAS_PYODBC = True
except Exception:
    pyodbc = None
    HAS_PYODBC = False

DRIVER_HINTS = {
    "sqlite": ("Ready (Python stdlib sqlite3)", True, None),
    "postgres": ("Ready (psycopg2)" if HAS_PSYCOPG2 else "Missing psycopg2", HAS_PSYCOPG2, "pip install psycopg2-binary"),
    "mysql": ("Ready (pymysql)" if HAS_PYMYSQL else "Missing pymysql", HAS_PYMYSQL, "pip install pymysql"),
    "duckdb": ("Ready (duckdb)" if HAS_DUCKDB else "Missing duckdb", HAS_DUCKDB, "pip install duckdb"),
    "mssql": ("Ready (pyodbc)" if HAS_PYODBC else "Missing pyodbc", HAS_PYODBC, "pip install pyodbc"),
    "indexeddb": ("Ready (Profile inspector + Firefox SQLite)", True, None),
}


def json_default(obj: Any) -> Any:
    if isinstance(obj, (datetime.datetime, datetime.date, datetime.time)):
        return obj.isoformat()
    if isinstance(obj, decimal.Decimal):
        return float(obj)
    if isinstance(obj, (bytes, bytearray, memoryview)):
        b = bytes(obj)
        if len(b) <= 64:
            return f"<BLOB {len(b)}B: {b.hex()}>"
        return f"<BLOB {len(b)}B: {b[:32].hex()}...>"
    if isinstance(obj, uuid.UUID):
        return str(obj)
    if isinstance(obj, (set, frozenset)):
        return list(obj)
    return str(obj)


def expand_env(val: Any) -> Any:
    if not isinstance(val, str):
        return val
    return re.sub(r"\$\{([A-Za-z_][A-Za-z0-9_]*)\}", lambda m: os.environ.get(m.group(1), m.group(0)), val)


def parse_uri(uri: str) -> Dict[str, Any]:
    uri = expand_env((uri or "").strip())
    if not uri:
        return {}
    if uri.lower().startswith("sqlite:///"):
        return {"engine": "sqlite", "database": uri[10:]}
    if uri.lower().startswith("sqlite://"):
        return {"engine": "sqlite", "database": uri[9:]}
    if uri.lower().startswith("duckdb:///"):
        return {"engine": "duckdb", "database": uri[10:]}
    if uri.lower().endswith((".db", ".sqlite", ".sqlite3")):
        return {"engine": "sqlite", "database": uri}
    if uri.lower().endswith(".duckdb"):
        return {"engine": "duckdb", "database": uri}
    if "://" in uri:
        u = urllib.parse.urlparse(uri)
        scheme = u.scheme.lower().split("+")[0]
        if scheme in ("postgresql", "postgres"):
            eng = "postgres"
        elif scheme in ("mysql", "mariadb"):
            eng = "mysql"
        elif scheme in ("mssql", "sqlserver"):
            eng = "mssql"
        elif scheme == "duckdb":
            eng = "duckdb"
        else:
            eng = scheme
        qs = dict(urllib.parse.parse_qsl(u.query))
        return {
            "engine": eng,
            "host": u.hostname or "127.0.0.1",
            "port": u.port,
            "user": urllib.parse.unquote(u.username) if u.username else "",
            "password": urllib.parse.unquote(u.password) if u.password else "",
            "database": (u.path or "").lstrip("/"),
            "sslmode": qs.get("sslmode", ""),
            "uri": uri,
        }
    return {"database": uri}


def quote_ident(name: str, engine: str) -> str:
    if engine == "mysql":
        return "`" + name.replace("`", "``") + "`"
    if engine == "mssql":
        return "[" + name.replace("]", "]]") + "]"
    return '"' + name.replace('"', '""') + '"'


def split_statements(sql: str) -> List[str]:
    text = (sql or "").strip()
    if not text:
        return []
    if HAS_SQLPARSE:
        stmts = [s.strip() for s in sqlparse.split(text) if s and s.strip() and s.strip() != ";"]
        return [s[:-1].strip() if s.endswith(";") else s for s in stmts if s.strip(" \t\r\n;")]
    parts = [p.strip() for p in text.split(";")]
    return [p for p in parts if p]


def strip_sql_comments(sql: str) -> str:
    sql = re.sub(r"--[^\n]*", " ", sql)
    sql = re.sub(r"/\*.*?\*/", " ", sql, flags=re.S)
    sql = re.sub(r"'(?:''|[^'])*'", "''", sql)
    return sql


def classify_safety(sql: str) -> Dict[str, Any]:
    """Return risk assessment for destructive SQL statements."""
    reasons: List[str] = []
    risk = "safe"
    for stmt in split_statements(sql):
        cleaned = strip_sql_comments(stmt).strip()
        up = re.sub(r"\s+", " ", cleaned).upper()
        if re.match(r"^DROP\s+(TABLE|DATABASE|SCHEMA|VIEW|INDEX)\b", up):
            risk = "danger"
            reasons.append("DROP statement permanently removes schema/data")
        elif re.match(r"^TRUNCATE\b", up):
            risk = "danger"
            reasons.append("TRUNCATE wipes all rows from the table")
        elif re.match(r"^DELETE\s+FROM\b", up) and not re.search(r"\bWHERE\b", up):
            risk = "danger"
            reasons.append("DELETE without WHERE will remove ALL rows")
        elif re.match(r"^UPDATE\s+\S+", up) and not re.search(r"\bWHERE\b", up):
            risk = "danger"
            reasons.append("UPDATE without WHERE will modify ALL rows")
        elif re.match(r"^ALTER\s+TABLE\b.*\bDROP\b", up):
            if risk != "danger":
                risk = "warn"
            reasons.append("ALTER TABLE ... DROP removes a column or constraint")
    return {"risk": risk, "dangerous": risk == "danger", "reasons": reasons}


def format_sql(sql: str, keyword_case: str = "upper", indent_width: int = 2) -> str:
    if not HAS_SQLPARSE:
        return sql
    return sqlparse.format(
        sql,
        reindent=True,
        keyword_case=keyword_case,
        indent_width=max(1, min(8, int(indent_width or 2))),
        strip_comments=False,
    )


def singularize(name: str) -> str:
    low = name.lower()
    if low.endswith("ies") and len(low) > 4:
        return low[:-3] + "y"
    if low.endswith(("ses", "xes", "zes", "ches", "shes")) and len(low) > 4:
        return low[:-2]
    if low.endswith("s") and not low.endswith("ss") and len(low) > 2:
        return low[:-1]
    return low


# =============================================================================
# Engine Adapter Registry
# =============================================================================

class ConnectionSession:
    def __init__(self, conn_id: str, cfg: Dict[str, Any]):
        self.conn_id = conn_id
        self.cfg = cfg
        parsed = parse_uri(cfg.get("uri", ""))
        self.engine = (cfg.get("engine") or parsed.get("engine") or "sqlite").lower()
        self.host = expand_env(cfg.get("host") or parsed.get("host") or "127.0.0.1")
        self.port = cfg.get("port") or parsed.get("port")
        self.user = expand_env(cfg.get("user") or parsed.get("user") or "")
        self.password = expand_env(cfg.get("password") or parsed.get("password") or "")
        self.database = expand_env(cfg.get("database") or parsed.get("database") or "")
        self.sslmode = expand_env(cfg.get("sslmode") or parsed.get("sslmode") or "")
        self.uri = expand_env(cfg.get("uri") or parsed.get("uri") or "")
        self.schema = expand_env(cfg.get("schema") or ("public" if self.engine == "postgres" else ""))
        self.auto_commit = True
        self.in_tx = False
        self.conn: Any = None
        self.version = ""

    def connect(self) -> float:
        t0 = time.perf_counter()
        self.close()
        eng = self.engine
        if eng == "sqlite":
            db_path = self.database or ":memory:"
            if db_path != ":memory:":
                db_path = os.path.expanduser(db_path)
            self.conn = sqlite3.connect(db_path, timeout=15, isolation_level=None)
            self.conn.execute("PRAGMA foreign_keys = ON")
            self.version = f"SQLite {sqlite3.sqlite_version}"
        elif eng == "postgres":
            if not HAS_PSYCOPG2:
                raise RuntimeError("psycopg2 is not installed. Run: pip install psycopg2-binary")
            kwargs: Dict[str, Any] = {"connect_timeout": 10}
            if self.uri:
                self.conn = psycopg2.connect(self.uri, **kwargs)
            else:
                kwargs.update({
                    "host": self.host,
                    "port": int(self.port or 5432),
                    "user": self.user,
                    "password": self.password,
                    "dbname": self.database or "postgres",
                })
                if self.sslmode:
                    kwargs["sslmode"] = self.sslmode
                self.conn = psycopg2.connect(**kwargs)
            self.conn.autocommit = self.auto_commit
            cur = self.conn.cursor()
            cur.execute("SELECT version()")
            self.version = (cur.fetchone() or ["PostgreSQL"])[0].split(",")[0]
            cur.close()
        elif eng == "mysql":
            if not HAS_PYMYSQL:
                raise RuntimeError("pymysql is not installed. Run: pip install pymysql")
            kwargs = {
                "host": self.host,
                "port": int(self.port or 3306),
                "user": self.user,
                "password": self.password,
                "database": self.database or None,
                "connect_timeout": 10,
                "autocommit": self.auto_commit,
                "charset": "utf8mb4",
            }
            if self.sslmode and self.sslmode.lower() not in ("disable", "off", "false"):
                kwargs["ssl"] = {}
            self.conn = pymysql.connect(**kwargs)
            cur = self.conn.cursor()
            cur.execute("SELECT VERSION()")
            self.version = f"MySQL {(cur.fetchone() or [''])[0]}"
            cur.close()
        elif eng == "duckdb":
            if not HAS_DUCKDB:
                raise RuntimeError("duckdb is not installed. Run: pip install duckdb")
            self.conn = duckdb.connect(self.database or ":memory:")
            self.version = f"DuckDB {getattr(duckdb, '__version__', '')}".strip()
        elif eng == "mssql":
            if not HAS_PYODBC:
                raise RuntimeError("pyodbc is not installed. Run: pip install pyodbc")
            cs = self.uri or (
                f"DRIVER={{ODBC Driver 17 for SQL Server}};"
                f"SERVER={self.host},{int(self.port or 1433)};"
                f"DATABASE={self.database};UID={self.user};PWD={self.password}"
            )
            self.conn = pyodbc.connect(cs, autocommit=self.auto_commit, timeout=10)
            self.version = "SQL Server"
        else:
            raise RuntimeError(f"Unsupported engine: {eng}")
        return round((time.perf_counter() - t0) * 1000, 2)

    def close(self) -> None:
        if self.conn is not None:
            try:
                self.conn.close()
            except Exception:
                pass
            self.conn = None
        self.in_tx = False

    def ensure_open(self) -> None:
        if self.conn is None:
            self.connect()

    def set_autocommit(self, enabled: bool) -> None:
        self.ensure_open()
        self.auto_commit = bool(enabled)
        if self.engine == "sqlite":
            self.conn.isolation_level = None if self.auto_commit else ""
        elif self.engine in ("postgres", "mssql"):
            self.conn.autocommit = self.auto_commit
        elif self.engine == "mysql":
            self.conn.autocommit(self.auto_commit)
        if self.auto_commit:
            self.in_tx = False

    def begin_tx(self) -> None:
        self.ensure_open()
        if self.engine == "sqlite":
            self.conn.execute("BEGIN")
        else:
            self.set_autocommit(False)
        self.in_tx = True

    def commit_tx(self) -> None:
        self.ensure_open()
        if self.engine == "sqlite" and self.auto_commit:
            try:
                self.conn.execute("COMMIT")
            except sqlite3.OperationalError:
                pass
        else:
            self.conn.commit()
        self.in_tx = False

    def rollback_tx(self) -> None:
        self.ensure_open()
        if self.engine == "sqlite" and self.auto_commit:
            try:
                self.conn.execute("ROLLBACK")
            except sqlite3.OperationalError:
                pass
        else:
            self.conn.rollback()
        self.in_tx = False

    def placeholder(self) -> str:
        if self.engine in ("postgres", "mysql"):
            return "%s"
        return "?"

    def execute_query(self, sql: str, max_rows: int = 200, params: Optional[List[Any]] = None) -> List[Dict[str, Any]]:
        self.ensure_open()
        stmts = [sql] if params else split_statements(sql)
        results: List[Dict[str, Any]] = []
        for stmt in stmts:
            t0 = time.perf_counter()
            cur = self.conn.cursor()
            try:
                if params:
                    cur.execute(stmt, params)
                else:
                    cur.execute(stmt)
                elapsed_ms = round((time.perf_counter() - t0) * 1000, 2)
                if cur.description:
                    cols = [d[0] for d in cur.description]
                    raw_rows = cur.fetchmany(max_rows + 1)
                    truncated = len(raw_rows) > max_rows
                    rows = [[json_default(v) if isinstance(v, (bytes, bytearray, memoryview, datetime.datetime, datetime.date, datetime.time, decimal.Decimal, uuid.UUID)) else v for v in r] for r in raw_rows[:max_rows]]
                    results.append({
                        "sql": stmt,
                        "columns": cols,
                        "rows": rows,
                        "row_count": len(rows),
                        "truncated": truncated,
                        "affected": -1,
                        "elapsed_ms": elapsed_ms,
                    })
                else:
                    affected = cur.rowcount if cur.rowcount is not None else 0
                    results.append({
                        "sql": stmt,
                        "columns": [],
                        "rows": [],
                        "row_count": 0,
                        "truncated": False,
                        "affected": affected,
                        "elapsed_ms": elapsed_ms,
                    })
            finally:
                try:
                    cur.close()
                except Exception:
                    pass
        return results

    # ------------------------------------------------------------------
    # Schema Introspection & ER Key-Relationship Graph
    # ------------------------------------------------------------------
    def _table_row_count(self, table: str, schema: str = "") -> Optional[int]:
        try:
            q_tbl = f"{quote_ident(schema, self.engine)}.{quote_ident(table, self.engine)}" if schema and self.engine != "sqlite" else quote_ident(table, self.engine)
            res = self.execute_query(f"SELECT COUNT(*) FROM {q_tbl}", max_rows=1)
            if res and res[0]["rows"]:
                return int(res[0]["rows"][0][0])
        except Exception:
            pass
        return None

    def get_schema(self, include_counts: bool = True, include_inferred: bool = True) -> Dict[str, Any]:
        self.ensure_open()
        eng = self.engine
        if eng == "sqlite":
            return self._schema_sqlite(include_counts, include_inferred)
        if eng == "postgres":
            return self._schema_postgres(include_counts, include_inferred)
        if eng == "mysql":
            return self._schema_mysql(include_counts, include_inferred)
        if eng == "duckdb":
            return self._schema_duckdb(include_counts, include_inferred)
        if eng == "mssql":
            return self._schema_mssql(include_counts, include_inferred)
        raise RuntimeError(f"Schema introspection not supported for {eng}")

    def _schema_sqlite(self, include_counts: bool, include_inferred: bool) -> Dict[str, Any]:
        cur = self.conn.cursor()
        tables: List[Dict[str, Any]] = []
        views: List[str] = []
        triggers: List[Dict[str, Any]] = []
        indexes: List[Dict[str, Any]] = []
        edges: List[Dict[str, Any]] = []

        cur.execute("SELECT type, name, tbl_name, sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' ORDER BY type, name")
        master = cur.fetchall()
        for obj_type, name, tbl_name, ddl in master:
            if obj_type == "view":
                views.append(name)
            elif obj_type == "trigger":
                triggers.append({"name": name, "table": tbl_name, "ddl": ddl or ""})
            elif obj_type == "index":
                indexes.append({"name": name, "table": tbl_name, "ddl": ddl or ""})

        table_names = [name for t, name, _, _ in master if t == "table"]
        ddl_map = {name: (ddl or "") for t, name, _, ddl in master if t == "table"}

        for tbl in table_names:
            q = quote_ident(tbl, "sqlite")
            # Columns
            cur.execute(f"PRAGMA table_info({q})")
            col_rows = cur.fetchall()
            # Unique indexes
            uq_cols = set()
            idx_cols = set()
            uq_sets: List[Tuple[str, ...]] = []
            cur.execute(f"PRAGMA index_list({q})")
            for idx_row in cur.fetchall():
                idx_name = idx_row[1]
                is_unique = bool(idx_row[2])
                cur.execute(f"PRAGMA index_info({quote_ident(idx_name, 'sqlite')})")
                cols_in_idx = [r[2] for r in cur.fetchall() if r[2]]
                for c in cols_in_idx:
                    idx_cols.add(c)
                    if is_unique:
                        uq_cols.add(c)
                if is_unique and cols_in_idx:
                    uq_sets.append(tuple(sorted(cols_in_idx)))

            # Foreign keys
            cur.execute(f"PRAGMA foreign_key_list({q})")
            fk_groups: Dict[int, Dict[str, Any]] = {}
            fk_cols = set()
            for row in cur.fetchall():
                fk_id, seq, ref_table, from_col, to_col, on_update, on_delete = row[0], row[1], row[2], row[3], row[4], row[5], row[6]
                fk_cols.add(from_col)
                grp = fk_groups.setdefault(fk_id, {
                    "from_table": tbl,
                    "to_table": ref_table,
                    "pairs": [],
                    "on_update": on_update or "NO ACTION",
                    "on_delete": on_delete or "NO ACTION",
                    "inferred": False,
                })
                grp["pairs"].append((seq, from_col, to_col or "id"))

            pk_cols = [r[1] for r in sorted(col_rows, key=lambda x: x[5] if x[5] else 999) if r[5] > 0]
            columns = []
            for r in col_rows:
                cname = r[1]
                columns.append({
                    "name": cname,
                    "type": r[2] or "ANY",
                    "notnull": bool(r[3]),
                    "default": r[4],
                    "pk": r[5] > 0,
                    "pk_order": r[5],
                    "fk": cname in fk_cols,
                    "unique": cname in uq_cols or (len(pk_cols) == 1 and cname == pk_cols[0]),
                    "indexed": cname in idx_cols or cname in pk_cols,
                })

            rc = self._table_row_count(tbl) if include_counts else None
            tables.append({
                "name": tbl,
                "schema": "main",
                "row_count": rc,
                "columns": columns,
                "pk_columns": pk_cols,
                "unique_sets": [list(s) for s in uq_sets],
                "ddl": ddl_map.get(tbl, ""),
                "is_junction": len(pk_cols) >= 2 and len(fk_groups) >= 2 and all(c in fk_cols for c in pk_cols),
            })

            pk_set = set(pk_cols)
            for grp in fk_groups.values():
                pairs = sorted(grp["pairs"], key=lambda x: x[0])
                from_c = [p[1] for p in pairs]
                to_c = [p[2] for p in pairs]
                from_key = tuple(sorted(from_c))
                is_one_to_one = (set(from_c) == pk_set and len(pk_set) > 0) or (from_key in uq_sets)
                edges.append({
                    "from_table": tbl,
                    "from_columns": from_c,
                    "to_table": grp["to_table"],
                    "to_columns": to_c,
                    "cardinality": "1:1" if is_one_to_one else "1:N",
                    "on_delete": grp["on_delete"],
                    "on_update": grp["on_update"],
                    "inferred": False,
                    "composite": len(from_c) > 1,
                })

        cur.close()
        return self._finalize_schema(tables, views, indexes, triggers, [], edges, include_inferred)

    def _schema_postgres(self, include_counts: bool, include_inferred: bool) -> Dict[str, Any]:
        schema_name = self.schema or "public"
        cur = self.conn.cursor()
        cur.execute("""
            SELECT table_name, table_type FROM information_schema.tables
            WHERE table_schema = %s ORDER BY table_type, table_name
        """, (schema_name,))
        all_objs = cur.fetchall()
        table_names = [r[0] for r in all_objs if r[1] == "BASE TABLE"]
        views = [r[0] for r in all_objs if r[1] != "BASE TABLE"]

        cur.execute("""
            SELECT table_name, column_name, data_type, is_nullable, column_default, ordinal_position
            FROM information_schema.columns
            WHERE table_schema = %s ORDER BY table_name, ordinal_position
        """, (schema_name,))
        cols_by_tbl: Dict[str, List[Tuple[Any, ...]]] = {}
        for r in cur.fetchall():
            cols_by_tbl.setdefault(r[0], []).append(r)

        cur.execute("""
            SELECT tc.table_name, kcu.column_name, tc.constraint_type, tc.constraint_name, kcu.ordinal_position
            FROM information_schema.table_constraints tc
            JOIN information_schema.key_column_usage kcu
              ON tc.constraint_name = kcu.constraint_name AND tc.table_schema = kcu.table_schema
            WHERE tc.table_schema = %s AND tc.constraint_type IN ('PRIMARY KEY', 'UNIQUE')
            ORDER BY tc.table_name, kcu.ordinal_position
        """, (schema_name,))
        pk_map: Dict[str, List[str]] = {}
        uq_map: Dict[str, set] = {}
        uq_groups: Dict[str, Dict[str, List[str]]] = {}
        for tbl, col, ctype, cname, _ in cur.fetchall():
            if ctype == "PRIMARY KEY":
                pk_map.setdefault(tbl, []).append(col)
            else:
                uq_map.setdefault(tbl, set()).add(col)
                uq_groups.setdefault(tbl, {}).setdefault(cname, []).append(col)

        cur.execute("""
            SELECT
              tc.table_name AS from_table,
              kcu.column_name AS from_col,
              ccu.table_name AS to_table,
              ccu.column_name AS to_col,
              tc.constraint_name,
              rc.update_rule,
              rc.delete_rule,
              kcu.ordinal_position
            FROM information_schema.table_constraints tc
            JOIN information_schema.key_column_usage kcu
              ON tc.constraint_name = kcu.constraint_name AND tc.table_schema = kcu.table_schema
            JOIN information_schema.constraint_column_usage ccu
              ON ccu.constraint_name = tc.constraint_name AND ccu.table_schema = tc.table_schema
            LEFT JOIN information_schema.referential_constraints rc
              ON rc.constraint_name = tc.constraint_name AND rc.constraint_schema = tc.table_schema
            WHERE tc.table_schema = %s AND tc.constraint_type = 'FOREIGN KEY'
            ORDER BY tc.constraint_name, kcu.ordinal_position
        """, (schema_name,))
        fk_groups: Dict[str, Dict[str, Any]] = {}
        fk_cols_by_tbl: Dict[str, set] = {}
        for ft, fc, tt, tc_name, cname, u_rule, d_rule, pos in cur.fetchall():
            fk_cols_by_tbl.setdefault(ft, set()).add(fc)
            g = fk_groups.setdefault(cname, {
                "from_table": ft, "to_table": tt, "pairs": [],
                "on_update": u_rule or "NO ACTION", "on_delete": d_rule or "NO ACTION",
            })
            g["pairs"].append((pos, fc, tc_name))

        indexes: List[Dict[str, Any]] = []
        idx_cols_by_tbl: Dict[str, set] = {}
        try:
            cur.execute("""
                SELECT tablename, indexname, indexdef FROM pg_indexes
                WHERE schemaname = %s ORDER BY tablename, indexname
            """, (schema_name,))
            for tname, iname, idef in cur.fetchall():
                indexes.append({"name": iname, "table": tname, "ddl": idef or ""})
                m = re.search(r"\(([^)]+)\)", idef or "")
                if m:
                    for c in m.group(1).split(","):
                        idx_cols_by_tbl.setdefault(tname, set()).add(c.strip().strip('"'))
        except Exception:
            pass

        triggers: List[Dict[str, Any]] = []
        try:
            cur.execute("""
                SELECT trigger_name, event_object_table, action_timing || ' ' || event_manipulation
                FROM information_schema.triggers WHERE trigger_schema = %s
            """, (schema_name,))
            for trn, tbl, ev in cur.fetchall():
                triggers.append({"name": trn, "table": tbl, "ddl": ev})
        except Exception:
            pass

        functions: List[str] = []
        try:
            cur.execute("SELECT routine_name FROM information_schema.routines WHERE routine_schema = %s ORDER BY routine_name", (schema_name,))
            functions = [r[0] for r in cur.fetchall()]
        except Exception:
            pass
        cur.close()

        tables: List[Dict[str, Any]] = []
        edges: List[Dict[str, Any]] = []
        for tbl in table_names:
            pks = pk_map.get(tbl, [])
            uqs = uq_map.get(tbl, set())
            fks = fk_cols_by_tbl.get(tbl, set())
            idxs = idx_cols_by_tbl.get(tbl, set())
            columns = [{
                "name": r[1],
                "type": r[2],
                "notnull": r[3] == "NO",
                "default": r[4],
                "pk": r[1] in pks,
                "pk_order": (pks.index(r[1]) + 1) if r[1] in pks else 0,
                "fk": r[1] in fks,
                "unique": r[1] in uqs or (len(pks) == 1 and r[1] == pks[0]),
                "indexed": r[1] in idxs or r[1] in pks,
            } for r in cols_by_tbl.get(tbl, [])]
            uq_sets = [sorted(v) for v in uq_groups.get(tbl, {}).values()]
            fk_cnt = sum(1 for g in fk_groups.values() if g["from_table"] == tbl)
            tables.append({
                "name": tbl,
                "schema": schema_name,
                "row_count": self._table_row_count(tbl, schema_name) if include_counts else None,
                "columns": columns,
                "pk_columns": pks,
                "unique_sets": uq_sets,
                "ddl": "",
                "is_junction": len(pks) >= 2 and fk_cnt >= 2 and all(c in fks for c in pks),
            })

        for g in fk_groups.values():
            pairs = sorted(g["pairs"], key=lambda x: x[0])
            from_c = [p[1] for p in pairs]
            to_c = [p[2] for p in pairs]
            pks = set(pk_map.get(g["from_table"], []))
            u_sets = [tuple(sorted(v)) for v in uq_groups.get(g["from_table"], {}).values()]
            is_11 = (set(from_c) == pks and len(pks) > 0) or (tuple(sorted(from_c)) in u_sets)
            edges.append({
                "from_table": g["from_table"],
                "from_columns": from_c,
                "to_table": g["to_table"],
                "to_columns": to_c,
                "cardinality": "1:1" if is_11 else "1:N",
                "on_delete": g["on_delete"],
                "on_update": g["on_update"],
                "inferred": False,
                "composite": len(from_c) > 1,
            })

        return self._finalize_schema(tables, views, indexes, triggers, functions, edges, include_inferred)

    def _schema_mysql(self, include_counts: bool, include_inferred: bool) -> Dict[str, Any]:
        db_name = self.database
        cur = self.conn.cursor()
        cur.execute("SELECT TABLE_NAME, TABLE_TYPE FROM information_schema.TABLES WHERE TABLE_SCHEMA = %s ORDER BY TABLE_TYPE, TABLE_NAME", (db_name,))
        all_objs = cur.fetchall()
        table_names = [r[0] for r in all_objs if "BASE" in str(r[1])]
        views = [r[0] for r in all_objs if "VIEW" in str(r[1])]

        cur.execute("""
            SELECT TABLE_NAME, COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE, COLUMN_DEFAULT, COLUMN_KEY, ORDINAL_POSITION
            FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = %s ORDER BY TABLE_NAME, ORDINAL_POSITION
        """, (db_name,))
        cols_by_tbl: Dict[str, List[Tuple[Any, ...]]] = {}
        for r in cur.fetchall():
            cols_by_tbl.setdefault(r[0], []).append(r)

        cur.execute("""
            SELECT TABLE_NAME, COLUMN_NAME, REFERENCED_TABLE_NAME, REFERENCED_COLUMN_NAME, CONSTRAINT_NAME, ORDINAL_POSITION
            FROM information_schema.KEY_COLUMN_USAGE
            WHERE TABLE_SCHEMA = %s AND REFERENCED_TABLE_NAME IS NOT NULL
            ORDER BY CONSTRAINT_NAME, ORDINAL_POSITION
        """, (db_name,))
        fk_groups: Dict[str, Dict[str, Any]] = {}
        fk_cols_by_tbl: Dict[str, set] = {}
        for ft, fc, tt, tc_name, cname, pos in cur.fetchall():
            fk_cols_by_tbl.setdefault(ft, set()).add(fc)
            g = fk_groups.setdefault(cname, {"from_table": ft, "to_table": tt, "pairs": [], "on_delete": "NO ACTION", "on_update": "NO ACTION"})
            g["pairs"].append((pos, fc, tc_name))
        cur.close()

        tables: List[Dict[str, Any]] = []
        edges: List[Dict[str, Any]] = []
        pk_map: Dict[str, List[str]] = {}
        for tbl in table_names:
            crows = cols_by_tbl.get(tbl, [])
            pks = [r[1] for r in crows if r[5] == "PRI"]
            pk_map[tbl] = pks
            fks = fk_cols_by_tbl.get(tbl, set())
            columns = [{
                "name": r[1],
                "type": r[2],
                "notnull": r[3] == "NO",
                "default": r[4],
                "pk": r[5] == "PRI",
                "pk_order": (pks.index(r[1]) + 1) if r[1] in pks else 0,
                "fk": r[1] in fks,
                "unique": r[5] in ("PRI", "UNI"),
                "indexed": bool(r[5]),
            } for r in crows]
            tables.append({
                "name": tbl, "schema": db_name,
                "row_count": self._table_row_count(tbl, db_name) if include_counts else None,
                "columns": columns, "pk_columns": pks, "unique_sets": [], "ddl": "",
                "is_junction": len(pks) >= 2 and all(c in fks for c in pks),
            })

        for g in fk_groups.values():
            pairs = sorted(g["pairs"], key=lambda x: x[0])
            from_c = [p[1] for p in pairs]
            to_c = [p[2] for p in pairs]
            pks = set(pk_map.get(g["from_table"], []))
            edges.append({
                "from_table": g["from_table"], "from_columns": from_c,
                "to_table": g["to_table"], "to_columns": to_c,
                "cardinality": "1:1" if (set(from_c) == pks and len(pks) > 0) else "1:N",
                "on_delete": g["on_delete"], "on_update": g["on_update"],
                "inferred": False, "composite": len(from_c) > 1,
            })

        return self._finalize_schema(tables, views, [], [], [], edges, include_inferred)

    def _schema_duckdb(self, include_counts: bool, include_inferred: bool) -> Dict[str, Any]:
        cur = self.conn.cursor()
        cur.execute("SHOW TABLES")
        table_names = [r[0] for r in cur.fetchall()]
        tables = []
        for tbl in table_names:
            cur.execute(f"DESCRIBE {quote_ident(tbl, 'duckdb')}")
            crows = cur.fetchall()
            columns = [{
                "name": r[0], "type": r[1], "notnull": r[2] == "NO", "default": r[4],
                "pk": r[3] == "PRI", "pk_order": 1 if r[3] == "PRI" else 0,
                "fk": False, "unique": r[3] in ("PRI", "UNI"), "indexed": r[3] in ("PRI", "UNI"),
            } for r in crows]
            tables.append({
                "name": tbl, "schema": "main",
                "row_count": self._table_row_count(tbl) if include_counts else None,
                "columns": columns, "pk_columns": [c["name"] for c in columns if c["pk"]],
                "unique_sets": [], "ddl": "", "is_junction": False,
            })
        cur.close()
        return self._finalize_schema(tables, [], [], [], [], [], include_inferred)

    def _schema_mssql(self, include_counts: bool, include_inferred: bool) -> Dict[str, Any]:
        cur = self.conn.cursor()
        cur.execute("SELECT TABLE_NAME, TABLE_TYPE FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA='dbo' ORDER BY TABLE_TYPE, TABLE_NAME")
        all_objs = cur.fetchall()
        table_names = [r[0] for r in all_objs if "BASE" in str(r[1])]
        views = [r[0] for r in all_objs if "VIEW" in str(r[1])]
        tables = []
        for tbl in table_names:
            cur.execute("SELECT COLUMN_NAME, DATA_TYPE, IS_NULLABLE, COLUMN_DEFAULT FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_NAME=? ORDER BY ORDINAL_POSITION", (tbl,))
            columns = [{
                "name": r[0], "type": r[1], "notnull": r[2] == "NO", "default": r[3],
                "pk": False, "pk_order": 0, "fk": False, "unique": False, "indexed": False,
            } for r in cur.fetchall()]
            tables.append({
                "name": tbl, "schema": "dbo",
                "row_count": self._table_row_count(tbl, "dbo") if include_counts else None,
                "columns": columns, "pk_columns": [], "unique_sets": [], "ddl": "", "is_junction": False,
            })
        cur.close()
        return self._finalize_schema(tables, views, [], [], [], [], include_inferred)

    def _finalize_schema(
        self,
        tables: List[Dict[str, Any]],
        views: List[str],
        indexes: List[Dict[str, Any]],
        triggers: List[Dict[str, Any]],
        functions: List[str],
        edges: List[Dict[str, Any]],
        include_inferred: bool,
    ) -> Dict[str, Any]:
        # Heuristic inferred relationships (*_id -> table.id) when no declared FK exists
        inferred_edges: List[Dict[str, Any]] = []
        if include_inferred:
            existing = {(e["from_table"].lower(), tuple(c.lower() for c in e["from_columns"]), e["to_table"].lower()) for e in edges}
            tbl_by_key: Dict[str, Dict[str, Any]] = {}
            for t in tables:
                nl = t["name"].lower()
                tbl_by_key[nl] = t
                tbl_by_key[singularize(nl)] = t
            for t in tables:
                for col in t["columns"]:
                    cn = col["name"]
                    cl = cn.lower()
                    if col["fk"] or col["pk"] and len(t["pk_columns"]) == 1:
                        continue
                    stem = None
                    if cl.endswith("_id") and len(cl) > 3:
                        stem = cl[:-3]
                    elif cl.endswith("id") and len(cl) > 3 and re.search(r"[a-z]Id$", cn):
                        stem = cn[:-2].lower()
                    if not stem:
                        continue
                    target = tbl_by_key.get(stem) or tbl_by_key.get(singularize(stem))
                    if not target or target["name"] == t["name"]:
                        continue
                    target_pks = target.get("pk_columns") or []
                    target_col = target_pks[0] if len(target_pks) == 1 else next((c["name"] for c in target["columns"] if c["name"].lower() == "id"), None)
                    if not target_col:
                        continue
                    ekey = (t["name"].lower(), (cl,), target["name"].lower())
                    if ekey not in existing:
                        existing.add(ekey)
                        inferred_edges.append({
                            "from_table": t["name"],
                            "from_columns": [cn],
                            "to_table": target["name"],
                            "to_columns": [target_col],
                            "cardinality": "1:1" if col.get("unique") else "1:N",
                            "on_delete": "INFERRED",
                            "on_update": "INFERRED",
                            "inferred": True,
                            "composite": False,
                        })

        all_edges = edges + inferred_edges

        # Detect N:M junction relationships (for badges & Mermaid diagram)
        nm_pairs: List[Dict[str, Any]] = []
        fks_by_table: Dict[str, List[Dict[str, Any]]] = {}
        for e in edges:
            fks_by_table.setdefault(e["from_table"], []).append(e)
        for t in tables:
            t_fks = fks_by_table.get(t["name"], [])
            if t.get("is_junction") and len(t_fks) >= 2:
                nm_pairs.append({
                    "via": t["name"],
                    "left": t_fks[0]["to_table"],
                    "right": t_fks[1]["to_table"],
                })

        return {
            "engine": self.engine,
            "version": self.version,
            "schema": self.schema or ("main" if self.engine == "sqlite" else self.database),
            "tables": tables,
            "views": views,
            "indexes": indexes,
            "triggers": triggers,
            "functions": functions,
            "relationships": all_edges,
            "declared_count": len(edges),
            "inferred_count": len(inferred_edges),
            "many_to_many": nm_pairs,
        }

    # ------------------------------------------------------------------
    # Explain Plan
    # ------------------------------------------------------------------
    def explain(self, sql: str, analyze: bool = False) -> Dict[str, Any]:
        self.ensure_open()
        stmt = split_statements(sql)[0] if split_statements(sql) else sql
        if self.engine == "sqlite":
            res = self.execute_query(f"EXPLAIN QUERY PLAN {stmt}", max_rows=500)[0]
            warnings = [r[3] for r in res["rows"] if len(r) >= 4 and "SCAN " in str(r[3]).upper() and "INDEX" not in str(r[3]).upper()]
            return {"plan_lines": [" | ".join(str(x) for x in r) for r in res["rows"]], "rows": res["rows"], "columns": res["columns"], "warnings": warnings, "elapsed_ms": res["elapsed_ms"]}
        if self.engine == "postgres":
            prefix = "EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON)" if analyze else "EXPLAIN (FORMAT JSON)"
            res = self.execute_query(f"{prefix} {stmt}", max_rows=50)[0]
            raw = res["rows"][0][0] if res["rows"] else []
            text = json.dumps(raw, indent=2)
            warnings = []
            if "Seq Scan" in text:
                warnings.append("Sequential Scan detected — consider adding an index on filtered/joined columns.")
            return {"plan_lines": text.splitlines(), "raw_json": raw, "warnings": warnings, "elapsed_ms": res["elapsed_ms"]}
        if self.engine == "mysql":
            prefix = "EXPLAIN ANALYZE" if analyze else "EXPLAIN"
            res = self.execute_query(f"{prefix} {stmt}", max_rows=200)[0]
            warnings = []
            for r in res["rows"]:
                if "ALL" in [str(x).upper() for x in r]:
                    warnings.append("Full table scan (type=ALL) detected.")
                    break
            return {"plan_lines": [" | ".join(str(x) for x in r) for r in res["rows"]], "rows": res["rows"], "columns": res["columns"], "warnings": warnings, "elapsed_ms": res["elapsed_ms"]}
        res = self.execute_query(f"EXPLAIN {stmt}", max_rows=200)[0]
        return {"plan_lines": [" | ".join(str(x) for x in r) for r in res["rows"]], "rows": res["rows"], "columns": res["columns"], "warnings": [], "elapsed_ms": res["elapsed_ms"]}

    # ------------------------------------------------------------------
    # Safe PK-based CRUD
    # ------------------------------------------------------------------
    def update_cell(self, table: str, pk_map: Dict[str, Any], column: str, new_value: Any) -> Dict[str, Any]:
        if not pk_map:
            raise ValueError("Primary key values are required for safe inline editing.")
        ph = self.placeholder()
        qt = quote_ident(table, self.engine)
        if self.schema and self.engine in ("postgres", "mssql"):
            qt = f"{quote_ident(self.schema, self.engine)}.{qt}"
        where_parts = [f"{quote_ident(k, self.engine)} = {ph}" for k in pk_map.keys()]
        sql = f"UPDATE {qt} SET {quote_ident(column, self.engine)} = {ph} WHERE " + " AND ".join(where_parts)
        params = [new_value] + list(pk_map.values())
        return self.execute_query(sql, max_rows=1, params=params)[0]

    def delete_row(self, table: str, pk_map: Dict[str, Any]) -> Dict[str, Any]:
        if not pk_map:
            raise ValueError("Primary key values are required for safe row deletion.")
        ph = self.placeholder()
        qt = quote_ident(table, self.engine)
        if self.schema and self.engine in ("postgres", "mssql"):
            qt = f"{quote_ident(self.schema, self.engine)}.{qt}"
        where_parts = [f"{quote_ident(k, self.engine)} = {ph}" for k in pk_map.keys()]
        sql = f"DELETE FROM {qt} WHERE " + " AND ".join(where_parts)
        return self.execute_query(sql, max_rows=1, params=list(pk_map.values()))[0]

    def insert_row(self, table: str, values: Dict[str, Any]) -> Dict[str, Any]:
        if not values:
            raise ValueError("No values provided for insert.")
        ph = self.placeholder()
        qt = quote_ident(table, self.engine)
        if self.schema and self.engine in ("postgres", "mssql"):
            qt = f"{quote_ident(self.schema, self.engine)}.{qt}"
        cols = ", ".join(quote_ident(k, self.engine) for k in values.keys())
        phs = ", ".join(ph for _ in values)
        sql = f"INSERT INTO {qt} ({cols}) VALUES ({phs})"
        return self.execute_query(sql, max_rows=1, params=list(values.values()))[0]

    # ------------------------------------------------------------------
    # Export / Import
    # ------------------------------------------------------------------
    def export_data(self, sql_or_table: str, fmt: str, out_path: str, is_table: bool = False, max_rows: int = 50000) -> Dict[str, Any]:
        fmt = fmt.lower()
        sql = f"SELECT * FROM {quote_ident(sql_or_table, self.engine)}" if is_table else sql_or_table
        res = self.execute_query(sql, max_rows=max_rows)[0]
        cols, rows = res["columns"], res["rows"]
        Path(out_path).parent.mkdir(parents=True, exist_ok=True)
        if fmt == "csv":
            with open(out_path, "w", encoding="utf-8", newline="") as f:
                w = csv.writer(f)
                w.writerow(cols)
                w.writerows(rows)
        elif fmt == "json":
            objs = [dict(zip(cols, r)) for r in rows]
            with open(out_path, "w", encoding="utf-8") as f:
                json.dump(objs, f, indent=2, default=json_default)
        elif fmt == "jsonl":
            with open(out_path, "w", encoding="utf-8") as f:
                for r in rows:
                    f.write(json.dumps(dict(zip(cols, r)), default=json_default) + "\n")
        elif fmt == "sql":
            tname = sql_or_table if is_table else "exported_table"
            qt = quote_ident(tname, self.engine)
            qc = ", ".join(quote_ident(c, self.engine) for c in cols)
            def lit(v: Any) -> str:
                if v is None:
                    return "NULL"
                if isinstance(v, bool):
                    return "TRUE" if v else "FALSE"
                if isinstance(v, (int, float)):
                    return str(v)
                return "'" + str(v).replace("'", "''") + "'"
            with open(out_path, "w", encoding="utf-8") as f:
                for r in rows:
                    f.write(f"INSERT INTO {qt} ({qc}) VALUES ({', '.join(lit(v) for v in r)});\n")
        else:
            raise ValueError(f"Unsupported export format: {fmt}")
        return {"path": out_path, "rows": len(rows), "format": fmt}

    def import_file(self, table: str, file_path: str, fmt: str = "auto", create_if_missing: bool = True) -> Dict[str, Any]:
        self.ensure_open()
        ext = Path(file_path).suffix.lower().lstrip(".")
        fmt = ext if fmt == "auto" else fmt.lower()
        records: List[Dict[str, Any]] = []
        if fmt == "csv":
            with open(file_path, "r", encoding="utf-8-sig", newline="") as f:
                records = list(csv.DictReader(f))
        elif fmt == "json":
            with open(file_path, "r", encoding="utf-8") as f:
                data = json.load(f)
                records = data if isinstance(data, list) else [data]
        elif fmt == "jsonl":
            with open(file_path, "r", encoding="utf-8") as f:
                records = [json.loads(line) for line in f if line.strip()]
        else:
            raise ValueError(f"Unsupported import format: {fmt}")
        if not records:
            return {"inserted": 0, "table": table}

        cols = list(records[0].keys())
        def infer_sql_type(col: str) -> str:
            sample = [r.get(col) for r in records[:50] if r.get(col) not in (None, "")]
            if not sample:
                return "TEXT"
            all_int = all(re.match(r"^-?\d+$", str(v)) for v in sample)
            if all_int:
                return "INTEGER"
            all_num = all(re.match(r"^-?\d+(\.\d+)?$", str(v)) for v in sample)
            if all_num:
                return "REAL"
            return "TEXT"

        if create_if_missing:
            col_defs = ", ".join(f"{quote_ident(c, self.engine)} {infer_sql_type(c)}" for c in cols)
            self.execute_query(f"CREATE TABLE IF NOT EXISTS {quote_ident(table, self.engine)} ({col_defs})", max_rows=1)

        ph = self.placeholder()
        qt = quote_ident(table, self.engine)
        qc = ", ".join(quote_ident(c, self.engine) for c in cols)
        phs = ", ".join(ph for _ in cols)
        cur = self.conn.cursor()
        try:
            data_rows = [[r.get(c) for c in cols] for r in records]
            cur.executemany(f"INSERT INTO {qt} ({qc}) VALUES ({phs})", data_rows)
            if not self.auto_commit:
                self.conn.commit()
        finally:
            cur.close()
        return {"inserted": len(records), "table": table, "columns": cols}


# =============================================================================
# Mermaid erDiagram & JOIN SQL Helpers
# =============================================================================

def generate_mermaid_er(schema: Dict[str, Any]) -> str:
    lines = ["erDiagram"]
    for tbl in schema.get("tables", []):
        safe_t = re.sub(r"[^A-Za-z0-9_]", "_", tbl["name"])
        lines.append(f"  {safe_t} {{")
        for col in tbl.get("columns", [])[:40]:
            ctype = re.sub(r"[^A-Za-z0-9_]", "_", str(col.get("type", "any"))) or "any"
            cname = re.sub(r"[^A-Za-z0-9_]", "_", col["name"])
            flags = []
            if col.get("pk"):
                flags.append("PK")
            if col.get("fk"):
                flags.append("FK")
            elif col.get("unique"):
                flags.append("UK")
            flag_str = f" {','.join(flags)}" if flags else ""
            lines.append(f"    {ctype} {cname}{flag_str}")
        lines.append("  }")
    for rel in schema.get("relationships", []):
        ft = re.sub(r"[^A-Za-z0-9_]", "_", rel["from_table"])
        tt = re.sub(r"[^A-Za-z0-9_]", "_", rel["to_table"])
        sym = "||--o|" if rel.get("cardinality") == "1:1" else "||--o{"
        lbl = f"{','.join(rel['from_columns'])}->{','.join(rel['to_columns'])}"
        if rel.get("inferred"):
            lbl += " (inferred)"
        lines.append(f'  {tt} {sym} {ft} : "{lbl}"')
    return "\n".join(lines)


def generate_join_sql(schema: Dict[str, Any], table_name: str, engine: str = "sqlite") -> str:
    rels = [r for r in schema.get("relationships", []) if r["from_table"] == table_name or r["to_table"] == table_name]
    base_q = quote_ident(table_name, engine)
    lines = [f"SELECT *", f"FROM {base_q}"]
    joined = {table_name}
    for r in rels:
        if r["from_table"] == table_name and r["to_table"] not in joined:
            other = r["to_table"]
            joined.add(other)
            conds = [f"{quote_ident(table_name, engine)}.{quote_ident(fc, engine)} = {quote_ident(other, engine)}.{quote_ident(tc, engine)}"
                     for fc, tc in zip(r["from_columns"], r["to_columns"])]
            lines.append(f"LEFT JOIN {quote_ident(other, engine)} ON " + " AND ".join(conds))
        elif r["to_table"] == table_name and r["from_table"] not in joined:
            other = r["from_table"]
            joined.add(other)
            conds = [f"{quote_ident(other, engine)}.{quote_ident(fc, engine)} = {quote_ident(table_name, engine)}.{quote_ident(tc, engine)}"
                     for fc, tc in zip(r["from_columns"], r["to_columns"])]
            lines.append(f"LEFT JOIN {quote_ident(other, engine)} ON " + " AND ".join(conds))
    lines.append("LIMIT 100;")
    return "\n".join(lines)


def diff_schemas(s1: Dict[str, Any], s2: Dict[str, Any], target_engine: str = "sqlite") -> Dict[str, Any]:
    t1 = {t["name"]: t for t in s1.get("tables", [])}
    t2 = {t["name"]: t for t in s2.get("tables", [])}
    added_tables = sorted(set(t2.keys()) - set(t1.keys()))
    removed_tables = sorted(set(t1.keys()) - set(t2.keys()))
    modified_tables: List[Dict[str, Any]] = []
    migration_sql: List[str] = []

    for tbl in added_tables:
        ddl = t2[tbl].get("ddl")
        if ddl:
            migration_sql.append(ddl.rstrip(";") + ";")
        else:
            cols = ", ".join(f"{quote_ident(c['name'], target_engine)} {c['type']}" for c in t2[tbl]["columns"])
            migration_sql.append(f"CREATE TABLE {quote_ident(tbl, target_engine)} ({cols});")

    for tbl in removed_tables:
        migration_sql.append(f"-- DROP TABLE {quote_ident(tbl, target_engine)}; -- Review before running")

    for tbl in sorted(set(t1.keys()) & set(t2.keys())):
        c1 = {c["name"]: c for c in t1[tbl]["columns"]}
        c2 = {c["name"]: c for c in t2[tbl]["columns"]}
        added_c = sorted(set(c2.keys()) - set(c1.keys()))
        removed_c = sorted(set(c1.keys()) - set(c2.keys()))
        changed_c = []
        for cn in sorted(set(c1.keys()) & set(c2.keys())):
            if str(c1[cn]["type"]).upper() != str(c2[cn]["type"]).upper() or c1[cn]["notnull"] != c2[cn]["notnull"]:
                changed_c.append({"column": cn, "from": c1[cn]["type"], "to": c2[cn]["type"], "from_notnull": c1[cn]["notnull"], "to_notnull": c2[cn]["notnull"]})
        if added_c or removed_c or changed_c:
            modified_tables.append({"table": tbl, "added_columns": added_c, "removed_columns": removed_c, "changed_columns": changed_c})
            for cn in added_c:
                col = c2[cn]
                nn = " NOT NULL" if col["notnull"] else ""
                df = f" DEFAULT {col['default']}" if col.get("default") is not None else ""
                migration_sql.append(f"ALTER TABLE {quote_ident(tbl, target_engine)} ADD COLUMN {quote_ident(cn, target_engine)} {col['type']}{nn}{df};")
            for cn in removed_c:
                migration_sql.append(f"-- ALTER TABLE {quote_ident(tbl, target_engine)} DROP COLUMN {quote_ident(cn, target_engine)}; -- Review before running")
            for ch in changed_c:
                migration_sql.append(f"-- Column type changed: {tbl}.{ch['column']} {ch['from']} -> {ch['to']}")

    return {
        "added_tables": added_tables,
        "removed_tables": removed_tables,
        "modified_tables": modified_tables,
        "migration_sql": "\n".join(migration_sql),
    }


# =============================================================================
# IndexedDB Local Browser Discovery + Firefox SQLite Reader
# =============================================================================

def discover_indexeddb() -> List[Dict[str, Any]]:
    stores: List[Dict[str, Any]] = []
    local = os.environ.get("LOCALAPPDATA", "")
    roaming = os.environ.get("APPDATA", "")

    # Chromium / Edge IndexedDB LevelDB folders
    chromium_roots = [
        ("Chrome", os.path.join(local, "Google", "Chrome", "User Data")),
        ("Edge", os.path.join(local, "Microsoft", "Edge", "User Data")),
        ("Brave", os.path.join(local, "BraveSoftware", "Brave-Browser", "User Data")),
    ]
    for browser, base in chromium_roots:
        if not base or not os.path.isdir(base):
            continue
        for prof in os.listdir(base):
            idb_dir = os.path.join(base, prof, "IndexedDB")
            if not os.path.isdir(idb_dir):
                continue
            for entry in os.listdir(idb_dir):
                if not entry.endswith(".indexeddb.leveldb"):
                    continue
                full = os.path.join(idb_dir, entry)
                if not os.path.isdir(full):
                    continue
                size = 0
                try:
                    for fn in os.listdir(full):
                        fp = os.path.join(full, fn)
                        if os.path.isfile(fp):
                            size += os.path.getsize(fp)
                except Exception:
                    pass
                origin = entry[:-len(".indexeddb.leveldb")].replace("_0", "")
                stores.append({
                    "browser": browser,
                    "profile": prof,
                    "origin": origin,
                    "format": "leveldb",
                    "readable_offline": False,
                    "size_bytes": size,
                    "path": full,
                    "note": "Chromium LevelDB — inspect live rows via DevTools CDP (--remote-debugging-port=9222).",
                })

    # Firefox SQLite IndexedDB stores (directly readable offline!)
    ff_root = os.path.join(roaming, "Mozilla", "Firefox", "Profiles")
    if ff_root and os.path.isdir(ff_root):
        for prof in os.listdir(ff_root):
            stor = os.path.join(ff_root, prof, "storage", "default")
            if not os.path.isdir(stor):
                continue
            for origin in os.listdir(stor):
                idb_dir = os.path.join(stor, origin, "idb")
                if not os.path.isdir(idb_dir):
                    continue
                for fn in os.listdir(idb_dir):
                    if not fn.endswith(".sqlite"):
                        continue
                    fp = os.path.join(idb_dir, fn)
                    size = os.path.getsize(fp) if os.path.isfile(fp) else 0
                    stores.append({
                        "browser": "Firefox",
                        "profile": prof,
                        "origin": origin,
                        "format": "sqlite",
                        "readable_offline": True,
                        "size_bytes": size,
                        "path": fp,
                        "note": "Firefox SQLite — inspect object stores directly offline.",
                    })
    return stores


def inspect_firefox_idb(sqlite_path: str) -> Dict[str, Any]:
    uri = f"file:{sqlite_path}?mode=ro"
    conn = sqlite3.connect(uri, uri=True, timeout=5)
    try:
        cur = conn.cursor()
        cur.execute("SELECT name FROM database")
        db_name = (cur.fetchone() or [""])[0]
        cur.execute("SELECT id, name, key_path, auto_increment FROM object_store ORDER BY id")
        obj_stores = [{"id": r[0], "name": r[1], "key_path": r[2], "auto_increment": bool(r[3])} for r in cur.fetchall()]
        cur.execute("SELECT object_store_id, COUNT(*) FROM object_data GROUP BY object_store_id")
        counts = {r[0]: r[1] for r in cur.fetchall()}
        for s in obj_stores:
            s["row_count"] = counts.get(s["id"], 0)
        return {"database": db_name, "stores": obj_stores, "path": sqlite_path}
    finally:
        conn.close()


# =============================================================================
# Main JSONL Dispatcher
# =============================================================================

SESSIONS: Dict[str, ConnectionSession] = {}


def handle_request(req: Dict[str, Any]) -> Dict[str, Any]:
    action = req.get("action", "")
    req_id = req.get("id")

    def ok(data: Dict[str, Any]) -> Dict[str, Any]:
        out = {"id": req_id, "ok": True, "action": action}
        out.update(data)
        return out

    def err(msg: str, **extra: Any) -> Dict[str, Any]:
        out = {"id": req_id, "ok": False, "action": action, "error": str(msg)}
        out.update(extra)
        return out

    try:
        if action == "ping":
            return ok({"drivers": {k: {"status": v[0], "ready": v[1], "install": v[2]} for k, v in DRIVER_HINTS.items()}, "sqlparse": HAS_SQLPARSE})

        if action == "connect":
            cid = req["conn_id"]
            sess = ConnectionSession(cid, req.get("config", {}))
            latency = sess.connect()
            SESSIONS[cid] = sess
            return ok({"conn_id": cid, "engine": sess.engine, "version": sess.version, "latency_ms": latency, "auto_commit": sess.auto_commit})

        if action == "test_connection":
            sess = ConnectionSession("_test", req.get("config", {}))
            try:
                latency = sess.connect()
                return ok({"engine": sess.engine, "version": sess.version, "latency_ms": latency})
            finally:
                sess.close()

        if action == "disconnect":
            cid = req.get("conn_id", "")
            if cid in SESSIONS:
                SESSIONS.pop(cid).close()
            return ok({"disconnected": cid})

        if action == "format_sql":
            return ok({"sql": format_sql(req.get("sql", ""), req.get("keyword_case", "upper"), req.get("indent_width", 2)), "used_sqlparse": HAS_SQLPARSE})

        if action == "check_safety":
            return ok(classify_safety(req.get("sql", "")))

        if action == "indexeddb_discover":
            return ok({"stores": discover_indexeddb()})

        if action == "indexeddb_inspect":
            return ok(inspect_firefox_idb(req.get("path", "")))

        if action == "diff_schemas":
            c1 = SESSIONS.get(req.get("conn_id_1", ""))
            c2 = SESSIONS.get(req.get("conn_id_2", ""))
            if not c1 or not c2:
                return err("Both connections must be active to run Schema Diff.")
            s1 = c1.get_schema(include_counts=False, include_inferred=False)
            s2 = c2.get_schema(include_counts=False, include_inferred=False)
            return ok(diff_schemas(s1, s2, c1.engine))

        # Connection-scoped actions
        cid = req.get("conn_id", "")
        sess = SESSIONS.get(cid)
        if not sess:
            return err(f"Connection '{cid}' is not connected.")

        if action == "get_schema":
            sc = sess.get_schema(
                include_counts=bool(req.get("include_counts", True)),
                include_inferred=bool(req.get("include_inferred", True)),
            )
            return ok({"schema": sc})

        if action == "get_er_graph":
            sc = sess.get_schema(
                include_counts=bool(req.get("include_counts", True)),
                include_inferred=bool(req.get("include_inferred", True)),
            )
            return ok({"graph": sc, "mermaid": generate_mermaid_er(sc)})

        if action == "generate_join":
            sc = sess.get_schema(include_counts=False, include_inferred=bool(req.get("include_inferred", True)))
            return ok({"sql": generate_join_sql(sc, req.get("table", ""), sess.engine)})

        if action == "query":
            sql = req.get("sql", "")
            max_rows = int(req.get("max_rows", 200))
            if not req.get("force_unsafe", False) and req.get("safe_mode", True):
                safety = classify_safety(sql)
                if safety["dangerous"]:
                    return err("Blocked by Safe-Mode Guard: " + "; ".join(safety["reasons"]), blocked_safety=safety)
            results = sess.execute_query(sql, max_rows=max_rows)
            return ok({"results": results, "in_tx": sess.in_tx, "auto_commit": sess.auto_commit})

        if action == "explain":
            return ok(sess.explain(req.get("sql", ""), bool(req.get("analyze", False))))

        if action == "set_autocommit":
            sess.set_autocommit(bool(req.get("enabled", True)))
            return ok({"auto_commit": sess.auto_commit, "in_tx": sess.in_tx})

        if action == "begin":
            sess.begin_tx()
            return ok({"in_tx": sess.in_tx, "auto_commit": sess.auto_commit})

        if action == "commit":
            sess.commit_tx()
            return ok({"in_tx": sess.in_tx, "auto_commit": sess.auto_commit})

        if action == "rollback":
            sess.rollback_tx()
            return ok({"in_tx": sess.in_tx, "auto_commit": sess.auto_commit})

        if action == "update_cell":
            return ok({"result": sess.update_cell(req["table"], req["pk"], req["column"], req["value"])})

        if action == "delete_row":
            return ok({"result": sess.delete_row(req["table"], req["pk"])})

        if action == "insert_row":
            return ok({"result": sess.insert_row(req["table"], req["values"])})

        if action == "export":
            return ok(sess.export_data(req["target"], req.get("format", "csv"), req["out_path"], bool(req.get("is_table", False)), int(req.get("max_rows", 50000))))

        if action == "import":
            return ok(sess.import_file(req["table"], req["file_path"], req.get("format", "auto"), bool(req.get("create_if_missing", True))))

        return err(f"Unknown action: {action}")
    except Exception as e:
        return err(f"{type(e).__name__}: {e}")


def main() -> None:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if hasattr(sys.stdin, "reconfigure"):
        sys.stdin.reconfigure(encoding="utf-8", errors="replace")
    for line in sys.stdin:
        raw = line.strip()
        if not raw:
            continue
        try:
            req = json.loads(raw)
        except Exception as e:
            resp = {"ok": False, "error": f"Invalid JSON: {e}"}
        else:
            resp = handle_request(req)
        sys.stdout.write(json.dumps(resp, default=json_default) + "\n")
        sys.stdout.flush()


if __name__ == "__main__":
    main()
