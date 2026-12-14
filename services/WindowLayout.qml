pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.utils

Singleton {
    id: root

    property bool floating: false
    readonly property string managedTag: "ouroborus-window-layout"
    property bool allWindows: true
    property var openedWindows: new Set()

    function setFloating(enabled: bool): void {
        if (enabled === root.floating)
            return;
        root.floating = enabled;
        storage.setText(enabled ? "floating\n" : "tiled\n");
        root.allWindows = true;
        updateTimer.restart();
    }

    function updateWindows(clients: var, all: bool, opened: var): void {
        const commands = [];
        const placements = new Map();
        for (const client of clients) {
            if (client.floating && client.tags?.includes(root.managedTag)) {
                const workspace = client.workspace?.name;
                placements.set(workspace, (placements.get(workspace) ?? 0) + 1);
            }
        }
        for (const client of clients) {
            if (!/^0x[0-9a-f]+$/i.test(client.address) || !client.mapped || client.hidden
                || client.pinned || client.fullscreen !== 0 || (client.grouped?.length ?? 0) > 0)
                continue;

            const address = `address:${client.address}`;
            const managed = client.tags?.includes(root.managedTag) ?? false;
            if (root.floating) {
                if ((!all && !opened.has(client.address)) || client.floating || managed)
                    continue;

                commands.push(root.floatCommand(address, true), root.tagCommand(address, true));
                const monitor = Hyprctl.monitors.find(m => m.id === client.monitor);
                if (monitor) {
                    const workspace = client.workspace?.name ?? monitor.name;
                    const offset = placements.get(workspace) ?? 0;
                    root.placeWindow(commands, address, monitor, offset);
                    placements.set(workspace, offset + 1);
                }
            } else if (managed) {
                if (client.floating)
                    commands.push(root.floatCommand(address, false));
                commands.push(root.tagCommand(address, false));
            }
        }
        if (commands.length) {
            applyBatch.command = ["hyprctl", "--batch", commands.join(";")];
            applyBatch.running = true;
        }
    }

    function floatCommand(address: string, enabled: bool): string {
        return Hypr.usingLua
            ? `dispatch hl.dsp.window.float({window="${address}",action="${enabled ? "set" : "unset"}"})`
            : `dispatch ${enabled ? "setfloating" : "settiled"} ${address}`;
    }

    function tagCommand(address: string, enabled: bool): string {
        const tag = (enabled ? "+" : "-") + root.managedTag;
        return Hypr.usingLua ? `dispatch hl.dsp.window.tag({window="${address}",tag="${tag}"})`
            : `dispatch tagwindow ${tag} ${address}`;
    }

    function placeWindow(commands: var, address: string, monitor: var, offset: int): void {
        const rotated = monitor.transform % 2 === 1;
        const [left, top, right, bottom] = monitor.reserved ?? [0, 0, 0, 0];
        const width = (rotated ? monitor.height : monitor.width) / monitor.scale - left - right;
        const height = (rotated ? monitor.width : monitor.height) / monitor.scale - top - bottom;
        const w = Math.round(width * 0.68);
        const h = Math.round(height * 0.72);
        // A small offset keeps windows from completely covering each other when switching modes.
        const shift = (offset % 5 - 2) * Math.min(24, height * 0.035);
        const x = Math.round(monitor.x + left + (width - w) / 2 + shift);
        const y = Math.round(monitor.y + top + (height - h) / 2 + shift);
        if (Hypr.usingLua) {
            commands.push(`dispatch hl.dsp.window.resize({window="${address}",x=${w},y=${h},relative=false})`);
            commands.push(`dispatch hl.dsp.window.move({window="${address}",x=${x},y=${y},relative=false})`);
        } else {
            commands.push(`dispatch resizewindowpixel exact ${w} ${h},${address}`);
            commands.push(`dispatch movewindowpixel exact ${x} ${y},${address}`);
        }
    }

    FileView {
        id: storage

        path: Paths.config + "/window-layout"
        printErrors: false
        onLoaded: {
            root.floating = text().trim() === "floating";
            updateTimer.restart();
        }
        onLoadFailed: updateTimer.restart()
    }

    Connections {
        function onRawEvent(event: HyprlandEvent): void {
            if (root.floating && event.name === "openwindow") {
                root.openedWindows.add("0x" + event.data.split(",")[0].replace(/^0x/, ""));
                updateTimer.restart();
            } else if (!root.floating && event.name === "fullscreen" && event.data === "0") {
                // Fullscreen windows keep their state when switching modes. Restore them on exit.
                updateTimer.restart();
            }
        }

        target: Hyprland
    }

    Timer {
        id: updateTimer

        interval: 100
        onTriggered: {
            if (applyBatch.running || inventory.running)
                restart();
            else
                inventory.running = true;
        }
    }

    Process {
        id: applyBatch
    }

    Process {
        id: inventory

        command: ["hyprctl", "-j", "clients"]
        stdout: StdioCollector {
            onStreamFinished: {
                const all = root.allWindows;
                const opened = root.openedWindows;
                root.allWindows = false;
                root.openedWindows = new Set();
                try {
                    root.updateWindows(JSON.parse(text), all, opened);
                } catch (err) {
                    console.warn("Could not apply the window layout:", err);
                }
            }
        }
    }
}
