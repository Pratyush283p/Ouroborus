pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Singleton {
    id: root

    property bool enabled: false
    readonly property var positions: ["center", "left", "right", "top", "bottom"]
    property string position: "center"
    property var pinnedApps: ["firefox", "foot", "code", "spotify"]

    signal wheelRequested(ShellScreen screen)

    function save(): void {
        storage.setText(JSON.stringify({
            enabled: root.enabled,
            wheelPosition: root.position,
            pinnedApps: root.pinnedApps
        }));
    }

    function setPosition(pos: string): void {
        if (root.positions.includes(pos)) {
            root.position = pos;
            root.save();
        }
    }

    function setEnabled(value: bool): void {
        root.enabled = value;
        root.save();
    }

    function toggle(): void {
        root.setEnabled(!root.enabled);
    }

    function addApp(appId: string): void {
        const cleaned = appId.trim().toLowerCase();
        if (!cleaned || root.pinnedApps.includes(cleaned))
            return;
        root.pinnedApps = [...root.pinnedApps, cleaned];
        root.save();
    }

    function removeApp(appId: string): void {
        const next = root.pinnedApps.filter(a => a !== appId);
        if (next.length === root.pinnedApps.length)
            return;
        root.pinnedApps = next;
        root.save();
    }

    function moveApp(fromIndex: int, toIndex: int): void {
        if (fromIndex < 0 || toIndex < 0 || fromIndex >= root.pinnedApps.length || toIndex >= root.pinnedApps.length || fromIndex === toIndex)
            return;
        const next = [...root.pinnedApps];
        const item = next.splice(fromIndex, 1)[0];
        next.splice(toIndex, 0, item);
        root.pinnedApps = next;
        root.save();
    }

    FileView {
        id: storage

        printErrors: false
        path: `${Paths.config}/dock.json`
        onLoaded: {
            try {
                const d = JSON.parse(text());
                if (typeof d.enabled === "boolean")
                    root.enabled = d.enabled;
                if (typeof d.wheelPosition === "string" && root.positions.includes(d.wheelPosition))
                    root.position = d.wheelPosition;
                if (Array.isArray(d.pinnedApps))
                    root.pinnedApps = d.pinnedApps.filter(x => typeof x === "string" && x.trim() !== "");
            } catch (e) {}
        }
    }
}
