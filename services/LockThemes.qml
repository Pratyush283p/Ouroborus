pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.utils

Singleton {
    id: root

    readonly property string catalogPath: `${Paths.data}/lockthemes/themes.json`
    readonly property string statePath: `${Paths.data}/lockthemes/current.txt`

    property var list: []
    property string currentTheme: "orbital"
    property string selectedCategory: "All"

    // Variant dialog / section state
    property bool variantModalOpen: false
    property var selectedThemeForVariants: null

    readonly property var currentThemeData: {
        if (!list || list.length === 0) return null;
        for (let i = 0; i < list.length; i++) {
            let item = list[i];
            if (item.id === currentTheme) return item;
            if (item.hasVariants && item.variants) {
                if (item.variants.some(v => v.id === currentTheme)) {
                    return item;
                }
            }
            if (item.id === "genshin-time" && currentTheme.startsWith("genshin")) return item;
            if (item.id === "terraria-random" && currentTheme.startsWith("terraria")) return item;
        }
        return list[0];
    }

    readonly property string currentPreview: {
        if (currentTheme === "orbital") return Qt.resolvedUrl(`${Paths.data}/lockthemes/thumbnails/orbital.png`);
        if (currentTheme === "neo-orbital") return Qt.resolvedUrl(`${Paths.data}/lockthemes/thumbnails/neo-orbital.png`);
        if (currentTheme === "tape") return Qt.resolvedUrl(`${Paths.data}/lockthemes/thumbnails/tape.png`);
        let cur = currentThemeData;
        return cur ? (cur.preview || "") : "";
    }

    readonly property string currentGif: {
        if (currentTheme === "orbital") return Qt.resolvedUrl(`${Paths.data}/lockthemes/gifs/clockwork_orbital.gif`);
        if (currentTheme === "neo-orbital") return Qt.resolvedUrl(`${Paths.data}/lockthemes/gifs/neo_orbital.gif`);
        if (currentTheme === "tape") return Qt.resolvedUrl(`${Paths.data}/lockthemes/gifs/clockwork_tape.gif`);
        let cur = currentThemeData;
        return cur ? (cur.gif || "") : "";
    }

    readonly property var categories: [
        "All",
        "Clockwork",
        "Pixel Art",
        "Gaming & Anime",
        "Minimalist & Aesthetic"
    ]

    function isCurrent(item) {
        if (!item) return false;
        if (item.id === currentTheme) return true;
        if (item.hasVariants && item.variants) {
            return item.variants.some(v => v.id === currentTheme);
        }
        if (item.id === "genshin-time" && currentTheme.startsWith("genshin")) return true;
        if (item.id === "terraria-random" && currentTheme.startsWith("terraria")) return true;
        return false;
    }

    function currentVariantName(item) {
        if (!item) return "";
        if (item.hasVariants && item.variants) {
            let found = item.variants.find(v => v.id === currentTheme);
            if (found) return found.name;
        }
        if (item.id === "clockwork") {
            if (currentTheme === "orbital") return "Orbital";
            if (currentTheme === "neo-orbital") return "Neo-Brutalism";
            if (currentTheme === "tape") return "Tape";
        }
        if (item.id === "genshin-time") return "Time Dynamic";
        if (item.id === "terraria-random") return "Random Biome";
        return "";
    }

    function openVariantPicker(themeItem) {
        selectedThemeForVariants = themeItem || (list ? list.find(t => t.id === "clockwork") : null);
        variantModalOpen = true;
    }

    function closeVariantPicker() {
        variantModalOpen = false;
        selectedThemeForVariants = null;
    }

    function query(searchStr: string): var {
        let s = searchStr ? searchStr.trim().toLowerCase() : "";
        let res = list || [];
        if (selectedCategory && selectedCategory !== "All") {
            res = res.filter(item => item.category === selectedCategory);
        }
        if (!s) return res;
        return res.filter(item => {
            let match = (item.name && item.name.toLowerCase().includes(s)) ||
                        (item.id && item.id.toLowerCase().includes(s)) ||
                        (item.description && item.description.toLowerCase().includes(s)) ||
                        (item.category && item.category.toLowerCase().includes(s));
            if (!match && item.hasVariants && item.variants) {
                match = item.variants.some(v => (v.name && v.name.toLowerCase().includes(s)) || (v.id && v.id.toLowerCase().includes(s)));
            }
            return match;
        });
    }

    function applyTheme(themeId) {
        if (!themeId) return;
        currentTheme = themeId;
        Quickshell.execDetached(["sddm-theme", themeId]);
        closeVariantPicker();
    }

    function testTheme(themeId) {
        if (!themeId) return;
        Quickshell.execDetached(["sddm-theme", "-t", themeId]);
    }

    function getTheme(themeId: string) {
        if (!list) return null;
        for (let i = 0; i < list.length; i++) {
            let item = list[i];
            if (item.id === themeId) return item;
            if (item.hasVariants && item.variants) {
                let v = item.variants.find(x => x.id === themeId);
                if (v) return v;
            }
        }
        return null;
    }

    FileView {
        id: catalogView
        path: root.catalogPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.list = JSON.parse(text().trim());
            } catch(e) {
                console.error("LockThemes catalog parse error:", e);
            }
        }
    }

    FileView {
        id: stateView
        path: root.statePath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let t = text().trim();
            if (t) {
                root.currentTheme = t;
            }
        }
    }

    IpcHandler {
        target: "lockThemes"

        function openPicker(): void {
            root.openVariantPicker(root.getTheme("clockwork"));
        }

        function closePicker(): void {
            root.closeVariantPicker();
        }

        function apply(themeId: string): void {
            root.applyTheme(themeId);
        }
    }
}
