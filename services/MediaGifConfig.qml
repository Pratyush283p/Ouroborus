pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Singleton {
    id: root

    property real defaultMultiplier: 1.0
    property real customMultiplier: 1.0

    function save(): void {
        storage.setText(JSON.stringify({
            defaultMultiplier: root.defaultMultiplier,
            customMultiplier: root.customMultiplier
        }));
    }

    function setDefaultMultiplier(val: real): void {
        root.defaultMultiplier = Math.max(0.2, Math.min(3.0, Math.round(val * 10) / 10));
        root.save();
    }

    function setCustomMultiplier(val: real): void {
        root.customMultiplier = Math.max(0.2, Math.min(3.0, Math.round(val * 10) / 10));
        root.save();
    }

    FileView {
        id: storage

        printErrors: false
        path: `${Paths.data}/media_gif_speed.json`
        onLoaded: {
            try {
                const data = JSON.parse(text());
                if (typeof data.defaultMultiplier === "number")
                    root.defaultMultiplier = Math.max(0.2, Math.min(3.0, data.defaultMultiplier));
                if (typeof data.customMultiplier === "number")
                    root.customMultiplier = Math.max(0.2, Math.min(3.0, data.customMultiplier));
            } catch (e) {}
        }
        onLoadFailed: err => {
            if (err === FileViewError.FileNotFound)
                Qt.callLater(() => root.save());
        }
    }
}
