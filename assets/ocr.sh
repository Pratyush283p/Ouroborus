#!/usr/bin/env bash

# High performance OCR grabber with acoustic feedback and rich clipboard notification
SOUND_DIR="/home/pratyush283p/.local/share/caelestia-shell/assets/sounds"

play_sfx() {
    local file="$1"
    if [ -f "$file" ]; then
        if command -v pw-play >/dev/null 2>&1; then
            pw-play --volume 0.7 "$file" >/dev/null 2>&1 &
        elif command -v paplay >/dev/null 2>&1; then
            paplay "$file" >/dev/null 2>&1 &
        fi
    fi
}

# If an image path is provided as an argument, OCR that file; otherwise prompt to select a region.
if [ -n "$1" ] && [ -f "$1" ]; then
    text=$(tesseract "$1" stdout --psm 6 -l eng 2>/dev/null | tr '\n' ' ' | sed 's/  */ /g; s/^ //; s/ $//')
else
    region=$(slurp)
    [ -z "$region" ] && exit 0
    text=$(grim -g "$region" - | tesseract stdin stdout --psm 6 -l eng 2>/dev/null | tr '\n' ' ' | sed 's/  */ /g; s/^ //; s/ $//')
fi

if [ -n "$text" ]; then
    printf '%s' "$text" | wl-copy
    play_sfx "$SOUND_DIR/claude/tick-1.wav"
    snippet="${text:0:80}"
    [ ${#text} -gt 80 ] && snippet="${snippet}..."
    notify-send -a "Caelestia OCR" "Text Copied to Clipboard" "$snippet"
else
    play_sfx "$SOUND_DIR/warning/alert.wav"
    notify-send -a "Caelestia OCR" -u low "OCR" "No readable text detected"
fi
