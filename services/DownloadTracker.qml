pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.Services
import qs.services
import qs.utils

Singleton {
    id: root

    property bool isDownloading: false
    property var activeItem: null

    property string lastName: ""
    property real lastSize: 0
    property string lastDir: `${Paths.home}/Downloads`
    property string lastKind: "browser"
    property real completedTime: 0
    property bool dismissed: false

    readonly property bool hasRecent: root.lastName !== ""
    readonly property bool showDownload: root.isDownloading || (root.hasRecent && !root.dismissed)

    // Centralized progress & speed figures updated live by monitor process
    property real currentDone: 0
    property real currentTotal: 0
    property real currentSpeed: 0
    property real currentProgress: -1
    property int currentPercent: -1
    property int currentRemainingSeconds: 0

    readonly property string etaString: {
        if (!root.isDownloading || root.currentSpeed <= 0)
            return "";
        if (root.currentRemainingSeconds > 0) {
            if (root.currentRemainingSeconds < 60)
                return `${root.currentRemainingSeconds}s left`;
            const m = Math.floor(root.currentRemainingSeconds / 60);
            const s = root.currentRemainingSeconds % 60;
            return `${m}m ${s}s left`;
        }
        return "";
    }

    function dismiss(): void {
        root.dismissed = true;
        root.lastName = "";
        root.lastSize = 0;
        root.saveState();
    }

    function openDownloadsFolder(): void {
        Quickshell.execDetached(["xdg-open", root.lastDir || `${Paths.home}/Downloads`]);
    }

    function saveState(): void {
        const data = JSON.stringify({
            lastName: root.lastName,
            lastSize: root.lastSize,
            lastDir: root.lastDir,
            lastKind: root.lastKind,
            completedTime: root.completedTime,
            dismissed: root.dismissed
        });
        Qt.callLater(() => storage.setText(data));
    }

    function loadState(text: string): void {
        try {
            const data = JSON.parse(text);
            if (data && typeof data === "object") {
                if (typeof data.lastName === "string")
                    root.lastName = data.lastName;
                if (typeof data.lastSize === "number")
                    root.lastSize = data.lastSize;
                if (typeof data.lastDir === "string")
                    root.lastDir = data.lastDir;
                if (typeof data.lastKind === "string")
                    root.lastKind = data.lastKind;
                if (typeof data.completedTime === "number")
                    root.completedTime = data.completedTime;
                if (typeof data.dismissed === "boolean")
                    root.dismissed = data.dismissed;
            }
        } catch (e) {
            console.warn(lc, `Unable to parse download tracker state: ${e}`);
        }
    }

    LoggingCategory {
        id: lc

        name: "caelestia.qml.services.downloadtracker"
        defaultLogLevel: LoggingCategory.Warning
    }

    FileView {
        id: storage

        printErrors: false
        path: `${Paths.data}/last_download.json`
        onLoaded: root.loadState(text())
        onLoadFailed: err => {
            if (err === FileViewError.FileNotFound)
                Qt.callLater(() => setText("{}"));
        }
    }

    // Global Universal Download Monitor (watches ANY drive, /mnt/Home, ~, Steam, browsers)
    Process {
        id: monitorProcess

        command: ["python3", "-u", Quickshell.shellPath("scripts/caelestia-download-monitor.py")]
        running: true
        stdout: SplitParser {
            onRead: data => {
                const line = data.trim();
                if (!line) return;
                try {
                    const info = JSON.parse(line);
                    if (info && typeof info === "object") {
                        const wasActive = root.isDownloading;
                        root.isDownloading = Boolean(info.active);
                        root.currentDone = Number(info.done) || 0;
                        root.currentTotal = Number(info.total) || 0;
                        root.currentSpeed = Number(info.speed) || 0;
                        root.currentProgress = Number(info.progress) ?? -1;
                        root.currentPercent = Number(info.percent) ?? -1;
                        root.currentRemainingSeconds = Number(info.remainingSeconds) || 0;
                        if (info.name)
                            root.lastName = String(info.name);
                        if (info.dir)
                            root.lastDir = String(info.dir);
                        if (info.kind)
                            root.lastKind = String(info.kind);
                        if (info.active)
                            root.dismissed = false;
                        root.activeItem = info;

                        if (wasActive && !root.isDownloading) {
                            root.completedTime = Date.now();
                            root.saveState();
                        }
                    }
                } catch (e) {
                    console.warn(lc, `Failed to parse download monitor output: ${e}`);
                }
            }
        }
    }
}
