"""Lightweight hybrid image embedder for Lite XL AI providers.

Generates a compact multimodal base64 image payload (for Vision models) AND a
lightweight structured semantic + spatial OCR + 64-d visual vector embedding
digest (for text-only models, CLI tools, and cross-turn memory fallback) using
already-installed Pillow, NumPy, OpenCV, and RapidOCR ONNX Runtime.
"""

from __future__ import annotations

import base64
import hashlib
import io
import json
import math
import os
import re
import time
from typing import Any, Dict, List, Optional, Tuple

_OCR_ENGINE = None
_OCR_INIT_FAILED = False

_CACHE_VERSION = 1
_MAX_CACHE_ENTRIES = 50
_CACHE_TTL_SECONDS = 7 * 24 * 3600

IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".bmp", ".gif", ".ico"}


def is_image_path(path: str) -> bool:
    if not path or not isinstance(path, str):
        return False
    return os.path.splitext(path.strip().lower())[1] in IMAGE_EXTS


def _get_cache_file() -> str:
    home = os.path.expanduser("~")
    cache_dir = os.path.join(home, ".config", "lite-xl", "image_cache")
    os.makedirs(cache_dir, exist_ok=True)
    return os.path.join(cache_dir, "embed_cache.json")


def _load_cache() -> Dict[str, Any]:
    path = _get_cache_file()
    if not os.path.exists(path):
        return {}
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def _save_cache(cache: Dict[str, Any]) -> None:
    path = _get_cache_file()
    now = time.time()
    pruned: Dict[str, Any] = {}
    items = []
    for k, v in cache.items():
        if not isinstance(v, dict) or v.get("v") != _CACHE_VERSION:
            continue
        ts = float(v.get("ts") or 0)
        if now - ts <= _CACHE_TTL_SECONDS:
            items.append((ts, k, v))
    items.sort(reverse=True)
    for _, k, v in items[:_MAX_CACHE_ENTRIES]:
        pruned[k] = v
    try:
        with open(path, "w", encoding="utf-8") as f:
            json.dump(pruned, f)
    except Exception:
        pass


def _get_ocr():
    global _OCR_ENGINE, _OCR_INIT_FAILED
    if _OCR_ENGINE is not None:
        return _OCR_ENGINE
    if _OCR_INIT_FAILED:
        return None
    try:
        from rapidocr_onnxruntime import RapidOCR
        _OCR_ENGINE = RapidOCR()
        return _OCR_ENGINE
    except Exception:
        _OCR_INIT_FAILED = True
        return None


def _color_label(r: int, g: int, b: int) -> str:
    mx = max(r, g, b)
    mn = min(r, g, b)
    if mx < 45:
        return "black/dark"
    if mn > 215:
        return "white"
    if mx - mn < 22:
        return "dark-gray" if mx < 110 else ("gray" if mx < 180 else "light-gray")
    if r >= g and r >= b:
        return "orange/yellow" if g > 145 else ("red/crimson" if b < 90 else "magenta/pink")
    if g >= r and g >= b:
        return "teal/cyan" if b > 140 else "green"
    return "purple/indigo" if r > 120 else "blue"


def _compute_vec64_and_dhash(img_rgb) -> Tuple[List[float], str, Dict[str, Any]]:
    import numpy as np

    arr = np.asarray(img_rgb, dtype=np.float32)
    h, w = arr.shape[:2]

    # 1. 4x4 spatial RGB grid (48 dims)
    grid_feats: List[float] = []
    for gy in range(4):
        y0, y1 = int(gy * h / 4), max(int((gy + 1) * h / 4), int(gy * h / 4) + 1)
        for gx in range(4):
            x0, x1 = int(gx * w / 4), max(int((gx + 1) * w / 4), int(gx * w / 4) + 1)
            patch = arr[y0:y1, x0:x1]
            means = patch.mean(axis=(0, 1)) / 255.0
            grid_feats.extend([float(means[0]), float(means[1]), float(means[2])])

    # 2. 4x4 spatial edge energy (16 dims) via luminance gradient
    gray = 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]
    gx_diff = np.abs(np.diff(gray, axis=1, prepend=gray[:, :1]))
    gy_diff = np.abs(np.diff(gray, axis=0, prepend=gray[:1, :]))
    grad = (gx_diff + gy_diff) / 510.0

    edge_feats: List[float] = []
    for gy in range(4):
        y0, y1 = int(gy * h / 4), max(int((gy + 1) * h / 4), int(gy * h / 4) + 1)
        for gx in range(4):
            x0, x1 = int(gx * w / 4), max(int((gx + 1) * w / 4), int(gx * w / 4) + 1)
            edge_feats.append(float(grad[y0:y1, x0:x1].mean()))

    vec = np.array(grid_feats + edge_feats, dtype=np.float32)
    norm = float(np.linalg.norm(vec))
    if norm > 1e-8:
        vec = vec / norm
    vec64 = [round(float(x), 4) for x in vec.tolist()]

    # 3. 64-bit perceptual difference hash (dHash on 9x8 grayscale thumbnail)
    from PIL import Image
    small_gray = img_rgb.convert("L").resize((9, 8), Image.Resampling.BILINEAR)
    sg = np.asarray(small_gray, dtype=np.int16)
    bits = 0
    for row in range(8):
        for col in range(8):
            bits = (bits << 1) | (1 if sg[row, col + 1] > sg[row, col] else 0)
    dhash = f"{bits:016x}"

    # 4. Dominant palette + tone statistics
    mean_lum = float(gray.mean())
    dark_ratio = float((gray < 65).mean())
    light_ratio = float((gray > 200).mean())
    edge_density = float((grad > 0.08).mean())

    # Quantize to 64x64 color buckets for fast top-4 colors
    tiny = img_rgb.resize((64, 64), Image.Resampling.BILINEAR)
    q = (np.asarray(tiny, dtype=np.uint8) // 24) * 24 + 12
    flat = q.reshape(-1, 3)
    colors, counts = np.unique(flat, axis=0, return_counts=True)
    top_idx = np.argsort(-counts)[:4]
    total_px = float(flat.shape[0])
    palette = []
    for idx in top_idx:
        r, g, b = int(colors[idx][0]), int(colors[idx][1]), int(colors[idx][2])
        pct = round(100.0 * float(counts[idx]) / total_px, 1)
        palette.append(f"#{r:02x}{g:02x}{b:02x} ({_color_label(r, g, b)}, {pct}%)")

    stats = {
        "mean_luma": round(mean_lum, 1),
        "dark_ratio": round(dark_ratio, 3),
        "light_ratio": round(light_ratio, 3),
        "edge_density": round(edge_density, 3),
        "palette": palette,
    }
    return vec64, dhash, stats


def _detect_layout_regions(img_rgb) -> List[str]:
    try:
        import cv2
        import numpy as np

        arr = np.asarray(img_rgb, dtype=np.uint8)
        h, w = arr.shape[:2]
        gray = cv2.cvtColor(arr, cv2.COLOR_RGB2GRAY)
        edges = cv2.Canny(gray, 50, 150)
        kernel = cv2.getStructuringElement(cv2.MORPH_RECT, (5, 5))
        closed = cv2.morphologyEx(edges, cv2.MORPH_CLOSE, kernel)
        contours, _ = cv2.findContours(closed, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
        regions: List[Tuple[int, int, int, int, int]] = []
        img_area = float(w * h)
        for cnt in contours:
            x, y, rw, rh = cv2.boundingRect(cnt)
            area = rw * rh
            if area < img_area * 0.015 or area > img_area * 0.92:
                continue
            x_pct = int(round(100.0 * x / w))
            y_pct = int(round(100.0 * y / h))
            w_pct = int(round(100.0 * rw / w))
            h_pct = int(round(100.0 * rh / h))
            regions.append((area, x_pct, y_pct, w_pct, h_pct))
        regions.sort(reverse=True)
        out = []
        for _, xp, yp, wp, hp in regions[:8]:
            pos_v = "top" if yp < 25 else ("bottom" if yp > 65 else "middle")
            pos_h = "left" if xp < 30 else ("right" if xp > 60 else "center")
            out.append(f"{pos_v}-{pos_h} box ({xp}%,{yp}% size {wp}%x{hp}%)")
        return out
    except Exception:
        return []


def _run_layout_ocr(img_rgb) -> Tuple[str, int, float]:
    ocr = _get_ocr()
    if ocr is None:
        return "", 0, 0.0
    try:
        import numpy as np

        arr = np.asarray(img_rgb, dtype=np.uint8)
        result, _ = ocr(arr)
        if not result:
            return "", 0, 0.0

        # Each item: [box([[x1,y1],[x2,y2],[x3,y3],[x4,y4]]), text, score]
        blocks = []
        scores = []
        for item in result:
            if not item or len(item) < 3:
                continue
            box, txt, conf = item[0], str(item[1] or "").strip(), float(item[2] or 0.0)
            if not txt:
                continue
            xs = [pt[0] for pt in box]
            ys = [pt[1] for pt in box]
            cy = sum(ys) / len(ys)
            x0 = min(xs)
            h_box = max(ys) - min(ys)
            blocks.append((cy, x0, h_box, txt))
            scores.append(conf)

        if not blocks:
            return "", 0, 0.0

        blocks.sort(key=lambda b: (b[0], b[1]))
        lines: List[List[Tuple[float, float, str]]] = []
        for cy, x0, hb, txt in blocks:
            tol = max(10.0, hb * 0.6)
            if lines and abs(lines[-1][0][0] - cy) <= tol:
                lines[-1].append((cy, x0, txt))
            else:
                lines.append([(cy, x0, txt)])

        rendered_lines = []
        for ln in lines:
            ln.sort(key=lambda t: t[1])
            rendered_lines.append("  ".join(t[2] for t in ln))

        transcript = "\n".join(rendered_lines)
        if len(transcript) > 3500:
            transcript = transcript[:3500] + "\n... [OCR truncated]"
        avg_conf = round(sum(scores) / len(scores), 3) if scores else 0.0
        return transcript, len(blocks), avg_conf
    except Exception:
        return "", 0, 0.0


def _classify_scene(width: int, height: int, stats: Dict[str, Any], ocr_blocks: int, layout_count: int) -> str:
    dark_r = stats.get("dark_ratio", 0.0)
    light_r = stats.get("light_ratio", 0.0)
    edge_d = stats.get("edge_density", 0.0)
    if dark_r > 0.55 and (ocr_blocks >= 2 or layout_count >= 2):
        return "Dark UI / Editor / Terminal Screenshot"
    if light_r > 0.65 and ocr_blocks >= 6:
        return "Document / Web Page / Light UI"
    if (dark_r > 0.45 or light_r > 0.45) and layout_count >= 2 and ocr_blocks >= 2:
        return "UI Screenshot / Architecture Diagram"
    if ocr_blocks >= 3:
        return "Annotated Graphic / Text Image"
    if edge_d < 0.08:
        return "Minimal Graphic / Icon"
    return "Photo / Complex Visual Scene"


def _encode_compact_data_uri(img_rgb, orig_ext: str) -> str:
    from PIL import Image

    work = img_rgb.copy()
    work.thumbnail((1024, 1024), Image.Resampling.LANCZOS)

    buf_jpg = io.BytesIO()
    work.save(buf_jpg, format="JPEG", quality=82, optimize=True)
    jpg_bytes = buf_jpg.getvalue()

    best_bytes = jpg_bytes
    best_mime = "image/jpeg"

    if orig_ext == ".png" and len(jpg_bytes) > 65000:
        buf_png = io.BytesIO()
        work.save(buf_png, format="PNG", optimize=True)
        png_bytes = buf_png.getvalue()
        if len(png_bytes) < len(jpg_bytes):
            best_bytes = png_bytes
            best_mime = "image/png"

    # Clamp extreme payloads to keep API requests nimble
    if len(best_bytes) > 350000:
        work.thumbnail((768, 768), Image.Resampling.LANCZOS)
        buf2 = io.BytesIO()
        work.save(buf2, format="JPEG", quality=72, optimize=True)
        best_bytes = buf2.getvalue()
        best_mime = "image/jpeg"

    b64 = base64.b64encode(best_bytes).decode("ascii")
    return f"data:{best_mime};base64,{b64}"


def format_embedding_context(meta: Dict[str, Any]) -> str:
    if meta.get("error"):
        return f"[IMAGE EMBEDDING CONTEXT: {meta.get('filename', 'image')} | Error: {meta['error']}]"

    lines = [
        f"[IMAGE EMBEDDING CONTEXT: {meta['filename']}]",
        f"Path: {meta['path']} | Size: {meta['width']}x{meta['height']}px ({meta.get('file_bytes', 0)} bytes)",
        f"Visual Type: {meta['scene_type']}",
        f"Dominant Palette: {', '.join(meta.get('palette') or ['n/a'])}",
        f"Vector Fingerprint: dHash={meta.get('dhash', '')} | vec64_head={meta.get('vec64', [])[:8]} (64-d normalized)",
    ]
    regions = meta.get("layout_regions") or []
    if regions:
        lines.append("Detected Structural Regions: " + "; ".join(regions))
    ocr_text = (meta.get("ocr_text") or "").strip()
    if ocr_text:
        lines.append(
            f"Extracted Visual Text (Spatial OCR, {meta.get('ocr_blocks', 0)} blocks, conf={meta.get('ocr_conf', 0.0)}):\n"
            f"```text\n{ocr_text}\n```"
        )
    else:
        lines.append("Extracted Visual Text (Spatial OCR): [No readable text detected]")
    lines.append("[/IMAGE EMBEDDING CONTEXT]")
    return "\n".join(lines)


def embed_image(image_path: str, include_b64: bool = True) -> Dict[str, Any]:
    abs_path = os.path.abspath(image_path)
    filename = os.path.basename(abs_path)
    if not os.path.isfile(abs_path):
        return {"filename": filename, "path": abs_path, "error": "Image file not found"}

    try:
        with open(abs_path, "rb") as f:
            raw_bytes = f.read()
        sha = hashlib.sha256(raw_bytes).hexdigest()
    except Exception as e:
        return {"filename": filename, "path": abs_path, "error": f"Read error: {e}"}

    cache = _load_cache()
    cached = cache.get(sha)

    from PIL import Image, ImageOps
    try:
        pil_img = Image.open(io.BytesIO(raw_bytes))
        try:
            pil_img = ImageOps.exif_transpose(pil_img)
        except Exception:
            pass
        orig_w, orig_h = pil_img.size
        if pil_img.mode in ("RGBA", "LA", "P"):
            rgba = pil_img.convert("RGBA")
            bg = Image.new("RGB", rgba.size, (24, 24, 28))
            bg.paste(rgba, mask=rgba.split()[-1])
            img_rgb = bg
        else:
            img_rgb = pil_img.convert("RGB")
    except Exception as e:
        return {"filename": filename, "path": abs_path, "error": f"Decode error: {e}"}

    data_uri = _encode_compact_data_uri(img_rgb, os.path.splitext(abs_path)[1].lower()) if include_b64 else None

    if isinstance(cached, dict) and cached.get("v") == _CACHE_VERSION:
        meta = dict(cached)
        meta["filename"] = filename
        meta["path"] = abs_path
        meta["data_uri"] = data_uri
        meta["context_text"] = format_embedding_context(meta)
        return meta

    # Resize large inputs for fast deterministic OCR + vector embedding
    proc_img = img_rgb.copy()
    if max(proc_img.size) > 1600:
        proc_img.thumbnail((1600, 1600), Image.Resampling.LANCZOS)

    vec64, dhash, stats = _compute_vec64_and_dhash(proc_img)
    regions = _detect_layout_regions(proc_img)
    ocr_text, ocr_blocks, ocr_conf = _run_layout_ocr(proc_img)
    scene_type = _classify_scene(orig_w, orig_h, stats, ocr_blocks, len(regions))

    meta = {
        "v": _CACHE_VERSION,
        "ts": time.time(),
        "sha256": sha,
        "filename": filename,
        "path": abs_path,
        "width": orig_w,
        "height": orig_h,
        "file_bytes": len(raw_bytes),
        "scene_type": scene_type,
        "palette": stats["palette"],
        "dhash": dhash,
        "vec64": vec64,
        "layout_regions": regions,
        "ocr_text": ocr_text,
        "ocr_blocks": ocr_blocks,
        "ocr_conf": ocr_conf,
    }
    cache[sha] = dict(meta)
    _save_cache(cache)

    meta["data_uri"] = data_uri
    meta["context_text"] = format_embedding_context(meta)
    return meta


def expand_prompt_images_text_only(prompt_text: str) -> str:
    """Replace [IMAGE_ATTACHMENT: path] markers with semantic embedding text for CLI tools."""
    if not prompt_text or "[IMAGE_ATTACHMENT:" not in prompt_text:
        return prompt_text

    def _repl(match):
        p = match.group(1).strip()
        res = embed_image(p, include_b64=False)
        return res.get("context_text", match.group(0))

    return re.sub(r"\[IMAGE_ATTACHMENT:\s*([^\]]+)\]", _repl, prompt_text)


if __name__ == "__main__":
    import argparse
    import sys

    parser = argparse.ArgumentParser(description="Lightweight Lite XL Image Embedder")
    parser.add_argument("--embed", type=str, help="Path to an image file to embed")
    parser.add_argument("--expand-prompt-file", type=str, help="Expand [IMAGE_ATTACHMENT: ...] markers in file in-place")
    parser.add_argument("--json", action="store_true", help="Output raw JSON metadata")
    parser.add_argument("--no-b64", action="store_true", help="Skip base64 image encoding")
    args = parser.parse_args()

    if args.expand_prompt_file and os.path.exists(args.expand_prompt_file):
        with open(args.expand_prompt_file, "r", encoding="utf-8", errors="replace") as pf:
            txt = pf.read()
        expanded = expand_prompt_images_text_only(txt)
        with open(args.expand_prompt_file, "w", encoding="utf-8") as pf:
            pf.write(expanded)
        sys.exit(0)

    if args.embed:
        res = embed_image(args.embed, include_b64=(not args.no_b64))
        if args.json:
            print(json.dumps(res, indent=2))
        else:
            print(res.get("context_text", ""))
