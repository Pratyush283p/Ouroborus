#!/usr/bin/env python3
"""
companion_daemon.py - Agentic Core Daemon & Tool Runner for Ouroborus Companion.

Features:
  1. Integrates PersonalityEngine for real human butler identity & emotional state.
  2. Autonomous Agentic Tool Suite:
     - Hyprland window/workspace control via hyprctl.
     - Live system telemetry (CPU, RAM, GPU, thermals, battery).
     - Screen vision via grim snapshots.
     - Web search for real-time data.
  3. Expression & Blendshape Viseme Generator for 3D Avatar/Orb rendering.
  4. Dual Operation: CLI one-shot execution or Unix domain socket server (/tmp/ouroborus_companion.sock).
"""

import os
import re
import sys
import json
import time
import socket
import select
import urllib.request
import urllib.parse
import subprocess
from pathlib import Path
from datetime import datetime

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))

try:
    from personality_engine import PersonalityEngine
    from voice_engine import VoiceEngine
except ImportError:
    from scripts.companion.personality_engine import PersonalityEngine
    from scripts.companion.voice_engine import VoiceEngine

SOCKET_PATH = "/tmp/ouroborus_companion.sock"
SCREENSHOT_PATH = "/tmp/companion_screen.jpg"


class AgenticTools:
    """System automation and sensor tools for the companion."""

    @staticmethod
    def get_system_telemetry():
        """Retrieve CPU, RAM, battery, and thermals."""
        stats = {}
        try:
            # Memory
            with open("/proc/meminfo", "r") as f:
                lines = f.readlines()
                mem = {}
                for l in lines:
                    parts = l.split(":")
                    if len(parts) == 2:
                        mem[parts[0].strip()] = int(parts[1].split()[0])
                total = mem.get("MemTotal", 1)
                avail = mem.get("MemAvailable", 0)
                used = total - avail
                stats["ram_used_gb"] = round(used / (1024 * 1024), 2)
                stats["ram_total_gb"] = round(total / (1024 * 1024), 2)
                stats["ram_percent"] = round((used / total) * 100, 1)

            # Battery (if present)
            bat_dir = Path("/sys/class/power_supply")
            if bat_dir.exists():
                for b in bat_dir.iterdir():
                    if b.name.startswith("BAT"):
                        cap_file = b / "capacity"
                        status_file = b / "status"
                        if cap_file.exists():
                            stats["battery_percent"] = int(cap_file.read_text().strip())
                        if status_file.exists():
                            stats["battery_status"] = status_file.read_text().strip()
                        break

            # Thermals
            hwmon_dir = Path("/sys/class/hwmon")
            temps = []
            if hwmon_dir.exists():
                for h in hwmon_dir.iterdir():
                    for t_input in h.glob("temp*_input"):
                        try:
                            val = int(t_input.read_text().strip()) / 1000.0
                            if 20 <= val <= 110:
                                temps.append(val)
                        except Exception:
                            pass
            if temps:
                stats["cpu_temp_c"] = round(sum(temps) / len(temps), 1)

        except Exception as e:
            stats["error"] = str(e)

        return stats

    @staticmethod
    def hypr_dispatch(command):
        """Execute a Hyprland dispatcher command."""
        try:
            res = subprocess.run(["hyprctl", "dispatch", *command.split()], stdout=subprocess.PIPE, text=True, check=False)
            return res.stdout.strip() or "ok"
        except Exception as e:
            return f"error: {e}"

    @staticmethod
    def capture_screen():
        """Capture Wayland screen using grim for visual inspection."""
        try:
            res = subprocess.run(["grim", SCREENSHOT_PATH], stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
            if res.returncode == 0 and os.path.exists(SCREENSHOT_PATH):
                return SCREENSHOT_PATH
            return None
        except Exception:
            return None

    @staticmethod
    def media_control(action):
        """Control MPRIS media players (play, pause, next, previous, status, track)."""
        action = action.lower().strip()
        cmd_map = {
            "play": ["playerctl", "play"],
            "pause": ["playerctl", "pause"],
            "play-pause": ["playerctl", "play-pause"],
            "toggle": ["playerctl", "play-pause"],
            "next": ["playerctl", "next"],
            "prev": ["playerctl", "previous"],
            "previous": ["playerctl", "previous"],
            "status": ["playerctl", "status"],
            "track": ["playerctl", "metadata", "--format", "{{artist}} - {{title}}"]
        }
        cmd = cmd_map.get(action, ["playerctl", action])
        try:
            res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, check=False)
            if res.returncode == 0:
                return res.stdout.strip() or "ok"
            return res.stderr.strip() or "No active media player found."
        except Exception as e:
            return f"error: {e}"

    @staticmethod
    def launch_app(app_cmd):
        """Launch desktop application via hyprctl dispatch exec."""
        try:
            res = subprocess.run(["hyprctl", "dispatch", "exec", app_cmd], stdout=subprocess.PIPE, text=True, check=False)
            return res.stdout.strip() or f"Launched {app_cmd}"
        except Exception as e:
            return f"error: {e}"

    @staticmethod
    def web_search(query):
        """Simple duckduckgo HTML search summary."""
        try:
            url = f"https://html.duckduckgo.com/html/?q={urllib.parse.quote(query)}"
            req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (X11; Linux x86_64)"})
            with urllib.request.urlopen(req, timeout=8) as response:
                html = response.read().decode("utf-8", errors="ignore")
                snippets = re.findall(r'<a class="result__snippet[^>]*>(.*?)</a>', html)
                cleaned = [re.sub(r'<[^>]+>', '', s).strip() for s in snippets[:3]]
                return "\n".join(cleaned) if cleaned else "No immediate web results found."
        except Exception as e:
            return f"Web search unavailable: {e}"


class CompanionDaemon:
    def __init__(self):
        self.personality = PersonalityEngine()
        self.tools = AgenticTools()
        self.voice = VoiceEngine()
        self.running = False

    def get_api_key(self):
        """Locate Gemini API Key from environment or local config."""
        key = os.environ.get("GEMINI_API_KEY", "")
        if key:
            return key
        config_path = Path.home() / ".config" / "caelestia" / "ai-config.json"
        if config_path.exists():
            try:
                with open(config_path, "r") as f:
                    data = json.load(f)
                    return data.get("apiKey", "")
            except Exception:
                pass
        return ""

    def process_tool_calls(self, text):
        """Parse simulated or native tool calls inside brackets."""
        tool_results = []
        if "[TOOL:telemetry]" in text:
            stats = self.tools.get_system_telemetry()
            tool_results.append(f"System Telemetry: {stats}")
            text = text.replace("[TOOL:telemetry]", "")

        if "[TOOL:screenshot]" in text:
            path = self.tools.capture_screen()
            tool_results.append(f"Screen captured at {path}")
            text = text.replace("[TOOL:screenshot]", "")

        # Media Control matches
        media_matches = re.findall(r'\[TOOL:media:([^\]]+)\]', text)
        for m in media_matches:
            res = self.tools.media_control(m)
            tool_results.append(f"Media ({m}): {res}")
            text = text.replace(f"[TOOL:media:{m}]", "")

        # Hyprland dispatcher matches
        hypr_matches = re.findall(r'\[TOOL:hypr:([^\]]+)\]', text)
        for h in hypr_matches:
            res = self.tools.hypr_dispatch(h)
            tool_results.append(f"Hyprland ({h}): {res}")
            text = text.replace(f"[TOOL:hypr:{h}]", "")

        # App launcher matches
        launch_matches = re.findall(r'\[TOOL:launch:([^\]]+)\]', text)
        for l in launch_matches:
            res = self.tools.launch_app(l)
            tool_results.append(f"App ({l}): {res}")
            text = text.replace(f"[TOOL:launch:{l}]", "")

        return text.strip(), tool_results

    def compute_expression(self, mood, text):
        """Derive 3D avatar blendshape target and visemes."""
        expressions = {
            "happy": {"blendshape": "joy", "intensity": 0.8},
            "playful": {"blendshape": "fun", "intensity": 0.9},
            "affectionate": {"blendshape": "joy", "intensity": 0.95},
            "annoyed": {"blendshape": "sorrow", "intensity": 0.6},
            "angry": {"blendshape": "angry", "intensity": 0.9},
            "lazy": {"blendshape": "neutral", "intensity": 0.3},
            "sulking": {"blendshape": "sorrow", "intensity": 0.8},
            "neutral": {"blendshape": "neutral", "intensity": 0.0},
        }

        expr = expressions.get(mood.lower(), {"blendshape": "neutral", "intensity": 0.0})
        visemes = self.voice.text_to_visemes(text)

        return {
            "blendshape": expr["blendshape"],
            "intensity": expr["intensity"],
            "visemes": [v["viseme"] for v in visemes[:24]],
            "viseme_timeline": visemes[:40],
            "blink": True
        }

    def chat(self, user_message, speak: bool = False):
        """Process user message and return structured response."""
        # Update emotional matrix
        self.personality.evaluate_interaction(user_message)
        system_prompt = self.personality.get_system_prompt()
        api_key = self.get_api_key()

        # Check for tool commands like telemetry/status
        telemetry = self.tools.get_system_telemetry()
        system_context = f"\n[Live System Telemetry: RAM {telemetry.get('ram_used_gb', 0)}GB / {telemetry.get('ram_total_gb', 0)}GB ({telemetry.get('ram_percent', 0)}%), CPU Temp: {telemetry.get('cpu_temp_c', 'N/A')}°C]\n"

        full_prompt = system_prompt + system_context
        reply_text = ""

        # Intent heuristic detection for offline agentic actions
        lower_msg = user_message.lower()
        if any(w in lower_msg for w in ["pause music", "pause song", "stop music"]):
            reply_text = f"Paused playback for you, Master. [TOOL:media:pause]"
        elif any(w in lower_msg for w in ["play music", "resume music", "play song"]):
            reply_text = f"Resumed media playback. [TOOL:media:play]"
        elif any(w in lower_msg for w in ["next track", "next song", "skip track", "skip song"]):
            reply_text = f"Skipping to the next track. [TOOL:media:next]"
        elif any(w in lower_msg for w in ["what song", "what's playing", "current track"]):
            track = self.tools.media_control("track")
            reply_text = f"Currently playing: {track}."
        elif "workspace" in lower_msg:
            # Check for workspace number
            ws_num = re.search(r'workspace\s+(\d+)', lower_msg)
            if ws_num:
                reply_text = f"Switching to workspace {ws_num.group(1)}. [TOOL:hypr:workspace {ws_num.group(1)}]"
        elif any(w in lower_msg for w in ["look at screen", "inspect screen", "what's on my screen", "screen vision"]):
            reply_text = "I've taken a snapshot of your screen. [TOOL:screenshot]"

        # Call Gemini API if key is available and no direct offline tool intent intercepted
        if not reply_text and api_key:
            try:
                url = f"https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key={api_key}"
                payload = {
                    "contents": [
                        {"role": "user", "parts": [{"text": full_prompt + f"\nUser: {user_message}\n{self.personality.state['name']}:"}]}
                    ],
                    "generationConfig": {
                        "temperature": 0.85,
                        "maxOutputTokens": 300,
                    }
                }
                req = urllib.request.Request(
                    url,
                    data=json.dumps(payload).encode("utf-8"),
                    headers={"Content-Type": "application/json"}
                )
                with urllib.request.urlopen(req, timeout=12) as resp:
                    res_json = json.loads(resp.read().decode("utf-8"))
                    reply_text = res_json["candidates"][0]["content"]["parts"][0]["text"].strip()
            except Exception as e:
                # Graceful offline response with personality
                reply_text = f"Hmph... Network hiccup. Can't reach the cloud right now, but I'm right here. ({e})"
        elif not reply_text:
            # Offline witty responses based on current mood
            mood = self.personality.state["mood"]
            name = self.personality.state["name"]
            offline_replies = {
                "happy": f"Yes, Master? Everything is running smoothly. Anything I can fetch for you?",
                "playful": f"You called? Don't tell me you're slacking off already~",
                "lazy": f"*yawns* ...Must we do this now? Can't it wait five minutes?",
                "annoyed": f"What is it now? I'm in the middle of reorganizing your messy workspace.",
                "angry": f"I'm busy. Figure it out yourself for once.",
                "affectionate": f"I'm here! Don't push yourself too hard today, okay?",
                "neutral": f"At your service. What do you need?"
            }
            reply_text = offline_replies.get(mood, f"{name} is standing by.")

        # Parse tools and expressions
        clean_text, tools_used = self.process_tool_calls(reply_text)
        expression = self.compute_expression(self.personality.state["mood"], clean_text)

        # Trigger speech audio synthesis if requested
        speech_result = None
        if speak:
            speech_result = self.voice.speak(clean_text, non_blocking=True)

        return {
            "speaker": self.personality.state["name"],
            "reply": clean_text,
            "mood": self.personality.state["mood"],
            "energy": self.personality.state["energy"],
            "affection": self.personality.state["affection"],
            "patience": self.personality.state["patience"],
            "expression": expression,
            "speech": speech_result,
            "tools_used": tools_used,
            "timestamp": datetime.now().isoformat()
        }

    def start_socket_server(self):
        """Run standalone Unix domain socket server for real-time companion IPC."""
        if os.path.exists(SOCKET_PATH):
            os.remove(SOCKET_PATH)

        server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        server.bind(SOCKET_PATH)
        server.listen(5)
        server.setblocking(False)
        self.running = True

        print(f"[*] Companion daemon listening on {SOCKET_PATH}")

        try:
            while self.running:
                readable, _, _ = select.select([server], [], [], 1.0)
                for s in readable:
                    if s == server:
                        client, _ = server.accept()
                        client.settimeout(10.0)
                        try:
                            raw = client.recv(4096).decode("utf-8").strip()
                            if raw:
                                req = json.loads(raw)
                                action = req.get("action", "chat")
                                if action == "chat":
                                    msg = req.get("message", "")
                                    resp = self.chat(msg)
                                elif action == "status":
                                    resp = self.personality.state
                                elif action == "telemetry":
                                    resp = self.tools.get_system_telemetry()
                                else:
                                    resp = {"error": f"unknown action {action}"}

                                client.sendall(json.dumps(resp).encode("utf-8"))
                        except Exception as ex:
                            client.sendall(json.dumps({"error": str(ex)}).encode("utf-8"))
                        finally:
                            client.close()
        except KeyboardInterrupt:
            pass
        finally:
            if os.path.exists(SOCKET_PATH):
                os.remove(SOCKET_PATH)
            server.close()
            print("[✓] Companion daemon stopped cleanly.")


if __name__ == "__main__":
    daemon = CompanionDaemon()
    if len(sys.argv) > 1:
        cmd = sys.argv[1]
        should_speak = "--speak" in sys.argv or "-s" in sys.argv
        args = [a for a in sys.argv[2:] if a not in ("--speak", "-s")]

        if cmd == "chat":
            msg = " ".join(args) if args else "Hello Ava"
            result = daemon.chat(msg, speak=should_speak)
            print(json.dumps(result, indent=2))
        elif cmd == "server":
            daemon.start_socket_server()
        elif cmd == "status":
            print(json.dumps(daemon.personality.state, indent=2))
        elif cmd == "telemetry":
            print(json.dumps(daemon.tools.get_system_telemetry(), indent=2))
        elif cmd == "speak":
            msg = " ".join(args) if args else "Greetings Master."
            res = daemon.voice.speak(msg, non_blocking=False)
            print(json.dumps(res, indent=2))
        else:
            print(f"Usage: companion_daemon.py [chat <msg> [--speak] | server | status | telemetry | speak <msg>]")
    else:
        print(json.dumps(daemon.chat("Hello Ava"), indent=2))
