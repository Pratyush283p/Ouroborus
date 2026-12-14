#!/usr/bin/env python3
"""Read AI usage without starting a conversation or sending a model request."""

import argparse
import json
import math
import os
import re
import select
import shutil
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
from pathlib import Path


PROVIDERS = {
    "Codex": ("codex",),
    "Antigravity": ("agy", "antigravity"),
    "Claude Code": ("claude",),
    "OpenCode": ("opencode",),
    "DeepSeek": ("deepseek", "deepseek-cli"),
    "Gemini CLI": ("gemini",),
    "GitHub Copilot": ("copilot",),
    "Cursor": ("cursor", "cursor-agent"),
    "Aider": ("aider",),
    "Qwen Code": ("qwen",),
    "Goose": ("goose",),
}

CLAUDE_CACHE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "caelestia" / "claude-quota.json"


def number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def meter(label, remaining, reset=None):
    if not number(remaining):
        return None
    if isinstance(reset, str):
        try:
            reset = datetime.fromisoformat(reset).timestamp()
        except ValueError:
            reset = None
    return {
        "label": label,
        "remaining": max(0, min(100, remaining)),
        "reset": reset if number(reset) and reset > 0 else None,
    }


def duration_label(minutes):
    if not number(minutes) or minutes <= 0:
        return None
    if minutes == 10080:
        return "Weekly"
    if minutes % 1440 == 0:
        days = int(minutes / 1440)
        return "Daily" if days == 1 else f"{days}-day"
    if minutes % 60 == 0:
        return f"{int(minutes / 60)}-hour"
    return f"{minutes:g}-minute"


def codex_reply(exe):
    with subprocess.Popen(
        [exe, "app-server", "--listen", "stdio://"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
    ) as server:
        try:
            deadline = time.monotonic() + 12
            buffer = b""

            def send(message):
                server.stdin.write(json.dumps(message).encode() + b"\n")
                server.stdin.flush()

            def read(request_id):
                nonlocal buffer
                while True:
                    while b"\n" in buffer:
                        line, buffer = buffer.split(b"\n", 1)
                        message = json.loads(line)
                        if message.get("id") == request_id:
                            return message["result"]
                    if not select.select([server.stdout], [], [], max(0, deadline - time.monotonic()))[0]:
                        raise TimeoutError
                    chunk = os.read(server.stdout.fileno(), 65536)
                    if not chunk:
                        raise EOFError
                    buffer += chunk

            send({"id": 0, "method": "initialize", "params": {"clientInfo": {"name": "ouroborus_usage", "version": "1"}}})
            read(0)
            send({"method": "initialized"})
            send({"id": 1, "method": "account/rateLimits/read"})
            return read(1)
        finally:
            if server.poll() is None:
                server.kill()


def codex_usage(exe):
    result = codex_reply(exe)
    buckets = result.get("rateLimitsByLimitId") or {"codex": result.get("rateLimits")}
    groups = []
    for key, bucket in buckets.items():
        if not bucket:
            continue
        meters = []
        for slot, fallback in (("secondary", "Secondary limit"), ("primary", "Primary limit")):
            window = bucket.get(slot) or {}
            used = window.get("usedPercent")
            if number(used):
                meters.append(meter(duration_label(window.get("windowDurationMins")) or fallback, 100 - used, window.get("resetsAt")))
        if meters:
            groups.append({"name": bucket.get("limitName") or ("" if key == "codex" else key), "meters": meters})
    return groups


def antigravity_usage(exe):
    result = subprocess.run(
        [exe, "usage", "--json"], capture_output=True, text=True, timeout=15, check=True,
    )
    payload = json.loads(result.stdout)
    groups = []
    for group in payload["command"]["data"]["groups"]:
        meters = []
        for bucket in group.get("buckets", []):
            window = bucket.get("window")
            fraction = bucket.get("remaining_fraction")
            if number(fraction):
                label = {"weekly": "Weekly", "5h": "5-hour"}.get(window, bucket.get("name") or window or "Quota")
                meters.append(meter(label, 100 * fraction, bucket.get("reset_time")))
        if meters:
            groups.append({"name": group.get("name", ""), "meters": meters})
    return groups


def claude_statusline():
    limits = json.load(sys.stdin).get("rate_limits") or {}
    meters = []
    for key, label in (("seven_day", "Weekly"), ("five_hour", "5-hour"), ("spend_limit", "Spend limit")):
        window = limits.get(key) or {}
        used = window.get("used_percentage")
        if number(used):
            meters.append(meter(label, 100 - used, window.get("resets_at")))
    if not meters:
        return
    CLAUDE_CACHE.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=CLAUDE_CACHE.parent, delete=False) as cache:
        json.dump({"observed": time.time(), "meters": meters}, cache)
    os.replace(cache.name, CLAUDE_CACHE)
    print(" · ".join(f"{m['label']} {m['remaining']:.0f}% left" for m in meters))


def claude_usage(_):
    try:
        payload = json.loads(CLAUDE_CACHE.read_text())
    except FileNotFoundError:
        return []
    return [{"name": "", **payload}] if payload.get("meters") else []


def opencode_usage(exe):
    options = {"capture_output": True, "text": True, "timeout": 10, "env": {**os.environ, "NO_COLOR": "1"}}
    result = subprocess.run([exe, "stats", "--days", "7", "--cost"], **options)
    if result.returncode:
        result = subprocess.run([exe, "stats", "--days", "7"], check=True, **options)
    # Older and newer CLI releases report local activity in a text table.
    labels = {"Sessions": "Sessions", "Messages": "Messages", "Input": "Input tokens",
              "Output": "Output tokens", "Cache Read": "Cache read", "Cache Write": "Cache write",
              "Total Cost": "Estimated cost"}
    totals = {}
    for line in result.stdout.splitlines():
        row = re.fullmatch(r"│\s*(Sessions|Messages|Input|Output|Cache Read|Cache Write|Total Cost)\s+(\$?[0-9.,]+(?:\s?[KMBT])?)\s*│", line)
        if row:
            key, value = row.groups()
            totals.setdefault(labels[key], value)
    return [{"name": "Local usage · last 7 days", "meters": [], "totals": totals}] if totals else []


def collect(provider, commands):
    exe = next((path for command in commands if (path := shutil.which(command))), None)
    if exe is None:
        return None
    collectors = {
        "Codex": codex_usage, "Antigravity": antigravity_usage,
        "Claude Code": claude_usage, "OpenCode": opencode_usage,
    }
    if provider == "Antigravity" and not shutil.which("agy"):
        return {"provider": provider, "groups": [], "status": "unsupported"}
    collector = collectors.get(provider)
    result = {"provider": provider, "groups": [], "status": "unsupported"}
    if collector:
        try:
            result["groups"] = collector(exe)
            result["status"] = "ok" if result["groups"] else "setup" if provider == "Claude Code" else "no_limits"
        except (OSError, ValueError, KeyError, TypeError, AttributeError, EOFError, subprocess.SubprocessError):
            result["status"] = "unavailable"
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--claude-statusline", action="store_true", help="Record Claude Code's status-line rate limits from stdin")
    args = parser.parse_args()
    if args.claude_statusline:
        claude_statusline()
    else:
        with ThreadPoolExecutor(max_workers=3) as executor:
            results = executor.map(lambda item: collect(*item), PROVIDERS.items())
            print(json.dumps([result for result in results if result is not None]))


if __name__ == "__main__":
    main()
