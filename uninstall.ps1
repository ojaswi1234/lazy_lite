# ==============================================================================
# LazyLite Configuration Uninstaller (PowerShell)
# Cleanly removes all LazyLite plugins, themes, fonts, core overrides, and
# scripts, and automatically cleans up init.lua (with a safety backup).
# Preserves scripts\ai_api_keys.json so API keys are never lost silently.
# ==============================================================================

param(
    [switch]$Unattended
)

if ($env:CI -eq "true" -or $env:GITHUB_ACTIONS -eq "true" -or [Console]::IsInputRedirected) {
    $Unattended = $true
}

$configDir = if (-not [string]::IsNullOrWhiteSpace($env:LITE_USERDIR)) { $env:LITE_USERDIR } else { "$env:USERPROFILE\.config\lite-xl" }

Write-Host "==========================================" -ForegroundColor Red
Write-Host "   LazyLite Configuration Uninstaller     " -ForegroundColor Red
Write-Host "==========================================" -ForegroundColor Red
Write-Host ""
Write-Host "[*] Removing LazyLite configuration from $configDir..." -ForegroundColor Yellow

# Comprehensive list of individual files installed by LazyLite
# (scripts\ai_api_keys.json is intentionally preserved)
$files = @(
    "$configDir\model_cache.json",
    "$configDir\core\rootview.lua",
    "$configDir\colors\dark_forest_lite_xl.lua",
    "$configDir\colors\everforest_lite_xl.lua",
    "$configDir\colors\ironman_jarvis_hud_dark.lua",
    "$configDir\colors\ironman_stark_blueprint_light.lua",
    "$configDir\colors\norse_sol_valhalla_light.lua",
    "$configDir\colors\norse_yggdrasil_dark.lua",
    "$configDir\colors\tokyo_night_remix.lua",
    "$configDir\fonts\FiraCode-iScript.ttf",
    "$configDir\fonts\FiraCodeiScript-Bold.ttf",
    "$configDir\fonts\FiraCodeNerdFont-Regular.ttf",
    "$configDir\fonts\NotoColorEmoji.ttf",
    "$configDir\plugins\activity_bar.lua",
    "$configDir\plugins\ag_modules\ag_voice_helpers.lua",
    "$configDir\plugins\ag_modules\ag_interview_room.lua",
    "$configDir\plugins\ag_modules\ag_leetcode_bridge.lua",
    "$configDir\plugins\agent_capabilities.lua",
    "$configDir\plugins\agent_guardrails.lua",
    "$configDir\plugins\agent_helpers.lua",
    "$configDir\plugins\agent_meta_tools.lua",
    "$configDir\plugins\agy_pty_bridge.py",
    "$configDir\plugins\ai_branch_isolation.lua",
    "$configDir\plugins\ai_plugin_gen.lua",
    "$configDir\plugins\ai_project_visualizer.lua",
    "$configDir\plugins\ai_tool_registry.lua",
    "$configDir\plugins\ai_undo.lua",
    "$configDir\plugins\antigravity_sidebar.lua",
    "$configDir\plugins\auto_healer.lua",
    "$configDir\plugins\autoclose.lua",
    "$configDir\plugins\autocomplete.lua",
    "$configDir\plugins\autoreload.lua",
    "$configDir\plugins\autosave.lua",
    "$configDir\plugins\close_all_tabs.lua",
    "$configDir\plugins\codespace_treeview.lua",
    "$configDir\plugins\company_scores.json",
    "$configDir\plugins\company_tags.json",
    "$configDir\plugins\complexity.lua",
    "$configDir\plugins\cursor_blink_animations.lua",
    "$configDir\plugins\default_snippets.lua",
    "$configDir\plugins\detectindent.lua",
    "$configDir\plugins\emmet.lua",
    "$configDir\plugins\empty_file_guide.lua",
    "$configDir\plugins\fix_titleview.lua",
    "$configDir\plugins\font_picker.lua",
    "$configDir\plugins\ghost_text.lua",
    "$configDir\plugins\git_diff_view.lua",
    "$configDir\plugins\git_timeline.lua",
    "$configDir\plugins\git_tree_integration.lua",
    "$configDir\plugins\github_actions.lua",
    "$configDir\plugins\github_codespaces.lua",
    "$configDir\plugins\image_viewer.lua",
    "$configDir\plugins\img_to_rects.py",
    "$configDir\plugins\import_autocomplete.lua",
    "$configDir\plugins\indentguide.lua",
    "$configDir\plugins\intellisense_ranker.lua",
    "$configDir\plugins\language_dockerfile.lua",
    "$configDir\plugins\language_ignore.lua",
    "$configDir\plugins\lazy_lite_preview_server.exe",
    "$configDir\plugins\lazy_lite_web_preview.lua",
    "$configDir\plugins\leetcode.lua",
    "$configDir\plugins\leetcode_assessment.lua",
    "$configDir\plugins\lsp_setup.lua",
    "$configDir\plugins\lsp_snippets.lua",
    "$configDir\plugins\markdown_view.lua",
    "$configDir\plugins\merge_conflict.lua",
    "$configDir\plugins\mongodb_explorer.lua",
    "$configDir\plugins\mossy_icons.lua",
    "$configDir\plugins\mossy_statusbar.lua",
    "$configDir\plugins\mossy_treeview.lua",
    "$configDir\plugins\notifications.lua",
    "$configDir\plugins\open_project_mode.lua",
    "$configDir\plugins\pdf_engine.py",
    "$configDir\plugins\pdf_viewer.lua",
    "$configDir\plugins\podman_manager.lua",
    "$configDir\plugins\port_forward.lua",
    "$configDir\plugins\pptx_engine.py",
    "$configDir\plugins\pptx_viewer.lua",
    "$configDir\plugins\premium_splits.lua",
    "$configDir\plugins\problem_tags.json",
    "$configDir\plugins\project_lsp_scanner.lua",
    "$configDir\plugins\recent_oa_feed.json",
    "$configDir\plugins\resource_monitor.lua",
    "$configDir\plugins\smart_indent.lua",
    "$configDir\plugins\snippets.lua",
    "$configDir\plugins\splash_art.lua",
    "$configDir\plugins\split_editor_buttons.lua",
    "$configDir\plugins\sql_studio.lua",
    "$configDir\plugins\tempfiles_manager.lua",
    "$configDir\plugins\terraform_visualizer.lua",
    "$configDir\plugins\theme_fx.lua",
    "$configDir\plugins\toggle_terminal.lua",
    "$configDir\plugins\treeview.lua",
    "$configDir\plugins\utf16_support.lua",
    "$configDir\plugins\virtual_codespace_fs.lua",
    "$configDir\plugins\vscode_compat.lua",
    "$configDir\plugins\workspace.lua",
    "$configDir\plugins\youtube_player.lua",
    "$configDir\scripts\.awesome_mcp_cache.json",
    "$configDir\scripts\ai_api_bridge.py",
    "$configDir\scripts\ai_bridge_daemon.py",
    "$configDir\scripts\ai_bridge_client.py",
    "$configDir\scripts\.ai_daemon_state.json",
    "$configDir\scripts\.ai_daemon_spawn.lock",
    "$configDir\scripts\ai_checkpoint_bridge.py",
    "$configDir\scripts\ai_memory.py",
    "$configDir\scripts\ai_worktree_bridge.py",
    "$configDir\scripts\colab_notebook_parser.py",
    "$configDir\scripts\crewai_litexl_bridge.py",
    "$configDir\scripts\gen_splash_art.py",
    "$configDir\scripts\ghost_text_groq.py",
    "$configDir\scripts\github_marketplace.py",
    "$configDir\scripts\image_embedder.py",
    "$configDir\scripts\image_generator.py",
    "$configDir\scripts\leetcode_api.py",
    "$configDir\scripts\live_fetch.py",
    "$configDir\scripts\local_skills.json",
    "$configDir\scripts\localtunnel_bridge.js",
    "$configDir\scripts\marketplace_skills_db.json",
    "$configDir\scripts\mcp_catalog_cache.json",
    "$configDir\scripts\mcp_config.json",
    "$configDir\scripts\mongodb_bridge.py",
    "$configDir\scripts\ollama_model_cache.json",
    "$configDir\scripts\package-lock.json",
    "$configDir\scripts\package.json",
    "$configDir\scripts\pptx_presenter_bridge.py",
    "$configDir\scripts\remote_lsp_proxy.py",
    "$configDir\scripts\resources.json",
    "$configDir\scripts\run_agy_prompt.py",
    "$configDir\scripts\setup_google_workspace_mcp.py",
    "$configDir\scripts\setup_sql_sandbox.py",
    "$configDir\scripts\silero_vad_16k_op15.onnx",
    "$configDir\scripts\snap_detector_bridge.py",
    "$configDir\scripts\snap_features.py",
    "$configDir\scripts\snap_ml_model.npz",
    "$configDir\scripts\sources_config.json",
    "$configDir\scripts\sql_studio_bridge.py",
    "$configDir\scripts\sync_official_snippets.py",
    "$configDir\scripts\train_snap_model.py",
    "$configDir\scripts\voice_tts_bridge.py",
    "$configDir\scripts\voice_typing_bridge.py",
    "$configDir\scripts\voice_win_speech.ps1"
)

# Sub-directories installed by LazyLite
$subDirs = @(
    "$configDir\plugins\lsp",
    "$configDir\plugins\widget",
    "$configDir\plugins\lintplus",
    "$configDir\plugins\loader_games",
    "$configDir\plugins\toggle_terminal",
    "$configDir\plugins\tunnel_monitor",
    "$configDir\plugins\python_runtime",
    "$configDir\plugins\ai_project_visualizer",
    "$configDir\plugins\yt_player",
    "$configDir\scripts\python_plot_hook",
    "$configDir\snippets_official",
    "$configDir\libraries",
    "$configDir\codespaces"
)

foreach ($dir in $subDirs) {
    if (Test-Path -LiteralPath $dir) {
        Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "[-] Removed $(Split-Path $dir -Leaf) directory" -ForegroundColor Gray
    }
}

foreach ($file in $files) {
    if (Test-Path -LiteralPath $file) {
        Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
        Write-Host "[-] Removed $(Split-Path $file -Leaf)" -ForegroundColor Gray
    }
}

# Automatically clean init.lua
$initFile = "$configDir\init.lua"
if (Test-Path -LiteralPath $initFile) {
    $initContent = Get-Content -LiteralPath $initFile -Raw
    $marker = "-- [[ LazyLite Configuration ]]"
    $guardMarker = "_mossy_init_loaded"
    $apiMarker = "-- [[ LazyLite API Fallback ]]"
    if ($initContent -and ($initContent.Contains($marker) -or $initContent.Contains($guardMarker) -or $initContent.Contains($apiMarker))) {
        Copy-Item -LiteralPath $initFile -Destination "$configDir\init.lua.bak" -Force
        Write-Host "[+] Created safety backup at $configDir\init.lua.bak" -ForegroundColor Green

        $cleaned = $initContent -replace '(?s)--\s*\[\[\s*LazyLite Configuration\s*\]\].*?--\s*\[\[\s*End LazyLite Configuration\s*\]\]\s*', ''
        if ($cleaned.Contains($marker)) {
            $cleaned = $cleaned -replace '(?s)--\s*\[\[\s*LazyLite Configuration\s*\]\].*', ''
        }
        $cleaned = $cleaned -replace '(?s)--\s*\[\[\s*LazyLite API Fallback\s*\]\]\s*(?:config\.ai_sidebar[^\r\n]*\r?\n?)*', ''
        Set-Content -LiteralPath $initFile -Value $cleaned.Trim() -Encoding utf8
        Write-Host "[+] Automatically removed LazyLite block from init.lua" -ForegroundColor Green
    }
}

if (Test-Path -LiteralPath "$configDir\scripts\ai_api_keys.json") {
    Write-Host "[*] Preserved $configDir\scripts\ai_api_keys.json (delete manually if desired)." -ForegroundColor Yellow
}

Write-Host ""
Write-Host "==================================================================" -ForegroundColor Green
Write-Host "  Uninstallation complete! Restart Lite-XL." -ForegroundColor Green
Write-Host "==================================================================" -ForegroundColor Green
Write-Host ""
if (-not $Unattended) {
    Read-Host "Press Enter to exit"
}
