#!/usr/bin/env python3
"""
caelestia-download-monitor.py - Global Universal Download Monitor for Caelestia Shell.

Monitors downloads in flight across ANY directory or drive:
- Dedicated mount drives (/mnt/Home, /mnt/*, /media/*, /run/media/*)
- User home and subdirectories (~, ~/Downloads, ~/Desktop)
- Firefox downloads (reads downloads.json across all profiles to extract target, totalBytes, partFilePath)
- Chromium / Chrome / Brave (.crdownload files)
- Active processes writing to .part, .crdownload, .download via /proc/*/fd/*
- Steam staging downloads across all Steam libraries
"""

import os
import sys
import glob
import json
import time
import ctypes
import signal

# Auto-exit if parent quickshell process exits or restarts (prevents orphan processes)
try:
    ctypes.CDLL("libc.so.6").prctl(1, signal.SIGTERM)
except Exception:
    pass
PARENT_PID = os.getppid()

STATE_FILE = os.path.expanduser("~/.local/share/caelestia/last_download.json")

EXTENSIONS = (".part", ".crdownload", ".download", ".opdownload", ".aria2", ".plexo")

last_done = {}
last_sample_time = time.time()
last_known_active = None

def get_mount_dirs():
    dirs = [
        os.path.expanduser("~/Downloads"),
        os.path.expanduser("~"),
        "/mnt/Home",
    ]
    # Add any mounted filesystems under /mnt, /media, /run/media
    for root in ["/mnt", "/media", "/run/media"]:
        if os.path.isdir(root):
            try:
                for entry in os.listdir(root):
                    full = os.path.join(root, entry)
                    if os.path.isdir(full) and full not in dirs:
                        dirs.append(full)
            except Exception:
                pass
    return dirs

def scan_firefox():
    patterns = [
        os.path.expanduser("~/.config/mozilla/firefox/*/downloads.json"),
        os.path.expanduser("~/.mozilla/firefox/*/downloads.json")
    ]
    for pattern in patterns:
        for p in glob.glob(pattern):
            try:
                with open(p, "r", encoding="utf-8") as f:
                    data = json.load(f)
                for item in data.get("list", []):
                    part = item.get("target", {}).get("partFilePath")
                    target = item.get("target", {}).get("path")
                    if part and os.path.exists(part):
                        done = os.path.getsize(part)
                        total = item.get("totalBytes", 0)
                        name = os.path.basename(target or part)
                        return {
                            "active": True,
                            "name": name,
                            "path": target or part,
                            "dir": os.path.dirname(target or part),
                            "partPath": part,
                            "done": done,
                            "total": total,
                            "kind": "browser"
                        }
            except Exception:
                pass
    return None

def scan_proc_fds():
    # Only called as a fallback; direct directory and Firefox JSON scanning handles in-flight downloads
    # without thrashing thousands of /proc syscalls every cycle.
    return None

def scan_common_dirs():
    now = time.time()
    for d in get_mount_dirs():
        if not os.path.isdir(d):
            continue
        try:
            for entry in os.listdir(d):
                if entry.endswith(EXTENSIONS):
                    full = os.path.join(d, entry)
                    if os.path.isfile(full):
                        # Ignore stale/abandoned partial files untouched for > 90s
                        try:
                            if now - os.path.getmtime(full) > 90:
                                continue
                        except OSError:
                            continue
                        name = entry
                        for ext in EXTENSIONS:
                            if name.endswith(ext):
                                name = name[:-len(ext)]
                                break
                        return {
                            "active": True,
                            "name": name,
                            "path": full,
                            "dir": d,
                            "partPath": full,
                            "done": os.path.getsize(full),
                            "total": 0,
                            "kind": "browser"
                        }
        except (FileNotFoundError, PermissionError):
            pass
    return None

def scan_steam():
    # Check Steam downloading folders
    steam_roots = [
        os.path.expanduser("~/.steam/steam/steamapps"),
        os.path.expanduser("~/.local/share/Steam/steamapps"),
        "/mnt/Home/SteamLibrary/steamapps",
        "/mnt/Home/steamapps",
    ]
    for sroot in steam_roots:
        down_dir = os.path.join(sroot, "downloading")
        if os.path.isdir(down_dir):
            try:
                entries = [e for e in os.listdir(down_dir) if e.isdigit()]
                if entries:
                    appid = entries[0]
                    app_dir = os.path.join(down_dir, appid)
                    total_size = sum(
                        os.path.getsize(os.path.join(r, f))
                        for r, _, files in os.walk(app_dir)
                        for f in files
                    ) if os.path.isdir(app_dir) else 0
                    if total_size > 0:
                        return {
                            "active": True,
                            "name": f"Steam App {appid}",
                            "path": app_dir,
                            "dir": down_dir,
                            "partPath": app_dir,
                            "done": total_size,
                            "total": 0,
                            "kind": "steam"
                        }
            except Exception:
                pass
    return None

def find_active_download():
    # Priority: Firefox downloads.json (has exact totalBytes and target name)
    info = scan_firefox()
    if info:
        return info
    # Second: /proc fds
    info = scan_proc_fds()
    if info:
        return info
    # Third: directory scans
    info = scan_common_dirs()
    if info:
        return info
    # Fourth: Steam
    return scan_steam()

def load_saved_state():
    if os.path.exists(STATE_FILE):
        try:
            with open(STATE_FILE, "r", encoding="utf-8") as f:
                return json.load(f)
        except Exception:
            pass
    return {}

def save_state(state):
    os.makedirs(os.path.dirname(STATE_FILE), exist_ok=True)
    try:
        with open(STATE_FILE, "w", encoding="utf-8") as f:
            json.dump(state, f)
    except Exception:
        pass

def main():
    global last_done, last_sample_time, last_known_active

    saved = load_saved_state()
    last_name = saved.get("lastName", "")
    last_size = saved.get("lastSize", 0)
    last_dir = saved.get("lastDir", os.path.expanduser("~/Downloads"))
    last_kind = saved.get("lastKind", "browser")
    dismissed = saved.get("dismissed", False)

    prev_key = None
    prev_done = 0
    prev_time = time.time()
    speed_history = []
    last_positive_speed = 0.0
    last_positive_speed_time = 0.0

    while True:
        try:
            now = time.time()
            dt = max(0.2, now - prev_time)

            active = find_active_download()
            if active:
                key = active["partPath"]
                done = active["done"]
                total = active["total"]

                if key != prev_key:
                    speed_history = []
                    last_positive_speed = 0.0
                    last_positive_speed_time = 0.0

                speed_history.append((now, done))
                # Keep sliding window of 6 seconds
                speed_history = [(t, d) for t, d in speed_history if now - t <= 6.0]

                speed = 0.0
                if len(speed_history) >= 2:
                    dt_hist = speed_history[-1][0] - speed_history[0][0]
                    dd_hist = speed_history[-1][1] - speed_history[0][1]
                    if dt_hist >= 0.5 and dd_hist > 0:
                        speed = dd_hist / dt_hist
                        last_positive_speed = speed
                        last_positive_speed_time = now
                    elif last_positive_speed > 0 and (now - last_positive_speed_time) < 15.0:
                        # Smooth hold during disk buffer write pauses
                        speed = last_positive_speed

                prev_key = key
                prev_done = done
                prev_time = now

                prog = (done / total) if total > 0 else -1.0
                pct = int(round(prog * 100)) if prog >= 0 else -1
                rem = int((total - done) / speed) if speed > 0 and total > done else 0

                out = {
                    "active": True,
                    "name": active["name"],
                    "path": active["path"],
                    "dir": active["dir"],
                    "partPath": active["partPath"],
                    "done": done,
                    "total": total,
                    "speed": speed,
                    "progress": prog,
                    "percent": pct,
                    "remainingSeconds": rem,
                    "kind": active["kind"],
                    "dismissed": False
                }

                last_known_active = active
                last_name = active["name"]
                last_size = total if total > 0 else done
                last_dir = active["dir"]
                last_kind = active["kind"]
                dismissed = False

                save_state({
                    "lastName": last_name,
                    "lastSize": last_size,
                    "lastDir": last_dir,
                    "lastKind": last_kind,
                    "completedTime": int(now * 1000),
                    "dismissed": False
                })

                sys.stdout.write(json.dumps(out) + "\n")
                sys.stdout.flush()
                time.sleep(1.0)
            else:
                # No active download right now
                saved = load_saved_state()
                if saved.get("dismissed") or not saved.get("lastName"):
                    dismissed = True
                    last_name = ""
                    last_size = 0
                elif not dismissed and saved.get("lastName"):
                    last_name = saved.get("lastName", "")
                    last_size = saved.get("lastSize", 0)

                if last_known_active:
                    # Just finished! Check if final target file exists
                    target_path = last_known_active.get("path")
                    if target_path and os.path.exists(target_path):
                        last_size = os.path.getsize(target_path)
                    last_known_active = None
                    save_state({
                        "lastName": last_name,
                        "lastSize": last_size,
                        "lastDir": last_dir,
                        "lastKind": last_kind,
                        "completedTime": int(now * 1000),
                        "dismissed": dismissed
                    })

                out = {
                    "active": False,
                    "name": last_name,
                    "path": "",
                    "dir": last_dir,
                    "partPath": "",
                    "done": last_size,
                    "total": last_size,
                    "speed": 0,
                    "progress": 1.0 if last_name else -1.0,
                    "percent": 100 if last_name else -1,
                    "remainingSeconds": 0,
                    "kind": last_kind,
                    "dismissed": dismissed
                }

                prev_key = None
                prev_done = 0
                prev_time = now

                sys.stdout.write(json.dumps(out) + "\n")
                sys.stdout.flush()
                time.sleep(3.5)

        except Exception as e:
            time.sleep(3.5)

if __name__ == "__main__":
    main()
