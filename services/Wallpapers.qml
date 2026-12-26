pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.Models
import qs.services
import qs.utils
import M3Shapes

Searcher {
    id: root

    readonly property string currentNamePath: `${Paths.state}/wallpaper/path.txt`
    readonly property list<string> smartArg: GlobalConfig.services.smartScheme ? [] : ["--no-smart"]
    readonly property string fallback: Quickshell.shellPath("assets/wallpaper.webp")

    property bool showPreview: false
    readonly property string current: showPreview ? previewPath : actualCurrent
    property string previewPath
    property string actualCurrent
    readonly property bool currentResolved: skwdCurrentResolved && legacyCurrentResolved
    property bool skwdCurrentResolved: false
    property bool legacyCurrentResolved: false
    property bool previewColourLock
    property bool pendingPreviewClear

    readonly property var shapes: [MaterialShape.Circle, MaterialShape.Square, MaterialShape.Diamond, MaterialShape.ClamShell, MaterialShape.Pentagon, MaterialShape.Gem, MaterialShape.Clover4Leaf, MaterialShape.SoftBurst, MaterialShape.Cookie6Sided]

    property var propertiesCache: ({})

    // Live Wallpaper Settings
    property bool disableAnimations: false // default: false = animations enabled
    property int animationDuration: 500 // ms, 1..2000
    readonly property bool animsEnabled: !root.disableAnimations

    property bool behaviorEnabled: true
    property bool batteryLimitEnabled: true
    property int batteryLimit: 40
    property bool pauseOnFullscreen: true
    property bool pauseOnGameMode: true
    property bool pauseWhenCovered: true
    property int maxFps: 30
    property bool settingsLoaded: false

    function setRandom(): void {
        chooseRandom(false);
    }

    function setRandomFromSettings(): void {
        chooseRandom(true);
    }

    function chooseRandom(fromSettings: bool): void {
        let candidates = [];
        if (allEntries && allEntries.length > 0) {
            for (let i = 0; i < allEntries.length; i++) {
                let p = allEntries[i].path;
                if (p && !p.includes("/.thumbs/")) {
                    candidates.push(p);
                }
            }
        }
        if (candidates.length === 0) {
            if (wallpapers.entries) {
                for (let i = 0; i < wallpapers.entries.length; i++) {
                    candidates.push(wallpapers.entries[i].path);
                }
            }
            if (liveWallpapers.entries) {
                for (let i = 0; i < liveWallpapers.entries.length; i++) {
                    let p = liveWallpapers.entries[i].path;
                    if (isVideoPath(p) && !p.includes("/.thumbs/")) {
                        candidates.push(p);
                    }
                }
            }
        }

        if (candidates.length > 0) {
            let filtered = candidates.filter(p => p !== actualCurrent);
            let pool = filtered.length > 0 ? filtered : candidates;
            let randomIndex = Math.floor(Math.random() * pool.length);
            queueWallpaper(pool[randomIndex], fromSettings);
        } else {
            const liveDir = Quickshell.env("CAELESTIA_LIVE_WALLPAPERS_DIR") || (Paths.wallsdir.substring(0, Paths.wallsdir.lastIndexOf('/')) + "/Live-Wallpapers");
            const cfgPath = `${Quickshell.env("XDG_CONFIG_HOME") || Paths.home + "/.config"}/skwd-wall-v2/config.json`;
            Quickshell.execDetached([
                "python3",
                Quickshell.shellPath("scripts/skwd-apply-wallpaper.py"),
                "--random",
                Paths.wallsdir,
                liveDir,
                Paths.data,
                cfgPath,
                actualCurrent || "",
                ...(fromSettings ? ["--settings-transition"] : [])
            ]);
        }
    }

    function setWallpaper(path: string): void {
        queueWallpaper(path, false);
    }

    function setWallpaperFromSettings(path: string): void {
        queueWallpaper(path, true);
    }

    function queueWallpaper(path: string, fromSettings: bool): void {
        const clean = path.startsWith("file://") ? Paths.toLocalFile(path) : path;
        if (!clean)
            return;

        applyProc.pendingPath = clean;
        applyProc.pendingSettingsTransition = fromSettings;
        if (!applyProc.running)
            applyProc.startPending();
    }

    FileView {
        id: liveSettingsView
        path: `${Paths.config}/Wallpaper_Settings.json`
        watchChanges: true
        printErrors: false
        onLoaded: {
            try {
                const data = JSON.parse(text().trim());
                if (data.disableAnimations !== undefined) root.disableAnimations = data.disableAnimations;
                else root.disableAnimations = false;
                if (data.animationDuration !== undefined) {
                    const v = Number(data.animationDuration);
                    root.animationDuration = Number.isFinite(v) ? Math.max(1, Math.min(2000, v)) : 500;
                } else {
                    root.animationDuration = 500;
                }
                if (data.behaviorEnabled !== undefined) root.behaviorEnabled = data.behaviorEnabled;
                if (data.batteryLimitEnabled !== undefined) root.batteryLimitEnabled = data.batteryLimitEnabled;
                if (data.batteryLimit !== undefined) root.batteryLimit = data.batteryLimit;
                if (data.pauseOnFullscreen !== undefined) root.pauseOnFullscreen = data.pauseOnFullscreen;
                if (data.pauseOnGameMode !== undefined) root.pauseOnGameMode = data.pauseOnGameMode;
                if (data.pauseWhenCovered !== undefined) root.pauseWhenCovered = data.pauseWhenCovered;
                else root.pauseWhenCovered = true;
                if (data.maxFps !== undefined) {
                    const fps = Number(data.maxFps);
                    root.maxFps = Number.isFinite(fps) ? Math.max(0, Math.min(60, Math.round(fps))) : 30;
                } else {
                    root.maxFps = 30;
                }
            } catch(e) {
                root.disableAnimations = false;
                root.animationDuration = 500;
            }
            root.settingsLoaded = true;
        }
        onLoadFailed: err => {
            root.settingsLoaded = true;
            if (err === FileViewError.FileNotFound) {
                Qt.callLater(() => root.saveSettings());
            }
        }
    }

    function saveSettings() {
        let data = {
            disableAnimations: root.disableAnimations,
            animationDuration: root.animationDuration,
            behaviorEnabled: root.behaviorEnabled,
            batteryLimitEnabled: root.batteryLimitEnabled,
            batteryLimit: root.batteryLimit,
            pauseOnFullscreen: root.pauseOnFullscreen,
            pauseOnGameMode: root.pauseOnGameMode,
            pauseWhenCovered: root.pauseWhenCovered,
            maxFps: root.maxFps
        };
        liveSettingsView.setText(JSON.stringify(data, null, 4));
    }

    FileView {
        id: propsFileView
        path: `${Paths.home}/.cache/caelestia/wallpaper_properties.json`
        watchChanges: true
        printErrors: false
        onLoaded: {
            try {
                root.propertiesCache = JSON.parse(text().trim());
            } catch(e) {}
        }
    }

    function getCategoryFor(w: FileSystemEntry): string {
        const liveDir = Quickshell.env("CAELESTIA_LIVE_WALLPAPERS_DIR") || (Paths.wallsdir.substring(0, Paths.wallsdir.lastIndexOf('/')) + "/Live-Wallpapers");
        if (w.parentDir.startsWith(Paths.wallsdir)) {
            let category = w.parentDir.slice(Paths.wallsdir.length + 1);
            if (category.includes("/"))
                category = category.slice(0, category.indexOf("/"));
            return category;
        } else if (w.parentDir.startsWith(liveDir)) {
            let category = w.parentDir.slice(liveDir.length + 1);
            if (category.includes("/"))
                category = category.slice(0, category.indexOf("/"));
            return category;
        } else {
            let category = w.parentDir.split("/").pop();
            return category;
        }
    }

    function isVideoPath(path: string): bool {
        return typeof path === "string" && /\.(mp4|mkv|webm|avi|mov)$/i.test(path);
    }

    function cleanWallpaperPath(path: string): string {
        return String(path || "").replace(/^file:\/\//, "");
    }

    function videoThumbSource(path: string): string {
        const clean = cleanWallpaperPath(path);
        if (!clean || !isVideoPath(clean))
            return "";

        const fileName = clean.split("/").pop();
        return fileName ? `${Paths.cache}/live_thumbs/${fileName}.jpg` : "";
    }

    function playbackPath(path: string): string {
        const clean = cleanWallpaperPath(path);
        if (!clean)
            return clean;
        const entry = propertiesCache[clean] || propertiesCache[path];
        if (entry && entry.playback)
            return cleanWallpaperPath(entry.playback);
        return clean;
    }

    function hasPlaybackCache(path: string): bool {
        const clean = cleanWallpaperPath(path);
        if (!clean)
            return false;
        const entry = propertiesCache[clean] || propertiesCache[path];
        return !!(entry && entry.playback);
    }

    function ensurePlaybackCache(path: string): void {
        const clean = cleanWallpaperPath(path);
        if (!isVideoPath(clean) || hasPlaybackCache(clean) || transcodeProc.running)
            return;
        transcodeProc.filePath = clean;
        transcodeProc.running = true;
    }

    Process {
        id: applyProc

        property string pendingPath
        property string requestedPath
        property bool pendingSettingsTransition
        property bool settingsTransition

        function startPending(): void {
            if (!pendingPath)
                return;
            requestedPath = pendingPath;
            settingsTransition = pendingSettingsTransition;
            pendingPath = "";
            running = true;
        }

        command: ["python3", Quickshell.shellPath("scripts/skwd-apply-wallpaper.py"),
            requestedPath, Paths.data, `${Quickshell.env("XDG_CONFIG_HOME") || Paths.home + "/.config"}/skwd-wall-v2/config.json`,
            ...(settingsTransition ? ["--settings-transition"] : [])]
        stderr: StdioCollector {
            id: applyErrors
        }
        onExited: code => {
            if (code === 0) {
                root.actualCurrent = requestedPath;
                root.ensurePlaybackCache(requestedPath);
                Colours.reloadSkwdColors();
            } else {
                console.warn("Wallpaper application failed:", applyErrors.text.trim());
            }
            root.previewColourLock = false;
            root.stopPreview();
            Qt.callLater(() => applyProc.startPending());
        }
    }

    FileView {
        id: cropsView

        path: `${Paths.data}/wallpaper_crops.json`
        watchChanges: true
        printErrors: false
        blockLoading: true
        onFileChanged: reload()
    }

    FileView {
        path: `${Quickshell.env("XDG_CACHE_HOME") || Paths.home + "/.cache"}/skwd-wall-v2/last-wallpaper.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const path = JSON.parse(text()).path;
                if (!path)
                    return;
                let original = path;
                try {
                    const crops = JSON.parse(cropsView.text());
                    original = Object.keys(crops).find(key => crops[key]?.croppedPath === path) || path;
                } catch (e) {}
                root.actualCurrent = original;
            } catch (e) {
                return;
            } finally {
                root.skwdCurrentResolved = true;
            }
        }
        onLoadFailed: root.skwdCurrentResolved = true
    }

    function preview(path: string): void {
        if (!path) {
            stopPreview();
            return;
        }
        if (showPreview && previewPath === path)
            return;

        ensurePlaybackCache(path);
        previewPath = path;
        showPreview = true;

        if (Colours.scheme === "dynamic") {
            if (getPreviewColoursProc.running) {
                getPreviewColoursProc.running = false;
            }
            Qt.callLater(() => {
                if (showPreview && previewPath === path && Colours.scheme === "dynamic") {
                    getPreviewColoursProc.running = true;
                }
            });
        }
    }

    function stopPreview(): void {
        showPreview = false;
        if (previewColourLock)
            pendingPreviewClear = true;
        else
            Colours.showPreview = false;
    }

    onPreviewColourLockChanged: {
        if (!previewColourLock && pendingPreviewClear)
            Colours.showPreview = false;
    }

    function refreshWallpapers(): void {
        refreshProc.running = true;
    }

    Process {
        id: transcodeProc
        property string filePath: ""
        command: [`${Paths.home}/.local/bin/update-caelestia-live-thumbs`, "--file", filePath, Paths.wallsdir, liveWallpapers.path]
        onRunningChanged: {
            if (!running && filePath)
                propsFileView.reload();
        }
    }

    Process {
        id: refreshProc
        command: [`${Paths.home}/.local/bin/update-caelestia-live-thumbs`, Paths.wallsdir, liveWallpapers.path]
        onRunningChanged: {
            if (!running) {
                let oldPath = liveWallpapers.path;
                let oldPath2 = wallpapers.path;
                let oldPropsPath = propsFileView.path;

                liveWallpapers.path = "";
                wallpapers.path = "";
                propsFileView.path = "";

                Qt.callLater(() => {
                    liveWallpapers.path = oldPath;
                    wallpapers.path = oldPath2;
                    propsFileView.path = oldPropsPath;
                });
            }
        }
    }

    property int filterMode: 2 // Default to All (Static + Live)
    property string colorFilter: "" // "", "red", "orange", "yellow", "green", "blue", "purple", "pink", "white", "black"

    function cycleFilterMode(reverse = false): void {
        const order = [2, 0, 1]; // 2: All, 0: Static, 1: Live
        let idx = order.indexOf(filterMode);
        if (idx === -1)
            idx = 0;
        if (reverse) {
            idx = (idx - 1 + order.length) % order.length;
        } else {
            idx = (idx + 1) % order.length;
        }
        filterMode = order[idx];
    }

    function cycleColorFilter(reverse = false): void {
        const colors = ["", "red", "orange", "yellow", "green", "blue", "purple", "pink", "white", "black"];
        let idx = colors.indexOf(colorFilter);
        if (idx === -1)
            idx = 0;
        if (reverse) {
            idx = (idx - 1 + colors.length) % colors.length;
        } else {
            idx = (idx + 1) % colors.length;
        }
        colorFilter = colors[idx];
    }

    function matchesColor(path: string, filter: string): bool {
        if (!filter || filter === "" || filter === "all")
            return true;
        let cleanPath = String(path).replace(/^file:\/\//, "");
        let entry = propertiesCache[cleanPath] || propertiesCache[path];
        if (!entry || typeof entry === "string")
            return false;
        if (entry.color === filter)
            return true;
        if (entry.colors && Array.isArray(entry.colors)) {
            if (entry.colors.includes(filter)) return true;
        }
        return false;
    }

    property var allEntries: {
        let arr = [];
        const _wc = wallpapers.count;
        const _lc = liveWallpapers.count;
        if (filterMode === 0 || filterMode === 2) {
            if (wallpapers.entries) {
                for (let i = 0; i < wallpapers.entries.length; i++) {
                    let entry = wallpapers.entries[i];
                    if (matchesColor(entry.path, colorFilter)) {
                        arr.push(entry);
                    }
                }
            }
        }
        if (filterMode === 1 || filterMode === 2) {
            if (liveWallpapers.entries) {
                for (let i = 0; i < liveWallpapers.entries.length; i++) {
                    let entry = liveWallpapers.entries[i];
                    if (isVideoPath(entry.path) && !entry.path.includes("/.thumbs/")) {
                        if (matchesColor(entry.path, colorFilter)) {
                            arr.push(entry);
                        }
                    }
                }
            }
        }
        return arr;
    }

    list: allEntries
    key: "relativePath"
    useFuzzy: GlobalConfig.launcher.useFuzzy.wallpapers
    extraOpts: useFuzzy ? ({}) : ({
            forward: false
        })

    IpcHandler {
        function get(): string {
            return root.actualCurrent;
        }

        function set(path: string): void {
            root.setWallpaper(path);
        }

        function list(): string {
            return root.list.map(w => w.path).join("\n");
        }

        target: "wallpaper"
    }

    FileView {
        path: root.currentNamePath
        printErrors: false
        onLoaded: {
            if (!root.actualCurrent)
                root.actualCurrent = text().trim() || root.fallback;
            root.legacyCurrentResolved = true;
        }
        onLoadFailed: {
            if (!root.actualCurrent)
                root.actualCurrent = root.fallback;
            root.legacyCurrentResolved = true;
        }
    }

    FileSystemModel {
        id: wallpapers

        recursive: true
        path: Paths.wallsdir
        filter: FileSystemModel.Images
    }

    FileSystemModel {
        id: liveWallpapers

        recursive: true
        path: Quickshell.env("CAELESTIA_LIVE_WALLPAPERS_DIR") || (Paths.wallsdir.substring(0, Paths.wallsdir.lastIndexOf('/')) + "/Live-Wallpapers")
        filter: FileSystemModel.Files
    }

    Process {
        id: getPreviewColoursProc

        command: ["caelestia", "wallpaper", "-p", root.previewPath, ...root.smartArg]
        stdout: StdioCollector {
            onStreamFinished: {
                Colours.load(text, true);
                Colours.showPreview = true;
            }
        }
    }
}
