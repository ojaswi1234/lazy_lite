# Lite-XL — LazyLite (Everforest Light / Mossy Green)

A customized, VS Code-inspired **Lite-XL** environment featuring an AI agent sidebar, SQL & MongoDB studios, LeetCode suite, live Markdown + Mermaid preview, smart project-aware LSP setup, and multiple themes (`everforest_lite_xl`, `dark_forest_lite_xl`, `tokyo_night_remix`, `ironman_*`, `norse_*`).

## Quick Install (Auto-Setup)

### Windows (PowerShell — Recommended)
```powershell
.\install.ps1
```
Unattended / optional flags:
```powershell
.\install.ps1 -Unattended -SkipLiteXl -SkipAgy -SkipLeetcode -SkipMongo -SkipSqlStudio -SkipLsp
```

### Windows (Command Prompt / Batch)
```cmd
install.cmd
```
Supports `/y` (`--yes`, `--unattended`), `--skip-lite`, `--skip-agy`, `--skip-leetcode`, `--skip-mongo`, `--skip-sql`, `--skip-lsp`.

### Linux / macOS / WSL / GitHub Codespaces
```bash
chmod +x ./install.sh
./install.sh
```
Flags: `-y` / `--unattended`, `--skip-lite`, `--skip-agy`, `--skip-leetcode`, `--skip-mongo`, `--skip-sql`, `--skip-lsp`.

> **Environment variable:** Set `LITE_USERDIR` to install or uninstall into a custom Lite-XL user directory (defaults to `~/.config/lite-xl`, or `~/Library/Application Support/lite-xl` on macOS if present).
> **Credential safety:** Existing `scripts/ai_api_keys.json`, `scripts/mcp_config.json`, `scripts/sources_config.json`, and `scripts/local_skills.json` are **never overwritten** on re-run. `scripts/ai_api_keys.json` is never copied from source or committed to Git.

## Uninstall
- Windows: `.\uninstall.ps1` (supports `-Unattended`)
- Linux / macOS: `./uninstall.sh`

Both uninstallers back up `init.lua` to `init.lua.bak`, cleanly remove the LazyLite config block, and preserve `scripts/ai_api_keys.json`.

## Major Features

| Subsystem | Key Files | Highlights |
|---|---|---|
| **AI Sidebar & Agents** | `plugins/antigravity_sidebar.lua`, `plugins/agent_*.lua`, `scripts/ai_api_bridge.py` | Multi-provider cloud API mode (Gemini, Groq, NVIDIA, AMD, OpenAI, Anthropic, Ollama) + `agy` CLI fallback, LangGraph SQLite checkpoints, MCP tools, voice input/TTS |
| **SQL Studio** | `plugins/sql_studio.lua`, `scripts/sql_studio_bridge.py` | SQLite, PostgreSQL, MySQL, DuckDB, ODBC, CRUD & interactive ER table visualizer |
| **MongoDB Explorer** | `plugins/mongodb_explorer.lua`, `scripts/mongodb_bridge.py` | Local/remote MongoDB collections, queries, `mongosh` integration |
| **Smart LSP & IntelliSense** | `plugins/project_lsp_scanner.lua`, `plugins/lsp_setup.lua`, `plugins/import_autocomplete.lua`, `plugins/intellisense_ranker.lua` | Project-aware LSP auto-start, import/export autocomplete, lightweight ML completion ranking, accurate multi-server diagnostics |
| **Markdown & Media** | `plugins/markdown_view.lua`, `plugins/pdf_viewer.lua`, `plugins/pptx_viewer.lua`, `plugins/youtube_player.lua` | Live Markdown preview with interactive Mermaid flowcharts & inline HTML/CSS, PDF/PPTX viewers |
| **LeetCode & Assessments** | `plugins/leetcode.lua`, `plugins/leetcode_assessment.lua`, `scripts/leetcode_api.py` | Study plans (`top-interview-150`, `leetcode-75`, `top-sql-50`, `top-100-liked`), company tags & OA feed |
| **Notifications & UI** | `plugins/notifications.lua`, `plugins/activity_bar.lua`, `plugins/mossy_statusbar.lua`, `plugins/toggle_terminal.lua` | Background-aware alerts (sidebar/terminal/tasks), custom themes, integrated PTY terminal |

## Keybindings

| Key | Action |
|---|---|
| `Ctrl+B` | Toggle Explorer sidebar |
| `Ctrl+Shift+A` | Toggle Antigravity AI panel |
| `` Ctrl+` `` | Toggle terminal panel |
| `Ctrl+Shift+Alt+L` | Open LeetCode panel (`Ctrl+Shift+L` is reserved by Lite-XL for `find-replace:select-add-all`) |
| `Alt+Shift+F` | Format document (LSP) |
| `Alt+E` | View document diagnostics (LSP) |
| `Ctrl+P` | Quick-open file |
| `Ctrl+Shift+P` | Command palette |
| `Ctrl+/` | Toggle line comment |
| `Ctrl+D` | Select next occurrence |
| `Ctrl+Z / Y` | Undo / Redo |
| `Ctrl+S` | Save |
| `Ctrl+W` | Close tab |
| `Ctrl+Shift+K` | Delete line |
| `Alt+↑ / ↓` | Move line up / down |

## Optional Dependencies
- **AI Backend CLI:** Run `agy install` once if you want CLI mode; otherwise the AI Sidebar defaults to `cloud_api` mode.
- **CrewAI Bridge:** `scripts/crewai_litexl_bridge.py` runs with a built-in zero-dependency runner out of the box; install `crewai` manually if you want native CrewAI orchestration.
- **Bundled Fonts:** `FiraCode-iScript.ttf`, `FiraCodeiScript-Bold.ttf`, and `FiraCodeNerdFont-Regular.ttf` are copied automatically to `~/.config/lite-xl/fonts/`.

## E2E Verification
Run the portable E2E runner from the repository root:
```powershell
.\run_e2e_tests.ps1
```
