#!/usr/bin/env bash
# ==============================================================================
# LazyLite Configuration Uninstaller (Linux & macOS)
# Cleanly removes all LazyLite plugins, themes, fonts, core overrides, and
# scripts, and automatically cleans up init.lua (with a safety backup).
# Preserves scripts/ai_api_keys.json so API keys are never lost silently.
# ==============================================================================

if [ -n "$LITE_USERDIR" ]; then
    CONFIG_DIR="$LITE_USERDIR"
else
    CONFIG_DIR="$HOME/.config/lite-xl"
    if [[ "$(uname)" == "Darwin" ]] && [ -d "$HOME/Library/Application Support/lite-xl" ]; then
        CONFIG_DIR="$HOME/Library/Application Support/lite-xl"
    fi
fi

echo "=========================================="
echo "   LazyLite Configuration Uninstaller     "
echo "=========================================="
echo "Removing LazyLite configuration from $CONFIG_DIR..."

# Individual runtime files (scripts/ai_api_keys.json is intentionally preserved)
FILES=(
    "model_cache.json"
    "core/rootview.lua"
    "colors/dark_forest_lite_xl.lua"
    "colors/everforest_lite_xl.lua"
    "colors/ironman_jarvis_hud_dark.lua"
    "colors/ironman_stark_blueprint_light.lua"
    "colors/norse_sol_valhalla_light.lua"
    "colors/norse_yggdrasil_dark.lua"
    "colors/tokyo_night_remix.lua"
    "fonts/FiraCode-iScript.ttf"
    "fonts/FiraCodeiScript-Bold.ttf"
    "fonts/FiraCodeNerdFont-Regular.ttf"
    "fonts/NotoColorEmoji.ttf"
    "plugins/activity_bar.lua"
    "plugins/ag_modules/ag_voice_helpers.lua"
    "plugins/ag_modules/ag_interview_room.lua"
    "plugins/ag_modules/ag_leetcode_bridge.lua"
    "plugins/agent_capabilities.lua"
    "plugins/agent_guardrails.lua"
    "plugins/agent_helpers.lua"
    "plugins/agent_meta_tools.lua"
    "plugins/agy_pty_bridge.py"
    "plugins/ai_branch_isolation.lua"
    "plugins/ai_plugin_gen.lua"
    "plugins/ai_project_visualizer.lua"
    "plugins/ai_tool_registry.lua"
    "plugins/ai_undo.lua"
    "plugins/antigravity_sidebar.lua"
    "plugins/auto_healer.lua"
    "plugins/autoclose.lua"
    "plugins/autocomplete.lua"
    "plugins/autoreload.lua"
    "plugins/autosave.lua"
    "plugins/close_all_tabs.lua"
    "plugins/codespace_treeview.lua"
    "plugins/company_scores.json"
    "plugins/company_tags.json"
    "plugins/complexity.lua"
    "plugins/cursor_blink_animations.lua"
    "plugins/default_snippets.lua"
    "plugins/detectindent.lua"
    "plugins/emmet.lua"
    "plugins/empty_file_guide.lua"
    "plugins/fix_titleview.lua"
    "plugins/font_picker.lua"
    "plugins/ghost_text.lua"
    "plugins/git_diff_view.lua"
    "plugins/git_timeline.lua"
    "plugins/git_tree_integration.lua"
    "plugins/github_actions.lua"
    "plugins/github_codespaces.lua"
    "plugins/image_viewer.lua"
    "plugins/img_to_rects.py"
    "plugins/import_autocomplete.lua"
    "plugins/indentguide.lua"
    "plugins/intellisense_ranker.lua"
    "plugins/language_dockerfile.lua"
    "plugins/language_ignore.lua"
    "plugins/lazy_lite_preview_server.exe"
    "plugins/lazy_lite_web_preview.lua"
    "plugins/leetcode.lua"
    "plugins/leetcode_assessment.lua"
    "plugins/lsp_setup.lua"
    "plugins/lsp_snippets.lua"
    "plugins/markdown_view.lua"
    "plugins/merge_conflict.lua"
    "plugins/mongodb_explorer.lua"
    "plugins/mossy_icons.lua"
    "plugins/mossy_statusbar.lua"
    "plugins/mossy_treeview.lua"
    "plugins/notifications.lua"
    "plugins/open_project_mode.lua"
    "plugins/pdf_engine.py"
    "plugins/pdf_viewer.lua"
    "plugins/podman_manager.lua"
    "plugins/port_forward.lua"
    "plugins/pptx_engine.py"
    "plugins/pptx_viewer.lua"
    "plugins/premium_splits.lua"
    "plugins/problem_tags.json"
    "plugins/project_lsp_scanner.lua"
    "plugins/recent_oa_feed.json"
    "plugins/resource_monitor.lua"
    "plugins/smart_indent.lua"
    "plugins/snippets.lua"
    "plugins/splash_art.lua"
    "plugins/split_editor_buttons.lua"
    "plugins/sql_studio.lua"
    "plugins/tempfiles_manager.lua"
    "plugins/terraform_visualizer.lua"
    "plugins/theme_fx.lua"
    "plugins/toggle_terminal.lua"
    "plugins/treeview.lua"
    "plugins/utf16_support.lua"
    "plugins/virtual_codespace_fs.lua"
    "plugins/vscode_compat.lua"
    "plugins/workspace.lua"
    "plugins/youtube_player.lua"
    "scripts/.awesome_mcp_cache.json"
    "scripts/ai_api_bridge.py"
    "scripts/ai_bridge_daemon.py"
    "scripts/ai_bridge_client.py"
    "scripts/.ai_daemon_state.json"
    "scripts/.ai_daemon_spawn.lock"
    "scripts/ai_checkpoint_bridge.py"
    "scripts/ai_memory.py"
    "scripts/ai_worktree_bridge.py"
    "scripts/colab_notebook_parser.py"
    "scripts/crewai_litexl_bridge.py"
    "scripts/gen_splash_art.py"
    "scripts/ghost_text_groq.py"
    "scripts/github_marketplace.py"
    "scripts/image_embedder.py"
    "scripts/image_generator.py"
    "scripts/leetcode_api.py"
    "scripts/live_fetch.py"
    "scripts/local_skills.json"
    "scripts/localtunnel_bridge.js"
    "scripts/marketplace_skills_db.json"
    "scripts/mcp_catalog_cache.json"
    "scripts/mcp_config.json"
    "scripts/mongodb_bridge.py"
    "scripts/ollama_model_cache.json"
    "scripts/package-lock.json"
    "scripts/package.json"
    "scripts/pptx_presenter_bridge.py"
    "scripts/remote_lsp_proxy.py"
    "scripts/resources.json"
    "scripts/run_agy_prompt.py"
    "scripts/setup_google_workspace_mcp.py"
    "scripts/setup_sql_sandbox.py"
    "scripts/silero_vad_16k_op15.onnx"
    "scripts/snap_detector_bridge.py"
    "scripts/snap_features.py"
    "scripts/snap_ml_model.npz"
    "scripts/sources_config.json"
    "scripts/sql_studio_bridge.py"
    "scripts/sync_official_snippets.py"
    "scripts/train_snap_model.py"
    "scripts/voice_tts_bridge.py"
    "scripts/voice_typing_bridge.py"
    "scripts/voice_win_speech.ps1"
)

# Sub-directories
SUBDIRS=(
    "plugins/lsp"
    "plugins/widget"
    "plugins/lintplus"
    "plugins/loader_games"
    "plugins/toggle_terminal"
    "plugins/tunnel_monitor"
    "plugins/python_runtime"
    "plugins/ai_project_visualizer"
    "plugins/yt_player"
    "scripts/python_plot_hook"
    "snippets_official"
    "libraries"
    "codespaces"
)

for dir in "${SUBDIRS[@]}"; do
    if [ -d "$CONFIG_DIR/$dir" ]; then
        rm -rf "$CONFIG_DIR/$dir"
        echo "[-] Removed $dir"
    fi
done

for file in "${FILES[@]}"; do
    if [ -f "$CONFIG_DIR/$file" ]; then
        rm -f "$CONFIG_DIR/$file"
        echo "[-] Removed $file"
    fi
done

# Automatically clean init.lua
INIT_FILE="$CONFIG_DIR/init.lua"
if [ -f "$INIT_FILE" ] && { grep -qF -- "-- [[ LazyLite Configuration ]]" "$INIT_FILE" || grep -qF -- "_mossy_init_loaded" "$INIT_FILE" || grep -qF -- "-- [[ LazyLite API Fallback ]]" "$INIT_FILE"; }; then
    cp -f "$INIT_FILE" "$CONFIG_DIR/init.lua.bak"
    echo "[+] Created backup at $CONFIG_DIR/init.lua.bak"

    if command -v python3 &> /dev/null; then
        python3 - "$INIT_FILE" <<'PYEOF' 2>/dev/null || true
import re, sys
p = sys.argv[1]
with open(p, 'r', encoding='utf-8') as f:
    content = f.read()
cleaned = re.sub(r'(?s)--\s*\[\[\s*LazyLite Configuration\s*\]\].*?--\s*\[\[\s*End LazyLite Configuration\s*\]\]\s*', '', content)
if '-- [[ LazyLite Configuration ]]' in cleaned:
    cleaned = re.sub(r'(?s)--\s*\[\[\s*LazyLite Configuration\s*\]\].*', '', cleaned)
cleaned = re.sub(r'(?s)--\s*\[\[\s*LazyLite API Fallback\s*\]\]\s*(?:config\.ai_sidebar[^\n]*\n?)*', '', cleaned)
with open(p, 'w', encoding='utf-8') as f:
    f.write(cleaned.strip() + '\n')
PYEOF
    else
        sed -i '/-- \[\[ LazyLite Configuration \]\]/,/-- \[\[ End LazyLite Configuration \]\]/d' "$INIT_FILE" 2>/dev/null || true
    fi
    echo "[+] Automatically cleaned up init.lua"
fi

if [ -f "$CONFIG_DIR/scripts/ai_api_keys.json" ]; then
    echo "[*] Preserved $CONFIG_DIR/scripts/ai_api_keys.json (delete manually if desired)."
fi

echo ""
echo "=================================================================="
echo "  Uninstallation complete! Restart Lite-XL."
echo "=================================================================="
echo ""
