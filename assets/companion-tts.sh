#!/usr/bin/env bash
#
# companion-tts.sh - Text-To-Speech backend for Antigravity Desktop Companion
#
# Configurable TTS: Currently using espeak-ng as lightweight local engine.
# When ready to configure high-quality neural voice (Piper, Coqui, etc.),
# set VOICE_ENGINE in ~/.config/caelestia/companion-voice.conf
#

text="${1:-}"
if [ -z "$text" ]; then
    text=$(cat)
fi
[ -z "$text" ] && exit 0

conf_file="${HOME}/.config/caelestia/companion-voice.conf"
engine="espeak-ng"
voice="en-us"
speed="165"

if [ -f "$conf_file" ]; then
    # shellcheck disable=SC1090
    source "$conf_file"
fi

case "$engine" in
    piper)
        if command -v piper >/dev/null 2>&1 && [ -n "${model:-}" ] && [ -f "$model" ]; then
            echo "$text" | piper --model "$model" --output-raw | aplay -r 22050 -f S16_LE -t raw -q >/dev/null 2>&1
            exit 0
        fi
        ;;
    spd-say)
        if command -v spd-say >/dev/null 2>&1; then
            spd-say -r "$speed" "$text"
            exit 0
        fi
        ;;
esac

if command -v espeak-ng >/dev/null 2>&1; then
    espeak-ng -s "$speed" -v "$voice" "$text" >/dev/null 2>&1
fi
