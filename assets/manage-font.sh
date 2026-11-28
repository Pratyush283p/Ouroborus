#!/usr/bin/env bash
set -euo pipefail

FONTS_USER="$HOME/.local/share/fonts"

list_fonts() {
    fc-list : family 2>/dev/null | tr ',' '\n' | sed 's/^[ \t]*//;s/[ \t]*$//' | grep -v '^$' | sort -u || true
}

install_font() {
    local src="$1"
    if [[ ! -e "$src" ]]; then
        echo "ERROR:File not found: $src" >&2
        exit 1
    fi

    mkdir -p "$FONTS_USER"
    local family=""

    if [[ "$src" =~ \.zip$ ]]; then
        local tmpdir
        tmpdir=$(mktemp -d "/tmp/font-install.XXXXXX")
        trap 'rm -rf "$tmpdir"' EXIT
        unzip -q -o "$src" -d "$tmpdir"
        find "$tmpdir" -type f \( -name "*.ttf" -o -name "*.otf" -o -name "*.woff2" -o -name "*.woff" \) -exec cp {} "$FONTS_USER/" \;
        local sample
        sample=$(find "$tmpdir" -type f \( -name "*.ttf" -o -name "*.otf" \) | head -n 1 || true)
        if [[ -n "$sample" ]]; then
            family=$(fc-scan --format "%{family[0]}" "$sample" 2>/dev/null || true)
        fi
    elif [[ "$src" =~ \.(ttf|otf|woff2|woff)$ ]]; then
        cp "$src" "$FONTS_USER/"
        family=$(fc-scan --format "%{family[0]}" "$src" 2>/dev/null || true)
    elif [[ -d "$src" ]]; then
        find "$src" -type f \( -name "*.ttf" -o -name "*.otf" -o -name "*.woff2" -o -name "*.woff" \) -exec cp {} "$FONTS_USER/" \;
        local sample
        sample=$(find "$src" -type f \( -name "*.ttf" -o -name "*.otf" \) | head -n 1 || true)
        if [[ -n "$sample" ]]; then
            family=$(fc-scan --format "%{family[0]}" "$sample" 2>/dev/null || true)
        fi
    else
        echo "ERROR:Unsupported font format: $src" >&2
        exit 1
    fi

    fc-cache -f "$FONTS_USER" >/dev/null 2>&1 || true

    if [[ -z "$family" ]]; then
        family=$(basename "$src" | sed -E 's/\.[^.]+$//')
    fi

    echo "INSTALLED:$family"
}

case "${1:-}" in
    list)
        list_fonts
        ;;
    install)
        install_font "${2:-}"
        ;;
    *)
        echo "Usage: $0 {list|install <font_or_zip>}"
        exit 1
        ;;
esac
