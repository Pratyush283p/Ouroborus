pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.utils

Singleton {
    id: root

    readonly property string wallpaper: {
        const path = Wallpapers.actualCurrent;
        return path.startsWith("file:") ? Paths.toLocalFile(path) : path;
    }
    readonly property bool ready: fileReadable && Wallpapers.currentResolved && wallpaper !== ""
    readonly property var entries: !ready ? [] : hasFile ? layouts[wallpaper] ?? [] : legacyEntries.values
    readonly property var legacyEntries: GlobalConfig.background.desktopWidgets.entries

    property bool fileReadable: false
    property bool hasFile: false
    property var layouts: ({})

    function migrate(): void {
        if (!ready || hasFile)
            return;
        // Keep the existing desktop on the wallpaper it was configured against.
        save(legacyEntries.values.map(entry => ({
            id: entry.id, type: entry.type, enabled: entry.enabled,
            col: entry.col, row: entry.row, right: entry.right
        })));
    }

    function save(values: var): void {
        if (!ready)
            return;
        layouts = Object.assign({}, layouts, { [wallpaper]: values });
        hasFile = true;
        storage.setText(JSON.stringify(layouts, null, 2) + "\n");
    }

    function add(id: string, type: string): void {
        save(entries.concat([{ id, type, enabled: true, col: -1, row: -1, right: false }]));
    }

    function update(index: int, changes: var): void {
        if (index >= 0 && index < entries.length)
            save(entries.map((entry, i) => i === index ? Object.assign({}, entry, changes) : entry));
    }

    function remove(index: int): void {
        if (index >= 0 && index < entries.length)
            save(entries.filter((_, i) => i !== index));
    }

    function move(from: int, to: int): void {
        if (from < 0 || to < 0 || from >= entries.length || to >= entries.length)
            return;
        const next = entries.slice();
        next.splice(to, 0, next.splice(from, 1)[0]);
        save(next);
    }

    onReadyChanged: migrate()

    FileView {
        id: storage

        path: Paths.config + "/desktop-widget-layouts.json"
        blockWrites: true
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const data = JSON.parse(text());
                if (!data || Array.isArray(data) || typeof data !== "object" || !Object.values(data).every(Array.isArray))
                    throw new Error("Invalid wallpaper widget layouts");
                root.layouts = data;
                root.hasFile = true;
                root.fileReadable = true;
            } catch (err) {
                console.warn("Could not read wallpaper widget layouts:", err);
            }
        }
        onLoadFailed: error => {
            root.fileReadable = error === FileViewError.FileNotFound;
            if (!root.fileReadable)
                console.warn("Could not read wallpaper widget layouts:", error);
        }
        onSaveFailed: error => console.warn("Could not save wallpaper widget layouts:", error)
    }
}
