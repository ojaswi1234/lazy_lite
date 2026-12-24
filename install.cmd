@echo off
setlocal enabledelayedexpansion

:: ==============================================================================
:: LazyLite Configuration & Auto-Setup Installer (Windows Command Prompt / Batch)
:: Space-resilient, non-blocking, unattended-capable batch installer.
:: ==============================================================================

if defined LITE_USERDIR (
    set "CONFIG_DIR=%LITE_USERDIR%"
) else (
    set "CONFIG_DIR=%USERPROFILE%\.config\lite-xl"
)
set "SRC_DIR=%~dp0"
set "UNATTENDED=0"
set "SKIP_LITE=0"
set "SKIP_AGY=0"
set "SKIP_LEETCODE=0"
set "SKIP_MONGO=0"
set "SKIP_SQL=0"
set "SKIP_LSP=0"

:: Parse command-line flags
for %%a in (%*) do (
    if /i "%%a"=="/y" set "UNATTENDED=1"
    if /i "%%a"=="-y" set "UNATTENDED=1"
    if /i "%%a"=="/yes" set "UNATTENDED=1"
    if /i "%%a"=="--yes" set "UNATTENDED=1"
    if /i "%%a"=="/q" set "UNATTENDED=1"
    if /i "%%a"=="-q" set "UNATTENDED=1"
    if /i "%%a"=="/silent" set "UNATTENDED=1"
    if /i "%%a"=="--silent" set "UNATTENDED=1"
    if /i "%%a"=="/unattended" set "UNATTENDED=1"
    if /i "%%a"=="--unattended" set "UNATTENDED=1"
    if /i "%%a"=="--skip-lite" set "SKIP_LITE=1"
    if /i "%%a"=="-SkipLiteXl" set "SKIP_LITE=1"
    if /i "%%a"=="--skip-agy" set "SKIP_AGY=1"
    if /i "%%a"=="-SkipAgy" set "SKIP_AGY=1"
    if /i "%%a"=="--skip-leetcode" set "SKIP_LEETCODE=1"
    if /i "%%a"=="-SkipLeetcode" set "SKIP_LEETCODE=1"
    if /i "%%a"=="--skip-mongo" set "SKIP_MONGO=1"
    if /i "%%a"=="-SkipMongo" set "SKIP_MONGO=1"
    if /i "%%a"=="--skip-sql" set "SKIP_SQL=1"
    if /i "%%a"=="-SkipSqlStudio" set "SKIP_SQL=1"
    if /i "%%a"=="--skip-lsp" set "SKIP_LSP=1"
    if /i "%%a"=="-SkipLsp" set "SKIP_LSP=1"
)

if "%CI%"=="true" set "UNATTENDED=1"
if "%GITHUB_ACTIONS%"=="true" set "UNATTENDED=1"

echo ==========================================
echo    LazyLite Configuration Installer
echo ==========================================
echo [*] Welcome to the LazyLite Installer!
echo [+] Transforming your Lite-XL into a modern powerhouse...
if "%UNATTENDED%"=="1" echo [*] Running in unattended auto-setup mode.
echo ------------------------------------------------------------------
echo [!] Note: AI Sidebar and Auto-Healer default to API mode if Antigravity CLI ^(agy^) is not installed.
echo ------------------------------------------------------------------
echo.

:: 1. Check Lite-XL
if "%SKIP_LITE%"=="0" (
    set "LITE_FOUND=0"
    where lite-xl >nul 2>nul && set "LITE_FOUND=1"
    if exist "%ProgramFiles%\Lite XL\lite-xl.exe" set "LITE_FOUND=1"
    if exist "%ProgramFiles(x86)%\Lite XL\lite-xl.exe" set "LITE_FOUND=1"
    if exist "%LOCALAPPDATA%\Programs\Lite XL\lite-xl.exe" set "LITE_FOUND=1"
    if "!LITE_FOUND!"=="0" (
        set "install_lite=y"
        if "%UNATTENDED%"=="0" (
            set /p "install_lite=Lite-XL is not found. Download and install it automatically? (y/n) [default: y]: "
            if "!install_lite!"=="" set "install_lite=y"
        )
        if /i "!install_lite!"=="y" (
            echo Downloading Lite-XL setup...
            curl -L --connect-timeout 15 -o "%TEMP%\LiteXL-setup.exe" https://github.com/lite-xl/lite-xl/releases/download/v2.1.8/LiteXL-v2.1.8-addons-x86_64-setup.exe >nul 2>nul
            if not exist "%TEMP%\LiteXL-setup.exe" (
                echo Curl failed. Trying PowerShell fallback...
                powershell -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; Invoke-RestMethod -Uri 'https://github.com/lite-xl/lite-xl/releases/download/v2.1.8/LiteXL-v2.1.8-addons-x86_64-setup.exe' -OutFile '%TEMP%\LiteXL-setup.exe' -ErrorAction Stop" >nul 2>nul
            )
            if exist "%TEMP%\LiteXL-setup.exe" (
                echo Running Lite-XL installer silently...
                start /wait "" "%TEMP%\LiteXL-setup.exe" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART
            ) else (
                echo WARNING: Download failed. Placing configuration in %CONFIG_DIR%.
            )
        )
    )
)

:: 1.5. Check GitHub CLI (gh)
where gh >nul 2>nul
if %errorlevel% neq 0 (
    where winget >nul 2>nul
    if !errorlevel! equ 0 (
        set "install_gh=y"
        if "%UNATTENDED%"=="0" (
            set /p "install_gh=GitHub CLI (gh) not found. Install via winget? (y/n) [default: y]: "
            if "!install_gh!"=="" set "install_gh=y"
        )
        if /i "!install_gh!"=="y" (
            echo Installing GitHub CLI ^(gh^) via winget...
            winget install --id GitHub.cli --accept-source-agreements --accept-package-agreements --silent >nul 2>nul
        )
    )
)

:: 1.6. Check Node.js and npx (Needed for TS/JS LSP, Smithery & MCP Tools)
where npx >nul 2>nul
if %errorlevel% neq 0 (
    if "%SKIP_LSP%"=="0" (
        where winget >nul 2>nul
        if !errorlevel! equ 0 (
            set "install_node=y"
            if "%UNATTENDED%"=="0" (
                set /p "install_node=Node.js not detected. Install Node.js LTS via winget? (y/n) [default: y]: "
                if "!install_node!"=="" set "install_node=y"
            )
            if /i "!install_node!"=="y" (
                echo Installing Node.js LTS via winget...
                winget install -e --id OpenJS.NodeJS.LTS --accept-source-agreements --accept-package-agreements --silent >nul 2>nul
            )
        ) else (
            echo [!] Notice: 'npx' / Node.js not detected in PATH.
        )
    ) else (
        echo [!] Notice: 'npx' / Node.js not detected in PATH.
    )
) else (
    echo [+] Node.js / npx detected for MCP and Smithery tools.
)

:: 1.7. Download Nerd Font for icons
echo Downloading FiraCode Nerd Font...
if not exist "%CONFIG_DIR%\fonts" mkdir "%CONFIG_DIR%\fonts" >nul 2>nul
if not exist "%CONFIG_DIR%\fonts\FiraCodeNerdFont-Regular.ttf" (
    curl -L --connect-timeout 15 -o "%CONFIG_DIR%\fonts\FiraCodeNerdFont-Regular.ttf" "https://github.com/ryanoasis/nerd-fonts/raw/master/patched-fonts/FiraCode/Regular/FiraCodeNerdFont-Regular.ttf" >nul 2>nul
)

:: 1.8. Emoji font check and fallback download
if exist "%WINDIR%\Fonts\seguiemj.ttf" (
    echo [+] Segoe UI Emoji detected on system.
) else (
    if not exist "%CONFIG_DIR%\fonts\NotoColorEmoji.ttf" (
        echo Downloading NotoColorEmoji as fallback...
        curl -L --connect-timeout 15 -o "%CONFIG_DIR%\fonts\NotoColorEmoji.ttf" "https://github.com/googlefonts/noto-emoji/raw/main/fonts/NotoColorEmoji.ttf" >nul 2>nul
    )
)

:: 2. Check Antigravity CLI
set "AGY_INSTALLED=true"
if "%SKIP_AGY%"=="0" (
    where agy >nul 2>nul
    if !errorlevel! neq 0 (
        set "install_agy=y"
        if "%UNATTENDED%"=="0" (
            set /p "install_agy=Antigravity CLI (agy) is not installed. Do you want to install it automatically? (y/n) [default: y]: "
            if "!install_agy!"=="" set "install_agy=y"
        )
        if /i "!install_agy!"=="y" (
            echo Installing Antigravity CLI...
            curl -fsSL --connect-timeout 15 https://antigravity.google/cli/install.cmd -o "%TEMP%\install_agy.cmd" 2>nul
            if not exist "%TEMP%\install_agy.cmd" (
                powershell -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; Invoke-RestMethod -Uri 'https://antigravity.google/cli/install.cmd' -OutFile '%TEMP%\install_agy.cmd' -ErrorAction SilentlyContinue" >nul 2>nul
            )
            if exist "%TEMP%\install_agy.cmd" (
                call "%TEMP%\install_agy.cmd"
                del "%TEMP%\install_agy.cmd" >nul 2>nul
            )
        ) else (
            set "AGY_INSTALLED=false"
        )
    )
)

:: 3. Optional Features Setup
set "SETUP_LEETCODE=y"
if "%SKIP_LEETCODE%"=="1" (
    set "SETUP_LEETCODE=n"
) else if "%UNATTENDED%"=="0" (
    set /p "setup_lc=Do you want to setup LeetCode plugin & assessment suite? (y/n) [default: y]: "
    if /i "!setup_lc!"=="n" set "SETUP_LEETCODE=n"
)

set "SETUP_MONGO=y"
if "%SKIP_MONGO%"=="1" (
    set "SETUP_MONGO=n"
) else if "%UNATTENDED%"=="0" (
    set /p "setup_mg=Do you want to setup MongoDB Explorer plugin? (y/n) [default: y]: "
    if /i "!setup_mg!"=="n" set "SETUP_MONGO=n"
)

set "SETUP_SQL=y"
if "%SKIP_SQL%"=="1" (
    set "SETUP_SQL=n"
) else if "%UNATTENDED%"=="0" (
    set /p "setup_sql=Do you want to setup SQL Studio plugin & DB drivers? (y/n) [default: y]: "
    if /i "!setup_sql!"=="n" set "SETUP_SQL=n"
)

:: Locate real Python 3 runtime (skip WindowsApps stub)
set "PY_CMD="
call :find_python
if not defined PY_CMD (
    where winget >nul 2>nul
    if !errorlevel! equ 0 (
        set "install_py=y"
        if "%UNATTENDED%"=="0" (
            set /p "install_py=Python 3 not detected. Install Python 3.12 via winget? (y/n) [default: y]: "
            if "!install_py!"=="" set "install_py=y"
        )
        if /i "!install_py!"=="y" (
            echo Installing Python 3.12 via winget...
            winget install -e --id Python.Python.3.12 --accept-source-agreements --accept-package-agreements --silent >nul 2>nul
            call :find_python
        )
    )
)

if defined PY_CMD (
    if /i "!SETUP_LEETCODE!"=="y" (
        echo Installing optional LeetCode browser-cookie dependency...
        !PY_CMD! -m pip install browser_cookie3 --quiet --disable-pip-version-check >nul 2>nul
    )
    if /i "!SETUP_MONGO!"=="y" (
        !PY_CMD! -m pip install pymongo --quiet --disable-pip-version-check >nul 2>nul
    )
    if /i "!SETUP_SQL!"=="y" (
        echo Installing SQL Studio database drivers ^& SQL formatter...
        !PY_CMD! -m pip install psycopg2-binary sqlparse pymysql duckdb --quiet --disable-pip-version-check >nul 2>nul
        !PY_CMD! -m pip install pyodbc --quiet --disable-pip-version-check >nul 2>nul
    )
    echo Installing Core AI, Memory Tree, PDF, PPTX, OCR, YouTube ^& Voice Dependencies...
    !PY_CMD! -m pip install requests httpx anyio pydantic pypdfium2 pypdf pymupdf python-pptx Pillow pyfiglet numpy sounddevice onnxruntime yt-dlp opencv-python rapidocr-onnxruntime google-auth-oauthlib --quiet --disable-pip-version-check >nul 2>nul
    !PY_CMD! -m pip install langchain-core langchain-google-genai langchain-groq langchain-openai langchain-anthropic langgraph langgraph-checkpoint-sqlite groq openai anthropic mcp langchain-mcp-adapters graphifyy duckduckgo-search psutil google-genai --quiet --disable-pip-version-check >nul 2>nul
) else (
    echo [!] Notice: System Python 3 not found. Bundled runtime will be used where possible.
)

if /i "!SETUP_MONGO!"=="y" (
    where mongosh >nul 2>nul
    if !errorlevel! neq 0 (
        where winget >nul 2>nul
        if !errorlevel! equ 0 (
            echo Installing official MongoDB Shell via winget...
            winget install -e --id MongoDB.mongosh --accept-source-agreements --accept-package-agreements --silent >nul 2>nul
        )
        where mongosh >nul 2>nul
        if !errorlevel! neq 0 (
            if exist "%LOCALAPPDATA%\Programs\mongosh\mongosh.exe" (
                echo Found standalone mongosh in %LOCALAPPDATA%\Programs\mongosh.
            ) else (
                where npm >nul 2>nul
                if !errorlevel! equ 0 (
                    echo Installing MongoDB Shell ^(mongosh^) via npm...
                    call npm install -g mongosh --silent >nul 2>nul
                )
            )
        )
    )
)

echo Installing Lite-XL Mossy Configuration...

if not exist "%CONFIG_DIR%\plugins" mkdir "%CONFIG_DIR%\plugins" >nul 2>nul
if not exist "%CONFIG_DIR%\colors"  mkdir "%CONFIG_DIR%\colors"  >nul 2>nul
if not exist "%CONFIG_DIR%\fonts"   mkdir "%CONFIG_DIR%\fonts"   >nul 2>nul
if not exist "%CONFIG_DIR%\scripts" mkdir "%CONFIG_DIR%\scripts" >nul 2>nul
if not exist "%CONFIG_DIR%\attachments" mkdir "%CONFIG_DIR%\attachments" >nul 2>nul
if not exist "%CONFIG_DIR%\libraries" mkdir "%CONFIG_DIR%\libraries" >nul 2>nul

:: Copy core overrides & libraries
if exist "%SRC_DIR%core\" xcopy /y /e /q "%SRC_DIR%core\*" "%CONFIG_DIR%\core\" >nul 2>nul
if exist "%SRC_DIR%libraries\" xcopy /y /e /q "%SRC_DIR%libraries\*" "%CONFIG_DIR%\libraries\" >nul 2>nul

:: Copy runtime plugin files (.lua, .json, .py, .exe), skipping dev scratch scripts
for %%f in ("%SRC_DIR%plugins\*.lua" "%SRC_DIR%plugins\*.json" "%SRC_DIR%plugins\*.py" "%SRC_DIR%plugins\*.exe") do (
    if exist "%%f" (
        set "SKIP_P=0"
        for %%s in (add_tool_args.py add_tool_logic.py draft.py expand_mcp_db.py fix_btns.py fix_diff.py fix_diff2.py fix_diff3.py fix_diff4.py fix_final.py fix_indent.py fix_install.py fix_out_file.py fix_py_installed.py fix_py_payload.py fix_stream.py fix_syntax.py fix_title.py migrate_mcp2.py migrate_mcp_async.py migrate_nodes.py replace_funcs.py replace_mcp.py replace_mcp2.py restore_marketplace_full.py scratch_replace.py update_tool_env.py update_tools.py) do (
            if /i "%%~nxf"=="%%s" set "SKIP_P=1"
        )
        if /i "!SETUP_LEETCODE!"=="n" (
            for %%l in (leetcode.lua leetcode_assessment.lua company_tags.json problem_tags.json company_scores.json recent_oa_feed.json) do (
                if /i "%%~nxf"=="%%l" set "SKIP_P=1"
            )
        )
        if /i "!SETUP_MONGO!"=="n" if /i "%%~nxf"=="mongodb_explorer.lua" set "SKIP_P=1"
        if /i "!SETUP_SQL!"=="n" if /i "%%~nxf"=="sql_studio.lua" set "SKIP_P=1"
        if "!SKIP_P!"=="0" copy /y "%%f" "%CONFIG_DIR%\plugins\" >nul
    )
)

:: Copy color schemes
copy /y "%SRC_DIR%colors\*.lua" "%CONFIG_DIR%\colors\" >nul 2>nul

:: Copy bundled fonts
copy /y "%SRC_DIR%fonts\*.ttf" "%CONFIG_DIR%\fonts\" >nul 2>nul
copy /y "%SRC_DIR%fonts\*.otf" "%CONFIG_DIR%\fonts\" >nul 2>nul

:: Copy top-level scripts (never copy ai_api_keys.json; preserve existing user configs/caches; skip node_modules/__pycache__)
if exist "%SRC_DIR%scripts\" (
    for %%f in ("%SRC_DIR%scripts\*") do (
        set "SKIP_S=0"
        if /i "%%~nxf"=="ai_api_keys.json" set "SKIP_S=1"
        if /i "!SETUP_LEETCODE!"=="n" if /i "%%~nxf"=="leetcode_api.py" set "SKIP_S=1"
        if /i "!SETUP_MONGO!"=="n" if /i "%%~nxf"=="mongodb_bridge.py" set "SKIP_S=1"
        if /i "!SETUP_SQL!"=="n" if /i "%%~nxf"=="sql_studio_bridge.py" set "SKIP_S=1"
        for %%c in (sources_config.json mcp_config.json local_skills.json ollama_model_cache.json mcp_catalog_cache.json) do (
            if /i "%%~nxf"=="%%c" (
                if exist "%CONFIG_DIR%\scripts\%%~nxf" set "SKIP_S=1"
            )
        )
        if "!SKIP_S!"=="0" copy /y "%%f" "%CONFIG_DIR%\scripts\" >nul 2>nul
    )
    if exist "%SRC_DIR%scripts\python_plot_hook\" (
        if not exist "%CONFIG_DIR%\scripts\python_plot_hook" mkdir "%CONFIG_DIR%\scripts\python_plot_hook" >nul 2>nul
        for %%h in ("%SRC_DIR%scripts\python_plot_hook\*") do (
            if /i not "%%~xh"==".pyc" copy /y "%%h" "%CONFIG_DIR%\scripts\python_plot_hook\" >nul 2>nul
        )
    )
)

:: Copy sub-directories (third-party and custom plugins)
for %%d in (lsp widget lintplus loader_games toggle_terminal tunnel_monitor python_runtime ai_project_visualizer yt_player) do (
    if exist "%SRC_DIR%plugins\%%d" xcopy /e /i /y /q "%SRC_DIR%plugins\%%d" "%CONFIG_DIR%\plugins\%%d\" >nul 2>nul
)
:: Remove non-Windows ELF binary from toggle_terminal on Windows installs
if exist "%CONFIG_DIR%\plugins\toggle_terminal\lite-pty\lite-pty" (
    del /f /q "%CONFIG_DIR%\plugins\toggle_terminal\lite-pty\lite-pty" >nul 2>nul
)
if exist "%SRC_DIR%model_cache.json" copy /y "%SRC_DIR%model_cache.json" "%CONFIG_DIR%\model_cache.json" >nul 2>nul
if exist "%SRC_DIR%snippets_official\" xcopy /e /i /y /q "%SRC_DIR%snippets_official" "%CONFIG_DIR%\snippets_official\" >nul 2>nul
echo [+] Copied plugins, scripts, fonts, and color schemes.

:: Install WSL Wrapper if WSL is present
wsl.exe -l >nul 2>nul
if %ERRORLEVEL% equ 0 (
    set "WSL_SRC="
    if exist "%SRC_DIR%lite-xl-wsl" if not exist "%SRC_DIR%lite-xl-wsl\" set "WSL_SRC=%SRC_DIR%lite-xl-wsl"
    if not defined WSL_SRC if exist "%SRC_DIR%lite-xl-wsl\lite-xl-wsl-wrapper" set "WSL_SRC=%SRC_DIR%lite-xl-wsl\lite-xl-wsl-wrapper"
    if defined WSL_SRC (
        echo Installing WSL interop wrapper...
        type "!WSL_SRC!" | wsl -u root bash -c "tr -d '\r' > /usr/local/bin/lite-xl && chmod +x /usr/local/bin/lite-xl"
        if !ERRORLEVEL! equ 0 (
            echo [+] WSL wrapper for lite-xl installed successfully.
        ) else (
            echo [-] Could not automatically install WSL wrapper.
        )
    )
)

:: Copy Antigravity custom skills
set "GEMINI_CONFIG_DIR=%USERPROFILE%\.gemini\config"
if exist "%SRC_DIR%skills" (
    if not exist "%GEMINI_CONFIG_DIR%\skills" mkdir "%GEMINI_CONFIG_DIR%\skills" >nul 2>nul
    xcopy /e /i /y /q "%SRC_DIR%skills" "%GEMINI_CONFIG_DIR%\skills\" >nul 2>nul
    echo [+] Copied custom Antigravity skills.
)

:: Update init.lua safely
set "INIT_FILE=%CONFIG_DIR%\init.lua"
set "MARKER=-- [[ LazyLite Configuration ]]"
set "GUARD_MARKER=_mossy_init_loaded"

if not exist "%INIT_FILE%" (
    if exist "%SRC_DIR%init.lua" (
        copy /y "%SRC_DIR%init.lua" "%INIT_FILE%" >nul
    ) else (
        type "%SRC_DIR%init_append.lua" > "%INIT_FILE%"
    )
    echo [+] Initialized init.lua with LazyLite configuration.
) else (
    set "INIT_HAS_MARKER=0"
    findstr /c:"%MARKER%" "%INIT_FILE%" >nul 2>nul && set "INIT_HAS_MARKER=1"
    findstr /c:"%GUARD_MARKER%" "%INIT_FILE%" >nul 2>nul && set "INIT_HAS_MARKER=1"
    if "!INIT_HAS_MARKER!"=="0" (
        echo. >> "%INIT_FILE%"
        type "%SRC_DIR%init_append.lua" >> "%INIT_FILE%"
        echo [+] Appended LazyLite configuration to init.lua.
    ) else (
        echo [+] LazyLite configuration already present in init.lua.
    )
)

set "API_FALLBACK_MARKER=-- [[ LazyLite API Fallback ]]"
findstr /c:"!API_FALLBACK_MARKER!" "%INIT_FILE%" >nul 2>nul
if !errorlevel! neq 0 (
    echo. >> "%INIT_FILE%"
    echo !API_FALLBACK_MARKER! >> "%INIT_FILE%"
    echo config.ai_sidebar = config.ai_sidebar or {} >> "%INIT_FILE%"
    echo config.ai_sidebar.active_tool = "cloud_api" >> "%INIT_FILE%"
    echo [+] Configured AI Sidebar to default to API Mode ^(cloud_api^).
)

:: Auto-configure LSP servers when enabled
if "%SKIP_LSP%"=="0" (
    echo Auto-configuring Language Servers ^(LSP^) for detected toolchains...
    if defined PY_CMD (
        where pyright-langserver >nul 2>nul
        if !errorlevel! neq 0 !PY_CMD! -m pip install pyright ruff --quiet --disable-pip-version-check >nul 2>nul
    )
    where npm >nul 2>nul
    if !errorlevel! equ 0 (
        where typescript-language-server >nul 2>nul
        if !errorlevel! neq 0 call npm install -g typescript typescript-language-server --silent >nul 2>nul
    )
    where go >nul 2>nul
    if !errorlevel! equ 0 (
        where gopls >nul 2>nul
        if !errorlevel! neq 0 go install golang.org/x/tools/gopls@latest >nul 2>nul
    )
    where rustup >nul 2>nul
    if !errorlevel! equ 0 (
        where rust-analyzer >nul 2>nul
        if !errorlevel! neq 0 rustup component add rust-analyzer >nul 2>nul
    )
    where java >nul 2>nul
    if !errorlevel! equ 0 (
        if not exist "%CONFIG_DIR%\jdtls\bin\jdtls.bat" (
            echo Installing Java LSP ^(Eclipse JDTLS^)...
            powershell -NoProfile -Command "try { $n = (Invoke-RestMethod -Uri 'https://download.eclipse.org/jdtls/snapshots/latest.txt' -TimeoutSec 20).Trim(); if ($n -match '\.tar\.gz$') { $t = Join-Path $env:TEMP $n; Invoke-RestMethod -Uri ('https://download.eclipse.org/jdtls/snapshots/' + $n) -OutFile $t -TimeoutSec 120; New-Item -ItemType Directory -Force -Path '%CONFIG_DIR%\jdtls' | Out-Null; tar.exe -xzf $t -C '%CONFIG_DIR%\jdtls' 2>$null; Remove-Item -LiteralPath $t -Force -ErrorAction SilentlyContinue } } catch {}" >nul 2>nul
        )
    )
    where gcc >nul 2>nul
    if !errorlevel! neq 0 (
        where winget >nul 2>nul
        if !errorlevel! equ 0 (
            echo Installing C/C++ Compiler Toolchain ^(WinLibs GCC/G++^)...
            winget install -e --id BrechtSanders.WinLibs.POSIX.UCRT --accept-source-agreements --accept-package-agreements --silent >nul 2>nul
        )
    )
    where clangd >nul 2>nul
    if !errorlevel! neq 0 (
        where winget >nul 2>nul
        if !errorlevel! equ 0 (
            echo Installing C/C++ LSP ^(LLVM clangd^)...
            winget install -e --id LLVM.clangd --accept-source-agreements --accept-package-agreements --silent >nul 2>nul
        )
    )
)

:: Setup Verification Summary
echo.
echo === Setup Verification Summary ===
set "LITE_STATUS=NOT FOUND"
where lite-xl >nul 2>nul && set "LITE_STATUS=OK"
if exist "%ProgramFiles%\Lite XL\lite-xl.exe" set "LITE_STATUS=OK"
if exist "%ProgramFiles(x86)%\Lite XL\lite-xl.exe" set "LITE_STATUS=OK"
if exist "%LOCALAPPDATA%\Programs\Lite XL\lite-xl.exe" set "LITE_STATUS=OK"
set "PY_STATUS=MISSING"
if defined PY_CMD set "PY_STATUS=OK (!PY_CMD!)"
set /a PLUG_COUNT=0
for %%p in ("%CONFIG_DIR%\plugins\*.lua") do set /a PLUG_COUNT+=1
set "PY_LSP=-"
where pyright-langserver >nul 2>nul && set "PY_LSP=OK"
where pyright >nul 2>nul && set "PY_LSP=OK"
set "TS_LSP=-"
where typescript-language-server >nul 2>nul && set "TS_LSP=OK"
set "GO_LSP=-"
where gopls >nul 2>nul && set "GO_LSP=OK"
set "RS_LSP=-"
where rust-analyzer >nul 2>nul && set "RS_LSP=OK"
set "JV_LSP=-"
if exist "%CONFIG_DIR%\jdtls\bin\jdtls.bat" set "JV_LSP=OK"
where jdtls >nul 2>nul && set "JV_LSP=OK"
set "C_LSP=-"
where clangd >nul 2>nul && set "C_LSP=OK"
echo   Lite-XL binary : %LITE_STATUS%
echo   Python 3       : %PY_STATUS%
echo   Plugins synced : %PLUG_COUNT% Lua plugins in %CONFIG_DIR%\plugins
echo   Init config    : %INIT_FILE%
echo   LSP Readiness  : Python=%PY_LSP%, TS/JS=%TS_LSP%, Go=%GO_LSP%, Rust=%RS_LSP%, Java=%JV_LSP%, C/C++=%C_LSP%

echo.
echo ==================================================================
echo   Installation complete! Restart Lite-XL to enjoy LazyLite.
echo ==================================================================
echo.
echo Tip: Run 'agy install' once in a terminal to configure the AI backend.
echo.
if "%UNATTENDED%"=="0" pause
exit /b 0

:find_python
for %%c in ("python" "python3" "py -3" "C:\Python314\python.exe" "C:\Python313\python.exe" "C:\Python312\python.exe" "C:\Python311\python.exe" "%LOCALAPPDATA%\Programs\Python\Python314\python.exe" "%LOCALAPPDATA%\Programs\Python\Python313\python.exe" "%LOCALAPPDATA%\Programs\Python\Python312\python.exe" "%LOCALAPPDATA%\Programs\Python\Python311\python.exe") do (
    if not defined PY_CMD (
        set "CAND=%%~c"
        echo "!CAND!" | findstr /i "WindowsApps" >nul 2>nul
        if !errorlevel! neq 0 (
            %%~c -c "import sys; sys.exit(0 if sys.version_info[0]==3 else 1)" >nul 2>nul
            if !errorlevel! equ 0 set "PY_CMD=%%~c"
        )
    )
)
exit /b 0
