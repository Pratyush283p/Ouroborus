#!/usr/bin/env python3
"""Unlock the locked GNOME login keyring using a password read from stdin.

Reads one line from stdin (never argv, never disk, never logged). When the
login keyring is already unlocked, exits immediately without restarting the
daemon. Otherwise replaces the socket-activated locked daemon so
org.freedesktop.secrets exposes the unlocked login collection.
"""

import subprocess
import sys
import time


def is_login_locked() -> bool:
    res = subprocess.run(
        [
            "busctl",
            "--user",
            "get-property",
            "org.freedesktop.secrets",
            "/org/freedesktop/secrets/collection/login",
            "org.freedesktop.Secret.Collection",
            "Locked",
        ],
        capture_output=True,
        text=True,
        timeout=3,
    )
    if res.returncode != 0:
        return True
    return "true" in res.stdout


def main() -> int:
    password = sys.stdin.readline().rstrip("\r\n")
    if not password:
        return 0

    if not is_login_locked():
        return 0

    subprocess.run(
        ["systemctl", "--user", "stop", "gnome-keyring-daemon.service"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        timeout=5,
    )
    time.sleep(0.1)

    proc = subprocess.run(
        [
            "gnome-keyring-daemon",
            "--replace",
            "--daemonize",
            "--unlock",
            "--components=secrets,pkcs11",
        ],
        input=password,
        text=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        timeout=6,
    )
    return proc.returncode


if __name__ == "__main__":
    raise SystemExit(main())
