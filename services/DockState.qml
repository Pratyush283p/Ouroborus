pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Singleton {
    id: root

    property bool enabled: false
    property var pinnedApps: ["firefox", "foot", "code", "spotify"]

    function save(): void {
        storage.setText(JSON.stringify({
            enabled: root.enabled,
            pinnedApps: root.pinnedApps
        }));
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

    FileView {
        id: storage

        printErrors: false
        path: `${Paths.config}/dock.json`
        onLoaded: {
            try {
                const d = JSON.parse(text());
                if (typeof d.enabled === "boolean")
                    root.enabled = d.enabled;
                if (Array.isArray(d.pinnedApps))
                    root.pinnedApps = d.pinnedApps.filter(x => typeof x === "string" && x.trim() !== "");
            } catch (e) {}
        }
    }
}
