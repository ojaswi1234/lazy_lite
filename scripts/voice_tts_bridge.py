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
from typing import Any, List, Optional, Tuple
from collections import OrderedDict

_TTS_LOG_PATH = os.path.join(tempfile.gettempdir(), "lite-xl-tts-diagnostics.log")
_TTS_LOG_LOCK = threading.Lock()


def _tts_log(event: str, **kwargs):
    """Lightweight rotating JSONL telemetry log (%TEMP%/lite-xl-tts-diagnostics.log, <= 512 KB)."""
    try:
        rec = {"ts": time.strftime("%Y-%m-%dT%H:%M:%S"), "event": event}
        rec.update(kwargs)
        line = json.dumps(rec, ensure_ascii=False) + "\n"
        with _TTS_LOG_LOCK:
            if os.path.exists(_TTS_LOG_PATH) and os.path.getsize(_TTS_LOG_PATH) > 524288:
                bak = _TTS_LOG_PATH + ".old"
                try:
                    os.replace(_TTS_LOG_PATH, bak)
                except Exception:
                    pass
            with open(_TTS_LOG_PATH, "a", encoding="utf-8") as lf:
                lf.write(line)
    except Exception:
        pass


_VOICE_LANES = {
    "female": [
        "en-US-AvaMultilingualNeural",
        "en-US-AriaNeural",
        "en-US-EmmaMultilingualNeural",
        "en-US-JennyNeural",
        "en-US-MichelleNeural",
        "en-IN-NeerjaExpressiveNeural",
        "en-IN-NeerjaNeural",
        "en-GB-HollieNeural",
        "en-AU-NatashaNeural",
        "en-IE-EmilyNeural",
        "en-CA-ClaraNeural",
    ],
    "male": [
        "en-US-AndrewMultilingualNeural",
        "en-US-BrianMultilingualNeural",
        "en-US-ChristopherNeural",
        "en-US-GuyNeural",
        "en-US-EricNeural",
        "en-IN-PrabhatNeural",
        "en-GB-OliverNeural",
        "en-AU-WilliamMultilingualNeural",
        "en-IE-ConnorNeural",
        "en-CA-LiamNeural",
    ],
}


def _voice_siblings(voice_name: str) -> List[str]:
    for lane in _VOICE_LANES.values():
        if voice_name in lane:
            return [voice_name] + [v for v in lane if v != voice_name]
    out = [voice_name]
    if DEFAULT_EDGE_VOICE not in out:
        out.append(DEFAULT_EDGE_VOICE)
    return out

if hasattr(sys.stdin, "reconfigure"):
    sys.stdin.reconfigure(encoding="utf-8", errors="replace")
if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace", line_buffering=True)
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(encoding="utf-8", errors="replace", line_buffering=True)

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
    # US English
    ("en-US-AvaMultilingualNeural",      "Ava (US) — Warm Natural Female (Default)"),
    ("en-US-EmmaMultilingualNeural",     "Emma (US) — Calm & Clear Female"),
    ("en-US-AriaNeural",                 "Aria (US) — Expressive Female"),
    ("en-US-JennyNeural",                "Jenny (US) — Friendly Conversational Female"),
    ("en-US-MichelleNeural",             "Michelle (US) — Clear Narrator Female"),
    ("en-US-AndrewMultilingualNeural",   "Andrew (US) — Warm Narrator Male"),
    ("en-US-BrianMultilingualNeural",    "Brian (US) — Deep Crisp Male"),
    ("en-US-ChristopherNeural",          "Christopher (US) — Authoritative Male"),
    ("en-US-GuyNeural",                  "Guy (US) — Conversational Male"),
    ("en-US-EricNeural",                 "Eric (US) — Steady Clear Male"),
    # Indian English
    ("en-IN-NeerjaExpressiveNeural",     "Neerja (IN) — Expressive Indian Female"),
    ("en-IN-NeerjaNeural",               "Neerja (IN) — Warm Indian Female"),
    ("en-IN-PrabhatNeural",              "Prabhat (IN) — Natural Indian Male"),
    # UK / British English
    ("en-GB-HollieNeural",               "Hollie (UK) — Natural British Female"),
    ("en-GB-OliverNeural",               "Oliver (UK) — Natural British Male"),
    # Australian / Irish / Canadian English
    ("en-AU-NatashaNeural",              "Natasha (AU) — Australian Female"),
    ("en-AU-WilliamMultilingualNeural",  "William (AU) — Australian Male"),
    ("en-IE-EmilyNeural",                "Emily (IE) — Irish Female"),
    ("en-IE-ConnorNeural",               "Connor (IE) — Irish Male"),
    ("en-CA-ClaraNeural",                "Clara (CA) — Canadian Female"),
    ("en-CA-LiamNeural",                 "Liam (CA) — Canadian Male"),
]

# Natural Microsoft Edge Neural TTS voices (primary engine; accepts direct Edge short names
# as well as legacy voice IDs for backward compatibility with saved configs/teams).
DEFAULT_EDGE_VOICE = "en-US-AvaMultilingualNeural"
EDGE_VOICE_MAP = {
    "EXAVITQu4vr4xnSDxMaL": "en-US-AvaMultilingualNeural",     # Sarah / HR
    "21m00Tcm4TlvDq8ikWAM": "en-US-EmmaMultilingualNeural",    # Rachel
    "9BWtsMINqrJLrRacOk9x": "en-US-AriaNeural",                # Aria
    "XB0fDUnXU5powFXDhCwa": "en-IN-NeerjaExpressiveNeural",    # Charlotte / Neerja
    "JBFqnCBsd6RMkjVDRZzb": "en-US-BrianMultilingualNeural",   # George / Technical (fast & reliable)
    "pNInz6obpgDQGcFmaJgB": "en-US-BrianMultilingualNeural",   # Adam / Systems
    # Legacy Interview Mode role IDs (distinct natural voices per persona)
    "L8fc0nX2ixLV6SQXn5la": "en-US-BrianMultilingualNeural",   # Technical Evaluator (crisp reliable male)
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
    """Strip any legacy SSML <break/> tags and collapse redundant pause punctuation for snappy Edge TTS."""
    s = re.sub(r'\s*<break\s+time="[^"]+"\s*/>\s*', " ", str(text or ""))
    s = re.sub(r"(?:,\s*){2,}", ", ", s)
    s = re.sub(r"([.!?])\s*[,;:]\s*", r"\1 ", s)
    s = re.sub(r"[,;:]\s*([.!?])", r"\1", s)
    s = re.sub(r"\.{2,}", ".", s)
    s = re.sub(r"^\s*[,;:]\s*|\s*[,;:]\s*$", "", s)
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


def _fix_mojibake(s: str) -> str:
    """Repair classic UTF-8 decoded as Windows-1252 mojibake (prevents TTS saying 'euro' for '—'/'–'/'’')."""
    if not s:
        return s
    repls = (
        ("â€”", ", "),   # em-dash
        ("â€“", ", "),   # en-dash
        ("â€•", ", "),   # horizontal bar
        ("â€™", "'"),    # right single quote / apostrophe
        ("â€˜", "'"),    # left single quote
        ("â€œ", '"'),    # left double quote
        ("â€\x9d", '"'), # right double quote
        ("â€", '"'),    # right double quote (cp1252)
        ("â€¦", "."),    # ellipsis
        ("â€¢", " "),    # bullet
        ("â†’", " to "), # right arrow
        ("â†", " "),    # left arrow
        ("â‰¤", " less than or equal to "),
        ("â‰¥", " greater than or equal to "),
        ("â‰ ", " not equal to "),
        ("Â ", " "),     # non-breaking space
        ("\u00a0", " "),
        ("â€", " "),     # stray partial cp1252 euro mojibake prefix
    )
    for bad, good in repls:
        if bad in s:
            s = s.replace(bad, good)
    # Normalize Unicode dashes/arrows/bullets directly
    s = s.replace("—", ", ").replace("–", ", ").replace("―", ", ").replace("−", " minus ")
    s = s.replace("→", " to ").replace("←", " ").replace("⇒", " implies ").replace("•", " ")
    s = s.replace("‘", "'").replace("’", "'").replace("“", '"').replace("”", '"').replace("…", ".")
    return s


def _strip_code_and_ascii_lines(s: str) -> str:
    """Drop raw code lines, markdown tables, comments, and ASCII diagrams so TTS only speaks prose."""
    out_lines: List[str] = []
    code_kw = re.compile(
        r"^\s*(?:def|class|public|private|protected|static|void|int|long|float|double|boolean|bool|char|"
        r"String|vector|unordered_map|let|const|var|func|fn|import|#include|package|struct|"
        r"return|for\s*\(|while\s*\(|if\s*\(|else\s*\{|elif\s+|switch\s*\(|catch\s*\(|try\s*\{|SELECT\s+|"
        r"INSERT\s+|UPDATE\s+|DELETE\s+|CREATE\s+TABLE|//|/\*|\*/|--\s)"
    )
    code_punct = re.compile(r"(?:[;{}]|=>|::|\(\s*\)|==|!=|<=|>=|\+\+|\.[A-Za-z_]\w*\()")
    for raw in s.splitlines():
        line = raw.strip()
        if not line:
            out_lines.append("")
            continue
        # Pure separator / box borders / ASCII rules
        if re.match(r"^[\s\-_=+|/\\*#.:<>^v~]+$", line):
            continue
        # Markdown table row
        if line.startswith("|") and line.endswith("|") and line.count("|") >= 2:
            continue
        # High ASCII-art / diagram symbol density
        sym_cnt = sum(1 for ch in line if ch in "|/\\+=<>[]{}#*~^")
        if sym_cnt >= 4 and (sym_cnt / max(1, len(line))) >= 0.20:
            continue
        # Indented code statements (2-space, 4-space, or tab indented)
        if re.match(r"^(?:\t|  +)\S", raw) and (
            (code_kw.match(line) and (code_punct.search(line) or line.endswith(":")))
            or (re.match(r"^(?:\t| {4})\S", raw) and code_punct.search(line))
        ):
            continue
        # Obvious code lines (even unindented)
        if code_kw.match(line) and (code_punct.search(line) or line.endswith(":")):
            continue
        # Assignment / call-heavy single lines with semicolon or braces
        if (line.endswith(";") or line.endswith("{") or line == "}") and len(line) <= 140:
            continue
        out_lines.append(raw)
    return "\n".join(out_lines)


def _norm_sentence_key(sent: str) -> str:
    return re.sub(r"[^a-z0-9]+", " ", str(sent or "").lower()).strip()


def _dedupe_sentences(text: str, prev_keys: Optional[set] = None) -> Tuple[str, set]:
    """Remove repeated sentences inside a response and verbatim repeats from the prior spoken turn."""
    parts = [p.strip() for p in re.split(r"(?<=[.!?])\s+", text) if p and p.strip()]
    if not parts:
        return "", set()
    kept: List[str] = []
    seen_now: set = set()
    prev_set = prev_keys or set()
    for p in parts:
        key = _norm_sentence_key(p)
        if not key:
            continue
        if key in seen_now:
            continue
        seen_now.add(key)
        # Skip verbatim echoes of long sentences already spoken in the immediately prior turn
        if len(key) >= 28 and key in prev_set:
            continue
        kept.append(p)
    # Never silence the entire reply if every sentence matched prev_keys
    if not kept:
        kept_fallback: List[str] = []
        fb_seen: set = set()
        for p in parts:
            key = _norm_sentence_key(p)
            if key and key not in fb_seen:
                fb_seen.add(key)
                kept_fallback.append(p)
        return " ".join(kept_fallback), fb_seen
    return " ".join(kept), seen_now


def sanitize_for_speech(text: str, kind: str = "final", max_chars: int = 1600) -> str:
    if not text:
        return ""
    s = _fix_mojibake(str(text))

    # Remove control tags / Lite XL action cards / Tutor Whiteboard / Coding directives
    s = re.sub(r"\[TUTOR_BOARD[^\]]*\][\s\S]*?\[/TUTOR_BOARD\]", " ", s)
    s = re.sub(r"\[TUTOR_BOARD[^\]]*\][\s\S]*$", " ", s)
    s = re.sub(r"\[START_CODING[^\]]*\]", " ", s)
    s = re.sub(r"\[END_CODING\]", " ", s)
    s = re.sub(r"\[LITEXL:[^\]]*\]?", "", s)
    s = re.sub(r"\[STATUS:[^\]]*\]?", "", s)
    s = re.sub(r"\[IMAGE_GEN:[^\]]*\]?", "", s)
    s = re.sub(r"\[HITL_APPROVAL_REQUIRED[^\]]*\]?", "", s)
    s = re.sub(r"\[(?:AGENT|MCP|INFO|WARNING|DIAGNOSTIC)\]\s*", "", s)

    # Strip HTML detail/summary blocks & real HTML tags (preserve math comparisons like x < 10 and y > 5)
    s = re.sub(r"<details[^>]*>[\s\S]*?</details>", " ", s, flags=re.IGNORECASE)
    s = re.sub(r"<details[^>]*>[\s\S]*$", " ", s, flags=re.IGNORECASE)
    s = re.sub(r"</?[A-Za-z][A-Za-z0-9-]*(?:\s[^>]*)?>", " ", s)

    # Skip ALL fenced code blocks (closed AND unclosed!)
    s = re.sub(r"```[\s\S]*?```", " ", s)
    s = re.sub(r"```[\s\S]*$", " ", s)

    # Strip raw code statements, markdown tables, and ASCII diagrams
    s = _strip_code_and_ascii_lines(s)

    # Simplify markdown links `[label](url)` -> `label`
    s = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", r"\1", s)
    # Strip raw URLs except domain hint
    s = re.sub(r"https?://([^\s/]+)[^\s]*", r"\1", s)

    # Strip inline comments, inline code backticks, and normalize common tech shorthand
    s = re.sub(r"/\*[\s\S]*?\*/", " ", s)
    s = s.replace("`", "")
    s = re.sub(r"\bk8s\b", "Kubernetes", s, flags=re.IGNORECASE)
    s = re.sub(r"\bCI/CD\b", "C I C D", s)
    s = s.replace("->", " to ").replace("!=", " not equal to ").replace("&&", " and ").replace("||", " or ")

    # Keep headings and bullet/numbered items crisp without injecting extra pause tags or commas
    def _fmt_heading(m):
        title = m.group(1).strip()
        if not title:
            return ""
        if title[-1] not in ".!?:":
            title += "."
        return f" {title} "

    s = re.sub(r"^\s{0,3}#{1,6}\s+([^\r\n]+)$", _fmt_heading, s, flags=re.MULTILINE)
    s = re.sub(r"^\s*>\s*", "", s, flags=re.MULTILINE)
    s = re.sub(r"^\s*(?:[-*+•]|\d+[.)])\s+", " ", s, flags=re.MULTILINE)
    s = re.sub(r"\*{1,3}|_{1,3}|~~", "", s)
    # Strip common status emojis/symbols that can produce awkward pauses
    s = re.sub(r"[⚡⚠️✅❌🎙️🔊🔴📋📁🔖📄🌳✂🔒🚫]+", " ", s)

    # Collapse markdown tables / pipes / rules / standalone hyphens / blank-line section breaks cleanly
    s = re.sub(r"[—–]+", ", ", s)
    s = re.sub(r"\s+[-]+\s+", ", ", s)
    s = re.sub(r"[|\\{}^~]+", " ", s)
    s = re.sub(r"-{2,}", " ", s)
    s = re.sub(r"={2,}", " ", s)
    s = re.sub(r"\r?\n+", " ", s)

    # Strip any remaining <break .../> tags and normalize whitespace/punctuation
    s = re.sub(r'\s*<break\s+time="[^"]+"\s*/>\s*', " ", s)
    s = re.sub(r"([.!?])\s*[,;:]\s*", r"\1 ", s)
    s = re.sub(r"\.{2,}", ".", s)
    s = re.sub(r"\s+", " ", s).strip()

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


def split_sentences(text: str, max_chunk: int = 240, first_max_chunk: Optional[int] = None) -> List[str]:
    if not text:
        return []
    parts = re.split(r"(?<=[.!?])\s+", text)
    chunks: List[str] = []
    cur = ""

    def _cur_limit() -> int:
        if first_max_chunk is not None and len(chunks) == 0:
            return first_max_chunk
        return max_chunk

    for part in parts:
        part = part.strip()
        if not part:
            continue
        lim = _cur_limit()
        if len(part) > lim:
            # Break very long clauses on commas/semicolons or spaces (fast opening chunk!)
            sub_parts = re.split(r"(?<=[,;:])\s+", part)
            for sp in sub_parts:
                sp = sp.strip()
                if not sp:
                    continue
                lim = _cur_limit()
                if cur and len(cur) + 1 + len(sp) <= lim:
                    cur = cur + " " + sp
                else:
                    if cur:
                        chunks.append(cur)
                        lim = _cur_limit()
                    if len(sp) <= lim:
                        cur = sp
                    else:
                        words = sp.split(" ")
                        tmp = ""
                        for w in words:
                            lim = _cur_limit()
                            if tmp and len(tmp) + 1 + len(w) > lim:
                                chunks.append(tmp)
                                tmp = w
                            else:
                                tmp = (tmp + " " + w) if tmp else w
                        cur = tmp
        elif cur and len(cur) + 1 + len(part) <= lim:
            cur = cur + " " + part
        else:
            if cur:
                chunks.append(cur)
            cur = part
    if cur:
        chunks.append(cur)
    return [_cap_break_tags(c, max_breaks=3) for c in chunks if c and c.strip()]


def _compress_internal_silence(pcm, sr: int = 24000, max_pause_ms: int = 120, frame_ms: int = 10, threshold: int = 120, cuts_out: Optional[List[Tuple[int, int]]] = None):
    """Smart-Speed silence compressor: shrinks every internal dead pause longer than max_pause_ms
    (after full stops, headings, paragraphs, bullets, colons, commas) down to max_pause_ms
    with a smooth linear crossfade. Optionally appends (orig_sample_idx, dropped_samples) to cuts_out."""
    import numpy as np

    frame_sz = max(1, int(sr * frame_ms / 1000))
    n_frames = pcm.size // frame_sz
    max_sil_frames = max(2, int(round(max_pause_ms / frame_ms)))
    if n_frames <= max_sil_frames + 2:
        return pcm

    frames = pcm[: n_frames * frame_sz].reshape(n_frames, frame_sz)
    # RMS per 10ms frame (vectorized, ~2ms for a 5-second clip)
    rms = np.sqrt(np.mean(frames.astype(np.float32) ** 2, axis=1))
    is_sil = rms < float(threshold)

    keep_segments = []
    i = 0
    changed = False
    half_keep = max_sil_frames // 2
    tail_keep = max_sil_frames - half_keep
    fade_len = min(frame_sz, int(sr * 0.008))  # 8ms click-free crossfade

    while i < n_frames:
        if not is_sil[i]:
            j = i
            while j < n_frames and not is_sil[j]:
                j += 1
            keep_segments.append(frames[i:j].reshape(-1))
            i = j
        else:
            j = i
            while j < n_frames and is_sil[j]:
                j += 1
            run = j - i
            if run > max_sil_frames:
                changed = True
                if cuts_out is not None:
                    cuts_out.append(((i + half_keep) * frame_sz, (run - max_sil_frames) * frame_sz))
                left_seg = frames[i : i + half_keep].reshape(-1)
                right_seg = frames[j - tail_keep : j].reshape(-1)
                if fade_len > 0 and left_seg.size >= fade_len and right_seg.size >= fade_len:
                    w_out = np.linspace(1.0, 0.0, fade_len, dtype=np.float32)
                    w_in = 1.0 - w_out
                    mid = np.round(left_seg[-fade_len:].astype(np.float32) * w_out + right_seg[:fade_len].astype(np.float32) * w_in).astype(np.int16)
                    keep_segments.append(left_seg[:-fade_len])
                    keep_segments.append(mid)
                    keep_segments.append(right_seg[fade_len:])
                else:
                    keep_segments.append(left_seg)
                    keep_segments.append(right_seg)
            else:
                keep_segments.append(frames[i:j].reshape(-1))
            i = j

    rem = pcm[n_frames * frame_sz :]
    if rem.size > 0:
        keep_segments.append(rem)
    if not changed:
        return pcm
    return np.concatenate(keep_segments) if keep_segments else pcm


def _trim_mp3_to_wav(mp3_path: str, lead_keep_ms: int = 12, trail_keep_ms: int = 40, max_internal_pause_ms: int = 120, threshold: int = 120) -> Tuple[str, int]:
    """Decode Edge TTS MP3, trim dead leading/trailing silence, and Smart-Speed compress
    every internal pause (full stops, headings, paragraphs, bullets) into a fast-open 24kHz WAV."""
    if not mp3_path or not os.path.exists(mp3_path):
        return mp3_path, 0
    wav_path = mp3_path[:-4] + ".wav" if mp3_path.lower().endswith(".mp3") else (mp3_path + ".wav")
    try:
        import av
        import numpy as np
        import wave

        sr = 24000
        parts = []
        with av.open(mp3_path) as container:
            resampler = av.audio.resampler.AudioResampler(format="s16", layout="mono", rate=sr)
            for frame in container.decode(audio=0):
                for rf in resampler.resample(frame):
                    parts.append(rf.to_ndarray().reshape(-1))
        if not parts:
            return mp3_path, 0
        pcm = np.concatenate(parts).astype(np.int16, copy=False)
        if pcm.size == 0:
            return mp3_path, 0
        # 1. Trim leading/trailing dead encoder silence
        nz = np.where(np.abs(pcm) > threshold)[0]
        if nz.size > 0:
            lead_pad = int(sr * lead_keep_ms / 1000)
            trail_pad = int(sr * trail_keep_ms / 1000)
            s_idx = max(0, int(nz[0]) - lead_pad)
            e_idx = min(int(pcm.size), int(nz[-1]) + 1 + trail_pad)
            if e_idx > s_idx:
                pcm = pcm[s_idx:e_idx]
        # 2. Smart-Speed compress long internal pauses (full stops, bullets, headings, paragraphs)
        pcm = _compress_internal_silence(pcm, sr=sr, max_pause_ms=max_internal_pause_ms, threshold=threshold)
        with wave.open(wav_path, "wb") as wf:
            wf.setnchannels(1)
            wf.setsampwidth(2)
            wf.setframerate(sr)
            wf.writeframes(pcm.tobytes())
        dur_ms = int(round(pcm.size * 1000.0 / sr))
        try:
            os.remove(mp3_path)
        except Exception:
            pass
        return wav_path, dur_ms
    except Exception:
        try:
            if os.path.exists(wav_path):
                os.remove(wav_path)
        except Exception:
            pass
        return mp3_path, 0


class StreamPCMPlayer:
    """Lightweight gapless 24kHz mono int16 PCM ring-buffer player using sounddevice (PortAudio).
    - Zero disk I/O & 0ms gapless handoff between chunks
    - Instant (<1ms) stop/pause/resume without MCI polling lag
    - Cross-platform (Windows, macOS, Linux)"""

    def __init__(self, sample_rate: int = 24000):
        self.sr = sample_rate
        self._lock = threading.Lock()
        self._buf = bytearray()
        self._stream = None
        self._paused = False
        self._available = True
        self._underruns = 0
        self._last_end_t = 0.0

    def _ensure_stream(self) -> bool:
        if not self._available:
            return False
        if self._stream is not None:
            return True
        try:
            import numpy as np
            import sounddevice as sd

            def _cb(outdata, frames, _time_info, _status):
                need = frames * 2  # int16 mono = 2 bytes/sample
                if self._paused:
                    outdata.fill(0)
                    return
                with self._lock:
                    avail = len(self._buf)
                    if avail >= need:
                        chunk = bytes(self._buf[:need])
                        del self._buf[:need]
                        outdata[:] = np.frombuffer(chunk, dtype=np.int16).reshape(-1, 1)
                    elif avail > 0:
                        chunk = bytes(self._buf)
                        self._buf.clear()
                        n_s = len(chunk) // 2
                        outdata[:n_s] = np.frombuffer(chunk[: n_s * 2], dtype=np.int16).reshape(-1, 1)
                        outdata[n_s:].fill(0)
                        self._underruns += 1
                    else:
                        outdata.fill(0)

            self._stream = sd.OutputStream(
                samplerate=self.sr,
                channels=1,
                dtype="int16",
                blocksize=1024,
                callback=_cb,
            )
            self._stream.start()
            return True
        except Exception as exc:
            self._available = False
            _tts_log("pcm_player_unavailable", error=str(exc))
            return False

    def clear(self):
        with self._lock:
            self._buf.clear()

    def play_pcm(self, pcm_bytes: bytes, interrupt_evt: threading.Event, pause_check=None, on_start=None, on_tick=None) -> bool:
        if not pcm_bytes or interrupt_evt.is_set():
            return True
        if not self._ensure_stream():
            return False
        self._paused = False
        dur_ms = int(round((len(pcm_bytes) / 2.0) * 1000.0 / self.sr))
        now = time.monotonic()
        gap_ms = round((now - self._last_end_t) * 1000.0, 1) if self._last_end_t > 0 else 0.0
        with self._lock:
            self._buf.extend(pcm_bytes)
        _tts_log("play_pcm_start", dur_ms=dur_ms, gap_ms=gap_ms, underruns=self._underruns)
        if on_start is not None:
            try:
                on_start(dur_ms)
            except Exception:
                pass
        try:
            while not interrupt_evt.is_set():
                if on_tick is not None:
                    try:
                        on_tick()
                    except Exception:
                        pass
                if pause_check is not None:
                    self._paused = bool(pause_check())
                with self._lock:
                    rem = len(self._buf)
                if rem == 0:
                    break
                time.sleep(0.010)
            if interrupt_evt.is_set():
                self.clear()
        finally:
            self._paused = False
            self._last_end_t = time.monotonic()
        return True

    def close(self):
        self.clear()
        st = self._stream
        self._stream = None
        if st is not None:
            try:
                st.stop()
                st.close()
            except Exception:
                pass


class AudioPlayer:
    """Gapless, interruptible WAV/MP3 player using native WinMM MCI on Windows or CLI players elsewhere."""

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

    def preopen_win(self, audio_path: str) -> Optional[Tuple[str, int]]:
        """Pre-open the next audio file on Windows MCI while the current chunk finishes playing."""
        if not (self.is_win and self.winmm is not None and audio_path and os.path.exists(audio_path)):
            return None
        try:
            if os.path.getsize(audio_path) <= 0:
                return None
        except OSError:
            return None
        self._seq += 1
        alias = f"lxl_tts_{os.getpid()}_{self._seq}"
        mci_path = self._win_mci_path(audio_path)
        mci_type = "waveaudio" if audio_path.lower().endswith(".wav") else "mpegvideo"
        buf = ctypes.create_unicode_buffer(256)
        rc_open = self.winmm.mciSendStringW(
            f'open "{mci_path}" type {mci_type} alias {alias}', buf, 255, 0
        )
        if rc_open != 0:
            return None
        dur_ms = 0
        try:
            self.winmm.mciSendStringW(f"set {alias} time format milliseconds", buf, 255, 0)
            len_buf = ctypes.create_unicode_buffer(64)
            if self.winmm.mciSendStringW(f"status {alias} length", len_buf, 63, 0) == 0:
                dur_ms = max(0, int(float(len_buf.value.strip() or 0)))
        except Exception:
            dur_ms = 0
        return alias, dur_ms

    def close_alias(self, alias: Optional[str]):
        if alias and self.is_win and self.winmm is not None:
            buf = ctypes.create_unicode_buffer(64)
            try:
                self.winmm.mciSendStringW(f"stop {alias}", buf, 63, 0)
                self.winmm.mciSendStringW(f"close {alias}", buf, 63, 0)
            except Exception:
                pass

    def play_mp3(self, mp3_path: str, interrupt_evt: threading.Event, pause_check=None, on_start=None, on_tick=None, preopened: Optional[Tuple[str, int]] = None):
        if interrupt_evt.is_set() or not mp3_path or not os.path.exists(mp3_path):
            if preopened is not None:
                self.close_alias(preopened[0])
            return
        try:
            if os.path.getsize(mp3_path) <= 0:
                raise RuntimeError("Synthesized audio chunk was empty")
        except OSError as exc:
            if preopened is not None:
                self.close_alias(preopened[0])
            raise RuntimeError(f"Audio file inaccessible: {exc}")

        if self.is_win and self.winmm is not None:
            buf = ctypes.create_unicode_buffer(256)
            if preopened is not None and preopened[0]:
                alias, dur_ms = preopened
            else:
                self._seq += 1
                alias = f"lxl_tts_{os.getpid()}_{self._seq}"
                mci_path = self._win_mci_path(mp3_path)
                mci_type = "waveaudio" if mp3_path.lower().endswith(".wav") else "mpegvideo"
                rc_open = self.winmm.mciSendStringW(
                    f'open "{mci_path}" type {mci_type} alias {alias}', buf, 255, 0
                )
                if rc_open != 0:
                    raise RuntimeError(f"Windows audio open failed: {self._mci_error_msg(rc_open)}")
                dur_ms = 0
                try:
                    self.winmm.mciSendStringW(f"set {alias} time format milliseconds", buf, 255, 0)
                    len_buf = ctypes.create_unicode_buffer(64)
                    if self.winmm.mciSendStringW(f"status {alias} length", len_buf, 63, 0) == 0:
                        dur_ms = max(0, int(float(len_buf.value.strip() or 0)))
                except Exception:
                    dur_ms = 0
            try:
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
                    if on_tick is not None:
                        try:
                            on_tick()
                        except Exception:
                            pass
                    st_buf = ctypes.create_unicode_buffer(64)
                    rc_st = self.winmm.mciSendStringW(
                        f"status {alias} mode", st_buf, 63, 0
                    )
                    mode = st_buf.value.strip().lower() if rc_st == 0 else "stopped"
                    if mode == "not ready":
                        if not_ready_since is None:
                            not_ready_since = time.monotonic()
                        if time.monotonic() - not_ready_since < 0.6:
                            time.sleep(0.012)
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
                    time.sleep(0.012)
            finally:
                self.close_alias(alias)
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
        self.pcm_player = StreamPCMPlayer(sample_rate=24000)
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
        self._prefetch_pool = ThreadPoolExecutor(max_workers=1)
        self._tmp_dir = tempfile.mkdtemp(prefix="lxl_eleven_tts_")
        self._play_gen = 0
        self._stream_speaking = False
        self._stream_gen = -1
        # Cross-request lookahead prefetch state for gapless streamed sentences
        self._lookahead_item: Optional[Tuple[dict, Any]] = None
        self._pending_stream_reqs: List[dict] = []
        # Persistent asyncio loop + shared aiohttp TCPConnector (reuses TLS session across calls!)
        self._aio_loop = None
        self._aio_thread: Optional[threading.Thread] = None
        self._aio_connector = None
        # Self-healing voice health cooldown map: voice_name -> retry_after_monotonic
        self._voice_cooldown: dict = {}
        # Lightweight in-RAM LRU PCM cache for short repeated greetings/phrases (<= 24 clips, < 2 MB)
        self._pcm_cache: "OrderedDict[Tuple[str, str, str], bytes]" = OrderedDict()
        self._pcm_cache_max = 24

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

    def _ensure_aio_loop(self):
        """Lazy single persistent asyncio loop + reusable aiohttp.TCPConnector (no per-call loop/TLS churn)."""
        if self._aio_loop is not None and not self._aio_loop.is_closed():
            return self._aio_loop
        import asyncio
        ready = threading.Event()

        def _runner():
            loop = asyncio.new_event_loop()
            asyncio.set_event_loop(loop)
            try:
                import aiohttp
                self._aio_connector = aiohttp.TCPConnector(limit=1, keepalive_timeout=60, ttl_dns_cache=300)
            except Exception:
                self._aio_connector = None
            self._aio_loop = loop
            ready.set()
            try:
                loop.run_forever()
            finally:
                try:
                    pending = asyncio.all_tasks(loop)
                    for t in pending:
                        t.cancel()
                    if pending:
                        loop.run_until_complete(asyncio.gather(*pending, return_exceptions=True))
                except Exception:
                    pass
                try:
                    if self._aio_connector is not None:
                        loop.run_until_complete(self._aio_connector.close())
                except Exception:
                    pass
                loop.close()

        self._aio_thread = threading.Thread(target=_runner, daemon=True)
        self._aio_thread.start()
        if not ready.wait(timeout=3.0) or self._aio_loop is None or self._aio_loop.is_closed():
            raise RuntimeError("Edge TTS asyncio loop failed to start")
        return self._aio_loop

    def _close_aio_loop(self):
        loop = self._aio_loop
        t = getattr(self, "_aio_thread", None)
        self._aio_loop = None
        if loop is not None and not loop.is_closed():
            try:
                loop.call_soon_threadsafe(loop.stop)
            except Exception:
                pass
        if t is not None and t.is_alive():
            try:
                t.join(timeout=2.0)
            except Exception:
                pass

    def _pick_healthy_voices(self, edge_voice: str) -> List[str]:
        """Order same-lane sibling voices so unhealthy/1006 voices cool down automatically for 120s."""
        now = time.monotonic()
        cands = _voice_siblings(edge_voice)
        healthy = [v for v in cands if self._voice_cooldown.get(v, 0.0) <= now]
        cooling = [v for v in cands if self._voice_cooldown.get(v, 0.0) > now]
        return healthy + cooling

    def _decode_mp3_bytes_to_pcm(self, mp3_bytes: bytes, raw_words: Optional[List[Tuple[float, str]]] = None) -> Tuple[Optional[bytes], int, List[list]]:
        """In-RAM MP3 bytes -> Smart-Speed silence-compressed 24kHz mono int16 PCM bytes + trim-compensated word timings."""
        if not mp3_bytes:
            return None, 0, []
        try:
            import av
            import numpy as np
            import io

            sr = 24000
            parts = []
            with av.open(io.BytesIO(mp3_bytes), format="mp3") as container:
                resampler = av.audio.resampler.AudioResampler(format="s16", layout="mono", rate=sr)
                for frame in container.decode(audio=0):
                    for rf in resampler.resample(frame):
                        parts.append(rf.to_ndarray().reshape(-1))
            if not parts:
                return None, 0, []
            pcm = np.concatenate(parts).astype(np.int16, copy=False)
            if pcm.size == 0:
                return None, 0, []
            lead_cut_samples = 0
            nz = np.where(np.abs(pcm) > 120)[0]
            if nz.size > 0:
                s_idx = max(0, int(nz[0]) - int(sr * 12 / 1000))
                e_idx = min(int(pcm.size), int(nz[-1]) + 1 + int(sr * 40 / 1000))
                if e_idx > s_idx:
                    lead_cut_samples = s_idx
                    pcm = pcm[s_idx:e_idx]
            cuts: List[Tuple[int, int]] = []
            pcm = _compress_internal_silence(pcm, sr=sr, max_pause_ms=120, threshold=120, cuts_out=cuts)
            dur_ms = int(round(pcm.size * 1000.0 / sr))
            word_timings: List[list] = []
            if raw_words:
                for orig_ms, wtxt in raw_words:
                    s_pos = (orig_ms * sr / 1000.0) - lead_cut_samples
                    if s_pos < 0:
                        s_pos = 0.0
                    adj_pos = s_pos
                    for c_start, c_drop in cuts:
                        if s_pos >= c_start + c_drop:
                            adj_pos -= c_drop
                        elif s_pos > c_start:
                            adj_pos -= (s_pos - c_start)
                    t_ms = max(0, min(dur_ms, int(round(adj_pos * 1000.0 / sr))))
                    word_timings.append([t_ms, wtxt])
            return pcm.tobytes(), dur_ms, word_timings
        except Exception as exc:
            _tts_log("decode_pcm_err", error=str(exc))
            return None, 0, []

    def _synthesize_edge_pcm(self, text: str, voice_id: str, speed: float = 1.0, cancel_evt: Optional[threading.Event] = None) -> Optional[Tuple[bytes, int, List[list]]]:
        """Synthesize directly to in-RAM Smart-Speed PCM bytes + WordBoundary timings using persistent loop + connector + LRU cache."""
        ev = cancel_evt if cancel_evt is not None else self.interrupt_evt
        if ev.is_set():
            return None
        plain = _prepare_edge_text(text)
        if not plain:
            return None
        edge_voice = _resolve_edge_voice(voice_id)
        rate_str = _edge_rate_str(speed)
        cache_key = (edge_voice, rate_str, plain.lower())
        if len(plain) <= 60:
            with self.lock:
                cached = self._pcm_cache.get(cache_key)
                if cached is not None:
                    self._pcm_cache.move_to_end(cache_key)
                    c_pcm, c_words = cached if isinstance(cached, tuple) else (cached, [])
                    dur_ms = int(round((len(c_pcm) / 2.0) * 1000.0 / 24000))
                    _tts_log("cache_hit", chars=len(plain), dur_ms=dur_ms, voice=edge_voice)
                    return c_pcm, dur_ms, c_words
        try:
            import asyncio
            import edge_tts

            loop = self._ensure_aio_loop()
            voices_to_try = self._pick_healthy_voices(edge_voice)[:2]
            last_exc = None
            for v_idx, v_name in enumerate(voices_to_try):
                for attempt in range(2):
                    if ev.is_set():
                        return None
                    t0 = time.monotonic()
                    ttfb_ms = [None]
                    buf = bytearray()
                    raw_words: List[Tuple[float, str]] = []
                    try:
                        async def _fetch(target_voice=v_name):
                            comm = edge_tts.Communicate(
                                plain,
                                target_voice,
                                rate=rate_str,
                                boundary="WordBoundary",
                                connector=self._aio_connector,
                                connect_timeout=5,
                                receive_timeout=10,
                                max_retries=0,
                            )
                            async for chunk in comm.stream():
                                if ev.is_set():
                                    break
                                ctype = chunk.get("type")
                                if ctype == "audio":
                                    data = chunk.get("data")
                                    if data:
                                        if ttfb_ms[0] is None:
                                            ttfb_ms[0] = round((time.monotonic() - t0) * 1000.0, 1)
                                        buf.extend(data)
                                elif ctype == "WordBoundary":
                                    wt = (chunk.get("text") or "").strip()
                                    if wt:
                                        # edge-tts offset is in 100-nanosecond ticks -> ms
                                        raw_words.append((float(chunk.get("offset") or 0) / 10000.0, wt))

                        fut = asyncio.run_coroutine_threadsafe(_fetch(), loop)
                        try:
                            fut.result(timeout=22.0)
                        except Exception:
                            try:
                                fut.cancel()
                            except Exception:
                                pass
                            raise
                        if ev.is_set():
                            _tts_log("synth_cancel", voice=v_name, elapsed_ms=round((time.monotonic() - t0) * 1000.0, 1))
                            return None
                        if not buf:
                            raise RuntimeError("Edge Neural TTS returned empty audio.")
                        dl_ms = round((time.monotonic() - t0) * 1000.0, 1)
                        pcm_bytes, dur_ms, word_timings = self._decode_mp3_bytes_to_pcm(bytes(buf), raw_words=raw_words)
                        if not pcm_bytes:
                            raise RuntimeError("Failed to decode Edge TTS MP3 bytes.")
                        if ttfb_ms[0] is not None and ttfb_ms[0] > 4000.0:
                            self._voice_cooldown[v_name] = time.monotonic() + 300.0
                        _tts_log("synth_ok", voice=v_name, chars=len(plain), ttfb_ms=ttfb_ms[0], dl_ms=dl_ms, dur_ms=dur_ms, bytes=len(buf), words=len(word_timings))
                        if len(plain) <= 60:
                            with self.lock:
                                self._pcm_cache[cache_key] = (pcm_bytes, word_timings)
                                self._pcm_cache.move_to_end(cache_key)
                                while len(self._pcm_cache) > self._pcm_cache_max:
                                    self._pcm_cache.popitem(last=False)
                        return pcm_bytes, dur_ms, word_timings
                    except Exception as exc:
                        last_exc = exc
                        # Cool down broken/1006/hung voices for 10 min so subsequent chunks stay snappy
                        self._voice_cooldown[v_name] = time.monotonic() + 600.0
                        _tts_log("synth_err", voice=v_name, attempt=attempt, error=f"{type(exc).__name__}: {str(exc)[:140]}")
                        # Never waste another 22s retrying a TimeoutError on the same hung voice
                        if isinstance(exc, TimeoutError) or "Timeout" in type(exc).__name__:
                            break
                        if attempt == 0 and not ev.wait(0.25):
                            continue
                        break
                if v_idx == 0 and len(voices_to_try) > 1 and not ev.is_set():
                    emit("status", state="tts_voice_retry", backend="edge", voice=voices_to_try[1])
            if not ev.is_set():
                emit("error", code="edge_tts", message=f"Edge Neural TTS error: {last_exc}", turn=self._active_turn)
            return None
        except Exception as exc:
            if not ev.is_set():
                _tts_log("synth_fatal", error=str(exc)[:160])
                emit("error", code="edge_tts", message=f"Edge Neural TTS error: {exc}", turn=self._active_turn)
            return None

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
                                connect_timeout=5,
                                receive_timeout=10,
                                max_retries=0,
                            )
                            with open(target_path, "wb") as af:
                                async for chunk in comm.stream():
                                    if ev.is_set():
                                        break
                                    if chunk.get("type") == "audio":
                                        data = chunk.get("data")
                                        if data:
                                            af.write(data)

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
        # Fast in-RAM Edge Neural TTS -> Smart-Speed PCM path (zero temp files, zero MCI lag!)
        if self.pcm_player._available:
            res = self._synthesize_edge_pcm(text, voice_id, speed=speed, cancel_evt=ev)
            if res is not None:
                return ("__PCM__", res[0], res[1], res[2])  # type: ignore[return-value]
            if ev.is_set():
                return None
        # Fallback: file-based MP3 -> WAV path for MCI / CLI players
        mp3_path = self._synthesize_edge_tts(text, voice_id, speed=speed, reason="primary", cancel_evt=ev)
        if not mp3_path or ev.is_set():
            return mp3_path
        trimmed_path, _ = _trim_mp3_to_wav(mp3_path)
        return trimmed_path

    def _clear_lookahead(self):
        with self.lock:
            self._pending_stream_reqs.clear()
            lh = self._lookahead_item
            self._lookahead_item = None
        if lh is not None:
            lh_req, fut = lh
            po = lh_req.pop("_preopened", None)
            if po is not None:
                self.player.close_alias(po[0])
            try:
                if fut.done() and not fut.cancelled():
                    p = fut.result()
                    if isinstance(p, str) and p and os.path.exists(p):
                        os.remove(p)
                else:
                    fut.cancel()
            except Exception:
                pass

    def _collect_coalesced_stream_req(self, base_gen: int, default_voice: str, default_model: str, default_speed: float, default_stability: float, max_chars: int = 340) -> Optional[dict]:
        """Pull queued stream sentences for the same turn and coalesce them into one natural Edge TTS call."""
        while True:
            try:
                item = self.cmd_queue.get_nowait()
            except queue.Empty:
                break
            if item.get("cmd") == "speak" and item.get("kind") == "stream" and item.get("_gen") == base_gen:
                self._pending_stream_reqs.append(item)
            else:
                self.cmd_queue.put(item)
                break
        if not self._pending_stream_reqs:
            return None
        first = self._pending_stream_reqs.pop(0)
        texts = [str(first.get("text") or "")]
        done = bool(first.get("done"))
        voice_id = first.get("voice_id") or default_voice
        model_id = first.get("model_id") or default_model
        speed = first.get("speed") if first.get("speed") is not None else default_speed
        stability = first.get("stability") if first.get("stability") is not None else default_stability
        total_len = len(texts[0])
        while not done and self._pending_stream_reqs:
            nxt = self._pending_stream_reqs[0]
            if (nxt.get("voice_id") or default_voice) != voice_id:
                break
            nt = str(nxt.get("text") or "")
            if nt and (total_len + 1 + len(nt) > max_chars):
                break
            self._pending_stream_reqs.pop(0)
            if nt:
                texts.append(nt)
                total_len += 1 + len(nt)
            if nxt.get("done"):
                done = True
        merged = dict(first)
        merged["text"] = " ".join(t.strip() for t in texts if t and t.strip())
        merged["done"] = done
        merged["voice_id"] = voice_id
        merged["model_id"] = model_id
        merged["speed"] = speed
        merged["stability"] = stability
        return merged

    def enqueue(self, req: dict):
        cmd = req.get("cmd")
        if cmd == "quit":
            self.running = False
            self.interrupt_evt.set()
            self._drain_queue()
            self._clear_lookahead()
            self.cmd_queue.put({"cmd": "quit"})
            return
        if cmd == "stop":
            with self.lock:
                self._play_gen += 1
                pg = self._play_gen
            self._paused = False
            self._stream_speaking = False
            self._stream_gen = -1
            self.interrupt_evt.set()
            self._drain_queue(kinds=None)
            self._clear_lookahead()
            _tts_log("stop_recv", new_gen=pg)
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
                self._stream_speaking = False
                self._stream_gen = -1
                self.interrupt_evt.set()
                self._drain_queue(kinds={"progress", "final", "stream"})
                self._clear_lookahead()
            elif kind == "stream":
                seq = int(req.get("seq") or 0)
                if seq == 0:
                    # Opening sentence of a new streamed turn preempts prior audio
                    with self.lock:
                        self._play_gen += 1
                        self._stream_gen = self._play_gen
                        req["_gen"] = self._play_gen
                    self._paused = False
                    self._stream_speaking = False
                    self.interrupt_evt.set()
                    self._drain_queue(kinds={"progress", "final", "stream"})
                    self._clear_lookahead()
                else:
                    # Follow-up sentences append seamlessly ONLY if a streamed turn is still active;
                    # drop late chunks arriving after stop/final (when _stream_gen == -1).
                    with self.lock:
                        if self._stream_gen < 0:
                            _tts_log("speak_drop_stale_stream", seq=seq, play_gen=self._play_gen, turn=req.get("turn"))
                            return
                        req["_gen"] = self._stream_gen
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

    def _speak_request(self, req: dict, prefetched_fut: Any = None):
        kind = str(req.get("kind") or "final")
        is_stream = (kind == "stream")
        is_stream_done = bool(req.get("done")) if is_stream else True
        is_final_or_end = (kind == "final") or (is_stream and is_stream_done)
        raw_text = req.get("text") or ""
        req_turn = req.get("turn")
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

        _tts_log("speak_recv", kind=kind, chars=len(raw_text), voice=voice_id, turn=req_turn, gen=req.get("_gen"))
        self._active_turn = req_turn
        clean = sanitize_for_speech(raw_text, kind="final" if is_stream else kind)
        if clean and (kind == "final" or is_stream):
            prev_keys = getattr(self, "_last_spoken_keys", None) if kind == "final" else getattr(self, "_stream_seen_keys", set())
            deduped, new_keys = _dedupe_sentences(clean, prev_keys)
            if deduped != clean:
                _tts_log("speak_deduped", before=len(clean), after=len(deduped), turn=req_turn)
            clean = deduped
            if kind == "final" and new_keys:
                self._last_spoken_keys = new_keys
                self._stream_seen_keys = set()
            elif is_stream:
                if int(req.get("seq") or 0) == 0:
                    self._stream_seen_keys = set(new_keys)
                else:
                    self._stream_seen_keys = prev_keys | new_keys
        if not clean:
            _tts_log("speak_empty", kind=kind, raw_len=len(raw_text), turn=req_turn)
            if prefetched_fut is not None:
                try:
                    if prefetched_fut.done() and not prefetched_fut.cancelled():
                        lp = prefetched_fut.result()
                        if isinstance(lp, str) and lp and os.path.exists(lp):
                            os.remove(lp)
                    else:
                        prefetched_fut.cancel()
                except Exception:
                    pass
            if is_final_or_end:
                emit("subtitle_done", turn=req_turn)
                was_sp = self._stream_speaking if is_stream else False
                self._stream_speaking = False
                if was_sp:
                    emit("speaking", speaking=False, kind="final" if is_stream else kind, turn=req_turn)
                else:
                    emit("speaking", speaking=False, kind="final" if is_stream else kind, skipped=True, turn=req_turn)
            return

        with self.lock:
            cur_gen = req.get("_gen")
            if cur_gen != self._play_gen:
                _tts_log("speak_drop_gen", cur_gen=cur_gen, play_gen=self._play_gen, turn=req_turn)
                return
            # Per-utterance cancel event so orphaned prefetch threads never leak into the next turn
            cancel_evt = threading.Event()
            self.interrupt_evt = cancel_evt
            if kind == "final" or (is_stream and int(req.get("seq") or 0) == 0):
                self._paused = False
        # 240-char chunks download fast (~1.5-2.5s instead of 17.8s for 486 chars!) and play
        # strictly serialized (max_workers=1) through the 0ms-gap in-RAM PCM ring buffer.
        if req.get("_presplit_chunks"):
            chunks = req["_presplit_chunks"]
        elif kind == "progress":
            chunks = [clean]
        elif is_stream:
            chunks = split_sentences(clean, max_chunk=240)
        else:
            chunks = split_sentences(clean, max_chunk=240)
        if not chunks:
            if is_final_or_end:
                emit("subtitle_done", turn=req_turn)
                was_sp = self._stream_speaking if is_stream else False
                self._stream_speaking = False
                if was_sp:
                    emit("speaking", speaking=False, kind="final" if is_stream else kind, turn=req_turn)
                else:
                    emit("speaking", speaking=False, kind="final" if is_stream else kind, skipped=True, turn=req_turn)
            return

        # Signal synthesizing first so callers know Edge TTS is busy without
        # falsely marking audio as playing (keeps subtitle safety timeout honest).
        if not (is_stream and self._stream_speaking):
            emit("status", state="synthesizing", kind="final" if is_stream else kind, turn=req_turn)
        speaking_emitted = self._stream_speaking if is_stream else False
        next_fut = prefetched_fut
        next_preopened: Optional[Tuple[str, int]] = req.pop("_preopened", None)
        next_preopened_path: Optional[str] = req.pop("_preopened_path", None)
        # Pre-submit cross-request lookahead IMMEDIATELY at t=0.00s (don't wait until seq=0 finishes downloading!)
        # _prefetch_pool has 2+ workers, so seq=1 downloads IN PARALLEL with seq=0 right from the start!
        def _maybe_start_cross_lookahead(prev_tail_txt: str):
            with self.lock:
                if not (is_stream and not is_stream_done and self._lookahead_item is None):
                    return
                if self._play_gen != cur_gen or cancel_evt.is_set() or not self.running:
                    return
                merged_next = self._collect_coalesced_stream_req(cur_gen, voice_id, model_id, speed, stability, max_chars=340)
            if merged_next is None:
                return
            nxt_clean = sanitize_for_speech(merged_next.get("text") or "", kind="final")
            if nxt_clean:
                nxt_chunks = split_sentences(nxt_clean, max_chunk=340)
                if nxt_chunks:
                    merged_next["_presplit_chunks"] = nxt_chunks
                    with self.lock:
                        if self._play_gen != cur_gen or cancel_evt.is_set() or not self.running:
                            return
                        lfut = self._prefetch_pool.submit(
                            self._synthesize_chunk,
                            nxt_chunks[0],
                            str(merged_next.get("voice_id") or voice_id),
                            str(merged_next.get("model_id") or model_id),
                            float(merged_next.get("speed") or speed),
                            float(merged_next.get("stability") if merged_next.get("stability") is not None else stability),
                            prev_tail_txt,
                            nxt_chunks[1] if len(nxt_chunks) > 1 else None,
                            cancel_evt,
                        )
                        self._lookahead_item = (merged_next, lfut)
            else:
                with self.lock:
                    if self._play_gen == cur_gen and not cancel_evt.is_set() and self.running:
                        self._pending_stream_reqs.insert(0, merged_next)

        # Do NOT download seq+1 in parallel while seq=0 is downloading: Edge TTS aggressively
        # throttles concurrent WebSockets from the same IP (1.68s solo vs 7.7-12.5s concurrent!).
        # Instead, _tick_lookahead starts seq+1 ONLY once seq=0 has finished downloading & is playing.
        try:
            if next_fut is None:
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
                pre_for_cur = next_preopened if (next_preopened_path == cur_path) else None
                next_preopened = None
                next_preopened_path = None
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

                def _tick_lookahead(_cur_i=i):
                    nonlocal next_preopened, next_preopened_path
                    # 1. Pre-open next intra-request chunk's WAV alias while current chunk plays (<2ms handoff!)
                    if next_fut is not None and next_preopened is None and next_fut.done() and not next_fut.cancelled():
                        try:
                            np_path = next_fut.result()
                            if isinstance(np_path, str) and np_path and os.path.exists(np_path):
                                po = self.player.preopen_win(np_path)
                                if po is not None:
                                    next_preopened = po
                                    next_preopened_path = np_path
                        except Exception:
                            pass
                    # 2. Cross-request lookahead: start synthesizing seq+1..N AND pre-open its WAV alias
                    # right while seq=0 is still playing!
                    if is_stream and not is_stream_done and _cur_i == len(chunks) - 1:
                        _maybe_start_cross_lookahead(chunks[-1])
                        with self.lock:
                            lh = self._lookahead_item
                        if lh is not None:
                            lh_req, lh_fut = lh
                            with self.lock:
                                has_po = bool(lh_req.get("_preopened"))
                            if not has_po and lh_fut.done() and not lh_fut.cancelled():
                                try:
                                    lh_path = lh_fut.result()
                                    if isinstance(lh_path, str) and lh_path and os.path.exists(lh_path):
                                        po = self.player.preopen_win(lh_path)
                                        if po is not None:
                                            with self.lock:
                                                lh_req["_preopened"] = po
                                                lh_req["_preopened_path"] = lh_path
                                except Exception:
                                    pass

                try:
                    sub_txt = _prepare_edge_text(chunks[i])
                    idx_snap = i
                    total_snap = len(chunks)
                    emit_kind = "final" if is_stream else kind

                    sub_words = cur_path[3] if (isinstance(cur_path, tuple) and len(cur_path) >= 4) else None

                    def _emit_sub(dur_ms, _t=sub_txt, _i=idx_snap, _n=total_snap, _k=emit_kind, _w=sub_words):
                        nonlocal speaking_emitted
                        if not speaking_emitted:
                            speaking_emitted = True
                            if is_stream:
                                self._stream_speaking = True
                            emit("speaking", speaking=True, kind=_k, turn=req_turn)
                        if _k == "final" and _t:
                            kw = {"text": _t, "idx": _i, "total": _n, "dur_ms": int(dur_ms or 0), "turn": req_turn}
                            if _w:
                                kw["words"] = _w
                            emit("subtitle", **kw)

                    if self._play_gen != cur_gen or cancel_evt.is_set() or not self.running:
                        break
                    if isinstance(cur_path, tuple) and len(cur_path) >= 3 and cur_path[0] == "__PCM__":
                        ok_pcm = self.pcm_player.play_pcm(
                            cur_path[1],
                            cancel_evt,
                            pause_check=lambda: self._paused,
                            on_start=_emit_sub,
                            on_tick=_tick_lookahead,
                        )
                        if not ok_pcm:
                            emit("error", code="audio", message="PCM audio output unavailable", turn=req_turn)
                    else:
                        self.player.play_mp3(
                            cur_path,
                            cancel_evt,
                            pause_check=lambda: self._paused,
                            on_start=_emit_sub,
                            on_tick=_tick_lookahead,
                            preopened=pre_for_cur,
                        )
                finally:
                    if isinstance(cur_path, str):
                        try:
                            os.remove(cur_path)
                        except Exception:
                            pass
        except Exception as exc:
            emit("error", code="audio", message=f"TTS playback error: {exc}", turn=req_turn)
        finally:
            if next_preopened is not None:
                self.player.close_alias(next_preopened[0])
            if next_fut is not None:
                try:
                    if next_fut.done() and not next_fut.cancelled():
                        leftover = next_fut.result()
                        if isinstance(leftover, str) and leftover and os.path.exists(leftover):
                            os.remove(leftover)
                    else:
                        next_fut.cancel()
                except Exception:
                    pass
            emit_kind = "final" if is_stream else kind
            if is_final_or_end:
                emit("subtitle_done", turn=req_turn)
                self._stream_speaking = False
                if speaking_emitted:
                    emit("speaking", speaking=False, kind=emit_kind, turn=req_turn)
                else:
                    emit("speaking", speaking=False, kind=emit_kind, skipped=True, turn=req_turn)
            elif cancel_evt.is_set() and not self.running:
                self._stream_speaking = False
                if speaking_emitted:
                    emit("speaking", speaking=False, kind=emit_kind, turn=req_turn)

    def _prewarm_edge(self):
        try:
            import asyncio  # noqa: F401
            import edge_tts  # noqa: F401
            import aiohttp  # noqa: F401
            import av  # noqa: F401
            import numpy  # noqa: F401
            import wave  # noqa: F401
            import sounddevice  # noqa: F401
        except Exception:
            pass
        self._ensure_aio_loop()

    def run(self):
        # Pre-warm C extensions synchronously on main thread BEFORE emitting ready / starting
        # worker threads (avoids Windows DLL loader deadlock between av/numpy and edge_tts!).
        self._prewarm_edge()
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
                # Drain any prefetched cross-request streamed turn safely under lock (0ms wait!)
                lh = None
                nxt = None
                with self.lock:
                    if self._lookahead_item is not None:
                        lh = self._lookahead_item
                        self._lookahead_item = None
                    elif self._pending_stream_reqs:
                        nxt = self._pending_stream_reqs.pop(0)
                    cur_play_gen = self._play_gen
                if lh is not None:
                    lh_req, lh_fut = lh
                    if lh_req.get("_gen") == cur_play_gen:
                        self._speak_request(lh_req, prefetched_fut=lh_fut)
                        continue
                    try:
                        if lh_fut.done() and not lh_fut.cancelled():
                            lp = lh_fut.result()
                            if isinstance(lp, str) and lp and os.path.exists(lp):
                                os.remove(lp)
                        else:
                            lh_fut.cancel()
                    except Exception:
                        pass
                    continue
                if nxt is not None:
                    if nxt.get("_gen") == cur_play_gen:
                        self._speak_request(nxt)
                    continue
                try:
                    req = self.cmd_queue.get(timeout=0.1)
                except queue.Empty:
                    continue
                if req.get("cmd") == "quit":
                    break
                if req.get("cmd") == "speak":
                    self._speak_request(req)
        finally:
            self.running = False
            self.interrupt_evt.set()
            self._clear_lookahead()
            try:
                self._prefetch_pool.shutdown(wait=False, cancel_futures=True)
            except Exception:
                pass
            try:
                self.pcm_player.close()
            except Exception:
                pass
            self._close_aio_loop()
            try:
                if self._client:
                    self._client.close()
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
