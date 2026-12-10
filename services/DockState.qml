pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Singleton {
    id: root

    property bool enabled: false
    property string position: "bottom"
    property var pinnedApps: ["firefox", "foot", "code", "spotify"]

    function save(): void {
        storage.setText(JSON.stringify({
            enabled: root.enabled,
            position: root.position,
            pinnedApps: root.pinnedApps
        }));
    }

    function setPosition(pos: string): void {
        if (["top", "bottom", "left", "right"].includes(pos)) {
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
                if (typeof d.position === "string" && ["top", "bottom", "left", "right"].includes(d.position))
                    root.position = d.position;
                if (Array.isArray(d.pinnedApps))
                    root.pinnedApps = d.pinnedApps.filter(x => typeof x === "string" && x.trim() !== "");
            } catch (e) {}
        }
    }
}
