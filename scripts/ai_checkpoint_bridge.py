#!/usr/bin/env python3
"""
scripts/ai_checkpoint_bridge.py — Workspace Snapshot, Diff & Undo/Redo Engine for AI Coding Edits.

Captures lightweight content-addressed pre-turn and post-turn snapshots for ANY AI tool
(Cloud API, AGY, Claude, Codex, OpenCode, manual AI Apply) even when Git is absent or files are untracked.

Storage layout under <store-dir> (default: <config_root>/tempfiles/ai_undo):
  blobs/<sha256>.z           zlib-compressed file content
  stat_cache_<wshash>.json   (rel_path -> [mtime_ns, size, sha256]) for fast scans
  pending_<turn_id>.json     pre-turn manifest created by --begin
  checkpoints/<wshash>/      up to 25 checkpoint JSON records per workspace
"""

import os
import sys
import zlib
import json
import time
import shutil
import difflib
import hashlib
import argparse
from typing import Dict, List, Optional, Tuple

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(encoding="utf-8")

MAX_FILE_BYTES = 1024 * 1024  # 1 MB per tracked text/source file
MAX_CHECKPOINTS_PER_WS = 25
MAX_SCAN_FILES = 6000

SKIP_DIRS = {
    ".git", ".hg", ".svn", "node_modules", "venv", ".venv", "env",
    "__pycache__", ".mypy_cache", ".pytest_cache", ".ruff_cache",
    ".next", ".nuxt", "dist", "build", "target", "out", "coverage",
    "tempfiles", ".cache", ".idea", ".vs", "bin", "obj",
}


def default_store_dir() -> str:
    cfg_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    return os.path.join(cfg_root, "tempfiles", "ai_undo")


def workspace_hash(ws_path: str) -> str:
    norm = os.path.normcase(os.path.abspath(ws_path or "."))
    return hashlib.sha1(norm.encode("utf-8", errors="replace")).hexdigest()[:16]


def ensure_dirs(store_dir: str, ws_hash: str) -> Tuple[str, str]:
    blobs_dir = os.path.join(store_dir, "blobs")
    cp_dir = os.path.join(store_dir, "checkpoints", ws_hash)
    os.makedirs(blobs_dir, exist_ok=True)
    os.makedirs(cp_dir, exist_ok=True)
    return blobs_dir, cp_dir


def store_blob(blobs_dir: str, raw: bytes) -> str:
    h = hashlib.sha256(raw).hexdigest()
    bpath = os.path.join(blobs_dir, h + ".z")
    if not os.path.exists(bpath):
        tmp = bpath + f".tmp.{os.getpid()}"
        with open(tmp, "wb") as f:
            f.write(zlib.compress(raw, level=4))
        os.replace(tmp, bpath)
    return h


def load_blob(blobs_dir: str, sha: Optional[str]) -> Optional[bytes]:
    if not sha:
        return None
    bpath = os.path.join(blobs_dir, sha + ".z")
    if not os.path.exists(bpath):
        return None
    with open(bpath, "rb") as f:
        return zlib.decompress(f.read())


def is_probably_binary(raw: bytes) -> bool:
    return b"\x00" in raw[:4096]


def load_stat_cache(store_dir: str, ws_hash: str) -> dict:
    p = os.path.join(store_dir, f"stat_cache_{ws_hash}.json")
    if os.path.exists(p):
        try:
            with open(p, "r", encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data, dict):
                return data
        except Exception:
            pass
    return {}


def save_stat_cache(store_dir: str, ws_hash: str, cache: dict):
    p = os.path.join(store_dir, f"stat_cache_{ws_hash}.json")
    try:
        with open(p, "w", encoding="utf-8") as f:
            json.dump(cache, f)
    except Exception:
        pass


def scan_workspace(workspace: str, blobs_dir: str, stat_cache: dict, ensure_blobs: bool = True) -> Tuple[dict, dict]:
    """Scans source files in workspace using os.scandir + stat cache."""
    ws_abs = os.path.abspath(workspace or ".")
    files: dict = {}
    new_cache: dict = {}
    count = 0

    stack = [ws_abs]
    while stack and count < MAX_SCAN_FILES:
        cur = stack.pop()
        try:
            with os.scandir(cur) as it:
                entries = list(it)
        except Exception:
            continue

        for ent in entries:
            if count >= MAX_SCAN_FILES:
                break
            name = ent.name
            try:
                if ent.is_symlink():
                    continue
                if ent.is_dir(follow_symlinks=False):
                    if name in SKIP_DIRS or (name.startswith(".") and name not in (".env", ".github")):
                        continue
                    stack.append(ent.path)
                elif ent.is_file(follow_symlinks=False):
                    st = ent.stat(follow_symlinks=False)
                    if st.st_size > MAX_FILE_BYTES:
                        continue
                    rel = os.path.relpath(ent.path, ws_abs).replace("\\", "/")
                    mtime_ns = int(getattr(st, "st_mtime_ns", int(st.st_mtime * 1e9)))
                    size = int(st.st_size)

                    cached = stat_cache.get(rel)
                    sha = None
                    if (
                        isinstance(cached, list)
                        and len(cached) == 3
                        and cached[0] == mtime_ns
                        and cached[1] == size
                    ):
                        cand_sha = cached[2]
                        if (not ensure_blobs) or os.path.exists(os.path.join(blobs_dir, cand_sha + ".z")):
                            sha = cand_sha

                    if sha is None:
                        with open(ent.path, "rb") as f:
                            raw = f.read()
                        if is_probably_binary(raw):
                            continue
                        if ensure_blobs:
                            sha = store_blob(blobs_dir, raw)
                        else:
                            sha = hashlib.sha256(raw).hexdigest()

                    files[rel] = [mtime_ns, size, sha]
                    new_cache[rel] = [mtime_ns, size, sha]
                    count += 1
            except Exception:
                continue

    return files, new_cache


def compute_diff_stats(before_bytes: Optional[bytes], after_bytes: Optional[bytes], rel_path: str) -> Tuple[int, int, str]:
    b_txt = "" if before_bytes is None else before_bytes.decode("utf-8", errors="replace")
    a_txt = "" if after_bytes is None else after_bytes.decode("utf-8", errors="replace")
    b_lines = b_txt.splitlines()
    a_lines = a_txt.splitlines()
    diff_lines = list(
        difflib.unified_diff(
            b_lines,
            a_lines,
            fromfile=f"a/{rel_path}",
            tofile=f"b/{rel_path}",
            lineterm="",
            n=3,
        )
    )
    added = 0
    removed = 0
    for dl in diff_lines:
        if dl.startswith("+++") or dl.startswith("---"):
            continue
        if dl.startswith("+"):
            added += 1
        elif dl.startswith("-"):
            removed += 1
    preview = "\n".join(diff_lines[:300])
    if len(diff_lines) > 300:
        preview += f"\n... ({len(diff_lines) - 300} more diff lines)"
    return added, removed, preview


def _cp_index_path(cp_dir: str) -> str:
    return os.path.join(cp_dir, "index.json")


def load_cp_index(cp_dir: str) -> list:
    p = _cp_index_path(cp_dir)
    if os.path.exists(p):
        try:
            with open(p, "r", encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data, list):
                return data
        except Exception:
            pass
    return []


def save_cp_index(cp_dir: str, idx: list):
    p = _cp_index_path(cp_dir)
    with open(p, "w", encoding="utf-8") as f:
        json.dump(idx, f, indent=2)


def prune_old_checkpoints(cp_dir: str, blobs_dir: str, idx: list) -> list:
    if len(idx) > MAX_CHECKPOINTS_PER_WS:
        kept = idx[:MAX_CHECKPOINTS_PER_WS]
        dropped = idx[MAX_CHECKPOINTS_PER_WS:]
        for item in dropped:
            cid = item.get("id")
            if cid:
                cfile = os.path.join(cp_dir, f"{cid}.json")
                try:
                    if os.path.exists(cfile):
                        os.remove(cfile)
                except Exception:
                    pass
    else:
        kept = idx
    save_cp_index(cp_dir, kept)
    return kept


def find_checkpoint_file(store_dir: str, cp_id: str, ws: Optional[str] = None) -> Tuple[Optional[str], Optional[str]]:
    if ws:
        cp_dir = os.path.join(store_dir, "checkpoints", workspace_hash(ws))
        cand = os.path.join(cp_dir, f"{cp_id}.json")
        if os.path.exists(cand):
            return cp_dir, cand
    root_cp = os.path.join(store_dir, "checkpoints")
    if os.path.isdir(root_cp):
        for wsh in os.listdir(root_cp):
            cand = os.path.join(root_cp, wsh, f"{cp_id}.json")
            if os.path.exists(cand):
                return os.path.join(root_cp, wsh), cand
    return None, None


def cmd_begin(args):
    ws_abs = os.path.abspath(args.workspace or ".")
    wsh = workspace_hash(ws_abs)
    blobs_dir, _ = ensure_dirs(args.store_dir, wsh)
    stat_cache = load_stat_cache(args.store_dir, wsh)
    files, new_cache = scan_workspace(ws_abs, blobs_dir, stat_cache, ensure_blobs=True)
    save_stat_cache(args.store_dir, wsh, new_cache)

    pending = {
        "turn_id": args.turn_id,
        "workspace": ws_abs,
        "ws_hash": wsh,
        "started_at": time.time(),
        "files": files,
    }
    pend_path = os.path.join(args.store_dir, f"pending_{args.turn_id}.json")
    with open(pend_path, "w", encoding="utf-8") as f:
        json.dump(pending, f)

    print(json.dumps({"ok": True, "turn_id": args.turn_id, "tracked_files": len(files)}))


def _save_new_checkpoint(store_dir: str, ws_abs: str, cp_id: str, tool: str, prompt_text: str, changed_files: list) -> dict:
    wsh = workspace_hash(ws_abs)
    blobs_dir, cp_dir = ensure_dirs(store_dir, wsh)

    total_added = sum(f["added"] for f in changed_files)
    total_removed = sum(f["removed"] for f in changed_files)
    cp = {
        "id": cp_id,
        "workspace": ws_abs,
        "tool": tool or "ai",
        "prompt": (prompt_text or "").strip().replace("\r", " ").replace("\n", " ")[:180],
        "timestamp": int(time.time()),
        "undone": False,
        "total_added": total_added,
        "total_removed": total_removed,
        "files": changed_files,
    }
    with open(os.path.join(cp_dir, f"{cp_id}.json"), "w", encoding="utf-8") as f:
        json.dump(cp, f, indent=2)

    idx = load_cp_index(cp_dir)
    summary_entry = {
        "id": cp_id,
        "tool": cp["tool"],
        "prompt": cp["prompt"],
        "timestamp": cp["timestamp"],
        "undone": False,
        "changed_count": len(changed_files),
        "total_added": total_added,
        "total_removed": total_removed,
        "file_names": [cf["path"] for cf in changed_files[:6]],
    }
    idx = [e for e in idx if e.get("id") != cp_id]
    idx.insert(0, summary_entry)
    prune_old_checkpoints(cp_dir, blobs_dir, idx)

    return {
        "ok": True,
        "checkpoint_id": cp_id,
        "changed_count": len(changed_files),
        "total_added": total_added,
        "total_removed": total_removed,
        "undone": False,
        "files": [
            {
                "path": cf["path"],
                "abs_path": cf["abs_path"],
                "status": cf["status"],
                "added": cf["added"],
                "removed": cf["removed"],
                "undone": False,
            }
            for cf in changed_files
        ],
    }


def cmd_finalize(args):
    pend_path = os.path.join(args.store_dir, f"pending_{args.turn_id}.json")
    if not os.path.exists(pend_path):
        print(json.dumps({"ok": True, "checkpoint_id": None, "changed_count": 0}))
        return
    try:
        with open(pend_path, "r", encoding="utf-8") as f:
            pending = json.load(f)
    finally:
        try:
            os.remove(pend_path)
        except Exception:
            pass

    ws_abs = os.path.abspath(pending.get("workspace") or args.workspace or ".")
    wsh = workspace_hash(ws_abs)
    blobs_dir, _ = ensure_dirs(args.store_dir, wsh)
    pre_files: dict = pending.get("files") or {}
    post_files, new_cache = scan_workspace(ws_abs, blobs_dir, pre_files, ensure_blobs=True)
    save_stat_cache(args.store_dir, wsh, new_cache)

    all_paths = sorted(set(pre_files.keys()) | set(post_files.keys()))
    changed = []
    for rel in all_paths:
        pre = pre_files.get(rel)
        post = post_files.get(rel)
        abs_p = os.path.normpath(os.path.join(ws_abs, rel))

        if pre is None and post is not None:
            after_bytes = load_blob(blobs_dir, post[2])
            added, removed, diff_txt = compute_diff_stats(None, after_bytes, rel)
            changed.append({
                "path": rel,
                "abs_path": abs_p,
                "status": "created",
                "before_blob": None,
                "after_blob": post[2],
                "added": added,
                "removed": removed,
                "undone": False,
                "diff": diff_txt,
            })
        elif pre is not None and post is None:
            before_bytes = load_blob(blobs_dir, pre[2])
            added, removed, diff_txt = compute_diff_stats(before_bytes, None, rel)
            changed.append({
                "path": rel,
                "abs_path": abs_p,
                "status": "deleted",
                "before_blob": pre[2],
                "after_blob": None,
                "added": added,
                "removed": removed,
                "undone": False,
                "diff": diff_txt,
            })
        elif pre is not None and post is not None and pre[2] != post[2]:
            before_bytes = load_blob(blobs_dir, pre[2])
            after_bytes = load_blob(blobs_dir, post[2])
            added, removed, diff_txt = compute_diff_stats(before_bytes, after_bytes, rel)
            changed.append({
                "path": rel,
                "abs_path": abs_p,
                "status": "modified",
                "before_blob": pre[2],
                "after_blob": post[2],
                "added": added,
                "removed": removed,
                "undone": False,
                "diff": diff_txt,
            })

    if not changed:
        print(json.dumps({"ok": True, "checkpoint_id": None, "changed_count": 0}))
        return

    res = _save_new_checkpoint(args.store_dir, ws_abs, args.turn_id, args.tool, args.prompt, changed)
    print(json.dumps(res))


def cmd_record_manual(args):
    ws_abs = os.path.abspath(args.workspace or ".")
    wsh = workspace_hash(ws_abs)
    blobs_dir, _ = ensure_dirs(args.store_dir, wsh)

    target_abs = os.path.abspath(args.file)
    try:
        rel = os.path.relpath(target_abs, ws_abs).replace("\\", "/")
    except ValueError:
        rel = target_abs.replace("\\", "/")

    before_bytes = b""
    before_blob = None
    if args.before_file and os.path.exists(args.before_file):
        with open(args.before_file, "rb") as bf:
            before_bytes = bf.read()
        before_blob = store_blob(blobs_dir, before_bytes)
        try:
            os.remove(args.before_file)
        except Exception:
            pass

    after_bytes = b""
    after_blob = None
    if os.path.exists(target_abs):
        with open(target_abs, "rb") as af:
            after_bytes = af.read()
        after_blob = store_blob(blobs_dir, after_bytes)

    if before_blob == after_blob:
        print(json.dumps({"ok": True, "checkpoint_id": None, "changed_count": 0}))
        return

    added, removed, diff_txt = compute_diff_stats(before_bytes if before_blob else None, after_bytes if after_blob else None, rel)
    status = "created" if before_blob is None else ("deleted" if after_blob is None else "modified")
    changed = [{
        "path": rel,
        "abs_path": target_abs,
        "status": status,
        "before_blob": before_blob,
        "after_blob": after_blob,
        "added": added,
        "removed": removed,
        "undone": False,
        "diff": diff_txt,
    }]
    res = _save_new_checkpoint(args.store_dir, ws_abs, args.turn_id, args.tool or "apply", args.prompt or f"Applied fix to {os.path.basename(rel)}", changed)
    print(json.dumps(res))


def _sync_index_undone(cp_dir: str, cp: dict):
    idx = load_cp_index(cp_dir)
    for e in idx:
        if e.get("id") == cp["id"]:
            e["undone"] = bool(cp.get("undone"))
            break
    save_cp_index(cp_dir, idx)


def cmd_undo_or_redo(args, mode: str):
    cp_dir, cp_file = find_checkpoint_file(args.store_dir, args.checkpoint, args.workspace)
    if not cp_file:
        print(json.dumps({"ok": False, "error": f"Checkpoint '{args.checkpoint}' not found."}))
        sys.exit(1)

    with open(cp_file, "r", encoding="utf-8") as f:
        cp = json.load(f)

    ws_abs = cp.get("workspace") or "."
    blobs_dir = os.path.join(args.store_dir, "blobs")
    target_rel = args.file.replace("\\", "/") if args.file else None
    acted = []

    for cf in cp.get("files") or []:
        rel = cf.get("path")
        if target_rel and rel != target_rel:
            continue
        is_undone = bool(cf.get("undone"))
        if mode == "undo" and is_undone:
            continue
        if mode == "redo" and not is_undone:
            continue

        abs_p = cf.get("abs_path") or os.path.normpath(os.path.join(ws_abs, rel))
        status = cf.get("status")

        if mode == "undo":
            if status == "created":
                if os.path.exists(abs_p):
                    os.remove(abs_p)
                # Remove newly empty dirs inside workspace
                parent = os.path.dirname(abs_p)
                while parent and os.path.normcase(parent) != os.path.normcase(ws_abs):
                    try:
                        if not os.listdir(parent):
                            os.rmdir(parent)
                            parent = os.path.dirname(parent)
                        else:
                            break
                    except Exception:
                        break
                acted.append({"path": rel, "abs_path": abs_p, "action": "deleted"})
            else:
                raw = load_blob(blobs_dir, cf.get("before_blob"))
                if raw is None:
                    print(json.dumps({"ok": False, "error": f"Missing backup blob for {rel}"}))
                    sys.exit(1)
                os.makedirs(os.path.dirname(abs_p), exist_ok=True)
                with open(abs_p, "wb") as out:
                    out.write(raw)
                acted.append({"path": rel, "abs_path": abs_p, "action": "restored"})
            cf["undone"] = True
        else:  # redo
            if status == "deleted":
                if os.path.exists(abs_p):
                    os.remove(abs_p)
                acted.append({"path": rel, "abs_path": abs_p, "action": "deleted"})
            else:
                raw = load_blob(blobs_dir, cf.get("after_blob"))
                if raw is None:
                    print(json.dumps({"ok": False, "error": f"Missing redo blob for {rel}"}))
                    sys.exit(1)
                os.makedirs(os.path.dirname(abs_p), exist_ok=True)
                with open(abs_p, "wb") as out:
                    out.write(raw)
                acted.append({"path": rel, "abs_path": abs_p, "action": "restored"})
            cf["undone"] = False

    cp["undone"] = all(bool(f.get("undone")) for f in (cp.get("files") or []))
    with open(cp_file, "w", encoding="utf-8") as f:
        json.dump(cp, f, indent=2)
    _sync_index_undone(cp_dir, cp)

    print(json.dumps({
        "ok": True,
        "mode": mode,
        "checkpoint_id": cp["id"],
        "cp_undone": cp["undone"],
        "acted_count": len(acted),
        "files": acted,
    }))


def cmd_list(args):
    ws_abs = os.path.abspath(args.workspace or ".")
    wsh = workspace_hash(ws_abs)
    _, cp_dir = ensure_dirs(args.store_dir, wsh)
    idx = load_cp_index(cp_dir)
    print(json.dumps({"ok": True, "workspace": ws_abs, "checkpoints": idx}))


def cmd_diff(args):
    _, cp_file = find_checkpoint_file(args.store_dir, args.checkpoint, args.workspace)
    if not cp_file:
        print(json.dumps({"ok": False, "error": f"Checkpoint '{args.checkpoint}' not found."}))
        sys.exit(1)
    with open(cp_file, "r", encoding="utf-8") as f:
        cp = json.load(f)
    print(json.dumps({"ok": True, "checkpoint": cp}))


def main():
    parser = argparse.ArgumentParser(description="Lite XL AI Coding Checkpoint & Undo Engine")
    parser.add_argument("--store-dir", default=default_store_dir())
    parser.add_argument("--workspace", default=".")
    parser.add_argument("--turn-id", default="")
    parser.add_argument("--tool", default="ai")
    parser.add_argument("--prompt", default="")
    parser.add_argument("--checkpoint", default="")
    parser.add_argument("--file", default="")
    parser.add_argument("--before-file", default="")

    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--begin", action="store_true")
    group.add_argument("--finalize", action="store_true")
    group.add_argument("--record-manual", action="store_true")
    group.add_argument("--undo", action="store_true")
    group.add_argument("--redo", action="store_true")
    group.add_argument("--list", action="store_true")
    group.add_argument("--diff", action="store_true")

    args = parser.parse_args()
    os.makedirs(args.store_dir, exist_ok=True)

    if args.begin:
        cmd_begin(args)
    elif args.finalize:
        cmd_finalize(args)
    elif args.record_manual:
        cmd_record_manual(args)
    elif args.undo:
        cmd_undo_or_redo(args, "undo")
    elif args.redo:
        cmd_undo_or_redo(args, "redo")
    elif args.list:
        cmd_list(args)
    elif args.diff:
        cmd_diff(args)


if __name__ == "__main__":
    main()
