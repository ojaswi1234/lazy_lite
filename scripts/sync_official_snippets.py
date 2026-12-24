#!/usr/bin/env python3
"""
scripts/sync_official_snippets.py
Fetches curated MIT-licensed official VS Code snippet JSON packs from:
  - rafamadriz/friendly-snippets
  - golang/vscode-go
Stores them locally under <LITE_USERDIR>/snippets_official/<lang>/ so Lite-XL's
lsp_snippets.lua lazy-loads them per file extension with ZERO startup overhead.
"""

import json
import os
import sys
import urllib.request
from pathlib import Path

BASE_FS = "https://raw.githubusercontent.com/rafamadriz/friendly-snippets/main/snippets"
SOURCES = {
    "c": [f"{BASE_FS}/c/c.json"],
    "cpp": [f"{BASE_FS}/cpp/cpp.json"],
    "java": [f"{BASE_FS}/java/java.json", f"{BASE_FS}/java/java-tests.json"],
    "javascript": [
        f"{BASE_FS}/javascript/javascript.json",
        f"{BASE_FS}/javascript/react-es7.json",
        f"{BASE_FS}/javascript/next.json",
    ],
    "typescript": [
        f"{BASE_FS}/javascript/typescript.json",
        f"{BASE_FS}/javascript/react-ts.json",
        f"{BASE_FS}/javascript/next-ts.json",
    ],
    "python": [
        f"{BASE_FS}/python/python.json",
        f"{BASE_FS}/python/comprehension.json",
        f"{BASE_FS}/python/unittest.json",
    ],
    "go": [
        f"{BASE_FS}/go.json",
        "https://raw.githubusercontent.com/golang/vscode-go/master/extension/snippets/go.json",
    ],
    "rust": [f"{BASE_FS}/rust/rust.json"],
    "lua": [f"{BASE_FS}/lua/lua.json"],
    "shell": [f"{BASE_FS}/shell/shell.json"],
    "sql": [f"{BASE_FS}/sql.json"],
    "html": [f"{BASE_FS}/html.json"],
    "css": [f"{BASE_FS}/css.json"],
    "svelte": [f"{BASE_FS}/svelte.json"],
    "dockerfile": [f"{BASE_FS}/docker/docker_file.json"],
    "csharp": [f"{BASE_FS}/csharp/csharp.json"],
}


def fetch_json(url: str) -> dict:
    req = urllib.request.Request(url, headers={"User-Agent": "LiteXL-Official-Snippets-Sync/1.0"})
    with urllib.request.urlopen(req, timeout=20) as resp:
        data = resp.read().decode("utf-8")
    parsed = json.loads(data)
    if not isinstance(parsed, dict):
        raise ValueError(f"Expected JSON object from {url}")
    return parsed


def main():
    userdir = Path(os.environ.get("LITE_USERDIR") or (Path.home() / ".config" / "lite-xl"))
    out_root = userdir / "snippets_official"
    out_root.mkdir(parents=True, exist_ok=True)

    total_files = 0
    total_snips = 0
    errors = []

    for lang, urls in SOURCES.items():
        lang_dir = out_root / lang
        lang_dir.mkdir(parents=True, exist_ok=True)
        merged = {}
        seen_triggers = set()

        for url in urls:
            try:
                data = fetch_json(url)
            except Exception as e:
                errors.append((lang, url, str(e)))
                print(f"[WARN] {lang}: failed {url} -> {e}")
                continue

            for name, entry in data.items():
                if not isinstance(entry, dict):
                    continue
                body = entry.get("body")
                prefix = entry.get("prefix")
                if not body or not prefix:
                    continue
                prefixes = prefix if isinstance(prefix, list) else [prefix]
                kept_prefixes = [p for p in prefixes if isinstance(p, str) and p and p not in seen_triggers]
                if not kept_prefixes:
                    continue
                for p in kept_prefixes:
                    seen_triggers.add(p)
                clean_entry = {
                    "prefix": kept_prefixes[0] if len(kept_prefixes) == 1 else kept_prefixes,
                    "body": body,
                }
                desc = entry.get("description")
                if isinstance(desc, str) and desc:
                    clean_entry["description"] = desc
                elif isinstance(desc, list) and desc:
                    clean_entry["description"] = "\n".join(str(x) for x in desc)
                key = name if name not in merged else f"{name} ({kept_prefixes[0]})"
                merged[key] = clean_entry

        if merged:
            out_file = lang_dir / f"{lang}.json"
            out_file.write_text(json.dumps(merged, indent=2, ensure_ascii=False), encoding="utf-8")
            total_files += 1
            total_snips += len(merged)
            print(f"[OK] {lang:<12} -> {len(merged):>3} snippets ({out_file.stat().st_size // 1024} KB)")

    print(f"\nDONE: {total_files} language packs, {total_snips} deduplicated official snippets -> {out_root}")
    if errors:
        print(f"WARNINGS: {len(errors)} URL(s) failed")
        return 1 if total_files == 0 else 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
