import concurrent.futures
import io
import json
import os
import re
import shutil
import ssl
import subprocess
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from typing import Any, Dict, List, Optional, Tuple


CACHE_FILENAME = ".github_marketplace_cache.json"
GUARD_FILENAME = ".import_flipflop_guard.json"
CACHE_TTL_SECONDS = 6 * 3600
FLIP_FLOP_WINDOW_SECONDS = 4.0

SKIP_DIRS = {
    ".git",
    ".github",
    ".vscode",
    "node_modules",
    "__pycache__",
    ".venv",
    "venv",
    "dist",
    "build",
    "coverage",
    ".pytest_cache",
    ".mypy_cache",
}

SKILL_IMPORTANT_EXTS = {
    ".md",
    ".mdx",
    ".txt",
    ".py",
    ".js",
    ".ts",
    ".mjs",
    ".cjs",
    ".sh",
    ".ps1",
    ".bat",
    ".cmd",
    ".lua",
    ".json",
    ".yaml",
    ".yml",
    ".toml",
    ".xml",
    ".sql",
    ".graphql",
    ".gql",
    ".css",
    ".html",
    ".template",
    ".tmpl",
}

TEXT_SNIPPET_EXTS = {".md", ".mdx", ".txt"}


def _ssl_ctx():
    return ssl._create_unverified_context()


def get_github_token(config_dir: Optional[str] = None) -> str:
    for env_key in ("GITHUB_TOKEN", "GITHUB_PERSONAL_ACCESS_TOKEN", "GH_TOKEN"):
        val = (os.environ.get(env_key) or "").strip()
        if val:
            return val
    if config_dir:
        mcp_path = os.path.join(config_dir, "mcp_config.json")
        if os.path.exists(mcp_path):
            try:
                with open(mcp_path, "r", encoding="utf-8-sig") as f:
                    cfg = json.load(f)
                for srv_key in ("@modelcontextprotocol/server-github", "github"):
                    srv = (cfg.get("mcpServers") or {}).get(srv_key) or {}
                    tok = ((srv.get("env") or {}).get("GITHUB_PERSONAL_ACCESS_TOKEN") or "").strip()
                    if tok:
                        return tok
            except Exception:
                pass
    return ""


def _build_headers(token: str = "", accept: str = "application/json") -> Dict[str, str]:
    headers = {
        "User-Agent": "LiteXL-Mossy-Marketplace/2.0",
        "Accept": accept,
    }
    if token:
        headers["Authorization"] = f"Bearer {token}"
    return headers


def http_get_bytes(url: str, timeout: float = 8.0, token: str = "", accept: str = "*/*") -> Tuple[Optional[bytes], int]:
    req = urllib.request.Request(url, headers=_build_headers(token=token, accept=accept))
    try:
        with urllib.request.urlopen(req, context=_ssl_ctx(), timeout=timeout) as resp:
            return resp.read(), getattr(resp, "status", 200)
    except urllib.error.HTTPError as he:
        return None, getattr(he, "code", 0)
    except Exception:
        pass
    try:
        cmd = ["curl.exe", "-sL", "-w", "\n%{http_code}", "--max-time", str(int(timeout))]
        if token:
            cmd.extend(["-H", f"Authorization: Bearer {token}"])
        cmd.append(url)
        res = subprocess.run(cmd, capture_output=True, timeout=timeout + 2)
        if res.returncode == 0 and res.stdout:
            idx = res.stdout.rfind(b"\n")
            if idx != -1:
                body = res.stdout[:idx]
                try:
                    code = int(res.stdout[idx + 1 :].decode("ascii", errors="ignore").strip())
                except Exception:
                    code = 200 if body else 0
                if 200 <= code < 300:
                    return body, code
                return None, code
    except Exception:
        pass
    return None, 0


def http_get_json_status(url: str, timeout: float = 8.0, token: str = "") -> Tuple[Optional[Any], int]:
    raw, status = http_get_bytes(url, timeout=timeout, token=token, accept="application/vnd.github+json")
    if not raw:
        return None, status
    try:
        return json.loads(raw.decode("utf-8", errors="replace")), status
    except Exception:
        return None, status


def http_get_text(url: str, timeout: float = 8.0, token: str = "") -> Optional[str]:
    raw, status = http_get_bytes(url, timeout=timeout, token=token, accept="text/plain,*/*")
    if not raw or status >= 400:
        return None
    return raw.decode("utf-8", errors="replace")


def normalize_github_repo(raw: str) -> Tuple[Optional[Dict[str, str]], Optional[str]]:
    """
    Parse any GitHub URL / owner/repo shorthand into canonical fields.
    Accepts:
      - https://github.com/owner/repo
      - https://github.com/owner/repo.git
      - https://github.com/owner/repo/tree/branch/optional/subpath
      - https://github.com/owner/repo/blob/branch/optional/subpath
      - github.com/owner/repo
      - git@github.com:owner/repo.git
      - gh/owner/repo
      - owner/repo
    Returns (dict, None) or (None, error_message).
    """
    if not raw or not isinstance(raw, str):
        return None, "Repository string is empty."
    text = raw.strip().strip('"').strip("'")
    if not text:
        return None, "Repository string is empty."

    if text.startswith("gh/") and text.count("/") >= 2:
        text = text[3:]

    # git@github.com:owner/repo.git
    m_ssh = re.match(r"^git@github\.com:([^/]+)/([^/\s#?]+?)(?:\.git)?/?$", text, re.IGNORECASE)
    if m_ssh:
        owner, repo = m_ssh.group(1), m_ssh.group(2)
        slug = f"{owner}/{repo}"
        return {
            "owner": owner,
            "repo": repo,
            "slug": slug,
            "canon": slug.lower(),
            "branch": "",
            "subpath": "",
            "repo_url": f"https://github.com/{slug}",
        }, None

    # Strip URL scheme / host if it looks like a URL
    branch = ""
    subpath = ""
    if "://" in text or text.lower().startswith("github.com/"):
        cleaned = re.sub(r"^https?://", "", text, flags=re.IGNORECASE)
        if not cleaned.lower().startswith("github.com/"):
            return None, "Only GitHub repositories (github.com/owner/repo or owner/repo) are supported."
        path = cleaned[len("github.com/") :].split("#", 1)[0].split("?", 1)[0].strip("/")
    else:
        path = text.split("#", 1)[0].split("?", 1)[0].strip("/")

    parts = [p for p in path.split("/") if p]
    if len(parts) < 2:
        return None, f"Invalid GitHub repository '{raw}'. Expected 'owner/repo' or 'https://github.com/owner/repo'."

    owner = parts[0]
    repo = re.sub(r"\.git$", "", parts[1], flags=re.IGNORECASE)
    if not re.match(r"^[A-Za-z0-9_.\-]+$", owner) or not re.match(r"^[A-Za-z0-9_.\-]+$", repo):
        return None, f"Invalid GitHub owner/repository characters in '{raw}'."
    if owner in (".", "..") or repo in (".", ".."):
        return None, f"Invalid GitHub repository '{raw}'."

    if len(parts) >= 4 and parts[2] in ("tree", "blob"):
        branch = parts[3]
        subpath = "/".join(parts[4:])
    elif len(parts) > 2:
        # e.g. owner/repo/skills/foo
        subpath = "/".join(parts[2:])

    slug = f"{owner}/{repo}"
    return {
        "owner": owner,
        "repo": repo,
        "slug": slug,
        "canon": slug.lower(),
        "branch": branch,
        "subpath": subpath.strip("/"),
        "repo_url": f"https://github.com/{slug}",
    }, None


def extract_github_owner(raw: str) -> Optional[str]:
    """
    If raw is a GitHub organization or user URL (e.g. 'https://github.com/cloudflare'),
    return the owner/org handle ('cloudflare'); otherwise return None.
    """
    if not raw or not isinstance(raw, str):
        return None
    text = raw.strip().strip('"').strip("'").rstrip("/")
    cleaned = re.sub(r"^https?://", "", text, flags=re.IGNORECASE)
    if not cleaned.lower().startswith("github.com/"):
        return None
    rest = cleaned[len("github.com/") :].split("#", 1)[0].split("?", 1)[0].strip("/")
    parts = [p for p in rest.split("/") if p]
    if len(parts) == 1 and re.match(r"^[A-Za-z0-9_\-]+$", parts[0]):
        if parts[0].lower() not in ("orgs", "users", "settings", "topics", "search", "explore", "marketplace"):
            return parts[0]
    if len(parts) == 2 and parts[0].lower() in ("orgs", "users") and re.match(r"^[A-Za-z0-9_\-]+$", parts[1]):
        return parts[1]
    return None


def _git_repo_exists(slug: str) -> bool:
    git_bin = shutil.which("git")
    if not git_bin:
        return False
    env = os.environ.copy()
    env["GIT_TERMINAL_PROMPT"] = "0"
    try:
        res = subprocess.run(
            [git_bin, "ls-remote", f"https://github.com/{slug}.git", "HEAD"],
            capture_output=True,
            encoding="utf-8",
            errors="replace",
            timeout=6,
            env=env,
            stdin=subprocess.DEVNULL,
        )
        return res.returncode == 0 and bool((res.stdout or "").strip())
    except Exception:
        return False


def resolve_github_org_repos(owner: str, config_dir: str, mode: str = "all") -> Tuple[List[str], Optional[str]]:
    """
    Resolve a GitHub company/org/user handle (from e.g. https://github.com/cloudflare)
    to its relevant skills and/or MCP repositories.
    """
    token = get_github_token(config_dir)
    found: List[str] = []
    seen = set()

    def _add(slug: str):
        c = slug.lower()
        if c not in seen:
            seen.add(c)
            found.append(slug)

    # 1. Try GitHub API user/org repos list
    for ep in (
        f"https://api.github.com/orgs/{urllib.parse.quote(owner)}/repos?per_page=30&sort=pushed",
        f"https://api.github.com/users/{urllib.parse.quote(owner)}/repos?per_page=30&sort=pushed",
    ):
        data, st = http_get_json_status(ep, timeout=5.0, token=token)
        if isinstance(data, list) and st < 400:
            scored: List[Tuple[int, str]] = []
            for r in data:
                if not isinstance(r, dict) or r.get("archived"):
                    continue
                fn = r.get("full_name") or ""
                rname = (r.get("name") or "").lower()
                rdesc = (r.get("description") or "").lower()
                topics = " ".join(r.get("topics") or []).lower()
                hay = f"{rname} {rdesc} {topics}"
                score = 0
                if mode in ("skills", "all"):
                    if rname in ("skills", "agent-skills", "claude-skills"):
                        score += 100
                    elif "skill" in hay:
                        score += 30
                if mode in ("mcp", "all"):
                    if rname in ("servers", "mcp", "mcp-servers") or rname.startswith("mcp-server") or rname.endswith("-mcp"):
                        score += 90
                    elif "mcp" in hay or "modelcontextprotocol" in hay:
                        score += 25
                if score > 0 and fn:
                    scored.append((score, fn))
            scored.sort(key=lambda x: (-x[0], x[1].lower()))
            for _, fn in scored[:6]:
                _add(fn)
            if found:
                return found, None
            break

    # 2. Zero-rate-limit parallel git ls-remote probe on standard org repo names
    candidates: List[str] = []
    low = owner.lower()
    if mode in ("skills", "all"):
        candidates.extend(["skills", "agent-skills", "claude-skills"])
    if mode in ("mcp", "all"):
        candidates.extend(["servers", "mcp", "mcp-servers", f"mcp-server-{low}", f"{low}-mcp"])

    slugs = [f"{owner}/{c}" for c in candidates]
    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as ex:
        results = list(ex.map(_git_repo_exists, slugs))
    for slug, ok in zip(slugs, results):
        if ok:
            _add(slug)

    if not found:
        return [], f"No skills or MCP repositories found under GitHub organization '{owner}'."
    return found, None


def looks_like_github_input(raw: str) -> bool:
    if not raw or not isinstance(raw, str):
        return False
    t = raw.strip()
    if "github.com/" in t.lower() or t.lower().startswith("git@github.com:") or t.startswith("gh/"):
        return True
    if not t.startswith("@") and "://" not in t and t.count("/") == 1:
        info, _ = normalize_github_repo(t)
        return info is not None
    return False


def dedupe_custom_repos(custom_repos: Any) -> Tuple[List[str], int]:
    """
    Canonicalize and deduplicate custom_repos list (case-insensitive owner/repo).
    Removes invalid entries lacking owner/repo (e.g. bare 'cloudflare') and duplicate variants.
    Returns (cleaned_list, removed_count).
    """
    if not isinstance(custom_repos, list):
        return [], 0
    seen = set()
    cleaned: List[str] = []
    removed = 0
    for item in custom_repos:
        info, _ = normalize_github_repo(str(item or ""))
        if not info:
            removed += 1
            continue
        canon = info["canon"]
        if canon in seen:
            removed += 1
            continue
        seen.add(canon)
        # Preserve subpath only when explicitly registered for a subfolder; otherwise clean owner/repo
        val = f"{info['slug']}/tree/{info['branch'] or 'main'}/{info['subpath']}" if info["subpath"] else info["slug"]
        cleaned.append(val)
    return cleaned, removed


def _load_json(path: str, default: Any) -> Any:
    if not os.path.exists(path):
        return default
    try:
        with open(path, "r", encoding="utf-8-sig") as f:
            return json.load(f)
    except Exception:
        return default


def _save_json(path: str, data: Any) -> None:
    try:
        with open(path, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2)
    except Exception:
        pass


def check_and_record_flip_flop(config_dir: str, canon_key: str, kind: str = "source", action: str = "add") -> Optional[str]:
    """
    Break flip-flop / rapid duplicate import loops (e.g. double-submit or rapid re-import).
    Returns a friendly reason string if blocked by flip-flop guard, or None if allowed.
    """
    guard_path = os.path.join(config_dir, GUARD_FILENAME)
    now = time.time()
    data = _load_json(guard_path, {})
    if not isinstance(data, dict):
        data = {}

    # Prune old entries
    fresh = {k: v for k, v in data.items() if isinstance(v, dict) and (now - float(v.get("ts", 0))) < 30.0}
    key = f"{kind}:{canon_key.lower()}"
    prev = fresh.get(key)
    if prev:
        elapsed = now - float(prev.get("ts", 0))
        prev_action = prev.get("action", "")
        if elapsed < FLIP_FLOP_WINDOW_SECONDS:
            if prev_action == action:
                return f"Duplicate import suppressed (already submitted {elapsed:.1f}s ago)."
            return f"Flip-flop import blocked (rapid {prev_action}->{action} toggle within {elapsed:.1f}s)."

    fresh[key] = {"ts": now, "action": action}
    _save_json(guard_path, fresh)
    return None


def invalidate_repo_cache(config_dir: str, repo_canon: Optional[str] = None) -> None:
    cache_path = os.path.join(config_dir, CACHE_FILENAME)
    if not os.path.exists(cache_path):
        return
    if not repo_canon:
        try:
            os.remove(cache_path)
        except Exception:
            pass
        return
    cache = _load_json(cache_path, {})
    if isinstance(cache, dict) and repo_canon.lower() in cache:
        del cache[repo_canon.lower()]
        _save_json(cache_path, cache)


def _fetch_tree_via_zipball(slug: str, branch_hint: str, token: str = "") -> Optional[Tuple[str, List[Dict[str, Any]], Dict[str, bytes]]]:
    """
    Rate-limit-free fallback via GitHub codeload zipball when GitHub REST API is unavailable or 403.
    Returns (branch, tree_entries, inline_file_bytes_map) or None.
    """
    branches = [b for b in [branch_hint, "main", "master"] if b]
    seen_b = set()
    for br in branches:
        if br in seen_b:
            continue
        seen_b.add(br)
        url = f"https://codeload.github.com/{slug}/zip/refs/heads/{urllib.parse.quote(br)}"
        raw, status = http_get_bytes(url, timeout=18.0, token=token)
        if not raw or status >= 400:
            continue
        try:
            zf = zipfile.ZipFile(io.BytesIO(raw))
            entries: List[Dict[str, Any]] = []
            blobs: Dict[str, bytes] = {}
            for zi in zf.infolist():
                if zi.is_dir():
                    continue
                parts = zi.filename.split("/", 1)
                if len(parts) < 2 or not parts[1]:
                    continue
                rel = parts[1]
                entries.append({"path": rel, "type": "blob", "size": zi.file_size})
                if zi.file_size <= 250000:
                    _, ext = os.path.splitext(rel.lower())
                    base = os.path.basename(rel).lower()
                    if ext in SKILL_IMPORTANT_EXTS or base in ("package.json", "pyproject.toml", "readme.md", "skill.md"):
                        try:
                            blobs[rel] = zf.read(zi.filename)
                        except Exception:
                            pass
            return br, entries, blobs
        except Exception:
            continue
    return None


def _fetch_tree_via_git(slug: str, branch_hint: str) -> Optional[Tuple[str, List[Dict[str, Any]]]]:
    git_bin = shutil.which("git")
    if not git_bin:
        return None
    tmp_dir = tempfile.mkdtemp(prefix="lxl_git_scan_")
    env = os.environ.copy()
    env["GIT_TERMINAL_PROMPT"] = "0"
    try:
        cmd = [git_bin, "clone", "--depth", "1", "--filter=blob:none", "--no-checkout"]
        if branch_hint:
            cmd.extend(["--branch", branch_hint])
        cmd.extend([f"https://github.com/{slug}.git", tmp_dir])
        res = subprocess.run(cmd, capture_output=True, encoding="utf-8", errors="replace", timeout=25, env=env, stdin=subprocess.DEVNULL)
        if res.returncode != 0:
            return None
        br_res = subprocess.run([git_bin, "-C", tmp_dir, "rev-parse", "--abbrev-ref", "HEAD"], capture_output=True, encoding="utf-8", errors="replace", timeout=5, env=env, stdin=subprocess.DEVNULL)
        branch = (br_res.stdout or "").strip() or branch_hint or "main"
        # Use -z (NUL-delimited) without -l so git never fetches blobs or mangles UTF-8 paths
        ls_res = subprocess.run([git_bin, "-C", tmp_dir, "ls-tree", "-r", "-z", "HEAD"], capture_output=True, encoding="utf-8", errors="replace", timeout=15, env=env, stdin=subprocess.DEVNULL)
        if ls_res.returncode != 0:
            return None
        entries: List[Dict[str, Any]] = []
        for rec in ls_res.stdout.split("\0"):
            if not rec:
                continue
            m = re.match(r"^\S+\s+blob\s+\S+\t(.+)$", rec)
            if m:
                entries.append({"path": m.group(1), "type": "blob", "size": 0})
        return branch, entries
    except Exception:
        return None
    finally:
        shutil.rmtree(tmp_dir, ignore_errors=True)


def _git_fetch_files_batch(slug: str, branch_hint: str, repo_paths: List[str]) -> Dict[str, bytes]:
    """
    Fetch a batch of specific repo files via single shallow git sparse-checkout (no raw.githubusercontent.com dependency).
    """
    git_bin = shutil.which("git")
    clean_paths = [p.strip("/") for p in repo_paths if p and p.strip("/")]
    if not git_bin or not clean_paths:
        return {}
    tmp_dir = tempfile.mkdtemp(prefix="lxl_git_batch_")
    env = os.environ.copy()
    env["GIT_TERMINAL_PROMPT"] = "0"
    out: Dict[str, bytes] = {}
    try:
        cmd = [git_bin, "clone", "--depth", "1", "--filter=blob:none", "--no-checkout"]
        if branch_hint:
            cmd.extend(["--branch", branch_hint])
        cmd.extend([f"https://github.com/{slug}.git", tmp_dir])
        res = subprocess.run(cmd, capture_output=True, encoding="utf-8", errors="replace", timeout=25, env=env, stdin=subprocess.DEVNULL)
        if res.returncode != 0:
            return {}
        subprocess.run([git_bin, "-C", tmp_dir, "sparse-checkout", "init", "--no-cone"], capture_output=True, encoding="utf-8", errors="replace", timeout=10, env=env, stdin=subprocess.DEVNULL)
        patterns = ["/" + p for p in clean_paths]
        for idx in range(0, len(patterns), 100):
            flag_cmd = "set" if idx == 0 else "add"
            subprocess.run([git_bin, "-C", tmp_dir, "sparse-checkout", flag_cmd] + patterns[idx : idx + 100], capture_output=True, encoding="utf-8", errors="replace", timeout=15, env=env, stdin=subprocess.DEVNULL)
        co = subprocess.run([git_bin, "-C", tmp_dir, "checkout"], capture_output=True, encoding="utf-8", errors="replace", timeout=20, env=env, stdin=subprocess.DEVNULL)
        if co.returncode != 0:
            return {}
        for rel in clean_paths:
            full = os.path.join(tmp_dir, rel.replace("/", os.sep))
            if os.path.isfile(full):
                try:
                    with open(full, "rb") as f:
                        out[rel] = f.read()
                except Exception:
                    pass
        return out
    except Exception:
        return {}
    finally:
        shutil.rmtree(tmp_dir, ignore_errors=True)


def _git_checkout_dir(slug: str, branch_hint: str, subdir: str) -> Dict[str, bytes]:
    """
    Fetch an entire directory (all .md + subfolder scripts/assets) reliably via git sparse-checkout.
    Returns {repo_rel_path: bytes}.
    """
    git_bin = shutil.which("git")
    if not git_bin:
        return {}
    tmp_dir = tempfile.mkdtemp(prefix="lxl_git_dir_")
    env = os.environ.copy()
    env["GIT_TERMINAL_PROMPT"] = "0"
    out: Dict[str, bytes] = {}
    clean_sub = (subdir or "").strip("/")
    try:
        cmd = [git_bin, "clone", "--depth", "1", "--filter=blob:none"]
        if clean_sub:
            cmd.append("--sparse")
        if branch_hint:
            cmd.extend(["--branch", branch_hint])
        cmd.extend([f"https://github.com/{slug}.git", tmp_dir])
        res = subprocess.run(cmd, capture_output=True, encoding="utf-8", errors="replace", timeout=25, env=env, stdin=subprocess.DEVNULL)
        if res.returncode != 0:
            return {}
        if clean_sub:
            sp = subprocess.run([git_bin, "-C", tmp_dir, "sparse-checkout", "set", clean_sub], capture_output=True, encoding="utf-8", errors="replace", timeout=20, env=env, stdin=subprocess.DEVNULL)
            if sp.returncode != 0:
                return {}
        scan_root = os.path.join(tmp_dir, clean_sub.replace("/", os.sep)) if clean_sub else tmp_dir
        if not os.path.isdir(scan_root):
            return {}
        for dp, dns, fns in os.walk(scan_root):
            dns[:] = [d for d in dns if d not in SKIP_DIRS]
            for fn in fns:
                full = os.path.join(dp, fn)
                rel_repo = os.path.relpath(full, tmp_dir).replace(os.sep, "/")
                if _is_skill_file_path(rel_repo) and os.path.getsize(full) <= 300000:
                    try:
                        with open(full, "rb") as f:
                            out[rel_repo] = f.read()
                    except Exception:
                        pass
        return out
    except Exception:
        return {}
    finally:
        shutil.rmtree(tmp_dir, ignore_errors=True)


def fetch_repo_snapshot(repo_info: Dict[str, str], config_dir: str, force_refresh: bool = False) -> Tuple[Optional[Dict[str, Any]], Optional[str]]:
    """
    Fetch or load cached metadata + recursive tree for a GitHub repo.
    Falls back seamlessly from GitHub REST API -> git treeless clone -> codeload zipball.
    """
    cache_path = os.path.join(config_dir, CACHE_FILENAME)
    cache = _load_json(cache_path, {})
    if not isinstance(cache, dict):
        cache = {}

    canon = repo_info["canon"]
    slug = repo_info["slug"]
    now = time.time()

    if not force_refresh and canon in cache:
        entry = cache[canon]
        if isinstance(entry, dict) and (now - float(entry.get("ts", 0))) < CACHE_TTL_SECONDS and entry.get("tree"):
            return entry, None

    token = get_github_token(config_dir)
    branch = repo_info.get("branch") or ""
    stars = 0
    repo_desc = ""
    owner_login = repo_info["owner"]

    meta, meta_status = http_get_json_status(f"https://api.github.com/repos/{slug}", timeout=7.0, token=token)
    if isinstance(meta, dict):
        if not branch:
            branch = meta.get("default_branch") or "main"
        stars = int(meta.get("stargazers_count") or 0)
        repo_desc = (meta.get("description") or "").strip()
        if isinstance(meta.get("owner"), dict) and meta["owner"].get("login"):
            owner_login = meta["owner"]["login"]
    elif meta_status == 404:
        return None, f"GitHub repository '{slug}' was not found (404)."

    tree_entries: List[Dict[str, Any]] = []
    inline_blobs: Dict[str, bytes] = {}
    used_branch = branch or "main"

    if meta_status != 403:
        tree_url = f"https://api.github.com/repos/{slug}/git/trees/{urllib.parse.quote(used_branch)}?recursive=1"
        tree_data, tree_status = http_get_json_status(tree_url, timeout=10.0, token=token)
        if isinstance(tree_data, dict) and isinstance(tree_data.get("tree"), list):
            tree_entries = [
                {"path": it["path"], "type": it.get("type", "blob"), "size": int(it.get("size") or 0)}
                for it in tree_data["tree"]
                if it.get("type") == "blob" and it.get("path")
            ]
        elif not branch and tree_status == 404:
            for alt_br in ("master", "main"):
                alt_data, _ = http_get_json_status(f"https://api.github.com/repos/{slug}/git/trees/{alt_br}?recursive=1", timeout=8.0, token=token)
                if isinstance(alt_data, dict) and isinstance(alt_data.get("tree"), list):
                    used_branch = alt_br
                    tree_entries = [
                        {"path": it["path"], "type": it.get("type", "blob"), "size": int(it.get("size") or 0)}
                        for it in alt_data["tree"]
                        if it.get("type") == "blob" and it.get("path")
                    ]
                    break

    if not tree_entries:
        git_res = _fetch_tree_via_git(slug, branch)
        if git_res:
            used_branch, tree_entries = git_res

    if not tree_entries:
        zip_res = _fetch_tree_via_zipball(slug, branch, token=token)
        if zip_res:
            used_branch, tree_entries, inline_blobs = zip_res

    if not tree_entries:
        # Stale cache fallback if network is offline
        if canon in cache and isinstance(cache[canon], dict) and cache[canon].get("tree"):
            return cache[canon], None
        return None, f"Could not inspect repository tree for github.com/{slug}."

    snapshot = {
        "ts": now,
        "slug": slug,
        "canon": canon,
        "owner": owner_login,
        "branch": used_branch,
        "stars": stars,
        "description": repo_desc,
        "tree": tree_entries,
    }
    cache[canon] = snapshot
    _save_json(cache_path, cache)
    if inline_blobs:
        snapshot = dict(snapshot)
        snapshot["_inline_blobs"] = inline_blobs
    return snapshot, None


def _raw_url(slug: str, branch: str, path: str) -> str:
    quoted_path = "/".join(urllib.parse.quote(seg) for seg in path.split("/"))
    return f"https://raw.githubusercontent.com/{slug}/{urllib.parse.quote(branch)}/{quoted_path}"


def _read_snapshot_text(snapshot: Dict[str, Any], path: str, token: str = "") -> Optional[str]:
    blobs = snapshot.get("_inline_blobs")
    if isinstance(blobs, dict) and path in blobs:
        return blobs[path].decode("utf-8", errors="replace")
    return http_get_text(_raw_url(snapshot["slug"], snapshot["branch"], path), timeout=6.0, token=token)


def parse_frontmatter(md_text: str) -> Tuple[Dict[str, Any], str]:
    """Parse lightweight YAML-like frontmatter without external dependencies."""
    if not md_text:
        return {}, ""
    clean = md_text.lstrip("\ufeff")
    m = re.match(r"^---\s*\r?\n(.*?)\r?\n---\s*(?:\r?\n|$)(.*)$", clean, flags=re.DOTALL)
    if not m:
        return {}, clean
    raw_fm, body = m.group(1), m.group(2)
    meta: Dict[str, Any] = {}
    cur_key = None
    for line in raw_fm.splitlines():
        if not line.strip() or line.strip().startswith("#"):
            continue
        km = re.match(r"^([A-Za-z0-9_\-]+)\s*:\s*(.*)$", line)
        if km:
            cur_key = km.group(1).strip().lower()
            val = km.group(2).strip()
            if val in ("|", ">", "|-", ">-"):
                meta[cur_key] = ""
            elif val.startswith("[") and val.endswith("]"):
                items = [x.strip().strip('"').strip("'") for x in val[1:-1].split(",") if x.strip()]
                meta[cur_key] = items
            else:
                meta[cur_key] = val.strip('"').strip("'")
        elif cur_key and (line.startswith("  ") or line.startswith("\t")):
            sline = line.strip()
            if sline.startswith("- "):
                existing = meta.get(cur_key)
                if not isinstance(existing, list):
                    existing = [] if not existing else [existing]
                existing.append(sline[2:].strip().strip('"').strip("'"))
                meta[cur_key] = existing
            else:
                prev = meta.get(cur_key, "")
                if isinstance(prev, str):
                    meta[cur_key] = (prev + "\n" + sline).strip()
    return meta, body.strip()


def _detect_domain(title: str, desc: str) -> str:
    hay = f"{title} {desc}".lower()
    if any(k in hay for k in ("db", "sql", "postgres", "sqlite", "vector", "memory", "graph", "database", "d1", "r2", "kv", "analytics")):
        return "Data & AI"
    if any(k in hay for k in ("browser", "playwright", "puppeteer", "ui", "design", "css", "figma", "frontend", "react", "canvas")):
        return "Design & UI"
    if any(k in hay for k in ("doc", "fetch", "scrape", "search", "markdown", "pdf", "wiki", "docx", "writing")):
        return "Writing & Docs"
    if any(k in hay for k in ("cloud", "cloudflare", "workers", "docker", "k8s", "aws", "slack", "deploy", "ci", "cd", "terraform", "devops")):
        return "DevOps & Cloud"
    if any(k in hay for k in ("test", "bench", "util", "mock", "lint", "security", "audit")):
        return "Testing & Utilities"
    return "Coding & Dev"


def _humanize_slug(name: str) -> str:
    return re.sub(r"[-_]+", " ", name).strip().title() or name


def _safe_skill_id(raw_id: str) -> str:
    s = re.sub(r"[^a-z0-9_\-]+", "-", (raw_id or "").lower()).strip("-")
    return s or "custom-skill"


def _is_skill_file_path(path: str) -> bool:
    parts = path.split("/")
    if any(p in SKIP_DIRS for p in parts[:-1]):
        return False
    _, ext = os.path.splitext(parts[-1].lower())
    return ext in SKILL_IMPORTANT_EXTS


def _find_skill_roots(tree: List[Dict[str, Any]], subpath_filter: str = "") -> List[Tuple[str, str]]:
    """
    Find (skill_root_dir, primary_md_path) pairs inside a repo tree.
    Prioritizes SKILL.md inside skills/, .claude/skills/, .agents/skills/, .github/skills/,
    plugins/*/skills/, then other SKILL.md folders, then markdown fallback inside skills/.
    """
    blobs = [b for b in tree if b.get("path")]
    if subpath_filter:
        prefix = subpath_filter.strip("/") + "/"
        blobs = [b for b in blobs if b["path"].startswith(prefix) or b["path"] == subpath_filter.strip("/")]

    skill_md_hits: List[Tuple[str, str]] = []
    seen_roots = set()

    for b in blobs:
        p = b["path"]
        parts = p.split("/")
        if any(seg in SKIP_DIRS for seg in parts[:-1]):
            continue
        if parts[-1].lower() == "skill.md":
            root = "/".join(parts[:-1])
            if root not in seen_roots:
                seen_roots.add(root)
                skill_md_hits.append((root, p))

    # Prefer entries under a skills/ directory if present alongside stray SKILL.md files, unless stray is outside
    if skill_md_hits:
        skill_md_hits.sort(
            key=lambda item: (
                0 if re.search(r"(^|/)skills(/|$)", item[0], re.IGNORECASE) else 1,
                item[0].count("/"),
                item[0].lower(),
            )
        )
        return skill_md_hits

    # Fallback when repo has a skills/ (or .claude/skills/ etc.) folder using *.md without SKILL.md
    dir_md_map: Dict[str, List[str]] = {}
    root_md_hits: List[Tuple[str, str]] = []
    for b in blobs:
        p = b["path"]
        parts = p.split("/")
        if any(seg in SKIP_DIRS for seg in parts[:-1]):
            continue
        m_idx = None
        for idx, seg in enumerate(parts[:-1]):
            if seg.lower() == "skills":
                m_idx = idx
                break
        if m_idx is None:
            continue
        if not p.lower().endswith(".md"):
            continue
        rel_after = parts[m_idx + 1 :]
        if len(rel_after) == 1:
            fname = rel_after[0]
            if fname.lower() not in ("readme.md", "contributing.md", "changelog.md"):
                root_dir = "/".join(parts[:-1])
                root_md_hits.append((f"{root_dir}/{os.path.splitext(fname)[0]}", p))
        elif len(rel_after) >= 2:
            skill_dir = "/".join(parts[: m_idx + 2])
            dir_md_map.setdefault(skill_dir, []).append(p)

    results: List[Tuple[str, str]] = []
    for sdir, mds in sorted(dir_md_map.items()):
        mds.sort(key=lambda mp: (0 if mp.lower().endswith("/readme.md") else (1 if mp.count("/") == sdir.count("/") + 1 else 2), mp))
        results.append((sdir, mds[0]))
    results.extend(sorted(root_md_hits))
    return results


def discover_repo_skills(
    repo_info: Dict[str, str],
    config_dir: str,
    force_refresh: bool = False,
    snapshot: Optional[Dict[str, Any]] = None,
) -> Tuple[List[Dict[str, Any]], Optional[str]]:
    if snapshot is None:
        snapshot, err = fetch_repo_snapshot(repo_info, config_dir, force_refresh=force_refresh)
        if not snapshot:
            return [], err

    tree = snapshot.get("tree") or []
    token = get_github_token(config_dir)
    cache_path = os.path.join(config_dir, CACHE_FILENAME)
    cache = _load_json(cache_path, {})
    canon = snapshot["canon"]
    subpath = repo_info.get("subpath") or ""

    if not force_refresh and not subpath and canon in cache and isinstance(cache[canon].get("skills"), list):
        cached_skills = cache[canon]["skills"]
        if cached_skills and all("skill_files" in s for s in cached_skills):
            return cached_skills, None

    roots = _find_skill_roots(tree, subpath_filter=subpath)
    if not roots:
        return [], f"No skills folder or SKILL.md found in github.com/{snapshot['slug']}."

    # Cap parallel metadata fetches sensibly for huge repos
    roots = roots[:200]
    blob_index = [b for b in tree if b.get("path") and int(b.get("size") or 0) <= 300000]

    # Collect per-skill files (all .md + important files inside skill_root subfolders)
    skill_specs: List[Dict[str, Any]] = []
    for skill_root, primary_md in roots:
        if primary_md.startswith(skill_root + "/") or skill_root == "":
            prefix = (skill_root + "/") if skill_root else ""
            subfiles = []
            for b in blob_index:
                bp = b["path"]
                if (not prefix or bp.startswith(prefix)) and _is_skill_file_path(bp):
                    rel_p = bp[len(prefix) :] if prefix else bp
                    subfiles.append({"path": rel_p, "repo_path": bp, "size": int(b.get("size") or 0)})
        else:
            # Single-file markdown skill under skills/<name>.md
            subfiles = [{"path": os.path.basename(primary_md), "repo_path": primary_md, "size": 0}]

        # Order SKILL.md first, then .md files, then scripts/others
        subfiles.sort(
            key=lambda sf: (
                0 if sf["path"].lower() == "skill.md" else (1 if sf["path"].lower().endswith(".md") else 2),
                sf["path"].lower(),
            )
        )
        skill_specs.append({
            "skill_root": skill_root,
            "primary_md": primary_md,
            "subfiles": subfiles[:100],
        })

    # Pre-fetch primary SKILL.md texts via single fast git sparse-checkout batch when not already cached inline
    blobs_map = dict(snapshot.get("_inline_blobs") or {})
    missing_mds = [spec["primary_md"] for spec in skill_specs if spec["primary_md"] not in blobs_map]
    if missing_mds:
        git_blobs = _git_fetch_files_batch(snapshot["slug"], snapshot.get("branch") or "", missing_mds)
        if git_blobs:
            blobs_map.update(git_blobs)
            snapshot = dict(snapshot)
            snapshot["_inline_blobs"] = blobs_map

    def _fetch_md_spec(spec: Dict[str, Any]) -> Tuple[Dict[str, Any], Optional[str]]:
        return spec, _read_snapshot_text(snapshot, spec["primary_md"], token=token)

    fetched: List[Tuple[Dict[str, Any], Optional[str]]] = []
    still_missing = [spec for spec in skill_specs if spec["primary_md"] not in blobs_map]
    if not still_missing:
        fetched = [(spec, (blobs_map.get(spec["primary_md"]) or b"").decode("utf-8", errors="replace")) for spec in skill_specs]
    elif len(skill_specs) == 1:
        fetched = [_fetch_md_spec(skill_specs[0])]
    else:
        with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:
            fetched = list(ex.map(_fetch_md_spec, skill_specs))

    cards: List[Dict[str, Any]] = []
    seen_ids = set()
    for spec, md_raw in fetched:
        skill_root = spec["skill_root"]
        primary_md = spec["primary_md"]
        folder_name = skill_root.split("/")[-1] if skill_root else snapshot["slug"].split("/")[-1]
        fm, body = parse_frontmatter(md_raw or "")

        raw_name = str(fm.get("name") or folder_name or "skill").strip()
        sid = _safe_skill_id(raw_name)
        if sid in seen_ids:
            repo_part = _safe_skill_id(snapshot["slug"].split("/")[-1])
            sid = _safe_skill_id(f"{repo_part}-{sid}")
        while sid in seen_ids:
            sid = f"{sid}-2"
        seen_ids.add(sid)

        title = _humanize_slug(raw_name) if "-" in raw_name or "_" in raw_name else raw_name
        desc = str(fm.get("description") or "").strip()
        if not desc and body:
            for line in body.splitlines():
                s = line.strip()
                if s and not s.startswith("#") and not s.startswith("```") and len(s) > 15:
                    desc = s[:240]
                    break
        if not desc:
            desc = f"Agent skill from github.com/{snapshot['slug']} ({skill_root or 'root'})"

        extra_md_count = sum(1 for sf in spec["subfiles"] if sf["path"].lower().endswith(".md") and sf["repo_path"] != primary_md)
        extra_other_count = len(spec["subfiles"]) - 1 - extra_md_count
        if extra_md_count > 0 or extra_other_count > 0:
            bundle_note = f" [{1 + extra_md_count} md, {extra_other_count} files]"
            if len(desc) + len(bundle_note) < 260 and bundle_note not in desc:
                desc = desc.rstrip(".") + "." + bundle_note

        author = str(fm.get("author") or snapshot.get("owner") or repo_info["owner"]).strip()
        domain = str(fm.get("domain") or fm.get("category") or "").strip() or _detect_domain(title, desc)
        tree_url = f"https://github.com/{snapshot['slug']}/tree/{snapshot['branch']}/{skill_root}" if skill_root else f"https://github.com/{snapshot['slug']}"

        cards.append({
            "id": sid,
            "name": raw_name,
            "title": title,
            "description": desc,
            "domain": domain,
            "source": "github",
            "source_label": f"GitHub ({snapshot['slug']})",
            "author": author,
            "repo_slug": snapshot["slug"],
            "repo_canon": canon,
            "branch": snapshot["branch"],
            "skill_root": skill_root,
            "skill_md_path": primary_md,
            "skill_files": spec["subfiles"],
            "repo_url": tree_url,
            "stars": snapshot.get("stars") or 0,
            "verified": False,
            "system_prompt": body or f"# {title}\n{desc}",
        })

    if not subpath and isinstance(cache.get(canon), dict):
        cache[canon]["skills"] = cards
        _save_json(cache_path, cache)

    return cards, None


def _skill_canon_key(skill_obj: Dict[str, Any]) -> str:
    repo_url = (skill_obj.get("repo_url") or "").strip().lower().rstrip("/")
    skill_root = (skill_obj.get("skill_root") or "").strip().lower().strip("/")
    repo_canon = (skill_obj.get("repo_canon") or "").strip().lower()
    if repo_canon and skill_root:
        return f"gh:{repo_canon}:{skill_root}"
    if repo_url:
        return f"url:{repo_url}"
    return f"id:{str(skill_obj.get('id') or '').strip().lower()}"


def dedupe_skills_list(skills: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    seen_ids = set()
    seen_keys = set()
    out: List[Dict[str, Any]] = []
    for s in skills:
        if not isinstance(s, dict):
            continue
        sid = str(s.get("id") or "").strip().lower()
        skey = _skill_canon_key(s)
        if sid and sid in seen_ids:
            continue
        if skey and skey in seen_keys:
            continue
        if sid:
            seen_ids.add(sid)
        if skey:
            seen_keys.add(skey)
        out.append(s)
    return out


def install_skill_bundle(skill_obj: Dict[str, Any], config_dir: str) -> Tuple[Dict[str, Any], List[str]]:
    """
    Download SKILL.md plus all .md and important supporting files from subfolders inside the skill's folder
    into scripts/installed_skills/<safe_id>/, enrich system_prompt, and return updated skill_obj + file paths.
    """
    updated = dict(skill_obj)
    repo_url = (updated.get("repo_url") or "").strip()
    token = get_github_token(config_dir)

    repo_slug = updated.get("repo_slug") or ""
    branch = updated.get("branch") or ""
    skill_root = updated.get("skill_root")
    primary_md = updated.get("skill_md_path") or ""
    skill_files = updated.get("skill_files")

    # Resolve files from GitHub repo if skill_files aren't populated yet
    if (not skill_files or not isinstance(skill_files, list)) and repo_url and "github.com" in repo_url.lower():
        info, _ = normalize_github_repo(repo_url)
        if info:
            repo_slug = info["slug"]
            branch = branch or info.get("branch") or ""
            discovered, _ = discover_repo_skills(info, config_dir, force_refresh=False)
            if discovered:
                chosen = None
                req_id = _safe_skill_id(updated.get("id") or "")
                for d in discovered:
                    if d["id"] == req_id or (info.get("subpath") and d.get("skill_root", "").lower() == info["subpath"].lower()):
                        chosen = d
                        break
                if chosen is None and len(discovered) == 1:
                    chosen = discovered[0]
                if chosen:
                    for k, v in chosen.items():
                        if not updated.get(k) or k in ("skill_files", "skill_md_path", "skill_root", "branch", "repo_slug", "repo_canon"):
                            updated[k] = v
                    repo_slug = updated.get("repo_slug") or repo_slug
                    branch = updated.get("branch") or branch
                    skill_root = updated.get("skill_root")
                    primary_md = updated.get("skill_md_path") or primary_md
                    skill_files = updated.get("skill_files")

    # Determine safe skill id
    if not updated.get("id") or str(updated.get("id")).startswith("custom_"):
        if updated.get("name"):
            updated["id"] = _safe_skill_id(updated["name"])
        elif updated.get("title"):
            updated["id"] = _safe_skill_id(updated["title"])
    safe_id = _safe_skill_id(updated.get("id") or "custom-skill")
    updated["id"] = safe_id

    installed_paths: List[str] = []
    bundle_dir = os.path.join(config_dir, "installed_skills", safe_id)

    if repo_slug and skill_files and isinstance(skill_files, list):
        use_branch = branch or "main"
        to_download = [sf for sf in skill_files if isinstance(sf, dict) and sf.get("repo_path")][:100]

        # Primary: single git sparse-checkout of the skill directory (fast, gets 100% of .md + subfolder files)
        dl_results: List[Tuple[Dict[str, Any], Optional[bytes]]] = []
        git_dir_blobs: Dict[str, bytes] = {}
        if skill_root is not None:
            git_dir_blobs = _git_checkout_dir(repo_slug, branch or "", skill_root)
        if not git_dir_blobs:
            git_dir_blobs = _git_fetch_files_batch(repo_slug, branch or "", [sf["repo_path"] for sf in to_download])

        if git_dir_blobs:
            dl_results = [(sf, git_dir_blobs.get(sf["repo_path"])) for sf in to_download]
            # Include any extra important subfolder files found in checkout even if missed in cached skill_files
            known_repo_paths = {sf["repo_path"] for sf in to_download}
            prefix = (skill_root.strip("/") + "/") if skill_root and skill_root.strip("/") else ""
            for rp, raw_bytes in sorted(git_dir_blobs.items()):
                if rp not in known_repo_paths:
                    rel_p = rp[len(prefix) :] if (prefix and rp.startswith(prefix)) else os.path.basename(rp)
                    dl_results.append(({"path": rel_p, "repo_path": rp}, raw_bytes))
        else:
            def _dl(sf: Dict[str, Any]) -> Tuple[Dict[str, Any], Optional[bytes]]:
                raw, st = http_get_bytes(_raw_url(repo_slug, use_branch, sf["repo_path"]), timeout=5.0, token=token)
                if not raw and not branch and use_branch == "main":
                    raw, st = http_get_bytes(_raw_url(repo_slug, "master", sf["repo_path"]), timeout=5.0, token=token)
                if raw and st < 400:
                    return sf, raw
                return sf, None

            if len(to_download) == 1:
                dl_results = [_dl(to_download[0])]
            else:
                with concurrent.futures.ThreadPoolExecutor(max_workers=6) as ex:
                    dl_results = list(ex.map(_dl, to_download))

        if any(raw is not None for _, raw in dl_results):
            if os.path.exists(bundle_dir):
                shutil.rmtree(bundle_dir, ignore_errors=True)
            os.makedirs(bundle_dir, exist_ok=True)

            primary_body = ""
            extra_md_sections: List[str] = []
            extra_md_budget = 14000
            used_budget = 0

            for sf, raw in dl_results:
                if raw is None:
                    continue
                rel_p = sf.get("path") or os.path.basename(sf["repo_path"])
                rel_p = rel_p.lstrip("/\\").replace("..", "")
                if not rel_p:
                    continue
                dest = os.path.join(bundle_dir, rel_p.replace("/", os.sep))
                os.makedirs(os.path.dirname(dest), exist_ok=True)
                with open(dest, "wb") as df:
                    df.write(raw)
                installed_paths.append(rel_p)

                _, ext = os.path.splitext(rel_p.lower())
                if ext in TEXT_SNIPPET_EXTS:
                    txt = raw.decode("utf-8", errors="replace")
                    if sf["repo_path"] == primary_md or rel_p.lower() == "skill.md":
                        fm, body = parse_frontmatter(txt)
                        primary_body = body or txt
                        if fm.get("description") and (not updated.get("description") or "Imported from" in str(updated.get("description"))):
                            updated["description"] = str(fm["description"]).strip()
                        if fm.get("name") and (not updated.get("title") or updated.get("title") == "Skill"):
                            updated["title"] = _humanize_slug(str(fm["name"]))
                    elif ext in (".md", ".mdx") and used_budget < extra_md_budget:
                        snippet = txt.strip()
                        take = snippet[: min(len(snippet), 3500, extra_md_budget - used_budget)]
                        if take:
                            extra_md_sections.append(f"### Reference: `{rel_p}`\n{take}")
                            used_budget += len(take)

            prompt_parts: List[str] = []
            if primary_body:
                prompt_parts.append(primary_body)
            elif updated.get("system_prompt"):
                prompt_parts.append(str(updated["system_prompt"]))

            if extra_md_sections:
                prompt_parts.append("\n## Bundled Subfolder Documentation\n" + "\n\n".join(extra_md_sections))

            if installed_paths:
                file_lines = [f"- `{p}` -> `{os.path.join(bundle_dir, p.replace('/', os.sep))}`" for p in installed_paths]
                prompt_parts.append("\n## Bundled Skill Files On Disk\nRead or invoke these local files whenever needed:\n" + "\n".join(file_lines))

            if prompt_parts:
                updated["system_prompt"] = "\n\n".join(prompt_parts)
                updated["_preview_md"] = primary_body or prompt_parts[0]
            updated["local_dir"] = bundle_dir
            updated["installed_files"] = installed_paths
            return updated, installed_paths

    # Single-URL fallback (plain repo_url without tree match)
    if repo_url and "github.com" in repo_url.lower() and not updated.get("system_prompt"):
        raw_base = repo_url.replace("github.com", "raw.githubusercontent.com").replace("/tree/", "/").replace("/blob/", "/").rstrip("/")
        for cand in ("SKILL.md", "skill.md", "README.md"):
            txt = http_get_text(f"{raw_base}/{cand}", timeout=5.0, token=token)
            if txt:
                fm, body = parse_frontmatter(txt)
                os.makedirs(bundle_dir, exist_ok=True)
                with open(os.path.join(bundle_dir, cand), "w", encoding="utf-8") as df:
                    df.write(txt)
                installed_paths.append(cand)
                updated["system_prompt"] = body or txt
                updated["_preview_md"] = body or txt
                if fm.get("description"):
                    updated["description"] = str(fm["description"]).strip()
                updated["local_dir"] = bundle_dir
                updated["installed_files"] = installed_paths
                break

    return updated, installed_paths


def build_skill_preview(skill_data: Dict[str, Any], config_dir: str) -> str:
    if not isinstance(skill_data, dict):
        skill_data = {}
    token = get_github_token(config_dir)
    md_text = ""

    # 1. Local already-installed SKILL.md on disk
    local_dir = skill_data.get("local_dir")
    if local_dir and os.path.isdir(local_dir):
        for cand in ("SKILL.md", "skill.md", "README.md"):
            lp = os.path.join(local_dir, cand)
            if os.path.exists(lp):
                try:
                    with open(lp, "r", encoding="utf-8", errors="replace") as f:
                        md_text = f.read()
                    break
                except Exception:
                    pass

    # 2. Fetch exact SKILL.md / primary md from GitHub repo metadata (git batch first, HTTP fallback)
    if not md_text and skill_data.get("repo_slug") and skill_data.get("skill_md_path"):
        br = skill_data.get("branch") or ""
        gb = _git_fetch_files_batch(skill_data["repo_slug"], br, [skill_data["skill_md_path"]])
        if skill_data["skill_md_path"] in gb:
            md_text = gb[skill_data["skill_md_path"]].decode("utf-8", errors="replace")
        else:
            md_text = http_get_text(_raw_url(skill_data["repo_slug"], br or "main", skill_data["skill_md_path"]), timeout=4.0, token=token) or ""

    # 3. Fetch via repo_url (handles both skills and GitHub MCP repos)
    repo_url = (skill_data.get("repo_url") or "").strip()
    if not md_text and repo_url and "github.com" in repo_url.lower():
        info, _ = normalize_github_repo(repo_url)
        if info:
            sub_prefix = (info["subpath"] + "/") if info.get("subpath") else ""
            git_cands = [f"{sub_prefix}SKILL.md", f"{sub_prefix}skill.md", f"{sub_prefix}README.md"]
            gb = _git_fetch_files_batch(info["slug"], info.get("branch") or "", git_cands)
            for gc in git_cands:
                if gc in gb:
                    md_text = gb[gc].decode("utf-8", errors="replace")
                    break
        if not md_text:
            raw_base = repo_url.replace("github.com", "raw.githubusercontent.com").replace("/tree/", "/").replace("/blob/", "/").rstrip("/")
            candidates = [raw_base] if raw_base.lower().endswith(".md") else [f"{raw_base}/SKILL.md", f"{raw_base}/README.md"]
            for cu in candidates:
                fetched = http_get_text(cu, timeout=3.0, token=token)
                if fetched:
                    md_text = fetched
                    break

    # 4. npm MCP package fallback if previewing a tool without GitHub repo_url
    tid = str(skill_data.get("id") or "")
    if not md_text and tid and not tid.startswith("gh/") and (skill_data.get("command") or skill_data.get("source") in ("npm", "official")):
        clean_id = urllib.parse.quote(tid, safe="@")
        pkg_data, st = http_get_json_status(f"https://registry.npmjs.org/{clean_id}", timeout=3.0)
        if isinstance(pkg_data, dict) and st < 400:
            readme = (pkg_data.get("readme") or "").strip()
            if readme and "No README data found" not in readme:
                md_text = readme[:8000]

    if md_text:
        _, body = parse_frontmatter(md_text)
        result = body or md_text
        subfiles = skill_data.get("skill_files") or skill_data.get("installed_files") or []
        if isinstance(subfiles, list) and len(subfiles) > 1:
            names = [sf["path"] if isinstance(sf, dict) else str(sf) for sf in subfiles[:25]]
            result += "\n\n## Included Subfolder Files (" + str(len(subfiles)) + ")\n" + "\n".join(f"- `{n}`" for n in names)
        return result

    # 5. Clean structured fallback
    title = skill_data.get("title") or skill_data.get("name") or tid or "AI Capability"
    desc = skill_data.get("description") or "No description provided."
    domain = skill_data.get("domain") or "General"
    author = skill_data.get("author") or "Community"
    prompt = skill_data.get("system_prompt") or ""
    lines = [
        f"# {title}",
        f"**Domain:** `{domain}` | **Author:** `@{author}`",
        "",
        "## Overview",
        desc,
        "",
    ]
    if prompt and prompt != desc:
        lines.extend(["## Instructions", prompt, ""])
    if skill_data.get("command"):
        args_str = " ".join(str(a) for a in (skill_data.get("args") or []))
        lines.extend(["## Launch Command", f"`{skill_data['command']} {args_str}`", ""])
    if repo_url:
        lines.extend(["## Repository", f"[{repo_url}]({repo_url})", ""])
    return "\n".join(lines)


# ─────────────────────────────────────────────────────────────────────────────
# MCP Server & Tool Discovery (NO dedicated folder required!)
# ─────────────────────────────────────────────────────────────────────────────

def _extract_env_vars_from_text(text: str) -> List[str]:
    if not text:
        return []
    hits = re.findall(r"\b([A-Z][A-Z0-9_]{2,}(?:_API_KEY|_TOKEN|_SECRET|_KEY|_URL|_URI|_DSN|_PASSWORD|_HOST|_CLIENT_ID|_CLIENT_SECRET))\b", text)
    ignore = {"YOUR_API_KEY", "EXAMPLE_API_KEY", "MY_API_KEY", "SOME_API_KEY", "PROCESS_ENV"}
    out: List[str] = []
    seen = set()
    for h in hits:
        if h not in ignore and h not in seen:
            seen.add(h)
            out.append(h)
    return out[:6]


def _extract_mcp_snippet_from_readme(readme_text: str) -> Optional[Dict[str, Any]]:
    if not readme_text:
        return None
    for block in re.findall(r"```(?:json|jsonc)?\s*\r?\n(.*?)```", readme_text, flags=re.DOTALL | re.IGNORECASE):
        if '"mcpServers"' not in block and '"command"' not in block:
            continue
        cleaned = re.sub(r"//[^\r\n]*", "", block)
        cleaned = re.sub(r",\s*([}\]])", r"\1", cleaned)
        try:
            obj = json.loads(cleaned)
        except Exception:
            continue
        if isinstance(obj, dict):
            if "mcpServers" in obj and isinstance(obj["mcpServers"], dict):
                for _, srv in obj["mcpServers"].items():
                    if isinstance(srv, dict) and srv.get("command"):
                        env_dict = {}
                        for ek in (srv.get("env") or {}).keys():
                            env_dict[ek] = ""
                        return {
                            "command": str(srv["command"]),
                            "args": [str(a) for a in (srv.get("args") or [])],
                            "env": env_dict,
                        }
            elif obj.get("command"):
                env_dict = {ek: "" for ek in (obj.get("env") or {}).keys()} if isinstance(obj.get("env"), dict) else {}
                return {
                    "command": str(obj["command"]),
                    "args": [str(a) for a in (obj.get("args") or [])],
                    "env": env_dict,
                }
    return None


def _parse_pyproject_toml(txt: str) -> Dict[str, Any]:
    out: Dict[str, Any] = {"name": "", "description": "", "scripts": [], "is_mcp": False}
    if not txt:
        return out
    m_name = re.search(r'(?m)^\s*name\s*=\s*["\']([^"\']+)["\']', txt)
    if m_name:
        out["name"] = m_name.group(1).strip()
    m_desc = re.search(r'(?m)^\s*description\s*=\s*["\']([^"\']+)["\']', txt)
    if m_desc:
        out["description"] = m_desc.group(1).strip()
    low = txt.lower()
    if any(k in low for k in ('"mcp', "'mcp", "fastmcp", "modelcontextprotocol", "mcp-server", "mcp_server")):
        out["is_mcp"] = True
    sec = re.search(r"\[project\.scripts\]\s*\r?\n(.*?)(?:\r?\n\[|\Z)", txt, flags=re.DOTALL)
    if sec:
        for line in sec.group(1).splitlines():
            sm = re.match(r"^\s*([A-Za-z0-9_\-]+)\s*=", line)
            if sm:
                out["scripts"].append(sm.group(1).strip())
    return out


def _npm_package_exists(pkg_name: str) -> bool:
    if not pkg_name or pkg_name.startswith("."):
        return False
    clean_id = urllib.parse.quote(pkg_name, safe="@")
    _, st = http_get_json_status(f"https://registry.npmjs.org/{clean_id}", timeout=2.0)
    return 200 <= st < 300


def _build_mcp_card_for_dir(
    snapshot: Dict[str, Any],
    sub_dir: str,
    dir_files: List[str],
    token: str,
    force_include: bool = False,
) -> Optional[Dict[str, Any]]:
    slug = snapshot["slug"]
    branch = snapshot["branch"]
    owner = snapshot.get("owner") or slug.split("/")[0]
    prefix = (sub_dir + "/") if sub_dir else ""
    rel_map = {p[len(prefix) :].lower(): p for p in dir_files}

    pkg_raw = _read_snapshot_text(snapshot, rel_map["package.json"], token) if "package.json" in rel_map else None
    pyp_raw = _read_snapshot_text(snapshot, rel_map["pyproject.toml"], token) if "pyproject.toml" in rel_map else None
    req_raw = _read_snapshot_text(snapshot, rel_map["requirements.txt"], token) if "requirements.txt" in rel_map else None
    readme_raw = None
    for rname in ("readme.md", "README.md".lower()):
        if rname in rel_map:
            readme_raw = _read_snapshot_text(snapshot, rel_map[rname], token)
            break

    pkg_json: Dict[str, Any] = {}
    if pkg_raw:
        try:
            parsed = json.loads(pkg_raw)
            if isinstance(parsed, dict):
                pkg_json = parsed
        except Exception:
            pass

    pyp_info = _parse_pyproject_toml(pyp_raw or "") if pyp_raw else {}
    readme_snip = _extract_mcp_snippet_from_readme(readme_raw or "")
    env_keys = list((readme_snip or {}).get("env", {}).keys())
    for k in _extract_env_vars_from_text(readme_raw or ""):
        if k not in env_keys:
            env_keys.append(k)

    # Check if subfolder looks like an MCP server when scanning a multi-dir repo
    is_mcp = force_include or bool(readme_snip)
    if not is_mcp and pkg_json:
        deps = " ".join(list((pkg_json.get("dependencies") or {}).keys()) + list((pkg_json.get("devDependencies") or {}).keys())).lower()
        hay = f"{pkg_json.get('name','')} {pkg_json.get('description','')} {' '.join(pkg_json.get('keywords') or [])} {deps}".lower()
        if any(k in hay for k in ("modelcontextprotocol", "mcp", "fastmcp")) and not pkg_json.get("private"):
            is_mcp = True
    if not is_mcp and pyp_info:
        if pyp_info.get("is_mcp"):
            is_mcp = True
    if not is_mcp and req_raw:
        if re.search(r"(?im)^\s*(mcp|fastmcp)\b", req_raw):
            is_mcp = True
    if not is_mcp and not sub_dir:
        # Root repo pasted explicitly for MCP: include even if README/entry is custom
        is_mcp = True

    if not is_mcp:
        return None

    short_dir = sub_dir.split("/")[-1] if sub_dir else slug.split("/")[-1]
    title = str(pkg_json.get("name") or pyp_info.get("name") or short_dir).strip()
    desc = str(pkg_json.get("description") or pyp_info.get("description") or "").strip()
    if not desc and readme_raw:
        for line in readme_raw.splitlines():
            s = re.sub(r"[#`*>\[\]]", "", line).strip()
            if len(s) > 25 and not s.lower().startswith("http") and "![" not in line:
                desc = s[:220]
                break
    if not desc:
        desc = snapshot.get("description") or f"MCP Server from github.com/{slug}" + (f" ({sub_dir})" if sub_dir else "")

    # Determine command & args
    cmd = "npx"
    args: List[str] = []
    tool_id = ""

    if readme_snip:
        cmd = readme_snip["command"]
        args = readme_snip["args"]

    if pkg_json:
        npm_name = str(pkg_json.get("name") or "").strip()
        if not args:
            if npm_name and not sub_dir and _npm_package_exists(npm_name):
                cmd = "npx"
                args = ["-y", npm_name]
            elif npm_name and sub_dir and _npm_package_exists(npm_name):
                cmd = "npx"
                args = ["-y", npm_name]
            elif not sub_dir:
                cmd = "npx"
                args = ["-y", f"github:{slug}"]
            else:
                cmd = "npx"
                args = ["-y", npm_name or f"github:{slug}"]
        tool_id = npm_name if (npm_name and (npm_name.startswith("@") or "mcp" in npm_name.lower())) else f"gh/{slug}" + (f"/{sub_dir}" if sub_dir else "")
    elif pyp_info:
        if not args:
            cmd = "uvx"
            git_src = f"git+https://github.com/{slug}" + (f"#subdirectory={sub_dir}" if sub_dir else "")
            scripts = pyp_info.get("scripts") or []
            if scripts:
                args = ["--from", git_src, scripts[0]]
            elif pyp_info.get("name"):
                args = ["--from", git_src, pyp_info["name"]]
            else:
                args = ["--from", git_src, short_dir]
        tool_id = f"gh/{slug}" + (f"/{sub_dir}" if sub_dir else "")
    else:
        if not args:
            # Check for python entrypoint files at this dir
            has_py = any(k.endswith(".py") for k in rel_map)
            if has_py:
                entry_py = next((rel_map[k] for k in ("server.py", "main.py", "app.py", "mcp_server.py") if k in rel_map), None)
                if entry_py:
                    cmd = "uvx"
                    args = ["--from", f"git+https://github.com/{slug}", os.path.splitext(os.path.basename(entry_py))[0]]
                else:
                    cmd = "npx"
                    args = ["-y", f"github:{slug}"]
            else:
                cmd = "npx"
                args = ["-y", f"github:{slug}"]
        tool_id = f"gh/{slug}" + (f"/{sub_dir}" if sub_dir else "")

    tree_url = f"https://github.com/{slug}/tree/{branch}/{sub_dir}" if sub_dir else f"https://github.com/{slug}"
    return {
        "id": tool_id,
        "name": short_dir,
        "title": title,
        "author": owner,
        "description": desc,
        "domain": _detect_domain(title, desc),
        "source": "github",
        "source_label": f"GitHub ({slug})",
        "stars": snapshot.get("stars") or 0,
        "verified": False,
        "command": cmd,
        "args": args,
        "env": {k: "" for k in env_keys},
        "known_keys": env_keys,
        "repo_slug": slug,
        "repo_canon": snapshot["canon"],
        "repo_url": tree_url,
    }


def _extract_awesome_links_fallback(snapshot: Dict[str, Any], readme_text: str) -> List[Dict[str, Any]]:
    tools: List[Dict[str, Any]] = []
    seen = set()
    for m in re.finditer(r"\[([^\]]{2,60})\]\((https?://github\.com/([A-Za-z0-9_.\-]+/[A-Za-z0-9_.\-]+))[^\)]*\)\s*(?:[-–—:]\s*([^\r\n]{10,160}))?", readme_text):
        title, url, slug, desc = m.group(1).strip(), m.group(2).strip(), m.group(3).strip(), (m.group(4) or "").strip()
        canon = slug.lower()
        if canon == snapshot["canon"] or canon in seen:
            continue
        if any(bad in canon for bad in ("/issues", "/pulls", "sponsors/", "shields.io")):
            continue
        seen.add(canon)
        tools.append({
            "id": f"gh/{slug}",
            "name": slug.split("/")[-1],
            "title": title,
            "author": slug.split("/")[0],
            "description": desc or f"MCP Server at github.com/{slug}",
            "domain": _detect_domain(title, desc),
            "source": "github",
            "source_label": f"GitHub ({snapshot['slug']})",
            "stars": snapshot.get("stars") or 0,
            "verified": False,
            "command": "npx",
            "args": ["-y", f"github:{slug}"],
            "env": {},
            "known_keys": [],
            "repo_slug": slug,
            "repo_canon": canon,
            "repo_url": url,
        })
        if len(tools) >= 24:
            break
    return tools


def discover_repo_mcp_tools(
    repo_info: Dict[str, str],
    config_dir: str,
    force_refresh: bool = False,
    snapshot: Optional[Dict[str, Any]] = None,
) -> Tuple[List[Dict[str, Any]], Optional[str]]:
    """
    Discover MCP server(s) in a GitHub repo WITHOUT assuming any dedicated folder.
    Works for single-server repos at root, monorepos (src/*, servers/*, packages/*, */),
    Python (uvx/fastmcp) and Node (npx) servers, and curated lists.
    """
    if snapshot is None:
        snapshot, err = fetch_repo_snapshot(repo_info, config_dir, force_refresh=force_refresh)
        if not snapshot:
            return [], err

    cache_path = os.path.join(config_dir, CACHE_FILENAME)
    cache = _load_json(cache_path, {})
    canon = snapshot["canon"]
    subpath = (repo_info.get("subpath") or "").strip("/")

    if not force_refresh and not subpath and canon in cache and isinstance(cache[canon].get("tools"), list):
        return cache[canon]["tools"], None

    tree = snapshot.get("tree") or []
    token = get_github_token(config_dir)

    # Group files by directory (up to depth 3)
    dir_files: Dict[str, List[str]] = {}
    for b in tree:
        p = b.get("path") or ""
        parts = p.split("/")
        if any(seg in SKIP_DIRS for seg in parts[:-1]):
            continue
        if subpath and not (p == subpath or p.startswith(subpath + "/")):
            continue
        parent = "/".join(parts[:-1])
        if parent.count("/") <= 2:
            dir_files.setdefault(parent, []).append(p)

    candidate_dirs: List[Tuple[str, bool]] = []
    # Check subpath root or repo root first
    root_dir = subpath if subpath in dir_files else ""
    root_names = {os.path.basename(p).lower() for p in dir_files.get(root_dir, [])}
    has_root_manifest = bool({"package.json", "pyproject.toml", "setup.py", "fastmcp.json", "mcp.json", "smithery.yaml"} & root_names)

    # Check subdirectories for package manifests (no dedicated folder assumed!)
    sub_manifest_dirs: List[str] = []
    for d, flist in sorted(dir_files.items()):
        if d == root_dir:
            continue
        # Skip pure skill directories so skill repos don't pollute MCP unless they contain server packages
        if re.search(r"(^|/)skills(/|$)", d, re.IGNORECASE):
            continue
        names = {os.path.basename(p).lower() for p in flist}
        if {"package.json", "pyproject.toml", "fastmcp.json", "mcp.json", "smithery.yaml"} & names:
            sub_manifest_dirs.append(d)

    # Determine whether root is workspace-only monorepo or an actual single server
    root_is_monorepo_wrapper = False
    if has_root_manifest and "package.json" in root_names and sub_manifest_dirs:
        root_pkg_txt = _read_snapshot_text(snapshot, (root_dir + "/" if root_dir else "") + "package.json", token)
        if root_pkg_txt and ('"workspaces"' in root_pkg_txt or '"private": true' in root_pkg_txt or '"private":true' in root_pkg_txt):
            root_is_monorepo_wrapper = True

    if has_root_manifest and not root_is_monorepo_wrapper:
        candidate_dirs.append((root_dir, True))

    # Add sub-packages (if many, prioritize MCP-looking paths)
    sub_manifest_dirs.sort(
        key=lambda d: (
            0 if any(seg in d.lower() for seg in ("server", "src", "package", "mcp")) else 1,
            d.count("/"),
            d.lower(),
        )
    )
    for sd in sub_manifest_dirs[:24]:
        candidate_dirs.append((sd, False))

    tools: List[Dict[str, Any]] = []
    if candidate_dirs:
        # Batch pre-fetch manifests & READMEs via git sparse-checkout so raw.githubusercontent.com throttles never stall discovery
        blobs_map = dict(snapshot.get("_inline_blobs") or {})
        batch_paths: List[str] = []
        for d, _ in candidate_dirs:
            for fp in dir_files.get(d, []):
                if os.path.basename(fp).lower() in ("package.json", "pyproject.toml", "requirements.txt", "readme.md", "fastmcp.json", "mcp.json", "smithery.yaml"):
                    if fp not in blobs_map:
                        batch_paths.append(fp)
        if batch_paths:
            gb = _git_fetch_files_batch(snapshot["slug"], snapshot.get("branch") or "", batch_paths)
            if gb:
                blobs_map.update(gb)
                snapshot = dict(snapshot)
                snapshot["_inline_blobs"] = blobs_map

        def _inspect(item: Tuple[str, bool]) -> Optional[Dict[str, Any]]:
            d, force = item
            return _build_mcp_card_for_dir(snapshot, d, dir_files.get(d, []), token, force_include=force)

        if len(candidate_dirs) == 1:
            card = _inspect(candidate_dirs[0])
            if card:
                tools.append(card)
        else:
            with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:
                for card in ex.map(_inspect, candidate_dirs):
                    if card:
                        tools.append(card)

    # Curated awesome list or bare README repo fallback
    if not tools:
        readme_path = next((p for p in dir_files.get(root_dir, []) if os.path.basename(p).lower() == "readme.md"), None)
        readme_txt = _read_snapshot_text(snapshot, readme_path, token) if readme_path else ""
        if readme_txt and len(readme_txt) > 2500 and readme_txt.count("https://github.com/") >= 8 and not _extract_mcp_snippet_from_readme(readme_txt):
            tools = _extract_awesome_links_fallback(snapshot, readme_txt)
        if not tools:
            # Skip emitting fake MCP card for pure skill packs (only README + skills/)
            has_skills_only = any(re.search(r"(^|/)skills/", b.get("path", ""), re.IGNORECASE) for b in tree) and not has_root_manifest
            if not has_skills_only:
                card = _build_mcp_card_for_dir(snapshot, root_dir, dir_files.get(root_dir, []), token, force_include=True)
                if card:
                    tools.append(card)

    tools = dedupe_tools_list(tools)
    if not subpath and isinstance(cache.get(canon), dict):
        cache[canon]["tools"] = tools
        _save_json(cache_path, cache)
    return tools, None


def dedupe_tools_list(tools: List[Dict[str, Any]]) -> List[Dict[str, Any]]:
    seen_ids = set()
    seen_repos = set()
    out: List[Dict[str, Any]] = []
    for t in tools:
        if not isinstance(t, dict):
            continue
        tid = str(t.get("id") or "").strip()
        tid_low = tid.lower()
        rurl = str(t.get("repo_url") or "").strip().lower().rstrip("/")
        if not tid_low or tid_low in seen_ids:
            continue
        if rurl and rurl in seen_repos:
            continue
        seen_ids.add(tid_low)
        if rurl:
            seen_repos.add(rurl)
        out.append(t)
    return out


def validate_safe_tool_id(target: str) -> bool:
    """Allow safe npm package names, MCP server IDs, GitHub slugs/URLs while blocking shell metacharacters."""
    if not target or not isinstance(target, str):
        return False
    t = target.strip()
    if len(t) > 260 or ".." in t:
        return False
    if any(ch in t for ch in (";", "|", "&", "$", "`", ">", "<", "\n", "\r", "\0", '"', "'")):
        return False
    return bool(re.match(r"^[A-Za-z0-9_./@:\-\?=]+$", t))
