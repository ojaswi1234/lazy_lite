#!/usr/bin/env python3
"""
scripts/ghost_text_groq.py
Ultra-lightweight pure-stdlib Fill-in-the-Middle (FIM) code completion helper
for Lite-XL ghost_text.lua using the user's existing Groq Cloud API key.

Reads key from <LITE_USERDIR>/scripts/ai_api_keys.json ("groq") or GROQ_API_KEY.
Never prints or logs API keys.
"""

import json
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

GROQ_URL = "https://api.groq.com/openai/v1/chat/completions"
DEFAULT_MODEL = "qwen/qwen3.8-27b"
MAX_OUTPUT_LINES = 8


def load_groq_key() -> str:
    env_key = os.environ.get("GROQ_API_KEY", "").strip()
    if env_key:
        return env_key
    userdir = Path(os.environ.get("LITE_USERDIR") or (Path.home() / ".config" / "lite-xl"))
    candidates = [
        Path(__file__).resolve().parent / "ai_api_keys.json",
        userdir / "scripts" / "ai_api_keys.json",
    ]
    for p in candidates:
        if p.is_file():
            try:
                data = json.loads(p.read_text(encoding="utf-8"))
                k = str(data.get("groq") or "").strip()
                if k:
                    return k
            except Exception:
                pass
    return ""


def strip_overlap(completion: str, prefix: str, suffix: str) -> str:
    # Remove any accidental duplicate of the tail of prefix
    if prefix:
        tail = prefix[-min(len(prefix), 80):]
        max_k = min(len(tail), len(completion))
        for k in range(max_k, 0, -1):
            if completion.startswith(tail[-k:]):
                # Only strip meaningful overlaps (avoid stripping a single common char unless exact word/line tail)
                if k >= 2 or tail[-1] in (" ", "\t", ".", ":", "(", "<", '"', "'"):
                    completion = completion[k:]
                    break
    # Remove accidental duplicate of the start of suffix
    if suffix:
        head = suffix.lstrip("\r\n")[:60]
        if head:
            max_k = min(len(head), len(completion))
            for k in range(max_k, 0, -1):
                if completion.endswith(head[:k]):
                    if k >= 3:
                        completion = completion[:-k]
                        break
                    if head[:k].strip() in ("}", ")", "]", ";") and (
                        k == len(completion) or completion[-k - 1] in ("\n", "\t")
                    ):
                        completion = completion[:-k]
                        break
    return completion


def clean_completion(raw: str, prefix: str, suffix: str) -> str:
    if not raw:
        return ""
    text = raw
    # Strip <think>...</think> reasoning blocks if present
    text = re.sub(r"<think>.*?</think>", "", text, flags=re.S)
    # Strip markdown code fences if model wrapped output
    if "```" in text:
        m = re.search(r"```[a-zA-Z0-9_+#-]*\r?\n?(.*?)```", text, flags=re.S)
        if m:
            text = m.group(1)
        else:
            text = text.replace("```", "")
    # Remove surrounding single backticks if short inline wrap
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    # Strip leading newline ONLY if prefix already ended with newline
    if prefix.endswith("\n") and text.startswith("\n"):
        text = text.lstrip("\n")
    # Drop trailing blank lines
    text = text.rstrip(" \t\n")
    if not text:
        return ""
    text = strip_overlap(text, prefix, suffix)
    # Limit to MAX_OUTPUT_LINES for readable inline ghost text
    lines = text.split("\n")
    if len(lines) > MAX_OUTPUT_LINES:
        text = "\n".join(lines[:MAX_OUTPUT_LINES])
    return text.rstrip(" \t\n")


def complete_fim(req: dict) -> dict:
    api_key = load_groq_key()
    if not api_key:
        return {"ok": False, "error": "missing_groq_key"}

    prefix = str(req.get("prefix") or "")
    suffix = str(req.get("suffix") or "")
    lang = str(req.get("language") or "code")
    filename = str(req.get("filename") or "")
    model = str(req.get("model") or DEFAULT_MODEL).strip() or DEFAULT_MODEL
    max_tokens = int(req.get("max_tokens") or 96)
    max_tokens = max(16, min(max_tokens, 256))

    sys_msg = (
        "You are a fast IDE inline code completion engine (Fill-in-the-Middle). "
        "Output ONLY the exact code that belongs at <CURSOR> to connect PREFIX and SUFFIX. "
        "Rules: NO explanations, NO markdown code fences, NO repeating PREFIX or SUFFIX, "
        "keep indentation consistent, concise (1 to 6 lines)."
    )
    user_msg = (
        f"Language: {lang}\n"
        f"File: {filename}\n"
        f"<PREFIX>\n{prefix}<CURSOR>\n</PREFIX>\n"
        f"<SUFFIX>\n{suffix}\n</SUFFIX>\n"
        "Insert ONLY the missing code at <CURSOR>:"
    )

    body = {
        "model": model,
        "messages": [
            {"role": "system", "content": sys_msg},
            {"role": "user", "content": user_msg},
        ],
        "temperature": 0.0,
        "max_tokens": max_tokens,
        "stop": ["\n\n\n"],
        "stream": False,
    }
    # For gpt-oss reasoning models, keep reasoning minimal and allow headroom for reasoning tokens.
    # qwen3.8-27b emits clean code directly (0 <think> tokens), so respect the caller's max_tokens cap.
    if "gpt-oss" in model:
        body["reasoning_effort"] = "low"
        body["max_tokens"] = max(max_tokens, 220)

    data = json.dumps(body).encode("utf-8")
    http_req = urllib.request.Request(
        GROQ_URL,
        data=data,
        method="POST",
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": "application/json",
            "User-Agent": "LiteXL-GhostText-FIM/1.0",
        },
    )

    try:
        with urllib.request.urlopen(http_req, timeout=6.0) as resp:
            payload = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        return {
            "ok": False,
            "error": f"http_{e.code}",
            "rate_limited": (e.code == 429),
        }
    except Exception as e:
        return {"ok": False, "error": type(e).__name__}

    choices = payload.get("choices") or []
    if not choices:
        return {"ok": False, "error": "empty_choices"}
    msg = choices[0].get("message") or {}
    raw_content = msg.get("content") or ""
    cleaned = clean_completion(raw_content, prefix, suffix)
    if not cleaned:
        return {"ok": False, "error": "empty_completion"}
    return {"ok": True, "text": cleaned, "model": model}


def main():
    req_path = None
    try:
        if len(sys.argv) >= 2:
            req_path = Path(sys.argv[1])
            raw_in = req_path.read_text(encoding="utf-8")
        else:
            raw_in = sys.stdin.read()
        req = json.loads(raw_in)
        res = complete_fim(req)
    except Exception as e:
        res = {"ok": False, "error": f"bad_request:{type(e).__name__}"}
    finally:
        if req_path and req_path.is_file():
            try:
                req_path.unlink()
            except OSError:
                pass
    sys.stdout.write(json.dumps(res, ensure_ascii=False))
    sys.stdout.flush()


if __name__ == "__main__":
    main()
