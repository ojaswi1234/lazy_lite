#!/usr/bin/env python3
"""
scripts/voice_tts_bridge.py - Low-Latency Free Edge Neural TTS Engine for Lite XL AI Sidebar.
Uses natural Microsoft Edge Neural voices (zero API key, zero local model RAM) with live
audio-synced subtitle timing via Windows WinMM MCI duration reporting.

Reads newline-delimited JSON commands from stdin:
  {"cmd": "speak", "text": "...", "kind": "progress"|"final", "voice_id": "...", "speed": 1.0}
  {"cmd": "stop"} | {"cmd": "pause"} | {"cmd": "resume"}
  {"cmd": "set_voice", "voice_id": "..."}
  {"cmd": "quit"}

Emits newline-delimited JSON status events on stdout:
  {"event": "ready", "has_key": true, "backend": "edge", "voice_id": "..."}
  {"event": "speaking", "speaking": true/false, "kind": "progress"|"final"}
  {"event": "subtitle", "text": "...", "idx": 0, "total": 1, "dur_ms": 3800}
  {"event": "subtitle_done"}
  {"event": "error", "message": "..."}
"""

import os
import re
import sys
import json
import time
import queue
import ctypes
import shutil
import tempfile
import threading
import subprocess
from concurrent.futures import ThreadPoolExecutor
from typing import List, Optional, Tuple

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", line_buffering=True)
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(encoding="utf-8", line_buffering=True)

DEFAULT_VOICE_ID = "EXAVITQu4vr4xnSDxMaL"  # Sarah (warm, natural female narrator)
DEFAULT_MODEL_ID = "eleven_flash_v2_5"
FALLBACK_MODEL_ID = "eleven_turbo_v2_5"


def _cleanup_stale_tmp_dirs(max_age_sec: int = 1800):
    """Best-effort sweep of orphaned lxl_eleven_tts_* temp dirs from earlier crashes."""
    try:
        base = tempfile.gettempdir()
        now = time.time()
        for name in os.listdir(base):
            if not name.startswith("lxl_eleven_tts_"):
                continue
            full = os.path.join(base, name)
            if not os.path.isdir(full):
                continue
            try:
                if (now - os.path.getmtime(full)) > max_age_sec:
                    shutil.rmtree(full, ignore_errors=True)
            except Exception:
                pass
    except Exception:
        pass


def _parse_elevenlabs_error(status_code: int, body_text: str) -> Tuple[str, str, str]:
    """Parses ElevenLabs JSON or text error payloads into (detail_status, message, err_code)."""
    detail_status = ""
    detail_msg = ""
    if body_text:
        try:
            parsed = json.loads(body_text)
            detail = parsed.get("detail") if isinstance(parsed, dict) else None
            if isinstance(detail, dict):
                detail_status = str(detail.get("status") or "").strip().lower()
                detail_msg = str(detail.get("message") or "").strip()
            elif isinstance(detail, str):
                detail_msg = detail.strip()
            elif isinstance(parsed, dict) and parsed.get("message"):
                detail_msg = str(parsed.get("message") or "").strip()
        except Exception:
            detail_msg = ""
    if not detail_msg:
        detail_msg = (body_text or "").strip().replace("\r", " ").replace("\n", " ")[:180]

    if status_code in (401, 403):
        err_code = "auth"
    elif status_code == 429 or "quota" in detail_status or "character_limit" in detail_status:
        err_code = "quota"
    elif status_code in (400, 422):
        err_code = "model"
    elif status_code >= 500:
        err_code = "server"
    else:
        err_code = "http"
    return detail_status, detail_msg, err_code

CURATED_VOICES = [
    ("en-US-AvaMultilingualNeural", "Ava — Warm Natural Female (Default)"),
    ("en-US-EmmaMultilingualNeural", "Emma — Calm & Clear Female"),
    ("en-US-AriaNeural", "Aria — Expressive Female"),
    ("en-IN-NeerjaExpressiveNeural", "Neerja — Expressive Indian English Female"),
    ("en-US-AndrewMultilingualNeural", "Andrew — Warm Narrator Male"),
    ("en-US-BrianMultilingualNeural", "Brian — Deep Crisp Male"),
]

# Natural Microsoft Edge Neural TTS voices (primary engine; accepts direct Edge short names
# as well as legacy voice IDs for backward compatibility with saved configs/teams).
DEFAULT_EDGE_VOICE = "en-US-AvaMultilingualNeural"
EDGE_VOICE_MAP = {
    "EXAVITQu4vr4xnSDxMaL": "en-US-AvaMultilingualNeural",     # Sarah / HR
    "21m00Tcm4TlvDq8ikWAM": "en-US-EmmaMultilingualNeural",    # Rachel
    "9BWtsMINqrJLrRacOk9x": "en-US-AriaNeural",                # Aria
    "XB0fDUnXU5powFXDhCwa": "en-IN-NeerjaExpressiveNeural",    # Charlotte / Neerja
    "JBFqnCBsd6RMkjVDRZzb": "en-US-AndrewMultilingualNeural",  # George / Technical
    "pNInz6obpgDQGcFmaJgB": "en-US-BrianMultilingualNeural",   # Adam / Systems
    # Legacy Interview Mode role IDs (distinct natural voices per persona)
    "L8fc0nX2ixLV6SQXn5la": "en-US-AndrewMultilingualNeural",  # Technical Evaluator (warm male)
    "AZnzlk1XvdvUeBnXmlld": "en-US-EmmaMultilingualNeural",    # Behavioral Assessor (calm female)
}


def _resolve_edge_voice(voice_id: str) -> str:
    raw = str(voice_id or "").strip()
    if not raw:
        return DEFAULT_EDGE_VOICE
    if raw in EDGE_VOICE_MAP:
        return EDGE_VOICE_MAP[raw]
    # Direct Edge Neural voice short name (e.g., "en-US-AvaMultilingualNeural")
    if "Neural" in raw and "-" in raw:
        return raw
    return DEFAULT_EDGE_VOICE


def _edge_rate_str(speed: float) -> str:
    try:
        sp = max(0.7, min(1.2, float(speed or 1.0)))
    except (TypeError, ValueError):
        sp = 1.0
    pct = int(round((sp - 1.0) * 100))
    return f"+{pct}%" if pct >= 0 else f"{pct}%"


def _prepare_edge_text(text: str) -> str:
    """Convert ElevenLabs SSML <break/> tags into natural punctuation for Edge TTS."""
    s = re.sub(r'\s*<break\s+time="[^"]+"\s*/>\s*', ", ", str(text or ""))
    s = re.sub(r"(?:,\s*){2,}", ", ", s)
    s = re.sub(r"([.!?])\s*,\s*", r"\1 ", s)
    s = re.sub(r"^\s*,\s*|\s*,\s*$", "", s)
    return re.sub(r"\s+", " ", s).strip()


_EMIT_LOCK = threading.Lock()


def emit(event: str, **kwargs):
    payload = {"event": event}
    payload.update(kwargs)
    line = json.dumps(payload, ensure_ascii=False) + "\n"
    try:
        with _EMIT_LOCK:
            sys.stdout.write(line)
            sys.stdout.flush()
    except Exception:
        pass


def load_elevenlabs_key() -> str:
    script_dir = os.path.dirname(os.path.abspath(__file__))
    keys_file = os.path.join(script_dir, "ai_api_keys.json")
    if os.path.exists(keys_file):
        try:
            with open(keys_file, "r", encoding="utf-8-sig") as f:
                data = json.load(f)
            val = (data.get("elevenlabs") or "").strip()
            if val:
                return val
        except Exception:
            pass

    for env_path in (
        os.path.join(script_dir, ".env"),
        os.path.join(os.path.dirname(script_dir), ".env"),
    ):
        if os.path.exists(env_path):
            try:
                with open(env_path, "r", encoding="utf-8-sig") as f:
                    for raw in f:
                        line = raw.strip()
                        if line and not line.startswith("#") and "=" in line:
                            k, v = line.split("=", 1)
                            k = k.strip()
                            v = v.strip().strip('"').strip("'")
                            if k in ("ELEVENLABS_API_KEY", "XI_API_KEY") and v:
                                return v
            except Exception:
                pass

    return (os.environ.get("ELEVENLABS_API_KEY") or os.environ.get("XI_API_KEY") or "").strip()


def sanitize_for_speech(text: str, kind: str = "final", max_chars: int = 1600) -> str:
    if not text:
        return ""
    s = str(text)

    # Remove control tags / Lite XL action cards
    s = re.sub(r"\[LITEXL:[^\]]*\]?", "", s)
    s = re.sub(r"\[STATUS:[^\]]*\]?", "", s)
    s = re.sub(r"\[IMAGE_GEN:[^\]]*\]?", "", s)
    s = re.sub(r"\[HITL_APPROVAL_REQUIRED[^\]]*\]?", "", s)
    s = re.sub(r"\[(?:AGENT|MCP|INFO|WARNING|DIAGNOSTIC)\]\s*", "", s)

    # Replace fenced code blocks with clean spoken cue + subtle ElevenLabs break
    s = re.sub(r"```[\s\S]*?```", ' code snippet shown in sidebar. <break time="0.3s" /> ', s)

    # Simplify markdown links `[label](url)` -> `label`
    s = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", r"\1", s)
    # Strip raw URLs except domain hint
    s = re.sub(r"https?://([^\s/]+)[^\s]*", r"\1", s)

    # Strip inline code backticks
    s = s.replace("`", "")

    # Give headings and bullet/numbered items subtle ElevenLabs native SSML <break> pacing
    def _fmt_heading(m):
        title = m.group(1).strip()
        if not title:
            return ""
        if title[-1] not in ".!?:":
            title += "."
        return f' {title} <break time="0.35s" /> '

    s = re.sub(r"^\s{0,3}#{1,6}\s+([^\r\n]+)$", _fmt_heading, s, flags=re.MULTILINE)
    s = re.sub(r"^\s*>\s*", "", s, flags=re.MULTILINE)
    s = re.sub(r"^\s*(?:[-*+•]|\d+[.)])\s+", '<break time="0.25s" /> ', s, flags=re.MULTILINE)
    s = re.sub(r"\*{1,3}|_{1,3}|~~", "", s)
    # Strip common status emojis/symbols that can produce awkward pauses
    s = re.sub(r"[⚡⚠️✅❌🎙️🔊🔴📋📁🔖📄🌳✂🔒🚫]+", " ", s)

    # Collapse markdown tables / pipes cleanly
    s = re.sub(r"\|", ", ", s)
    s = re.sub(r"-{3,}", " ", s)

    # Deduplicate consecutive <break .../> tags and normalize whitespace
    s = re.sub(r'(?:\s*<break\s+time="[^"]+"\s*/>\s*)+', ' <break time="0.3s" /> ', s)
    s = re.sub(r"\s+", " ", s).strip()
    s = re.sub(r'^(?:<break\s+time="[^"]+"\s*/>\s*)+', "", s)
    s = re.sub(r'(?:\s*<break\s+time="[^"]+"\s*/>)+$', "", s).strip()

    if kind == "progress":
        s = s.rstrip(".").strip()
        if len(s) > 160:
            s = s[:157].rsplit(" ", 1)[0] + "..."
        return s

    if len(s) > max_chars:
        cut = s[:max_chars]
        last_punct = max(cut.rfind(". "), cut.rfind("! "), cut.rfind("? "))
        if last_punct > max_chars * 0.55:
            s = cut[: last_punct + 1]
        else:
            s = cut.rsplit(" ", 1)[0] + "."
        s = s + " Full details are in the AI sidebar."

    return s.strip()


def _cap_break_tags(chunk: str, max_breaks: int = 3) -> str:
    """Cap SSML <break> tags per chunk per ElevenLabs Flash v2.5 stability guidance."""
    count = 0

    def _keep_or_drop(m):
        nonlocal count
        count += 1
        return m.group(0) if count <= max_breaks else " "

    out = re.sub(r'<break\s+time="[^"]+"\s*/>', _keep_or_drop, chunk)
    out = re.sub(r'^(?:<break\s+time="[^"]+"\s*/>\s*)+', "", out)
    out = re.sub(r'(?:\s*<break\s+time="[^"]+"\s*/>)+$', "", out)
    return re.sub(r"\s+", " ", out).strip()


def _strip_break_tags(text: Optional[str]) -> Optional[str]:
    if not text:
        return None
    cleaned = re.sub(r'<break\s+time="[^"]+"\s*/>', " ", text)
    cleaned = re.sub(r"\s+", " ", cleaned).strip()
    return cleaned or None


def split_sentences(text: str, max_chunk: int = 240) -> List[str]:
    if not text:
        return []
    parts = re.split(r"(?<=[.!?])\s+", text)
    chunks: List[str] = []
    cur = ""
    for part in parts:
        part = part.strip()
        if not part:
            continue
        if len(part) > max_chunk:
            # Break very long clauses on commas/semicolons or spaces
            sub_parts = re.split(r"(?<=[,;:])\s+", part)
            for sp in sub_parts:
                sp = sp.strip()
                if not sp:
                    continue
                if cur and len(cur) + 1 + len(sp) <= max_chunk:
                    cur = cur + " " + sp
                else:
                    if cur:
                        chunks.append(cur)
                    if len(sp) <= max_chunk:
                        cur = sp
                    else:
                        words = sp.split(" ")
                        tmp = ""
                        for w in words:
                            if tmp and len(tmp) + 1 + len(w) > max_chunk:
                                chunks.append(tmp)
                                tmp = w
                            else:
                                tmp = (tmp + " " + w) if tmp else w
                        cur = tmp
        elif cur and len(cur) + 1 + len(part) <= max_chunk:
            cur = cur + " " + part
        else:
            if cur:
                chunks.append(cur)
            cur = part
    if cur:
        chunks.append(cur)
    return [_cap_break_tags(c, max_breaks=3) for c in chunks if c and c.strip()]


class AudioPlayer:
    """Non-blocking, interruptible MP3 player using native WinMM MCI on Windows or CLI players elsewhere."""

    def __init__(self):
        self.is_win = sys.platform == "win32"
        self.winmm = ctypes.windll.winmm if self.is_win else None
        self.kernel32 = ctypes.windll.kernel32 if self.is_win else None
        self._seq = 0

    def _mci_error_msg(self, rc: int) -> str:
        if not self.winmm:
            return f"code {rc}"
        try:
            ebuf = ctypes.create_unicode_buffer(256)
            if self.winmm.mciGetErrorStringW(int(rc), ebuf, 255):
                msg = ebuf.value.strip()
                if msg:
                    return f"{msg} (code {rc})"
        except Exception:
            pass
        return f"code {rc}"

    def _win_mci_path(self, path: str) -> str:
        if not self.kernel32:
            return path
        try:
            sbuf = ctypes.create_unicode_buffer(512)
            n = self.kernel32.GetShortPathNameW(path, sbuf, 511)
            if n and sbuf.value:
                return sbuf.value
        except Exception:
            pass
        return path

    def play_mp3(self, mp3_path: str, interrupt_evt: threading.Event, pause_check=None, on_start=None):
        if interrupt_evt.is_set() or not mp3_path or not os.path.exists(mp3_path):
            return
        try:
            if os.path.getsize(mp3_path) <= 0:
                raise RuntimeError("Synthesized audio chunk was empty")
        except OSError as exc:
            raise RuntimeError(f"Audio file inaccessible: {exc}")

        if self.is_win and self.winmm is not None:
            self._seq += 1
            alias = f"lxl_tts_{os.getpid()}_{self._seq}"
            mci_path = self._win_mci_path(mp3_path)
            buf = ctypes.create_unicode_buffer(256)
            rc_open = self.winmm.mciSendStringW(
                f'open "{mci_path}" type mpegvideo alias {alias}', buf, 255, 0
            )
            if rc_open != 0:
                raise RuntimeError(f"Windows audio open failed: {self._mci_error_msg(rc_open)}")
            try:
                dur_ms = 0
                try:
                    self.winmm.mciSendStringW(f"set {alias} time format milliseconds", buf, 255, 0)
                    len_buf = ctypes.create_unicode_buffer(64)
                    if self.winmm.mciSendStringW(f"status {alias} length", len_buf, 63, 0) == 0:
                        dur_ms = max(0, int(float(len_buf.value.strip() or 0)))
                except Exception:
                    dur_ms = 0
                rc_play = self.winmm.mciSendStringW(f"play {alias}", buf, 255, 0)
                if rc_play != 0:
                    raise RuntimeError(f"Windows audio play failed: {self._mci_error_msg(rc_play)}")
                if on_start is not None:
                    try:
                        on_start(dur_ms)
                    except Exception:
                        pass
                mci_paused = False
                not_ready_since = None
                while not interrupt_evt.is_set():
                    st_buf = ctypes.create_unicode_buffer(64)
                    rc_st = self.winmm.mciSendStringW(
                        f"status {alias} mode", st_buf, 63, 0
                    )
                    mode = st_buf.value.strip().lower() if rc_st == 0 else "stopped"
                    if mode == "not ready":
                        if not_ready_since is None:
                            not_ready_since = time.monotonic()
                        if time.monotonic() - not_ready_since < 0.6:
                            time.sleep(0.04)
                            continue
                        break
                    not_ready_since = None
                    if mode not in ("playing", "seeking", "paused"):
                        break
                    # Honor pause/resume requests (candidate speaking during TTS)
                    if pause_check is not None:
                        want_pause = bool(pause_check())
                        if want_pause and not mci_paused:
                            if self.winmm.mciSendStringW(f"pause {alias}", buf, 255, 0) == 0:
                                mci_paused = True
                        elif not want_pause and mci_paused:
                            if self.winmm.mciSendStringW(f"resume {alias}", buf, 255, 0) == 0:
                                mci_paused = False
                    time.sleep(0.04)
            finally:
                try:
                    self.winmm.mciSendStringW(f"stop {alias}", buf, 255, 0)
                    self.winmm.mciSendStringW(f"close {alias}", buf, 255, 0)
                except Exception:
                    pass
        else:
            player_cmd = None
            for exe in ("afplay", "ffplay", "mpg123", "mpv"):
                found = shutil.which(exe)
                if found:
                    if exe == "ffplay":
                        player_cmd = [found, "-nodisp", "-autoexit", "-loglevel", "quiet", mp3_path]
                    elif exe == "mpv":
                        player_cmd = [found, "--no-video", "--really-quiet", mp3_path]
                    else:
                        player_cmd = [found, mp3_path]
                    break
            if not player_cmd:
                raise RuntimeError("No audio player found (afplay/ffplay/mpg123/mpv)")
            proc = subprocess.Popen(player_cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            if on_start is not None:
                try:
                    on_start(0)
                except Exception:
                    pass
            try:
                while proc.poll() is None:
                    if interrupt_evt.is_set():
                        proc.terminate()
                        break
                    time.sleep(0.04)
                if proc.returncode not in (0, None) and not interrupt_evt.is_set():
                    raise RuntimeError(f"Audio player exited with code {proc.returncode}")
            finally:
                if proc.poll() is None:
                    proc.kill()


class ElevenLabsTTSWorker:
    def __init__(self):
        _cleanup_stale_tmp_dirs()
        self.voice_id = os.environ.get("ELEVENLABS_VOICE_ID", DEFAULT_VOICE_ID)
        self.model_id = os.environ.get("ELEVENLABS_MODEL_ID", DEFAULT_MODEL_ID)
        self.api_key = load_elevenlabs_key()
        self.player = AudioPlayer()
        self.interrupt_evt = threading.Event()
        self.lock = threading.Lock()
        self.cmd_queue: "queue.Queue[dict]" = queue.Queue()
        self.running = True
        self._paused = False
        self._missing_key_notified = False
        self._eleven_cooldown_until = 0.0
        self._edge_fallback_notified = False
        self._client = None
        self._httpx_unavailable = False
        self._prefetch_pool = ThreadPoolExecutor(max_workers=2)
        self._tmp_dir = tempfile.mkdtemp(prefix="lxl_eleven_tts_")
        self._play_gen = 0

    def _get_client(self):
        if self._httpx_unavailable:
            return None
        if self._client is None:
            try:
                import httpx
                self._client = httpx.Client(timeout=20.0)
            except ImportError:
                self._httpx_unavailable = True
                return None
        return self._client

    def _post_tts_request(self, url: str, headers: dict, payload: dict) -> Tuple[int, bytes, str, dict]:
        """Posts TTS synthesis request via httpx when available, else stdlib urllib."""
        client = self._get_client()
        if client is not None:
            resp = client.post(
                url,
                params={"output_format": "mp3_44100_128"},
                headers=headers,
                json=payload,
            )
            return resp.status_code, resp.content, resp.text, dict(resp.headers)

        import urllib.request
        import urllib.error

        full_url = f"{url}?output_format=mp3_44100_128"
        req = urllib.request.Request(
            full_url,
            data=json.dumps(payload).encode("utf-8"),
            headers=headers,
            method="POST",
        )
        try:
            with urllib.request.urlopen(req, timeout=20.0) as resp:
                raw = resp.read()
                return resp.status, raw, "", dict(resp.headers)
        except urllib.error.HTTPError as he:
            raw = he.read()
            txt = raw.decode("utf-8", errors="replace") if raw else str(he)
            return he.code, b"", txt, dict(he.headers or {})

    def _synthesize_edge_tts(self, text: str, voice_id: str, speed: float = 1.0, reason: str = "", cancel_evt: Optional[threading.Event] = None) -> Optional[str]:
        """Primary free natural Microsoft Edge Neural TTS engine (no API key or local model needed)."""
        ev = cancel_evt if cancel_evt is not None else self.interrupt_evt
        if ev.is_set():
            return None
        plain = _prepare_edge_text(text)
        if not plain:
            return None
        edge_voice = _resolve_edge_voice(voice_id)
        try:
            import asyncio
            import edge_tts

            rate_str = _edge_rate_str(speed)
            voices_to_try = [edge_voice]
            if edge_voice != DEFAULT_EDGE_VOICE:
                voices_to_try.append(DEFAULT_EDGE_VOICE)

            last_exc = None
            for v_idx, v_name in enumerate(voices_to_try):
                for attempt in range(2):
                    if ev.is_set():
                        return None
                    fd, path = tempfile.mkstemp(suffix=".mp3", dir=self._tmp_dir)
                    os.close(fd)
                    try:
                        async def _save(target_voice=v_name, target_path=path):
                            comm = edge_tts.Communicate(
                                plain,
                                target_voice,
                                rate=rate_str,
                                connect_timeout=8,
                                receive_timeout=18,
                                max_retries=1,
                            )
                            await comm.save(target_path)

                        asyncio.run(_save())
                        if ev.is_set():
                            try:
                                os.remove(path)
                            except Exception:
                                pass
                            return None
                        if os.path.exists(path) and os.path.getsize(path) > 0:
                            return path
                        raise RuntimeError("Edge Neural TTS returned empty audio.")
                    except Exception as exc:
                        last_exc = exc
                        try:
                            os.remove(path)
                        except Exception:
                            pass
                        # Brief backoff for transient WebSocket close 1006 drops
                        if attempt == 0 and not ev.wait(0.35):
                            continue
                        break
                if v_idx == 0 and len(voices_to_try) > 1 and not ev.is_set():
                    emit("status", state="tts_voice_retry", backend="edge", voice=voices_to_try[1])
            if not ev.is_set():
                emit("error", code="edge_tts", message=f"Edge Neural TTS error: {last_exc}")
            return None
        except Exception as exc:
            if not ev.is_set():
                emit("error", code="edge_tts", message=f"Edge Neural TTS error: {exc}")
            return None

    def _synthesize_chunk(
        self,
        text: str,
        voice_id: str,
        model_id: str,
        speed: float = 1.0,
        stability: float = 0.52,
        previous_text: Optional[str] = None,
        next_text: Optional[str] = None,
        cancel_evt: Optional[threading.Event] = None,
    ) -> Optional[str]:
        ev = cancel_evt if cancel_evt is not None else self.interrupt_evt
        if ev.is_set() or not text:
            return None
        # Free Microsoft Edge Neural TTS is the primary & sole active TTS engine.
        return self._synthesize_edge_tts(text, voice_id, speed=speed, reason="primary", cancel_evt=ev)

    def enqueue(self, req: dict):
        cmd = req.get("cmd")
        if cmd == "quit":
            self.running = False
            self.interrupt_evt.set()
            self._drain_queue()
            self.cmd_queue.put({"cmd": "quit"})
            return
        if cmd == "stop":
            with self.lock:
                self._play_gen += 1
            self._paused = False
            self.interrupt_evt.set()
            self._drain_queue()
            return
        if cmd == "pause":
            self._paused = True
            emit("status", state="tts_paused")
            return
        if cmd == "resume":
            self._paused = False
            emit("status", state="tts_resumed")
            return
        if cmd == "set_voice":
            vid = (req.get("voice_id") or "").strip()
            if vid:
                self.voice_id = vid
            return
        if cmd == "speak":
            kind = req.get("kind") or "final"
            if kind == "final":
                # New final answer clears any prior pause state and preempts older speech
                with self.lock:
                    self._play_gen += 1
                    req["_gen"] = self._play_gen
                self._paused = False
                self.interrupt_evt.set()
                self._drain_queue(kinds={"progress", "final"})
            elif kind == "progress":
                # Progress whispers never bump _play_gen (so they can't invalidate a queued final answer!)
                with self.lock:
                    req["_gen"] = self._play_gen
                self._drain_queue(kinds={"progress"})
            self.cmd_queue.put(req)

    def _drain_queue(self, kinds: Optional[set] = None):
        kept = []
        while True:
            try:
                item = self.cmd_queue.get_nowait()
            except queue.Empty:
                break
            if kinds is not None and item.get("cmd") == "speak" and item.get("kind", "final") not in kinds:
                kept.append(item)
        for item in kept:
            self.cmd_queue.put(item)

    def _speak_request(self, req: dict):
        kind = str(req.get("kind") or "final")
        raw_text = req.get("text") or ""
        voice_id = str(req.get("voice_id") or self.voice_id or DEFAULT_VOICE_ID).strip() or DEFAULT_VOICE_ID
        model_id = str(req.get("model_id") or self.model_id or DEFAULT_MODEL_ID).strip() or DEFAULT_MODEL_ID
        try:
            speed = float(req.get("speed") or 1.0)
        except (TypeError, ValueError):
            speed = 1.0
        try:
            stability = float(req.get("stability") if req.get("stability") is not None else 0.52)
        except (TypeError, ValueError):
            stability = 0.52

        clean = sanitize_for_speech(raw_text, kind=kind)
        if not clean:
            if kind == "final":
                emit("subtitle_done")
            emit("speaking", speaking=False, kind=kind, skipped=True)
            return

        with self.lock:
            if req.get("_gen") != self._play_gen:
                return
            # Per-utterance cancel event so orphaned prefetch threads never leak into the next turn
            cancel_evt = threading.Event()
            self.interrupt_evt = cancel_evt
            if kind == "final":
                self._paused = False
        chunks = [clean] if kind == "progress" else split_sentences(clean, max_chunk=240)
        if not chunks:
            if kind == "final":
                emit("subtitle_done")
            emit("speaking", speaking=False, kind=kind, skipped=True)
            return

        # Signal synthesizing first so callers know Edge TTS is busy without
        # falsely marking audio as playing (keeps subtitle safety timeout honest).
        emit("status", state="synthesizing", kind=kind)
        speaking_emitted = False
        next_fut = None
        try:
            # Prefetch upcoming chunk for seamless cadence
            next_fut = self._prefetch_pool.submit(
                self._synthesize_chunk,
                chunks[0],
                voice_id,
                model_id,
                speed,
                stability,
                None,
                chunks[1] if len(chunks) > 1 else None,
                cancel_evt,
            )
            for i in range(len(chunks)):
                if cancel_evt.is_set() or not self.running:
                    break
                cur_path = next_fut.result()
                next_fut = None
                if i + 1 < len(chunks) and not cancel_evt.is_set() and self.running:
                    next_fut = self._prefetch_pool.submit(
                        self._synthesize_chunk,
                        chunks[i + 1],
                        voice_id,
                        model_id,
                        speed,
                        stability,
                        chunks[i],
                        chunks[i + 2] if i + 2 < len(chunks) else None,
                        cancel_evt,
                    )
                if not cur_path:
                    break
                try:
                    sub_txt = _prepare_edge_text(chunks[i])
                    idx_snap = i
                    total_snap = len(chunks)

                    def _emit_sub(dur_ms, _t=sub_txt, _i=idx_snap, _n=total_snap, _k=kind):
                        nonlocal speaking_emitted
                        if not speaking_emitted:
                            speaking_emitted = True
                            emit("speaking", speaking=True, kind=_k)
                        if _k == "final" and _t:
                            emit("subtitle", text=_t, idx=_i, total=_n, dur_ms=int(dur_ms or 0))

                    self.player.play_mp3(
                        cur_path,
                        cancel_evt,
                        pause_check=lambda: self._paused,
                        on_start=_emit_sub,
                    )
                finally:
                    try:
                        os.remove(cur_path)
                    except Exception:
                        pass
        except Exception as exc:
            emit("error", code="audio", message=f"TTS playback error: {exc}")
        finally:
            if next_fut is not None:
                try:
                    if next_fut.done() and not next_fut.cancelled():
                        leftover = next_fut.result()
                        if leftover and os.path.exists(leftover):
                            os.remove(leftover)
                    else:
                        next_fut.cancel()
                except Exception:
                    pass
            if kind == "final":
                emit("subtitle_done")
            if speaking_emitted:
                emit("speaking", speaking=False, kind=kind)
            else:
                emit("speaking", speaking=False, kind=kind, skipped=True)

    def run(self):
        emit("ready", has_key=True, backend="edge", voice_id=_resolve_edge_voice(self.voice_id))

        def stdin_reader():
            while self.running:
                try:
                    line = sys.stdin.readline()
                except Exception:
                    break
                if not line:
                    self.enqueue({"cmd": "quit"})
                    break
                line = line.strip()
                if not line:
                    continue
                try:
                    req = json.loads(line)
                    if isinstance(req, dict):
                        self.enqueue(req)
                except Exception:
                    pass

        reader_t = threading.Thread(target=stdin_reader, daemon=True)
        reader_t.start()

        try:
            while self.running:
                try:
                    req = self.cmd_queue.get(timeout=0.2)
                except queue.Empty:
                    continue
                if req.get("cmd") == "quit":
                    break
                if req.get("cmd") == "speak":
                    self._speak_request(req)
        finally:
            self.running = False
            self.interrupt_evt.set()
            try:
                if self._client:
                    self._client.close()
            except Exception:
                pass
            try:
                self._prefetch_pool.shutdown(wait=False)
            except Exception:
                pass
            shutil.rmtree(self._tmp_dir, ignore_errors=True)


def main():
    if "--list-voices" in sys.argv:
        print(json.dumps([{"id": vid, "label": lbl} for vid, lbl in CURATED_VOICES]))
        return
    if "--test-sanitize" in sys.argv:
        sample = "## Summary\n[STATUS: Analyzing files]\nDone editing `foo.lua`.\n```lua\nprint('hi')\n```\nCheck [docs](https://example.com)!"
        print(json.dumps({
            "sanitized": sanitize_for_speech(sample, "final"),
            "chunks": split_sentences("First sentence here. Second sentence follows quickly! And third?", 45),
        }))
        return

    worker = ElevenLabsTTSWorker()
    worker.run()


if __name__ == "__main__":
    main()
