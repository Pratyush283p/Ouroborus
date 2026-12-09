pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Singleton {
    id: root

    property bool enabled: false
    property real scale: 1.0
    property real opacity: 0.92
    property real offsetX: 0.0
    property real offsetY: 0.0

    function save(): void {
        storage.setText(JSON.stringify({
            enabled: root.enabled,
            scale: root.scale,
            opacity: root.opacity,
            offsetX: root.offsetX,
            offsetY: root.offsetY
        }));
    }

    FileView {
        id: storage

        printErrors: false
        path: `${Paths.data}/depth_clock.json`
        onLoaded: {
            try {
                const d = JSON.parse(text());
                if (typeof d.enabled === "boolean") root.enabled = d.enabled;
                if (typeof d.scale === "number") root.scale = Math.max(0.5, Math.min(2.0, d.scale));
                if (typeof d.opacity === "number") root.opacity = Math.max(0.2, Math.min(1.0, d.opacity));
                if (typeof d.offsetX === "number") root.offsetX = Math.max(-0.4, Math.min(0.4, d.offsetX));
                if (typeof d.offsetY === "number") root.offsetY = Math.max(-0.35, Math.min(0.35, d.offsetY));
            } catch (e) {}
        }
        onLoadFailed: err => {
            if (err === FileViewError.FileNotFound)
                Qt.callLater(() => root.save());
        }
    }
}
