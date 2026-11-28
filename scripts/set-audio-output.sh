#!/usr/bin/env bash
sink="${1:-alsa_output.pci-0000_00_1f.3.analog-stereo}"
port="${2:-}"

if [ -n "$port" ]; then
    card=""
    if command -v pactl >/dev/null 2>&1; then
        card=$(pactl list sinks 2>/dev/null | awk -v s="$sink" '
            /Name:/ { match_sink = ($2 == s) }
            match_sink && /alsa\.card =/ { gsub(/"/, "", $3); print $3; exit }
        ')
    fi
    card="${card:-0}"
    pactl set-sink-port "$sink" "$port" 2>/dev/null || true
    if [ "$port" = "analog-output-headphones" ]; then
        amixer -c "$card" set 'Headphone' unmute 100% 2>/dev/null || true
        amixer -c "$card" set 'Master' unmute 2>/dev/null || true
    elif [ "$port" = "analog-output-lineout" ] || [ "$port" = "analog-output-speaker" ]; then
        amixer -c "$card" set 'Front' unmute 100% 2>/dev/null || true
        amixer -c "$card" set 'Master' unmute 2>/dev/null || true
    fi
fi

# Also ensure default sink
pactl set-default-sink "$sink" 2>/dev/null || true
