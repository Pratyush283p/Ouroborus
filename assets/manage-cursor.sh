#!/usr/bin/env bash
set -euo pipefail

ICONS_USER="$HOME/.local/share/icons"
ICONS_LEGACY="$HOME/.icons"
ICONS_SYS="/usr/share/icons"
HYPR_VARS="$HOME/.config/hypr/variables.lua"

list_themes() {
    for d in "$ICONS_USER" "$ICONS_LEGACY" "$ICONS_SYS"; do
        if [[ -d "$d" ]]; then
            find "$d" -maxdepth 2 -type d -name "cursors" 2>/dev/null | while read -r p; do
                theme_dir=$(dirname "$p")
                basename "$theme_dir"
            done
        fi
    done | sort -u | grep -v "^default$" || true
}

get_current() {
    local theme size
    theme=$(gsettings get org.gnome.desktop.interface cursor-theme 2>/dev/null | tr -d "'" || echo "Adwaita")
    size=$(gsettings get org.gnome.desktop.interface cursor-size 2>/dev/null || echo "24")
    if [[ -z "$theme" ]]; then
        theme="Adwaita"
    fi
    echo "THEME:$theme"
    echo "SIZE:$size"
}

set_theme() {
    local theme="${1:-Adwaita}"
    local size="${2:-}"

    if [[ -z "$size" ]]; then
        size=$(gsettings get org.gnome.desktop.interface cursor-size 2>/dev/null || echo "24")
    fi

    # 1. Hyprland live update
    hyprctl setcursor "$theme" "$size" >/dev/null 2>&1 || true

    # 2. GNOME / GTK settings
    gsettings set org.gnome.desktop.interface cursor-theme "$theme" >/dev/null 2>&1 || true
    gsettings set org.gnome.desktop.interface cursor-size "$size" >/dev/null 2>&1 || true

    # 3. Update hypr/variables.lua if present
    if [[ -f "$HYPR_VARS" ]]; then
        sed -i -E "s/cursorTheme[ \t]*=[ \t]*\"[^\"]*\"/cursorTheme = \"$theme\"/" "$HYPR_VARS" 2>/dev/null || true
        sed -i -E "s/cursorSize[ \t]*=[ \t]*[0-9]+/cursorSize = $size/" "$HYPR_VARS" 2>/dev/null || true
    fi

    # 4. Update ~/.icons/default/index.theme for XWayland
    mkdir -p "$ICONS_LEGACY/default"
    cat <<EOF > "$ICONS_LEGACY/default/index.theme"
[Icon Theme]
Name=Default
Comment=Default Cursor Theme
Inherits=$theme
EOF

    echo "SET:$theme:$size"
}

install_cursor() {
    local src="$1"
    if [[ ! -e "$src" ]]; then
        echo "ERROR:File not found: $src" >&2
        exit 1
    fi

    mkdir -p "$ICONS_USER"
    local tmpdir
    tmpdir=$(mktemp -d "/tmp/cursor-install.XXXXXX")
    trap 'rm -rf "$tmpdir"' EXIT

    if [[ -d "$src" ]]; then
        cp -r "$src" "$tmpdir/"
    elif [[ "$src" =~ \.(tar\.gz|tgz)$ ]]; then
        tar -xzf "$src" -C "$tmpdir"
    elif [[ "$src" =~ \.(tar\.xz|txz)$ ]]; then
        tar -xJf "$src" -C "$tmpdir"
    elif [[ "$src" =~ \.(tar\.bz2|tbz2)$ ]]; then
        tar -xjf "$src" -C "$tmpdir"
    elif [[ "$src" =~ \.tar$ ]]; then
        tar -xf "$src" -C "$tmpdir"
    elif [[ "$src" =~ \.zip$ ]]; then
        unzip -q -o "$src" -d "$tmpdir"
    else
        echo "ERROR:Unsupported file format: $src" >&2
        exit 1
    fi

    # Locate directory containing cursors/
    local cursor_dir theme_name target_dir
    cursor_dir=$(find "$tmpdir" -maxdepth 3 -type d -name "cursors" | head -n 1)

    if [[ -z "$cursor_dir" ]]; then
        echo "ERROR:No 'cursors' directory found in archive" >&2
        exit 1
    fi

    theme_dir=$(dirname "$cursor_dir")
    theme_name=$(basename "$theme_dir")
    target_dir="$ICONS_USER/$theme_name"

    rm -rf "$target_dir"
    mkdir -p "$target_dir"
    cp -r "$theme_dir"/* "$target_dir/"

    set_theme "$theme_name" ""
    echo "INSTALLED:$theme_name"
}

case "${1:-}" in
    list)
        list_themes
        ;;
    get)
        get_current
        ;;
    set)
        set_theme "${2:-Adwaita}" "${3:-}"
        ;;
    install)
        install_cursor "${2:-}"
        ;;
    *)
        echo "Usage: $0 {list|get|set <theme> [size]|install <archive_or_dir>}"
        exit 1
        ;;
esac
