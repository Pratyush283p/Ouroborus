pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Singleton {
    id: root

    property bool enabled: false
    property var providers: []
    property date lastChecked: new Date(0)
    property bool failed: false
    readonly property bool refreshing: reader.running

    function setEnabled(value: bool): void {
        root.enabled = value;
        storage.setText(value ? "enabled\n" : "disabled\n");
    }

    function refresh(force: bool): void {
        if (root.enabled && !reader.running && (force || Date.now() - root.lastChecked.getTime() >= 300000))
            reader.running = true;
    }

    FileView {
        id: storage

        path: Paths.config + "/dashboard-ai-usage"
        printErrors: false
        onLoaded: root.enabled = text().trim() === "enabled"
    }

    Process {
        id: reader

        command: ["python3", Quickshell.shellPath("scripts/ai-usage.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                root.lastChecked = new Date();
                try {
                    const result = JSON.parse(text);
                    if (!Array.isArray(result))
                        throw new Error("Invalid AI usage response");
                    root.providers = result;
                    root.failed = false;
                } catch (err) {
                    root.failed = true;
                }
            }
        }
    }
}
