#!/usr/bin/env python3
"""
shell_update_engine.py - Non-Destructive Update Engine for Personal Shell Releases.

Handles:
  1. Single unified check against your designated shell release repository/branch.
  2. Respects Protected Files Immunity (never overwrites local custom widgets or configs).
  3. Pre-update safety snapshots and automatic rollback on syntax failure.
  4. Machine-readable IPC lines for Quickshell's ShellUpdater service.
"""

import fcntl
import filecmp
import os
import sys
import json
import re
import shutil
import subprocess
from datetime import datetime
from pathlib import Path

# ==============================================================================
# SHELL RELEASE CONFIGURATION (Placeholders for your custom shell releases)
# Change these values or configure them to point to your personal release repo.
# ==============================================================================
SHELL_RELEASE_NAME = "Ouroborus"  # Shell release name
SHELL_RELEASE_REPO = "https://github.com/Pratyush283p/Ouroborus.git"  # Personal release repository
SHELL_RELEASE_BRANCH = "main"         # Branch to track for releases

HOME = Path.home()
SHELL_DIR = Path(os.environ.get("XDG_DATA_HOME") or HOME / ".local" / "share") / "caelestia-shell"
CACHE_BASE = HOME / ".cache" / "caelestia" / "remotes"
RELEASE_REPO = CACHE_BASE / "release"
STATE_DIR = HOME / ".local" / "state" / "caelestia"
STATE_FILE = STATE_DIR / "update-state.json"
BACKUPS_DIR = STATE_DIR / "update-backups"

# Protected files list: local customizations and hardened engines IMMUNE from overwrite
PROTECTED_FILES = {
    "shell.qml",
    "modules/background/Wallpaper.qml",
    "modules/background/Background.qml",
    "services/Wallpapers.qml",
    "services/ShellBranding.qml",
    "services/Audio.qml",
    "modules/dashboard/dash/User.qml",
    "modules/nexus/pages/UpdatesPage.qml",
    "modules/nexus/pages/WallpaperAndStyle.qml",
    "modules/nexus/pages/wallandstyle",
    "modules/nexus/common/WallItem.qml",
    "modules/nexus/pages/PluginsPage.qml",
    "modules/nexus/pages/NetworkPage.qml",
    "modules/nexus/pages/BluetoothPage.qml",
    "modules/nexus/common/PageBase.qml",
    "modules/nexus/Nexus.qml",
    "modules/nexus/NavPane.qml",
    "modules/nexus/navpane/NavLocations.qml",
    "modules/nexus/NexusState.qml",
    "modules/nexus/PageRegistry.qml",
    "modules/nexus/PageCompRegistry.qml",
    "modules/nexus/WindowFactory.qml",
    "modules/nexus/pages/network/gargantua",
    "modules/sidebar/Content.qml",
    "services/SidebarTabs.qml",
    "modules/notifpopout/Content.qml",
    "modules/utilities/cards/Toggles.qml",
    "modules/bar/popouts/Network.qml",
    "modules/bar/popouts/Bluetooth.qml",
    "services/GameMode.qml",
    "services/Weather.qml",
    "services/DownloadTracker.qml",
    "scripts/caelestia-download-monitor.py",
    "scripts/companion",
    "bin/ouroborus",
    "scripts/skwd-wall",
    "scripts/app-wheel-bindings.lua",
    "services/UpdateChecker.qml",
    "services/ShellUpdater.qml",
    "services/ScreenShaders.qml",
    "services/Brightness.qml",
    "services/Colours.qml",
    "modules/launcher/ContentList.qml",
    "modules/launcher/services/Actions.qml",
    "modules/areapicker/ScreenshotPreview.qml",
    "modules/bar/components/VisualizerBars.qml",
    "modules/dock",
    "modules/windowswitcher",
    "assets/shaders",
    "modules/dashboard/media/SingleLyricView.qml",
    "modules/dashboard/media/LyricsPane.qml",
    "modules/dashboard/WeatherTab.qml",
    "modules/dashboard/weather",
    "modules/nexus/pages/panels/DashboardPanel.qml",
    "modules/notch/VinylDisc.qml",
    "modules/notch/NotchLyrics.qml",
    "modules/notch/NotchDownloadProgress.qml",
    "modules/notch/DownloadSegment.qml",
    "modules/bar/components/DownloadRing.qml",
    "modules/notch/Pill.qml",
    "modules/notch/Wrapper.qml",
    "modules/drawers/ContentWindow.qml",
    "services/NotchIsland.qml",
    "services/IdleInhibitor.qml",
    "daemons/IdleMonitors.qml",
    "services/SoundEffects.qml",
    "modules/bar/components/TrayItem.qml",
    "modules/areapicker/Picker.qml",
    "modules/nexus/pages/AntigravityPage.qml",
    "modules/antigravity",
    "assets/ocr.sh",
    "assets/sounds",
    "daemons/Shortcuts.qml",
    "components/controls/ButtonBase.qml",
    "components/controls/StyledSpinBox.qml",
    "components/filedialog/FileDialog.qml",
    "modules/nexus/common/ConnectedRect.qml",
    "modules/nexus/common/SliderRow.qml",
    "modules/nexus/common/DialogRowButton.qml",
    "services/ShellUpdater.qml",
    "scripts/shell-update.sh",
    "scripts/shell_update_engine.py",
    "scripts/rebrand-shell.py",
    ".features",
}


def run_cmd(cmd, cwd=None, timeout=25):
    try:
        env = os.environ.copy()
        env["GIT_TERMINAL_PROMPT"] = "0"
        res = subprocess.run(
            cmd,
            cwd=str(cwd) if cwd else None,
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=timeout,
        )
        return res.returncode, res.stdout.strip(), res.stderr.strip()
    except Exception as e:
        return 1, "", str(e)


def checked_cmd(cmd, cwd=None, timeout=25):
    code, out, error = run_cmd(cmd, cwd=cwd, timeout=timeout)
    if code:
        raise RuntimeError(error or f"{cmd[0]} exited with status {code}")
    return out


def init_caches():
    CACHE_BASE.mkdir(parents=True, exist_ok=True)
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    BACKUPS_DIR.mkdir(parents=True, exist_ok=True)

    if SHELL_RELEASE_REPO:
        if not (RELEASE_REPO / ".git").is_dir():
            checked_cmd(["git", "clone", "--depth=20", SHELL_RELEASE_REPO, str(RELEASE_REPO)], timeout=60)


def load_state():
    if STATE_FILE.exists():
        try:
            with open(STATE_FILE, "r") as f:
                return json.load(f)
        except Exception:
            pass
    return {
        "head": "",
        "last_checked": "",
    }


def save_state(state):
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    with open(STATE_FILE, "w") as f:
        json.dump(state, f, indent=2)


def is_protected(rel_path):
    rel_str = str(rel_path)
    for p in PROTECTED_FILES:
        if rel_str == p or rel_str.startswith(p.rstrip("/") + "/"):
            return True
    return False


def validate_qml_syntax(directory):
    """Validate readability and structure of all .qml files in directory."""
    for root, _, files in os.walk(directory):
        for f in files:
            if f.endswith(".qml"):
                p = Path(root) / f
                try:
                    with open(p, "r", encoding="utf-8") as fh:
                        content = fh.read()
                    if len(content.strip()) == 0:
                        return False, f"Empty file detected: {p.relative_to(directory)}"
                    first_lines = [l.strip() for l in content.splitlines() if l.strip() and not l.strip().startswith("//")]
                    if not first_lines:
                        return False, f"No code found in {p.relative_to(directory)}"
                    first = first_lines[0]
                    if not (first.startswith("pragma") or first.startswith("import") or first.endswith("{")):
                        return False, f"Unexpected header in {p.relative_to(directory)}: {first[:40]}"
                except Exception as e:
                    return False, f"Error reading {p}: {e}"
    return True, "OK"


def copy_snapshot_file(source, destination):
    # FICLONE makes a copy-on-write copy on filesystems such as Btrfs.
    with open(source, "rb") as original, open(destination, "wb") as copy:
        try:
            fcntl.ioctl(copy, 0x40049409, original.fileno())
        except OSError:
            original.seek(0)
            copy.seek(0)
            copy.truncate()
            shutil.copyfileobj(original, copy)
    return shutil.copystat(source, destination)


def create_snapshot():
    ts = datetime.now().strftime("%Y%m%d_%H%M%S")
    dest = BACKUPS_DIR / ts
    print(f"STEP:Creating safety snapshot at {dest.name}...")
    shutil.copytree(SHELL_DIR, dest, symlinks=True, copy_function=copy_snapshot_file,
                    ignore=shutil.ignore_patterns(".git", "build", "node_modules"))
    return dest


def rollback(snapshot):
    print("WARN:Restoring from backup snapshot...")
    for item in SHELL_DIR.iterdir():
        if item.name not in [".git", "build"]:
            if item.is_dir() and not item.is_symlink():
                shutil.rmtree(item)
            else:
                item.unlink()
    for item in snapshot.iterdir():
        if item.is_dir() and not item.is_symlink():
            shutil.copytree(item, SHELL_DIR / item.name, symlinks=True, copy_function=copy_snapshot_file)
        else:
            shutil.copy2(item, SHELL_DIR / item.name, follow_symlinks=False)
    print("STEP:Rollback complete.")


def check_updates():
    init_caches()
    target_repo = RELEASE_REPO if (SHELL_RELEASE_REPO and (RELEASE_REPO / ".git").is_dir()) else SHELL_DIR
    target_branch = SHELL_RELEASE_BRANCH

    print(f"SHELL_NAME:{SHELL_RELEASE_NAME}")

    # Fetch newest refs
    if target_repo == RELEASE_REPO:
        checked_cmd(["git", "fetch", "origin", target_branch], cwd=RELEASE_REPO, timeout=20)
        source_dir = RELEASE_REPO
    else:
        checked_cmd(["git", "fetch", "origin", target_branch], cwd=SHELL_DIR, timeout=20)
        source_dir = SHELL_DIR

    # Local checkout info
    _, head, _ = run_cmd(["git", "rev-parse", "--short", "HEAD"], cwd=SHELL_DIR)
    _, branch, _ = run_cmd(["git", "rev-parse", "--abbrev-ref", "HEAD"], cwd=SHELL_DIR)
    _, cur_date, _ = run_cmd(["git", "log", "-1", "--format=%cI", "HEAD"], cwd=SHELL_DIR)

    # Remote info
    ref_target = f"origin/{target_branch}"
    _, lat_date, _ = run_cmd(["git", "log", "-1", "--format=%cI", ref_target], cwd=source_dir)
    _, behind_str, _ = run_cmd(["git", "rev-list", "--count", f"HEAD..{ref_target}"], cwd=source_dir)

    try:
        behind = int(behind_str)
    except ValueError:
        behind = 0

    print(f"HEAD:{head}")
    print(f"BRANCH:{branch}")
    print(f"CURRENT:{cur_date}")
    print(f"LATEST:{lat_date}")
    print(f"BEHIND:{behind}")

    # Log new commits
    if behind > 0:
        _, log_out, _ = run_cmd(["git", "log", "--format=%h %s", "-15", f"HEAD..{ref_target}"], cwd=source_dir)
        if log_out:
            for l in log_out.splitlines():
                if l.strip():
                    print(f"LOG:{l.strip()}")

    # Check local changes
    _, p_status, _ = run_cmd(["git", "status", "--porcelain"], cwd=SHELL_DIR)
    dirty = 1 if p_status.strip() else 0
    print(f"DIRTY:{dirty}")

    safe = 1
    if dirty:
        for line in p_status.splitlines()[:25]:
            if line.strip():
                fpath = re.sub(r"^[ ?MADRCU!]{1,2}\s+", "", line).strip()
                print(f"DIRTYFILE:{fpath}")

        # Check for merge conflict risks against target branch
        if behind > 0:
            stash_commit_code, stash_commit, _ = run_cmd(["git", "stash", "create"], cwd=SHELL_DIR)
            if stash_commit:
                m_code, m_out, _ = run_cmd(["git", "merge-tree", "--write-tree", "--name-only", ref_target, stash_commit], cwd=SHELL_DIR)
                if m_code != 0 and m_out:
                    safe = 0
                    lines = m_out.splitlines()
                    for f in lines[1:15]:
                        if not f.strip():
                            break
                        print(f"RISKFILE:{f.strip()}")

    print(f"STASHSAFE:{safe}")


def install_targets(targets, stash_mode="no"):
    snapshot = None
    try:
        init_caches()
        state = load_state()
        print(f"STEP:Preparing update for {SHELL_RELEASE_NAME}...")

        # Handle uncommitted changes if needed
        stashed = False
        p_status = checked_cmd(["git", "status", "--porcelain"], cwd=SHELL_DIR)
        if p_status and stash_mode == "no":
            raise RuntimeError("Uncommitted changes present. Choose stash to proceed.")

        snapshot = create_snapshot()
        if p_status:
            if stash_mode == "stash" or stash_mode == "overwrite":
                print("STEP:Stashing local customizations...")
                checked_cmd(["git", "stash", "push", "-u", "-m", "pre-update-backup"], cwd=SHELL_DIR)
                stashed = True

        source_dir = RELEASE_REPO if (SHELL_RELEASE_REPO and (RELEASE_REPO / ".git").is_dir()) else SHELL_DIR
        target_branch = SHELL_RELEASE_BRANCH
        print(f"STEP:Pulling latest changes from {target_branch}...")

        if source_dir == RELEASE_REPO:
            checked_cmd(["git", "pull", "--ff-only", "origin", target_branch], cwd=RELEASE_REPO)
            tracked = checked_cmd(["git", "ls-files", "-z"], cwd=RELEASE_REPO)
            for name in tracked.split("\0"):
                if not name or is_protected(name):
                    continue
                src = RELEASE_REPO / name
                dest = SHELL_DIR / name
                dest.parent.mkdir(parents=True, exist_ok=True)
                if src.is_symlink() or dest.is_symlink():
                    dest.unlink(missing_ok=True)
                if src.is_file() and dest.is_file() and filecmp.cmp(src, dest, shallow=False):
                    # Keep the existing extents shared with the pre-update snapshot.
                    shutil.copystat(src, dest, follow_symlinks=False)
                else:
                    shutil.copy2(src, dest, follow_symlinks=False)
        else:
            # SHELL_DIR directly
            checked_cmd(["git", "fetch", "origin", target_branch], cwd=SHELL_DIR)
            # Get list of changed files between HEAD and origin/$branch
            ref = f"origin/{target_branch}"
            _, diff_files, _ = run_cmd(["git", "diff", "--name-only", f"HEAD..{ref}"], cwd=SHELL_DIR)
            for f in diff_files.splitlines():
                f = f.strip()
                if not f or is_protected(f):
                    continue
                # Checkout allowed file
                run_cmd(["git", "checkout", ref, "--", f], cwd=SHELL_DIR)

        if stashed and stash_mode == "stash":
            print("STEP:Restoring local customizations...")
            p_code, _, _ = run_cmd(["git", "stash", "pop"], cwd=SHELL_DIR)
            if p_code != 0:
                print("WARN:Local changes could not be popped cleanly; saved in git stash list.")

        # Validate syntax
        print("STEP:Validating QML components integrity...")
        valid, msg = validate_qml_syntax(SHELL_DIR)
        if not valid:
            print(f"ERROR:Integrity check failed: {msg}")
            rollback(snapshot)
            sys.exit(1)

        # Regenerate settings index if script exists
        gen_script = SHELL_DIR / "scripts" / "gen-settings-index.py"
        if gen_script.exists():
            run_cmd(["python3", str(gen_script)], cwd=SHELL_DIR)

        _, new_head, _ = run_cmd(["git", "rev-parse", "--short", "HEAD"], cwd=SHELL_DIR)
        state["head"] = new_head
        state["last_updated"] = datetime.now().isoformat()
        save_state(state)
        print("STEP:Update applied cleanly.")
        print("DONE")

    except (OSError, RuntimeError, ValueError) as e:
        print(f"ERROR:Update failed: {e}")
        if snapshot is not None:
            rollback(snapshot)
        sys.exit(1)


def main():
    if len(sys.argv) < 2:
        print("Usage: shell_update_engine.py [check|install] [targets...] [stash_mode]")
        sys.exit(1)

    cmd = sys.argv[1]
    if cmd == "check":
        try:
            check_updates()
        except (OSError, RuntimeError) as error:
            print(f"ERROR:Update check failed: {error}")
            sys.exit(1)
    elif cmd == "install":
        targets = sys.argv[2] if len(sys.argv) > 2 else "shell"
        stash_mode = sys.argv[3] if len(sys.argv) > 3 else "no"
        install_targets(targets, stash_mode)
    else:
        print(f"Unknown command: {cmd}")
        sys.exit(1)


if __name__ == "__main__":
    main()
