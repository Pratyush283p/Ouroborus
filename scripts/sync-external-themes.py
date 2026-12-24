#!/usr/bin/env python3
"""Sync Ouroborus Shell Material 3 palette to Cybercenter and Stashd configs."""

import json
import os
import sys
from pathlib import Path


def write_atomic(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(text, encoding="utf-8")
    os.replace(tmp, path)


def main() -> None:
    if len(sys.argv) < 2:
        return
    data = json.loads(sys.argv[1])
    cfg_root = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")

    cyber_path = cfg_root / "cybercenter" / "ouroborus-palette.json"
    cyber_pal = {
        "base": data["base"],
        "panel": data["panel"],
        "bar": data["bar"],
        "night_bg": data["night_bg"],
        "grid": data["grid"],
        "edge": data["edge"],
        "muted": data["muted"],
        "text": data["text"],
        "primary": data["primary"],
        "secondary": data["secondary"],
        "warn": data["warn"],
        "alert": data["alert"],
        "reticle": data["reticle"],
        "kernel": data["kernel"],
    }
    write_atomic(cyber_path, json.dumps(cyber_pal, indent=2) + "\n")

    stashd_path = cfg_root / "stashd" / "settings.json"
    stashd_cfg = {}
    if stashd_path.exists():
        try:
            stashd_cfg = json.loads(stashd_path.read_text(encoding="utf-8"))
        except Exception:
            stashd_cfg = {}
    if isinstance(stashd_cfg, dict):
        stashd_cfg["theme"] = "light" if data.get("light") else "dark"
        stashd_cfg["accent_color"] = str(data["primary"]).lower()
        write_atomic(stashd_path, json.dumps(stashd_cfg, indent=2) + "\n")


if __name__ == "__main__":
    main()
