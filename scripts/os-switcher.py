#!/usr/bin/env python3
"""Scan all available operating systems (UEFI, Limine, plug-and-play SSDs) and queue safe one-shot reboots."""

from __future__ import annotations

import argparse
import glob
import json
import os
import platform
import re
import shutil
import subprocess
import sys
import tempfile
import uuid

ESP_PARTTYPE = "c12a7328-f81f-11d2-ba4b-00a0c93ec93b"
MSFT_RESERVED_PARTTYPE = "e3c9e316-0b5c-4db8-817d-f92df00215ae"
LINUX_FS = {"ext4", "ext3", "btrfs", "xfs", "f2fs", "zfs_member"}
NOISE_LABELS = (
    "pxe",
    "ipv4",
    "ipv6",
    "http",
    "uefi shell",
    "internal shell",
    "efi shell",
    "setup",
    "bios setup",
    "cdrom",
    "cd/dvd",
    "dvd",
    "floppy",
    "network",
)


def run_cmd(cmd: list[str], timeout: float = 5.0) -> tuple[int, str, str]:
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return res.returncode, res.stdout, res.stderr
    except Exception as exc:
        return 1, "", str(exc)


def read_os_release(path: str = "/etc/os-release") -> dict[str, str]:
    out: dict[str, str] = {}
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith("#") or "=" not in line:
                    continue
                k, v = line.split("=", 1)
                v = v.strip().strip('"').strip("'")
                out[k.strip()] = v
    except OSError:
        pass
    return out


def format_size(num_bytes: int | str | None) -> str:
    try:
        n = int(num_bytes or 0)
    except (TypeError, ValueError):
        return ""
    if n <= 0:
        return ""
    for unit in ("B", "KiB", "MiB", "GiB", "TiB"):
        if n < 1024 or unit == "TiB":
            return f"{n:.1f} {unit}" if unit in ("GiB", "TiB") else f"{round(n)} {unit}"
        n /= 1024.0
    return ""


def parse_findmnt_source(mountpoint: str) -> str:
    rc, out, _ = run_cmd(["findmnt", "-n", "-o", "SOURCE", mountpoint], timeout=2.0)
    if rc != 0:
        return ""
    src = out.strip().splitlines()[0].strip() if out.strip() else ""
    if "[" in src:
        src = src.split("[", 1)[0]
    return os.path.realpath(src) if src.startswith("/dev/") else src


def get_lsblk_tree() -> tuple[list[dict], dict[str, dict], dict[str, dict], dict[str, dict]]:
    rc, out, _ = run_cmd([
        "lsblk",
        "-J",
        "-b",
        "-o",
        "NAME,PATH,PKNAME,TYPE,FSTYPE,PARTTYPE,PARTUUID,UUID,LABEL,PARTLABEL,MOUNTPOINT,MODEL,VENDOR,TRAN,RM,HOTPLUG,SIZE",
    ])
    if rc != 0 or not out.strip():
        return [], {}, {}, {}

    try:
        data = json.loads(out)
    except json.JSONDecodeError:
        return [], {}, {}, {}

    disks: list[dict] = []
    by_partuuid: dict[str, dict] = {}
    by_path: dict[str, dict] = {}
    by_disk_name: dict[str, dict] = {}

    def walk(node: dict, disk: dict | None = None) -> None:
        ntype = (node.get("type") or "").lower()
        if ntype == "disk":
            disks.append(node)
            by_disk_name[node.get("name") or ""] = node
            disk = node
        info = dict(node)
        if disk is not None and disk is not node:
            info["_disk"] = disk
        path = info.get("path") or ""
        if path:
            by_path[os.path.realpath(path)] = info
            by_path[path] = info
        puuid = (info.get("partuuid") or "").strip().lower()
        if puuid:
            by_partuuid[puuid] = info
        for child in node.get("children") or []:
            walk(child, disk)

    for dev in data.get("blockdevices") or []:
        walk(dev)

    return disks, by_partuuid, by_path, by_disk_name


def infer_os_family(label: str, loader: str = "") -> tuple[str, str]:
    blob = f"{label} {loader}".lower()
    if "windows" in blob or "microsoft" in blob or "bootmgfw" in blob:
        return "windows", "window"
    if "opencore" in blob or "clover" in blob or "macos" in blob or "apple" in blob or "boot.efi" in blob:
        return "macos", "laptop_mac"
    if "cachyos" in blob or "cachy" in blob:
        return "linux", "terminal"
    if any(k in blob for k in ("arch", "ubuntu", "fedora", "debian", "mint", "pop", "nobara", "bazzite", "steamos", "nixos", "opensuse", "manjaro", "endeavour", "garuda", "grub", "systemd", "limine", "refind", "linux")):
        return "linux", "terminal"
    if "freebsd" in blob or "openbsd" in blob or "netbsd" in blob:
        return "bsd", "dns"
    return "other", "dns"


def clean_disk_title(disk: dict | None) -> str:
    if not disk:
        return ""
    model = " ".join((disk.get("model") or "").split())
    vendor = " ".join((disk.get("vendor") or "").split())
    if model:
        return model
    if vendor:
        return vendor
    return disk.get("name") or ""


def is_external_disk(disk: dict | None) -> bool:
    if not disk:
        return False
    tran = (disk.get("tran") or "").lower()
    return tran in ("usb", "mmc", "firewire") or bool(disk.get("hotplug")) or bool(disk.get("rm"))


def inspect_esp_directory(mount_root: str) -> dict | None:
    """Inspect a mounted EFI partition directory and return best loader + detected OS hint."""
    efi_dir = None
    for name in ("EFI", "efi"):
        cand = os.path.join(mount_root, name)
        if os.path.isdir(cand):
            efi_dir = cand
            break

    limine_paths = [
        os.path.join(mount_root, "limine.conf"),
        os.path.join(mount_root, "limine", "limine.conf"),
        os.path.join(efi_dir, "limine", "limine.conf") if efi_dir else "",
    ]
    limine_entries: list[dict] = []
    for lp in limine_paths:
        if lp and os.path.isfile(lp):
            limine_entries = parse_limine_conf(lp)
            break

    systemd_entries: list[dict] = []
    loader_entries_dir = os.path.join(mount_root, "loader", "entries")
    if os.path.isdir(loader_entries_dir):
        for fname in sorted(os.listdir(loader_entries_dir)):
            if not fname.endswith(".conf"):
                continue
            fpath = os.path.join(loader_entries_dir, fname)
            entry_info = {"id": fname, "title": fname[:-5], "linux": ""}
            try:
                with open(fpath, encoding="utf-8", errors="replace") as f:
                    for line in f:
                        line = line.strip()
                        if line.startswith("title "):
                            entry_info["title"] = line[6:].strip()
                        elif line.startswith("linux "):
                            entry_info["linux"] = line[6:].strip()
                systemd_entries.append(entry_info)
            except OSError:
                pass

    if not efi_dir and not limine_entries and not systemd_entries:
        return None

    # Preferred EFI loader order (specific OS loaders before generic fallback)
    candidates: list[tuple[int, str, str]] = []
    known_loaders = [
        (10, "Microsoft/Boot/bootmgfw.efi", "Windows"),
        (12, "OC/OpenCore.efi", "macOS (OpenCore)"),
        (14, "fedora/shimx64.efi", "Fedora Linux"),
        (15, "fedora/grubx64.efi", "Fedora Linux"),
        (16, "ubuntu/shimx64.efi", "Ubuntu"),
        (17, "ubuntu/grubx64.efi", "Ubuntu"),
        (18, "debian/shimx64.efi", "Debian"),
        (19, "debian/grubx64.efi", "Debian"),
        (20, "steamos/steamcl.efi", "SteamOS"),
        (21, "cachyos/grubx64.efi", "CachyOS"),
        (22, "arch/grubx64.efi", "Arch Linux"),
        (23, "nobara/shimx64.efi", "Nobara Linux"),
        (24, "bazzite/shimx64.efi", "Bazzite"),
        (25, "opensuse/shimx64.efi", "openSUSE"),
        (26, "manjaro/grubx64.efi", "Manjaro"),
        (27, "endeavouros/grubx64.efi", "EndeavourOS"),
        (28, "nixos/grubx64.efi", "NixOS"),
        (30, "limine/limine_x64.efi", "Limine"),
        (31, "limine/BOOTX64.EFI", "Limine"),
        (32, "systemd/systemd-bootx64.efi", "systemd-boot"),
        (34, "refind/refind_x64.efi", "rEFInd"),
        (36, "grub/grubx64.efi", "GRUB Linux"),
        (90, "BOOT/BOOTX64.EFI", "UEFI OS"),
        (91, "boot/bootx64.efi", "UEFI OS"),
    ]

    if efi_dir:
        found_files: dict[str, str] = {}
        for root, _, files in os.walk(efi_dir):
            for fn in files:
                if fn.lower().endswith(".efi"):
                    full = os.path.join(root, fn)
                    rel = os.path.relpath(full, mount_root).replace("\\", "/")
                    found_files[rel.lower()] = "/" + rel

        for prio, rel_suffix, hint in known_loaders:
            key = ("efi/" + rel_suffix).lower()
            if key in found_files:
                efi_path = found_files[key].replace("/", "\\")
                candidates.append((prio, efi_path, hint))

        # Catch any other vendor dir *.efi not covered above
        if not candidates:
            for rel_lower, actual_rel in sorted(found_files.items()):
                parts = [p for p in rel_lower.split("/") if p]
                vendor_hint = parts[1].capitalize() if len(parts) >= 3 else "UEFI OS"
                candidates.append((60, actual_rel.replace("/", "\\"), vendor_hint))

    candidates.sort(key=lambda t: t[0])
    best_loader = candidates[0][1] if candidates else ""
    best_hint = candidates[0][2] if candidates else ""

    # Enhance hint from systemd-boot or limine if generic
    if (not best_hint or best_hint in ("systemd-boot", "Limine", "UEFI OS")) and systemd_entries:
        best_hint = systemd_entries[0]["title"]
    elif (not best_hint or best_hint in ("Limine", "UEFI OS")) and limine_entries:
        non_snap = [e for e in limine_entries if not e.get("isSnapshot")]
        if non_snap:
            best_hint = non_snap[0]["title"]

    return {
        "loaderPath": best_loader,
        "detectedOs": best_hint,
        "limineEntries": limine_entries,
        "systemdEntries": systemd_entries,
    }


def parse_limine_conf(path: str) -> list[dict]:
    """Parse top-level bootable OS entries from limine.conf, ignoring snapshot subtrees."""
    entries: list[dict] = []
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            lines = f.readlines()
    except OSError:
        return entries

    current_top: str = ""
    in_snapshots = False
    cur: dict | None = None

    def flush() -> None:
        if cur and cur.get("protocol"):
            entries.append(dict(cur))

    for raw in lines:
        s = raw.strip()
        if not s or s.startswith("#"):
            continue
        if s.startswith("/+"):
            flush()
            current_top = s[2:].strip()
            in_snapshots = current_top.lower() == "snapshots"
            cur = None if in_snapshots else {
                "title": current_top,
                "entryPath": current_top,
                "topGroup": current_top,
                "subName": current_top,
                "protocol": "",
                "kernelVersion": "",
                "isSnapshot": False,
            }
            continue
        if s.startswith("///"):
            flush()
            cur = None
            in_snapshots = True
            continue
        if s.startswith("//"):
            flush()
            sub = s[2:].strip()
            if sub.lower() == "snapshots":
                cur = None
                in_snapshots = True
                continue
            in_snapshots = False
            cur = {
                "title": f"{current_top} · {sub}" if current_top else sub,
                "entryPath": f"{current_top}/{sub}" if current_top else sub,
                "topGroup": current_top,
                "subName": sub,
                "protocol": "",
                "kernelVersion": "",
                "isSnapshot": False,
            }
            continue
        if s.startswith("/") and not s.startswith("/:") and not s.startswith("/+"):
            flush()
            name = s[1:].strip()
            in_snapshots = name.lower() == "snapshots"
            cur = {
                "title": name,
                "entryPath": name,
                "topGroup": "",
                "subName": name,
                "protocol": "",
                "kernelVersion": "",
                "isSnapshot": in_snapshots,
            }
            continue

        if in_snapshots or cur is None or ":" not in s:
            continue

        k, v = s.split(":", 1)
        k = k.strip().lower()
        v = v.strip()
        if k == "protocol":
            cur["protocol"] = v.lower()
        elif k == "comment" and v.lower().startswith("kernel version:"):
            cur["kernelVersion"] = v.split(":", 1)[1].strip()
        elif k in ("path", "image_path", "entry") and not cur.get("target"):
            cur["target"] = v

    flush()
    return entries


def parse_efibootmgr() -> dict:
    rc, out, err = run_cmd(["efibootmgr", "-v"])
    result = {
        "available": rc == 0 and bool(out.strip()),
        "error": "" if rc == 0 else (err.strip() or out.strip()),
        "bootCurrent": "",
        "bootNext": "",
        "bootOrder": [],
        "entries": [],
    }
    if not result["available"]:
        return result

    for raw in out.splitlines():
        line = raw.strip()
        if line.startswith("BootCurrent:"):
            result["bootCurrent"] = line.split(":", 1)[1].strip().upper()
        elif line.startswith("BootNext:"):
            result["bootNext"] = line.split(":", 1)[1].strip().upper()
        elif line.startswith("BootOrder:"):
            order_str = line.split(":", 1)[1].strip()
            result["bootOrder"] = [x.strip().upper() for x in order_str.split(",") if x.strip()]
        else:
            m = re.match(r"^Boot([0-9A-Fa-f]{4})(\*?)\s+([^\t]+?)(?:\t+(.*))?$", line)
            if not m:
                continue
            boot_num = m.group(1).upper()
            active = m.group(2) == "*"
            label = m.group(3).strip()
            devpath = (m.group(4) or "").strip()

            part_guid = ""
            part_num = ""
            gm = re.search(r"HD\((\d+),GPT,([0-9A-Fa-f-]+),", devpath)
            if gm:
                part_num = gm.group(1)
                part_guid = gm.group(2).lower()

            loader_path = ""
            fm = re.search(r"/File\(([^)]+)\)", devpath)
            if fm:
                loader_path = fm.group(1)
            else:
                pm = re.search(r"\)/(\\[Ee][Ff][Ii]\\[^\s\t]+?\.efi)", devpath, re.IGNORECASE)
                if pm:
                    loader_path = pm.group(1)
                else:
                    pm2 = re.search(r"(\\[Ee][Ff][Ii]\\[^\s\t]+?\.efi)", devpath, re.IGNORECASE)
                    if pm2:
                        loader_path = pm2.group(1)

            result["entries"].append({
                "bootNum": boot_num,
                "active": active,
                "label": label,
                "devpath": devpath,
                "partGuid": part_guid,
                "partNum": part_num,
                "loaderPath": loader_path,
            })

    return result


def is_noise_uefi_entry(entry: dict) -> bool:
    blob = f"{entry.get('label', '')} {entry.get('devpath', '')}".lower()
    if entry.get("partGuid"):
        return False
    if any(tok in blob for tok in NOISE_LABELS):
        return True
    if not entry.get("loaderPath") and not entry.get("partGuid"):
        return True
    return False


def probe_unmounted_esp_readonly(dev_path: str) -> dict | None:
    """Temporarily mount a FAT/EFI partition read-only when running as root to identify OSes."""
    if os.geteuid() != 0 or not dev_path:
        return None
    tmpdir = tempfile.mkdtemp(prefix="ouroborus-esp-")
    mounted = False
    try:
        rc, _, _ = run_cmd(["mount", "-o", "ro,nosuid,nodev,noexec", dev_path, tmpdir], timeout=3.0)
        if rc != 0:
            return None
        mounted = True
        return inspect_esp_directory(tmpdir)
    finally:
        if mounted:
            run_cmd(["umount", tmpdir], timeout=3.0)
        try:
            os.rmdir(tmpdir)
        except OSError:
            pass


def probe_linux_root_readonly(part: dict) -> str:
    """Identify distro pretty name from a mounted or root-probed Linux root partition."""
    mp = (part.get("mountpoint") or "").strip()
    if mp and mp not in ("[SWAP]", "/"):
        osr = read_os_release(os.path.join(mp, "etc", "os-release"))
        if osr.get("PRETTY_NAME") or osr.get("NAME"):
            return osr.get("PRETTY_NAME") or osr.get("NAME", "")
        # Check btrfs @/etc/os-release layouts if root subvol mounted
        osr_sub = read_os_release(os.path.join(mp, "@", "etc", "os-release"))
        if osr_sub.get("PRETTY_NAME") or osr_sub.get("NAME"):
            return osr_sub.get("PRETTY_NAME") or osr_sub.get("NAME", "")

    if os.geteuid() != 0:
        return ""

    dev_path = part.get("path") or ""
    fstype = (part.get("fstype") or "").lower()
    if not dev_path or fstype not in ("ext4", "ext3", "btrfs", "xfs", "f2fs"):
        return ""

    tmpdir = tempfile.mkdtemp(prefix="ouroborus-os-")
    mounted = False
    try:
        rc, _, _ = run_cmd(["mount", "-o", "ro,nosuid,nodev,noexec", dev_path, tmpdir], timeout=3.0)
        if rc != 0:
            return ""
        mounted = True
        for rel in ("etc/os-release", "@/etc/os-release"):
            osr = read_os_release(os.path.join(tmpdir, rel))
            if osr.get("PRETTY_NAME") or osr.get("NAME"):
                return osr.get("PRETTY_NAME") or osr.get("NAME", "")
    finally:
        if mounted:
            run_cmd(["umount", tmpdir], timeout=3.0)
        try:
            os.rmdir(tmpdir)
        except OSError:
            pass
    return ""


def scan(deep: bool = False) -> dict:
    osr = read_os_release()
    current_os_name = osr.get("PRETTY_NAME") or osr.get("NAME") or "Linux"
    current_os_id = osr.get("ID") or "linux"
    kernel_ver = platform.release()

    efi = parse_efibootmgr()
    disks, by_partuuid, by_path, _ = get_lsblk_tree()

    root_src = parse_findmnt_source("/")
    boot_src = parse_findmnt_source("/boot") or parse_findmnt_source("/efi") or parse_findmnt_source("/boot/efi")
    root_part = by_path.get(root_src) or {}
    boot_part = by_path.get(boot_src) or {}
    current_esp_partuuid = (boot_part.get("partuuid") or "").strip().lower()
    current_disk = boot_part.get("_disk") or root_part.get("_disk")

    boot_current = efi["bootCurrent"]
    boot_order = efi["bootOrder"]
    default_boot_num = boot_order[0] if boot_order else boot_current
    is_current_default = bool(boot_current and default_boot_num == boot_current)

    os_items: list[dict] = []
    covered_partuuids: set[str] = set()

    # Check if we have a named entry on the current ESP so redundant generic UEFI OS fallback doesn't clutter the list
    named_partuuids: set[str] = set()
    for entry in efi["entries"]:
        if entry["active"] and entry["partGuid"]:
            lp = entry["loaderPath"].lower()
            if lp and not lp.endswith("\\bootx64.efi"):
                named_partuuids.add(entry["partGuid"])

    for entry in efi["entries"]:
        if not entry["active"] or is_noise_uefi_entry(entry):
            continue

        puuid = entry["partGuid"]
        part = by_partuuid.get(puuid) if puuid else None
        disk = (part or {}).get("_disk")
        is_current = entry["bootNum"] == boot_current or (
            bool(current_esp_partuuid) and puuid == current_esp_partuuid and entry["bootNum"] == default_boot_num
        )

        # Hide redundant generic EFI/BOOT/BOOTX64.EFI fallback on the SAME ESP when a named bootloader already exists
        if (
            not is_current
            and puuid
            and puuid in named_partuuids
            and (entry["loaderPath"].lower().endswith("\\bootx64.efi") or entry["label"].upper() == "UEFI OS")
        ):
            continue

        if puuid:
            covered_partuuids.add(puuid)

        family, icon = infer_os_family(entry["label"], entry["loaderPath"])
        disk_title = clean_disk_title(disk)
        tran = (disk.get("tran") or "").upper() if disk else ""
        external = is_external_disk(disk)

        if is_current:
            title = current_os_name
            subtitle_parts = [f"{entry['label']} ({kernel_ver})"]
            family, icon = infer_os_family(current_os_name, entry["loaderPath"])
        else:
            title = entry["label"]
            subtitle_parts = []
            # Enrich Windows / Linux UEFI entries with OS drive context from sibling partitions on same disk
            if disk:
                siblings = disk.get("children") or []
                if family == "windows":
                    ntfs_parts = [c for c in siblings if (c.get("fstype") or "").lower() == "ntfs" and int(c.get("size") or 0) > 4 * 1024**3]
                    if ntfs_parts:
                        subtitle_parts.append(f"NTFS ({format_size(ntfs_parts[0].get('size'))})")
                elif family == "linux":
                    if deep:
                        for sib in siblings:
                            if (sib.get("fstype") or "").lower() in LINUX_FS:
                                distro = probe_linux_root_readonly(sib)
                                if distro:
                                    title = distro
                                    break

        if disk_title:
            disk_desc = f"{disk_title} ({tran})" if tran else disk_title
            subtitle_parts.append(disk_desc)
        if part:
            subtitle_parts.append(f"/dev/{part.get('name')}")

        os_items.append({
            "id": f"uefi:{entry['bootNum']}",
            "kind": "uefi",
            "bootNum": entry["bootNum"],
            "title": title,
            "rawLabel": entry["label"],
            "family": family,
            "icon": icon,
            "subtitle": " · ".join(subtitle_parts),
            "loaderPath": entry["loaderPath"],
            "partPath": part.get("path", "") if part else "",
            "partUuid": puuid,
            "diskModel": disk_title,
            "transport": tran,
            "isExternal": external,
            "isCurrent": is_current,
            "isDefault": entry["bootNum"] == default_boot_num,
            "isQueuedNext": entry["bootNum"] == efi["bootNext"],
            "sourceLabel": f"UEFI Boot{entry['bootNum']}",
            "canSwitch": not is_current,
            "details": entry["loaderPath"] or f"GPT {puuid[:8]}…" if puuid else entry["devpath"],
        })

    # Inspect Limine entries on current /boot when readable (root/--deep) or mounted world-readable
    limine_candidates = ["/boot/limine.conf", "/boot/limine/limine.conf", "/efi/limine/limine.conf"]
    for lp in limine_candidates:
        if os.path.isfile(lp) and os.access(lp, os.R_OK):
            l_entries = parse_limine_conf(lp)
            for le in l_entries:
                if le.get("isSnapshot"):
                    continue
                # Skip current primary CachyOS kernels already representing the active OS unless distinct OS group
                top_lower = (le.get("topGroup") or "").lower()
                if top_lower and top_lower == current_os_id.lower():
                    continue
                if current_os_name.lower() in (le.get("title") or "").lower() and le.get("protocol") == "linux":
                    continue
                fam, ic = infer_os_family(le.get("title", ""), le.get("target", ""))
                os_items.append({
                    "id": f"limine:{le['entryPath']}",
                    "kind": "limine",
                    "entryPath": le["entryPath"],
                    "title": le["title"],
                    "rawLabel": le["title"],
                    "family": fam,
                    "icon": ic,
                    "subtitle": f"Limine Entry ({le.get('protocol', 'boot')})",
                    "loaderPath": le.get("target", ""),
                    "partPath": boot_src,
                    "partUuid": current_esp_partuuid,
                    "diskModel": clean_disk_title(current_disk),
                    "transport": (current_disk.get("tran") or "").upper() if current_disk else "",
                    "isExternal": is_external_disk(current_disk),
                    "isCurrent": False,
                    "isDefault": False,
                    "isQueuedNext": False,
                    "sourceLabel": "Limine",
                    "canSwitch": True,
                    "details": le["entryPath"],
                })
            break

    # Scan ALL plug-and-play / unregistered disks & EFI System Partitions
    for disk in disks:
        disk_name = (disk.get("name") or "").lower()
        if disk_name.startswith(("zram", "loop", "sr")):
            continue
        children = disk.get("children") or []
        if not children:
            continue

        disk_title = clean_disk_title(disk)
        tran = (disk.get("tran") or "").upper()
        external = is_external_disk(disk)
        esp_parts = [
            c for c in children
            if (c.get("parttype") or "").lower() == ESP_PARTTYPE
            or (
                (c.get("fstype") or "").lower() == "vfat"
                and (
                    "efi" in (c.get("partlabel") or "").lower()
                    or "boot" in (c.get("label") or "").lower()
                )
            )
        ]

        for esp in esp_parts:
            puuid = (esp.get("partuuid") or "").strip().lower()
            if puuid and puuid in covered_partuuids:
                continue

            esp_info = None
            mp = (esp.get("mountpoint") or "").strip()
            if mp and os.path.isdir(mp) and os.access(mp, os.R_OK):
                esp_info = inspect_esp_directory(mp)
            elif deep and os.geteuid() == 0:
                esp_info = probe_unmounted_esp_readonly(esp.get("path") or "")

            siblings = [c for c in children if c.get("path") != esp.get("path")]
            has_msft_res = any((c.get("parttype") or "").lower() == MSFT_RESERVED_PARTTYPE for c in siblings)
            has_ntfs = any((c.get("fstype") or "").lower() == "ntfs" and int(c.get("size") or 0) > 4 * 1024**3 for c in siblings)
            linux_parts = [c for c in siblings if (c.get("fstype") or "").lower() in LINUX_FS]

            detected_title = ""
            loader_path = ""
            if esp_info:
                detected_title = esp_info.get("detectedOs") or ""
                loader_path = esp_info.get("loaderPath") or ""

            if (not detected_title or detected_title in ("UEFI OS", "Limine", "systemd-boot", "GRUB Linux")) and linux_parts:
                for lp_part in linux_parts:
                    if deep:
                        distro = probe_linux_root_readonly(lp_part)
                        if distro:
                            detected_title = distro
                            break
                    if lp_part.get("label") or lp_part.get("partlabel"):
                        detected_title = lp_part.get("label") or lp_part.get("partlabel")
                        break

            if not detected_title:
                if has_msft_res or (has_ntfs and not linux_parts):
                    detected_title = f"Windows ({disk_title or esp.get('name')})"
                elif linux_parts:
                    detected_title = f"Linux ({disk_title or esp.get('name')})"
                else:
                    detected_title = f"UEFI OS ({disk_title or esp.get('name')})"

            fam, ic = infer_os_family(detected_title, loader_path)
            if fam == "other" and (has_msft_res or (has_ntfs and not linux_parts)):
                fam, ic = "windows", "window"
            elif fam == "other" and linux_parts:
                fam, ic = "linux", "terminal"

            sub_bits = []
            if external:
                sub_bits.append("Plug & Play SSD")
            else:
                sub_bits.append("Unregistered Drive")
            if disk_title:
                sub_bits.append(f"{disk_title} ({tran})" if tran else disk_title)
            sub_bits.append(f"{esp.get('path')} ({format_size(disk.get('size'))})")

            # Extract partition number from PARTN / name suffix
            m_pnum = re.search(r"(\d+)$", esp.get("name") or "")
            part_num = m_pnum.group(1) if m_pnum else "1"

            os_items.append({
                "id": f"esp:{puuid or esp.get('path')}",
                "kind": "esp",
                "title": detected_title,
                "rawLabel": detected_title,
                "family": fam,
                "icon": ic,
                "subtitle": " · ".join(sub_bits),
                "loaderPath": loader_path or "\\EFI\\BOOT\\BOOTX64.EFI",
                "partPath": esp.get("path") or "",
                "diskPath": disk.get("path") or "",
                "partNum": part_num,
                "partUuid": puuid,
                "diskModel": disk_title,
                "transport": tran,
                "isExternal": external,
                "isCurrent": False,
                "isDefault": False,
                "isQueuedNext": False,
                "sourceLabel": "Plug & Play ESP" if external else "Disk ESP",
                "canSwitch": True,
                "details": loader_path or f"Auto-detect EFI on {esp.get('path')}",
            })

    # Sort: switchable OSes cleanly (non-current first? Or current first with clear badge, then others!)
    os_items.sort(key=lambda item: (0 if not item["isCurrent"] else 1, 0 if item["isExternal"] else 1, item["title"].lower()))

    return {
        "ok": True,
        "deep": deep or os.geteuid() == 0,
        "currentOs": current_os_name,
        "kernel": kernel_ver,
        "efiAvailable": efi["available"],
        "efiError": efi["error"],
        "bootCurrent": boot_current,
        "bootNext": efi["bootNext"],
        "bootOrder": boot_order,
        "defaultBootNum": default_boot_num,
        "isCurrentDefault": is_current_default,
        "items": os_items,
    }


def ensure_current_first_in_bootorder(efi: dict) -> None:
    cur = efi.get("bootCurrent") or ""
    order = efi.get("bootOrder") or []
    if not cur:
        return
    if order and order[0] == cur:
        return
    new_order = [cur] + [x for x in order if x != cur]
    rc, _, err = run_cmd(["efibootmgr", "--bootorder", ",".join(new_order)])
    if rc != 0:
        raise RuntimeError(f"Failed to keep current OS first in BootOrder: {err}")


def find_existing_bootnum(efi: dict, part_uuid: str, loader_path: str) -> str:
    want_uuid = part_uuid.strip().lower()
    want_loader = loader_path.strip().lower().replace("/", "\\")
    for entry in efi.get("entries") or []:
        ep_uuid = (entry.get("partGuid") or "").strip().lower()
        ep_loader = (entry.get("loaderPath") or "").strip().lower().replace("/", "\\")
        if want_uuid and ep_uuid == want_uuid and ep_loader == want_loader:
            return entry["bootNum"]
    return ""


def write_systemd_loader_oneshot(entry_name: str) -> None:
    """Write Boot Loader Interface LoaderEntryOneShot EFI variable read by Limine UEFI."""
    rc, _, _ = run_cmd(["bootctl", "set-oneshot", entry_name])
    if rc == 0:
        return
    var_path = "/sys/firmware/efi/efivars/LoaderEntryOneShot-4a67b082-0a4c-41cf-b6c7-440b29bb8c4f"
    if not os.path.isdir("/sys/firmware/efi/efivars"):
        raise RuntimeError("UEFI efivars are not mounted; cannot set one-shot Limine entry")
    # EFI attributes: NV|BS|RT = 0x00000007 (little endian) + UTF-16LE NUL-terminated string
    payload = b"\x07\x00\x00\x00" + (entry_name + "\x00").encode("utf-16le")
    if os.path.exists(var_path):
        run_cmd(["chattr", "-i", var_path])
    with open(var_path, "wb") as f:
        f.write(payload)


def switch_os(payload_json: str, dry_run: bool = False) -> dict:
    target = json.loads(payload_json)
    kind = target.get("kind") or ""
    efi = parse_efibootmgr()
    if not efi["available"]:
        raise RuntimeError(efi["error"] or "efibootmgr is unavailable")

    if os.geteuid() != 0 and not dry_run:
        raise RuntimeError("Root privileges required to configure one-shot UEFI boot")

    if not dry_run:
        ensure_current_first_in_bootorder(efi)

    chosen_bootnum = ""
    created_entry = False

    if kind == "uefi":
        boot_num = (target.get("bootNum") or "").strip().upper()
        if not re.fullmatch(r"[0-9A-F]{4}", boot_num):
            raise RuntimeError(f"Invalid UEFI boot entry id: {boot_num!r}")
        if not any(e["bootNum"] == boot_num for e in efi["entries"]):
            raise RuntimeError(f"UEFI entry Boot{boot_num} no longer exists")
        chosen_bootnum = boot_num
        if not dry_run:
            rc, out, err = run_cmd(["efibootmgr", "--bootnext", boot_num])
            if rc != 0:
                raise RuntimeError(err.strip() or out.strip() or f"efibootmgr --bootnext {boot_num} failed")

    elif kind == "esp":
        disks, by_partuuid, by_path, _ = get_lsblk_tree()
        puuid = (target.get("partUuid") or "").strip().lower()
        part = by_partuuid.get(puuid) if puuid else by_path.get(target.get("partPath") or "")
        if not part:
            raise RuntimeError("Selected drive partition is no longer connected")
        disk = part.get("_disk") or {}
        disk_path = disk.get("path") or target.get("diskPath") or ""
        part_path = part.get("path") or ""
        m_pnum = re.search(r"(\d+)$", part.get("name") or "")
        part_num = m_pnum.group(1) if m_pnum else str(target.get("partNum") or "1")

        loader = (target.get("loaderPath") or "").strip()
        if os.geteuid() == 0:
            esp_info = probe_unmounted_esp_readonly(part_path)
            if esp_info and esp_info.get("loaderPath"):
                loader = esp_info["loaderPath"]
        if not loader:
            loader = "\\EFI\\BOOT\\BOOTX64.EFI"

        existing = find_existing_bootnum(efi, puuid, loader)
        if existing:
            chosen_bootnum = existing
        else:
            label = re.sub(r"[^A-Za-z0-9 ._+-]+", "", (target.get("title") or "External OS"))[:36].strip() or "External OS"
            if dry_run:
                chosen_bootnum = "DRY0"
                created_entry = True
            else:
                # --create-only creates a BootXXXX entry WITHOUT adding it to BootOrder,
                # so the current default OS (CachyOS) always stays BootOrder[0].
                rc, out, err = run_cmd([
                    "efibootmgr",
                    "--create-only",
                    "--disk", disk_path,
                    "--part", part_num,
                    "--label", f"Ouroborus {label}",
                    "--loader", loader,
                ])
                if rc != 0:
                    raise RuntimeError(err.strip() or out.strip() or "Failed to register EFI entry on drive")
                efi_after = parse_efibootmgr()
                chosen_bootnum = find_existing_bootnum(efi_after, puuid, loader)
                if not chosen_bootnum:
                    raise RuntimeError("Created UEFI entry could not be located afterward")
                created_entry = True

        if not dry_run:
            rc, out, err = run_cmd(["efibootmgr", "--bootnext", chosen_bootnum])
            if rc != 0:
                raise RuntimeError(err.strip() or out.strip() or f"efibootmgr --bootnext {chosen_bootnum} failed")

    elif kind == "limine":
        entry_path = (target.get("entryPath") or "").strip()
        if not entry_path:
            raise RuntimeError("Missing Limine entry path")
        limine_boot = efi["bootCurrent"] or (efi["bootOrder"][0] if efi["bootOrder"] else "")
        if not dry_run:
            write_systemd_loader_oneshot(entry_path)
            if limine_boot:
                run_cmd(["efibootmgr", "--bootnext", limine_boot])
        chosen_bootnum = limine_boot

    else:
        raise RuntimeError(f"Unsupported OS target kind: {kind!r}")

    if not dry_run:
        rc, out, err = run_cmd(["systemctl", "reboot", "--no-wall"], timeout=10.0)
        if rc != 0:
            raise RuntimeError(err.strip() or out.strip() or "systemctl reboot failed")

    return {
        "ok": True,
        "dryRun": dry_run,
        "bootNext": chosen_bootnum,
        "createdEntry": created_entry,
        "targetTitle": target.get("title", ""),
        "defaultBootNum": efi["bootCurrent"] or (efi["bootOrder"][0] if efi["bootOrder"] else ""),
    }


def cancel_bootnext() -> dict:
    rc, out, err = run_cmd(["efibootmgr", "--delete-bootnext"])
    if rc != 0 and "BootNext" not in (out + err):
        raise RuntimeError(err.strip() or out.strip() or "Failed to clear BootNext")
    return {"ok": True}


def main() -> int:
    parser = argparse.ArgumentParser(description="Ouroborus OS Switcher backend")
    parser.add_argument("--scan", action="store_true", help="Scan available OSes and emit JSON")
    parser.add_argument("--deep", action="store_true", help="Probe unmounted ESPs and root partitions (requires root)")
    parser.add_argument("--switch", metavar="JSON", help="Queue one-shot boot to JSON target and reboot")
    parser.add_argument("--dry-run", action="store_true", help="Validate --switch without writing NVRAM or rebooting")
    parser.add_argument("--cancel-next", action="store_true", help="Delete pending UEFI BootNext")
    args = parser.parse_args()

    try:
        if args.scan or (not args.switch and not args.cancel_next):
            print(json.dumps(scan(deep=args.deep)))
            return 0
        if args.cancel_next:
            print(json.dumps(cancel_bootnext()))
            return 0
        if args.switch:
            print(json.dumps(switch_os(args.switch, dry_run=args.dry_run)))
            return 0
    except Exception as exc:
        print(json.dumps({"ok": False, "error": str(exc)}), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
