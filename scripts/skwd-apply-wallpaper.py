#!/usr/bin/env python3
"""Apply a wallpaper using the crop and widget records shared with the picker."""

import json
import os
from pathlib import Path
import subprocess
import sys
from tempfile import NamedTemporaryFile


def read_object(path):
    try:
        value = json.loads(path.read_text())
    except FileNotFoundError:
        return {}
    if not isinstance(value, dict):
        raise ValueError(f"Expected a JSON object in {path}")
    return value


def replace_config(path, contents):
    with NamedTemporaryFile(mode="wb", dir=path.parent, delete=False) as temp:
        temp_path = Path(temp.name)
        try:
            temp.write(contents)
            temp.close()
            temp_path.chmod(path.stat().st_mode & 0o777)
            temp_path.replace(path)
        finally:
            temp_path.unlink(missing_ok=True)


def apply(path, data_dir, config_path):
    crops = read_object(data_dir / "wallpaper_crops.json")
    original = next((key for key, crop in crops.items() if crop.get("croppedPath") == path), path)
    cropped = crops.get(original, {}).get("croppedPath")
    target = cropped if cropped and Path(cropped).is_file() else original

    items = read_object(data_dir / "wallpaper_widgets.json").get(original, [])
    if not isinstance(items, list):
        raise ValueError(f"Invalid widgets for {original}")

    previous_config = updated_config = None
    if config_path.is_file():
        previous_config = config_path.read_bytes()
        config = json.loads(previous_config)
        widgets = config.setdefault("widgets", {})
        if widgets.get("items", []) != items:
            widgets["items"] = items
            updated_config = (json.dumps(config, indent=2) + "\n").encode()
            replace_config(config_path, updated_config)

    try:
        subprocess.run(["skwd-helm", "apply", target], check=True)
    except (OSError, subprocess.CalledProcessError):
        if updated_config is not None and config_path.read_bytes() == updated_config:
            replace_config(config_path, previous_config)
        raise


def restore_missing_renderers():
    try:
        outputs = json.loads(subprocess.check_output(
            ["skwd-helm", "current", "--json"], timeout=5
        ))["outputs"]
    except (FileNotFoundError, subprocess.CalledProcessError):
        # The external wallpaper daemon is optional.
        return

    layers = json.loads(subprocess.check_output(["hyprctl", "-j", "layers"], timeout=5))
    for output in outputs:
        name = output["name"]
        path = output.get("current")
        if not output.get("connected") or not path or name not in layers:
            continue
        backgrounds = layers[name]["levels"].get("0", [])
        if any(layer["namespace"].startswith("skwd-") for layer in backgrounds):
            continue
        subprocess.run(["skwd-helm", "apply", path, "--output", name], check=True, timeout=15)


if __name__ == "__main__":
    try:
        if sys.argv[1:] == ["--restore-missing"]:
            restore_missing_renderers()
        else:
            apply(sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3]))
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        sys.exit(str(error))
