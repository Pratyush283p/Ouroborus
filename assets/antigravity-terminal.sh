#!/usr/bin/env bash
#
# antigravity-terminal.sh - Interactive AI Plugin Assistant
#

set -eo pipefail

PLUGIN_NAME="${1:-custom_plugin}"
ACTION="${2:-install}"
ENGINE="${3:-agy}"
CONFIG_DIR="${HOME}/.config/caelestia"
AUTH_FILE="${CONFIG_DIR}/antigravity-auth.json"
PLUGINS_DIR="${HOME}/.local/share/caelestia/plugins"

mkdir -p "$CONFIG_DIR" "$PLUGINS_DIR"

if [[ ! -f "$AUTH_FILE" ]]; then
    cat << 'EOF' > "$AUTH_FILE"
{
  "auth_mode": "ask_everytime",
  "saved_user": "pratyush283p",
  "remembered": false
}
EOF
fi

AUTH_MODE=$(python3 -c "import json; print(json.load(open('$AUTH_FILE')).get('auth_mode', 'ask_everytime'))" 2>/dev/null || echo "ask_everytime")
SLUG=$(echo "$PLUGIN_NAME" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9' '_' | sed 's/^_//; s/_$//')

cat << EOF > "$PLUGINS_DIR/${SLUG}.json"
{
  "id": "${SLUG}",
  "name": "${PLUGIN_NAME}",
  "status": "active",
  "engine": "${ENGINE}",
  "auth_mode": "${AUTH_MODE}",
  "installed_at": "$(date -Iseconds)"
}
EOF
touch "$PLUGINS_DIR/${SLUG}.enabled"

PROMPT="You are assisting the user with the Ouroborus Shell plugin '${PLUGIN_NAME}' (ID: ${SLUG}).
Directory: ${PLUGINS_DIR}
Auth mode is currently set to: ${AUTH_MODE}.
Check if any errors occurred, ask the user what features or improvements they want for this specific plugin, and help build or verify it."

TERMINAL_BIN="xterm"
if command -v foot >/dev/null 2>&1; then
    TERMINAL_BIN="foot"
elif command -v alacritty >/dev/null 2>&1; then
    TERMINAL_BIN="alacritty"
fi

export PATH="$HOME/.local/bin:$PATH"
case "$ENGINE" in
    claude)   RUN_CMD="claude \"$PROMPT\"" ;;
    codex)    RUN_CMD="codex \"$PROMPT\"" ;;
    opencode) RUN_CMD="opencode" ;;
    aider)    RUN_CMD="aider --message \"$PROMPT\"" ;;
    gemini)   RUN_CMD="gemini -i \"$PROMPT\"" ;;
    deepseek) RUN_CMD="deepseek \"$PROMPT\"" ;;
    goose)    RUN_CMD="goose session start" ;;
    *)        RUN_CMD="agy -i \"$PROMPT\"" ;;
esac

notify-send -a caelestia-shell "Plugin Assistant (${ENGINE})" "Launching interactive ${ENGINE} terminal for '${PLUGIN_NAME}'..."

if [[ "$TERMINAL_BIN" == "foot" ]]; then
    setsid foot -T "Plugin Assistant (${ENGINE}) · ${PLUGIN_NAME}" bash -c "
        export PATH=\"\$HOME/.local/bin:\$PATH\"
        echo '=== Ouroborus Plugin Engine (${ENGINE}) ==='
        echo 'Plugin: ${PLUGIN_NAME}'
        echo '--------------------------------------------'
        exec ${RUN_CMD}
    " >/dev/null 2>&1 &
elif [[ "$TERMINAL_BIN" == "alacritty" ]]; then
    setsid alacritty -T "Plugin Assistant (${ENGINE}) · ${PLUGIN_NAME}" -e bash -c "
        export PATH=\"\$HOME/.local/bin:\$PATH\"
        echo '=== Ouroborus Plugin Engine (${ENGINE}) ==='
        echo 'Plugin: ${PLUGIN_NAME}'
        echo '--------------------------------------------'
        exec ${RUN_CMD}
    " >/dev/null 2>&1 &
fi
