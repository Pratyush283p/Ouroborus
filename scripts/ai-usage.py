#!/usr/bin/env python3
"""Read AI usage without starting a conversation or sending a model request."""

import argparse
import json
import math
import os
import re
import select
import configparser
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.request
import urllib.error
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime
from pathlib import Path


PROVIDERS = {
    "Codex": ("codex",),
    "Antigravity": ("agy", "antigravity"),
    "Claude Code": ("claude",),
    "OpenCode": ("opencode",),
    "DeepSeek": ("deepseek", "deepseek-cli", "deepseek-harness"),
    "Gemini CLI": ("gemini",),
    "GitHub Copilot": ("copilot",),
    "Cursor": ("cursor", "cursor-agent"),
    "Qwen Code": ("qwen",),
    "ChatGPT": ("chatgpt",),
    "Mistral Vibe": ("vibe",),
    "Kiro": ("kiro", "kiro-cli"),
    "Kimi Code": ("kimi", "kimi-code"),
    "Windsurf": ("windsurf",),
    "Droid": ("droid",),
    "Amazon Q": ("amazon-q",),
    "Augment": ("auggie",),
    "Trae": ("trae",),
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


def save_claude_snapshot(payload):
    CLAUDE_CACHE.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=CLAUDE_CACHE.parent, delete=False) as cache:
        json.dump(payload, cache)
    os.replace(cache.name, CLAUDE_CACHE)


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
    save_claude_snapshot({"observed": time.time(), "meters": meters})
    print(" · ".join(f"{m['label']} {m['remaining']:.0f}% left" for m in meters))


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def account_metadata(url, token, headers=None, *, data=None):
    request = urllib.request.Request(
        url, data=data, headers={"Authorization": f"Bearer {token}",
                                "Accept": "application/json", "User-Agent": "ouroborus-usage/1",
                                **(headers or {})},
    )
    with urllib.request.build_opener(NoRedirect()).open(request, timeout=10) as response:
        return json.load(response)


def opencode_key(*providers):
    data = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    try:
        credentials = json.loads((data / "opencode/auth.json").read_text())
    except (OSError, ValueError):
        return None
    for provider in providers:
        entry = credentials.get(provider, {})
        if entry.get("type") == "api" and entry.get("key"):
            return entry["key"]
    return None


def opencode_usage(_):
    token = os.environ.get("OPENCODE_API_KEY") or opencode_key("opencode-go", "opencode")
    if not token:
        return []
    try:
        payload = account_metadata("https://opencode.ai/inference/go/v1/usage", token)
    except urllib.error.HTTPError as error:
        if error.code == 403:
            return []
        raise
    meters = []
    for key, label in (("weekly", "Weekly"), ("rolling", "5-hour"), ("monthly", "Monthly")):
        window = payload.get("usage", {}).get(key, {})
        if number(window.get("percent")):
            meters.append(meter(label, 100 - window["percent"], window.get("resetsAt")))
    return [{"name": "Go", "meters": meters}] if meters else []


def deepseek_usage(_):
    token = os.environ.get("DEEPSEEK_API_KEY") or opencode_key("deepseek")
    if not token:
        return []
    payload = account_metadata("https://api.deepseek.com/user/balance", token)
    # DeepSeek reports a monetary balance without a fixed allowance or reset window.
    totals = {f"{balance['currency']} balance": balance["total_balance"]
              for balance in payload.get("balance_infos", [])
              if balance.get("currency") and balance.get("total_balance") is not None}
    return [{"name": "API balance", "meters": [], "totals": totals}] if totals else []


def gemini_usage(_):
    config = Path(os.environ.get("GEMINI_CLI_HOME") or Path.home()) / ".gemini"
    try:
        oauth = json.loads((config / "oauth_creds.json").read_text())
    except FileNotFoundError:
        return []
    token = oauth.get("access_token")
    if not token or (oauth.get("expiry_date") and oauth["expiry_date"] <= time.time() * 1000):
        raise ValueError("Gemini login expired")
    project = os.environ.get("GOOGLE_CLOUD_PROJECT") or os.environ.get("GOOGLE_CLOUD_PROJECT_ID")
    if not project:
        try:
            settings = json.loads((config / "settings.json").read_text())
            project = settings.get("project") or settings.get("googleCloudProject")
        except (OSError, ValueError):
            pass
    if not project:
        raise ValueError("Gemini Cloud project unavailable")
    payload = account_metadata(
        "https://cloudcode-pa.googleapis.com/v1internal:retrieveUserQuota", token,
        {"Content-Type": "application/json"}, data=json.dumps({"project": project}).encode(),
    )
    groups = []
    for bucket in payload.get("buckets", []):
        if number(bucket.get("remainingFraction")):
            groups.append({"name": bucket.get("modelId", ""), "meters": [
                meter("Quota", 100 * bucket["remainingFraction"], bucket.get("resetTime"))]})
    return groups


def copilot_usage(_):
    token = os.environ.get("COPILOT_GITHUB_TOKEN") or os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
    if token:
        payload = account_metadata("https://api.github.com/copilot_internal/user", token,
                                   {"X-GitHub-Api-Version": "2025-05-01"})
    elif shutil.which("gh"):
        result = subprocess.run(["gh", "api", "--hostname", "github.com", "--method", "GET",
                                 "/copilot_internal/user"], capture_output=True, text=True, timeout=10, check=True)
        payload = json.loads(result.stdout)
    else:
        raise ValueError("Copilot account metadata unavailable")
    meters = []
    for key, window in payload.get("quota_snapshots", {}).items():
        if window.get("unlimited") or not number(window.get("percent_remaining")):
            continue
        label = key.replace("_", " ").title()
        reset = payload.get("quota_reset_date_utc") or payload.get("quota_reset_date")
        meters.append(meter(label, window["percent_remaining"], reset))
    return [{"name": "", "meters": meters}] if meters else []


def claude_usage(_):
    try:
        cached = json.loads(CLAUDE_CACHE.read_text())
    except (OSError, ValueError):
        cached = {}
    if cached.get("meters") and time.time() - cached.get("observed", 0) < 300:
        return [{"name": "", **cached}]

    config = Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home() / ".claude")
    # Reuse the existing Claude Code login. The usage endpoint reads account
    # metadata and does not invoke a model or refresh credentials.
    token = os.environ.get("CLAUDE_CODE_OAUTH_TOKEN")
    if not token:
        try:
            oauth = json.loads((config / ".credentials.json").read_text()).get("claudeAiOauth", {})
            if oauth.get("expiresAt", 0) > time.time() * 1000:
                token = oauth.get("accessToken")
        except (OSError, ValueError, TypeError, AttributeError):
            pass

    if token:
        try:
            payload = account_metadata("https://api.anthropic.com/api/oauth/usage", token,
                                       {"anthropic-beta": "oauth-2025-04-20"})
            meters = []
            for key, window in payload.items():
                if isinstance(window, dict) and number(window.get("utilization")):
                    label = {"five_hour": "5-hour", "seven_day": "Weekly"}.get(key, key.replace("_", " ").title())
                    meters.append(meter(label, 100 - window["utilization"], window.get("resets_at")))
            if meters:
                snapshot = {"observed": time.time(), "meters": meters}
                save_claude_snapshot(snapshot)
                return [{"name": "", **snapshot}]
        except (OSError, ValueError, TypeError, AttributeError):
            pass

    # Documented status-line snapshots remain usable when account metadata is unavailable.
    return [{"name": "", **cached}] if cached.get("meters") else []


def installed_providers():
    installed = {
        provider: path
        for provider, commands in PROVIDERS.items()
        if (path := next((path for command in commands if (path := shutil.which(command))), None))
    }
    # Discover desktop-only clients without executing their launch commands.
    aliases = {re.sub(r"[^a-z0-9]", "", alias.lower()): provider
               for provider, commands in PROVIDERS.items() for alias in (provider, *commands)}
    data = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share")
    roots = [data, *map(Path, os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")),
             data / "flatpak/exports/share", Path("/var/lib/flatpak/exports/share")]
    for root in roots:
        for entry in (root / "applications").glob("*.desktop"):
            parser = configparser.ConfigParser(interpolation=None, strict=False)
            try:
                parser.read(entry, encoding="utf-8")
                desktop = parser["Desktop Entry"]
                if desktop.get("Hidden", "").lower() == "true" or desktop.get("NoDisplay", "").lower() == "true":
                    continue
                name = desktop.get("Name", "").strip()
                normalized = re.sub(r"[^a-z0-9]", "", name.lower())
                provider = aliases.get(normalized)
                if provider:
                    installed.setdefault(provider, None)
            except (OSError, ValueError, KeyError, configparser.Error):
                continue
    if "OpenCode" in installed and (os.environ.get("DEEPSEEK_API_KEY") or opencode_key("deepseek")):
        installed.setdefault("DeepSeek", None)
    return installed


def collect(provider, exe):
    collectors = {
        "Codex": codex_usage, "Antigravity": antigravity_usage,
        "Claude Code": claude_usage, "OpenCode": opencode_usage, "DeepSeek": deepseek_usage,
        "Gemini CLI": gemini_usage, "GitHub Copilot": copilot_usage,
    }
    if provider in ("Codex", "Antigravity") and (not exe or (provider == "Antigravity" and not shutil.which("agy"))):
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
    parser.add_argument("--stream", action="store_true", help="Emit each provider as soon as its usage is available")
    args = parser.parse_args()
    if args.claude_statusline:
        claude_statusline()
        return

    installed = installed_providers()
    if args.stream:
        print(json.dumps({"providers": list(installed)}), flush=True)

    with ThreadPoolExecutor(max_workers=3) as executor:
        jobs = {provider: executor.submit(collect, provider, exe) for provider, exe in installed.items()}
        if args.stream:
            for job in as_completed(jobs.values()):
                print(json.dumps({"result": job.result()}), flush=True)
            print(json.dumps({"done": True}), flush=True)
        else:
            print(json.dumps([result for job in jobs.values() if (result := job.result())["status"] != "no_limits"]))


if __name__ == "__main__":
    main()
