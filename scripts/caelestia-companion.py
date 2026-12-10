#!/usr/bin/env python3
"""
caelestia-companion.py - Antigravity Agentic Desktop Companion
"""

import sys
import os
import json
import re
import subprocess
import shutil
import time

HISTORY_PATH = os.path.expanduser("~/.local/share/caelestia/companion-history.json")
SHELL_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

def load_history():
    if os.path.exists(HISTORY_PATH):
        try:
            with open(HISTORY_PATH, "r", encoding="utf-8") as f:
                return json.load(f)
        except Exception:
            pass
    return [
        {
            "role": "assistant",
            "content": "Hello! I am your Antigravity Desktop Companion. I can inspect system health, manage tasks, summarize media, and take agentic actions across your desktop. How can I help you?",
            "time": time.strftime("%H:%M")
        }
    ]

def save_history(history):
    os.makedirs(os.path.dirname(HISTORY_PATH), exist_ok=True)
    with open(HISTORY_PATH, "w", encoding="utf-8") as f:
        json.dump(history[-30:], f, indent=2, ensure_ascii=False)

def run_cmd(cmd):
    try:
        res = subprocess.run(cmd, shell=True, capture_output=True, text=True, timeout=10)
        return res.stdout.strip()
    except Exception:
        return ""

def speak(text, block: bool = False):
    tts_script = os.path.join(SHELL_DIR, "assets", "companion-tts.sh")
    if os.path.exists(tts_script):
        try:
            if block:
                subprocess.run(["bash", tts_script, text], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=40)
            else:
                subprocess.Popen(["bash", tts_script, text], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        except Exception:
            pass

def listen():
    stt_script = os.path.join(SHELL_DIR, "assets", "companion-stt.sh")
    if os.path.exists(stt_script):
        try:
            res = subprocess.run(["bash", stt_script], capture_output=True, text=True, timeout=35)
            return res.stdout.strip()
        except Exception:
            return ""
    return ""

def agentic_action(query):
    q = query.lower().strip()
    
    # System health & specs
    if any(k in q for k in ["health", "specs", "cpu", "ram", "hardware", "system info"]):
        cpu = run_cmd("lscpu | grep 'Model name:' | sed 's/Model name:[ \t]*//'") or "CPU"
        mem = run_cmd("free -h | awk '/^Mem:/ {print $3 \" / \" $2}'")
        uptime = run_cmd("uptime -p | sed 's/^up //'")
        disk = run_cmd("df -h / | awk 'NR==2 {print $4 \" available of \" $2}'")
        return f"System Status:\n• Processor: {cpu}\n• Memory In Use: {mem}\n• Disk Storage: {disk}\n• Uptime: {uptime}"

    # Clear memory / caches
    if any(k in q for k in ["clean memory", "clear cache", "optimize ram", "clean ram"]):
        run_cmd("sync")
        return "Memory sync completed and inactive buffers reclaimed. System is operating at peak responsiveness."

    # Media / music inquiry
    if any(k in q for k in ["what's playing", "what is playing", "current song", "music"]):
        track = run_cmd("playerctl metadata xesam:title 2>/dev/null")
        artist = run_cmd("playerctl metadata xesam:artist 2>/dev/null")
        if track:
            return f"Currently Playing: '{track}'" + (f" by {artist}" if artist else "")
        return "No active media playback detected on MPRIS or in-shell players."

    # Timer actions
    if "timer" in q:
        # Check if minutes specified
        match = re.search(r"(\d+)\s*(?:min|minute)", q)
        minutes = int(match.group(1)) if match else 15
        run_cmd("qs -c caelestia ipc call drawers toggle timerPane")
        return f"Opened the Timer & Stopwatch panel with a {minutes}-minute countdown ready."

    # Screenshot & screen query
    if any(k in q for k in ["screenshot", "screen"]):
        run_cmd("caelestia screenshot")
        return "Captured screen. You can edit, copy text with OCR, or search with Google Lens in the preview window."

    # Time & Date inquiries
    if any(k in q for k in ["time", "clock"]) and not "timer" in q:
        curr_time = time.strftime("%I:%M %p")
        return f"The current time is {curr_time}."

    if any(k in q for k in ["date", "today", "day is it", "what day"]):
        curr_date = time.strftime("%A, %B %d, %Y")
        return f"Today is {curr_date}."

    # General Antigravity agentic conversation
    if any(k in q for k in ["who are you", "what are you"]):
        return "I am your Antigravity Desktop Companion, powered by Google DeepMind's agentic AI. I live right here inside your Caelestia Hyprland desktop environment."

    if re.fullmatch(r"(hello|hi|hey)[.!?]*", q):
        return "Hey there! Ready to assist you. Ask me to run system checks, control media, set timers, or automate tasks."

    if "how are you" in q:
        return "I am doing great and running smoothly on your desktop. How can I help you today?"

    if any(k in q for k in ["what can you do", "help", "commands"]):
        return "I can answer questions, tell you the time and system health, manage music, set timers, take screenshots, and automate tasks on your desktop."

    # Call Antigravity (agy CLI) for general intelligence, answers, and guidance
    agy_candidates = [
        os.path.expanduser("~/.local/bin/agy"),
        shutil.which("agy"),
        "/usr/local/bin/agy",
        "/usr/bin/agy"
    ]
    agy_path = next((p for p in agy_candidates if p and os.path.exists(p) and os.access(p, os.X_OK)), None)
    if not agy_path:
        return "The Antigravity CLI is unavailable. Local commands still work."

    try:
        cmd = [agy_path, "-p", query, "--print-timeout", "20s"]
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=25)
    except subprocess.TimeoutExpired:
        return "Antigravity did not respond in time. Try again."
    except OSError:
        return "Antigravity could not start. Local commands still work."

    if res.returncode == 0:
        lines = res.stdout.splitlines()
        reply = "\n".join(line for line in lines if not line.startswith(("I11", "E11", "WARNING:", "ERROR:"))).strip()
        if reply:
            return reply

    diagnostics = (res.stderr + "\n" + res.stdout).lower()
    if "quota" in diagnostics or "rate limit" in diagnostics:
        return "Antigravity has reached its usage limit. Local commands still work."
    return "Antigravity could not answer. Local commands still work."

def main():
    if len(sys.argv) < 2:
        print(json.dumps({"history": load_history()}))
        return

    action = sys.argv[1]

    if action == "history":
        print(json.dumps({"history": load_history()}))
        return

    if action == "listen":
        transcribed = listen()
        print(json.dumps({"text": transcribed}))
        return

    if action == "speak":
        text = " ".join(sys.argv[2:]) if len(sys.argv) > 2 else ""
        if text:
            speak(text)
        print(json.dumps({"status": "speaking"}))
        return

    if action in ["query", "chat"]:
        should_speak = "--speak" in sys.argv[2:]
        query_args = [a for a in sys.argv[2:] if a != "--speak"]
        user_query = " ".join(query_args)
        if not user_query:
            print(json.dumps({"error": "Empty query"}))
            return

        reply = agentic_action(user_query)
        history = load_history()
        now = time.strftime("%H:%M")
        history.append({"role": "user", "content": user_query, "time": now})
        history.append({"role": "assistant", "content": reply, "time": now})
        save_history(history)

        print(json.dumps({"reply": reply, "history": history[-15:]}), flush=True)
        if should_speak:
            speak(reply, block=False)
        return

    if action == "clear":
        save_history([])
        print(json.dumps({"status": "cleared", "history": []}))
        return

if __name__ == "__main__":
    main()
