#!/usr/bin/env python3
"""Adapt Ouroborus ai-usage.py output into Cybercenter's AI usage HUD JSON schema."""

import json
import subprocess
import time
from pathlib import Path


def short_label(name: str) -> str:
    mapping = {
        "Antigravity": "Agy",
        "Codex": "Cdx",
        "Claude Code": "Cld",
        "OpenCode": "Opn",
        "DeepSeek": "Dsk",
        "Gemini CLI": "Gem",
        "GitHub Copilot": "Cop",
    }
    return mapping.get(name, name[:3])


def short_meter(label: str) -> str:
    low = label.lower()
    if "5-hour" in low or "5h" in low:
        return "5h"
    if "week" in low:
        return "wk"
    if "30-day" in low:
        return "30d"
    if "daily" in low or "1-day" in low:
        return "1d"
    return label[:4]


def main() -> None:
    script = Path(__file__).resolve().parent / "ai-usage.py"
    try:
        proc = subprocess.run(
            ["python3", str(script)],
            capture_output=True,
            text=True,
            timeout=14,
            check=False,
        )
        items = json.loads(proc.stdout or "[]")
    except Exception:
        items = []

    quotas = []
    min_pct = 100
    for entry in items:
        if entry.get("status") != "ok":
            continue
        provider = str(entry.get("provider") or "").strip()
        if not provider:
            continue
        meters = []
        for grp in entry.get("groups") or []:
            for m in grp.get("meters") or []:
                rem = m.get("remaining")
                if isinstance(rem, (int, float)):
                    pct = max(0, min(100, int(round(rem))))
                    meters.append((short_meter(str(m.get("label") or "")), pct))
                    min_pct = min(min_pct, pct)
        if not meters:
            continue
        q = {
            "id": provider.lower().replace(" ", "-"),
            "label": provider[:20],
            "short": short_label(provider),
            "primary_lbl": meters[0][0],
            "primary_pct": meters[0][1],
        }
        if len(meters) > 1:
            q["secondary_lbl"] = meters[1][0]
            q["secondary_pct"] = meters[1][1]
        quotas.append(q)

    payload = {
        "schema": 1,
        "updated_at": int(time.time()),
        "quotas": quotas[:8],
        "low_quota": min_pct < 25,
        "has_alert": min_pct < 10,
        "summary": f"{len(quotas)} AI providers",
    }
    print(json.dumps(payload))


if __name__ == "__main__":
    main()
