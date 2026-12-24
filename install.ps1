# ==============================================================================
# LazyLite Configuration & Auto-Setup Installer (PowerShell)
# High-reliability bootstrap supporting unattended CI, GitHub Actions,
# space-resilient paths, Python alias detection, and safe configuration.
# ==============================================================================

param(
    [switch]$Unattended,
    [switch]$Force,
    [switch]$SkipLiteXl,
    [switch]$SkipAgy,
    [switch]$SkipLeetcode,
    [switch]$SkipMongo,
    [switch]$SkipSqlStudio,
    [switch]$SkipLsp
)

$ErrorActionPreference = "Continue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# Auto-detect non-interactive environments (CI, GitHub Actions, background tasks)
if ($env:CI -eq "true" -or $env:GITHUB_ACTIONS -eq "true" -or [Console]::IsInputRedirected) {
    $Unattended = $true
}

# Resolve Config Directory safely (respects LITE_USERDIR if set)
$configDir = if (-not [string]::IsNullOrWhiteSpace($env:LITE_USERDIR)) { $env:LITE_USERDIR } else { "$env:USERPROFILE\.config\lite-xl" }
$srcDir = $PSScriptRoot

Write-Host "==========================================" -ForegroundColor Green
Write-Host "   LazyLite Configuration Installer       " -ForegroundColor Green
Write-Host "==========================================" -ForegroundColor Green
Write-Host ""
Write-Host "[*] Welcome to the LazyLite Installer! [*]" -ForegroundColor DarkGreen
Write-Host "[+] Transforming your Lite-XL into a modern powerhouse... [+]" -ForegroundColor Gray
if ($Unattended) {
    Write-Host "[*] Running in unattended auto-setup mode." -ForegroundColor Cyan
}
Write-Host "------------------------------------------------------------------" -ForegroundColor DarkGray
Write-Host "[!] Note: AI Sidebar and Auto-Healer default to API mode if Antigravity CLI (agy) is not installed." -ForegroundColor Yellow
Write-Host "------------------------------------------------------------------" -ForegroundColor DarkGray
Write-Host ""

function Animate-Progress {
    param([string]$Msg)
    Write-Host ">> $Msg" -ForegroundColor Cyan
    if ($Unattended) {
        Write-Host "  [==============================] OK" -ForegroundColor Green
    } else {
        Write-Host "  [" -NoNewline -ForegroundColor Green
        for ($i=0; $i -lt 30; $i++) {
            Write-Host "=" -NoNewline -ForegroundColor DarkGreen
            Start-Sleep -Milliseconds 10
        }
        Write-Host "] OK" -ForegroundColor Green
    }
}

# Helper to safely download files with timeout and error handling
function Safe-Download {
    param([string]$Url, [string]$OutPath, [string]$Desc)
    try {
        $parent = Split-Path -Parent $OutPath
        if (-not (Test-Path -LiteralPath $parent)) {
            New-Item -ItemType Directory -Force -Path $parent | Out-Null
        }
        Invoke-RestMethod -Uri $Url -OutFile $OutPath -TimeoutSec 120 -ErrorAction Stop
        Write-Host "[+] Downloaded $Desc" -ForegroundColor Gray
        return $true
    } catch {
        Write-Host "[-] Notice: Could not download $Desc ($($_.Exception.Message)). Continuing with fallback..." -ForegroundColor Yellow
        return $false
    }
}

function Refresh-EnvPath {
    $machinePath = [Environment]::GetEnvironmentVariable("Path", "Machine")
    $userPath    = [Environment]::GetEnvironmentVariable("Path", "User")
    $env:Path    = ($machinePath, $userPath | Where-Object { $_ }) -join ";"
}

# Handle piped in-memory execution (clone repo or download zip if running directly from irm | iex)
if (-not (Test-Path -LiteralPath "$srcDir\plugins")) {
    $tempCloneDir = "$env:TEMP\lazylite-bootstrap-$([System.Guid]::NewGuid().ToString().Substring(0,8))"
    Write-Host "[*] Fetching LazyLite setup bundle from GitHub..." -ForegroundColor Cyan
    $gitCmd = Get-Command "git" -ErrorAction SilentlyContinue
    if (-not $gitCmd) {
        $wg = Get-Command "winget" -ErrorAction SilentlyContinue
        if ($wg) {
            Write-Host "[*] Installing Git automatically..." -ForegroundColor Cyan
            try { winget install -e --id Git.Git --accept-source-agreements --accept-package-agreements --silent | Out-Null; Refresh-EnvPath } catch {}
            $gitCmd = Get-Command "git" -ErrorAction SilentlyContinue
        }
    }
    if ($gitCmd) {
        & git clone --depth 1 https://github.com/ojaswi1234/lazy_lite.git $tempCloneDir 2>$null | Out-Null
    }
    if (-not (Test-Path -LiteralPath "$tempCloneDir\plugins")) {
        $zipPath = "$env:TEMP\lazylite-main.zip"
        if (Safe-Download "https://github.com/ojaswi1234/lazy_lite/archive/refs/heads/main.zip" $zipPath "LazyLite Archive") {
            try {
                Expand-Archive -LiteralPath $zipPath -DestinationPath "$tempCloneDir-zip" -Force
                $extracted = Get-ChildItem -LiteralPath "$tempCloneDir-zip" -Directory | Select-Object -First 1
                if ($extracted -and (Test-Path -LiteralPath "$($extracted.FullName)\plugins")) {
                    $tempCloneDir = $extracted.FullName
                }
            } catch {}
        }
    }
    if (Test-Path -LiteralPath "$tempCloneDir\plugins") {
        $srcDir = $tempCloneDir
    }
}

# 1. Check Lite-XL Installation
if (-not $SkipLiteXl) {
    $liteXlCmd = Get-Command "lite-xl" -ErrorAction SilentlyContinue
    if (-not $liteXlCmd) {
        $stdPaths = @(
            "$env:ProgramFiles\Lite XL\lite-xl.exe",
            "${env:ProgramFiles(x86)}\Lite XL\lite-xl.exe",
            "$env:LOCALAPPDATA\Programs\Lite XL\lite-xl.exe"
        )
        $foundStd = $false
        foreach ($p in $stdPaths) {
            if (Test-Path -LiteralPath $p) {
                $foundStd = $true
                break
            }
        }

        if (-not $foundStd) {
            $installLite = "Y"
            if (-not $Unattended) {
                $installLite = Read-Host "Lite-XL is not found in PATH. Download & install it automatically? (Y/N) [default: Y]"
                if ([string]::IsNullOrWhiteSpace($installLite)) { $installLite = "Y" }
            }
            if ($installLite -match "^[yY]") {
                Write-Host "Downloading Lite-XL installer..."
                $installer = "$env:TEMP\LiteXL-setup.exe"
                $dlOk = Safe-Download "https://github.com/lite-xl/lite-xl/releases/download/v2.1.8/LiteXL-v2.1.8-addons-x86_64-setup.exe" $installer "Lite-XL Setup"
                if ($dlOk -and (Test-Path -LiteralPath $installer)) {
                    Write-Host "Running Lite-XL installer..."
                    Start-Process -FilePath $installer -ArgumentList "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART" -Wait
                    Refresh-EnvPath
                } else {
                    Write-Host "WARNING: Could not download installer. Placing configuration in $configDir." -ForegroundColor Yellow
                }
            } else {
                Write-Host "Lite-XL installation skipped. Configuration will still be placed in $configDir." -ForegroundColor Yellow
            }
        }
    }
}

# 1.5. Check GitHub CLI (gh)
$ghCmd = Get-Command "gh" -ErrorAction SilentlyContinue
if (-not $ghCmd) {
    $wingetCmd = Get-Command "winget" -ErrorAction SilentlyContinue
    if ($wingetCmd) {
        $installGh = "Y"
        if (-not $Unattended) {
            $installGh = Read-Host "GitHub CLI (gh) not found. Install it via winget? (Y/N) [default: Y]"
            if ([string]::IsNullOrWhiteSpace($installGh)) { $installGh = "Y" }
        }
        if ($installGh -match "^[yY]") {
            Write-Host "Installing GitHub CLI (gh) via winget..."
            try {
                winget install --id GitHub.cli --accept-source-agreements --accept-package-agreements --silent
                Refresh-EnvPath
            } catch {}
        }
    }
}

# 1.6. Check Node.js and npx (Needed for TS/JS LSP, Smithery & MCP Tools)
$npxCmd = Get-Command "npx" -ErrorAction SilentlyContinue
if (-not $npxCmd -and -not $SkipLsp) {
    $wgNode = Get-Command "winget" -ErrorAction SilentlyContinue
    if ($wgNode) {
        $installNode = "Y"
        if (-not $Unattended) {
            $installNode = Read-Host "Node.js/npm not found (used for JS/TS LSP & MCP tools). Install Node.js LTS via winget? (Y/N) [default: Y]"
            if ([string]::IsNullOrWhiteSpace($installNode)) { $installNode = "Y" }
        }
        if ($installNode -match "^[yY]") {
            Write-Host "[*] Installing Node.js LTS via winget..." -ForegroundColor Cyan
            try {
                winget install -e --id OpenJS.NodeJS.LTS --accept-source-agreements --accept-package-agreements --silent | Out-Null
                Refresh-EnvPath
                $npxCmd = Get-Command "npx" -ErrorAction SilentlyContinue
            } catch {}
        }
    }
}
if (-not $npxCmd) {
    Write-Host "[!] Notice: 'npx' / Node.js not detected in PATH." -ForegroundColor Yellow
} else {
    Write-Host "[+] Node.js / npx detected for JS/TS LSP, MCP, and Smithery tools." -ForegroundColor Gray
}

# 1.7. Download Nerd Font for icons (Safe fallback)
$fontDir = "$configDir\fonts"
if (-not (Test-Path -LiteralPath $fontDir)) {
    New-Item -ItemType Directory -Force -Path $fontDir | Out-Null
}
$nerdFontFile = "$fontDir\FiraCodeNerdFont-Regular.ttf"
if (-not (Test-Path -LiteralPath $nerdFontFile)) {
    Write-Host "Downloading FiraCode Nerd Font..."
    Safe-Download "https://github.com/ryanoasis/nerd-fonts/raw/master/patched-fonts/FiraCode/Regular/FiraCodeNerdFont-Regular.ttf" $nerdFontFile "FiraCode Nerd Font" | Out-Null
}

# 1.8. Emoji font check and fallback download
$segoeEmoji = "$env:WINDIR\Fonts\seguiemj.ttf"
$notoEmoji  = "$fontDir\NotoColorEmoji.ttf"
if (Test-Path -LiteralPath $segoeEmoji) {
    Write-Host "[+] Segoe UI Emoji detected on system." -ForegroundColor Gray
} elseif (-not (Test-Path -LiteralPath $notoEmoji)) {
    Write-Host "Downloading NotoColorEmoji as supplementary emoji fallback..."
    Safe-Download "https://github.com/googlefonts/noto-emoji/raw/main/fonts/NotoColorEmoji.ttf" $notoEmoji "Noto Color Emoji" | Out-Null
}

# 2. Check Antigravity CLI
$agyCmd = Get-Command "agy" -ErrorAction SilentlyContinue
$agyInstalled = [bool]$agyCmd

if (-not $agyCmd -and -not $SkipAgy) {
    $installAgy = "Y"
    if (-not $Unattended) {
        $installAgy = Read-Host "Antigravity CLI (agy) is not installed. Do you want to install it automatically? (Y/N) [default: Y]"
        if ([string]::IsNullOrWhiteSpace($installAgy)) { $installAgy = "Y" }
    }
    if ($installAgy -match "^[yY]") {
        Write-Host "Installing Antigravity CLI..."
        try {
            Invoke-RestMethod -Uri https://antigravity.google/cli/install.ps1 | Invoke-Expression
            $agyInstalled = $true
        } catch {
            Write-Host "WARNING: Antigravity CLI installer encountered an error. You can run 'irm https://antigravity.google/cli/install.ps1 | iex' manually later." -ForegroundColor Yellow
        }
    }
}

# 3. Optional Features Setup
$setupLeetcode = -not $SkipLeetcode
if (-not $Unattended -and -not $SkipLeetcode) {
    $installLeetcode = Read-Host "Do you want to setup LeetCode plugin & assessment suite? (Y/N) [default: Y]"
    if ([string]::IsNullOrWhiteSpace($installLeetcode)) { $installLeetcode = "Y" }
    $setupLeetcode = ($installLeetcode -match "^[yY]")
}

$setupMongo = -not $SkipMongo
if (-not $Unattended -and -not $SkipMongo) {
    $installMongo = Read-Host "Do you want to setup MongoDB Explorer? (Y/N) [default: Y]"
    if ([string]::IsNullOrWhiteSpace($installMongo)) { $installMongo = "Y" }
    $setupMongo = ($installMongo -match "^[yY]")
}

$setupSql = -not $SkipSqlStudio
if (-not $Unattended -and -not $SkipSqlStudio) {
    $installSql = Read-Host "Do you want to setup SQL Studio plugin & DB drivers? (Y/N) [default: Y]"
    if ([string]::IsNullOrWhiteSpace($installSql)) { $installSql = "Y" }
    $setupSql = ($installSql -match "^[yY]")
}

$wingetAvailable = [bool](Get-Command "winget" -ErrorAction SilentlyContinue)

# Real Python Runtime Check (Avoids Windows Store Alias + Auto-Installs via winget if needed)
$realPython = $false
$pyExe = "python"
$pyPreArgs = @()

function Find-RealPython {
    $cands = @(
        @{ exe = "python";  pre = @() },
        @{ exe = "python3"; pre = @() },
        @{ exe = "py";      pre = @("-3") },
        @{ exe = "C:\Python314\python.exe"; pre = @() },
        @{ exe = "C:\Python313\python.exe"; pre = @() },
        @{ exe = "C:\Python312\python.exe"; pre = @() },
        @{ exe = "C:\Python311\python.exe"; pre = @() },
        @{ exe = "$env:LOCALAPPDATA\Programs\Python\Python314\python.exe"; pre = @() },
        @{ exe = "$env:LOCALAPPDATA\Programs\Python\Python313\python.exe"; pre = @() },
        @{ exe = "$env:LOCALAPPDATA\Programs\Python\Python312\python.exe"; pre = @() },
        @{ exe = "$env:LOCALAPPDATA\Programs\Python\Python311\python.exe"; pre = @() }
    )
    foreach ($cand in $cands) {
        try {
            $cmdPath = Get-Command $cand.exe -ErrorAction SilentlyContinue
            if (-not $cmdPath -and -not (Test-Path -LiteralPath $cand.exe)) { continue }
            if ($cmdPath -and $cmdPath.Source -match "WindowsApps") { continue }
            $pyTest = & $cand.exe @($cand.pre + @("-c", "import sys; print(sys.version_info[0])")) 2>$null
            if ($pyTest -match "3") {
                return @{ found = $true; exe = $cand.exe; pre = $cand.pre }
            }
        } catch {}
    }
    return @{ found = $false; exe = "python"; pre = @() }
}

$pyRes = Find-RealPython
if (-not $pyRes.found -and $wingetAvailable) {
    $installPy = "Y"
    if (-not $Unattended) {
        $installPy = Read-Host "Python 3 not detected. Install Python 3.12 automatically via winget? (Y/N) [default: Y]"
        if ([string]::IsNullOrWhiteSpace($installPy)) { $installPy = "Y" }
    }
    if ($installPy -match "^[yY]") {
        Write-Host "[*] Installing Python 3.12 via winget..." -ForegroundColor Cyan
        try {
            winget install -e --id Python.Python.3.12 --accept-source-agreements --accept-package-agreements --silent | Out-Null
            Refresh-EnvPath
            $pyRes = Find-RealPython
        } catch {}
    }
}
$realPython = $pyRes.found
$pyExe = $pyRes.exe
$pyPreArgs = $pyRes.pre

if ($setupLeetcode) {
    if ($realPython) {
        Write-Host "Installing optional LeetCode browser-cookie dependency..."
        try { & $pyExe @($pyPreArgs + @("-m", "pip", "install", "browser_cookie3", "--quiet", "--disable-pip-version-check")) 2>$null } catch {}
    }
}

if ($setupMongo) {
    $mongoshInstalled = $false
    $mongoshCheck = Get-Command "mongosh" -ErrorAction SilentlyContinue
    if ($mongoshCheck) {
        $mongoshInstalled = $true
    }

    # 1. Prefer official standalone winget package
    if (-not $mongoshInstalled -and $wingetAvailable) {
        Write-Host "Installing official MongoDB Shell (mongosh) via winget..." -ForegroundColor Cyan
        try {
            winget install -e --id MongoDB.mongosh --accept-source-agreements --accept-package-agreements --silent
            Refresh-EnvPath
            $mongoshCheck = Get-Command "mongosh" -ErrorAction SilentlyContinue
            if ($mongoshCheck) { $mongoshInstalled = $true }
        } catch {}
    }

    # 2. Standalone binary check in LOCALAPPDATA
    if (-not $mongoshInstalled -and (Test-Path "$env:LOCALAPPDATA\Programs\mongosh\mongosh.exe")) {
        $mongoshInstalled = $true
    }

    # 3. NPM fallback only if native installer is unavailable
    if (-not $mongoshInstalled) {
        $npmCheck = Get-Command "npm" -ErrorAction SilentlyContinue
        if ($npmCheck) {
            Write-Host "Installing MongoDB Shell (mongosh) via npm fallback..." -ForegroundColor Cyan
            try {
                & npm install -g mongosh --silent 2>$null
                $mongoshCheck = Get-Command "mongosh" -ErrorAction SilentlyContinue
                if ($mongoshCheck) {
                    $mongoshInstalled = $true
                }
            } catch {}
        }
    }

    if ($realPython) {
        try { & $pyExe @($pyPreArgs + @("-m", "pip", "install", "pymongo", "--quiet", "--disable-pip-version-check")) 2>$null } catch {}
    }
}

if ($setupSql -and $realPython) {
    Write-Host "Installing SQL Studio database drivers & SQL formatter..." -ForegroundColor Cyan
    try { & $pyExe @($pyPreArgs + @("-m", "pip", "install", "psycopg2-binary", "sqlparse", "pymysql", "duckdb", "--quiet", "--disable-pip-version-check")) 2>$null } catch {}
    try { & $pyExe @($pyPreArgs + @("-m", "pip", "install", "pyodbc", "--quiet", "--disable-pip-version-check")) 2>$null } catch {}
}

if ($realPython) {
    Write-Host "Installing Core AI, Memory Tree, PDF, PPTX, OCR, YouTube & Voice Dependencies..." -ForegroundColor Cyan
    try { & $pyExe @($pyPreArgs + @("-m", "pip", "install", "requests", "httpx", "anyio", "pydantic", "pypdfium2", "pypdf", "pymupdf", "python-pptx", "Pillow", "pyfiglet", "numpy", "sounddevice", "onnxruntime", "edge-tts", "yt-dlp", "opencv-python", "rapidocr-onnxruntime", "google-auth-oauthlib", "--quiet", "--disable-pip-version-check")) 2>$null } catch {}
    try { & $pyExe @($pyPreArgs + @("-m", "pip", "install", "langchain-core", "langchain-google-genai", "langchain-groq", "langchain-openai", "langchain-anthropic", "langgraph", "langgraph-checkpoint-sqlite", "groq", "openai", "anthropic", "mcp", "langchain-mcp-adapters", "graphifyy", "duckduckgo-search", "psutil", "google-genai", "--quiet", "--disable-pip-version-check")) 2>$null } catch {}
} else {
    Write-Host "[!] Notice: System Python 3 not found. Bundled runtime will be used where possible; install Python 3 for full AI/PDF/LeetCode features." -ForegroundColor Yellow
}

Animate-Progress "Installing Lite-XL Mossy Configuration & Plugins..."

# Create target directories safely using -LiteralPath
$dirsToCreate = @(
    "$configDir\plugins",
    "$configDir\colors",
    "$configDir\fonts",
    "$configDir\scripts",
    "$configDir\attachments",
    "$configDir\libraries"
)
foreach ($d in $dirsToCreate) {
    if (-not (Test-Path -LiteralPath $d)) {
        New-Item -ItemType Directory -Force -Path $d | Out-Null
    }
}

# Copy all runtime plugins (.lua, .json, .exe, and referenced .py helpers) cleanly
$devPyScratch = @(
    "add_tool_args.py", "add_tool_logic.py", "draft.py", "expand_mcp_db.py",
    "fix_btns.py", "fix_diff.py", "fix_diff2.py", "fix_diff3.py", "fix_diff4.py",
    "fix_final.py", "fix_indent.py", "fix_install.py", "fix_out_file.py",
    "fix_py_installed.py", "fix_py_payload.py", "fix_stream.py", "fix_syntax.py",
    "fix_title.py", "migrate_mcp2.py", "migrate_mcp_async.py", "migrate_nodes.py",
    "replace_funcs.py", "replace_mcp.py", "replace_mcp2.py", "restore_marketplace_full.py",
    "scratch_replace.py", "update_tool_env.py", "update_tools.py"
)
if (Test-Path -LiteralPath "$srcDir\plugins") {
    Get-ChildItem -LiteralPath "$srcDir\plugins" | ForEach-Object {
        if ($_.PSIsContainer) {
            # Subdirectories handled below
        } elseif ($devPyScratch -contains $_.Name) {
            # Skip internal dev scratch scripts
        } elseif (($_.Name -eq "leetcode.lua" -or $_.Name -eq "leetcode_assessment.lua" -or $_.Name -eq "company_tags.json" -or $_.Name -eq "problem_tags.json" -or $_.Name -eq "company_scores.json" -or $_.Name -eq "recent_oa_feed.json") -and -not $setupLeetcode) {
            # skip
        } elseif ($_.Name -eq "mongodb_explorer.lua" -and -not $setupMongo) {
            # skip
        } elseif ($_.Name -eq "sql_studio.lua" -and -not $setupSql) {
            # skip
        } else {
            Copy-Item -LiteralPath $_.FullName -Destination "$configDir\plugins\" -Force
        }
    }
}

# Copy core overrides (e.g., core/rootview.lua)
if (Test-Path -LiteralPath "$srcDir\core") {
    if (-not (Test-Path -LiteralPath "$configDir\core")) {
        New-Item -ItemType Directory -Force -Path "$configDir\core" | Out-Null
    }
    Get-ChildItem -LiteralPath "$srcDir\core" | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination "$configDir\core\" -Recurse -Force
    }
}

# Copy color schemes
if (Test-Path -LiteralPath "$srcDir\colors") {
    Get-ChildItem -LiteralPath "$srcDir\colors" -Filter "*.lua" | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination "$configDir\colors\" -Force
    }
}

# Copy bundled fonts
if (Test-Path -LiteralPath "$srcDir\fonts") {
    Get-ChildItem -LiteralPath "$srcDir\fonts" -Include "*.ttf", "*.otf" -Recurse | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination "$configDir\fonts\" -Force
    }
}

# Copy scripts (never overwrite user secrets/configs!)
if (Test-Path -LiteralPath "$srcDir\scripts") {
    $preserveIfExists = @("sources_config.json", "mcp_config.json", "local_skills.json", "ollama_model_cache.json", "mcp_catalog_cache.json")
    Get-ChildItem -LiteralPath "$srcDir\scripts" -File | ForEach-Object {
        if ($_.Name -eq "ai_api_keys.json") {
            # Never copy API keys from source directory
        } elseif ($_.Name -eq "leetcode_api.py" -and -not $setupLeetcode) {
            # skip
        } elseif ($_.Name -eq "mongodb_bridge.py" -and -not $setupMongo) {
            # skip
        } elseif (($_.Name -eq "sql_studio_bridge.py" -or $_.Name -eq "setup_sql_sandbox.py") -and -not $setupSql) {
            # skip
        } elseif ($preserveIfExists -contains $_.Name) {
            $destCfg = Join-Path "$configDir\scripts" $_.Name
            if (-not (Test-Path -LiteralPath $destCfg)) {
                Copy-Item -LiteralPath $_.FullName -Destination $destCfg -Force
            }
        } else {
            Copy-Item -LiteralPath $_.FullName -Destination "$configDir\scripts\" -Force
        }
    }
    if ($setupSql -and $realPython -and (Test-Path -LiteralPath "$configDir\scripts\setup_sql_sandbox.py")) {
        try { & $pyExe @($pyPreArgs + @("$configDir\scripts\setup_sql_sandbox.py", "--engine", "sqlite", "--json")) 2>$null | Out-Null } catch {}
    }
    # Copy scripts/python_plot_hook subdirectory (excluding __pycache__ / *.pyc)
    $plotHookSrc = "$srcDir\scripts\python_plot_hook"
    if (Test-Path -LiteralPath $plotHookSrc) {
        $plotHookDst = "$configDir\scripts\python_plot_hook"
        if (-not (Test-Path -LiteralPath $plotHookDst)) {
            New-Item -ItemType Directory -Force -Path $plotHookDst | Out-Null
        }
        Get-ChildItem -LiteralPath $plotHookSrc -Recurse -File | Where-Object {
            $_.FullName -notmatch "[\\/]__pycache__[\\/]" -and $_.Extension -ne ".pyc"
        } | ForEach-Object {
            $rel = $_.FullName.Substring($plotHookSrc.Length).TrimStart('\', '/')
            $target = Join-Path $plotHookDst $rel
            $targetDir = Split-Path -Parent $target
            if (-not (Test-Path -LiteralPath $targetDir)) {
                New-Item -ItemType Directory -Force -Path $targetDir | Out-Null
            }
            Copy-Item -LiteralPath $_.FullName -Destination $target -Force
        }
    }
}

# Copy libraries
if (Test-Path -LiteralPath "$srcDir\libraries") {
    $destLib = "$configDir\libraries"
    if (-not (Test-Path -LiteralPath $destLib)) {
        New-Item -ItemType Directory -Force -Path $destLib | Out-Null
    }
    Get-ChildItem -LiteralPath "$srcDir\libraries" | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination "$destLib\" -Recurse -Force
    }
}

# Copy model cache
if (Test-Path -LiteralPath "$srcDir\model_cache.json") {
    Copy-Item -LiteralPath "$srcDir\model_cache.json" -Destination "$configDir\model_cache.json" -Force
}

# Copy official lazy-loaded VS Code snippet packs (friendly-snippets + vscode-go)
if (Test-Path -LiteralPath "$srcDir\snippets_official") {
    $destSnip = "$configDir\snippets_official"
    if (-not (Test-Path -LiteralPath $destSnip)) {
        New-Item -ItemType Directory -Force -Path $destSnip | Out-Null
    }
    Get-ChildItem -LiteralPath "$srcDir\snippets_official" | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination "$destSnip\" -Recurse -Force
    }
}

# Copy sub-directories (third-party and custom plugins)
$subDirs = @("lsp", "widget", "lintplus", "loader_games", "toggle_terminal", "tunnel_monitor", "python_runtime", "ai_project_visualizer", "yt_player")
foreach ($sub in $subDirs) {
    $srcSub = "$srcDir\plugins\$sub"
    if (Test-Path -LiteralPath $srcSub) {
        $destSub = "$configDir\plugins\$sub"
        if (-not (Test-Path -LiteralPath $destSub)) {
            New-Item -ItemType Directory -Force -Path $destSub | Out-Null
        }
        Copy-Item -LiteralPath $srcSub -Destination "$configDir\plugins" -Recurse -Force
    }
}
# Remove non-Windows ELF binary from toggle_terminal on Windows installs (keep Windows lite-pty.exe)
$unixPty = "$configDir\plugins\toggle_terminal\lite-pty\lite-pty"
if (Test-Path -LiteralPath $unixPty) {
    Remove-Item -LiteralPath $unixPty -Force -ErrorAction SilentlyContinue
}
Write-Host "[+] Copied plugins, scripts, fonts, and color schemes." -ForegroundColor Green

# Install WSL Wrapper if WSL is present
if (Get-Command "wsl" -ErrorAction SilentlyContinue) {
    $wslSrc = $null
    if (Test-Path -LiteralPath "$srcDir\lite-xl-wsl" -PathType Leaf) {
        $wslSrc = "$srcDir\lite-xl-wsl"
    } elseif (Test-Path -LiteralPath "$srcDir\lite-xl-wsl\lite-xl-wsl-wrapper" -PathType Leaf) {
        $wslSrc = "$srcDir\lite-xl-wsl\lite-xl-wsl-wrapper"
    }
    if ($wslSrc) {
        Write-Host "Installing WSL interop wrapper..." -ForegroundColor Cyan
        try {
            Get-Content -LiteralPath $wslSrc -Raw | wsl -u root bash -c "tr -d '\r' > /usr/local/bin/lite-xl && chmod +x /usr/local/bin/lite-xl"
            Write-Host "[+] WSL wrapper for lite-xl installed successfully." -ForegroundColor Green
        } catch {
            Write-Host "[-] Could not automatically install WSL wrapper. You may need to run install.sh from inside WSL." -ForegroundColor Yellow
        }
    }
}


# Copy custom agent skills
$geminiConfigDir = "$env:USERPROFILE\.gemini\config"
if (Test-Path -LiteralPath "$srcDir\skills") {
    if (-not (Test-Path -LiteralPath "$geminiConfigDir\skills")) {
        New-Item -ItemType Directory -Force -Path "$geminiConfigDir\skills" | Out-Null
    }
    Get-ChildItem -LiteralPath "$srcDir\skills" | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination "$geminiConfigDir\skills\" -Recurse -Force
    }
    Write-Host "[+] Copied custom Antigravity skills." -ForegroundColor Green
}

# Update init.lua safely (Inject LazyLite block if not already present)
$initFile = "$configDir\init.lua"
$marker = "-- [[ LazyLite Configuration ]]"
$guardMarker = "_mossy_init_loaded"
$initContent = ""
if (Test-Path -LiteralPath $initFile) {
    $initContent = Get-Content -LiteralPath $initFile -Raw
}

if ([string]::IsNullOrWhiteSpace($initContent)) {
    if (Test-Path -LiteralPath "$srcDir\init.lua") {
        Copy-Item -LiteralPath "$srcDir\init.lua" -Destination $initFile -Force
        Write-Host "[+] Installed master init.lua configuration." -ForegroundColor Green
    } else {
        $append = Get-Content -LiteralPath "$srcDir\init_append.lua" -Raw
        Set-Content -LiteralPath $initFile -Value $append -Encoding utf8
        Write-Host "[+] Created init.lua with LazyLite configuration." -ForegroundColor Green
    }
} elseif (-not $initContent.Contains($marker) -and -not $initContent.Contains($guardMarker)) {
    $append = Get-Content -LiteralPath "$srcDir\init_append.lua" -Raw
    Add-Content -LiteralPath $initFile -Value ([Environment]::NewLine + $append) -Encoding utf8
    Write-Host "[+] Appended LazyLite configuration to existing init.lua" -ForegroundColor Green
} else {
    Write-Host "[+] LazyLite configuration already present in init.lua" -ForegroundColor Gray
}
Write-Host ""
$apiFallbackMarker = "-- [[ LazyLite API Fallback ]]"
$initContentNew = Get-Content -LiteralPath $initFile -Raw
if (-not $initContentNew.Contains($apiFallbackMarker)) {
    $apiFallbackCode = @"

$apiFallbackMarker
config.ai_sidebar = config.ai_sidebar or {}
config.ai_sidebar.active_tool = "cloud_api"
"@
    Add-Content -LiteralPath $initFile -Value $apiFallbackCode -Encoding utf8
    Write-Host "[+] Configured AI Sidebar to default to API Mode (cloud_api)." -ForegroundColor Green
}
Write-Host ""
if (-not $SkipLsp) {
    Write-Host "[*] Auto-configuring Language Servers (LSP) for detected toolchains..." -ForegroundColor Cyan
    if ($realPython) {
        if (-not (Get-Command "pyright-langserver" -ErrorAction SilentlyContinue) -or -not (Get-Command "ruff" -ErrorAction SilentlyContinue)) {
            Write-Host "  -> Installing Python LSP (pyright + ruff)..." -ForegroundColor Gray
            try { & $pyExe @($pyPreArgs + @("-m", "pip", "install", "pyright", "ruff", "--quiet", "--disable-pip-version-check")) 2>$null } catch {}
        }
    }
    if (Get-Command "npm" -ErrorAction SilentlyContinue) {
        if (-not (Get-Command "typescript-language-server" -ErrorAction SilentlyContinue)) {
            Write-Host "  -> Installing JS/TS LSP (typescript + typescript-language-server)..." -ForegroundColor Gray
            try { & npm install -g typescript typescript-language-server --silent 2>$null } catch {}
        }
    }
    if (Get-Command "go" -ErrorAction SilentlyContinue) {
        if (-not (Get-Command "gopls" -ErrorAction SilentlyContinue)) {
            Write-Host "  -> Installing Go LSP (gopls)..." -ForegroundColor Gray
            try { & go install golang.org/x/tools/gopls@latest 2>$null } catch {}
        }
    }
    if (Get-Command "rustup" -ErrorAction SilentlyContinue) {
        if (-not (Get-Command "rust-analyzer" -ErrorAction SilentlyContinue)) {
            Write-Host "  -> Installing Rust LSP (rust-analyzer)..." -ForegroundColor Gray
            try { & rustup component add rust-analyzer 2>$null } catch {}
        }
    }
    if ((Get-Command "java" -ErrorAction SilentlyContinue) -and -not (Test-Path -LiteralPath "$configDir\jdtls\bin\jdtls.bat")) {
        Write-Host "  -> Installing Java LSP (Eclipse JDTLS)..." -ForegroundColor Gray
        try {
            $latestName = (Invoke-RestMethod -Uri "https://download.eclipse.org/jdtls/snapshots/latest.txt" -TimeoutSec 20 -ErrorAction Stop).Trim()
            if ($latestName -and $latestName -match "\.tar\.gz$") {
                $jdtlsTmp = "$env:TEMP\$latestName"
                if (Safe-Download "https://download.eclipse.org/jdtls/snapshots/$latestName" $jdtlsTmp "Eclipse JDTLS") {
                    New-Item -ItemType Directory -Force -Path "$configDir\jdtls" | Out-Null
                    & tar.exe -xzf $jdtlsTmp -C "$configDir\jdtls" 2>$null
                    Remove-Item -LiteralPath $jdtlsTmp -Force -ErrorAction SilentlyContinue
                }
            }
        } catch {
            Write-Host "  [-] JDTLS auto-download skipped ($($_.Exception.Message))." -ForegroundColor Yellow
        }
    }
    if ($wingetAvailable -and -not (Get-Command "gcc" -ErrorAction SilentlyContinue)) {
        Write-Host "  -> Installing C/C++ Compiler Toolchain (WinLibs GCC/G++)..." -ForegroundColor Gray
        try { winget install -e --id BrechtSanders.WinLibs.POSIX.UCRT --accept-source-agreements --accept-package-agreements --silent | Out-Null; Refresh-EnvPath } catch {}
    }
    if ($wingetAvailable -and -not (Get-Command "clangd" -ErrorAction SilentlyContinue)) {
        Write-Host "  -> Installing C/C++ LSP (LLVM clangd)..." -ForegroundColor Gray
        try { winget install -e --id LLVM.clangd --accept-source-agreements --accept-package-agreements --silent | Out-Null; Refresh-EnvPath } catch {}
    }
}
Write-Host ""
Write-Host "=== Setup Verification Summary ===" -ForegroundColor Cyan
$liteOk = [bool](Get-Command "lite-xl" -ErrorAction SilentlyContinue) -or (Test-Path -LiteralPath "$env:ProgramFiles\Lite XL\lite-xl.exe") -or (Test-Path -LiteralPath "${env:ProgramFiles(x86)}\Lite XL\lite-xl.exe") -or (Test-Path -LiteralPath "$env:LOCALAPPDATA\Programs\Lite XL\lite-xl.exe")
$plugCount = (Get-ChildItem -LiteralPath "$configDir\plugins" -Filter "*.lua" -ErrorAction SilentlyContinue | Measure-Object).Count
$pyLspOk = [bool](Get-Command "pyright-langserver" -ErrorAction SilentlyContinue) -or [bool](Get-Command "pyright" -ErrorAction SilentlyContinue)
$tsLspOk = [bool](Get-Command "typescript-language-server" -ErrorAction SilentlyContinue)
$goLspOk = [bool](Get-Command "gopls" -ErrorAction SilentlyContinue)
$rsLspOk = [bool](Get-Command "rust-analyzer" -ErrorAction SilentlyContinue)
$jvLspOk = (Test-Path -LiteralPath "$configDir\jdtls\bin\jdtls.bat") -or [bool](Get-Command "jdtls" -ErrorAction SilentlyContinue)
$cLspOk = [bool](Get-Command "clangd" -ErrorAction SilentlyContinue) -or (Test-Path -LiteralPath "C:\Program Files\LLVM\bin\clangd.exe")
$gccOk = [bool](Get-Command "gcc" -ErrorAction SilentlyContinue) -and [bool](Get-Command "g++" -ErrorAction SilentlyContinue)
Write-Host ("  Lite-XL binary : " + $(if ($liteOk) { "OK" } else { "NOT FOUND (install Lite XL v2.1.8+)" })) -ForegroundColor $(if ($liteOk) { "Green" } else { "Yellow" })
Write-Host ("  Python 3       : " + $(if ($realPython) { "OK ($pyExe)" } else { "MISSING (optional for AI/PDF/LeetCode)" })) -ForegroundColor $(if ($realPython) { "Green" } else { "Yellow" })
Write-Host ("  GCC / G++      : " + $(if ($gccOk) { "OK" } else { "MISSING" })) -ForegroundColor $(if ($gccOk) { "Green" } else { "Yellow" })
Write-Host ("  Plugins synced : $plugCount Lua plugins in $configDir\plugins") -ForegroundColor Green
Write-Host ("  Init config    : " + $(if (Test-Path -LiteralPath $initFile) { "OK ($initFile)" } else { "MISSING" })) -ForegroundColor $(if (Test-Path -LiteralPath $initFile) { "Green" } else { "Yellow" })
Write-Host ("  LSP Readiness  : Python=" + $(if ($pyLspOk) {"OK"} else {"-"}) + ", TS/JS=" + $(if ($tsLspOk) {"OK"} else {"-"}) + ", Go=" + $(if ($goLspOk) {"OK"} else {"-"}) + ", Rust=" + $(if ($rsLspOk) {"OK"} else {"-"}) + ", Java=" + $(if ($jvLspOk) {"OK"} else {"-"}) + ", C/C++=" + $(if ($cLspOk) {"OK"} else {"-"})) -ForegroundColor Cyan
Write-Host ""
Write-Host "==================================================================" -ForegroundColor Green
Write-Host "  Installation complete! Restart Lite-XL to enjoy LazyLite." -ForegroundColor Green
Write-Host "==================================================================" -ForegroundColor Green
Write-Host ""
Write-Host "NEXT STEP: Run 'agy install' once in a terminal to configure the AI backend." -ForegroundColor Cyan
Write-Host ""
if (-not $Unattended) {
    Read-Host "Press Enter to exit"
}
