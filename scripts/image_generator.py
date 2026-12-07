"""Ephemeral AI image generator & pending-approval cache manager for Lite XL.

Generated candidates live strictly inside ~/.config/lite-xl/image_cache/pending/
alongside a compact run-length-encoded Lua rect preview (.lua) and metadata (.json).
Candidates are:
  - Deleted silently on Reject / Decline (or >24h GC)
  - Moved into the workspace folder opened in Lite XL ONLY on explicit Approve
  - Flagged rejected + deleted immediately on Redo, while regenerating a fresh
    candidate using the exact original description (prompt).
"""

from __future__ import annotations

import argparse
import base64
import glob
import io
import json
import os
import re
import shutil
import sys
import time
import uuid
from typing import Any, Dict, Optional, Tuple


_PENDING_TTL_SECONDS = 24 * 3600
_VALID_ASPECTS = {"1:1", "16:9", "9:16", "4:3", "3:4", "3:2", "2:3"}


def get_pending_dir() -> str:
    home = os.path.expanduser("~")
    d = os.path.join(home, ".config", "lite-xl", "image_cache", "pending")
    os.makedirs(d, exist_ok=True)
    return d


def _load_keys() -> Dict[str, str]:
    scripts_dir = os.path.dirname(os.path.abspath(__file__))
    keys_file = os.path.join(scripts_dir, "ai_api_keys.json")
    keys: Dict[str, str] = {}
    if os.path.exists(keys_file):
        try:
            with open(keys_file, "r", encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data, dict):
                keys.update({str(k).lower(): str(v) for k, v in data.items() if v})
        except Exception:
            pass

    for env_path in (
        os.path.join(scripts_dir, ".env"),
        os.path.join(os.path.dirname(scripts_dir), ".env"),
        os.path.join(os.path.expanduser("~"), ".config", "lite-xl", ".env"),
    ):
        if os.path.exists(env_path):
            try:
                with open(env_path, "r", encoding="utf-8") as ef:
                    for line in ef:
                        line = line.strip()
                        if line and not line.startswith("#") and "=" in line:
                            k, v = line.split("=", 1)
                            k = k.strip()
                            v = v.strip().strip('"').strip("'")
                            if k not in os.environ:
                                os.environ[k] = v
            except Exception:
                pass

    env_map = {
        "gemini": ("GEMINI_API_KEY", "GOOGLE_API_KEY"),
        "openai": ("OPENAI_API_KEY",),
    }
    for prov, evs in env_map.items():
        if not keys.get(prov):
            for ev in evs:
                val = os.environ.get(ev)
                if val:
                    keys[prov] = val
                    break
    return keys


def _safe_id(gen_id: str) -> str:
    cleaned = re.sub(r"[^a-zA-Z0-9_-]", "", str(gen_id or ""))
    if not cleaned:
        raise ValueError("Invalid image id")
    return cleaned


def delete_pending_cache(gen_id: str) -> bool:
    """Silently delete every cached artifact (.png/.jpg/.lua/.json) for gen_id."""
    try:
        sid = _safe_id(gen_id)
    except ValueError:
        return False
    pdir = get_pending_dir()
    removed_any = False
    for path in glob.glob(os.path.join(pdir, f"{sid}.*")):
        try:
            if os.path.isfile(path):
                os.remove(path)
                removed_any = True
        except Exception:
            pass
    return removed_any


def gc_pending_cache(max_age_seconds: int = _PENDING_TTL_SECONDS) -> int:
    """Silently purge orphaned pending cache files older than max_age_seconds."""
    pdir = get_pending_dir()
    now = time.time()
    purged = 0
    for path in glob.glob(os.path.join(pdir, "*")):
        try:
            if os.path.isfile(path) and (now - os.path.getmtime(path)) > max_age_seconds:
                os.remove(path)
                purged += 1
        except Exception:
            pass
    return purged


def render_lua_preview(image_path: str, out_lua_path: str, max_w: int = 240, max_h: int = 200) -> Tuple[int, int]:
    """Bake fast RLE RGB rects Lua table for native rendering inside the AI Sidebar."""
    from PIL import Image

    img = Image.open(image_path).convert("RGB")
    img.thumbnail((max_w, max_h), Image.Resampling.LANCZOS)
    width, height = img.size
    pixels = img.load()
    img.close()

    rects = []
    for y in range(height):
        x = 0
        while x < width:
            r, g, b = pixels[x, y]
            run = 1
            while x + run < width:
                nr, ng, nb = pixels[x + run, y]
                if abs(r - nr) + abs(g - ng) + abs(b - nb) < 15:
                    run += 1
                else:
                    break
            rects.append(f"{{{x},{y},{run},{r},{g},{b}}}")
            x += run

    with open(out_lua_path, "w", encoding="utf-8") as f:
        f.write("return {\n")
        f.write(f"  w={width}, h={height},\n")
        f.write("  rects={\n")
        f.write(",\n".join(rects))
        f.write("\n  }\n}\n")
    return width, height


def _generate_with_gemini(prompt: str, api_key: str, aspect_ratio: str) -> Tuple[bytes, str, str]:
    from google import genai
    from google.genai import types

    client = genai.Client(api_key=api_key)
    candidates = [
        "gemini-3.1-flash-lite-image",
        "gemini-2.5-flash-image",
        "gemini-3.1-flash-image-preview",
        "gemini-3-pro-image",
    ]
    ar = aspect_ratio if aspect_ratio in _VALID_ASPECTS else "1:1"
    last_err = None
    for model_id in candidates:
        try:
            resp = client.models.generate_content(
                model=model_id,
                contents=prompt,
                config=types.GenerateContentConfig(
                    response_modalities=["IMAGE"],
                    image_config=types.ImageConfig(aspect_ratio=ar),
                ),
            )
            parts = getattr(resp, "parts", None) or []
            if not parts and getattr(resp, "candidates", None):
                parts = resp.candidates[0].content.parts or []
            for part in parts:
                inline = getattr(part, "inline_data", None)
                if inline and getattr(inline, "data", None):
                    raw = inline.data
                    if isinstance(raw, str):
                        raw = base64.b64decode(raw)
                    return raw, "gemini", model_id
        except Exception as e:
            last_err = e
            continue
    raise RuntimeError(f"Gemini image generation failed: {last_err or 'No image returned'}")


def _generate_with_openai(prompt: str, api_key: str, aspect_ratio: str) -> Tuple[bytes, str, str]:
    from openai import OpenAI

    client = OpenAI(api_key=api_key, timeout=60.0)
    size_map = {
        "16:9": "1536x1024",
        "3:2": "1536x1024",
        "9:16": "1024x1536",
        "2:3": "1024x1536",
    }
    size = size_map.get(aspect_ratio, "1024x1024")
    last_err = None
    for model_id in ("gpt-image-1", "dall-e-3"):
        try:
            kwargs: Dict[str, Any] = {"model": model_id, "prompt": prompt, "size": size}
            if model_id == "dall-e-3":
                kwargs["response_format"] = "b64_json"
            resp = client.images.generate(**kwargs)
            if resp and getattr(resp, "data", None):
                b64 = getattr(resp.data[0], "b64_json", None)
                if b64:
                    return base64.b64decode(b64), "openai", model_id
        except Exception as e:
            last_err = e
            continue
    raise RuntimeError(f"OpenAI image generation failed: {last_err or 'No image returned'}")


def _slugify_filename(prompt: str) -> str:
    words = re.findall(r"[a-zA-Z0-9]+", (prompt or "").lower())
    slug = "_".join(words[:5]).strip("_")
    return slug or "generated_image"


def save_image_to_pending(raw_bytes: bytes, prompt: str, provider: str, model: str, aspect_ratio: str = "1:1", max_w: int = 240, max_h: int = 200) -> Dict[str, Any]:
    """Store generated PNG + preview Lua rects + metadata ONLY inside pending cache."""
    from PIL import Image

    pdir = get_pending_dir()
    gen_id = f"img_{int(time.time())}_{uuid.uuid4().hex[:8]}"
    png_path = os.path.join(pdir, f"{gen_id}.png")
    lua_path = os.path.join(pdir, f"{gen_id}.lua")
    meta_path = os.path.join(pdir, f"{gen_id}.json")

    pil_img = Image.open(io.BytesIO(raw_bytes))
    orig_w, orig_h = pil_img.size
    pil_img.save(png_path, format="PNG")
    pil_img.close()

    pw, ph = render_lua_preview(png_path, lua_path, max_w=max_w, max_h=max_h)

    meta = {
        "id": gen_id,
        "prompt": prompt,
        "provider": provider,
        "model": model,
        "aspect_ratio": aspect_ratio,
        "width": orig_w,
        "height": orig_h,
        "preview_w": pw,
        "preview_h": ph,
        "cache_path": png_path.replace("\\", "/"),
        "rects_path": lua_path.replace("\\", "/"),
        "created_at": time.time(),
        "status": "pending",
    }
    with open(meta_path, "w", encoding="utf-8") as mf:
        json.dump(meta, mf)
    return meta


def generate_pending_image(prompt: str, aspect_ratio: str = "1:1", provider: str = "auto", max_w: int = 240, max_h: int = 200) -> Dict[str, Any]:
    if not prompt or not prompt.strip():
        return {"ok": False, "error": "Image description/prompt is required."}

    gc_pending_cache()
    keys = _load_keys()
    pref = (provider or "auto").strip().lower()

    order = []
    if pref in ("gemini", "openai") and keys.get(pref):
        order = [pref]
    else:
        for cand in ("gemini", "openai"):
            if keys.get(cand):
                order.append(cand)

    if not order:
        return {
            "ok": False,
            "error": "No image-generation API key configured (Gemini or OpenAI required in AI Settings /ai_api_keys.json).",
        }

    errors = []
    for prov in order:
        try:
            if prov == "gemini":
                raw, p_used, m_used = _generate_with_gemini(prompt.strip(), keys[prov], aspect_ratio)
            else:
                raw, p_used, m_used = _generate_with_openai(prompt.strip(), keys[prov], aspect_ratio)
            meta = save_image_to_pending(raw, prompt.strip(), p_used, m_used, aspect_ratio=aspect_ratio, max_w=max_w, max_h=max_h)
            meta["ok"] = True
            return meta
        except Exception as e:
            errors.append(f"{prov}: {e}")

    return {"ok": False, "error": " | ".join(errors)}


def accept_pending_image(gen_id: str, dest_dir: Optional[str] = None) -> Dict[str, Any]:
    """Approve pending image: save into opened Lite XL folder and purge pending cache."""
    sid = _safe_id(gen_id)
    pdir = get_pending_dir()
    png_path = os.path.join(pdir, f"{sid}.png")
    meta_path = os.path.join(pdir, f"{sid}.json")

    if not os.path.isfile(png_path):
        delete_pending_cache(sid)
        return {"ok": False, "error": "Pending cached image no longer exists."}

    prompt_txt = ""
    if os.path.isfile(meta_path):
        try:
            with open(meta_path, "r", encoding="utf-8") as mf:
                prompt_txt = str(json.load(mf).get("prompt") or "")
        except Exception:
            pass

    target_dir = (dest_dir or "").strip()
    if not target_dir or not os.path.isdir(target_dir):
        target_dir = os.path.join(os.path.expanduser("~"), ".config", "lite-xl", "generated_images")
    os.makedirs(target_dir, exist_ok=True)

    base_slug = _slugify_filename(prompt_txt)
    dest_path = os.path.join(target_dir, f"{base_slug}.png")
    idx = 1
    while os.path.exists(dest_path):
        dest_path = os.path.join(target_dir, f"{base_slug}_{idx}.png")
        idx += 1

    shutil.copy2(png_path, dest_path)
    delete_pending_cache(sid)
    return {
        "ok": True,
        "id": sid,
        "saved_path": dest_path.replace("\\", "/"),
        "filename": os.path.basename(dest_path),
    }


def reject_pending_image(gen_id: str) -> Dict[str, Any]:
    """Decline pending image and silently clear all cache files from disk."""
    deleted = delete_pending_cache(gen_id)
    return {"ok": True, "id": gen_id, "deleted": deleted, "status": "rejected"}


def redo_pending_image(gen_id: str, fallback_prompt: Optional[str] = None, aspect_ratio: Optional[str] = None, provider: Optional[str] = None, max_w: int = 240, max_h: int = 200) -> Dict[str, Any]:
    """Flag old image rejected, delete its cache silently, and regenerate from original prompt."""
    sid = _safe_id(gen_id)
    pdir = get_pending_dir()
    meta_path = os.path.join(pdir, f"{sid}.json")

    orig_prompt = (fallback_prompt or "").strip()
    orig_aspect = aspect_ratio or "1:1"
    orig_prov = provider or "auto"

    if os.path.isfile(meta_path):
        try:
            with open(meta_path, "r", encoding="utf-8") as mf:
                old_meta = json.load(mf)
            orig_prompt = str(old_meta.get("prompt") or orig_prompt).strip()
            orig_aspect = str(aspect_ratio or old_meta.get("aspect_ratio") or "1:1")
            orig_prov = str(provider or old_meta.get("provider") or "auto")
        except Exception:
            pass

    # Strictly flag rejected & remove previous image cache BEFORE starting regeneration
    delete_pending_cache(sid)

    if not orig_prompt:
        return {"ok": False, "rejected_id": sid, "error": "Original description missing for regeneration."}

    res = generate_pending_image(orig_prompt, aspect_ratio=orig_aspect, provider=orig_prov, max_w=max_w, max_h=max_h)
    res["rejected_id"] = sid
    return res


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Ephemeral AI Image Generator & Cache Manager")
    parser.add_argument("--prompt", type=str, help="Prompt to generate image")
    parser.add_argument("--aspect", type=str, default="1:1")
    parser.add_argument("--provider", type=str, default="auto")
    parser.add_argument("--accept", type=str, help="Approve pending image id and save to --dest-dir")
    parser.add_argument("--dest-dir", type=str, help="Workspace folder opened in Lite XL")
    parser.add_argument("--reject", type=str, help="Reject pending image id and delete cache")
    parser.add_argument("--redo", type=str, help="Reject + delete pending image id and regenerate from original prompt")
    parser.add_argument("--gc", action="store_true", help="Purge stale pending cache files")
    parser.add_argument("--card-tag", action="store_true", help="Emit [GENERATED_IMAGE_CARD:...] marker")
    parser.add_argument("--max-w", type=int, default=240)
    parser.add_argument("--max-h", type=int, default=200)
    args = parser.parse_args()

    if args.gc:
        purged = gc_pending_cache()
        print(json.dumps({"ok": True, "purged": purged}))
        sys.exit(0)

    if args.reject:
        print(json.dumps(reject_pending_image(args.reject)))
        sys.exit(0)

    if args.accept:
        res = accept_pending_image(args.accept, dest_dir=args.dest_dir)
        print(json.dumps(res))
        sys.exit(0 if res.get("ok") else 1)

    if args.redo:
        res = redo_pending_image(args.redo, fallback_prompt=args.prompt, aspect_ratio=args.aspect, provider=args.provider, max_w=args.max_w, max_h=args.max_h)
        if args.card_tag and res.get("ok"):
            print(f"[GENERATED_IMAGE_CARD:{json.dumps(res)}]")
        else:
            print(json.dumps(res))
        sys.exit(0 if res.get("ok") else 1)

    if args.prompt:
        res = generate_pending_image(args.prompt, aspect_ratio=args.aspect, provider=args.provider, max_w=args.max_w, max_h=args.max_h)
        if args.card_tag and res.get("ok"):
            print(f"[GENERATED_IMAGE_CARD:{json.dumps(res)}]")
        else:
            print(json.dumps(res))
        sys.exit(0 if res.get("ok") else 1)

    parser.print_help()
