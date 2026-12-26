#!/usr/bin/env python3
"""Remote Access backend (Tailscale + Sunshine NVENC + Unattended SmartLife boot/headless guard)."""

from __future__ import annotations

import argparse
import base64
import concurrent.futures
import json
import os
import pwd
import shutil
import socket
import ssl
import subprocess
import sys
import time
import urllib.error
import urllib.request

HOME = os.path.expanduser("~")
STATE_DIR = os.path.join(HOME, ".local", "state", "caelestia")
STATE_FILE = os.path.join(STATE_DIR, "remote-access.json")
MOBILE_RCLONE_CONF = os.path.join(STATE_DIR, "mobile-rclone.conf")
MOBILE_MOUNT_DIR = os.path.join(HOME, "MobileDrive")
TAILDROP_DIR = os.path.join(HOME, "Downloads", "Taildrop")
GTK_BOOKMARKS = os.path.join(HOME, ".config", "gtk-3.0", "bookmarks")
MOBILE_UNIT = "ouroborus-mobile-drive"
MOBILE_WATCH_UNIT = "ouroborus-mobile-watch.service"
MOBILE_WATCH_UNIT_PATH = os.path.join(HOME, ".config", "systemd", "user", MOBILE_WATCH_UNIT)
BOOT_LOCK_FLAG = os.path.join(STATE_DIR, "remote-boot-lock.flag")
AUTOLOGIN_CONF = "/etc/sddm.conf.d/20-ouroborus-autologin.conf"
SUNSHINE_UNIT = "app-dev.lizardbyte.app.Sunshine.service"
SUNSHINE_BASE = "https://127.0.0.1:47990"


def load_state() -> dict:
    defaults = {
        "credsUser": "ouroborus",
        "credsPass": "ouroborus",
        "bootLock": True,
        "headlessFallback": True,
        "prevIdleMode": None,
        "mobileHost": "",
        "mobileProto": "webdav",
        "mobilePort": 8080,
        "mobileUser": "",
        "mobilePass": "",
        "mobileAutoMount": True,
    }
    try:
        with open(STATE_FILE, encoding="utf-8") as f:
            data = json.load(f)
        if isinstance(data, dict):
            defaults.update(data)
    except OSError:
        pass
    return defaults


def save_state(data: dict) -> None:
    os.makedirs(STATE_DIR, exist_ok=True)
    with open(STATE_FILE, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2)
    try:
        os.chmod(STATE_FILE, 0o600)
    except OSError:
        pass


def sync_bootlock_flag(enabled: bool) -> None:
    os.makedirs(STATE_DIR, exist_ok=True)
    if enabled:
        with open(BOOT_LOCK_FLAG, "w", encoding="utf-8") as f:
            f.write("1\n")
    elif os.path.exists(BOOT_LOCK_FLAG):
        os.unlink(BOOT_LOCK_FLAG)


def run_cmd(cmd: list[str], timeout: float = 5.0) -> tuple[int, str, str]:
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return res.returncode, res.stdout, res.stderr
    except Exception as exc:
        return 1, "", str(exc)


def sunshine_request(path: str, method: str = "GET", body: dict | None = None) -> tuple[bool, dict | str]:
    state = load_state()
    user = state.get("credsUser") or "ouroborus"
    pwd_str = state.get("credsPass") or "ouroborus"
    token = base64.b64encode(f"{user}:{pwd_str}".encode()).decode("ascii")
    headers = {"Authorization": f"Basic {token}"}
    data_bytes = None
    if body is not None:
        headers["Content-Type"] = "application/json"
        data_bytes = json.dumps(body).encode("utf-8")

    req = urllib.request.Request(f"{SUNSHINE_BASE}{path}", data=data_bytes, headers=headers, method=method)
    ctx = ssl._create_unverified_context()
    try:
        with urllib.request.urlopen(req, context=ctx, timeout=2.5) as resp:
            raw = resp.read().decode("utf-8", errors="replace")
            try:
                return True, json.loads(raw)
            except json.JSONDecodeError:
                return True, raw
    except urllib.error.HTTPError as exc:
        raw = exc.read().decode("utf-8", errors="replace")
        try:
            return False, json.loads(raw)
        except Exception:
            return False, raw or f"HTTP {exc.code}"
    except Exception as exc:
        return False, str(exc)


def make_qr_data_uri(url: str) -> str:
    if not url or not shutil.which("qrencode"):
        return ""
    try:
        res = subprocess.run(
            ["qrencode", "-t", "PNG", "-s", "6", "-m", "2", "-o", "-", url],
            capture_output=True,
            timeout=3.0,
        )
        if res.returncode == 0 and res.stdout:
            return "data:image/png;base64," + base64.b64encode(res.stdout).decode("ascii")
    except Exception:
        pass
    return ""


def get_monitors() -> list[dict]:
    rc, out, _ = run_cmd(["hyprctl", "monitors", "-j"], timeout=2.5)
    if rc != 0 or not out.strip():
        return []
    try:
        mons = json.loads(out)
        return mons if isinstance(mons, list) else []
    except json.JSONDecodeError:
        return []


def status() -> dict:
    st = load_state()
    if not os.path.exists(BOOT_LOCK_FLAG) and st.get("bootLock"):
        sync_bootlock_flag(True)

    # Tailscale status
    _, ts_svc_out, _ = run_cmd(["systemctl", "is-active", "tailscaled"], timeout=2.0)
    ts_service_active = ts_svc_out.strip() == "active"

    rc_ts, ts_out, _ = run_cmd(["tailscale", "status", "--json"], timeout=3.0)
    ts_json = {}
    if rc_ts == 0 and ts_out.strip():
        try:
            ts_json = json.loads(ts_out)
        except json.JSONDecodeError:
            ts_json = {}

    self_node = ts_json.get("Self") or {}
    backend_state = ts_json.get("BackendState") or ("Stopped" if not ts_service_active else "Unknown")
    ts_ips = ts_json.get("TailscaleIPs") or self_node.get("TailscaleIPs") or []
    ts_ipv4 = next((ip for ip in ts_ips if ":" not in ip), ts_ips[0] if ts_ips else "")
    magic_dns = (self_node.get("DNSName") or "").rstrip(".")
    host_name = self_node.get("HostName") or os.uname().nodename
    auth_url = ts_json.get("AuthURL") or ""
    qr_uri = make_qr_data_uri(auth_url) if auth_url else ""

    peers = []
    for p in (ts_json.get("Peer") or {}).values():
        p_ips = p.get("TailscaleIPs") or []
        peers.append({
            "name": (p.get("DNSName") or p.get("HostName") or "peer").rstrip(".").split(".")[0],
            "os": p.get("OS") or "",
            "ip": next((ip for ip in p_ips if ":" not in ip), p_ips[0] if p_ips else ""),
            "online": bool(p.get("Online")),
        })

    # Sunshine status
    _, sun_out, _ = run_cmd(["systemctl", "--user", "is-active", SUNSHINE_UNIT], timeout=2.0)
    sunshine_active = sun_out.strip() == "active"
    _, sun_en_out, _ = run_cmd(["systemctl", "--user", "is-enabled", SUNSHINE_UNIT], timeout=2.0)
    sunshine_enabled = sun_en_out.strip() == "enabled"

    paired_clients = []
    pending_pairings = []
    api_reachable = False
    if sunshine_active:
        ok_c, resp_c = sunshine_request("/api/clients/list")
        if ok_c and isinstance(resp_c, dict):
            api_reachable = True
            paired_clients = resp_c.get("named_certs") or []
        ok_p, resp_p = sunshine_request("/api/pin")
        if ok_p and isinstance(resp_p, dict):
            pending_pairings = resp_p.get("pairings") or []

    monitors = []
    headless_active = False
    for m in get_monitors():
        name = m.get("name") or ""
        if name.startswith("HEADLESS"):
            headless_active = True
        monitors.append({
            "name": name,
            "width": m.get("width", 0),
            "height": m.get("height", 0),
            "refreshRate": round(float(m.get("refreshRate") or 60)),
            "disabled": bool(m.get("disabled")),
            "isHeadless": name.startswith("HEADLESS"),
        })

    autologin_enabled = os.path.isfile(AUTOLOGIN_CONF)
    bootlock_enabled = os.path.exists(BOOT_LOCK_FLAG)

    return {
        "ok": True,
        "tailscale": {
            "serviceActive": ts_service_active,
            "backendState": backend_state,
            "ip": ts_ipv4,
            "magicDns": magic_dns,
            "hostName": host_name,
            "authUrl": auth_url,
            "qrDataUri": qr_uri,
            "peers": peers,
        },
        "sunshine": {
            "active": sunshine_active,
            "enabled": sunshine_enabled,
            "apiReachable": api_reachable,
            "encoder": "RTX 4070 NVENC (AV1 / HEVC / H.264)",
            "webUiUrl": "https://localhost:47990",
            "credsUser": st.get("credsUser", "ouroborus"),
            "pairedClients": paired_clients,
            "pendingPairings": pending_pairings,
        },
        "boot": {
            "autoLoginEnabled": autologin_enabled,
            "bootLockEnabled": bootlock_enabled,
            "headlessFallbackEnabled": bool(st.get("headlessFallback", True)),
            "headlessActive": headless_active,
            "monitors": monitors,
        },
        "mobile": {
            "mounted": is_mobile_mounted(),
            "mountDir": MOBILE_MOUNT_DIR,
            "taildropDir": TAILDROP_DIR,
            "host": st.get("mobileHost", ""),
            "proto": st.get("mobileProto", "webdav"),
            "port": int(st.get("mobilePort") or 8080),
            "user": st.get("mobileUser", ""),
            "autoMount": bool(st.get("mobileAutoMount", True)),
            "watchActive": os.path.exists(MOBILE_WATCH_UNIT_PATH) and run_cmd(["systemctl", "--user", "is-active", MOBILE_WATCH_UNIT], timeout=2.0)[1].strip() == "active",
        },
    }


def tailscale_up() -> dict:
    rc, out, err = run_cmd(["tailscale", "up", "--json", "--timeout", "3s"], timeout=6.0)
    data = {}
    for line in (out + "\n" + err).splitlines():
        s = line.strip()
        if s.startswith("{"):
            try:
                data = json.loads(s)
            except json.JSONDecodeError:
                pass
    if not data:
        # Collect tail chunk if pretty-printed JSON
        m_start = out.find("{")
        m_end = out.rfind("}")
        if m_start >= 0 and m_end > m_start:
            try:
                data = json.loads(out[m_start : m_end + 1])
            except json.JSONDecodeError:
                pass

    auth_url = data.get("AuthURL") or ""
    qr_uri = data.get("QR") or make_qr_data_uri(auth_url)
    return {
        "ok": True,
        "backendState": data.get("BackendState") or "",
        "authUrl": auth_url,
        "qrDataUri": qr_uri,
    }


def tailscale_down() -> dict:
    rc, out, err = run_cmd(["tailscale", "down"], timeout=5.0)
    if rc != 0:
        raise RuntimeError(err.strip() or out.strip() or "tailscale down failed")
    return {"ok": True}


def sunshine_ctl(action: str) -> dict:
    if action == "start":
        cmd = ["systemctl", "--user", "enable", "--now", SUNSHINE_UNIT]
    elif action == "stop":
        cmd = ["systemctl", "--user", "stop", SUNSHINE_UNIT]
    elif action == "restart":
        cmd = ["systemctl", "--user", "restart", SUNSHINE_UNIT]
    else:
        raise RuntimeError(f"Unsupported sunshine action: {action}")
    rc, out, err = run_cmd(cmd, timeout=15.0)
    if rc != 0:
        raise RuntimeError(err.strip() or out.strip() or f"sunshine {action} failed")
    return {"ok": True}


def pair_client(payload_json: str) -> dict:
    req = json.loads(payload_json)
    pin = str(req.get("pin") or "").strip()
    name = str(req.get("name") or "").strip() or "Remote Device"
    pairing_id = str(req.get("pairing_id") or "").strip()

    if not pin.isdigit() or len(pin) != 4:
        raise RuntimeError("Enter the 4-digit PIN displayed in Moonlight.")

    if not pairing_id:
        ok_p, resp_p = sunshine_request("/api/pin")
        if ok_p and isinstance(resp_p, dict):
            pairings = resp_p.get("pairings") or []
            if len(pairings) == 1:
                pairing_id = pairings[0].get("id") or ""
            elif len(pairings) > 1:
                raise RuntimeError("Multiple devices waiting to pair — select one first.")

    if not pairing_id:
        raise RuntimeError("No pending Moonlight pairing request. Connect from Moonlight first so it shows a PIN.")

    ok, resp = sunshine_request("/api/pin", method="POST", body={"pairing_id": pairing_id, "pin": pin, "name": name})
    if not ok or (isinstance(resp, dict) and not resp.get("status")):
        msg = resp.get("error") if isinstance(resp, dict) else str(resp)
        raise RuntimeError(msg or "PIN rejected by Sunshine.")
    return {"ok": True}


def unpair_client(payload_json: str) -> dict:
    req = json.loads(payload_json)
    uuid = str(req.get("uuid") or "").strip()
    if not uuid:
        raise RuntimeError("Missing device UUID.")
    ok, resp = sunshine_request("/api/clients/unpair", method="POST", body={"uuid": uuid})
    if not ok or (isinstance(resp, dict) and resp.get("status") is False):
        msg = resp.get("error") if isinstance(resp, dict) else str(resp)
        raise RuntimeError(msg or "Could not unpair device.")
    return {"ok": True}


def set_creds(payload_json: str) -> dict:
    req = json.loads(payload_json)
    user = str(req.get("user") or "").strip()
    pwd_str = str(req.get("password") or "")
    if not user or len(pwd_str) < 4:
        raise RuntimeError("Username and password (at least 4 chars) are required.")
    rc, out, err = run_cmd(["sunshine", "--creds", user, pwd_str], timeout=5.0)
    if rc != 0:
        raise RuntimeError(err.strip() or out.strip() or "Failed to update Sunshine credentials.")
    st = load_state()
    st["credsUser"] = user
    st["credsPass"] = pwd_str
    save_state(st)
    sunshine_ctl("restart")
    return {"ok": True}


def create_headless(mode: str = "1920x1080@100") -> dict:
    mons = get_monitors()
    if not any((m.get("name") or "").startswith("HEADLESS") for m in mons):
        rc, out, err = run_cmd(["hyprctl", "output", "create", "headless", "HEADLESS-1"], timeout=3.0)
        if rc != 0:
            raise RuntimeError(err.strip() or out.strip() or "Could not create HEADLESS-1 output.")
        time.sleep(0.15)
    run_cmd(["hyprctl", "keyword", "monitor", f"HEADLESS-1,{mode},auto,1"], timeout=3.0)
    return {"ok": True}


def remove_headless() -> dict:
    mons = get_monitors()
    real_active = [m for m in mons if not (m.get("name") or "").startswith("HEADLESS") and not m.get("disabled")]
    if not real_active:
        raise RuntimeError("Cannot remove HEADLESS-1 while no physical monitor is active.")
    for m in mons:
        name = m.get("name") or ""
        if name.startswith("HEADLESS"):
            run_cmd(["hyprctl", "output", "remove", name], timeout=3.0)
    return {"ok": True}


def set_autologin(enabled_str: str, target_user: str = "") -> dict:
    if os.geteuid() != 0:
        raise RuntimeError("Root privileges required to update SDDM autologin.")
    enable = enabled_str.lower() in ("on", "true", "1", "yes")
    if enable:
        user = target_user.strip() or os.environ.get("PKEXEC_UID")
        if user and user.isdigit():
            user = pwd.getpwuid(int(user)).pw_name
        if not user or user == "root":
            user = os.environ.get("SUDO_USER") or "pratyush283p"
        os.makedirs(os.path.dirname(AUTOLOGIN_CONF), exist_ok=True)
        with open(AUTOLOGIN_CONF, "w", encoding="utf-8") as f:
            f.write(f"[Autologin]\nUser={user}\nSession=hyprland-uwsm\nRelogin=false\n")
        run_cmd(["systemctl", "enable", "tailscaled"], timeout=5.0)
    else:
        if os.path.exists(AUTOLOGIN_CONF):
            os.unlink(AUTOLOGIN_CONF)
    return {"ok": True, "autoLoginEnabled": enable}


def set_bootlock(enabled_str: str) -> dict:
    enable = enabled_str.lower() in ("on", "true", "1", "yes")
    st = load_state()
    st["bootLock"] = enable
    save_state(st)
    sync_bootlock_flag(enable)
    return {"ok": True, "bootLockEnabled": enable}


def set_headless_fallback(enabled_str: str) -> dict:
    enable = enabled_str.lower() in ("on", "true", "1", "yes")
    st = load_state()
    st["headlessFallback"] = enable
    save_state(st)
    return {"ok": True, "headlessFallbackEnabled": enable}


def on_session_start() -> dict:
    """Run at Hyprland start: ensure a display exists if monitor is off, then lock if enabled."""
    st = load_state()
    if st.get("headlessFallback", True):
        time.sleep(1.2)
        mons = get_monitors()
        active_mons = [m for m in mons if not m.get("disabled")]
        if not active_mons:
            create_headless("1920x1080@100")

    if os.path.exists(BOOT_LOCK_FLAG) or st.get("bootLock"):
        for _ in range(30):
            rc, out, _ = run_cmd(["qs", "ipc", "-c", "caelestia", "show"], timeout=2.0)
            if rc == 0 and "target lock" in out:
                run_cmd(["qs", "ipc", "-c", "caelestia", "call", "lock", "lock"], timeout=2.0)
                break
            time.sleep(0.5)
    return {"ok": True}


def stream_prep(mode: str = "desktop") -> dict:
    """Sunshine prep-cmd hook: ensure display active, wake DPMS, inhibit idle sleep."""
    st = load_state()
    mons = get_monitors()
    active_mons = [m for m in mons if not m.get("disabled")]
    if not active_mons:
        create_headless("1280x720@60" if mode == "mobile" else "1920x1080@100")
    elif mode == "mobile":
        create_headless("1280x720@60")

    run_cmd(["hyprctl", "dispatch", "hl.dsp.dpms({ action = 'on' })"], timeout=2.0)
    rc_m, m_out, _ = run_cmd(["qs", "ipc", "-c", "caelestia", "call", "idleInhibitor", "getMode"], timeout=2.0)
    if rc_m == 0 and m_out.strip().isdigit():
        prev_mode = int(m_out.strip())
        st["prevIdleMode"] = prev_mode
        save_state(st)
        if prev_mode == 0:
            run_cmd(["qs", "ipc", "-c", "caelestia", "call", "idleInhibitor", "setMode", "1"], timeout=2.0)
    return {"ok": True}


def stream_undo() -> dict:
    """Sunshine undo-cmd hook: restore idle mode and drop temporary headless output if real monitor is active."""
    st = load_state()
    prev_mode = st.get("prevIdleMode")
    if prev_mode is not None:
        run_cmd(["qs", "ipc", "-c", "caelestia", "call", "idleInhibitor", "setMode", str(prev_mode)], timeout=2.0)
        st["prevIdleMode"] = None
        save_state(st)

    mons = get_monitors()
    real_active = [m for m in mons if not (m.get("name") or "").startswith("HEADLESS") and not m.get("disabled")]
    if real_active:
        for m in mons:
            if (m.get("name") or "").startswith("HEADLESS"):
                run_cmd(["hyprctl", "output", "remove", m["name"]], timeout=2.0)
    return {"ok": True}


def is_mobile_mounted() -> bool:
    rc, _, _ = run_cmd(["findmnt", "-n", MOBILE_MOUNT_DIR], timeout=2.0)
    return rc == 0 or os.path.ismount(MOBILE_MOUNT_DIR)


def update_gtk_bookmark(add: bool) -> None:
    uri = f"file://{MOBILE_MOUNT_DIR}"
    entry = f"{uri} MobileDrive (Phone/USB)\n"
    try:
        os.makedirs(os.path.dirname(GTK_BOOKMARKS), exist_ok=True)
        lines: list[str] = []
        if os.path.exists(GTK_BOOKMARKS):
            with open(GTK_BOOKMARKS, encoding="utf-8", errors="replace") as f:
                lines = [ln for ln in f.readlines() if not ln.startswith(uri + " ") and ln.strip() != uri]
        if add:
            lines.append(entry)
        with open(GTK_BOOKMARKS, "w", encoding="utf-8") as f:
            f.writelines(lines)
    except OSError:
        pass


def probe_mobile_ports(host: str) -> dict:
    host = host.strip()
    if not host:
        raise RuntimeError("Select a Tailscale device or enter its IP first.")
    candidates = [
        (8080, "webdav", "WebDAV (MiXplorer / File Server)"),
        (8000, "webdav", "WebDAV Alt"),
        (2222, "sftp", "SFTP (Primitive FTPd / Solid)"),
        (8022, "sftp", "SFTP (Termux SSH)"),
        (2121, "ftp", "FTP (WiFi FTP / MiXplorer)"),
        (445, "smb", "SMB (Owlfiles / File Share)"),
    ]

    def check_port(item: tuple[int, str, str]) -> dict | None:
        port, proto, label = item
        try:
            with socket.create_connection((host, port), timeout=0.6):
                return {"port": port, "proto": proto, "label": label}
        except OSError:
            return None

    detected: list[dict] = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=len(candidates)) as pool:
        for res in pool.map(check_port, candidates):
            if res:
                detected.append(res)
    return {"ok": True, "host": host, "detected": detected}


def unmount_mobile() -> dict:
    if os.path.ismount(MOBILE_MOUNT_DIR) or is_mobile_mounted():
        rc, _, _ = run_cmd(["fusermount3", "-u", MOBILE_MOUNT_DIR], timeout=4.0)
        if rc != 0:
            run_cmd(["umount", "-l", MOBILE_MOUNT_DIR], timeout=4.0)
    run_cmd(["systemctl", "--user", "stop", f"{MOBILE_UNIT}.service"], timeout=4.0)
    return {"ok": True, "mounted": False}


def mount_mobile(payload_json: str) -> dict:
    if not shutil.which("rclone"):
        raise RuntimeError("rclone is not installed.")
    req = json.loads(payload_json)
    host = str(req.get("host") or "").strip()
    proto = str(req.get("proto") or "webdav").strip().lower()
    port = int(req.get("port") or {"webdav": 8080, "sftp": 2222, "ftp": 2121, "smb": 445}.get(proto, 8080))
    user = str(req.get("user") or "").strip()
    password = str(req.get("password") or "")

    if not host:
        raise RuntimeError("Enter or select your phone's Tailscale IP first.")
    if proto not in ("webdav", "sftp", "ftp", "smb"):
        raise RuntimeError(f"Unsupported storage protocol: {proto}")

    st = load_state()
    if password == "" and user == st.get("mobileUser", "") and host == st.get("mobileHost", ""):
        password = st.get("mobilePass", "")
    st["mobileHost"] = host
    st["mobileProto"] = proto
    st["mobilePort"] = port
    st["mobileUser"] = user
    if password:
        st["mobilePass"] = password
    save_state(st)

    unmount_mobile()
    os.makedirs(MOBILE_MOUNT_DIR, exist_ok=True)
    os.makedirs(STATE_DIR, exist_ok=True)

    obscured = ""
    if password:
        rc_o, out_o, _ = run_cmd(["rclone", "obscure", password], timeout=3.0)
        if rc_o == 0:
            obscured = out_o.strip()

    lines = ["[mobile]"]
    if proto == "webdav":
        lines += [f"type = webdav", f"url = http://{host}:{port}", "vendor = other"]
        if user:
            lines.append(f"user = {user}")
        if obscured:
            lines.append(f"pass = {obscured}")
    elif proto == "sftp":
        lines += [f"type = sftp", f"host = {host}", f"port = {port}", f"user = {user or 'android'}"]
        if obscured:
            lines.append(f"pass = {obscured}")
    elif proto == "ftp":
        lines += [f"type = ftp", f"host = {host}", f"port = {port}", f"user = {user or 'anonymous'}"]
        if obscured:
            lines.append(f"pass = {obscured}")
    elif proto == "smb":
        lines += [f"type = smb", f"host = {host}", f"port = {port}"]
        if user:
            lines.append(f"user = {user}")
        if obscured:
            lines.append(f"pass = {obscured}")

    with open(MOBILE_RCLONE_CONF, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    os.chmod(MOBILE_RCLONE_CONF, 0o600)

    # Verify the remote server is reachable before bringing up FUSE
    rc_ls, _, err_ls = run_cmd(
        ["rclone", "--config", MOBILE_RCLONE_CONF, "lsd", "mobile:", "--contimeout", "3s", "--retries", "1"],
        timeout=6.0,
    )
    if rc_ls != 0:
        raise RuntimeError(err_ls.strip().splitlines()[-1] if err_ls.strip() else f"Could not reach {proto.upper()} at {host}:{port}.")

    rc_m, out_m, err_m = run_cmd([
        "systemd-run", "--user",
        f"--unit={MOBILE_UNIT}",
        "--description=Ouroborus Mobile & USB OTG Virtual Cloud Drive",
        "rclone", "--config", MOBILE_RCLONE_CONF,
        "mount", "mobile:", MOBILE_MOUNT_DIR,
        "--vfs-cache-mode", "minimal",
        "--vfs-cache-max-size", "256M",
        "--vfs-cache-max-age", "2m",
        "--dir-cache-time", "3s",
        "--poll-interval", "5s",
    ], timeout=6.0)
    if rc_m != 0:
        raise RuntimeError(err_m.strip() or out_m.strip() or "Failed to start rclone mount service.")

    for _ in range(25):
        if is_mobile_mounted():
            update_gtk_bookmark(True)
            return {"ok": True, "mounted": True, "mountDir": MOBILE_MOUNT_DIR}
        time.sleep(0.15)
    raise RuntimeError("Mount timed out waiting for ~/MobileDrive.")


def receive_taildrop() -> dict:
    os.makedirs(TAILDROP_DIR, exist_ok=True)
    rc, out, err = run_cmd(["tailscale", "file", "get", "--conflict=rename", TAILDROP_DIR], timeout=10.0)
    if rc != 0:
        raise RuntimeError(err.strip() or out.strip() or "Could not fetch Taildrop files.")
    return {"ok": True, "taildropDir": TAILDROP_DIR, "output": out.strip() or "Checked Taildrop inbox."}


def set_mobile_automount(enabled_str: str) -> dict:
    enable = enabled_str.lower() in ("on", "true", "1", "yes")
    st = load_state()
    st["mobileAutoMount"] = enable
    save_state(st)

    os.makedirs(os.path.dirname(MOBILE_WATCH_UNIT_PATH), exist_ok=True)
    script_path = os.path.abspath(__file__)
    unit_text = (
        "[Unit]\n"
        "Description=Ouroborus Phone & USB OTG Auto-Mounter\n"
        "After=graphical-session.target\n\n"
        "[Service]\n"
        f"ExecStart=/usr/bin/python3 -u {script_path} --automount-loop\n"
        "Restart=always\n"
        "RestartSec=5s\n\n"
        "[Install]\n"
        "WantedBy=graphical-session.target\n"
    )
    with open(MOBILE_WATCH_UNIT_PATH, "w", encoding="utf-8") as f:
        f.write(unit_text)

    if enable:
        run_cmd(["systemctl", "--user", "daemon-reload"], timeout=4.0)
        rc, out, err = run_cmd(["systemctl", "--user", "enable", "--now", MOBILE_WATCH_UNIT], timeout=5.0)
        if rc != 0:
            raise RuntimeError(err.strip() or out.strip() or "Could not enable auto-mount watcher.")
    else:
        run_cmd(["systemctl", "--user", "disable", "--now", MOBILE_WATCH_UNIT], timeout=5.0)

    return {"ok": True, "mobileAutoMount": enable}


def automount_once() -> None:
    st = load_state()
    if not st.get("mobileAutoMount", True):
        return

    host = (st.get("mobileHost") or "").strip()
    proto = (st.get("mobileProto") or "webdav").strip().lower()
    port = int(st.get("mobilePort") or 8080)

    # Auto-discover online mobile Tailscale peer if host not explicitly pinned
    if not host:
        rc_ts, ts_out, _ = run_cmd(["tailscale", "status", "--json"], timeout=3.0)
        if rc_ts == 0 and ts_out.strip():
            try:
                peers = (json.loads(ts_out).get("Peer") or {}).values()
                for p in peers:
                    if p.get("Online") and (p.get("OS") or "").lower() in ("android", "ios"):
                        ips = p.get("TailscaleIPs") or []
                        host = next((ip for ip in ips if ":" not in ip), "")
                        if host:
                            break
            except Exception:
                pass
    if not host:
        return

    def port_open(h: str, p: int) -> bool:
        try:
            with socket.create_connection((h, p), timeout=0.6):
                return True
        except OSError:
            return False

    mounted = is_mobile_mounted()
    if mounted:
        if not port_open(host, port):
            time.sleep(1.5)
            if not port_open(host, port):
                unmount_mobile()
        return

    chosen_proto, chosen_port = proto, port
    if not port_open(host, chosen_port):
        found = (probe_mobile_ports(host).get("detected") or [])
        if not found:
            return
        chosen_proto = found[0]["proto"]
        chosen_port = int(found[0]["port"])

    try:
        mount_mobile(json.dumps({
            "host": host,
            "proto": chosen_proto,
            "port": chosen_port,
            "user": st.get("mobileUser", ""),
            "password": st.get("mobilePass", ""),
        }))
        run_cmd([
            "notify-send", "-a", "Ouroborus Remote",
            "Phone / USB Virtual Drive Mounted",
            f"Browse on demand at {MOBILE_MOUNT_DIR} (zero local copy)",
        ], timeout=2.0)
    except Exception:
        pass


def automount_loop() -> int:
    while True:
        st = load_state()
        if not st.get("mobileAutoMount", True):
            return 0
        try:
            automount_once()
        except Exception:
            pass
        time.sleep(6.0)


def main() -> int:
    parser = argparse.ArgumentParser(description="Ouroborus Remote Access manager")
    parser.add_argument("--status", action="store_true")
    parser.add_argument("--tailscale-up", action="store_true")
    parser.add_argument("--tailscale-down", action="store_true")
    parser.add_argument("--sunshine", choices=["start", "stop", "restart"])
    parser.add_argument("--pair", metavar="JSON")
    parser.add_argument("--unpair", metavar="JSON")
    parser.add_argument("--set-creds", metavar="JSON")
    parser.add_argument("--create-headless", action="store_true")
    parser.add_argument("--remove-headless", action="store_true")
    parser.add_argument("--mode", default="1920x1080@100")
    parser.add_argument("--set-autologin", metavar="ON_OFF")
    parser.add_argument("--user", default="")
    parser.add_argument("--set-bootlock", metavar="ON_OFF")
    parser.add_argument("--set-headless-fallback", metavar="ON_OFF")
    parser.add_argument("--on-session-start", action="store_true")
    parser.add_argument("--stream-prep", nargs="?", const="desktop")
    parser.add_argument("--stream-undo", action="store_true")
    parser.add_argument("--probe-mobile", metavar="HOST")
    parser.add_argument("--mount-mobile", metavar="JSON")
    parser.add_argument("--unmount-mobile", action="store_true")
    parser.add_argument("--receive-taildrop", action="store_true")
    parser.add_argument("--set-mobile-automount", metavar="ON_OFF")
    parser.add_argument("--automount-loop", action="store_true")
    args = parser.parse_args()

    try:
        if args.tailscale_up:
            print(json.dumps(tailscale_up()))
        elif args.tailscale_down:
            print(json.dumps(tailscale_down()))
        elif args.sunshine:
            print(json.dumps(sunshine_ctl(args.sunshine)))
        elif args.pair:
            print(json.dumps(pair_client(args.pair)))
        elif args.unpair:
            print(json.dumps(unpair_client(args.unpair)))
        elif args.set_creds:
            print(json.dumps(set_creds(args.set_creds)))
        elif args.create_headless:
            print(json.dumps(create_headless(args.mode)))
        elif args.remove_headless:
            print(json.dumps(remove_headless()))
        elif args.set_autologin is not None:
            print(json.dumps(set_autologin(args.set_autologin, args.user)))
        elif args.set_bootlock is not None:
            print(json.dumps(set_bootlock(args.set_bootlock)))
        elif args.set_headless_fallback is not None:
            print(json.dumps(set_headless_fallback(args.set_headless_fallback)))
        elif args.on_session_start:
            print(json.dumps(on_session_start()))
        elif args.stream_prep is not None:
            print(json.dumps(stream_prep(args.stream_prep)))
        elif args.stream_undo:
            print(json.dumps(stream_undo()))
        elif args.probe_mobile is not None:
            print(json.dumps(probe_mobile_ports(args.probe_mobile)))
        elif args.mount_mobile:
            print(json.dumps(mount_mobile(args.mount_mobile)))
        elif args.unmount_mobile:
            print(json.dumps(unmount_mobile()))
        elif args.receive_taildrop:
            print(json.dumps(receive_taildrop()))
        elif args.set_mobile_automount is not None:
            print(json.dumps(set_mobile_automount(args.set_mobile_automount)))
        elif args.automount_loop:
            return automount_loop()
        else:
            print(json.dumps(status()))
        return 0
    except Exception as exc:
        print(json.dumps({"ok": False, "error": str(exc)}), file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
