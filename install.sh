#!/usr/bin/env bash
# ==============================================================================
# LazyLite Configuration & Auto-Setup Installer (Linux, macOS, GitHub Codespaces)
# High-reliability bootstrap supporting unattended CI, Docker, Codespaces,
# multi-architecture binaries, resilient fallbacks, and safe configuration.
# ==============================================================================

set -e

# Parse Command-Line Flags
UNATTENDED=false
INSTALL_LITE=true
INSTALL_AGY=true
INSTALL_LEETCODE=true
INSTALL_MONGO=true
INSTALL_SQL=true
INSTALL_LSP=true

for arg in "$@"; do
    case "$arg" in
        -y|--yes|-u|--unattended|-s|--silent)
            UNATTENDED=true
            ;;
        --skip-lite)
            INSTALL_LITE=false
            ;;
        --skip-agy)
            INSTALL_AGY=false
            ;;
        --skip-leetcode)
            INSTALL_LEETCODE=false
            ;;
        --skip-mongo)
            INSTALL_MONGO=false
            ;;
        --skip-sql)
            INSTALL_SQL=false
            ;;
        --skip-lsp)
            INSTALL_LSP=false
            ;;
        -h|--help)
            echo "Usage: ./install.sh [OPTIONS]"
            echo "Options:"
            echo "  -y, --yes, -u, --unattended   Run non-interactively with default selections"
            echo "  --skip-lite                   Do not install Lite-XL binary"
            echo "  --skip-agy                    Do not install Antigravity CLI"
            echo "  --skip-leetcode               Skip LeetCode dependencies"
            echo "  --skip-mongo                  Skip MongoDB explorer & mongosh"
            echo "  --skip-sql                    Skip SQL Studio plugin & DB drivers"
            echo "  --skip-lsp                    Skip auto-installing language servers (LSP)"
            exit 0
            ;;
    esac
done

# Auto-detect non-interactive environments (Codespaces, CI, Docker, piped curl)
if [ ! -t 0 ] || [ "$CI" = "true" ] || [ -n "$CODESPACES" ] || [ -n "$REMOTE_CONTAINERS" ] || [ "$DEBIAN_FRONTEND" = "noninteractive" ]; then
    UNATTENDED=true
fi

# Detect Config Directory (respects LITE_USERDIR; supports Linux ~/.config/lite-xl and macOS Application Support)
if [ -n "$LITE_USERDIR" ]; then
    CONFIG_DIR="$LITE_USERDIR"
else
    CONFIG_DIR="$HOME/.config/lite-xl"
    if [[ "$(uname)" == "Darwin" ]] && [ -d "$HOME/Library/Application Support/lite-xl" ]; then
        CONFIG_DIR="$HOME/Library/Application Support/lite-xl"
    fi
fi

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Sudo wrapper (handles running as root in Docker/Codespaces without sudo)
SUDO=""
if [ "$EUID" -ne 0 ] && command -v sudo &> /dev/null; then
    SUDO="sudo"
fi

echo -e "\033[38;2;167;192;128m"
cat << 'EOF'
    __                      __    _ __     
   / /   ____ _____  __  __/ /   (_) /____ 
  / /   / __ `/_  / / / / / /   / / __/ _ \
 / /___/ /_/ / / /_/ /_/ / /___/ / /_/  __/
/_____/\__,_/ /___/\__, /_____/_/\__/\___/ 
                  /____/                   

EOF
echo -e "\033[0m"
echo -e "🌿 \033[1;32mWelcome to the LazyLite Installer!\033[0m 🌿"
echo -e "✨ \033[3;37mTransforming your Lite-XL into a modern powerhouse...\033[0m ✨"
if [ "$UNATTENDED" = true ]; then
    echo -e "⚡ \033[1;34mRunning in unattended auto-setup mode.\033[0m"
fi
echo "------------------------------------------------------------------"
echo -e "⚠️  \033[1;33mNote:\033[0m AI Sidebar and Auto-Healer default to API mode if \033[1mAntigravity CLI (agy)\033[0m is not installed."
echo "------------------------------------------------------------------"
echo ""

animate_progress() {
    local msg="$1"
    echo -e "\033[1;36m➤ $msg\033[0m"
    if [ "$UNATTENDED" = true ]; then
        echo -e "  \033[1;32m[==============================] ✔\033[0m"
    else
        printf "  \033[1;32m["
        for ((i=0; i<30; i++)); do
            printf "\033[38;2;167;192;128m█"
            sleep 0.01
        done
        printf "\033[1;32m]\033[0m \033[1;32m✔\033[0m\n"
    fi
}

# Download helper with curl and wget fallbacks
download_file() {
    local url="$1"
    local dest="$2"
    local desc="$3"
    mkdir -p "$(dirname "$dest")"
    if command -v curl &> /dev/null; then
        if curl -fsSL --connect-timeout 15 -o "$dest" "$url" 2>/dev/null; then
            echo "[+] Downloaded $desc"
            return 0
        fi
    elif command -v wget &> /dev/null; then
        if wget -q --timeout=15 -O "$dest" "$url" 2>/dev/null; then
            echo "[+] Downloaded $desc"
            return 0
        fi
    fi
    echo "[-] Notice: Could not download $desc. Continuing with fallback..."
    return 1
}

# Handle piped in-memory execution (clone repo if running directly from curl)
if [ ! -d "$SRC_DIR/plugins" ]; then
    TEMP_CLONE_DIR="/tmp/lazylite-bootstrap-$$"
    echo "[*] Fetching LazyLite setup bundle from GitHub..."
    if command -v git &> /dev/null; then
        git clone --depth 1 https://github.com/ojaswi1234/lazy_lite.git "$TEMP_CLONE_DIR" 2>/dev/null || true
    fi
    if [ -d "$TEMP_CLONE_DIR/plugins" ]; then
        SRC_DIR="$TEMP_CLONE_DIR"
    fi
fi

# 1. Check Lite-XL Installation
IS_WSL=false
if grep -qi microsoft /proc/version 2>/dev/null; then IS_WSL=true; fi

if [ "$IS_WSL" = true ]; then
    echo "[+] WSL environment detected. Installing Windows interop wrapper for lite-xl..."
    WSL_WRAPPER_SRC=""
    if [ -f "$SRC_DIR/lite-xl-wsl" ]; then
        WSL_WRAPPER_SRC="$SRC_DIR/lite-xl-wsl"
    elif [ -f "$SRC_DIR/lite-xl-wsl/lite-xl-wsl-wrapper" ]; then
        WSL_WRAPPER_SRC="$SRC_DIR/lite-xl-wsl/lite-xl-wsl-wrapper"
    fi
    if [ -n "$WSL_WRAPPER_SRC" ]; then
        if [ "$UNATTENDED" = true ] && [ "$EUID" -ne 0 ]; then
            sudo -n cp -f "$WSL_WRAPPER_SRC" /usr/local/bin/lite-xl 2>/dev/null || { mkdir -p "$HOME/.local/bin" && cp -f "$WSL_WRAPPER_SRC" "$HOME/.local/bin/lite-xl"; }
            sudo -n chmod +x /usr/local/bin/lite-xl 2>/dev/null || chmod +x "$HOME/.local/bin/lite-xl" 2>/dev/null || true
        else
            $SUDO cp -f "$WSL_WRAPPER_SRC" /usr/local/bin/lite-xl 2>/dev/null || { mkdir -p "$HOME/.local/bin" && cp -f "$WSL_WRAPPER_SRC" "$HOME/.local/bin/lite-xl"; }
            $SUDO chmod +x /usr/local/bin/lite-xl 2>/dev/null || chmod +x "$HOME/.local/bin/lite-xl" 2>/dev/null || true
        fi
        echo "[+] Installed WSL lite-xl wrapper successfully."
    fi
elif ! command -v lite-xl &> /dev/null && [ "$INSTALL_LITE" = true ]; then
    do_install="y"
    if [ "$UNATTENDED" = false ]; then
        read -p "Lite-XL is not installed. Do you want to install it automatically? (y/n) [default: y]: " prompt_lite || prompt_lite="y"
        if [[ "$prompt_lite" =~ ^[Nn]$ ]]; then do_install="n"; fi
    fi
    
    if [[ "$do_install" =~ ^[Yy]$ ]]; then
        echo "Installing Lite-XL..."
        if command -v apt-get &> /dev/null; then
            $SUDO apt-get update -yq >/dev/null 2>&1 || true
            $SUDO apt-get install -yq lite-xl >/dev/null 2>&1 || {
                $SUDO add-apt-repository -y ppa:lite-xl/lite-xl-stable 2>/dev/null || true
                $SUDO apt-get update -yq >/dev/null 2>&1 || true
                $SUDO apt-get install -yq lite-xl >/dev/null 2>&1 || true
            }
        elif command -v apk &> /dev/null; then
            $SUDO apk add --no-cache lite-xl >/dev/null 2>&1 || true
        elif command -v dnf &> /dev/null; then
            $SUDO dnf install -y lite-xl >/dev/null 2>&1 || true
        elif command -v pacman &> /dev/null; then
            $SUDO pacman -Sy --noconfirm lite-xl >/dev/null 2>&1 || true
        elif command -v brew &> /dev/null; then
            brew install --cask lite-xl >/dev/null 2>&1 || true
        fi
        
        # Verify if installed, if not, use AppImage fallback
        if ! command -v lite-xl &> /dev/null; then
            echo "Package manager installation failed or unavailable. Falling back to AppImage..."
            mkdir -p ~/.local/bin
            APPIMAGE_URL="https://github.com/lite-xl/lite-xl/releases/download/v2.1.8/LiteXL-v2.1.8-addons-x86_64.AppImage"
            if command -v curl &> /dev/null; then
                curl -L --connect-timeout 15 -o ~/.local/bin/lite-xl "$APPIMAGE_URL"
            elif command -v wget &> /dev/null; then
                wget -T 15 -qO ~/.local/bin/lite-xl "$APPIMAGE_URL"
            fi
            chmod +x ~/.local/bin/lite-xl
            # Export to path just for this session, users should have ~/.local/bin in PATH
            export PATH="$HOME/.local/bin:$PATH"
            if ! command -v lite-xl &> /dev/null; then
                echo "WARNING: Could not install Lite-XL binary automatically. Configuration will be placed in $CONFIG_DIR."
            else
                echo "[+] Installed Lite-XL AppImage to ~/.local/bin/lite-xl"
            fi
        fi
    fi
fi

# 1.5. Check GitHub CLI (gh)
if ! command -v gh &> /dev/null; then
    echo "Installing GitHub CLI (gh)..."
    if command -v apt-get &> /dev/null && [ -n "$SUDO" -o "$EUID" -eq 0 ]; then
        $SUDO mkdir -p -m 755 /etc/apt/keyrings 2>/dev/null || true
        download_file "https://cli.github.com/packages/githubcli-archive-keyring.gpg" "/tmp/githubcli.gpg" "GitHub CLI Key" && \
            $SUDO cp -f /tmp/githubcli.gpg /etc/apt/keyrings/githubcli-archive-keyring.gpg 2>/dev/null || true
        echo "deb [arch=$(dpkg --print-architecture 2>/dev/null || echo amd64) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | $SUDO tee /etc/apt/sources.list.d/github-cli.list > /dev/null 2>&1 || true
        $SUDO apt-get update -yq >/dev/null 2>&1 && $SUDO apt-get install -yq gh >/dev/null 2>&1 || true
    elif command -v apk &> /dev/null; then
        $SUDO apk add --no-cache github-cli >/dev/null 2>&1 || true
    elif command -v dnf &> /dev/null; then
        $SUDO dnf install -y gh >/dev/null 2>&1 || true
    elif command -v pacman &> /dev/null; then
        $SUDO pacman -Sy --noconfirm github-cli >/dev/null 2>&1 || true
    elif command -v brew &> /dev/null; then
        brew install gh >/dev/null 2>&1 || true
    fi
fi

# 1.6. Check & Auto-Install Node.js/npm & Python 3/pip (for LSPs, AI Bridge & MCP Tools)
if ! command -v npx &> /dev/null && [ "$INSTALL_LSP" = true ]; then
    echo "Installing Node.js & npm (required for JS/TS LSP & MCP tools)..."
    if command -v apt-get &> /dev/null && [ -n "$SUDO" -o "$EUID" -eq 0 ]; then
        $SUDO apt-get update -yq >/dev/null 2>&1 || true
        $SUDO apt-get install -yq nodejs npm >/dev/null 2>&1 || true
    elif command -v apk &> /dev/null; then
        $SUDO apk add --no-cache nodejs npm >/dev/null 2>&1 || true
    elif command -v dnf &> /dev/null; then
        $SUDO dnf install -y nodejs npm >/dev/null 2>&1 || true
    elif command -v pacman &> /dev/null; then
        $SUDO pacman -Sy --noconfirm nodejs npm >/dev/null 2>&1 || true
    elif command -v brew &> /dev/null; then
        brew install node >/dev/null 2>&1 || true
    fi
fi
if ! command -v npx &> /dev/null; then
    echo -e "\033[1;33m[!] Notice: 'npx' / Node.js not detected in PATH.\033[0m"
    echo "    Node.js is strongly recommended for running JS/TS LSP, Smithery, and MCP server tools."
else
    echo "[+] Node.js / npx detected for JS/TS LSP, MCP, and Smithery tools."
fi

if ! command -v python3 &> /dev/null || ! python3 -m pip --version &> /dev/null; then
    echo "Installing Python 3 & pip..."
    if command -v apt-get &> /dev/null && [ -n "$SUDO" -o "$EUID" -eq 0 ]; then
        $SUDO apt-get update -yq >/dev/null 2>&1 || true
        $SUDO apt-get install -yq python3 python3-pip >/dev/null 2>&1 || true
    elif command -v apk &> /dev/null; then
        $SUDO apk add --no-cache python3 py3-pip >/dev/null 2>&1 || true
    elif command -v dnf &> /dev/null; then
        $SUDO dnf install -y python3 python3-pip >/dev/null 2>&1 || true
    elif command -v pacman &> /dev/null; then
        $SUDO pacman -Sy --noconfirm python python-pip >/dev/null 2>&1 || true
    elif command -v brew &> /dev/null; then
        brew install python >/dev/null 2>&1 || true
    fi
fi

# 1.7. Download Nerd Font for icons (Safe fallback)
mkdir -p "$CONFIG_DIR/fonts"
NERD_FONT_DEST="$CONFIG_DIR/fonts/FiraCodeNerdFont-Regular.ttf"
if [ ! -f "$NERD_FONT_DEST" ]; then
    echo "Downloading FiraCode Nerd Font..."
    download_file "https://github.com/ryanoasis/nerd-fonts/raw/master/patched-fonts/FiraCode/Regular/FiraCodeNerdFont-Regular.ttf" "$NERD_FONT_DEST" "FiraCode Nerd Font" || true
fi

# 1.8. Emoji font fallback (NotoColorEmoji)
EMOJI_FONT="$CONFIG_DIR/fonts/NotoColorEmoji.ttf"
SYSTEM_EMOJI_PATHS=(
  "/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf"
  "/usr/share/fonts/noto/NotoColorEmoji.ttf"
  "/usr/share/fonts/google-noto-emoji/NotoColorEmoji.ttf"
  "/Library/Fonts/Apple Color Emoji.ttc"
)
SYSTEM_EMOJI_FOUND=false
for p in "${SYSTEM_EMOJI_PATHS[@]}"; do
  if [ -f "$p" ]; then
    SYSTEM_EMOJI_FOUND=true
    break
  fi
done
if [ "$SYSTEM_EMOJI_FOUND" = false ] && [ ! -f "$EMOJI_FONT" ]; then
    download_file "https://github.com/googlefonts/noto-emoji/raw/main/fonts/NotoColorEmoji.ttf" "$EMOJI_FONT" "Noto Color Emoji" || true
fi

# 2. Check Antigravity CLI
if ! command -v agy &> /dev/null && [ "$INSTALL_AGY" = true ]; then
    do_install_agy="y"
    if [ "$UNATTENDED" = false ]; then
        read -p "Antigravity CLI (agy) is not installed. Do you want to install it automatically? (y/n) [default: y]: " prompt_agy || prompt_agy="y"
        if [[ "$prompt_agy" =~ ^[Nn]$ ]]; then do_install_agy="n"; fi
    fi
    if [[ "$do_install_agy" =~ ^[Yy]$ ]]; then
        echo "Installing Antigravity CLI..."
        if command -v curl &> /dev/null; then
            curl -fsSL https://antigravity.google/cli/install.sh | bash 2>/dev/null || true
        elif command -v wget &> /dev/null; then
            wget -qO- https://antigravity.google/cli/install.sh | bash 2>/dev/null || true
        fi
    else
        INSTALL_AGY=false
    fi
fi

# 3. Core AI, Memory Tree & Voice Dependencies (LangGraph, SQLite Checkpoint, MCP, etc.)
if command -v python3 &> /dev/null; then
    echo "Installing Core AI, Memory Tree & Voice Dependencies (LangGraph, SQLite Checkpoint, MCP, etc.)..."
    python3 -m pip install requests langchain-core langchain-google-genai langchain-groq langchain-openai langchain-anthropic langgraph langgraph-checkpoint-sqlite groq openai anthropic mcp langchain-mcp-adapters graphifyy duckduckgo-search psutil google-genai --break-system-packages --quiet 2>/dev/null || \
    python3 -m pip install requests langchain-core langchain-google-genai langchain-groq langchain-openai langchain-anthropic langgraph langgraph-checkpoint-sqlite groq openai anthropic mcp langchain-mcp-adapters graphifyy duckduckgo-search psutil google-genai --user --quiet 2>/dev/null || \
    python3 -m pip install requests langchain-core langchain-google-genai langchain-groq langchain-openai langchain-anthropic langgraph langgraph-checkpoint-sqlite groq openai anthropic mcp langchain-mcp-adapters graphifyy duckduckgo-search psutil google-genai --quiet 2>/dev/null || true
    
    echo "Installing PDF, PPTX, OCR, UI Splash, YouTube & Audio Dependencies..."
    python3 -m pip install httpx anyio pydantic pypdfium2 pypdf pymupdf python-pptx Pillow pyfiglet numpy sounddevice onnxruntime edge-tts yt-dlp opencv-python rapidocr-onnxruntime google-auth-oauthlib --break-system-packages --quiet 2>/dev/null || \
    python3 -m pip install httpx anyio pydantic pypdfium2 pypdf pymupdf python-pptx Pillow pyfiglet numpy sounddevice onnxruntime edge-tts yt-dlp opencv-python rapidocr-onnxruntime google-auth-oauthlib --user --quiet 2>/dev/null || \
    python3 -m pip install httpx anyio pydantic pypdfium2 pypdf pymupdf python-pptx Pillow pyfiglet numpy sounddevice onnxruntime edge-tts yt-dlp opencv-python rapidocr-onnxruntime google-auth-oauthlib --quiet 2>/dev/null || true
fi

# 3.5. LeetCode & Assessment Suite Dependencies
if [ "$INSTALL_LEETCODE" = true ]; then
    if [ "$UNATTENDED" = false ]; then
        read -p "Do you want to setup LeetCode plugin & assessment suite? (y/n) [default: y]: " prompt_lc || prompt_lc="y"
        if [[ "$prompt_lc" =~ ^[Nn]$ ]]; then INSTALL_LEETCODE=false; fi
    fi
    if [ "$INSTALL_LEETCODE" = true ] && command -v python3 &> /dev/null; then
        echo "Installing optional LeetCode browser-cookie dependency..."
        python3 -m pip install browser_cookie3 --break-system-packages --quiet 2>/dev/null || \
        python3 -m pip install browser_cookie3 --user --quiet 2>/dev/null || \
        python3 -m pip install browser_cookie3 --quiet 2>/dev/null || true
    fi
fi

# 4. MongoDB Explorer & Shell
if [ "$INSTALL_MONGO" = true ]; then
    if [ "$UNATTENDED" = false ]; then
        read -p "Do you want to setup MongoDB Explorer plugin? (y/n) [default: y]: " prompt_mg || prompt_mg="y"
        if [[ "$prompt_mg" =~ ^[Nn]$ ]]; then INSTALL_MONGO=false; fi
    fi
    if [ "$INSTALL_MONGO" = true ]; then
        if ! command -v mongosh &> /dev/null; then
            MONGOSH_INSTALLED=false
            if command -v npm &> /dev/null; then
                echo "Installing MongoDB Shell (mongosh) globally via npm..."
                $SUDO npm install -g mongosh --silent 2>/dev/null || npm install -g mongosh --silent 2>/dev/null || true
                if command -v mongosh &> /dev/null; then MONGOSH_INSTALLED=true; fi
            fi
            if [ "$MONGOSH_INSTALLED" = false ]; then
                if command -v brew &> /dev/null; then
                    brew install mongosh >/dev/null 2>&1 || true
                elif command -v apt-get &> /dev/null && [ -n "$SUDO" -o "$EUID" -eq 0 ]; then
                    $SUDO apt-get update >/dev/null 2>&1 && $SUDO apt-get install -y mongodb-mongosh >/dev/null 2>&1 || true
                elif command -v pacman &> /dev/null && [ -n "$SUDO" -o "$EUID" -eq 0 ]; then
                    $SUDO pacman -S --noconfirm mongosh >/dev/null 2>&1 || true
                elif command -v dnf &> /dev/null && [ -n "$SUDO" -o "$EUID" -eq 0 ]; then
                    $SUDO dnf install -y mongodb-mongosh >/dev/null 2>&1 || true
                fi
            fi
        fi
        if command -v python3 &> /dev/null; then
            python3 -m pip install pymongo --break-system-packages --quiet 2>/dev/null || \
            python3 -m pip install pymongo --user --quiet 2>/dev/null || \
            python3 -m pip install pymongo --quiet 2>/dev/null || true
        fi
    fi
fi

# 4.5. SQL Studio Dependencies
if [ "$INSTALL_SQL" = true ]; then
    if [ "$UNATTENDED" = false ]; then
        read -p "Do you want to setup SQL Studio plugin & DB drivers? (y/n) [default: y]: " prompt_sql || prompt_sql="y"
        if [[ "$prompt_sql" =~ ^[Nn]$ ]]; then INSTALL_SQL=false; fi
    fi
    if [ "$INSTALL_SQL" = true ] && command -v python3 &> /dev/null; then
        echo "Installing SQL Studio database drivers & SQL formatter..."
        python3 -m pip install psycopg2-binary sqlparse pymysql duckdb --break-system-packages --quiet 2>/dev/null || \
        python3 -m pip install psycopg2-binary sqlparse pymysql duckdb --user --quiet 2>/dev/null || \
        python3 -m pip install psycopg2-binary sqlparse pymysql duckdb --quiet 2>/dev/null || true
        python3 -m pip install pyodbc --break-system-packages --quiet 2>/dev/null || \
        python3 -m pip install pyodbc --user --quiet 2>/dev/null || \
        python3 -m pip install pyodbc --quiet 2>/dev/null || true
    fi
fi

animate_progress "Installing Lite-XL Mossy Configuration & Plugins..."

# Create target directories
mkdir -p "$CONFIG_DIR/plugins" "$CONFIG_DIR/colors" "$CONFIG_DIR/scripts" "$CONFIG_DIR/fonts" "$CONFIG_DIR/attachments" "$CONFIG_DIR/libraries"

# Copy core overrides
if [ -d "$SRC_DIR/core" ]; then
    mkdir -p "$CONFIG_DIR/core"
    cp -rf "$SRC_DIR"/core/* "$CONFIG_DIR/core/" 2>/dev/null || true
fi

# Copy libraries
if [ -d "$SRC_DIR/libraries" ]; then
    cp -rf "$SRC_DIR"/libraries/* "$CONFIG_DIR/libraries/" 2>/dev/null || true
fi

# Copy main plugins (.lua, .json, .py, .exe), skipping internal dev scratch scripts
if [ -d "$SRC_DIR/plugins" ]; then
    for plugin in "$SRC_DIR"/plugins/*; do
        [ -f "$plugin" ] || continue
        plugin_name=$(basename "$plugin")
        case "$plugin_name" in
            fix_*.py|migrate_*.py|add_tool_*.py|draft.py|expand_mcp_db.py|replace_*.py|restore_marketplace_full.py|scratch_replace.py|update_*.py)
                continue ;;
        esac
        if { [ "$plugin_name" = "leetcode.lua" ] || [ "$plugin_name" = "leetcode_assessment.lua" ] || [ "$plugin_name" = "company_tags.json" ] || [ "$plugin_name" = "problem_tags.json" ] || [ "$plugin_name" = "company_scores.json" ] || [ "$plugin_name" = "recent_oa_feed.json" ]; } && [ "$INSTALL_LEETCODE" = false ]; then continue; fi
        if [ "$plugin_name" = "mongodb_explorer.lua" ] && [ "$INSTALL_MONGO" = false ]; then continue; fi
        if [ "$plugin_name" = "sql_studio.lua" ] && [ "$INSTALL_SQL" = false ]; then continue; fi
        cp -f "$plugin" "$CONFIG_DIR/plugins/"
    done
fi

# Copy color schemes
if [ -d "$SRC_DIR/colors" ]; then
    cp -f "$SRC_DIR"/colors/*.lua "$CONFIG_DIR/colors/" 2>/dev/null || true
fi

# Copy bundled fonts
if [ -d "$SRC_DIR/fonts" ]; then
    cp -f "$SRC_DIR"/fonts/*.ttf "$CONFIG_DIR/fonts/" 2>/dev/null || true
    cp -f "$SRC_DIR"/fonts/*.otf "$CONFIG_DIR/fonts/" 2>/dev/null || true
fi

# Copy scripts (never overwrite user secrets/configs!)
if [ -d "$SRC_DIR/scripts" ]; then
    for script in "$SRC_DIR"/scripts/*; do
        [ -f "$script" ] || continue
        script_name=$(basename "$script")
        case "$script_name" in
            ai_api_keys.json)
                continue ;;
            sources_config.json|mcp_config.json|local_skills.json|ollama_model_cache.json|mcp_catalog_cache.json)
                [ -f "$CONFIG_DIR/scripts/$script_name" ] && continue ;;
        esac
        if [ "$script_name" = "leetcode_api.py" ] && [ "$INSTALL_LEETCODE" = false ]; then continue; fi
        if [ "$script_name" = "mongodb_bridge.py" ] && [ "$INSTALL_MONGO" = false ]; then continue; fi
        if [ "$script_name" = "sql_studio_bridge.py" ] && [ "$INSTALL_SQL" = false ]; then continue; fi
        if [ "$script_name" = "setup_sql_sandbox.py" ] && [ "$INSTALL_SQL" = false ]; then continue; fi
        cp -f "$script" "$CONFIG_DIR/scripts/"
    done
    # Copy scripts/python_plot_hook subdirectory (excluding __pycache__ / *.pyc)
    if [ -d "$SRC_DIR/scripts/python_plot_hook" ]; then
        mkdir -p "$CONFIG_DIR/scripts/python_plot_hook"
        for hf in "$SRC_DIR"/scripts/python_plot_hook/*; do
            [ -f "$hf" ] || continue
            case "$(basename "$hf")" in *.pyc) continue ;; esac
            cp -f "$hf" "$CONFIG_DIR/scripts/python_plot_hook/"
        done
    fi
    chmod +x "$CONFIG_DIR"/scripts/*.py "$CONFIG_DIR"/scripts/*.js 2>/dev/null || true
    if [ "$INSTALL_SQL" = true ] && [ -f "$CONFIG_DIR/scripts/setup_sql_sandbox.py" ] && command -v python3 &> /dev/null; then
        LITE_USERDIR="$CONFIG_DIR" python3 "$CONFIG_DIR/scripts/setup_sql_sandbox.py" --engine sqlite --json >/dev/null 2>&1 || true
    fi
fi

# Copy sub-directories (third-party and custom plugins)
if [ -d "$SRC_DIR/plugins/lsp" ];          then cp -rf "$SRC_DIR/plugins/lsp"          "$CONFIG_DIR/plugins/"; fi
if [ -d "$SRC_DIR/plugins/widget" ];       then cp -rf "$SRC_DIR/plugins/widget"       "$CONFIG_DIR/plugins/"; fi
if [ -d "$SRC_DIR/plugins/lintplus" ];     then cp -rf "$SRC_DIR/plugins/lintplus"     "$CONFIG_DIR/plugins/"; fi
if [ -d "$SRC_DIR/plugins/loader_games" ]; then cp -rf "$SRC_DIR/plugins/loader_games" "$CONFIG_DIR/plugins/"; fi

# Multi-Architecture lite-pty Setup
if [ -d "$SRC_DIR/plugins/toggle_terminal" ]; then
    cp -rf "$SRC_DIR/plugins/toggle_terminal" "$CONFIG_DIR/plugins/"
    
    OS="$(uname -s | tr '[:upper:]' '[:lower:]')"
    ARCH="$(uname -m)"
    if [ "$ARCH" = "x86_64" ]; then ARCH="amd64"; fi
    if [ "$ARCH" = "aarch64" ] || [ "$ARCH" = "arm64" ]; then ARCH="arm64"; fi
    
    BIN_NAME="lite-pty-${OS}-${ARCH}"
    PTY_DIR="$CONFIG_DIR/plugins/toggle_terminal/lite-pty"
    if [ -f "$PTY_DIR/$BIN_NAME" ]; then
        cp -f "$PTY_DIR/$BIN_NAME" "$PTY_DIR/lite-pty"
        chmod +x "$PTY_DIR/lite-pty"
    elif command -v go &> /dev/null; then
        echo "Compiling lite-pty natively..."
        (cd "$PTY_DIR" && go build -o lite-pty .) 2>/dev/null || true
        chmod +x "$PTY_DIR/lite-pty" 2>/dev/null || true
    fi
fi

if [ -d "$SRC_DIR/plugins/tunnel_monitor" ]; then
    cp -rf "$SRC_DIR/plugins/tunnel_monitor" "$CONFIG_DIR/plugins/"
    if command -v go &> /dev/null; then
        (cd "$CONFIG_DIR/plugins/tunnel_monitor" && go build -o proxy .) 2>/dev/null || true
        chmod +x "$CONFIG_DIR/plugins/tunnel_monitor/proxy" 2>/dev/null || true
    fi
fi

if [ -d "$SRC_DIR/plugins/python_runtime" ]; then 
    cp -rf "$SRC_DIR/plugins/python_runtime" "$CONFIG_DIR/plugins/"
fi

if [ -d "$SRC_DIR/plugins/ai_project_visualizer" ]; then
    cp -rf "$SRC_DIR/plugins/ai_project_visualizer" "$CONFIG_DIR/plugins/"
fi

if [ -d "$SRC_DIR/plugins/yt_player" ]; then
    cp -rf "$SRC_DIR/plugins/yt_player" "$CONFIG_DIR/plugins/"
    if command -v go >/dev/null 2>&1; then
        (cd "$CONFIG_DIR/plugins/yt_player" && go build -o yt_backend .) 2>/dev/null || true
        chmod +x "$CONFIG_DIR/plugins/yt_player/yt_backend" 2>/dev/null || true
    fi
fi

if [ -f "$SRC_DIR/model_cache.json" ]; then
    cp -f "$SRC_DIR/model_cache.json" "$CONFIG_DIR/model_cache.json"
fi

if [ -d "$SRC_DIR/snippets_official" ]; then
    mkdir -p "$CONFIG_DIR/snippets_official"
    cp -rf "$SRC_DIR/snippets_official/"* "$CONFIG_DIR/snippets_official/"
fi

# Copy Antigravity custom skills
GEMINI_CONFIG_DIR="$HOME/.gemini/config"
if [ -d "$SRC_DIR/skills" ]; then
    mkdir -p "$GEMINI_CONFIG_DIR/skills"
    cp -rf "$SRC_DIR/skills/"* "$GEMINI_CONFIG_DIR/skills/"
    echo "[+] Copied custom Antigravity skills."
fi

# Update init.lua safely
INIT_FILE="$CONFIG_DIR/init.lua"
MARKER="-- [[ LazyLite Configuration ]]"
GUARD_MARKER="_mossy_init_loaded"

if [ ! -f "$INIT_FILE" ] || [ ! -s "$INIT_FILE" ]; then
    if [ -f "$SRC_DIR/init.lua" ]; then
        cp -f "$SRC_DIR/init.lua" "$INIT_FILE"
    else
        cat "$SRC_DIR/init_append.lua" > "$INIT_FILE"
    fi
    echo "[+] Initialized init.lua with LazyLite configuration."
elif ! grep -qF -- "$MARKER" "$INIT_FILE" && ! grep -qF -- "$GUARD_MARKER" "$INIT_FILE"; then
    echo "" >> "$INIT_FILE"
    cat "$SRC_DIR/init_append.lua" >> "$INIT_FILE"
    echo "[+] Appended LazyLite configuration to init.lua."
else
    echo "[+] LazyLite configuration already present in init.lua."
fi

API_FALLBACK_MARKER="-- [[ LazyLite API Fallback ]]"
if ! grep -qF -- "$API_FALLBACK_MARKER" "$INIT_FILE"; then
    cat <<EOF >> "$INIT_FILE"

$API_FALLBACK_MARKER
config.ai_sidebar = config.ai_sidebar or {}
config.ai_sidebar.active_tool = "cloud_api"
EOF
    echo "[+] Configured AI Sidebar to default to API Mode (cloud_api)."
fi

if [ "$INSTALL_LSP" = true ]; then
    echo "Auto-configuring Language Servers (LSP) for detected toolchains..."
    if command -v python3 &> /dev/null; then
        if ! command -v pyright-langserver &> /dev/null || ! command -v ruff &> /dev/null; then
            python3 -m pip install pyright ruff --break-system-packages --quiet 2>/dev/null || \
            python3 -m pip install pyright ruff --user --quiet 2>/dev/null || \
            python3 -m pip install pyright ruff --quiet 2>/dev/null || true
        fi
    fi
    if command -v npm &> /dev/null && ! command -v typescript-language-server &> /dev/null; then
        $SUDO npm install -g typescript typescript-language-server --silent 2>/dev/null || \
        npm install -g typescript typescript-language-server --silent 2>/dev/null || true
    fi
    if command -v go &> /dev/null && ! command -v gopls &> /dev/null; then
        go install golang.org/x/tools/gopls@latest >/dev/null 2>&1 || true
    fi
    if command -v rustup &> /dev/null && ! command -v rust-analyzer &> /dev/null; then
        rustup component add rust-analyzer >/dev/null 2>&1 || true
    fi
    if command -v java &> /dev/null && [ ! -f "$CONFIG_DIR/jdtls/bin/jdtls" ]; then
        JDTLS_FILE=$(curl -fsSL --connect-timeout 10 "https://download.eclipse.org/jdtls/snapshots/latest.txt" 2>/dev/null | tr -d '\r\n' || true)
        if [[ "$JDTLS_FILE" == *.tar.gz ]]; then
            if download_file "https://download.eclipse.org/jdtls/snapshots/$JDTLS_FILE" "/tmp/$JDTLS_FILE" "Eclipse JDTLS"; then
                mkdir -p "$CONFIG_DIR/jdtls"
                tar -xzf "/tmp/$JDTLS_FILE" -C "$CONFIG_DIR/jdtls" 2>/dev/null || true
                rm -f "/tmp/$JDTLS_FILE"
            fi
        fi
    fi
    if ! command -v gcc &> /dev/null || ! command -v g++ &> /dev/null || ! command -v clangd &> /dev/null; then
        if command -v apt-get &> /dev/null && [ -n "$SUDO" -o "$EUID" -eq 0 ]; then
            $SUDO apt-get update -yq >/dev/null 2>&1 || true
            $SUDO apt-get install -yq build-essential clangd >/dev/null 2>&1 || true
        elif command -v dnf &> /dev/null && [ -n "$SUDO" -o "$EUID" -eq 0 ]; then
            $SUDO dnf install -y gcc gcc-c++ clang-tools-extra >/dev/null 2>&1 || true
        elif command -v pacman &> /dev/null && [ -n "$SUDO" -o "$EUID" -eq 0 ]; then
            $SUDO pacman -S --noconfirm gcc clang >/dev/null 2>&1 || true
        elif command -v brew &> /dev/null; then
            brew install gcc llvm >/dev/null 2>&1 || true
        fi
    fi
fi

export PATH="$HOME/.local/bin:$PATH"
if command -v go &> /dev/null; then
    GOPATH_BIN="$(go env GOPATH 2>/dev/null)/bin"
    export PATH="$GOPATH_BIN:$PATH"
fi

echo ""
echo "=== Setup Verification Summary ==="
PY_LSP_STATUS="-"; (command -v pyright-langserver &> /dev/null || command -v pyright &> /dev/null) && PY_LSP_STATUS="OK"
TS_LSP_STATUS="-"; command -v typescript-language-server &> /dev/null && TS_LSP_STATUS="OK"
GO_LSP_STATUS="-"; command -v gopls &> /dev/null && GO_LSP_STATUS="OK"
RS_LSP_STATUS="-"; command -v rust-analyzer &> /dev/null && RS_LSP_STATUS="OK"
JV_LSP_STATUS="-"; ([ -f "$CONFIG_DIR/jdtls/bin/jdtls" ] || command -v jdtls &> /dev/null) && JV_LSP_STATUS="OK"
C_LSP_STATUS="-"; command -v clangd &> /dev/null && C_LSP_STATUS="OK"
echo "  LSP Readiness  : Python=$PY_LSP_STATUS, TS/JS=$TS_LSP_STATUS, Go=$GO_LSP_STATUS, Rust=$RS_LSP_STATUS, Java=$JV_LSP_STATUS, C/C++=$C_LSP_STATUS"
echo ""
echo "=================================================================="
echo -e "\033[1;32m  Installation complete! Restart Lite-XL to enjoy LazyLite.\033[0m"
echo "=================================================================="
echo ""
echo "Tip: Run 'agy install' once in a terminal to configure the AI backend."
echo ""
