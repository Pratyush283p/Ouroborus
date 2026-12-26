#!/usr/bin/env python3
"""Prepare and restore a clean empty workspace when editing desktop widgets."""

import json
import subprocess
import sys


def hypr_json(cmd):
    return json.loads(subprocess.check_output(["hyprctl", "-j", cmd], text=True, timeout=3))


def dispatch_lua(expr):
    subprocess.run(["hyprctl", "dispatch", expr], check=True, stdout=subprocess.DEVNULL, timeout=3)


def focus_ws_expr(ws_id):
    return f'hl.dsp.focus({{ workspace = "{ws_id}", on_current_monitor = true }})'


def unused_workspace_id(workspaces, exclude=None):
    used = {int(w.get("id", -1)) for w in workspaces if w.get("id", -1) > 0}
    if exclude is not None:
        used.add(int(exclude))
    candidate = 1
    while candidate in used:
        candidate += 1
    return candidate


def clear_stale_special_focus(monitor_name):
    """Clear Hyprland's lingering activewindow on a closed special workspace over an empty workspace."""
    monitors = hypr_json("monitors")
    mon = find_monitor(monitors, monitor_name)
    if not mon:
        return
    if ((mon.get("specialWorkspace") or {}).get("name") or "").strip():
        return

    aw = hypr_json("activewindow") or {}
    aw_ws = ((aw.get("workspace") or {}).get("name") or "").strip()
    if not aw_ws.startswith("special:"):
        return

    cur_ws = int(((mon.get("activeWorkspace") or {}).get("id")) or 0)
    if cur_ws <= 0:
        return

    workspaces = hypr_json("workspaces")
    hop_ws = unused_workspace_id(workspaces, exclude=cur_ws)
    anim = hypr_json("getoption animations:enabled") or {}
    anim_on = bool(anim.get("bool")) or int(anim.get("int", 0)) == 1

    cmds = []
    if anim_on:
        cmds.append("keyword animations:enabled 0")
    cmds.append(f"dispatch {focus_ws_expr(hop_ws)}")
    cmds.append(f"dispatch {focus_ws_expr(cur_ws)}")
    if anim_on:
        cmds.append("keyword animations:enabled 1")

    subprocess.run(["hyprctl", "--batch", " ; ".join(cmds)], check=True, stdout=subprocess.DEVNULL, timeout=3)


def find_monitor(monitors, name):
    if name:
        for m in monitors:
            if m.get("name") == name:
                return m
    for m in monitors:
        if m.get("focused"):
            return m
    return monitors[0] if monitors else None


def enter(monitor_name):
    monitors = hypr_json("monitors")
    workspaces = hypr_json("workspaces")
    clients = hypr_json("clients")
    mon = find_monitor(monitors, monitor_name)
    if not mon:
        print("null")
        return

    mon_name = mon.get("name", "")
    prev_special = ((mon.get("specialWorkspace") or {}).get("name") or "").strip()
    if not prev_special.startswith("special:") or not any(
        (c.get("workspace") or {}).get("name") == prev_special and c.get("mapped") and not c.get("hidden")
        for c in clients
    ):
        prev_special = ""

    prev_ws = int(((mon.get("activeWorkspace") or {}).get("id")) or 1)
    ws_windows = {int(w.get("id", -1)): int(w.get("windows", 0)) for w in workspaces if w.get("id", -1) > 0}
    occupied = ws_windows.get(prev_ws, 0) > 0

    temp_ws = prev_ws
    if occupied:
        temp_ws = unused_workspace_id(workspaces)
        dispatch_lua(focus_ws_expr(temp_ws))

    if prev_special:
        trimmed = prev_special[len("special:"):]
        dispatch_lua(f'hl.dsp.workspace.toggle_special({json.dumps(trimmed)})')

    clear_stale_special_focus(mon_name)

    if occupied:
        print(json.dumps({
            "monitor": mon_name,
            "prevWsId": prev_ws,
            "tempWsId": temp_ws,
        }))
    else:
        print("null")


def exit_restore(payload):
    ret = json.loads(payload) if payload else None
    if not isinstance(ret, dict):
        return
    monitors = hypr_json("monitors")
    mon = find_monitor(monitors, ret.get("monitor", ""))
    if not mon:
        return

    current_ws = int(((mon.get("activeWorkspace") or {}).get("id")) or -1)
    prev_ws = int(ret.get("prevWsId") or -1)
    temp_ws = int(ret.get("tempWsId") or -1)
    if prev_ws > 0 and temp_ws != prev_ws and current_ws == temp_ws:
        dispatch_lua(focus_ws_expr(prev_ws))


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else ""
    arg = sys.argv[2] if len(sys.argv) > 2 else ""
    if mode == "--enter":
        enter(arg)
    elif mode == "--exit":
        exit_restore(arg)
    elif mode == "--clear-special":
        clear_stale_special_focus(arg)
