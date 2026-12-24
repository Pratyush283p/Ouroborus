#!/usr/bin/env python3
"""
companion_daemon.py - Unified Agentic Core, Multi-Backend LLM, Vision & Voice Loop for Ouroborus Companion.

Merges:
  - Real-time Whisper STT + TTS Voice Loop (Friday-style voice-first interaction)
  - Multi-turn Gemini / OpenAI-compatible / Local `agy` LLM dispatch with BLOCK_NONE safety
  - Two-pass Agentic Tool Execution (telemetry, Hyprland, media, web search, screen vision, memory)
  - Zero hardcoded replies: every spoken/text response is generated live by the model
"""

import os
import re
import sys
import json
import base64
import shutil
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

GEMINI_SAFETY_NONE = [
    {"category": "HARM_CATEGORY_HARASSMENT", "threshold": "BLOCK_NONE"},
    {"category": "HARM_CATEGORY_HATE_SPEECH", "threshold": "BLOCK_NONE"},
    {"category": "HARM_CATEGORY_SEXUALLY_EXPLICIT", "threshold": "BLOCK_NONE"},
    {"category": "HARM_CATEGORY_DANGEROUS_CONTENT", "threshold": "BLOCK_NONE"},
    {"category": "HARM_CATEGORY_CIVIC_INTEGRITY", "threshold": "BLOCK_NONE"},
]


class AgenticTools:
    """System automation, telemetry, vision, and web tools."""

    @staticmethod
    def get_system_telemetry():
        stats = {}
        try:
            with open("/proc/meminfo", "r") as f:
                mem = {}
                for l in f:
                    parts = l.split(":")
                    if len(parts) == 2:
                        mem[parts[0].strip()] = int(parts[1].split()[0])
                total = mem.get("MemTotal", 1)
                avail = mem.get("MemAvailable", 0)
                used = total - avail
                stats["ram_used_gb"] = round(used / (1024 * 1024), 2)
                stats["ram_total_gb"] = round(total / (1024 * 1024), 2)
                stats["ram_percent"] = round((used / total) * 100, 1)

            bat_dir = Path("/sys/class/power_supply")
            if bat_dir.exists():
                for b in bat_dir.iterdir():
                    if b.name.startswith("BAT"):
                        cap, st = b / "capacity", b / "status"
                        if cap.exists():
                            stats["battery_percent"] = int(cap.read_text().strip())
                        if st.exists():
                            stats["battery_status"] = st.read_text().strip()
                        break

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
    def hypr_dispatch(command: str) -> str:
        try:
            res = subprocess.run(["hyprctl", "dispatch", *command.split()], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, check=False)
            return res.stdout.strip() or "ok"
        except Exception as e:
            return f"error: {e}"

    @staticmethod
    def capture_screen():
        try:
            res = subprocess.run(["grim", "-t", "jpeg", "-q", "80", SCREENSHOT_PATH], stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
            if res.returncode == 0 and os.path.exists(SCREENSHOT_PATH):
                return SCREENSHOT_PATH
            return None
        except Exception:
            return None

    @staticmethod
    def ocr_screen(image_path: str) -> str:
        """Extract readable text from captured screen using tesseract OCR."""
        if not image_path or not os.path.exists(image_path) or not shutil.which("tesseract"):
            return ""
        try:
            res = subprocess.run(["tesseract", image_path, "stdout", "--psm", "3"], capture_output=True, text=True, timeout=8)
            if res.returncode == 0:
                lines = [l.strip() for l in res.stdout.splitlines() if l.strip()]
                return "\n".join(lines[:35])
        except Exception:
            pass
        return ""

    @staticmethod
    def get_windows() -> str:
        """List open Hyprland windows with coordinates, titles, and cursor position."""
        try:
            clients = json.loads(subprocess.check_output(["hyprctl", "clients", "-j"], text=True, timeout=3))
            cursor = subprocess.check_output(["hyprctl", "cursorpos"], text=True, timeout=3).strip()
            summary = [f"Cursor at: {cursor}"]
            for c in clients[:15]:
                at = c.get("at", [0, 0])
                sz = c.get("size", [0, 0])
                ws = c.get("workspace", {}).get("id", "?")
                summary.append(f"- [{c.get('class', '?')}] \"{c.get('title', '')[:50]}\" ws={ws} pos=({at[0]},{at[1]}) size={sz[0]}x{sz[1]}")
            return "\n".join(summary)
        except Exception as e:
            return f"Window list unavailable: {e}"

    @staticmethod
    def mouse_action(spec: str) -> str:
        """Move cursor via hyprctl or click/scroll via ydotool."""
        parts = spec.strip().split()
        if not parts:
            return "error: empty mouse action"
        op = parts[0].lower()
        try:
            if op == "move" and len(parts) >= 3:
                x, y = int(float(parts[1])), int(float(parts[2]))
                res = subprocess.run(["hyprctl", "dispatch", "movecursor", str(x), str(y)], capture_output=True, text=True, check=False)
                return res.stdout.strip() or f"Moved cursor to ({x}, {y})"
            if op == "click":
                btn = parts[1].lower() if len(parts) > 1 else "left"
                if not shutil.which("ydotool"):
                    return "error: ydotool not installed"
                code = {"left": "0xC0", "right": "0xC1", "middle": "0xC2", "double": "0xC0"}.get(btn, "0xC0")
                args = ["ydotool", "click", code] if btn != "double" else ["ydotool", "click", "--repeat", "2", code]
                res = subprocess.run(args, capture_output=True, text=True, timeout=5)
                return res.stdout.strip() or res.stderr.strip() or f"Clicked {btn}"
            if op == "scroll" and len(parts) >= 2:
                if not shutil.which("ydotool"):
                    return "error: ydotool not installed"
                dy = str(int(float(parts[1])))
                res = subprocess.run(["ydotool", "mousemove", "--wheel", "-y", dy], capture_output=True, text=True, timeout=5)
                return res.stdout.strip() or res.stderr.strip() or f"Scrolled {dy}"
            return f"Unknown mouse op: {spec}"
        except Exception as e:
            return f"Mouse error: {e}"

    @staticmethod
    def type_text(text: str) -> str:
        """Type text via ydotool."""
        if shutil.which("ydotool"):
            res = subprocess.run(["ydotool", "type", "--", text], capture_output=True, text=True, timeout=10)
            if res.returncode == 0:
                return f"Typed {len(text)} chars"
        return "Typing error: ydotool unavailable or failed"

    @staticmethod
    def press_key(spec: str) -> str:
        """Press key/shortcut via hyprctl dispatch sendshortcut."""
        try:
            mods, _, key = spec.partition(",")
            if not key:
                mods, key = "", mods
            res = subprocess.run(["hyprctl", "dispatch", "sendshortcut", f"{mods.strip()},{key.strip()},active"], capture_output=True, text=True, check=False)
            return res.stdout.strip() or f"Sent key {mods},{key}"
        except Exception as e:
            return f"Key error: {e}"

    @staticmethod
    def clipboard(spec: str) -> str:
        """Read or write Wayland clipboard."""
        parts = spec.strip().split(" ", 1)
        op = parts[0].lower()
        try:
            if op == "get":
                res = subprocess.run(["wl-paste", "-n"], capture_output=True, text=True, timeout=3)
                return res.stdout[:1000] if res.returncode == 0 else "Clipboard empty"
            if op == "set" and len(parts) > 1:
                subprocess.run(["wl-copy"], input=parts[1], text=True, timeout=3)
                return "Clipboard updated"
            return "Unknown clipboard op"
        except Exception as e:
            return f"Clipboard error: {e}"

    @staticmethod
    def run_bash(cmd: str) -> str:
        """Execute a desktop shell command with timeout."""
        try:
            res = subprocess.run(["bash", "-c", cmd], capture_output=True, text=True, timeout=12)
            out = (res.stdout + ("\n" + res.stderr if res.stderr else "")).strip()
            return out[:1500] or f"exit {res.returncode}"
        except Exception as e:
            return f"Command error: {e}"

    @staticmethod
    def media_control(action: str) -> str:
        action = action.lower().strip()
        if shutil.which("playerctl"):
            cmd_map = {
                "play": ["playerctl", "play"],
                "pause": ["playerctl", "pause"],
                "play-pause": ["playerctl", "play-pause"],
                "toggle": ["playerctl", "play-pause"],
                "next": ["playerctl", "next"],
                "prev": ["playerctl", "previous"],
                "previous": ["playerctl", "previous"],
                "status": ["playerctl", "status"],
                "track": ["playerctl", "metadata", "--format", "{{artist}} - {{title}}"],
            }
            cmd = cmd_map.get(action, ["playerctl", action])
            try:
                res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, check=False)
                return (res.stdout.strip() or res.stderr.strip() or "ok")
            except Exception as e:
                return f"error: {e}"
        if shutil.which("qs"):
            ipc_map = {"play": "play", "pause": "pause", "toggle": "playPause", "play-pause": "playPause", "next": "next", "prev": "previous", "previous": "previous"}
            if action in ipc_map:
                res = subprocess.run(["qs", "-c", "caelestia", "ipc", "call", "mpris", ipc_map[action]], capture_output=True, text=True, check=False)
                return res.stdout.strip() or "ok"
        return "No active media player found."

    @staticmethod
    def launch_app(app_cmd: str) -> str:
        try:
            res = subprocess.run(["hyprctl", "dispatch", "exec", app_cmd], stdout=subprocess.PIPE, text=True, check=False)
            return res.stdout.strip() or f"Launched {app_cmd}"
        except Exception as e:
            return f"error: {e}"

    @staticmethod
    def web_search(query: str) -> str:
        try:
            url = f"https://html.duckduckgo.com/html/?q={urllib.parse.quote(query)}"
            req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (X11; Linux x86_64)"})
            with urllib.request.urlopen(req, timeout=8) as response:
                html = response.read().decode("utf-8", errors="ignore")
                snippets = re.findall(r'<a class="result__snippet[^>]*>(.*?)</a>', html)
                cleaned = [re.sub(r"<[^>]+>", "", s).strip() for s in snippets[:4]]
                return "\n".join(cleaned) if cleaned else "No web results found."
        except Exception as e:
            return f"Web search unavailable: {e}"

    @staticmethod
    def get_news(category: str = "world") -> str:
        """Ported from Friday (native Linux): fetch live world or finance RSS headlines."""
        import xml.etree.ElementTree as ET
        feeds = (
            [
                "https://www.cnbc.com/id/10000664/device/rss/rss.html",
                "https://feeds.marketwatch.com/marketwatch/topstories/",
                "https://rss.nytimes.com/services/xml/rss/nyt/Business.xml",
            ]
            if category.lower().strip() == "finance"
            else [
                "https://feeds.bbci.co.uk/news/world/rss.xml",
                "https://www.cnbc.com/id/100727362/device/rss/rss.html",
                "https://rss.nytimes.com/services/xml/rss/nyt/World.xml",
                "https://www.aljazeera.com/xml/rss/all.xml",
            ]
        )
        articles = []
        for url in feeds:
            try:
                req = urllib.request.Request(url, headers={"User-Agent": "Ava-Companion/1.0"})
                with urllib.request.urlopen(req, timeout=5) as resp:
                    root = ET.fromstring(resp.read())
                    source = url.split(".")[1].upper()
                    for item in root.findall(".//item")[:4]:
                        title = item.findtext("title") or ""
                        desc = re.sub(r"<[^>]+>", "", item.findtext("description") or "").strip()
                        if title:
                            articles.append(f"[{source}] {title}: {desc[:140]}")
            except Exception:
                continue
        return "\n".join(articles[:10]) if articles else "News feeds unreachable."

    @staticmethod
    def fetch_url(url: str) -> str:
        """Ported from Friday: fetch readable text from a URL."""
        try:
            req = urllib.request.Request(url.strip(), headers={"User-Agent": "Mozilla/5.0 (X11; Linux x86_64)"})
            with urllib.request.urlopen(req, timeout=8) as resp:
                raw = resp.read().decode("utf-8", errors="ignore")
                text = re.sub(r"<script[\s\S]*?</script>|<style[\s\S]*?</style>|<[^>]+>", " ", raw)
                text = re.sub(r"\s+", " ", text).strip()
                return text[:3000]
        except Exception as e:
            return f"Fetch error: {e}"

    @staticmethod
    def open_url(url: str) -> str:
        """Native Linux browser opener (replaces Friday's Windows/WSL webbrowser)."""
        try:
            subprocess.Popen(["xdg-open", url.strip()], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
            return f"Opened {url.strip()}"
        except Exception as e:
            return f"Open URL error: {e}"


class CompanionDaemon:
    def __init__(self):
        self.personality = PersonalityEngine()
        self.tools = AgenticTools()
        self.voice = VoiceEngine()
        self.running = False

    def _load_ai_config(self) -> dict:
        config_path = Path.home() / ".config" / "caelestia" / "ai-config.json"
        if config_path.exists():
            try:
                with open(config_path, "r", encoding="utf-8") as f:
                    return json.load(f)
            except Exception:
                pass
        return {}

    def _is_coding_task(self, messages: list) -> bool:
        last_text = (messages[-1]["text"] if messages else "").lower()
        coding_kw = (
            "code", "coding", "python", "qml", "javascript", "typescript", "bash", "script",
            "debug", "error", "traceback", "fix ", "refactor", "implement", "function", "class ", "algorithm"
        )
        return any(k in last_text for k in coding_kw)

    def _call_gemini(self, system_prompt: str, messages: list, image_path: str = None) -> str:
        cfg = self._load_ai_config()
        api_key = os.environ.get("GEMINI_API_KEY", "") or cfg.get("apiKey", "")
        if not api_key:
            return ""

        contents = []
        for m in messages:
            role = "user" if m["role"] == "user" else "model"
            contents.append({"role": role, "parts": [{"text": m["text"]}]})

        if image_path and os.path.exists(image_path) and contents:
            with open(image_path, "rb") as imgf:
                b64 = base64.b64encode(imgf.read()).decode("ascii")
            contents[-1]["parts"].append({"inline_data": {"mime_type": "image/jpeg", "data": b64}})

        if self._is_coding_task(messages):
            candidates = [
                os.environ.get("GEMINI_CODING_MODEL") or cfg.get("codingModel") or "gemini-4-hydrogen",
                "gemini-3.8-flash",
                "gemini-3.5-flash-lite",
            ]
        else:
            candidates = [
                os.environ.get("GEMINI_MODEL") or cfg.get("geminiModel") or "gemini-3.8-flash",
                "gemini-3.5-flash-lite",
                "gemini-4-hydrogen",
            ]

        payload = {
            "systemInstruction": {"parts": [{"text": system_prompt}]},
            "contents": contents,
            "safetySettings": GEMINI_SAFETY_NONE,
            "generationConfig": {"temperature": 0.85, "maxOutputTokens": 450},
        }
        last_err = None
        for model in candidates:
            if cfg.get("useVertex"):
                url = f"https://aiplatform.googleapis.com/v1/publishers/google/models/{model}:generateContent?key={api_key}"
            else:
                url = f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent?key={api_key}"
            try:
                req = urllib.request.Request(url, data=json.dumps(payload).encode("utf-8"), headers={"Content-Type": "application/json"})
                with urllib.request.urlopen(req, timeout=30) as resp:
                    res_json = json.loads(resp.read().decode("utf-8"))
                    return res_json["candidates"][0]["content"]["parts"][0]["text"].strip()
            except Exception as e:
                last_err = e
                continue
        if last_err:
            raise last_err
        return ""

    def _call_openai_compatible(self, system_prompt: str, messages: list) -> str:
        cfg = self._load_ai_config()
        endpoint = os.environ.get("LLM_ENDPOINT", "") or cfg.get("endpoint", "")
        api_key = os.environ.get("OPENAI_API_KEY", "") or cfg.get("openaiKey", "")
        model = os.environ.get("LLM_MODEL", "") or cfg.get("model", "mannix/llama3.1-8b-abliterated")
        chat_msgs = [{"role": "system", "content": system_prompt}] + [
            {"role": ("user" if m["role"] == "user" else "assistant"), "content": m["text"]} for m in messages
        ]

        if not endpoint:
            # Local Ollama native /api/chat with short keep_alive so VRAM frees to 0 MB when idle
            try:
                urllib.request.urlopen("http://localhost:11434/api/tags", timeout=0.4)
            except Exception:
                return ""
            payload = {
                "model": model,
                "messages": chat_msgs,
                "stream": False,
                "keep_alive": cfg.get("ollamaKeepAlive", "90s"),
                "options": {"temperature": 0.85},
            }
            req = urllib.request.Request(
                "http://localhost:11434/api/chat",
                data=json.dumps(payload).encode("utf-8"),
                headers={"Content-Type": "application/json"},
            )
            with urllib.request.urlopen(req, timeout=25) as resp:
                res_json = json.loads(resp.read().decode("utf-8"))
                return res_json.get("message", {}).get("content", "").strip()

        headers = {"Content-Type": "application/json"}
        if api_key:
            headers["Authorization"] = f"Bearer {api_key}"
        payload = {"model": model, "messages": chat_msgs, "temperature": 0.85}
        req = urllib.request.Request(endpoint, data=json.dumps(payload).encode("utf-8"), headers=headers)
        with urllib.request.urlopen(req, timeout=20) as resp:
            res_json = json.loads(resp.read().decode("utf-8"))
            return res_json["choices"][0]["message"]["content"].strip()

    def unload_local_model(self):
        """Immediately unload Ollama model from VRAM (0 MB idle)."""
        cfg = self._load_ai_config()
        model = os.environ.get("LLM_MODEL", "") or cfg.get("model", "mannix/llama3.1-8b-abliterated")
        try:
            req = urllib.request.Request(
                "http://localhost:11434/api/generate",
                data=json.dumps({"model": model, "keep_alive": 0}).encode("utf-8"),
                headers={"Content-Type": "application/json"},
            )
            urllib.request.urlopen(req, timeout=2).read()
        except Exception:
            pass

    def _call_agy(self, system_prompt: str, messages: list) -> str:
        agy_path = shutil.which("agy") or os.path.expanduser("~/.local/bin/agy")
        if not agy_path or not os.path.exists(agy_path):
            return ""
        history_block = "\n".join(
            f"{'User' if m['role'] == 'user' else self.personality.state['name']}: {m['text']}"
            for m in messages[-8:]
        )
        prompt = f"{system_prompt}\n\n### Recent Conversation:\n{history_block}\n{self.personality.state['name']}:"
        res = subprocess.run([agy_path, "-p", prompt, "--print-timeout", "20s"], capture_output=True, text=True, timeout=25)
        if res.returncode == 0 and res.stdout.strip():
            lines = [
                l for l in res.stdout.strip().splitlines()
                if not l.startswith(("I11", "E11", "WARNING:", "ERROR:"))
            ]
            return "\n".join(lines).strip()
        return ""

    def _should_escalate_to_gemini(self, messages: list, image_path: str = None) -> bool:
        """Route taxing, coding, vision, or multi-step agentic tasks to Gemini when available."""
        if image_path:
            return True
        last_text = (messages[-1]["text"] if messages else "").lower()
        if len(last_text) > 220 or "\n" in last_text or len(messages) > 10:
            return True
        hard_keywords = (
            "code", "coding", "python", "qml", "javascript", "typescript", "bash", "script",
            "debug", "error", "traceback", "fix ", "refactor", "implement", "build ", "create ",
            "screen", "look at", "click", "type ", "cursor", "automate", "analyze", "summarize",
            "news", "research", "explain", "compare", "write a "
        )
        return any(k in last_text for k in hard_keywords)

    def generate_response(self, system_prompt: str, messages: list, image_path: str = None) -> str:
        """
        Dual-service smart router:
          - Taxing / coding / vision / complex agentic tasks -> Gemini (BLOCK_NONE) first, then Ollama, then agy.
          - Casual / emotional / quick local chat -> Ollama (100% uncensored local) first, then Gemini, then agy.
        """
        cfg = self._load_ai_config()
        has_gemini = bool(os.environ.get("GEMINI_API_KEY", "") or cfg.get("apiKey", ""))
        allow_agy = cfg.get("allowAgyFallback", True)

        if has_gemini and self._should_escalate_to_gemini(messages, image_path=image_path):
            order = [
                lambda: self._call_gemini(system_prompt, messages, image_path=image_path),
                lambda: self._call_openai_compatible(system_prompt, messages),
            ]
        else:
            order = [
                lambda: self._call_openai_compatible(system_prompt, messages),
                lambda: self._call_gemini(system_prompt, messages, image_path=image_path),
            ]
        if allow_agy:
            order.append(lambda: self._call_agy(system_prompt, messages))

        for backend in order:
            try:
                out = backend()
                if out:
                    return out
            except Exception as e:
                sys.stderr.write(f"[!] LLM backend error: {e}\n")
        raise RuntimeError("No live LLM backend responded.")

    def process_tool_calls(self, text: str):
        """Execute silent tool & memory tags emitted by the LLM."""
        tool_results = []
        captured_image = None
        needs_followup = False

        if "[TOOL:telemetry]" in text:
            stats = self.tools.get_system_telemetry()
            tool_results.append(f"System Telemetry: {stats}")
            text = text.replace("[TOOL:telemetry]", "")
            needs_followup = True

        if "[TOOL:screenshot]" in text:
            path = self.tools.capture_screen()
            captured_image = path
            wins = self.tools.get_windows()
            ocr = self.tools.ocr_screen(path) if path else ""
            obs = f"Screen captured at {path}. {wins}"
            if ocr:
                obs += f"\nScreen OCR Text:\n{ocr}"
            tool_results.append(obs if path else f"Screen capture failed. {wins}")
            text = text.replace("[TOOL:screenshot]", "")
            needs_followup = True

        if "[TOOL:windows]" in text:
            tool_results.append(self.tools.get_windows())
            text = text.replace("[TOOL:windows]", "")
            needs_followup = True

        for spec in re.findall(r"\[TOOL:mouse:([^\]]+)\]", text):
            res = self.tools.mouse_action(spec)
            tool_results.append(f"Mouse ({spec}): {res}")
            text = text.replace(f"[TOOL:mouse:{spec}]", "")
            needs_followup = True

        for txt in re.findall(r"\[TOOL:type:([^\]]+)\]", text):
            res = self.tools.type_text(txt)
            tool_results.append(f"Type: {res}")
            text = text.replace(f"[TOOL:type:{txt}]", "")
            needs_followup = True

        for k in re.findall(r"\[TOOL:key:([^\]]+)\]", text):
            res = self.tools.press_key(k)
            tool_results.append(f"Key ({k}): {res}")
            text = text.replace(f"[TOOL:key:{k}]", "")
            needs_followup = True

        for cb in re.findall(r"\[TOOL:clipboard:([^\]]+)\]", text):
            res = self.tools.clipboard(cb)
            tool_results.append(f"Clipboard ({cb}): {res}")
            text = text.replace(f"[TOOL:clipboard:{cb}]", "")
            needs_followup = True

        for cmd in re.findall(r"\[TOOL:bash:([^\]]+)\]", text):
            res = self.tools.run_bash(cmd)
            tool_results.append(f"Command ({cmd}): {res}")
            text = text.replace(f"[TOOL:bash:{cmd}]", "")
            needs_followup = True

        for m in re.findall(r"\[TOOL:media:([^\]]+)\]", text):
            res = self.tools.media_control(m)
            tool_results.append(f"Media ({m}): {res}")
            text = text.replace(f"[TOOL:media:{m}]", "")
            if m.strip() in ("track", "status"):
                needs_followup = True

        for h in re.findall(r"\[TOOL:hypr:([^\]]+)\]", text):
            res = self.tools.hypr_dispatch(h)
            tool_results.append(f"Hyprland ({h}): {res}")
            text = text.replace(f"[TOOL:hypr:{h}]", "")

        for l in re.findall(r"\[TOOL:launch:([^\]]+)\]", text):
            res = self.tools.launch_app(l)
            tool_results.append(f"App ({l}): {res}")
            text = text.replace(f"[TOOL:launch:{l}]", "")

        for q in re.findall(r"\[TOOL:web:([^\]]+)\]", text):
            res = self.tools.web_search(q)
            tool_results.append(f"Web Search ({q}): {res}")
            text = text.replace(f"[TOOL:web:{q}]", "")
            needs_followup = True

        for cat in re.findall(r"\[TOOL:news:([^\]]+)\]", text):
            res = self.tools.get_news(cat)
            tool_results.append(f"News ({cat}): {res}")
            text = text.replace(f"[TOOL:news:{cat}]", "")
            needs_followup = True

        for u in re.findall(r"\[TOOL:fetch:([^\]]+)\]", text):
            res = self.tools.fetch_url(u)
            tool_results.append(f"Page ({u}): {res}")
            text = text.replace(f"[TOOL:fetch:{u}]", "")
            needs_followup = True

        for u in re.findall(r"\[TOOL:open:([^\]]+)\]", text):
            res = self.tools.open_url(u)
            tool_results.append(f"Browser ({u}): {res}")
            text = text.replace(f"[TOOL:open:{u}]", "")

        for mem in re.findall(r"\[MEMORY:([^\]]+)\]", text):
            self.personality.add_memory(mem)
            text = text.replace(f"[MEMORY:{mem}]", "")

        clean = re.sub(r"\[TOOL:[^\]]*\]", "", text)
        clean = re.sub(r"\*[^*]+\*", "", clean)
        clean = re.sub(r"\s+", " ", clean).strip()
        return clean, tool_results, captured_image, needs_followup

    def compute_expression(self, mood: str, text: str) -> dict:
        expressions = {
            "happy": {"blendshape": "joy", "intensity": 0.8},
            "playful": {"blendshape": "fun", "intensity": 0.9},
            "teasing": {"blendshape": "fun", "intensity": 0.85},
            "affectionate": {"blendshape": "joy", "intensity": 0.95},
            "focused": {"blendshape": "neutral", "intensity": 0.5},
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
            "blink": True,
        }

    def chat(self, user_message: str, speak: bool = False) -> dict:
        """Process a user turn dynamically, execute tools, and speak only the generated text."""
        self.personality.evaluate_interaction(user_message)
        system_prompt = self.personality.get_system_prompt()
        telemetry = self.tools.get_system_telemetry()
        system_context = (
            f"\n[Live Desk Telemetry: RAM {telemetry.get('ram_used_gb', 0)}/{telemetry.get('ram_total_gb', 0)}GB "
            f"({telemetry.get('ram_percent', 0)}%), CPU Temp {telemetry.get('cpu_temp_c', 'N/A')}°C]\n"
        )
        full_prompt = system_prompt + system_context

        messages = self.personality.get_recent_history(limit=8) + [{"role": "user", "text": user_message}]
        tools_used = []
        clean_text = ""
        captured_img = None

        # Multi-step autonomous ReAct loop (up to 5 steps: sense -> act -> observe -> speak)
        for _ in range(5):
            raw_reply = self.generate_response(full_prompt, messages, image_path=captured_img)
            clean_text, step_tools, captured_img, needs_followup = self.process_tool_calls(raw_reply)
            tools_used.extend(step_tools)
            if not needs_followup or not step_tools:
                break
            messages = messages + [
                {"role": "assistant", "text": clean_text or "..."},
                {"role": "user", "text": f"[Observation: {'; '.join(step_tools)}. Continue with the next action tag if needed, or give your final natural spoken reply.]"},
            ]

        self.personality.record_turn(user_message, clean_text)
        expression = self.compute_expression(self.personality.state["mood"], clean_text)

        speech_result = None
        if speak and clean_text:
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
            "timestamp": datetime.now().isoformat(),
        }

    def converse_once(self, speak: bool = True) -> dict:
        """Listen via STT, process via chat, and speak response."""
        heard = self.voice.listen()
        if not heard:
            return {"status": "no_speech", "heard": ""}
        res = self.chat(heard, speak=speak)
        res["heard"] = heard
        return res

    def start_socket_server(self):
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
                        client.settimeout(30.0)
                        try:
                            raw = client.recv(8192).decode("utf-8").strip()
                            if raw:
                                req = json.loads(raw)
                                action = req.get("action", "chat")
                                if action == "chat":
                                    resp = self.chat(req.get("message", ""), speak=req.get("speak", False))
                                elif action == "listen":
                                    resp = {"text": self.voice.listen()}
                                elif action == "converse":
                                    resp = self.converse_once(speak=True)
                                elif action == "speak":
                                    resp = self.voice.speak(req.get("text", ""), non_blocking=True)
                                elif action == "stop_speaking":
                                    self.voice.stop()
                                    resp = {"status": "stopped"}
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


def tool_results_str(results: list) -> str:
    return "; ".join(results)


if __name__ == "__main__":
    daemon = CompanionDaemon()
    if len(sys.argv) > 1:
        cmd = sys.argv[1]
        should_speak = "--speak" in sys.argv or "-s" in sys.argv
        args = [a for a in sys.argv[2:] if a not in ("--speak", "-s")]

        if cmd == "chat":
            msg = " ".join(args) if args else "Hey Ava"
            print(json.dumps(daemon.chat(msg, speak=should_speak), indent=2))
        elif cmd == "listen":
            print(json.dumps({"text": daemon.voice.listen()}))
        elif cmd == "converse":
            print(json.dumps(daemon.converse_once(speak=True), indent=2))
        elif cmd == "server":
            daemon.start_socket_server()
        elif cmd == "status":
            print(json.dumps(daemon.personality.state, indent=2))
        elif cmd == "telemetry":
            print(json.dumps(daemon.tools.get_system_telemetry(), indent=2))
        elif cmd == "speak":
            msg = " ".join(args) if args else ""
            print(json.dumps(daemon.voice.speak(msg, non_blocking=False), indent=2))
        else:
            print("Usage: companion_daemon.py [chat <msg> [--speak] | listen | converse | server | status | telemetry | speak <msg>]")
    else:
        print("Usage: companion_daemon.py [chat <msg> [--speak] | listen | converse | server | status | telemetry | speak <msg>]")
