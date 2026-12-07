#!/usr/bin/env python3
"""
Fetches crisp pixel-art Pokemon sprites from PokeAPI / PokeAPI-sprites
(Gen 5 animated transparent GIFs with static Gen 1-9 PNG fallback)
and compiles them into zero-allocation Lua RLE rect frames for Lite XL.

Usage:
    python pokemon_fetcher.py <name_or_id> <out_lua_path> [--shiny] [--max-size 32] [--max-frames 6]
"""

import argparse
import io
import json
import os
import sys
import urllib.error
import urllib.request

from PIL import Image, ImageSequence

RAW_CDNS = [
    "https://cdn.jsdelivr.net/gh/PokeAPI/sprites@master/sprites/pokemon",
    "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon",
]
POKEAPI_BASE = "https://pokeapi.co/api/v2/pokemon"

# Fast offline slug->Dex ID table for iconic favourites across Gen 1-9
POPULAR_IDS = {
    "bulbasaur": 1, "ivysaur": 2, "venusaur": 3,
    "charmander": 4, "charmeleon": 5, "charizard": 6,
    "squirtle": 7, "wartortle": 8, "blastoise": 9,
    "caterpie": 10, "butterfree": 12, "pikachu": 25, "raichu": 26,
    "vulpix": 37, "ninetales": 38, "jigglypuff": 39,
    "meowth": 52, "psyduck": 54, "growlithe": 58, "arcanine": 59,
    "abra": 63, "alakazam": 65, "machamp": 68,
    "gastly": 92, "haunter": 93, "gengar": 94,
    "cubone": 104, "scyther": 123, "magikarp": 129, "gyarados": 130,
    "lapras": 131, "ditto": 132, "eevee": 133, "vaporeon": 134,
    "jolteon": 135, "flareon": 136, "snorlax": 143,
    "articuno": 144, "zapdos": 145, "moltres": 146,
    "dratini": 147, "dragonite": 149, "mewtwo": 150, "mew": 151,
    "chikorita": 152, "cyndaquil": 155, "totodile": 158,
    "togepi": 175, "espeon": 196, "umbreon": 197,
    "scizor": 212, "heracross": 214, "tyranitar": 248, "lugia": 249, "ho-oh": 250,
    "treecko": 252, "torchic": 255, "mudkip": 258,
    "gardevoir": 282, "sableye": 302, "absol": 359,
    "metagross": 376, "latias": 380, "latios": 381, "rayquaza": 384,
    "turtwig": 387, "chimchar": 390, "piplup": 393,
    "shinx": 403, "riolu": 447, "lucario": 448, "garchomp": 445,
    "darkrai": 491, "snivy": 495, "tepig": 498, "oshawott": 501,
    "zorua": 570, "zoroark": 571, "chandelure": 609, "hydreigon": 635,
    "froakie": 656, "greninja": 658, "sylveon": 700,
    "rowlet": 722, "mimikyu": 778, "scorbunny": 813, "dragapult": 887,
    "sprigatito": 906, "fuecoco": 909, "quaxly": 912, "tinkaton": 959,
}


def fetch_bytes(url: str, timeout: float = 8.0) -> bytes:
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": "LiteXL-Pokemon-Pets/1.0 (+https://pokeapi.co)",
            "Accept": "*/*",
        },
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def mirror_url(u: str):
    out = []
    if u.startswith("https://raw.githubusercontent.com/PokeAPI/sprites/master/"):
        tail = u[len("https://raw.githubusercontent.com/PokeAPI/sprites/master/"):]
        out.append("https://cdn.jsdelivr.net/gh/PokeAPI/sprites@master/" + tail)
    out.append(u)
    return out


def resolve_pokemon(query: str, shiny: bool):
    slug = query.strip().lower().replace(" ", "-")
    dex_id = int(slug) if slug.isdigit() else POPULAR_IDS.get(slug)
    display_name = slug.capitalize()
    types = []

    urls = []
    if dex_id is not None:
        for base in RAW_CDNS:
            if shiny:
                urls.append(f"{base}/versions/generation-v/black-white/animated/shiny/{dex_id}.gif")
                urls.append(f"{base}/shiny/{dex_id}.png")
            urls.append(f"{base}/versions/generation-v/black-white/animated/{dex_id}.gif")
            urls.append(f"{base}/{dex_id}.png")
        for k, v in POPULAR_IDS.items():
            if v == dex_id:
                display_name = k.capitalize()
                break
        return dex_id, display_name, urls, types

    # Fallback: query PokéAPI REST v2 for any Pokemon name across Gen 1-9
    api_raw = fetch_bytes(f"{POKEAPI_BASE}/{slug}", timeout=8.0)
    data = json.loads(api_raw.decode("utf-8"))
    dex_id = int(data["id"])
    display_name = str(data.get("name", slug)).replace("-", " ").title()
    types = [t["type"]["name"] for t in (data.get("types") or []) if t.get("type", {}).get("name")]
    sprites = data.get("sprites", {}) or {}
    anim = (
        sprites.get("versions", {})
        .get("generation-v", {})
        .get("black-white", {})
        .get("animated", {})
    )
    key = "front_shiny" if shiny else "front_default"
    for candidate in (anim.get(key), anim.get("front_default"), sprites.get(key), sprites.get("front_default")):
        if candidate:
            urls.extend(mirror_url(candidate))
    return dex_id, display_name, urls, types


def _maximal_rects_2d(grid, w: int, h: int):
    rects = []
    for y in range(h):
        row_y = grid[y]
        for x in range(w):
            col = row_y[x]
            if col is None:
                continue
            rw = 1
            while x + rw < w and row_y[x + rw] == col:
                rw += 1
            rh = 1
            while y + rh < h:
                row_chk = grid[y + rh]
                ok = True
                for xx in range(x, x + rw):
                    if row_chk[xx] != col:
                        ok = False
                        break
                if not ok:
                    break
                rh += 1
            for yy in range(y, y + rh):
                row_clr = grid[yy]
                for xx in range(x, x + rw):
                    row_clr[xx] = None
            rects.append((x, y, rw, rh, col[0], col[1], col[2]))
    return rects


def _quantize_opaque(cropped: Image.Image, n_colors: int):
    w, h = cropped.size
    px = cropped.load()
    opaque = [px[x, y][:3] for y in range(h) for x in range(w) if px[x, y][3] >= 128]
    if not opaque:
        return [[None] * w for _ in range(h)]
    if len(set(opaque)) > n_colors:
        strip = Image.new("RGB", (len(opaque), 1))
        strip.putdata(opaque)
        qstrip = strip.quantize(colors=n_colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert("RGB")
        qp = list(qstrip.get_flattened_data() if hasattr(qstrip, "get_flattened_data") else qstrip.getdata())
    else:
        qp = opaque
    grid = [[None] * w for _ in range(h)]
    qi = 0
    for y in range(h):
        row = grid[y]
        for x in range(w):
            if px[x, y][3] >= 128:
                row[x] = qp[qi]
                qi += 1
    return grid


def extract_frames(img_bytes: bytes, max_size: int, max_frames: int, max_colors: int = 12):
    im = Image.open(io.BytesIO(img_bytes))
    raw_frames = []
    for frame in ImageSequence.Iterator(im):
        rgba = frame.convert("RGBA")
        raw_frames.append(rgba)
        if len(raw_frames) >= max_frames * 2:
            break

    if not raw_frames:
        raise ValueError("No frames decoded from sprite")

    if len(raw_frames) > max_frames:
        step = len(raw_frames) / max_frames
        raw_frames = [raw_frames[int(i * step)] for i in range(max_frames)]

    min_x, min_y = raw_frames[0].size[0], raw_frames[0].size[1]
    max_x, max_y = 0, 0
    for fr in raw_frames:
        bbox = fr.getbbox()
        if bbox:
            min_x = min(min_x, bbox[0])
            min_y = min(min_y, bbox[1])
            max_x = max(max_x, bbox[2])
            max_y = max(max_y, bbox[3])
    if max_x <= min_x or max_y <= min_y:
        raise ValueError("Sprite frames are completely transparent")

    cw, ch = max_x - min_x, max_y - min_y
    scale = min(1.0, float(max_size) / max(cw, ch))
    out_w = max(1, int(round(cw * scale)))
    out_h = max(1, int(round(ch * scale)))

    rle_frames = []
    for fr in raw_frames:
        cropped = fr.crop((min_x, min_y, max_x, max_y))
        if out_w != cw or out_h != ch:
            cropped = cropped.resize((out_w, out_h), Image.Resampling.NEAREST)
        grid = _quantize_opaque(cropped, max_colors)
        rle_frames.append(_maximal_rects_2d(grid, out_w, out_h))
    im.close()
    return out_w, out_h, rle_frames


def write_lua_sprite(out_path: str, dex_id: int, name: str, shiny: bool, w: int, h: int, frames, types=None):
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    tmp_path = out_path + ".tmp"
    types_lua = ", ".join(json.dumps(t) for t in (types or []))
    with open(tmp_path, "w", encoding="utf-8") as f:
        f.write(
            f"return {{\n"
            f"  format = 2,\n"
            f"  id = {dex_id},\n"
            f"  name = {json.dumps(name)},\n"
            f"  shiny = {'true' if shiny else 'false'},\n"
            f"  types = {{{types_lua}}},\n"
            f"  w = {w},\n"
            f"  h = {h},\n"
            f"  frames = {{\n"
        )
        for frame in frames:
            f.write("    {\n")
            for (rx, ry, rw, rh, r, g, b) in frame:
                f.write(f"      {{{rx},{ry},{rw},{rh},{{{r},{g},{b},255}}}},\n")
            f.write("    },\n")
        f.write("  }\n}\n")
    os.replace(tmp_path, out_path)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("query", help="Pokemon name or National Dex ID")
    parser.add_argument("out_lua", help="Output cached Lua file path")
    parser.add_argument("--shiny", action="store_true")
    parser.add_argument("--max-size", type=int, default=22)
    parser.add_argument("--max-frames", type=int, default=4)
    parser.add_argument("--max-colors", type=int, default=12)
    args = parser.parse_args()

    try:
        dex_id, name, urls, types = resolve_pokemon(args.query, args.shiny)
        raw_bytes = None
        last_err = None
        for u in urls:
            try:
                raw_bytes = fetch_bytes(u, timeout=8.0)
                if raw_bytes:
                    break
            except Exception as exc:
                last_err = str(exc)
        if not raw_bytes:
            raise RuntimeError(last_err or "All sprite URLs failed")

        w, h, frames = extract_frames(raw_bytes, args.max_size, args.max_frames, args.max_colors)
        write_lua_sprite(args.out_lua, dex_id, name, args.shiny, w, h, frames, types=types)
        print(json.dumps({"ok": True, "id": dex_id, "name": name, "types": types, "w": w, "h": h, "frames": len(frames)}))
    except Exception as exc:
        os.makedirs(os.path.dirname(os.path.abspath(args.out_lua)), exist_ok=True)
        with open(args.out_lua, "w", encoding="utf-8") as f:
            f.write(f"return {{ error = {json.dumps(str(exc))} }}\n")
        print(json.dumps({"ok": False, "error": str(exc)}))
        sys.exit(1)


if __name__ == "__main__":
    main()
