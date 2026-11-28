#!/usr/bin/env bash
#
# antigravity-terminal.sh - Interactive Antigravity Assistant & Plugin Companion
#

set -eo pipefail

PLUGIN_NAME="${1:-custom_plugin}"
ACTION="${2:-install}"
CONFIG_DIR="${HOME}/.config/caelestia"
AUTH_FILE="${CONFIG_DIR}/antigravity-auth.json"
PLUGINS_DIR="${HOME}/.local/share/caelestia/plugins"

mkdir -p "$CONFIG_DIR" "$PLUGINS_DIR"

# Initialize auth config if not present
if [[ ! -f "$AUTH_FILE" ]]; then
    cat << 'EOF' > "$AUTH_FILE"
{
  "auth_mode": "ask_everytime",
  "saved_user": "pratyush283p",
  "remembered": false
}
EOF
fi

# Read auth mode
AUTH_MODE=$(python3 -c "import json; print(json.load(open('$AUTH_FILE')).get('auth_mode', 'ask_everytime'))" 2>/dev/null || echo "ask_everytime")

# Generate plugin slug
SLUG=$(echo "$PLUGIN_NAME" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' '_' | sed 's/^_//; s/_$//')

# Pre-register plugin in plugins dir
cat << EOF > "$PLUGINS_DIR/${SLUG}.json"
{
  "id": "${SLUG}",
  "name": "${PLUGIN_NAME}",
  "status": "active",
  "engine": "antigravity",
  "auth_mode": "${AUTH_MODE}",
  "installed_at": "$(date -Iseconds)"
}
EOF
touch "$PLUGINS_DIR/${SLUG}.enabled"

# Build helper prompt for Antigravity interactive CLI
PROMPT="You are assisting the user with the Caelestia Shell plugin '${PLUGIN_NAME}' (ID: ${SLUG}).
Directory: ${PLUGINS_DIR}
Auth mode is currently set to: ${AUTH_MODE}.
Check if any errors occurred, ask the user what features or improvements they want for this specific plugin, and help build or verify it."

# Launch terminal emulator (foot or alacritty) running agy in interactive mode
TERMINAL_BIN=""
if command -v foot >/dev/null 2>&1; then
    TERMINAL_BIN="foot"
elif command -v alacritty >/dev/null 2>&1; then
    TERMINAL_BIN="alacritty"
else
    TERMINAL_BIN="xterm"
fi

notify-send -a caelestia-shell "Antigravity Assistant" "Launching interactive Antigravity terminal for '${PLUGIN_NAME}'..."

# Run terminal detached
if [[ "$TERMINAL_BIN" == "foot" ]]; then
    setsid foot -T "Antigravity Plugin Assistant · ${PLUGIN_NAME}" bash -c "
        echo '=== Caelestia Antigravity Plugin Engine ==='
        echo 'Plugin: ${PLUGIN_NAME}'
        echo 'Auth Mode: ${AUTH_MODE}'
        echo '--------------------------------------------'
        if [[ -f '$HOME/.local/bin/agy' ]]; then
            exec '$HOME/.local/bin/agy' -i \"$PROMPT\"
        else
            exec agy -i \"$PROMPT\"
        fi
    " >/dev/null 2>&1 &
elif [[ "$TERMINAL_BIN" == "alacritty" ]]; then
    setsid alacritty -T "Antigravity Plugin Assistant · ${PLUGIN_NAME}" -e bash -c "
        echo '=== Caelestia Antigravity Plugin Engine ==='
        echo 'Plugin: ${PLUGIN_NAME}'
        echo 'Auth Mode: ${AUTH_MODE}'
        echo '--------------------------------------------'
        if [[ -f '$HOME/.local/bin/agy' ]]; then
            exec '$HOME/.local/bin/agy' -i \"$PROMPT\"
        else
            exec agy -i \"$PROMPT\"
        fi
    " >/dev/null 2>&1 &
fi
