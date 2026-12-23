#!/usr/bin/env python3
"""
scripts/ai_worktree_bridge.py — Isolated Git Worktree Branch Engine for Lite XL AI Tasks.

Lets AI agents edit and test code inside an isolated Git branch + temporary worktree
without modifying the developer's active branch, uncommitted edits, open tabs, or dev servers.

Supports:
  --probe    Check if workspace is a Git repo with commits, current branch, and dirty count
  --create   Create branch `ai/<slug>-<id>` + worktree and link gitignored runtime dirs/env
  --diff     Compute file status, +/- stats, and unified diff inside worktree vs base HEAD
  --merge    Cleanly apply AI branch changes onto developer's workspace and remove temporary worktree
  --discard  Safely unlink runtime junctions, remove worktree, and delete the temporary AI branch
  --list     List active AI worktree sandboxes for this repository
"""

import os
import re
import sys
import json
import time
import shutil
import hashlib
import difflib
import argparse
import subprocess
from typing import Dict, List, Optional, Tuple

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(encoding="utf-8")

LINKABLE_DIRS = ("node_modules", ".venv", "venv", "env")
COPYABLE_ENV_FILES = (".env", ".env.local")


def default_store_dir() -> str:
    cfg_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    return os.path.join(cfg_root, "tempfiles", "ai_worktrees")


def repo_hash(path: str) -> str:
    norm = os.path.normcase(os.path.abspath(path or "."))
    return hashlib.sha1(norm.encode("utf-8", errors="replace")).hexdigest()[:16]


def run_git(cwd: str, *args: str, check: bool = False) -> Tuple[int, str, str]:
    proc = subprocess.run(
        ["git", *args],
        cwd=cwd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if check and proc.returncode != 0:
        raise RuntimeError(proc.stderr.strip() or proc.stdout.strip() or f"git {' '.join(args)} failed")
    return proc.returncode, proc.stdout, proc.stderr


def slugify_prompt(text: str) -> str:
    words = re.findall(r"[a-zA-Z0-9]+", (text or "").lower())
    stop = {"the", "a", "an", "to", "in", "on", "of", "for", "and", "please", "fix", "make", "with", "this", "that"}
    picked = [w for w in words if w not in stop][:4] or words[:3] or ["task"]
    slug = "-".join(picked)[:32].strip("-")
    return slug or "task"


def probe_repo(ws: str) -> dict:
    ws_abs = os.path.abspath(ws or ".")
    if not os.path.isdir(ws_abs):
        return {"ok": True, "is_git": False, "has_commits": False}

    rc, top_out, _ = run_git(ws_abs, "rev-parse", "--show-toplevel")
    if rc != 0:
        return {"ok": True, "is_git": False, "has_commits": False}
    root = os.path.normpath(top_out.strip())

    rc_h, head_sha, _ = run_git(root, "rev-parse", "--verify", "HEAD")
    has_commits = (rc_h == 0 and bool(head_sha.strip()))

    rc_b, br_out, _ = run_git(root, "symbolic-ref", "--short", "HEAD")
    branch = br_out.strip() if rc_b == 0 and br_out.strip() else "HEAD"

    rc_s, st_out, _ = run_git(root, "status", "--porcelain")
    dirty = len([ln for ln in st_out.splitlines() if ln.strip()]) if rc_s == 0 else 0

    return {
        "ok": True,
        "is_git": True,
        "has_commits": has_commits,
        "repo_root": root,
        "branch": branch,
        "head": head_sha.strip() if has_commits else "",
        "dirty_count": dirty,
    }


def _meta_dir(store_dir: str, root: str) -> str:
    d = os.path.join(store_dir, repo_hash(root))
    os.makedirs(d, exist_ok=True)
    return d


def _meta_path(store_dir: str, root: str, wt_id: str) -> str:
    return os.path.join(_meta_dir(store_dir, root), f"{wt_id}.meta.json")


def find_meta(store_dir: str, wt_id: str, ws: Optional[str] = None) -> Optional[Tuple[str, dict]]:
    if ws:
        info = probe_repo(ws)
        root = info.get("repo_root") or os.path.abspath(ws)
        mp = _meta_path(store_dir, root, wt_id)
        if os.path.exists(mp):
            with open(mp, "r", encoding="utf-8") as f:
                return mp, json.load(f)
    if os.path.isdir(store_dir):
        for rh in os.listdir(store_dir):
            cand = os.path.join(store_dir, rh, f"{wt_id}.meta.json")
            if os.path.exists(cand):
                with open(cand, "r", encoding="utf-8") as f:
                    return cand, json.load(f)
    return None


def _is_ignored_or_untracked(repo_root: str, rel_name: str) -> bool:
    rc_ign, _, _ = run_git(repo_root, "check-ignore", "-q", rel_name)
    if rc_ign == 0:
        return True
    rc_ls, out, _ = run_git(repo_root, "ls-files", rel_name)
    return (rc_ls == 0 and not out.strip())


def link_runtime_deps(repo_root: str, wt_dir: str) -> List[dict]:
    """Links gitignored dependency dirs (node_modules/.venv) & copies .env so tests can run safely."""
    linked: List[dict] = []
    for dname in LINKABLE_DIRS:
        src = os.path.join(repo_root, dname)
        dst = os.path.join(wt_dir, dname)
        if not os.path.isdir(src) or os.path.exists(dst):
            continue
        if not _is_ignored_or_untracked(repo_root, dname):
            continue
        try:
            if sys.platform == "win32":
                proc = subprocess.run(
                    ["cmd", "/c", "mklink", "/J", dst, src],
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
                if proc.returncode == 0:
                    linked.append({"rel": dname, "kind": "junction"})
            else:
                os.symlink(src, dst, target_is_directory=True)
                linked.append({"rel": dname, "kind": "symlink"})
        except Exception:
            pass

    for fname in COPYABLE_ENV_FILES:
        src = os.path.join(repo_root, fname)
        dst = os.path.join(wt_dir, fname)
        if os.path.isfile(src) and not os.path.exists(dst) and _is_ignored_or_untracked(repo_root, fname):
            try:
                shutil.copy2(src, dst)
                linked.append({"rel": fname, "kind": "copy"})
            except Exception:
                pass
    return linked


def unlink_runtime_deps(wt_dir: str, linked: List[dict]):
    """Safely detaches junctions/symlinks/copies BEFORE git add or worktree removal."""
    for item in linked or []:
        rel = item.get("rel")
        kind = item.get("kind")
        if not rel:
            continue
        dst = os.path.join(wt_dir, rel)
        if not os.path.lexists(dst):
            continue
        try:
            if kind == "junction":
                # os.rmdir removes Windows NTFS junction reparse point WITHOUT deleting target contents!
                os.rmdir(dst)
            else:
                os.unlink(dst)
        except Exception:
            pass


def cmd_probe(args):
    print(json.dumps(probe_repo(args.workspace)))


def cmd_create(args):
    info = probe_repo(args.workspace)
    if not info.get("is_git") or not info.get("has_commits"):
        print(json.dumps({"ok": False, "error": "Branch isolation requires a Git repository with at least one commit."}))
        sys.exit(1)

    root = info["repo_root"]
    base_branch = info["branch"]
    base_head = info["head"]
    wt_id = args.worktree_id or f"wt_{int(time.time())}"
    slug = slugify_prompt(args.prompt)
    short = hashlib.sha1(f"{wt_id}:{time.time()}".encode()).hexdigest()[:4]
    branch = f"ai/{slug}-{short}"

    mdir = _meta_dir(args.store_dir, root)
    wt_dir = os.path.join(mdir, wt_id)
    if os.path.exists(wt_dir):
        run_git(root, "worktree", "remove", "--force", wt_dir)

    rc, _, err = run_git(root, "worktree", "add", "-b", branch, wt_dir, "HEAD")
    if rc != 0:
        print(json.dumps({"ok": False, "error": err.strip() or "git worktree add failed"}))
        sys.exit(1)

    linked = link_runtime_deps(root, wt_dir)
    meta = {
        "id": wt_id,
        "repo_root": root,
        "worktree_path": wt_dir,
        "branch": branch,
        "base_branch": base_branch,
        "base_head": base_head,
        "prompt": (args.prompt or "").strip().replace("\r", " ").replace("\n", " ")[:180],
        "created_at": int(time.time()),
        "linked": linked,
        "status": "active",
    }
    with open(_meta_path(args.store_dir, root, wt_id), "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=2)

    print(json.dumps({
        "ok": True,
        "worktree_id": wt_id,
        "branch": branch,
        "base_branch": base_branch,
        "worktree_path": wt_dir,
        "linked_count": len(linked),
    }))


def _collect_worktree_changes(meta: dict) -> dict:
    wt_dir = meta["worktree_path"]
    linked_rels = {item.get("rel") for item in (meta.get("linked") or []) if item.get("rel")}
    if not os.path.isdir(wt_dir):
        return {"changed_count": 0, "total_added": 0, "total_removed": 0, "files": []}

    # Exclude any linked runtime paths via pathspec
    rc_st, st_out, _ = run_git(wt_dir, "status", "--porcelain", "-uall")
    if rc_st != 0:
        return {"changed_count": 0, "total_added": 0, "total_removed": 0, "files": []}

    files = []
    total_added = 0
    total_removed = 0

    for line in st_out.splitlines():
        if len(line) < 4:
            continue
        code = line[:2]
        rel = line[3:].strip().strip('"')
        if " -> " in rel:
            rel = rel.split(" -> ", 1)[1].strip().strip('"')
        top_part = rel.split("/", 1)[0]
        if rel in linked_rels or top_part in linked_rels:
            continue

        if code == "??":
            status = "created"
            full_p = os.path.join(wt_dir, rel)
            try:
                with open(full_p, "r", encoding="utf-8", errors="replace") as f:
                    lines = f.read().splitlines()
            except Exception:
                lines = []
            added = len(lines)
            removed = 0
            diff_txt = "\n".join(list(difflib.unified_diff([], lines, fromfile=f"a/{rel}", tofile=f"b/{rel}", lineterm="", n=3))[:250])
        else:
            status = "deleted" if "D" in code else "modified"
            _, diff_raw, _ = run_git(wt_dir, "diff", "HEAD", "--", rel)
            added = 0
            removed = 0
            for dl in diff_raw.splitlines():
                if dl.startswith("+++") or dl.startswith("---"):
                    continue
                if dl.startswith("+"):
                    added += 1
                elif dl.startswith("-"):
                    removed += 1
            diff_lines = diff_raw.splitlines()
            diff_txt = "\n".join(diff_lines[:250])
            if len(diff_lines) > 250:
                diff_txt += f"\n... ({len(diff_lines) - 250} more diff lines)"

        total_added += added
        total_removed += removed
        files.append({
            "path": rel,
            "status": status,
            "added": added,
            "removed": removed,
            "diff": diff_txt,
        })

    return {
        "changed_count": len(files),
        "total_added": total_added,
        "total_removed": total_removed,
        "files": files,
    }


def cmd_diff(args):
    found = find_meta(args.store_dir, args.worktree_id, args.workspace)
    if not found:
        print(json.dumps({"ok": False, "error": f"Worktree '{args.worktree_id}' not found."}))
        sys.exit(1)
    _, meta = found
    ch = _collect_worktree_changes(meta)
    print(json.dumps({
        "ok": True,
        "worktree_id": meta["id"],
        "branch": meta["branch"],
        "base_branch": meta["base_branch"],
        "worktree_path": meta["worktree_path"],
        "status": meta.get("status", "active"),
        "changed_count": ch["changed_count"],
        "total_added": ch["total_added"],
        "total_removed": ch["total_removed"],
        "files": ch["files"],
    }))


def cmd_merge(args):
    found = find_meta(args.store_dir, args.worktree_id, args.workspace)
    if not found:
        print(json.dumps({"ok": False, "error": f"Worktree '{args.worktree_id}' not found."}))
        sys.exit(1)
    mp, meta = found
    root = meta["repo_root"]
    wt_dir = meta["worktree_path"]
    branch = meta["branch"]

    if not os.path.isdir(wt_dir):
        print(json.dumps({"ok": False, "error": "Isolated worktree directory no longer exists."}))
        sys.exit(1)

    ch = _collect_worktree_changes(meta)
    if ch["changed_count"] == 0:
        unlink_runtime_deps(wt_dir, meta.get("linked"))
        run_git(root, "worktree", "remove", "--force", wt_dir)
        run_git(root, "branch", "-D", branch)
        try:
            os.remove(mp)
        except Exception:
            pass
        print(json.dumps({"ok": True, "merged_count": 0, "files": [], "base_branch": meta["base_branch"], "branch": branch}))
        return

    # Safely unlink runtime junctions/env copies before staging so they never pollute Git commits
    unlink_runtime_deps(wt_dir, meta.get("linked"))

    rel_paths = [f["path"] for f in ch["files"]]
    rc_add, _, err_add = run_git(wt_dir, "add", "-A", "--", *rel_paths)
    if rc_add != 0:
        print(json.dumps({"ok": False, "error": f"Failed staging isolated edits: {err_add.strip()}"}))
        sys.exit(1)

    commit_msg = f"AI ({branch}): {meta.get('prompt') or 'Isolated AI edits'}"
    rc_cm, _, err_cm = run_git(
        wt_dir,
        "-c", "user.name=Lite XL AI",
        "-c", "user.email=ai@litexl.local",
        "commit", "-m", commit_msg, "--no-gpg-sign",
    )
    if rc_cm != 0:
        print(json.dumps({"ok": False, "error": f"Failed committing isolated edits: {err_cm.strip()}"}))
        sys.exit(1)

    _, sha_out, _ = run_git(wt_dir, "rev-parse", "HEAD")
    ai_commit = sha_out.strip()

    # Apply onto developer's working tree without auto-committing so user sees & controls final commit
    rc_cp, _, err_cp = run_git(root, "cherry-pick", "--no-commit", ai_commit)
    if rc_cp != 0:
        # Leave isolated branch & worktree intact on conflict and abort partial cherry-pick cleanly
        run_git(root, "cherry-pick", "--abort")
        link_runtime_deps(root, wt_dir)
        print(json.dumps({
            "ok": False,
            "error": f"Merge conflict applying {branch} onto {meta['base_branch']}: {err_cp.strip()}. Isolated branch '{branch}' was preserved.",
        }))
        sys.exit(1)

    # Clean up temporary worktree & branch once edits are cleanly applied to developer workspace
    run_git(root, "worktree", "remove", "--force", wt_dir)
    run_git(root, "branch", "-D", branch)
    meta["status"] = "merged"
    with open(mp, "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=2)

    abs_files = [
        {"path": cf["path"], "abs_path": os.path.normpath(os.path.join(root, cf["path"])), "status": cf["status"]}
        for cf in ch["files"]
    ]
    print(json.dumps({
        "ok": True,
        "worktree_id": meta["id"],
        "branch": branch,
        "base_branch": meta["base_branch"],
        "merged_count": len(abs_files),
        "total_added": ch["total_added"],
        "total_removed": ch["total_removed"],
        "files": abs_files,
    }))


def cmd_discard(args):
    found = find_meta(args.store_dir, args.worktree_id, args.workspace)
    if not found:
        print(json.dumps({"ok": False, "error": f"Worktree '{args.worktree_id}' not found."}))
        sys.exit(1)
    mp, meta = found
    root = meta["repo_root"]
    wt_dir = meta["worktree_path"]
    branch = meta["branch"]

    if os.path.isdir(wt_dir):
        unlink_runtime_deps(wt_dir, meta.get("linked"))
        run_git(root, "worktree", "remove", "--force", wt_dir)
    run_git(root, "branch", "-D", branch)
    meta["status"] = "discarded"
    try:
        os.remove(mp)
    except Exception:
        pass

    print(json.dumps({"ok": True, "worktree_id": meta["id"], "branch": branch, "base_branch": meta["base_branch"]}))


def cmd_list(args):
    info = probe_repo(args.workspace)
    items = []
    if info.get("is_git"):
        mdir = _meta_dir(args.store_dir, info["repo_root"])
        if os.path.isdir(mdir):
            for name in os.listdir(mdir):
                if name.endswith(".meta.json"):
                    try:
                        with open(os.path.join(mdir, name), "r", encoding="utf-8") as f:
                            m = json.load(f)
                        if m.get("status") == "active" and os.path.isdir(m.get("worktree_path", "")):
                            items.append(m)
                    except Exception:
                        pass
    items.sort(key=lambda x: x.get("created_at", 0), reverse=True)
    print(json.dumps({"ok": True, "repo": info, "worktrees": items}))


def main():
    parser = argparse.ArgumentParser(description="Lite XL AI Git Worktree Branch Isolation Engine")
    parser.add_argument("--store-dir", default=default_store_dir())
    parser.add_argument("--workspace", default=".")
    parser.add_argument("--worktree-id", default="")
    parser.add_argument("--prompt", default="")

    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--probe", action="store_true")
    group.add_argument("--create", action="store_true")
    group.add_argument("--diff", action="store_true")
    group.add_argument("--merge", action="store_true")
    group.add_argument("--discard", action="store_true")
    group.add_argument("--list", action="store_true")

    args = parser.parse_args()
    os.makedirs(args.store_dir, exist_ok=True)

    if args.probe:
        cmd_probe(args)
    elif args.create:
        cmd_create(args)
    elif args.diff:
        cmd_diff(args)
    elif args.merge:
        cmd_merge(args)
    elif args.discard:
        cmd_discard(args)
    elif args.list:
        cmd_list(args)


if __name__ == "__main__":
    main()
