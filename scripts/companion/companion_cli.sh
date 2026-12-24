#!/usr/bin/env bash
# companion_cli.sh - Management and Interaction CLI for Ouroborus Companion AI (Ava)
set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PID_FILE="/tmp/ouroborus_companion.pid"
SOCK_FILE="/tmp/ouroborus_companion.sock"
PYTHON_BIN="python3"

# Colors
CYAN="\033[1;36m"
GREEN="\033[1;32m"
YELLOW="\033[1;33m"
PURPLE="\033[1;35m"
RED="\033[1;31m"
BOLD="\033[1m"
NC="\033[0m"

function show_help() {
    echo -e "${CYAN}${BOLD}Ouroborus Companion AI (Project Ava)${NC}"
    echo -e "Usage: $(basename "$0") <command> [arguments]\n"
    echo -e "${BOLD}Commands:${NC}"
    echo -e "  ${GREEN}start${NC}         Start companion daemon in background (/tmp/ouroborus_companion.sock)"
    echo -e "  ${GREEN}stop${NC}          Stop running companion daemon"
    echo -e "  ${GREEN}restart${NC}       Restart companion daemon"
    echo -e "  ${GREEN}status${NC}        Check daemon status, PID, and live emotional state"
    echo -e "  ${GREEN}chat${NC} <msg>    Send a message or agentic command to Ava"
    echo -e "  ${GREEN}listen${NC}        Record microphone via Whisper VAD and transcribe"
    echo -e "  ${GREEN}converse${NC}      Listen, think, and speak Ava's live response"
    echo -e "  ${GREEN}hud${NC}           Launch merged Holographic HUD (Earth + Face + Jarvis Orb)"
    echo -e "  ${GREEN}orb${NC}           Launch 3D Holographic Gyroscope Orb in browser/webview"
    echo -e "  ${GREEN}avatar${NC}        Launch 3D Anime Avatar in browser/webview"
    echo -e "  ${GREEN}view${NC}          Launch standalone Quickshell HUD window"
    echo -e "  ${GREEN}vision${NC}        Capture desktop screen and ask Ava to inspect"
    echo -e "  ${GREEN}telemetry${NC}     Query companion live telemetry (CPU, RAM, GPU, thermals)"
    echo -e "  ${GREEN}reset${NC}         Reset personality and emotional matrix to butler baseline"
    echo -e "  ${GREEN}test${NC}          Run diagnostic suite for all companion subsystems"
}

function is_daemon_running() {
    if [[ -f "$PID_FILE" ]]; then
        local pid
        pid=$(cat "$PID_FILE")
        if kill -0 "$pid" 2>/dev/null; then
            return 0
        fi
    fi
    return 1
}

function start_daemon() {
    if is_daemon_running; then
        echo -e "${YELLOW}[!] Daemon is already running (PID: $(cat "$PID_FILE"))${NC}"
        return 0
    fi

    echo -e "${CYAN}[*] Starting Ouroborus Companion Daemon...${NC}"
    nohup "$PYTHON_BIN" "$SCRIPT_DIR/companion_daemon.py" server > /tmp/ouroborus_companion.log 2>&1 &
    local new_pid=$!
    echo "$new_pid" > "$PID_FILE"
    sleep 0.8

    if kill -0 "$new_pid" 2>/dev/null; then
        echo -e "${GREEN}[✓] Daemon running on PID $new_pid (Socket: $SOCK_FILE)${NC}"
    else
        echo -e "${RED}[✗] Failed to start daemon. Check /tmp/ouroborus_companion.log${NC}"
        return 1
    fi
}

function stop_daemon() {
    if is_daemon_running; then
        local pid
        pid=$(cat "$PID_FILE")
        echo -e "${YELLOW}[*] Stopping daemon (PID: $pid)...${NC}"
        kill "$pid" 2>/dev/null || true
        rm -f "$PID_FILE" "$SOCK_FILE"
        "$PYTHON_BIN" -c "import sys; sys.path.insert(0, '$SCRIPT_DIR'); from companion_daemon import CompanionDaemon; CompanionDaemon().unload_local_model()" 2>/dev/null || true
        echo -e "${GREEN}[✓] Daemon stopped cleanly (VRAM freed).${NC}"
    else
        echo -e "${CYAN}[i] Daemon is not running.${NC}"
        rm -f "$PID_FILE" "$SOCK_FILE"
    fi
}

function check_status() {
    echo -e "${CYAN}${BOLD}=== Ouroborus Companion Status ===${NC}"
    if is_daemon_running; then
        echo -e "Daemon Status:  ${GREEN}Active${NC} (PID: $(cat "$PID_FILE"))"
        echo -e "IPC Socket:     ${GREEN}$SOCK_FILE${NC}"
    else
        echo -e "Daemon Status:  ${YELLOW}Inactive (Standby Mode)${NC}"
    fi

    echo -e "\n${BOLD}Emotional Matrix & Memory:${NC}"
    "$PYTHON_BIN" "$SCRIPT_DIR/personality_engine.py"
}

function send_chat() {
    local message="$*"
    if [[ -z "$message" ]]; then
        echo -e "${RED}[!] Please specify a message: companion_cli.sh chat \"Hello Ava\"${NC}"
        exit 1
    fi

    # If socket is open, use socket query; otherwise fallback to direct daemon call
    if [[ -S "$SOCK_FILE" ]] && command -v nc >/dev/null 2>&1; then
        local payload
        payload=$(printf '{"action":"chat","message":%s}' "$(echo "$message" | jq -R -s .)")
        echo "$payload" | nc -U "$SOCK_FILE" | jq . 2>/dev/null || "$PYTHON_BIN" "$SCRIPT_DIR/companion_daemon.py" chat "$message"
    else
        "$PYTHON_BIN" "$SCRIPT_DIR/companion_daemon.py" chat "$message"
    fi
}

case "${1:-}" in
    start)
        start_daemon
        ;;
    stop)
        stop_daemon
        ;;
    restart)
        stop_daemon
        sleep 0.5
        start_daemon
        ;;
    status)
        check_status
        ;;
    chat)
        shift
        send_chat "$@"
        ;;
    speak)
        shift
        "$PYTHON_BIN" "$SCRIPT_DIR/voice_engine.py" "$*"
        ;;
    listen)
        "$PYTHON_BIN" "$SCRIPT_DIR/companion_daemon.py" listen
        ;;
    converse)
        "$PYTHON_BIN" "$SCRIPT_DIR/companion_daemon.py" converse
        ;;
    hud)
        echo -e "${CYAN}[*] Launching Unified Holographic HUD on http://127.0.0.1:18420 ...${NC}"
        nohup "$PYTHON_BIN" "$SCRIPT_DIR/hud_server.py" > /tmp/ouroborus_hud.log 2>&1 &
        sleep 0.6
        xdg-open "http://127.0.0.1:18420" >/dev/null 2>&1 &
        ;;
    orb)
        echo -e "${CYAN}[*] Opening 3D Holographic Gyroscope Orb...${NC}"
        xdg-open "$SCRIPT_DIR/companion_orb.html" >/dev/null 2>&1 &
        ;;
    avatar)
        echo -e "${CYAN}[*] Opening 3D Anime Avatar Viewport...${NC}"
        xdg-open "$SCRIPT_DIR/companion_avatar.html" >/dev/null 2>&1 &
        ;;
    view)
        echo -e "${CYAN}[*] Launching Quickshell Companion HUD View...${NC}"
        qs -p "$SCRIPT_DIR/companion_view.qml" >/dev/null 2>&1 &
        ;;
    vision)
        echo -e "${CYAN}[*] Capturing screen for Ava's visual inspection...${NC}"
        send_chat "Please look at my screen and tell me what you see."
        ;;
    telemetry)
        "$PYTHON_BIN" "$SCRIPT_DIR/companion_daemon.py" telemetry
        ;;
    reset)
        echo -e "${YELLOW}[*] Resetting companion memory and emotions...${NC}"
        rm -f "$HOME/.local/state/ouroborus/companion_state.json" "$HOME/.local/state/ouroborus/companion_memory.json"
        echo -e "${GREEN}[✓] State reset to pristine butler baseline.${NC}"
        ;;
    test)
        echo -e "${CYAN}${BOLD}[*] Running Comprehensive Companion Test Suite...${NC}"
        "$PYTHON_BIN" "$SCRIPT_DIR/test_companion.py"
        echo -e "\n${BOLD}Visual Components Audit:${NC}"
        [[ -f "$SCRIPT_DIR/companion_orb.html" ]] && echo -e "   companion_orb.html:    ${GREEN}PRESENT${NC}" || echo -e "   companion_orb.html:    ${RED}MISSING${NC}"
        [[ -f "$SCRIPT_DIR/companion_avatar.html" ]] && echo -e "   companion_avatar.html: ${GREEN}PRESENT${NC}" || echo -e "   companion_avatar.html: ${RED}MISSING${NC}"
        [[ -f "$SCRIPT_DIR/companion_view.qml" ]] && echo -e "   companion_view.qml:    ${GREEN}PRESENT${NC}" || echo -e "   companion_view.qml:    ${RED}MISSING${NC}"
        [[ -f "$SCRIPT_DIR/CompanionSettings.qml" ]] && echo -e "   CompanionSettings.qml: ${GREEN}PRESENT${NC}" || echo -e "   CompanionSettings.qml: ${RED}MISSING${NC}"
        echo -e "${GREEN}${BOLD}[✓] Diagnostics completed.${NC}"
        ;;
    *)
        show_help
        ;;
esac
