#!/usr/bin/env python3
"""Stream lightweight per-process CPU, GPU and disk-I/O percentages as JSON."""

import json
import os
import re
import signal
import subprocess
import sys
import time

PAGE_SIZE = os.sysconf("SC_PAGE_SIZE")


def read_cpu_total():
    with open("/proc/stat", encoding="ascii") as proc_stat:
        fields = proc_stat.readline().split()[1:]
    return sum(int(value) for value in fields)


def read_memory_total():
    try:
        with open("/proc/meminfo", encoding="ascii") as meminfo:
            for line in meminfo:
                if line.startswith("MemTotal:"):
                    return int(line.split()[1]) * 1024
    except (FileNotFoundError, ValueError):
        pass
    return 1


MEMORY_TOTAL = read_memory_total()

BASE_PROCESS_PREFIXES = (
    "kworker", "ksoftirqd", "migration", "rcu", "watchdog", "cpuhp", "kcompactd", "kswapd", "jbd2", "irq/",
    "systemd", "dbus-broker", "dbus-daemon", "pipewire", "wireplumber", "xdg-desktop-portal", "xdg-document-portal",
    "xdg-permission-store", "polkitd", "polkit-gnome", "gpg-agent", "ssh-agent", "gnome-keyring", "quickshell",
    "hyprland", "hypridle", "hyprpaper", "swayidle", "swayosd-server", "waybar",
)


def read_network_usage():
    try:
        output = subprocess.run(
            ["ss", "-tinpH"],
            capture_output=True,
            text=True,
            timeout=1.2,
            check=False,
        ).stdout
    except (FileNotFoundError, subprocess.TimeoutExpired):
        return {}

    usage = {}
    current_pid = None
    for line in output.splitlines():
        if line and not line[0].isspace():
            match = re.search(r"pid=(\d+)", line)
            current_pid = int(match.group(1)) if match else None
        if current_pid is None:
            continue
        for key, value in re.findall(r"\b(bytes_sent|bytes_received):(\d+)", line):
            usage[current_pid] = usage.get(current_pid, 0) + int(value)
    return usage


def read_gpu_usage():
    try:
        output = subprocess.run(
            ["nvidia-smi", "pmon", "-c", "1", "-s", "u"],
            capture_output=True,
            text=True,
            timeout=1.2,
            check=False,
        ).stdout
    except (FileNotFoundError, subprocess.TimeoutExpired):
        return {}

    usage = {}
    for line in output.splitlines():
        fields = line.split()
        if len(fields) < 3 or fields[0].startswith("#") or not fields[1].isdigit():
            continue
        try:
            sm = float(fields[3]) if len(fields) > 3 and fields[3] != "-" else None
        except ValueError:
            sm = None
        if sm is not None:
            pid = int(fields[1])
            usage[pid] = max(usage.get(pid, 0.0), sm)
    return usage


def read_process(pid, cmd_cache):
    try:
        with open(f"/proc/{pid}/stat", encoding="utf-8") as stat_file:
            stat = stat_file.read()
        end = stat.rfind(")")
        name = stat[stat.find("(") + 1 : end]
        fields = stat[end + 2 :].split()
        parent_pid = int(fields[1])
        cpu_ticks = int(fields[11]) + int(fields[12])
        start_time = int(fields[19])

        # /proc/<pid>/io is only readable for our own processes, so a process
        # we can see but cannot account I/O for still belongs in the list
        io = {}
        try:
            with open(f"/proc/{pid}/io", encoding="ascii") as io_file:
                for line in io_file:
                    key, value = line.split(":", 1)
                    if key in ("read_bytes", "write_bytes"):
                        io[key] = int(value)
        except (OSError, ValueError):
            pass

        cache_key = (pid, start_time)
        cached_meta = cmd_cache.get(cache_key)
        if cached_meta is None:
            with open(f"/proc/{pid}/cmdline", "rb") as cmdline_file:
                args = [part.decode(errors="replace") for part in cmdline_file.read().split(b"\0") if part]
            cached_cmd = " ".join(args) if args else name
            try:
                exe_name = os.path.basename(os.readlink(f"/proc/{pid}/exe"))
            except OSError:
                exe_name = name
            unit = user_unit_for(pid) or ""
            cached_meta = (cached_cmd, exe_name, unit)
            cmd_cache[cache_key] = cached_meta
        else:
            cached_cmd, exe_name, unit = cached_meta

        with open(f"/proc/{pid}/statm", encoding="ascii") as statm_file:
            rss_bytes = int(statm_file.read().split()[1]) * PAGE_SIZE
        uid = process_uid(pid)
        return {
            "pid": pid,
            "ppid": parent_pid,
            "name": name,
            "exe": exe_name,
            "app_unit": unit,
            "command": cached_cmd,
            "uid": uid,
            "cpu_ticks": cpu_ticks,
            "start_time": start_time,
            "io_bytes": io.get("read_bytes", 0) + io.get("write_bytes", 0),
            "rss_bytes": rss_bytes,
        }
    except (FileNotFoundError, PermissionError, ProcessLookupError, ValueError, IndexError):
        return None


def snapshot(previous, previous_total, cpu_count, previous_time, cmd_cache, tick, cached_gpu, net_state):
    total = read_cpu_total()
    now = time.monotonic()
    elapsed = max(0.001, now - previous_time) if previous_time is not None else 1

    # Refresh socket stats every 2 ticks (~4s) and nvidia-smi every 3 ticks (~6s) to cut idle subprocess overhead
    if tick % 2 == 0 or net_state["last_time"] is None:
        network_usage = read_network_usage()
        net_elapsed = max(0.001, now - net_state["last_time"]) if net_state["last_time"] is not None else elapsed
        prev_net = net_state["bytes"]
        rates = {}
        for pid, total_bytes in network_usage.items():
            rates[pid] = max(0, total_bytes - prev_net.get(pid, total_bytes)) / net_elapsed
        net_state["bytes"] = network_usage
        net_state["rates"] = rates
        net_state["last_time"] = now

    if tick % 3 == 0 or cached_gpu is None:
        cached_gpu = read_gpu_usage()

    delta_total = max(1, total - previous_total) if previous_total is not None else 1
    rows = []
    next_previous = {}
    alive_keys = set()
    total_io = 0

    for entry in os.scandir("/proc"):
        if not entry.name.isdigit():
            continue
        pid = int(entry.name)
        if pid <= 1 or pid == os.getpid():
            continue
        proc = read_process(pid, cmd_cache)
        if proc is None:
            continue

        name = proc["name"].casefold()
        if proc["uid"] != os.getuid() or name.startswith(BASE_PROCESS_PREFIXES):
            continue

        key = (pid, proc["start_time"])
        alive_keys.add(key)
        old = previous.get(key)
        delta_cpu = max(0, proc["cpu_ticks"] - old[0]) if old else 0
        delta_io = max(0, proc["io_bytes"] - old[1]) if old else 0
        next_previous[key] = (proc["cpu_ticks"], proc["io_bytes"])
        total_io += delta_io
        proc["cpu"] = delta_cpu / delta_total * cpu_count * 100
        proc["disk_bytes"] = delta_io
        proc["disk_rate"] = delta_io / elapsed
        proc["memory"] = proc.pop("rss_bytes") / MEMORY_TOTAL * 100
        proc["network"] = net_state["rates"].get(pid, 0.0)
        rows.append(proc)

    for stale_key in list(cmd_cache.keys()):
        if stale_key not in alive_keys:
            del cmd_cache[stale_key]

    for proc in rows:
        proc["gpu"] = cached_gpu.get(proc["pid"])
        proc["disk"] = proc["disk_bytes"] / total_io * 100 if total_io else 0
        for key in ("cpu_ticks", "io_bytes", "disk_bytes", "uid"):
            del proc[key]
    rows.sort(key=lambda proc: (proc["cpu"], proc["network"]), reverse=True)
    return rows[:1000], next_previous, total, now, cached_gpu


def process_start_time(pid):
    with open(f"/proc/{pid}/stat", encoding="ascii") as stat_file:
        stat = stat_file.read()
    fields = stat[stat.rfind(")") + 2 :].split()
    return int(fields[19])


def process_uid(pid):
    with open(f"/proc/{pid}/status", encoding="ascii") as status_file:
        for line in status_file:
            if line.startswith("Uid:"):
                return int(line.split()[1])
    return -1


def user_unit_for(pid):
    try:
        with open(f"/proc/{pid}/cgroup", encoding="ascii") as cgroup_file:
            paths = [line.partition("::")[2].strip() for line in cgroup_file if "::" in line]
    except OSError:
        return None

    user_prefix = f"/user.slice/user-{os.getuid()}.slice/user@{os.getuid()}.service/"
    for path in paths:
        if not path.startswith(user_prefix):
            continue
        units = [
            part
            for part in path[len(user_prefix) :].split("/")
            if part.startswith("app-") and part.endswith((".service", ".scope"))
        ]
        if units:
            # The innermost scope usually represents one desktop-launched app.
            return units[-1]
    return None


def process_parents():
    parents = {}
    for entry in os.scandir("/proc"):
        if not entry.name.isdigit():
            continue
        try:
            with open(f"/proc/{entry.name}/stat", encoding="ascii") as stat_file:
                stat = stat_file.read()
            fields = stat[stat.rfind(")") + 2 :].split()
            parents[int(entry.name)] = int(fields[1])
        except (OSError, ValueError, IndexError):
            continue
    return parents


def descendants_of(root_pid):
    parents = process_parents()
    descendants = {root_pid}
    changed = True
    while changed:
        changed = False
        for pid, parent in parents.items():
            if parent in descendants and pid not in descendants:
                try:
                    if process_uid(pid) != os.getuid():
                        continue
                except OSError:
                    continue
                descendants.add(pid)
                changed = True
    return descendants


def is_ancestor_of_current(pid):
    current = os.getpid()
    parents = process_parents()
    while current > 1:
        if current == pid:
            return True
        current = parents.get(current, 1)
    return False


def process_name(pid):
    try:
        with open(f"/proc/{pid}/comm", encoding="utf-8") as comm_file:
            return comm_file.read().strip().lower()
    except OSError:
        return ""


def is_session_process(name):
    return name.casefold().startswith(BASE_PROCESS_PREFIXES)


def app_root(pid):
    parents = process_parents()
    terminal_names = {"bash", "zsh", "fish", "sh", "foot", "kitty", "wezterm", "konsole", "gnome-terminal"}
    current = pid
    seen = {current}
    while True:
        parent = parents.get(current, 1)
        if parent <= 1 or parent in seen:
            break
        try:
            name = process_name(parent)
            if process_uid(parent) != os.getuid() or is_session_process(name) or name in terminal_names:
                break
        except OSError:
            break
        current = parent
        seen.add(current)
    return current


def stop_process(pid, expected_start):
    if pid <= 1 or pid == os.getpid():
        return 2, "Refusing to stop a protected process."
    try:
        if process_uid(pid) != os.getuid():
            return 2, "Only processes owned by the current user can be stopped."
        if process_start_time(pid) != expected_start:
            return 2, "That process has already exited or its PID has been reused. Refresh and select it again."
        if is_ancestor_of_current(pid) or is_session_process(process_name(pid)):
            return 2, "That process is part of the desktop session and is protected."
    except (FileNotFoundError, ProcessLookupError, PermissionError, ValueError, IndexError):
        return 2, "That process has already exited."

    pid = app_root(pid)
    try:
        expected_start = process_start_time(pid)
    except (FileNotFoundError, ProcessLookupError, PermissionError, ValueError, IndexError):
        return 2, "That app has already exited."

    unit = user_unit_for(pid)
    if unit:
        try:
            result = subprocess.run(
                ["systemctl", "--user", "stop", unit],
                capture_output=True,
                text=True,
                timeout=5,
                check=False,
            )
            if result.returncode == 0:
                return 0, f"Stopped user service {unit}. It will stay stopped until started again."
        except (FileNotFoundError, subprocess.TimeoutExpired):
            pass

    pids = descendants_of(pid)
    ordered = sorted(pids, reverse=True)
    for target in ordered:
        try:
            os.kill(target, signal.SIGTERM)
        except (ProcessLookupError, PermissionError):
            pass

    deadline = time.monotonic() + 1.25
    while time.monotonic() < deadline:
        alive = []
        for target in pids:
            try:
                os.kill(target, 0)
                alive.append(target)
            except (ProcessLookupError, PermissionError):
                pass
        if not alive:
            return 0, "Stopped the process and its child processes."
        time.sleep(0.05)

    for target in pids:
        try:
            os.kill(target, signal.SIGKILL)
        except (ProcessLookupError, PermissionError):
            pass
    return 0, "Force-stopped the process and its child processes after they did not exit."


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "--stop":
        try:
            code, message = stop_process(int(sys.argv[2]), int(sys.argv[3]))
        except ValueError:
            code, message = 2, "Invalid process identifier."
        print(message, flush=True)
        raise SystemExit(code)
    if len(sys.argv) == 3 and sys.argv[1] == "--stop-many":
        try:
            targets = json.loads(sys.argv[2])
            if not isinstance(targets, list) or not targets:
                raise ValueError
            results = []
            seen = set()
            for target in targets:
                if not isinstance(target, dict):
                    continue
                pid = int(target.get("pid", -1))
                start_time = int(target.get("start_time", -1))
                if pid <= 1 or pid in seen:
                    continue
                seen.add(pid)
                results.append(stop_process(pid, start_time))
            if not results:
                raise ValueError
            code = 0 if any(result_code == 0 for result_code, _ in results) else 2
            message = "Stopped the app." if code == 0 else "; ".join(text for _, text in results)
        except (TypeError, ValueError, json.JSONDecodeError):
            code, message = 2, "Invalid app selection. Refresh and select the app again."
        print(message, flush=True)
        raise SystemExit(code)

    previous = {}
    previous_total = None
    previous_time = None
    cmd_cache = {}
    cached_gpu = None
    net_state = {"bytes": {}, "rates": {}, "last_time": None}
    cpu_count = os.cpu_count() or 1
    tick = 0
    try:
        while True:
            rows, previous, previous_total, previous_time, cached_gpu = snapshot(
                previous, previous_total, cpu_count, previous_time, cmd_cache, tick, cached_gpu, net_state
            )
            print(json.dumps(rows, ensure_ascii=False), flush=True)
            tick += 1
            time.sleep(2)
    except (BrokenPipeError, KeyboardInterrupt):
        pass


if __name__ == "__main__":
    main()
