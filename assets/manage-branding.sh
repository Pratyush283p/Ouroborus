#!/usr/bin/env bash
set -euo pipefail

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/caelestia"
BRANDING_FILE="$CONFIG_DIR/shell-branding.json"
BIN_DIR="$HOME/.local/bin"

mkdir -p "$CONFIG_DIR" "$BIN_DIR" 2>/dev/null || true

RESERVED_COMMANDS=(
    "cd" "ls" "cat" "grep" "find" "rm" "cp" "mv" "echo" "sudo" "su" "sh" "bash"
    "zsh" "fish" "python" "python3" "git" "hyprctl" "qs" "quickshell" "pacman"
    "yay" "paru" "systemctl" "journalctl" "exit" "return" "export" "alias" "eval"
    "exec" "which" "type" "test" "true" "false" "chmod" "chown" "kill" "killall"
    "pkill" "pgrep" "mkdir" "rmdir" "touch" "sed" "awk" "curl" "wget" "nano" "vim"
    "nvim" "head" "tail" "less" "more" "ps" "top" "htop" "btop" "df" "du" "free"
    "ip" "ss" "ping" "tar" "gzip" "unzip" "clear" "reset" "whoami" "id" "uname"
    "man" "info" "env" "set" "unset" "read" "source" "trap" "history" "help"
)

is_reserved() {
    local cmd="$1"
    for r in "${RESERVED_COMMANDS[@]}"; do
        if [[ "$cmd" == "$r" ]]; then
            return 0
        fi
    done
    return 1
}

validate_cmd() {
    local name="$1"
    local cur_alias="${2:-}"

    if [[ -z "$name" ]]; then
        echo "EMPTY"
        return 0
    fi

    # Check alphanumeric with hyphens or underscores
    if [[ ! "$name" =~ ^[a-z0-9_-]+$ ]]; then
        echo "ERROR:Command name can only contain lowercase letters, numbers, hyphens, and underscores."
        return 1
    fi

    # Check minimum length
    if [[ ${#name} -lt 2 ]]; then
        echo "ERROR:Command name must be at least 2 characters long."
        return 1
    fi

    # Check reserved Linux/shell keywords
    if is_reserved "$name"; then
        echo "ERROR:Keyword '$name' is a standard Linux/shell command. Choose a different name."
        return 1
    fi

    # Check if command already exists in system PATH (other than our own local alias wrapper)
    local existing
    existing=$(type -P "$name" 2>/dev/null || true)
    if [[ -n "$existing" ]]; then
        # If it points to our own generated script in ~/.local/bin, it is allowed
        if [[ "$existing" == "$BIN_DIR/$name" ]]; then
            if [[ -f "$existing" ]] && grep -q "Auto-generated synonym for caelestia" "$existing" 2>/dev/null; then
                echo "VALID:Currently active alias"
                return 0
            elif [[ "$name" == "$cur_alias" ]]; then
                echo "VALID:Currently active alias"
                return 0
            fi
        fi
        echo "ERROR:Command '$name' already exists at $existing. Choose a unique name to avoid system conflicts."
        return 1
    fi

    echo "VALID:Available"
    return 0
}

apply_alias() {
    local name="$1"
    local old_name="${2:-}"

    # Clean up old alias if different
    if [[ -n "$old_name" && "$old_name" != "$name" && -f "$BIN_DIR/$old_name" ]]; then
        if grep -q "Auto-generated synonym for caelestia" "$BIN_DIR/$old_name" 2>/dev/null; then
            rm -f "$BIN_DIR/$old_name"
        fi
    fi

    if [[ -z "$name" ]]; then
        echo "CLEARED"
        return 0
    fi

    # Validate before creating
    local val
    val=$(validate_cmd "$name" "$old_name")
    if [[ "$val" =~ ^ERROR: ]]; then
        echo "$val" >&2
        return 1
    fi

    # Create wrapper script in ~/.local/bin
    cat << 'EOF' > "$BIN_DIR/$name"
#!/usr/bin/env bash
# Auto-generated synonym for caelestia
export LD_LIBRARY_PATH="$HOME/.local/lib:${LD_LIBRARY_PATH:-}"
export QML2_IMPORT_PATH="$HOME/.local/lib/qt6/qml:${QML2_IMPORT_PATH:-}"
export QML_IMPORT_PATH="$HOME/.local/lib/qt6/qml:${QML_IMPORT_PATH:-}"
exec /usr/bin/caelestia "$@"
EOF

    chmod +x "$BIN_DIR/$name"
    echo "APPLIED:$name"
    return 0
}

remove_alias() {
    local name="$1"
    if [[ -n "$name" && -f "$BIN_DIR/$name" ]]; then
        if grep -q "Auto-generated synonym for caelestia" "$BIN_DIR/$name" 2>/dev/null; then
            rm -f "$BIN_DIR/$name"
            echo "REMOVED:$name"
            return 0
        fi
    fi
    echo "NONE"
    return 0
}

SHELL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STOCK_LOGO="$SHELL_DIR/assets/logo.svg.stock_backup"
ACTIVE_LOGO="$SHELL_DIR/assets/logo.svg"

apply_logo() {
    local source="${1:-}"
    source="${source#file://}"
    if [[ -z "$source" || ! -f "$source" ]]; then
        echo "ERROR:Source file does not exist: $source" >&2
        return 1
    fi

    # Ensure stock backup exists
    if [[ ! -f "$STOCK_LOGO" && -f "$ACTIVE_LOGO" ]]; then
        cp -a "$ACTIVE_LOGO" "$STOCK_LOGO"
    fi

    local ext="${source##*.}"
    local dest="$CONFIG_DIR/custom-logo.$ext"
    cp -a "$source" "$dest"

    # If it is an SVG, also update active logo.svg directly
    if [[ "${ext,,}" == "svg" ]]; then
        cp -a "$source" "$ACTIVE_LOGO"
    fi
    echo "APPLIED_LOGO:$dest"
    return 0
}

restore_logo() {
    if [[ -f "$STOCK_LOGO" ]]; then
        cp -a "$STOCK_LOGO" "$ACTIVE_LOGO"
    fi
    rm -f "$CONFIG_DIR"/custom-logo.* 2>/dev/null || true
    echo "RESTORED_LOGO"
    return 0
}

case "${1:-}" in
    validate)
        validate_cmd "${2:-}" "${3:-}"
        ;;
    apply)
        apply_alias "${2:-}" "${3:-}"
        ;;
    remove)
        remove_alias "${2:-}"
        ;;
    apply-logo)
        apply_logo "${2:-}"
        ;;
    restore-logo)
        restore_logo
        ;;
    *)
        echo "Usage: $0 {validate <name> [cur_alias]|apply <name> [old_name]|remove <name>|apply-logo <path>|restore-logo}" >&2
        exit 1
        ;;
esac
