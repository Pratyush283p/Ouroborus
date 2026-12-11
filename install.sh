#!/usr/bin/env bash
# ==============================================================================
# Ouroborus Shell - Automated System Installer
# Author: Pratyush283p
# Repository: https://github.com/Pratyush283p/Ouroborus
# ==============================================================================

set -uo pipefail

REPO_URL="https://github.com/Pratyush283p/Ouroborus.git"
BRANCH="main"
SHELL_NAME="Ouroborus Shell"
TARGET_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/caelestia-shell"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/caelestia"
BIN_DIR="$HOME/.local/bin"
BACKUP_BASE="${XDG_STATE_HOME:-$HOME/.local/state}/ouroborus/backups"

# Colors & Formatting
BOLD="\033[1m"
GREEN="\033[0;32m"
CYAN="\033[0;36m"
YELLOW="\033[1;33m"
RED="\033[0;31m"
RESET="\033[0m"

echo -e "${CYAN}${BOLD}"
cat << "EOF"
  ___                  _                         
 / _ \ _   _ _ __ ___ | |__   ___  _ __ _   _ ___ 
| | | | | | | '__/ _ \| '_ \ / _ \| '__| | | / __|
| |_| | |_| | | | (_) | |_) | (_) | |  | |_| \__ \
 \___/ \__,_|_|  \___/|_.__/ \___/|_|   \__,_|___/
EOF
echo -e "${RESET}${BOLD}  $SHELL_NAME Installer${RESET} — Crafted by ${GREEN}@Pratyush283p${RESET}\n"

# 1. Dependency checks
echo -e "${BOLD}[1/5] Checking System Dependencies...${RESET}"

REQUIRED_PKGS=("quickshell" "hyprland" "python" "git" "foot")
MISSING_PKGS=()

for pkg in "${REQUIRED_PKGS[@]}"; do
    if ! command -v "$pkg" >/dev/null 2>&1; then
        MISSING_PKGS+=("$pkg")
    fi
done

if [[ ${#MISSING_PKGS[@]} -gt 0 ]]; then
    echo -e "${YELLOW}[!] Missing required packages: ${MISSING_PKGS[*]}${RESET}"
    if command -v pacman >/dev/null 2>&1; then
        read -r -p "Install missing packages with pacman/AUR helper now? [y/N]: " do_install
        if [[ "$do_install" =~ ^[Yy]$ ]]; then
            AUR_HELPER=""
            if command -v paru >/dev/null 2>&1; then
                AUR_HELPER="paru"
            elif command -v yay >/dev/null 2>&1; then
                AUR_HELPER="yay"
            fi

            if [[ -n "$AUR_HELPER" ]]; then
                $AUR_HELPER -S --needed "${MISSING_PKGS[@]}"
            else
                sudo pacman -S --needed "${MISSING_PKGS[@]}"
            fi
        fi
    else
        echo -e "${YELLOW}[!] Please ensure ${MISSING_PKGS[*]} are installed via your package manager.${RESET}"
    fi
else
    echo -e "${GREEN}[✓] All core dependencies found.${RESET}"
fi

# 2. Backup existing configuration
echo -e "\n${BOLD}[2/5] Creating Safety Backups...${RESET}"
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
mkdir -p "$BACKUP_BASE"

if [[ -d "$TARGET_DIR" ]]; then
    BACKUP_PATH="$BACKUP_BASE/shell_$TIMESTAMP"
    echo -e "${CYAN}[*] Backing up existing shell directory to $BACKUP_PATH...${RESET}"
    cp -r "$TARGET_DIR" "$BACKUP_PATH"
    echo -e "${GREEN}[✓] Shell backup saved.${RESET}"
fi

# 3. Installing Shell files
echo -e "\n${BOLD}[3/5] Deploying $SHELL_NAME Files...${RESET}"
mkdir -p "$TARGET_DIR"

# Check if script is running from inside cloned repo or curl
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd || echo "")"
if [[ -f "$SCRIPT_DIR/shell.qml" ]]; then
    echo -e "${CYAN}[*] Installing from local source repository...${RESET}"
    rsync -a --exclude='.git' --exclude='.backup' "$SCRIPT_DIR/" "$TARGET_DIR/"
else
    echo -e "${CYAN}[*] Cloning latest release from GitHub ($REPO_URL)...${RESET}"
    TEMP_CLONE=$(mktemp -d)
    git clone --depth=1 -b "$BRANCH" "$REPO_URL" "$TEMP_CLONE"
    rsync -a --exclude='.git' "$TEMP_CLONE/" "$TARGET_DIR/"
    rm -rf "$TEMP_CLONE"
fi

# Link configuration
mkdir -p "$(dirname "$CONFIG_DIR")"
rm -f "$CONFIG_DIR"
ln -sf "$TARGET_DIR" "$CONFIG_DIR"
echo -e "${GREEN}[✓] Configuration linked to $CONFIG_DIR.${RESET}"

# 4. Installing CLI binary
echo -e "\n${BOLD}[4/5] Installing 'ouroborus' Command-Line Interface...${RESET}"
mkdir -p "$BIN_DIR"
if [[ -f "$TARGET_DIR/bin/ouroborus" ]]; then
    cp "$TARGET_DIR/bin/ouroborus" "$BIN_DIR/ouroborus"
    chmod +x "$BIN_DIR/ouroborus"
    echo -e "${GREEN}[✓] 'ouroborus' installed to $BIN_DIR/ouroborus.${RESET}"
fi

# Ensure ~/.local/bin is in PATH
if [[ ":$PATH:" != *":$BIN_DIR:"* ]]; then
    echo -e "${YELLOW}[!] Adding $BIN_DIR to PATH in ~/.bashrc and ~/.zshrc...${RESET}"
    echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"
    if [[ -f "$HOME/.zshrc" ]]; then
        echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.zshrc"
    fi
fi

# 5. Hyprland autostart check
echo -e "\n${BOLD}[5/5] Checking Hyprland Autostart Integration...${RESET}"
HYPR_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.conf"
HYPR_LUA="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua"
if [[ -f "$HYPR_LUA" ]] && grep -Fq 'require("hypr-user")' "$HYPR_LUA"; then
    HYPR_USER="${XDG_CONFIG_HOME:-$HOME/.config}/caelestia/hypr-user.lua"
    mkdir -p "$(dirname "$HYPR_USER")"
    if ! grep -Fq 'infinite-desktop-v2' "$HYPR_USER" 2>/dev/null; then
        cat >> "$HYPR_USER" <<'LUA'

-- Infinite Desktop v2
dofile((os.getenv("XDG_DATA_HOME") or os.getenv("HOME") .. "/.local/share")
    .. "/caelestia-shell/scripts/infinite-desktop-v2/init.lua")
LUA
    fi
    if ! grep -Fq 'app-wheel-bindings.lua' "$HYPR_USER" 2>/dev/null; then
        cat >> "$HYPR_USER" <<'LUA'

-- App wheel
dofile((os.getenv("XDG_DATA_HOME") or os.getenv("HOME") .. "/.local/share")
    .. "/caelestia-shell/scripts/app-wheel-bindings.lua")
LUA
    fi
fi
if [[ -f "$HYPR_CONF" ]]; then
    if ! grep -q -E "quickshell|ouroborus|caelestia" "$HYPR_CONF"; then
        echo -e "${YELLOW}[?] Hyprland configuration detected without shell autostart.${RESET}"
        read -r -p "Add 'exec-once = quickshell -c caelestia -n -d' to hyprland.conf? [Y/n]: " add_autostart
        if [[ ! "$add_autostart" =~ ^[Nn]$ ]]; then
            echo -e "\n# Autostart Ouroborus Shell\nexec-once = quickshell -c caelestia -n -d" >> "$HYPR_CONF"
            echo -e "${GREEN}[✓] Added autostart entry to $HYPR_CONF.${RESET}"
        fi
    else
        echo -e "${GREEN}[✓] Hyprland shell autostart entry already present.${RESET}"
    fi
fi

echo -e "\n${GREEN}${BOLD}================================================================${RESET}"
echo -e "${GREEN}${BOLD}  ✨ $SHELL_NAME installed successfully! ✨${RESET}"
echo -e "${GREEN}${BOLD}================================================================${RESET}"
echo -e "You can control your shell anytime using the ${BOLD}ouroborus${RESET} CLI:"
echo -e "  • ${CYAN}ouroborus start${RESET}    - Launch the shell"
echo -e "  • ${CYAN}ouroborus status${RESET}   - Check shell status and memory"
echo -e "  • ${CYAN}ouroborus restart${RESET}  - Reload shell configuration"
echo -e "  • ${CYAN}ouroborus nexus${RESET}    - Open settings & control center"
echo -e "  • ${CYAN}ouroborus doctor${RESET}   - Audit dependencies"
echo -e "\nTo launch Ouroborus right now, run: ${BOLD}ouroborus start${RESET}\n"
