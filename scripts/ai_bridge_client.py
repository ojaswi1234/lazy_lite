#!/usr/bin/env python3
"""
scripts/ai_bridge_client.py - Ultra-Light (~45ms) Stdlib Forwarder to ai_bridge_daemon.py.

Drop-in replacement for `ai_api_bridge.py` CLI calls:
- Forwards argv, HITL stdin lines, and KILL/cancel signals live to the warm daemon.
- Never double-executes a prompt if the daemon already emitted output (prevents duplicate tool writes).
- Uses an atomic lockfile so parallel cold calls do not spawn duplicate daemons.
"""

import json
import os
import socket
import subprocess
import sys
import threading
import time

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(encoding="utf-8", line_buffering=True)

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
STATE_FILE = os.path.join(SCRIPT_DIR, ".ai_daemon_state.json")
SPAWN_LOCK_FILE = os.path.join(SCRIPT_DIR, ".ai_daemon_spawn.lock")
DAEMON_SCRIPT = os.path.join(SCRIPT_DIR, "ai_bridge_daemon.py")
BRIDGE_SCRIPT = os.path.join(SCRIPT_DIR, "ai_api_bridge.py")


def _load_state():
    try:
        with open(STATE_FILE, "r", encoding="utf-8") as f:
            st = json.load(f)
        if st.get("host") == "127.0.0.1" and st.get("port") and st.get("token"):
            return st
    except Exception:
        pass
    return None


def _spawn_daemon_detached():
    if not os.path.exists(DAEMON_SCRIPT):
        return
    # Single-instance atomic lock so parallel cold calls don't spawn duplicate daemons
    try:
        if os.path.exists(SPAWN_LOCK_FILE) and (time.time() - os.path.getmtime(SPAWN_LOCK_FILE)) < 20:
            return
        fd = os.open(SPAWN_LOCK_FILE, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
        os.write(fd, str(os.getpid()).encode("ascii"))
        os.close(fd)
    except OSError:
        return
    try:
        kw = {
            "stdin": subprocess.DEVNULL,
            "stdout": subprocess.DEVNULL,
            "stderr": subprocess.DEVNULL,
            "close_fds": True,
        }
        if sys.platform == "win32":
            kw["creationflags"] = (
                getattr(subprocess, "CREATE_NO_WINDOW", 0)
                | getattr(subprocess, "CREATE_NEW_PROCESS_GROUP", 0)
            )
        else:
            kw["start_new_session"] = True
        subprocess.Popen([sys.executable, "-u", DAEMON_SCRIPT], **kw)
    except Exception:
        try:
            os.remove(SPAWN_LOCK_FILE)
        except Exception:
            pass


def _fallback_direct(argv):
    rc = subprocess.call([sys.executable, "-u", BRIDGE_SCRIPT] + list(argv))
    sys.exit(rc)


def _run_via_daemon(st, argv):
    """Returns (rc, connected_and_started). Never double-runs a turn after output started."""
    try:
        sock = socket.create_connection(("127.0.0.1", int(st["port"])), timeout=1.5)
    except Exception:
        return 1, False
    sock.settimeout(None)
    send_lock = threading.Lock()
    done_evt = threading.Event()
    saw_exit = False
    started = False
    rc = 1

    def _send_obj(obj):
        data = (json.dumps(obj, ensure_ascii=False) + "\n").encode("utf-8", errors="replace")
        try:
            with send_lock:
                sock.sendall(data)
        except Exception:
            pass

    def _forward_stdin():
        while not done_evt.is_set():
            try:
                line = sys.stdin.readline()
            except Exception:
                break
            if not line:
                break
            if line.strip().upper() == "KILL":
                _send_obj({"t": "cancel"})
                break
            _send_obj({"t": "in", "d": line})

    try:
        _send_obj({"token": st["token"], "cmd": "run", "argv": list(argv)})
        started = True
        if not sys.stdin.isatty():
            threading.Thread(target=_forward_stdin, daemon=True).start()
        f = sock.makefile("r", encoding="utf-8", errors="replace", newline="\n")
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                msg = json.loads(line)
            except Exception:
                continue
            t = msg.get("t")
            if t == "out":
                sys.stdout.write(msg.get("d", ""))
                sys.stdout.flush()
            elif t == "err":
                sys.stderr.write(msg.get("d", ""))
                sys.stderr.flush()
            elif t == "exit":
                rc = int(msg.get("rc", 0) or 0)
                saw_exit = True
                break
        if not saw_exit:
            rc = 1
        return rc, True
    except Exception:
        return 1, started
    finally:
        done_evt.set()
        try:
            sock.close()
        except Exception:
            pass


def _run_control_cmd(st, payload):
    sock = None
    try:
        sock = socket.create_connection(("127.0.0.1", int(st["port"])), timeout=2.0)
        sock.sendall((json.dumps(payload) + "\n").encode("utf-8"))
        chunks = []
        while True:
            b = sock.recv(65536)
            if not b:
                break
            chunks.append(b)
        resp = b"".join(chunks).decode("utf-8", errors="replace").strip()
        print(resp or json.dumps({"running": True}))
    except Exception:
        print(json.dumps({"running": False}))
    finally:
        if sock is not None:
            try:
                sock.close()
            except Exception:
                pass


def main():
    argv = sys.argv[1:]
    if argv and argv[0] in ("--daemon-status", "--daemon-stop", "--daemon-evict-mcp"):
        st = _load_state()
        if not st:
            print(json.dumps({"running": False}))
            return
        cmd_map = {"--daemon-status": "ping", "--daemon-stop": "shutdown", "--daemon-evict-mcp": "evict_mcp"}
        payload = {"token": st["token"], "cmd": cmd_map[argv[0]]}
        if argv[0] == "--daemon-evict-mcp" and len(argv) > 1:
            payload["server"] = argv[1]
        _run_control_cmd(st, payload)
        return

    bypass_flags = ("--open-cli-terminal", "--open-tool-auth", "--test-tool", "--install-tool", "--uninstall-tool", "--plan-mode")
    if any(fl in argv for fl in bypass_flags):
        _fallback_direct(argv)

    st = _load_state()
    if st:
        rc, started = _run_via_daemon(st, argv)
        if started:
            sys.exit(rc)

    _spawn_daemon_detached()
    _fallback_direct(argv)


if __name__ == "__main__":
    main()
