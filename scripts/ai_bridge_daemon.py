#!/usr/bin/env python3
"""
scripts/ai_bridge_daemon.py - Persistent Local AI Bridge Daemon & Warm MCP Hub.

Eliminates the ~6.5s cold Python/LangGraph import tax per chat turn AND keeps
on-demand MCP server sessions warm across turns on a single shared asyncio loop.

Security & Lifecycle:
- Listens strictly on 127.0.0.1 with an ephemeral port and random 256-bit Bearer token.
- Stores connection metadata in scripts/.ai_daemon_state.json (never committed).
- Idle-evicts individual warm MCP servers after 15 min (900s) and exits cleanly after
  30 min (1800s) of total inactivity so zero RAM/subprocesses leak.
"""

import asyncio
import contextvars
import hmac
import io
import json
import os
import secrets
import signal
import sys
import threading
import time
import traceback
from typing import Any, Dict, Optional

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(encoding="utf-8", line_buffering=True)

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

STATE_FILE = os.path.join(SCRIPT_DIR, ".ai_daemon_state.json")
SPAWN_LOCK_FILE = os.path.join(SCRIPT_DIR, ".ai_daemon_spawn.lock")
MCP_IDLE_TTL_SEC = int(os.environ.get("LITEXL_MCP_IDLE_TTL", "900"))
DAEMON_IDLE_TTL_SEC = int(os.environ.get("LITEXL_DAEMON_IDLE_TTL", "1800"))
_MAIN_ARGV_LOCK = threading.Lock()

_CUR_OUT: contextvars.ContextVar[Optional[Any]] = contextvars.ContextVar("_cur_out", default=None)
_CUR_ERR: contextvars.ContextVar[Optional[Any]] = contextvars.ContextVar("_cur_err", default=None)
_CUR_IN: contextvars.ContextVar[Optional[Any]] = contextvars.ContextVar("_cur_in", default=None)
_ORIG_STDOUT = sys.stdout
_ORIG_STDERR = sys.stderr


class _CtxStream(io.TextIOBase):
    """Routes stdout/stderr writes per asyncio Task/thread via contextvars."""

    def __init__(self, cvar: contextvars.ContextVar, fallback):
        self._cvar = cvar
        self._fallback = fallback

    def write(self, s):
        if not s:
            return 0
        cb = self._cvar.get()
        if cb is not None:
            try:
                cb(s)
            except Exception:
                pass
            return len(s)
        try:
            return self._fallback.write(s)
        except Exception:
            return len(s)

    def flush(self):
        try:
            if self._cvar.get() is None:
                self._fallback.flush()
        except Exception:
            pass

    @property
    def encoding(self):
        return getattr(self._fallback, "encoding", "utf-8")


class WarmMCPHub:
    """Single-loop persistent pool of warm MCP server owner tasks & tools with idle TTL eviction."""

    def __init__(self, idle_ttl_sec: int = MCP_IDLE_TTL_SEC):
        self.idle_ttl_sec = max(60, int(idle_ttl_sec))
        self.server_stacks: Dict[str, Any] = {}
        self.server_tasks: Dict[str, asyncio.Task] = {}
        self.server_stops: Dict[str, asyncio.Event] = {}
        self.mcp_tools = []
        self.loaded_server_sigs: Dict[str, str] = {}
        self.failed_server_errs: Dict[str, str] = {}
        self.failed_server_at: Dict[str, float] = {}
        self.last_mcp_mtime = [0.0]
        self.last_used_at: Dict[str, float] = {}
        self.lock = asyncio.Lock()

    def touch(self, srv_name: str):
        self.last_used_at[srv_name] = time.monotonic()

    def is_alive(self, srv_name: str) -> bool:
        task = self.server_tasks.get(srv_name)
        if task is not None:
            return not task.done()
        return srv_name in self.server_stacks

    def snapshot(self):
        now = time.monotonic()
        out = []
        for srv in sorted(self.loaded_server_sigs.keys()):
            t_cnt = sum(1 for t in self.mcp_tools if getattr(t, "_mcp_server", "") == srv)
            idle = round(max(0.0, now - self.last_used_at.get(srv, now)), 1)
            out.append({"server": srv, "tool_count": t_cnt, "idle_sec": idle, "alive": self.is_alive(srv)})
        return out

    async def evict(self, srv_name: Optional[str] = None):
        targets = (
            [srv_name] if srv_name
            else sorted(set(self.server_tasks.keys()) | set(self.server_stacks.keys()) | set(self.loaded_server_sigs.keys()))
        )
        evicted = []
        for sn in targets:
            stop_evt = self.server_stops.pop(sn, None)
            owner_task = self.server_tasks.pop(sn, None)
            st = self.server_stacks.pop(sn, None)
            self.loaded_server_sigs.pop(sn, None)
            self.failed_server_errs.pop(sn, None)
            self.failed_server_at.pop(sn, None)
            self.last_used_at.pop(sn, None)
            self.mcp_tools[:] = [t for t in self.mcp_tools if getattr(t, "_mcp_server", "") != sn]
            closed_any = False
            if stop_evt is not None:
                stop_evt.set()
            if owner_task is not None:
                closed_any = True
                try:
                    await asyncio.wait_for(owner_task, timeout=5.0)
                except asyncio.TimeoutError:
                    owner_task.cancel()
                    try:
                        await owner_task
                    except Exception:
                        pass
                except Exception:
                    pass
            if st is not None:
                closed_any = True
                try:
                    await st.aclose()
                except Exception:
                    pass
            if closed_any:
                evicted.append(sn)
        return evicted

    async def reap_idle(self):
        now = time.monotonic()
        all_srvs = set(self.server_tasks.keys()) | set(self.server_stacks.keys())
        stale = [
            sn for sn in all_srvs
            if (not self.is_alive(sn)) or (now - self.last_used_at.get(sn, now)) >= self.idle_ttl_sec
        ]
        if stale:
            async with self.lock:
                for sn in stale:
                    if (not self.is_alive(sn)) or (time.monotonic() - self.last_used_at.get(sn, now)) >= self.idle_ttl_sec:
                        await self.evict(sn)


class BridgeDaemon:
    def __init__(self):
        self.token = secrets.token_hex(32)
        self.started_at = time.time()
        self.last_activity = time.monotonic()
        self.hub = WarmMCPHub()
        self.active_reqs = 0
        self.stop_event: Optional[asyncio.Event] = None
        self.server: Optional[asyncio.AbstractServer] = None
        self.bridge_mod = None
        self._warm_done = False

    def _prewarm_imports(self):
        """Import heavy AI/LangGraph/MCP dependencies ONCE for the lifetime of the daemon."""
        try:
            import ai_api_bridge  # noqa: F401
            self.bridge_mod = ai_api_bridge
            for mod_name in (
                "langchain_core.messages",
                "langchain_core.tools",
                "langgraph.graph",
                "langgraph.checkpoint.sqlite.aio",
                "pydantic",
                "mcp",
                "langchain_mcp_adapters.tools",
            ):
                try:
                    __import__(mod_name)
                except Exception:
                    pass
            # Warm active LLM client SDK lazily based on configured keys
            try:
                keys = ai_api_bridge.load_keys()
                if keys.get("nvidia") or keys.get("openai") or keys.get("ollama") or keys.get("amd"):
                    __import__("langchain_openai")
                if keys.get("groq"):
                    __import__("langchain_groq")
            except Exception:
                pass
            self._warm_done = True
        except Exception as exc:
            _ORIG_STDERR.write(f"[daemon prewarm err] {exc}\n")
            _ORIG_STDERR.flush()

    def _write_state(self, port: int):
        payload = {
            "host": "127.0.0.1",
            "port": port,
            "token": self.token,
            "pid": os.getpid(),
            "started_at": self.started_at,
        }
        tmp = STATE_FILE + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(payload, f)
        os.replace(tmp, STATE_FILE)
        try:
            if os.path.exists(SPAWN_LOCK_FILE):
                os.remove(SPAWN_LOCK_FILE)
        except Exception:
            pass

    def _remove_state(self):
        try:
            if os.path.exists(STATE_FILE):
                with open(STATE_FILE, "r", encoding="utf-8") as f:
                    cur = json.load(f)
                if cur.get("pid") == os.getpid():
                    os.remove(STATE_FILE)
        except Exception:
            pass

    async def _send_frame(self, writer: asyncio.StreamWriter, lock: asyncio.Lock, obj: dict):
        data = (json.dumps(obj, ensure_ascii=False) + "\n").encode("utf-8", errors="replace")
        async with lock:
            writer.write(data)
            await writer.drain()

    async def _dispatch_run(self, argv: list, loop: asyncio.AbstractEventLoop, writer: asyncio.StreamWriter, wlock: asyncio.Lock) -> int:
        if self.bridge_mod is None:
            import ai_api_bridge
            self.bridge_mod = ai_api_bridge
        aab = self.bridge_mod

        def _emit_sync(kind: str, text: str):
            if not text:
                return
            frame = (json.dumps({"t": kind, "d": text}, ensure_ascii=False) + "\n").encode("utf-8", errors="replace")

            def _write_on_loop():
                try:
                    if not writer.is_closing():
                        writer.write(frame)
                except Exception:
                    pass

            loop.call_soon_threadsafe(_write_on_loop)

        tok_out = _CUR_OUT.set(lambda s: _emit_sync("out", s))
        tok_err = _CUR_ERR.set(lambda s: _emit_sync("err", s))
        try:
            # Fast-path: run `--chat` directly on the daemon's single event loop so warm MCP
            # ClientSessions are reused across turns with zero cross-loop errors!
            if "--chat" in argv and "--plan-mode" not in argv:
                rc = await self._run_chat_warm(aab, argv)
                return rc

            # Non-chat commands (--list-models, --get-history, --prune, --record-turn, --plan-mode, etc.)
            def _run_main_sync():
                with _MAIN_ARGV_LOCK:
                    orig_argv = sys.argv
                    sys.argv = ["ai_api_bridge.py"] + list(argv)
                    try:
                        aab.main()
                        return 0
                    except SystemExit as se:
                        code = se.code
                        if code is None:
                            return 0
                        if isinstance(code, int):
                            return code
                        return 1
                    except Exception as exc:
                        sys.stderr.write(f"[daemon run err] {type(exc).__name__}: {exc}\n")
                        return 1
                    finally:
                        sys.argv = orig_argv

            ctx = contextvars.copy_context()
            return await asyncio.to_thread(ctx.run, _run_main_sync)
        finally:
            await asyncio.sleep(0.01)
            try:
                async with wlock:
                    await writer.drain()
            except Exception:
                pass
            _CUR_OUT.reset(tok_out)
            _CUR_ERR.reset(tok_err)

    async def _run_chat_warm(self, aab, argv: list) -> int:
        import argparse

        parser = argparse.ArgumentParser()
        parser.add_argument("--chat", action="store_true")
        parser.add_argument("--provider", type=str, default="all")
        parser.add_argument("--model", type=str)
        parser.add_argument("--prompt", type=str)
        parser.add_argument("--prompt-file", type=str)
        parser.add_argument("--thread-id", type=str, default="default_thread")
        parser.add_argument("--parent-thread", type=str)
        parser.add_argument("--checkpoint-id", type=str)
        parser.add_argument("--enable-tools", action="store_true")
        parser.add_argument("--disable-tools", action="store_true")
        parser.add_argument("--autopilot", action="store_true")
        parser.add_argument("--read-only", action="store_true")
        parser.add_argument("--no-editor-automation", action="store_true")
        parser.add_argument("--workspace", type=str)
        parser.add_argument("--team-config", type=str)
        parser.add_argument("--active-skill", type=str)
        parser.add_argument("--skill-state", type=str)
        args, _unknown = parser.parse_known_args(argv)

        prompt = args.prompt or ""
        if args.prompt_file and os.path.exists(args.prompt_file):
            with open(args.prompt_file, "r", encoding="utf-8", errors="replace") as pf:
                prompt = pf.read()
            try:
                os.remove(args.prompt_file)
            except Exception:
                pass
        keys = aab.load_keys()
        api_key = keys.get(args.provider, "")
        if not api_key and args.provider not in ("ollama", "omniroute"):
            print(f"MISSING_API_KEY:{args.provider}", flush=True)
            return 1
        try:
            # Do NOT hold hub.lock across the entire LLM generation turn — only
            # sync_mcp_servers / evict acquire hub.lock briefly so concurrent tabs run in parallel.
            had_err = await aab.run_agent_coro(
                args.provider,
                args.model,
                api_key,
                prompt,
                args.autopilot,
                args.read_only,
                args.workspace,
                args.thread_id,
                enable_tools=args.enable_tools,
                active_skill=args.active_skill,
                skill_state=args.skill_state,
                team_config_file=args.team_config,
                checkpoint_id=args.checkpoint_id,
                parent_thread=args.parent_thread,
                no_editor_automation=args.no_editor_automation,
                disable_tools=args.disable_tools,
                warm_hub=self.hub,
            )
            return 2 if had_err else 0
        except SystemExit as se:
            return se.code if isinstance(se.code, int) else (0 if se.code is None else 1)
        except Exception as exc:
            sys.stderr.write(f"[daemon chat err] {type(exc).__name__}: {exc}\n{traceback.format_exc()[-600:]}\n")
            return 1

    async def handle_client(self, reader: asyncio.StreamReader, writer: asyncio.StreamWriter):
        wlock = asyncio.Lock()
        loop = asyncio.get_running_loop()
        run_task: Optional[asyncio.Task] = None
        try:
            first_line = await asyncio.wait_for(reader.readline(), timeout=10.0)
            if not first_line:
                return
            req = json.loads(first_line.decode("utf-8", errors="replace"))
            if not isinstance(req, dict):
                return
            tok = str(req.get("token") or "")
            if not hmac.compare_digest(tok, self.token):
                await self._send_frame(writer, wlock, {"t": "err", "d": "unauthorized"})
                await self._send_frame(writer, wlock, {"t": "exit", "rc": 401})
                return

            self.last_activity = time.monotonic()
            cmd = str(req.get("cmd") or "")

            if cmd == "ping":
                await self._send_frame(writer, wlock, {
                    "ok": True,
                    "pid": os.getpid(),
                    "warm": self._warm_done,
                    "uptime_sec": round(time.time() - self.started_at, 1),
                    "warm_mcp": self.hub.snapshot(),
                })
                return

            if cmd == "mcp_status":
                await self._send_frame(writer, wlock, {"ok": True, "warm_mcp": self.hub.snapshot()})
                return

            if cmd == "evict_mcp":
                srv = req.get("server")
                async with self.hub.lock:
                    evicted = await self.hub.evict(srv if srv else None)
                await self._send_frame(writer, wlock, {"ok": True, "evicted": evicted})
                return

            if cmd == "shutdown":
                await self._send_frame(writer, wlock, {"ok": True})
                if self.stop_event is not None:
                    self.stop_event.set()
                return

            if cmd == "run":
                argv = req.get("argv")
                if not isinstance(argv, list):
                    await self._send_frame(writer, wlock, {"t": "exit", "rc": 2})
                    return

                self.active_reqs += 1
                try:
                    # Cancel run_task immediately on explicit cancel frame OR client disconnect (EOF),
                    # and route HITL {"t": "in", "d": ...} lines into per-request queue inherited by run_task.
                    in_q: asyncio.Queue = asyncio.Queue()
                    tok_in = _CUR_IN.set(in_q)
                    run_task = asyncio.create_task(self._dispatch_run(argv, loop, writer, wlock))

                    async def _watch_client():
                        try:
                            while not run_task.done():
                                try:
                                    ln = await asyncio.wait_for(reader.readline(), timeout=0.5)
                                except asyncio.TimeoutError:
                                    continue
                                if not ln:
                                    if not run_task.done():
                                        run_task.cancel()
                                    break
                                try:
                                    msg = json.loads(ln.decode("utf-8", errors="replace"))
                                    if isinstance(msg, dict):
                                        mt = msg.get("t")
                                        if mt == "cancel":
                                            if not run_task.done():
                                                run_task.cancel()
                                            break
                                        elif mt == "in" and "d" in msg:
                                            await in_q.put(str(msg.get("d") or ""))
                                except Exception:
                                    pass
                        except Exception:
                            pass

                    watcher = asyncio.create_task(_watch_client())
                    try:
                        rc = await run_task
                    except asyncio.CancelledError:
                        rc = 130
                    finally:
                        watcher.cancel()
                        _CUR_IN.reset(tok_in)
                    self.last_activity = time.monotonic()
                    await self._send_frame(writer, wlock, {"t": "exit", "rc": int(rc or 0)})
                finally:
                    self.active_reqs = max(0, self.active_reqs - 1)
                return

            await self._send_frame(writer, wlock, {"t": "err", "d": f"unknown cmd: {cmd}"})
            await self._send_frame(writer, wlock, {"t": "exit", "rc": 2})
        except Exception:
            pass
        finally:
            try:
                writer.close()
                await writer.wait_closed()
            except Exception:
                pass

    async def _reaper_loop(self):
        while self.stop_event is not None and not self.stop_event.is_set():
            await asyncio.sleep(30.0)
            try:
                await self.hub.reap_idle()
            except Exception:
                pass
            if self.active_reqs == 0 and (time.monotonic() - self.last_activity) >= DAEMON_IDLE_TTL_SEC:
                self.stop_event.set()
                break

    async def serve(self):
        self.stop_event = asyncio.Event()
        sys.stdout = _CtxStream(_CUR_OUT, _ORIG_STDOUT)
        sys.stderr = _CtxStream(_CUR_ERR, _ORIG_STDERR)

        self.server = await asyncio.start_server(self.handle_client, "127.0.0.1", 0)
        port = self.server.sockets[0].getsockname()[1]
        self._write_state(port)

        # Warm heavy imports off the accept path so pings return instantly
        threading.Thread(target=self._prewarm_imports, daemon=True).start()
        reaper = asyncio.create_task(self._reaper_loop())

        loop = asyncio.get_running_loop()
        for sig in (signal.SIGINT, signal.SIGTERM):
            try:
                loop.add_signal_handler(sig, self.stop_event.set)
            except NotImplementedError:
                pass

        try:
            await self.stop_event.wait()
        finally:
            reaper.cancel()
            try:
                self.server.close()
                await self.server.wait_closed()
            except Exception:
                pass
            async with self.hub.lock:
                await self.hub.evict(None)
            self._remove_state()


def main():
    daemon = BridgeDaemon()
    asyncio.run(daemon.serve())


if __name__ == "__main__":
    main()
