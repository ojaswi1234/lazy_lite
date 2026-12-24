#!/usr/bin/env python3
"""
scripts/setup_sql_sandbox.py
Flexible Multi-Engine SQL Practice Sandbox manager for Lite-XL SQL Studio.

Supports:
  - sqlite   (embedded stdlib sqlite3 — instant, zero containers, default)
  - duckdb   (embedded columnar SQL — zero containers, needs `pip install duckdb`)
  - postgres (Podman/Docker container on 127.0.0.1:5433 or existing server)
  - mysql    (Podman/Docker MariaDB/MySQL-compat on 127.0.0.1:3307 or existing server)
  - mssql    (Podman/Docker SQL Server 2022 on 127.0.0.1:14330 or existing server)

Usage:
  python setup_sql_sandbox.py --status [--json]
  python setup_sql_sandbox.py --install-drivers
  python setup_sql_sandbox.py --engine sqlite|duckdb|postgres|mysql|mssql [--start] [--reset] [--json]
  python setup_sql_sandbox.py --stop [--engine postgres|mysql|mssql] [--json]
"""

from __future__ import annotations

import argparse
import importlib.util
import json
import os
import shutil
import socket
import subprocess
import sys
import time
from pathlib import Path
from typing import Any, Dict, List, Optional

SCRIPT_DIR = Path(__file__).resolve().parent
USERDIR = Path(os.environ.get("LITE_USERDIR") or (Path.home() / ".config" / "lite-xl"))

SANDBOX_ENGINES: Dict[str, Dict[str, Any]] = {
    "sqlite": {
        "label": "SQLite",
        "kind": "embedded",
        "driver": "sqlite3",
        "pip": None,
        "file": "sql_practice_sandbox.sqlite",
    },
    "duckdb": {
        "label": "DuckDB",
        "kind": "embedded",
        "driver": "duckdb",
        "pip": "duckdb",
        "file": "sql_practice_sandbox.duckdb",
    },
    "postgres": {
        "label": "PostgreSQL",
        "kind": "container",
        "driver": "psycopg2",
        "pip": "psycopg2-binary",
        "image": "docker.io/library/postgres:16-alpine",
        "container": "litexl-sql-sandbox-postgres",
        "host": "127.0.0.1",
        "port": 5433,
        "container_port": 5432,
        "database": "practice",
        "user": "sandbox",
        "password": "sandbox_password",
        "env": {
            "POSTGRES_DB": "practice",
            "POSTGRES_USER": "sandbox",
            "POSTGRES_PASSWORD": "sandbox_password",
        },
        "uri": "postgresql://sandbox:sandbox_password@127.0.0.1:5433/practice",
    },
    "mysql": {
        "label": "MySQL (MariaDB)",
        "kind": "container",
        "driver": "pymysql",
        "pip": "pymysql",
        "image": "docker.io/library/mariadb:11",
        "container": "litexl-sql-sandbox-mysql",
        "host": "127.0.0.1",
        "port": 3307,
        "container_port": 3306,
        "database": "practice",
        "user": "sandbox",
        "password": "sandbox_password",
        "env": {
            "MARIADB_DATABASE": "practice",
            "MARIADB_USER": "sandbox",
            "MARIADB_PASSWORD": "sandbox_password",
            "MARIADB_ROOT_PASSWORD": "sandbox_root_password",
        },
        "uri": "mysql://sandbox:sandbox_password@127.0.0.1:3307/practice",
    },
    "mssql": {
        "label": "SQL Server (MSSQL)",
        "kind": "container",
        "driver": "pyodbc",
        "pip": "pyodbc",
        "image": "mcr.microsoft.com/mssql/server:2022-latest",
        "container": "litexl-sql-sandbox-mssql",
        "host": "127.0.0.1",
        "port": 14330,
        "container_port": 1433,
        "database": "practice",
        "user": "sa",
        "password": "Sandbox@2026!",
        "env": {
            "ACCEPT_EULA": "Y",
            "MSSQL_SA_PASSWORD": "Sandbox@2026!",
            "MSSQL_PID": "Developer",
        },
        "uri": "mssql://sa:Sandbox%402026!@127.0.0.1:14330/practice",
    },
}


def has_module(name: str) -> bool:
    try:
        return importlib.util.find_spec(name) is not None
    except Exception:
        return False


def port_open(host: str, port: int, timeout: float = 0.35) -> bool:
    try:
        with socket.create_connection((host, port), timeout=timeout):
            return True
    except OSError:
        return False


def detect_runtime() -> Dict[str, Any]:
    for tool in ("podman", "docker"):
        exe = shutil.which(tool)
        if not exe:
            continue
        try:
            proc = subprocess.run(
                [exe, "info", "--format", "{{.Host.OS}}"],
                capture_output=True,
                text=True,
                timeout=4,
            )
            running = proc.returncode == 0
        except Exception:
            running = False
        hint = None
        if not running:
            hint = "Run: podman machine start" if tool == "podman" else "Start Docker Desktop / daemon"
        return {"tool": tool, "exe": exe, "running": running, "hint": hint}
    return {"tool": None, "exe": None, "running": False, "hint": "Install Podman or Docker for server sandboxes"}


def list_sandbox_containers(rt: Dict[str, Any]) -> Dict[str, str]:
    if not rt.get("exe") or not rt.get("running"):
        return {}
    try:
        proc = subprocess.run(
            [rt["exe"], "ps", "-a", "--filter", "name=litexl-sql-sandbox-", "--format", "{{.Names}}|{{.State}}"],
            capture_output=True,
            text=True,
            timeout=5,
        )
        if proc.returncode != 0:
            return {}
        out: Dict[str, str] = {}
        for line in proc.stdout.splitlines():
            if "|" in line:
                name, state = line.split("|", 1)
                out[name.strip()] = state.strip().lower()
        return out
    except Exception:
        return {}


def sandbox_connection_config(engine: str, userdir: Optional[Path] = None) -> Dict[str, Any]:
    eng = engine.lower().strip()
    meta = SANDBOX_ENGINES[eng]
    ud = Path(userdir) if userdir else USERDIR
    if meta["kind"] == "embedded":
        db_path = str(ud / meta["file"])
        return {
            "id": "sql_practice_default",
            "name": f"Practice Sandbox ({meta['label']})",
            "engine": eng,
            "uri": db_path,
            "database": db_path,
            "is_practice": True,
        }
    return {
        "id": "sql_practice_default",
        "name": f"Practice Sandbox ({meta['label']})",
        "engine": eng,
        "host": meta["host"],
        "port": meta["port"],
        "user": meta["user"],
        "password": meta["password"],
        "database": meta["database"],
        "uri": meta["uri"],
        "is_practice": True,
    }


def get_status(userdir: Optional[Path] = None) -> Dict[str, Any]:
    rt = detect_runtime()
    containers = list_sandbox_containers(rt)
    engines_out: Dict[str, Any] = {}
    for eng, meta in SANDBOX_ENGINES.items():
        drv_ok = has_module(meta["driver"])
        item: Dict[str, Any] = {
            "engine": eng,
            "label": meta["label"],
            "kind": meta["kind"],
            "driver": meta["driver"],
            "driver_installed": drv_ok,
            "pip": meta["pip"],
        }
        if meta["kind"] == "embedded":
            ud = Path(userdir) if userdir else USERDIR
            db_path = ud / meta["file"]
            item["db_path"] = str(db_path)
            item["exists"] = db_path.is_file()
            item["ready"] = drv_ok
        else:
            cname = meta["container"]
            cstate = containers.get(cname, "absent")
            listening = port_open(meta["host"], meta["port"])
            item["container"] = cname
            item["container_state"] = cstate
            item["port"] = meta["port"]
            item["listening"] = listening
            item["ready"] = drv_ok and (listening or rt["running"])
        engines_out[eng] = item
    return {"ok": True, "runtime": rt, "engines": engines_out}


def start_container(engine: str, wait_sec: int = 45) -> Dict[str, Any]:
    eng = engine.lower().strip()
    meta = SANDBOX_ENGINES.get(eng)
    if not meta or meta["kind"] != "container":
        return {"ok": False, "error": f"'{engine}' is not a container engine."}
    if port_open(meta["host"], meta["port"]):
        return {"ok": True, "engine": eng, "already_running": True, "port": meta["port"]}

    rt = detect_runtime()
    if not rt["exe"]:
        return {"ok": False, "error": rt["hint"] or "No container runtime found."}
    if not rt["running"]:
        return {"ok": False, "error": rt["hint"] or f"{rt['tool']} is not running."}

    cname = meta["container"]
    containers = list_sandbox_containers(rt)
    if cname in containers:
        cmd = [rt["exe"], "start", cname]
    else:
        cmd = [
            rt["exe"], "run", "-d",
            "--name", cname,
            "-p", f"127.0.0.1:{meta['port']}:{meta['container_port']}",
        ]
        for k, v in meta["env"].items():
            cmd.extend(["-e", f"{k}={v}"])
        cmd.append(meta["image"])

    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=180)
    if proc.returncode != 0:
        err = (proc.stderr or proc.stdout or "Container start failed").strip()
        return {"ok": False, "error": err[:400]}

    deadline = time.time() + wait_sec
    while time.time() < deadline:
        if port_open(meta["host"], meta["port"]):
            time.sleep(1.0)
            return {"ok": True, "engine": eng, "started": True, "container": cname, "port": meta["port"]}
        time.sleep(1.0)
    return {"ok": True, "engine": eng, "started": True, "container": cname, "port": meta["port"], "warming_up": True}


def stop_container(engine: Optional[str] = None) -> Dict[str, Any]:
    rt = detect_runtime()
    if not rt["exe"] or not rt["running"]:
        return {"ok": True, "stopped": [], "note": "Container runtime not running."}
    targets: List[str] = []
    if engine:
        meta = SANDBOX_ENGINES.get(engine.lower().strip())
        if meta and meta["kind"] == "container":
            targets.append(meta["container"])
    else:
        containers = list_sandbox_containers(rt)
        targets = [name for name, state in containers.items() if state == "running"]
    stopped: List[str] = []
    for cname in targets:
        p = subprocess.run([rt["exe"], "stop", cname], capture_output=True, text=True, timeout=30)
        if p.returncode == 0:
            stopped.append(cname)
    return {"ok": True, "stopped": stopped}


def install_drivers() -> Dict[str, Any]:
    pkgs = ["psycopg2-binary", "sqlparse", "pymysql", "duckdb"]
    results: Dict[str, bool] = {}
    for group in (pkgs, ["pyodbc"]):
        p = subprocess.run(
            [sys.executable, "-m", "pip", "install", *group, "--quiet", "--disable-pip-version-check"],
            capture_output=True,
            text=True,
            timeout=180,
        )
        for pkg in group:
            results[pkg] = (p.returncode == 0)
    return {"ok": True, "installed": results}


def seed_via_bridge(engine: str, reset: bool = False, userdir: Optional[Path] = None) -> Dict[str, Any]:
    if str(SCRIPT_DIR) not in sys.path:
        sys.path.insert(0, str(SCRIPT_DIR))
    import sql_studio_bridge as bridge  # type: ignore

    cfg = sandbox_connection_config(engine, userdir=userdir)
    return bridge.seed_sandbox(engine, cfg, reset=reset)


def main() -> None:
    parser = argparse.ArgumentParser(description="Lite-XL SQL Studio Flexible Sandbox Manager")
    parser.add_argument("--status", action="store_true", help="Show drivers, runtime, and sandbox status")
    parser.add_argument("--install-drivers", action="store_true", help="Install Python SQL drivers")
    parser.add_argument("--engine", choices=list(SANDBOX_ENGINES.keys()), help="Target sandbox engine")
    parser.add_argument("--start", action="store_true", help="Start container for server engine if needed")
    parser.add_argument("--stop", action="store_true", help="Stop running sandbox container(s)")
    parser.add_argument("--reset", action="store_true", help="Reset sandbox schema and sample data")
    parser.add_argument("--json", action="store_true", help="Emit JSON output")
    args = parser.parse_args()

    out: Dict[str, Any] = {"ok": True}
    if args.status or not any((args.install_drivers, args.engine, args.stop)):
        out = get_status()
    elif args.install_drivers:
        out = install_drivers()
    elif args.stop:
        out = stop_container(args.engine)
    elif args.engine:
        meta = SANDBOX_ENGINES[args.engine]
        if args.start and meta["kind"] == "container":
            sr = start_container(args.engine)
            if not sr.get("ok"):
                out = sr
                _emit(out, args.json)
                sys.exit(1)
        if not has_module(meta["driver"]):
            out = {"ok": False, "error": f"Driver '{meta['driver']}' missing. Run: pip install {meta['pip']}"}
            _emit(out, args.json)
            sys.exit(1)
        out = seed_via_bridge(args.engine, reset=args.reset)
        out["config"] = sandbox_connection_config(args.engine)
        out["ok"] = True

    _emit(out, args.json)


def _emit(payload: Dict[str, Any], as_json: bool) -> None:
    if as_json:
        print(json.dumps(payload, indent=None))
        return
    if "engines" in payload:
        rt = payload["runtime"]
        rt_str = f"{rt['tool']} ({'running' if rt['running'] else 'stopped'})" if rt["tool"] else "not installed"
        print(f"Container Runtime: {rt_str}")
        if rt.get("hint"):
            print(f"  Tip: {rt['hint']}")
        print("Sandbox Engines:")
        for eng, info in payload["engines"].items():
            drv = "driver OK" if info["driver_installed"] else f"pip install {info['pip']}"
            extra = ""
            if info["kind"] == "embedded":
                extra = "ready" if info.get("exists") else "will auto-create"
            else:
                extra = f"port {info['port']} ({'listening' if info.get('listening') else info['container_state']})"
            print(f"  - {eng:<9} {info['label']:<20} [{drv}] {extra}")
    else:
        print(json.dumps(payload, indent=2))


if __name__ == "__main__":
    main()
