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


PRACTICE_SCHEMA_SQL = """
PRAGMA foreign_keys = ON;

CREATE TABLE departments (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    code        TEXT NOT NULL UNIQUE,
    name        TEXT NOT NULL,
    budget      REAL NOT NULL DEFAULT 0
);

CREATE TABLE employees (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    email         TEXT NOT NULL UNIQUE,
    full_name     TEXT NOT NULL,
    role          TEXT NOT NULL,
    department_id INTEGER NOT NULL REFERENCES departments(id),
    manager_id    INTEGER REFERENCES employees(id),
    salary        REAL NOT NULL,
    hired_at      TEXT NOT NULL
);

CREATE TABLE customers (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    email       TEXT NOT NULL UNIQUE,
    name        TEXT NOT NULL,
    city        TEXT NOT NULL,
    country     TEXT NOT NULL,
    tier        TEXT NOT NULL CHECK (tier IN ('free', 'pro', 'enterprise')),
    created_at  TEXT NOT NULL
);

CREATE TABLE categories (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    slug        TEXT NOT NULL UNIQUE,
    name        TEXT NOT NULL
);

CREATE TABLE products (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    sku         TEXT NOT NULL UNIQUE,
    name        TEXT NOT NULL,
    category_id INTEGER NOT NULL REFERENCES categories(id),
    price       REAL NOT NULL CHECK (price >= 0),
    stock       INTEGER NOT NULL DEFAULT 0,
    active      INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE orders (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    customer_id  INTEGER NOT NULL REFERENCES customers(id),
    sales_rep_id INTEGER REFERENCES employees(id),
    status       TEXT NOT NULL CHECK (status IN ('pending', 'paid', 'shipped', 'refunded')),
    ordered_at   TEXT NOT NULL,
    total_amount REAL NOT NULL DEFAULT 0
);

CREATE TABLE order_items (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    order_id    INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    product_id  INTEGER NOT NULL REFERENCES products(id),
    quantity    INTEGER NOT NULL CHECK (quantity > 0),
    unit_price  REAL NOT NULL
);

CREATE TABLE tags (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    name        TEXT NOT NULL UNIQUE
);

CREATE TABLE product_tags (
    product_id  INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    tag_id      INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
    PRIMARY KEY (product_id, tag_id)
);

CREATE TABLE reviews (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    product_id  INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    customer_id INTEGER NOT NULL REFERENCES customers(id),
    rating      INTEGER NOT NULL CHECK (rating BETWEEN 1 AND 5),
    comment     TEXT,
    created_at  TEXT NOT NULL
);

CREATE INDEX idx_employees_dept     ON employees(department_id);
CREATE INDEX idx_employees_mgr      ON employees(manager_id);
CREATE INDEX idx_products_category  ON products(category_id);
CREATE INDEX idx_orders_customer    ON orders(customer_id);
CREATE INDEX idx_orders_status      ON orders(status);
CREATE INDEX idx_order_items_order  ON order_items(order_id);
CREATE INDEX idx_reviews_product    ON reviews(product_id);

CREATE VIEW v_order_summary AS
SELECT
    o.id AS order_id,
    c.name AS customer_name,
    c.tier AS customer_tier,
    c.country,
    e.full_name AS sales_rep,
    o.status,
    o.ordered_at,
    COUNT(oi.id) AS line_items,
    COALESCE(SUM(oi.quantity * oi.unit_price), 0) AS computed_total
FROM orders o
JOIN customers c ON c.id = o.customer_id
LEFT JOIN employees e ON e.id = o.sales_rep_id
LEFT JOIN order_items oi ON oi.order_id = o.id
GROUP BY o.id;
"""


def seed_practice_db(db_path: str, reset: bool = False) -> Dict[str, Any]:
    """Create (or reset) the built-in SQLite Practice Sandbox database."""
    target = Path(os.path.expanduser(db_path))
    target.parent.mkdir(parents=True, exist_ok=True)

    if not reset and target.is_file() and target.stat().st_size > 0:
        try:
            chk = sqlite3.connect(str(target), timeout=10)
            cnt = chk.execute(
                "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'"
            ).fetchone()[0]
            chk.close()
            if cnt > 0:
                return {"path": str(target), "seeded": False, "reset": False, "tables": cnt}
        except Exception:
            pass

    # If resetting, remove old file cleanly (plus WAL/SHM sidecars if any)
    if reset:
        for suf in ("", "-wal", "-shm", "-journal"):
            p = Path(str(target) + suf)
            if p.exists():
                p.unlink()

    conn = sqlite3.connect(str(target), timeout=15)
    try:
        conn.execute("PRAGMA foreign_keys = ON")
        conn.executescript(PRACTICE_SCHEMA_SQL)

        departments = [
            ("ENG", "Engineering", 450000),
            ("SLS", "Sales", 280000),
            ("SUP", "Support", 160000),
            ("PRD", "Product", 220000),
        ]
        conn.executemany(
            "INSERT INTO departments (code, name, budget) VALUES (?, ?, ?)", departments
        )

        employees = [
            ("ananya@acme.dev", "Ananya Sharma",  "VP Engineering",  1, None, 195000, "2020-03-10"),
            ("rohan@acme.dev",  "Rohan Verma",    "Staff Engineer",  1, 1,    155000, "2021-01-18"),
            ("maya@acme.dev",   "Maya Patel",     "Backend Engineer",1, 2,    128000, "2022-06-01"),
            ("liam@acme.dev",   "Liam Chen",      "Data Engineer",   1, 2,    134000, "2022-09-12"),
            ("sophia@acme.dev", "Sophia Reyes",   "VP Sales",        2, None, 178000, "2020-08-05"),
            ("arjun@acme.dev",  "Arjun Nair",     "Account Exec",    2, 5,    112000, "2021-11-22"),
            ("elena@acme.dev",  "Elena Novak",    "Account Exec",    2, 5,    106000, "2023-02-14"),
            ("kabir@acme.dev",  "Kabir Mehta",    "Support Lead",    3, None, 102000, "2021-04-03"),
            ("nora@acme.dev",   "Nora Lind",      "Support Specialist",3, 8,  78000,  "2023-07-19"),
            ("dev@acme.dev",    "Dev Kulkarni",   "Product Manager", 4, None, 142000, "2021-09-01"),
        ]
        conn.executemany(
            "INSERT INTO employees (email, full_name, role, department_id, manager_id, salary, hired_at) "
            "VALUES (?, ?, ?, ?, ?, ?, ?)",
            employees,
        )

        customers = [
            ("aarav@example.com",  "Aarav Joshi",    "Bengaluru", "India",   "enterprise", "2024-01-12"),
            ("priya@example.com",  "Priya Menon",    "Mumbai",    "India",   "pro",        "2024-02-05"),
            ("noah@example.com",   "Noah Brooks",    "Austin",    "USA",     "enterprise", "2024-02-20"),
            ("emma@example.com",   "Emma Walsh",     "London",    "UK",      "pro",        "2024-03-11"),
            ("lucas@example.com",  "Lucas Meyer",    "Berlin",    "Germany", "free",       "2024-03-28"),
            ("yuki@example.com",   "Yuki Tanaka",    "Tokyo",     "Japan",   "enterprise", "2024-04-09"),
            ("ishaan@example.com", "Ishaan Gupta",   "Delhi",     "India",   "pro",        "2024-05-14"),
            ("olivia@example.com", "Olivia Park",    "Toronto",   "Canada",  "free",       "2024-06-01"),
            ("mateo@example.com",  "Mateo Silva",    "Madrid",    "Spain",   "pro",        "2024-07-03"),
            ("chloe@example.com",  "Chloe Laurent",  "Paris",     "France",  "free",       "2024-08-19"),
            ("zain@example.com",   "Zain Khan",      "Hyderabad", "India",   "enterprise", "2024-09-02"),
            ("hannah@example.com", "Hannah Abbott",  "Seattle",   "USA",     "pro",        "2024-10-15"),
        ]
        conn.executemany(
            "INSERT INTO customers (email, name, city, country, tier, created_at) VALUES (?, ?, ?, ?, ?, ?)",
            customers,
        )

        categories = [
            ("analytics", "Analytics"),
            ("cloud",     "Cloud Infra"),
            ("security",  "Security"),
            ("devtools",  "Developer Tools"),
            ("hardware",  "Hardware"),
        ]
        conn.executemany("INSERT INTO categories (slug, name) VALUES (?, ?)", categories)

        products = [
            ("AN-101", "Pulse BI Pro",        1, 49.0,  999, 1),
            ("AN-102", "QueryLens Cloud",     1, 99.0,  999, 1),
            ("CL-201", "EdgeNode Mini",       2, 199.0, 42,  1),
            ("CL-202", "ClusterScale Pack",   2, 499.0, 18,  1),
            ("SC-301", "VaultGuard SSO",      3, 149.0, 999, 1),
            ("SC-302", "AuditTrail Pro",      3, 79.0,  999, 1),
            ("DT-401", "LiteDeploy CLI",      4, 29.0,  999, 1),
            ("DT-402", "SchemaSync Studio",   4, 59.0,  999, 1),
            ("DT-403", "Legacy Diff Tool",    4, 19.0,  0,   0),
            ("HW-501", "USB-C KeyFob Pro",    5, 65.0,  120, 1),
            ("HW-502", "DeskDock Ultra",      5, 189.0, 34,  1),
            ("HW-503", "ErgoKey 75%",         5, 159.0, 27,  1),
        ]
        conn.executemany(
            "INSERT INTO products (sku, name, category_id, price, stock, active) VALUES (?, ?, ?, ?, ?, ?)",
            products,
        )

        tags = [("bestseller",), ("enterprise",), ("new",), ("saas",), ("open-source",), ("bundle",)]
        conn.executemany("INSERT INTO tags (name) VALUES (?)", tags)

        product_tags = [
            (1, 1), (1, 4), (2, 2), (2, 4), (3, 3), (4, 2), (4, 6),
            (5, 1), (5, 2), (5, 4), (6, 4), (7, 1), (7, 5), (8, 3), (8, 4),
            (10, 1), (11, 6), (12, 1), (12, 3),
        ]
        conn.executemany("INSERT INTO product_tags (product_id, tag_id) VALUES (?, ?)", product_tags)

        # Orders + items (computed totals stay consistent!)
        raw_orders = [
            (1,  6, "shipped",  "2025-01-04", [(2, 3, 99.0),  (5, 2, 149.0)]),
            (2,  6, "paid",     "2025-01-09", [(1, 2, 49.0),  (7, 1, 29.0)]),
            (3,  7, "shipped",  "2025-01-15", [(4, 1, 499.0), (10, 5, 65.0)]),
            (4,  7, "paid",     "2025-01-22", [(8, 2, 59.0),  (12, 1, 159.0)]),
            (5,  6, "refunded", "2025-01-27", [(7, 1, 29.0)]),
            (6,  5, "shipped",  "2025-02-02", [(4, 2, 499.0), (5, 3, 149.0), (6, 2, 79.0)]),
            (7,  6, "paid",     "2025-02-08", [(1, 4, 49.0),  (11, 1, 189.0)]),
            (8,  7, "pending",  "2025-02-14", [(7, 2, 29.0)]),
            (9,  7, "shipped",  "2025-02-19", [(3, 2, 199.0), (10, 2, 65.0)]),
            (10, 6, "pending",  "2025-02-23", [(12, 1, 159.0)]),
            (11, 5, "shipped",  "2025-03-01", [(2, 5, 99.0),  (4, 1, 499.0), (5, 2, 149.0)]),
            (12, 7, "paid",     "2025-03-06", [(1, 1, 49.0),  (8, 3, 59.0)]),
            (1,  5, "paid",     "2025-03-10", [(11, 2, 189.0), (12, 2, 159.0)]),
            (3,  6, "shipped",  "2025-03-14", [(2, 2, 99.0),  (6, 4, 79.0)]),
            (6,  5, "paid",     "2025-03-19", [(3, 3, 199.0), (10, 4, 65.0)]),
            (11, 6, "shipped",  "2025-03-22", [(6, 2, 79.0),  (8, 2, 59.0)]),
            (2,  7, "refunded", "2025-03-25", [(12, 1, 159.0)]),
            (4,  6, "pending",  "2025-03-29", [(1, 3, 49.0),  (7, 2, 29.0)]),
        ]
        for cust_id, rep_id, status, dt, items in raw_orders:
            total = round(sum(q * p for _, q, p in items), 2)
            cur = conn.execute(
                "INSERT INTO orders (customer_id, sales_rep_id, status, ordered_at, total_amount) "
                "VALUES (?, ?, ?, ?, ?)",
                (cust_id, rep_id, status, dt, total),
            )
            oid = cur.lastrowid
            conn.executemany(
                "INSERT INTO order_items (order_id, product_id, quantity, unit_price) VALUES (?, ?, ?, ?)",
                [(oid, pid, q, p) for pid, q, p in items],
            )

        reviews = [
            (1,  2,  5, "Clean dashboards and super fast filtering.", "2025-01-12"),
            (2,  1,  5, "QueryLens cut our debugging time in half.",  "2025-01-18"),
            (4,  3,  4, "Great scaling, docs could be clearer.",      "2025-01-25"),
            (5,  6,  5, "SSO setup took ten minutes.",                "2025-02-10"),
            (7,  4,  4, "Lightweight CLI, works reliably in CI.",     "2025-02-16"),
            (8,  12, 5, "Best schema diff workflow we have used.",    "2025-03-09"),
            (10, 3,  5, "Solid build quality.",                       "2025-01-30"),
            (11, 7,  4, "Single cable setup is great.",               "2025-02-20"),
            (12, 4,  5, "Tactile feel is amazing.",                   "2025-02-01"),
            (12, 2,  2, "Had to return due to layout preference.",    "2025-03-26"),
        ]
        conn.executemany(
            "INSERT INTO reviews (product_id, customer_id, rating, comment, created_at) VALUES (?, ?, ?, ?, ?)",
            reviews,
        )

        conn.commit()
        tbl_cnt = conn.execute(
            "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'"
        ).fetchone()[0]
        total_rows = (
            len(departments) + len(employees) + len(customers) + len(categories)
            + len(products) + len(product_tags) + len(tags) + len(raw_orders)
            + sum(len(x[4]) for x in raw_orders) + len(reviews)
        )
        return {"path": str(target), "seeded": True, "reset": reset, "tables": tbl_cnt, "rows": total_rows}
    finally:
        conn.close()


def _get_practice_rows() -> Dict[str, Any]:
    """Canonical 10-table practice dataset shared by every sandbox SQL engine."""
    departments = [
        ("ENG", "Engineering", 450000),
        ("SLS", "Sales", 280000),
        ("SUP", "Support", 160000),
        ("PRD", "Product", 220000),
    ]
    employees = [
        ("ananya@acme.dev", "Ananya Sharma",  "VP Engineering",     1, None, 195000, "2020-03-10"),
        ("rohan@acme.dev",  "Rohan Verma",    "Staff Engineer",     1, 1,    155000, "2021-01-18"),
        ("maya@acme.dev",   "Maya Patel",     "Backend Engineer",   1, 2,    128000, "2022-06-01"),
        ("liam@acme.dev",   "Liam Chen",      "Data Engineer",      1, 2,    134000, "2022-09-12"),
        ("sophia@acme.dev", "Sophia Reyes",   "VP Sales",           2, None, 178000, "2020-08-05"),
        ("arjun@acme.dev",  "Arjun Nair",     "Account Exec",       2, 5,    112000, "2021-11-22"),
        ("elena@acme.dev",  "Elena Novak",    "Account Exec",       2, 5,    106000, "2023-02-14"),
        ("kabir@acme.dev",  "Kabir Mehta",    "Support Lead",       3, None, 102000, "2021-04-03"),
        ("nora@acme.dev",   "Nora Lind",      "Support Specialist", 3, 8,    78000,  "2023-07-19"),
        ("dev@acme.dev",    "Dev Kulkarni",   "Product Manager",    4, None, 142000, "2021-09-01"),
    ]
    customers = [
        ("aarav@example.com",  "Aarav Joshi",    "Bengaluru", "India",   "enterprise", "2024-01-12"),
        ("priya@example.com",  "Priya Menon",    "Mumbai",    "India",   "pro",        "2024-02-05"),
        ("noah@example.com",   "Noah Brooks",    "Austin",    "USA",     "enterprise", "2024-02-20"),
        ("emma@example.com",   "Emma Walsh",     "London",    "UK",      "pro",        "2024-03-11"),
        ("lucas@example.com",  "Lucas Meyer",    "Berlin",    "Germany", "free",       "2024-03-28"),
        ("yuki@example.com",   "Yuki Tanaka",    "Tokyo",     "Japan",   "enterprise", "2024-04-09"),
        ("ishaan@example.com", "Ishaan Gupta",   "Delhi",     "India",   "pro",        "2024-05-14"),
        ("olivia@example.com", "Olivia Park",    "Toronto",   "Canada",  "free",       "2024-06-01"),
        ("mateo@example.com",  "Mateo Silva",    "Madrid",    "Spain",   "pro",        "2024-07-03"),
        ("chloe@example.com",  "Chloe Laurent",  "Paris",     "France",  "free",       "2024-08-19"),
        ("zain@example.com",   "Zain Khan",      "Hyderabad", "India",   "enterprise", "2024-09-02"),
        ("hannah@example.com", "Hannah Abbott",  "Seattle",   "USA",     "pro",        "2024-10-15"),
    ]
    categories = [
        ("analytics", "Analytics"),
        ("cloud",     "Cloud Infra"),
        ("security",  "Security"),
        ("devtools",  "Developer Tools"),
        ("hardware",  "Hardware"),
    ]
    products = [
        ("AN-101", "Pulse BI Pro",        1, 49.0,  999, 1),
        ("AN-102", "QueryLens Cloud",     1, 99.0,  999, 1),
        ("CL-201", "EdgeNode Mini",       2, 199.0, 42,  1),
        ("CL-202", "ClusterScale Pack",   2, 499.0, 18,  1),
        ("SC-301", "VaultGuard SSO",      3, 149.0, 999, 1),
        ("SC-302", "AuditTrail Pro",      3, 79.0,  999, 1),
        ("DT-401", "LiteDeploy CLI",      4, 29.0,  999, 1),
        ("DT-402", "SchemaSync Studio",   4, 59.0,  999, 1),
        ("DT-403", "Legacy Diff Tool",    4, 19.0,  0,   0),
        ("HW-501", "USB-C KeyFob Pro",    5, 65.0,  120, 1),
        ("HW-502", "DeskDock Ultra",      5, 189.0, 34,  1),
        ("HW-503", "ErgoKey 75%",         5, 159.0, 27,  1),
    ]
    tags = [("bestseller",), ("enterprise",), ("new",), ("saas",), ("open-source",), ("bundle",)]
    product_tags = [
        (1, 1), (1, 4), (2, 2), (2, 4), (3, 3), (4, 2), (4, 6),
        (5, 1), (5, 2), (5, 4), (6, 4), (7, 1), (7, 5), (8, 3), (8, 4),
        (10, 1), (11, 6), (12, 1), (12, 3),
    ]
    raw_orders = [
        (1,  6, "shipped",  "2025-01-04", [(2, 3, 99.0),  (5, 2, 149.0)]),
        (2,  6, "paid",     "2025-01-09", [(1, 2, 49.0),  (7, 1, 29.0)]),
        (3,  7, "shipped",  "2025-01-15", [(4, 1, 499.0), (10, 5, 65.0)]),
        (4,  7, "paid",     "2025-01-22", [(8, 2, 59.0),  (12, 1, 159.0)]),
        (5,  6, "refunded", "2025-01-27", [(7, 1, 29.0)]),
        (6,  5, "shipped",  "2025-02-02", [(4, 2, 499.0), (5, 3, 149.0), (6, 2, 79.0)]),
        (7,  6, "paid",     "2025-02-08", [(1, 4, 49.0),  (11, 1, 189.0)]),
        (8,  7, "pending",  "2025-02-14", [(7, 2, 29.0)]),
        (9,  7, "shipped",  "2025-02-19", [(3, 2, 199.0), (10, 2, 65.0)]),
        (10, 6, "pending",  "2025-02-23", [(12, 1, 159.0)]),
        (11, 5, "shipped",  "2025-03-01", [(2, 5, 99.0),  (4, 1, 499.0), (5, 2, 149.0)]),
        (12, 7, "paid",     "2025-03-06", [(1, 1, 49.0),  (8, 3, 59.0)]),
        (1,  5, "paid",     "2025-03-10", [(11, 2, 189.0), (12, 2, 159.0)]),
        (3,  6, "shipped",  "2025-03-14", [(2, 2, 99.0),  (6, 4, 79.0)]),
        (6,  5, "paid",     "2025-03-19", [(3, 3, 199.0), (10, 4, 65.0)]),
        (11, 6, "shipped",  "2025-03-22", [(6, 2, 79.0),  (8, 2, 59.0)]),
        (2,  7, "refunded", "2025-03-25", [(12, 1, 159.0)]),
        (4,  6, "pending",  "2025-03-29", [(1, 3, 49.0),  (7, 2, 29.0)]),
    ]
    orders = []
    order_items = []
    for idx, (cust_id, rep_id, status, dt, items) in enumerate(raw_orders, start=1):
        total = round(sum(q * p for _, q, p in items), 2)
        orders.append((idx, cust_id, rep_id, status, dt, total))
        for pid, q, p in items:
            order_items.append((idx, pid, q, p))
    reviews = [
        (1,  2,  5, "Clean dashboards and super fast filtering.", "2025-01-12"),
        (2,  1,  5, "QueryLens cut our debugging time in half.",  "2025-01-18"),
        (4,  3,  4, "Great scaling, docs could be clearer.",      "2025-01-25"),
        (5,  6,  5, "SSO setup took ten minutes.",                "2025-02-10"),
        (7,  4,  4, "Lightweight CLI, works reliably in CI.",     "2025-02-16"),
        (8,  12, 5, "Best schema diff workflow we have used.",    "2025-03-09"),
        (10, 3,  5, "Solid build quality.",                       "2025-01-30"),
        (11, 7,  4, "Single cable setup is great.",               "2025-02-20"),
        (12, 4,  5, "Tactile feel is amazing.",                   "2025-02-01"),
        (12, 2,  2, "Had to return due to layout preference.",    "2025-03-26"),
    ]
    total_rows = (
        len(departments) + len(employees) + len(customers) + len(categories)
        + len(products) + len(tags) + len(product_tags) + len(orders)
        + len(order_items) + len(reviews)
    )
    return {
        "departments": departments, "employees": employees, "customers": customers,
        "categories": categories, "products": products, "tags": tags,
        "product_tags": product_tags, "orders": orders, "order_items": order_items,
        "reviews": reviews, "total_rows": total_rows,
    }


def _dialect_sandbox_ddl(engine: str) -> List[str]:
    """Return ordered DDL statements to create the 10-table practice schema for any engine."""
    if engine == "duckdb":
        return [
            "CREATE TABLE departments (id INTEGER PRIMARY KEY, code VARCHAR NOT NULL UNIQUE, name VARCHAR NOT NULL, budget DOUBLE NOT NULL DEFAULT 0)",
            "CREATE TABLE employees (id INTEGER PRIMARY KEY, email VARCHAR NOT NULL UNIQUE, full_name VARCHAR NOT NULL, role VARCHAR NOT NULL, department_id INTEGER NOT NULL REFERENCES departments(id), manager_id INTEGER REFERENCES employees(id), salary DOUBLE NOT NULL, hired_at DATE NOT NULL)",
            "CREATE TABLE customers (id INTEGER PRIMARY KEY, email VARCHAR NOT NULL UNIQUE, name VARCHAR NOT NULL, city VARCHAR NOT NULL, country VARCHAR NOT NULL, tier VARCHAR NOT NULL CHECK (tier IN ('free','pro','enterprise')), created_at DATE NOT NULL)",
            "CREATE TABLE categories (id INTEGER PRIMARY KEY, slug VARCHAR NOT NULL UNIQUE, name VARCHAR NOT NULL)",
            "CREATE TABLE products (id INTEGER PRIMARY KEY, sku VARCHAR NOT NULL UNIQUE, name VARCHAR NOT NULL, category_id INTEGER NOT NULL REFERENCES categories(id), price DOUBLE NOT NULL, stock INTEGER NOT NULL DEFAULT 0, active BOOLEAN NOT NULL DEFAULT TRUE)",
            "CREATE TABLE orders (id INTEGER PRIMARY KEY, customer_id INTEGER NOT NULL REFERENCES customers(id), sales_rep_id INTEGER REFERENCES employees(id), status VARCHAR NOT NULL, ordered_at DATE NOT NULL, total_amount DOUBLE NOT NULL DEFAULT 0)",
            "CREATE TABLE order_items (id INTEGER PRIMARY KEY, order_id INTEGER NOT NULL REFERENCES orders(id), product_id INTEGER NOT NULL REFERENCES products(id), quantity INTEGER NOT NULL, unit_price DOUBLE NOT NULL)",
            "CREATE TABLE tags (id INTEGER PRIMARY KEY, name VARCHAR NOT NULL UNIQUE)",
            "CREATE TABLE product_tags (product_id INTEGER NOT NULL REFERENCES products(id), tag_id INTEGER NOT NULL REFERENCES tags(id), PRIMARY KEY (product_id, tag_id))",
            "CREATE TABLE reviews (id INTEGER PRIMARY KEY, product_id INTEGER NOT NULL REFERENCES products(id), customer_id INTEGER NOT NULL REFERENCES customers(id), rating INTEGER NOT NULL, comment VARCHAR, created_at DATE NOT NULL)",
            "CREATE VIEW v_order_summary AS SELECT o.id AS order_id, c.name AS customer_name, c.tier AS customer_tier, c.country, e.full_name AS sales_rep, o.status, o.ordered_at, COUNT(oi.id) AS line_items, COALESCE(SUM(oi.quantity * oi.unit_price), 0) AS computed_total FROM orders o JOIN customers c ON c.id = o.customer_id LEFT JOIN employees e ON e.id = o.sales_rep_id LEFT JOIN order_items oi ON oi.order_id = o.id GROUP BY o.id, c.name, c.tier, c.country, e.full_name, o.status, o.ordered_at",
        ]
    if engine == "postgres":
        return [
            "CREATE TABLE departments (id INTEGER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, code TEXT NOT NULL UNIQUE, name TEXT NOT NULL, budget NUMERIC(12,2) NOT NULL DEFAULT 0)",
            "CREATE TABLE employees (id INTEGER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, email TEXT NOT NULL UNIQUE, full_name TEXT NOT NULL, role TEXT NOT NULL, department_id INTEGER NOT NULL REFERENCES departments(id), manager_id INTEGER REFERENCES employees(id), salary NUMERIC(12,2) NOT NULL, hired_at DATE NOT NULL)",
            "CREATE TABLE customers (id INTEGER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, email TEXT NOT NULL UNIQUE, name TEXT NOT NULL, city TEXT NOT NULL, country TEXT NOT NULL, tier TEXT NOT NULL CHECK (tier IN ('free','pro','enterprise')), created_at DATE NOT NULL)",
            "CREATE TABLE categories (id INTEGER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, slug TEXT NOT NULL UNIQUE, name TEXT NOT NULL)",
            "CREATE TABLE products (id INTEGER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, sku TEXT NOT NULL UNIQUE, name TEXT NOT NULL, category_id INTEGER NOT NULL REFERENCES categories(id), price NUMERIC(10,2) NOT NULL CHECK (price >= 0), stock INTEGER NOT NULL DEFAULT 0, active BOOLEAN NOT NULL DEFAULT TRUE)",
            "CREATE TABLE orders (id INTEGER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, customer_id INTEGER NOT NULL REFERENCES customers(id), sales_rep_id INTEGER REFERENCES employees(id), status TEXT NOT NULL CHECK (status IN ('pending','paid','shipped','refunded')), ordered_at DATE NOT NULL, total_amount NUMERIC(12,2) NOT NULL DEFAULT 0)",
            "CREATE TABLE order_items (id INTEGER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, order_id INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE, product_id INTEGER NOT NULL REFERENCES products(id), quantity INTEGER NOT NULL CHECK (quantity > 0), unit_price NUMERIC(10,2) NOT NULL)",
            "CREATE TABLE tags (id INTEGER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, name TEXT NOT NULL UNIQUE)",
            "CREATE TABLE product_tags (product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE, tag_id INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE, PRIMARY KEY (product_id, tag_id))",
            "CREATE TABLE reviews (id INTEGER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE, customer_id INTEGER NOT NULL REFERENCES customers(id), rating INTEGER NOT NULL CHECK (rating BETWEEN 1 AND 5), comment TEXT, created_at DATE NOT NULL)",
            "CREATE INDEX idx_employees_dept ON employees(department_id)",
            "CREATE INDEX idx_orders_customer ON orders(customer_id)",
            "CREATE INDEX idx_orders_status ON orders(status)",
            "CREATE INDEX idx_order_items_order ON order_items(order_id)",
            "CREATE INDEX idx_products_category ON products(category_id)",
            "CREATE VIEW v_order_summary AS SELECT o.id AS order_id, c.name AS customer_name, c.tier AS customer_tier, c.country, e.full_name AS sales_rep, o.status, o.ordered_at, COUNT(oi.id) AS line_items, COALESCE(SUM(oi.quantity * oi.unit_price), 0) AS computed_total FROM orders o JOIN customers c ON c.id = o.customer_id LEFT JOIN employees e ON e.id = o.sales_rep_id LEFT JOIN order_items oi ON oi.order_id = o.id GROUP BY o.id, c.name, c.tier, c.country, e.full_name, o.status, o.ordered_at",
        ]
    if engine == "mysql":
        return [
            "CREATE TABLE departments (id INT AUTO_INCREMENT PRIMARY KEY, code VARCHAR(32) NOT NULL UNIQUE, name VARCHAR(120) NOT NULL, budget DECIMAL(12,2) NOT NULL DEFAULT 0) ENGINE=InnoDB",
            "CREATE TABLE employees (id INT AUTO_INCREMENT PRIMARY KEY, email VARCHAR(190) NOT NULL UNIQUE, full_name VARCHAR(150) NOT NULL, role VARCHAR(120) NOT NULL, department_id INT NOT NULL, manager_id INT NULL, salary DECIMAL(12,2) NOT NULL, hired_at DATE NOT NULL, FOREIGN KEY (department_id) REFERENCES departments(id), FOREIGN KEY (manager_id) REFERENCES employees(id)) ENGINE=InnoDB",
            "CREATE TABLE customers (id INT AUTO_INCREMENT PRIMARY KEY, email VARCHAR(190) NOT NULL UNIQUE, name VARCHAR(150) NOT NULL, city VARCHAR(120) NOT NULL, country VARCHAR(120) NOT NULL, tier ENUM('free','pro','enterprise') NOT NULL, created_at DATE NOT NULL) ENGINE=InnoDB",
            "CREATE TABLE categories (id INT AUTO_INCREMENT PRIMARY KEY, slug VARCHAR(80) NOT NULL UNIQUE, name VARCHAR(120) NOT NULL) ENGINE=InnoDB",
            "CREATE TABLE products (id INT AUTO_INCREMENT PRIMARY KEY, sku VARCHAR(64) NOT NULL UNIQUE, name VARCHAR(150) NOT NULL, category_id INT NOT NULL, price DECIMAL(10,2) NOT NULL, stock INT NOT NULL DEFAULT 0, active TINYINT(1) NOT NULL DEFAULT 1, FOREIGN KEY (category_id) REFERENCES categories(id)) ENGINE=InnoDB",
            "CREATE TABLE orders (id INT AUTO_INCREMENT PRIMARY KEY, customer_id INT NOT NULL, sales_rep_id INT NULL, status ENUM('pending','paid','shipped','refunded') NOT NULL, ordered_at DATE NOT NULL, total_amount DECIMAL(12,2) NOT NULL DEFAULT 0, FOREIGN KEY (customer_id) REFERENCES customers(id), FOREIGN KEY (sales_rep_id) REFERENCES employees(id)) ENGINE=InnoDB",
            "CREATE TABLE order_items (id INT AUTO_INCREMENT PRIMARY KEY, order_id INT NOT NULL, product_id INT NOT NULL, quantity INT NOT NULL, unit_price DECIMAL(10,2) NOT NULL, FOREIGN KEY (order_id) REFERENCES orders(id) ON DELETE CASCADE, FOREIGN KEY (product_id) REFERENCES products(id)) ENGINE=InnoDB",
            "CREATE TABLE tags (id INT AUTO_INCREMENT PRIMARY KEY, name VARCHAR(80) NOT NULL UNIQUE) ENGINE=InnoDB",
            "CREATE TABLE product_tags (product_id INT NOT NULL, tag_id INT NOT NULL, PRIMARY KEY (product_id, tag_id), FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE, FOREIGN KEY (tag_id) REFERENCES tags(id) ON DELETE CASCADE) ENGINE=InnoDB",
            "CREATE TABLE reviews (id INT AUTO_INCREMENT PRIMARY KEY, product_id INT NOT NULL, customer_id INT NOT NULL, rating INT NOT NULL, comment TEXT, created_at DATE NOT NULL, FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE, FOREIGN KEY (customer_id) REFERENCES customers(id)) ENGINE=InnoDB",
            "CREATE INDEX idx_orders_customer ON orders(customer_id)",
            "CREATE INDEX idx_orders_status ON orders(status)",
            "CREATE INDEX idx_order_items_order ON order_items(order_id)",
            "CREATE INDEX idx_products_category ON products(category_id)",
            "CREATE VIEW v_order_summary AS SELECT o.id AS order_id, c.name AS customer_name, c.tier AS customer_tier, c.country, e.full_name AS sales_rep, o.status, o.ordered_at, COUNT(oi.id) AS line_items, COALESCE(SUM(oi.quantity * oi.unit_price), 0) AS computed_total FROM orders o JOIN customers c ON c.id = o.customer_id LEFT JOIN employees e ON e.id = o.sales_rep_id LEFT JOIN order_items oi ON oi.order_id = o.id GROUP BY o.id, c.name, c.tier, c.country, e.full_name, o.status, o.ordered_at",
        ]
    if engine == "mssql":
        return [
            "CREATE TABLE departments (id INT IDENTITY(1,1) PRIMARY KEY, code NVARCHAR(32) NOT NULL UNIQUE, name NVARCHAR(120) NOT NULL, budget DECIMAL(12,2) NOT NULL DEFAULT 0)",
            "CREATE TABLE employees (id INT IDENTITY(1,1) PRIMARY KEY, email NVARCHAR(190) NOT NULL UNIQUE, full_name NVARCHAR(150) NOT NULL, role NVARCHAR(120) NOT NULL, department_id INT NOT NULL REFERENCES departments(id), manager_id INT NULL REFERENCES employees(id), salary DECIMAL(12,2) NOT NULL, hired_at DATE NOT NULL)",
            "CREATE TABLE customers (id INT IDENTITY(1,1) PRIMARY KEY, email NVARCHAR(190) NOT NULL UNIQUE, name NVARCHAR(150) NOT NULL, city NVARCHAR(120) NOT NULL, country NVARCHAR(120) NOT NULL, tier NVARCHAR(20) NOT NULL CHECK (tier IN ('free','pro','enterprise')), created_at DATE NOT NULL)",
            "CREATE TABLE categories (id INT IDENTITY(1,1) PRIMARY KEY, slug NVARCHAR(80) NOT NULL UNIQUE, name NVARCHAR(120) NOT NULL)",
            "CREATE TABLE products (id INT IDENTITY(1,1) PRIMARY KEY, sku NVARCHAR(64) NOT NULL UNIQUE, name NVARCHAR(150) NOT NULL, category_id INT NOT NULL REFERENCES categories(id), price DECIMAL(10,2) NOT NULL, stock INT NOT NULL DEFAULT 0, active BIT NOT NULL DEFAULT 1)",
            "CREATE TABLE orders (id INT IDENTITY(1,1) PRIMARY KEY, customer_id INT NOT NULL REFERENCES customers(id), sales_rep_id INT NULL REFERENCES employees(id), status NVARCHAR(20) NOT NULL CHECK (status IN ('pending','paid','shipped','refunded')), ordered_at DATE NOT NULL, total_amount DECIMAL(12,2) NOT NULL DEFAULT 0)",
            "CREATE TABLE order_items (id INT IDENTITY(1,1) PRIMARY KEY, order_id INT NOT NULL REFERENCES orders(id) ON DELETE CASCADE, product_id INT NOT NULL REFERENCES products(id), quantity INT NOT NULL, unit_price DECIMAL(10,2) NOT NULL)",
            "CREATE TABLE tags (id INT IDENTITY(1,1) PRIMARY KEY, name NVARCHAR(80) NOT NULL UNIQUE)",
            "CREATE TABLE product_tags (product_id INT NOT NULL REFERENCES products(id) ON DELETE CASCADE, tag_id INT NOT NULL REFERENCES tags(id) ON DELETE CASCADE, PRIMARY KEY (product_id, tag_id))",
            "CREATE TABLE reviews (id INT IDENTITY(1,1) PRIMARY KEY, product_id INT NOT NULL REFERENCES products(id) ON DELETE CASCADE, customer_id INT NOT NULL REFERENCES customers(id), rating INT NOT NULL CHECK (rating BETWEEN 1 AND 5), comment NVARCHAR(MAX), created_at DATE NOT NULL)",
            "CREATE INDEX idx_orders_customer ON orders(customer_id)",
            "CREATE INDEX idx_orders_status ON orders(status)",
            "CREATE VIEW v_order_summary AS SELECT o.id AS order_id, c.name AS customer_name, c.tier AS customer_tier, c.country, e.full_name AS sales_rep, o.status, o.ordered_at, COUNT(oi.id) AS line_items, COALESCE(SUM(oi.quantity * oi.unit_price), 0) AS computed_total FROM orders o JOIN customers c ON c.id = o.customer_id LEFT JOIN employees e ON e.id = o.sales_rep_id LEFT JOIN order_items oi ON oi.order_id = o.id GROUP BY o.id, c.name, c.tier, c.country, e.full_name, o.status, o.ordered_at",
        ]
    raise ValueError(f"Unsupported sandbox engine: {engine}")


_DROP_ORDER = [
    "reviews", "product_tags", "tags", "order_items", "orders",
    "products", "categories", "customers", "employees", "departments",
]


def _seed_server_rows(cur: Any, engine: str, ph: str, data: Dict[str, Any]) -> None:
    bool_map = (lambda v: bool(v)) if engine in ("postgres", "duckdb") else (lambda v: v)
    def run_many(table_cols: str, vals: List[tuple]) -> None:
        ncols = len(vals[0])
        placeholders = ", ".join([ph] * ncols)
        cur.executemany(f"INSERT INTO {table_cols} VALUES ({placeholders})", vals)

    if engine == "duckdb":
        run_many("departments (id, code, name, budget)", [(i, *r) for i, r in enumerate(data["departments"], 1)])
        run_many("employees (id, email, full_name, role, department_id, manager_id, salary, hired_at)", [(i, *r) for i, r in enumerate(data["employees"], 1)])
        run_many("customers (id, email, name, city, country, tier, created_at)", [(i, *r) for i, r in enumerate(data["customers"], 1)])
        run_many("categories (id, slug, name)", [(i, *r) for i, r in enumerate(data["categories"], 1)])
        run_many("products (id, sku, name, category_id, price, stock, active)", [(i, r[0], r[1], r[2], r[3], r[4], bool_map(r[5])) for i, r in enumerate(data["products"], 1)])
        run_many("tags (id, name)", [(i, *r) for i, r in enumerate(data["tags"], 1)])
        run_many("product_tags (product_id, tag_id)", data["product_tags"])
        run_many("orders (id, customer_id, sales_rep_id, status, ordered_at, total_amount)", data["orders"])
        run_many("order_items (id, order_id, product_id, quantity, unit_price)", [(i, *r) for i, r in enumerate(data["order_items"], 1)])
        run_many("reviews (id, product_id, customer_id, rating, comment, created_at)", [(i, *r) for i, r in enumerate(data["reviews"], 1)])
    else:
        run_many("departments (code, name, budget)", data["departments"])
        run_many("employees (email, full_name, role, department_id, manager_id, salary, hired_at)", data["employees"])
        run_many("customers (email, name, city, country, tier, created_at)", data["customers"])
        run_many("categories (slug, name)", data["categories"])
        run_many("products (sku, name, category_id, price, stock, active)", [(r[0], r[1], r[2], r[3], r[4], bool_map(r[5])) for r in data["products"]])
        run_many("tags (name)", data["tags"])
        run_many("product_tags (product_id, tag_id)", data["product_tags"])
        run_many("orders (customer_id, sales_rep_id, status, ordered_at, total_amount)", [(r[1], r[2], r[3], r[4], r[5]) for r in data["orders"]])
        run_many("order_items (order_id, product_id, quantity, unit_price)", data["order_items"])
        run_many("reviews (product_id, customer_id, rating, comment, created_at)", data["reviews"])


def seed_sandbox(engine: str, cfg_or_path: Any, reset: bool = False) -> Dict[str, Any]:
    """Seed (or reset) a flexible Practice Sandbox for sqlite, duckdb, postgres, mysql, or mssql."""
    eng = (engine or "sqlite").lower().strip()
    if eng == "sqlite":
        path = cfg_or_path if isinstance(cfg_or_path, str) else (cfg_or_path.get("database") or cfg_or_path.get("uri") or "")
        return seed_practice_db(path, reset=reset)

    cfg = cfg_or_path if isinstance(cfg_or_path, dict) else {"uri": str(cfg_or_path), "database": str(cfg_or_path)}
    data = _get_practice_rows()

    if eng == "duckdb":
        if not HAS_DUCKDB:
            raise RuntimeError("duckdb is not installed. Run: pip install duckdb")
        target = Path(os.path.expanduser(cfg.get("database") or cfg.get("uri") or ""))
        target.parent.mkdir(parents=True, exist_ok=True)
        if not reset and target.is_file() and target.stat().st_size > 0:
            chk = duckdb.connect(str(target))
            try:
                cnt = chk.execute("SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='main' AND table_type='BASE TABLE'").fetchone()[0]
                if cnt > 0:
                    return {"engine": "duckdb", "path": str(target), "seeded": False, "reset": False, "tables": cnt}
            finally:
                chk.close()
        if reset and target.exists():
            target.unlink()
        conn = duckdb.connect(str(target))
        try:
            for stmt in _dialect_sandbox_ddl("duckdb"):
                conn.execute(stmt)
            _seed_server_rows(conn, "duckdb", "?", data)
            return {"engine": "duckdb", "path": str(target), "seeded": True, "reset": reset, "tables": 10, "rows": data["total_rows"]}
        finally:
            conn.close()

    if eng == "mssql":
        # Connect to `master` first when seeding so CREATE DATABASE works on a fresh container
        target_db = cfg.get("database") or "practice"
        seed_cfg = {**cfg, "engine": eng, "database": "master", "uri": "", "is_practice": False}
    else:
        target_db = cfg.get("database") or "practice"
        seed_cfg = {**cfg, "engine": eng, "is_practice": False}
    sess = ConnectionSession("_seed", seed_cfg)
    sess.connect()
    try:
        cur = sess.conn.cursor()
        if eng == "postgres":
            cur.execute("SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE'")
            cnt = cur.fetchone()[0]
            if not reset and cnt > 0:
                return {"engine": "postgres", "seeded": False, "reset": False, "tables": cnt}
            # Drop ALL views and base tables (including user-created practice objects!)
            cur.execute("SELECT table_name FROM information_schema.views WHERE table_schema = 'public'")
            for (vname,) in cur.fetchall():
                cur.execute(f"DROP VIEW IF EXISTS {quote_ident(vname, 'postgres')} CASCADE")
            cur.execute("SELECT table_name FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE'")
            for (tname,) in cur.fetchall():
                cur.execute(f"DROP TABLE IF EXISTS {quote_ident(tname, 'postgres')} CASCADE")
            for stmt in _dialect_sandbox_ddl("postgres"):
                cur.execute(stmt)
            _seed_server_rows(cur, "postgres", "%s", data)
            sess.conn.commit()
            return {"engine": "postgres", "seeded": True, "reset": reset, "tables": 10, "rows": data["total_rows"]}

        if eng == "mysql":
            cur.execute("SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = DATABASE() AND table_type = 'BASE TABLE'")
            cnt = cur.fetchone()[0]
            if not reset and cnt > 0:
                return {"engine": "mysql", "seeded": False, "reset": False, "tables": cnt}
            # Drop ALL views and base tables (including user-created practice tables like `abh`!)
            cur.execute("SET FOREIGN_KEY_CHECKS = 0")
            cur.execute("SELECT TABLE_NAME, TABLE_TYPE FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE()")
            for tname, ttype in cur.fetchall():
                qt = quote_ident(tname, "mysql")
                if "VIEW" in str(ttype).upper():
                    cur.execute(f"DROP VIEW IF EXISTS {qt}")
                else:
                    cur.execute(f"DROP TABLE IF EXISTS {qt}")
            cur.execute("SET FOREIGN_KEY_CHECKS = 1")
            for stmt in _dialect_sandbox_ddl("mysql"):
                cur.execute(stmt)
            _seed_server_rows(cur, "mysql", "%s", data)
            sess.conn.commit()
            return {"engine": "mysql", "seeded": True, "reset": reset, "tables": 10, "rows": data["total_rows"]}

        if eng == "mssql":
            # Ensure target database exists
            sess.conn.autocommit = True
            cur.execute(f"IF DB_ID(N'{target_db}') IS NULL CREATE DATABASE [{target_db}]")
            cur.execute(f"USE [{target_db}]")
            cur.execute("SELECT COUNT(*) FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_TYPE = 'BASE TABLE'")
            cnt = cur.fetchone()[0]
            if not reset and cnt > 0:
                return {"engine": "mssql", "seeded": False, "reset": False, "tables": cnt}
            # Drop ALL views, FK constraints, and base tables (including user-created practice objects!)
            cur.execute("SELECT TABLE_SCHEMA, TABLE_NAME FROM INFORMATION_SCHEMA.VIEWS")
            for vschema, vname in cur.fetchall():
                cur.execute(f"DROP VIEW {quote_ident(vschema, 'mssql')}.{quote_ident(vname, 'mssql')}")
            cur.execute("""
                SELECT OBJECT_SCHEMA_NAME(parent_object_id), OBJECT_NAME(parent_object_id), name
                FROM sys.foreign_keys
            """)
            for fschema, ftable, fname in cur.fetchall():
                cur.execute(f"ALTER TABLE {quote_ident(fschema, 'mssql')}.{quote_ident(ftable, 'mssql')} DROP CONSTRAINT {quote_ident(fname, 'mssql')}")
            cur.execute("SELECT TABLE_SCHEMA, TABLE_NAME FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_TYPE = 'BASE TABLE'")
            for tschema, tname in cur.fetchall():
                cur.execute(f"DROP TABLE {quote_ident(tschema, 'mssql')}.{quote_ident(tname, 'mssql')}")
            for stmt in _dialect_sandbox_ddl("mssql"):
                cur.execute(stmt)
            _seed_server_rows(cur, "mssql", "?", data)
            return {"engine": "mssql", "seeded": True, "reset": reset, "tables": 10, "rows": data["total_rows"]}

        raise ValueError(f"Unsupported sandbox engine: {eng}")
    finally:
        sess.close()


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


def strip_comments_keep_literals(sql: str) -> str:
    """Remove -- and /* */ SQL comments while preserving quoted string literals."""
    out: List[str] = []
    i, n = 0, len(sql)
    while i < n:
        ch = sql[i]
        if ch in ("'", '"'):
            quote = ch
            out.append(ch)
            i += 1
            while i < n:
                out.append(sql[i])
                if sql[i] == quote:
                    if i + 1 < n and sql[i + 1] == quote:
                        out.append(sql[i + 1])
                        i += 2
                        continue
                    i += 1
                    break
                i += 1
        elif ch == "-" and i + 1 < n and sql[i + 1] == "-":
            i += 2
            while i < n and sql[i] != "\n":
                i += 1
        elif ch == "/" and i + 1 < n and sql[i + 1] == "*":
            i += 2
            while i + 1 < n and not (sql[i] == "*" and sql[i + 1] == "/"):
                i += 1
            i += 2
            out.append(" ")
        else:
            out.append(ch)
            i += 1
    return "".join(out)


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
                if self.cfg.get("is_practice"):
                    seed_practice_db(db_path, reset=False)
            self.conn = sqlite3.connect(db_path, timeout=15, isolation_level=None)
            self.conn.execute("PRAGMA foreign_keys = ON")
            self.version = f"SQLite {sqlite3.sqlite_version}"
        elif eng == "duckdb":
            if not HAS_DUCKDB:
                raise RuntimeError("duckdb is not installed. Run: pip install duckdb")
            db_path = self.database or ":memory:"
            if db_path != ":memory:":
                db_path = os.path.expanduser(db_path)
                if self.cfg.get("is_practice"):
                    seed_sandbox("duckdb", {"database": db_path}, reset=False)
            self.conn = duckdb.connect(db_path)
            self.version = f"DuckDB {getattr(duckdb, '__version__', '')}".strip()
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
        elif eng == "mssql":
            if not HAS_PYODBC:
                raise RuntimeError("pyodbc is not installed. Run: pip install pyodbc")
            # Build a proper ODBC connection string (never pass a mssql:// URI directly to pyodbc!)
            if self.uri and "DRIVER=" in self.uri.upper():
                cs = self.uri
            else:
                avail = list(pyodbc.drivers())
                drv = next(
                    (d for d in ("ODBC Driver 18 for SQL Server", "ODBC Driver 17 for SQL Server", "SQL Server") if d in avail),
                    "ODBC Driver 18 for SQL Server",
                )
                trust = "Encrypt=yes;TrustServerCertificate=yes;" if "18" in drv else ""
                db_name = self.database or "master"
                cs = (
                    f"DRIVER={{{drv}}};"
                    f"SERVER={self.host},{int(self.port or 1433)};"
                    f"DATABASE={db_name};UID={self.user};PWD={self.password};{trust}"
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
        if params:
            stmts = [sql]
        else:
            raw_stmts = split_statements(sql)
            stmts = [s for s in raw_stmts if strip_comments_keep_literals(s).strip()]
        results: List[Dict[str, Any]] = []
        schema_changed = False
        data_changed = False
        for stmt in stmts:
            t0 = time.perf_counter()
            clean_up = re.sub(r"\s+", " ", strip_comments_keep_literals(stmt)).strip().upper()
            is_ddl = bool(re.match(r"^(CREATE|ALTER|DROP|RENAME|TRUNCATE|USE|ATTACH|DETACH|COMMENT)\b", clean_up))
            is_dml = bool(re.match(r"^(INSERT|UPDATE|DELETE|REPLACE|MERGE)\b", clean_up))
            cur = self.conn.cursor()
            try:
                if params:
                    cur.execute(stmt, params)
                else:
                    cur.execute(stmt)
                elapsed_ms = round((time.perf_counter() - t0) * 1000, 2)
                if is_ddl:
                    schema_changed = True
                if is_dml:
                    data_changed = True
                # Keep self.database synced after USE <db> on MySQL / MSSQL
                if re.match(r"^USE\b", clean_up):
                    try:
                        if self.engine == "mysql":
                            cur.execute("SELECT DATABASE()")
                            r_db = cur.fetchone()
                            if r_db and r_db[0]:
                                self.database = str(r_db[0])
                        elif self.engine == "mssql":
                            cur.execute("SELECT DB_NAME()")
                            r_db = cur.fetchone()
                            if r_db and r_db[0]:
                                self.database = str(r_db[0])
                    except Exception:
                        pass
                    results.append({
                        "sql": stmt,
                        "columns": ["Active Database"],
                        "rows": [[self.database]],
                        "row_count": 1,
                        "truncated": False,
                        "affected": 0,
                        "elapsed_ms": elapsed_ms,
                    })
                    continue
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
        self._last_query_meta = {
            "schema_changed": schema_changed,
            "data_changed": data_changed,
            "active_db": self.database,
        }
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
        cur = self.conn.cursor()
        cur.execute("SELECT DATABASE()")
        live_db = cur.fetchone()
        db_name = str(live_db[0]) if (live_db and live_db[0]) else self.database
        self.database = db_name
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
        # Strip comments first (preserving string literals) so leading comments or semicolons
        # inside comments never leave SQLite/Postgres with an empty/incomplete statement.
        cleaned_all = strip_comments_keep_literals(sql or "")
        candidates = [s.strip().rstrip(";").strip() for s in split_statements(cleaned_all)]
        stmt = next((c for c in candidates if c), "")
        # Avoid double-prefixing if the user already wrote EXPLAIN / EXPLAIN QUERY PLAN
        stmt = re.sub(r"^\s*EXPLAIN\s+(?:QUERY\s+PLAN\s+)?(?:\([^)]*\)\s+)?(?:ANALYZE\s+)?", "", stmt, flags=re.I).strip()
        if not stmt:
            raise ValueError("No executable SQL statement found to explain. Select or enter a query first.")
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

        if action == "seed_practice_db":
            res = seed_practice_db(req.get("path", ""), bool(req.get("reset", False)))
            return ok(res)

        if action == "seed_sandbox":
            eng = req.get("engine", "sqlite")
            cfg = req.get("config") or {"database": req.get("path", ""), "uri": req.get("path", "")}
            res = seed_sandbox(eng, cfg, bool(req.get("reset", False)))
            return ok(res)

        if action in ("sandbox_status", "start_sandbox_container", "stop_sandbox_container"):
            sdir = str(Path(__file__).resolve().parent)
            if sdir not in sys.path:
                sys.path.insert(0, sdir)
            import setup_sql_sandbox as ssb  # type: ignore
            if action == "sandbox_status":
                return ok(ssb.get_status())
            if action == "start_sandbox_container":
                res = ssb.start_container(req.get("engine", ""))
                return ok(res) if res.get("ok") else err(res.get("error", "Container start failed"))
            if action == "stop_sandbox_container":
                res = ssb.stop_container(req.get("engine"))
                return ok(res) if res.get("ok") else err(res.get("error", "Container stop failed"))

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
            qmeta = getattr(sess, "_last_query_meta", {})
            return ok({
                "results": results,
                "in_tx": sess.in_tx,
                "auto_commit": sess.auto_commit,
                "schema_changed": bool(qmeta.get("schema_changed")),
                "data_changed": bool(qmeta.get("data_changed")),
                "active_db": qmeta.get("active_db", sess.database),
            })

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
