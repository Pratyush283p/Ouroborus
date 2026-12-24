#!/usr/bin/env python3
"""
hud_server.py - Local HTTP Bridge serving the merged Holographic HUD (arditbe + sagar)
and routing requests directly to the unified CompanionDaemon.
"""

import json
import sys
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
HUD_DIR = SCRIPT_DIR / "hud"
sys.path.insert(0, str(SCRIPT_DIR))

from companion_daemon import CompanionDaemon

DAEMON = CompanionDaemon()
PORT = 18420


class HudHandler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(HUD_DIR), **kwargs)

    def _send_json(self, data: dict, code: int = 200):
        body = json.dumps(data).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/api/status":
            return self._send_json(DAEMON.personality.state)
        if self.path == "/api/telemetry":
            return self._send_json(DAEMON.tools.get_system_telemetry())
        return super().do_GET()

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length).decode("utf-8") if length > 0 else "{}"
        payload = json.loads(raw) if raw else {}

        if self.path == "/api/chat":
            res = DAEMON.chat(payload.get("message", ""), speak=payload.get("speak", True))
            return self._send_json(res)
        if self.path == "/api/converse":
            res = DAEMON.converse_once(speak=True)
            return self._send_json(res)
        return self._send_json({"error": "not found"}, 404)


if __name__ == "__main__":
    print(f"[*] Serving Unified Holographic HUD on http://127.0.0.1:{PORT}")
    ThreadingHTTPServer(("127.0.0.1", PORT), HudHandler).serve_forever()
