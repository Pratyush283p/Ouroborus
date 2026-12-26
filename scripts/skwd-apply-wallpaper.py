#!/usr/bin/env python3
"""Apply a wallpaper using the crop and widget records shared with the picker."""

import fcntl
import json
import os
from pathlib import Path
import random
import socket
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


def skwd_socket():
    runtime = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp"))
    return os.environ.get("SKWD_WALL_V2_SOCK", str(runtime / "skwd-wall-v2/wall.sock"))


def request(connection, method, params):
    message = {"id": 1, "method": method, "params": params}
    connection.sendall((json.dumps(message) + "\n").encode())
    with connection.makefile("rb") as replies:
        reply = json.loads(replies.readline())
    if "error" in reply:
        raise ValueError(reply["error"]["message"])
    return reply.get("result", {})


def apply_target(target, settings_transition, picker_params):
    if not settings_transition and picker_params is None:
        subprocess.run(["skwd-helm", "apply", target], check=True)
        return

    video = Path(target).suffix.lower() in {".mp4", ".mkv", ".webm", ".avi", ".mov", ".m4v"}
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as connection:
        connection.settimeout(30)
        connection.connect(skwd_socket())
        params = dict(picker_params) if picker_params is not None else {
            "type": "video" if video else "static",
        }
        params["path"] = target
        if settings_transition:
            params["settings_transition"] = True
        request(connection, "wall.apply", params)


def apply(path, data_dir, config_path, crop_target=None, *, settings_transition=False, picker_params=None):
    crops = read_object(data_dir / "wallpaper_crops.json")
    original = next((key for key, crop in crops.items() if crop.get("croppedPath") == path), path)
    cropped = crops.get(original, {}).get("croppedPath")
    target = crop_target or (cropped if cropped and Path(cropped).is_file() else original)

    saved_widgets = read_object(data_dir / "wallpaper_widgets.json")
    if crop_target and original not in saved_widgets:
        apply_target(target, settings_transition, picker_params)
        return
    items = saved_widgets.get(original, [])
    if not isinstance(items, list):
        raise ValueError(f"Invalid widgets for {original}")

    if config_path.is_file():
        previous = config_path.read_bytes()
        config = json.loads(previous)
        widgets = config.setdefault("widgets", {})
        if widgets.get("items", []) != items:
            widgets["items"] = items
            updated = (json.dumps(config, indent=2) + "\n").encode()
            # The daemon keeps widgets hidden until this connection closes.
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as lease:
                lease.settimeout(5)
                lease.connect(skwd_socket())
                if request(lease, "widgets.edit", {"active": True}).get("active") is not True:
                    raise ValueError("Skwd did not grant the widget editing lease")
                replace_config(config_path, updated)
                try:
                    apply_target(target, settings_transition, picker_params)
                except (OSError, ValueError, subprocess.SubprocessError):
                    if config_path.read_bytes() == updated:
                        replace_config(config_path, previous)
                    raise
            return
    apply_target(target, settings_transition, picker_params)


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


def apply_random(walls_dir, live_dir, data_dir, config_path, exclude_path="", *, settings_transition=False):
    image_exts = {".jpg", ".jpeg", ".png", ".webp", ".avif", ".bmp"}
    video_exts = {".mp4", ".mkv", ".webm", ".avi", ".mov", ".m4v"}
    candidates = []
    for base, exts in ((Path(walls_dir), image_exts), (Path(live_dir), video_exts)):
        if not base.is_dir():
            continue
        for item in base.rglob("*"):
            if not item.is_file():
                continue
            if "/.thumbs/" in str(item):
                continue
            if item.suffix.lower() in exts:
                candidates.append(str(item))
    if not candidates:
        raise ValueError("No wallpaper candidates found")
    pool = [p for p in candidates if p != exclude_path] or candidates
    chosen = random.choice(pool)
    if config_path.parent.is_dir():
        with config_path.with_name(".ouroborus-apply.lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            apply(chosen, Path(data_dir), config_path, settings_transition=settings_transition)
    else:
        apply(chosen, Path(data_dir), config_path, settings_transition=settings_transition)


if __name__ == "__main__":
    try:
        if sys.argv[1:] == ["--restore-missing"]:
            restore_missing_renderers()
        elif sys.argv[1] == "--random":
            # Args: --random <walls_dir> <live_dir> <data_dir> <config_path> [exclude_path] [--settings-transition]
            rest = sys.argv[2:]
            settings_transition = "--settings-transition" in rest
            pos = [arg for arg in rest if arg != "--settings-transition"]
            walls_dir, live_dir, data_dir, cfg_path = pos[:4]
            exclude_path = pos[4] if len(pos) > 4 else ""
            apply_random(walls_dir, live_dir, data_dir, Path(cfg_path), exclude_path,
                         settings_transition=settings_transition)
        else:
            if sys.argv[1] == "--picker":
                _, _, path, data_dir, config_path, params = sys.argv
                config_path = Path(config_path)
                with config_path.with_name(".ouroborus-apply.lock").open("a") as lock:
                    fcntl.flock(lock, fcntl.LOCK_EX)
                    apply(path, Path(data_dir), config_path, picker_params=json.loads(params))
                sys.exit()
            options = sys.argv[4:]
            crop_targets = [arg for arg in options if arg != "--settings-transition"]
            config_path = Path(sys.argv[3])
            if config_path.parent.is_dir():
                with config_path.with_name(".ouroborus-apply.lock").open("a") as lock:
                    fcntl.flock(lock, fcntl.LOCK_EX)
                    apply(sys.argv[1], Path(sys.argv[2]), config_path, *crop_targets,
                          settings_transition="--settings-transition" in options)
            else:
                apply(sys.argv[1], Path(sys.argv[2]), config_path, *crop_targets,
                      settings_transition="--settings-transition" in options)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        sys.exit(str(error))
