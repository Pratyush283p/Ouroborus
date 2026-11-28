pragma Singleton

import ".."
import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.services
import qs.utils

Searcher {
    id: root

    readonly property string currentScheme: `${Colours.scheme} ${Colours.flavour}`
    readonly property string currentVariant: Colours.variant
    property bool loaded: false

    function ensureLoaded(): void {
        if (!loaded && !getSchemes.running)
            getSchemes.running = true;
    }

    function transformSearch(search: string): string {
        root.ensureLoaded();
        const prefix = `${GlobalConfig.launcher.actionPrefix}scheme`;
        if (search.startsWith(`${prefix} `))
            return search.slice(prefix.length + 1).trim();
        if (search.startsWith(prefix))
            return search.slice(prefix.length).trim();
        return search.trim();
    }

    function selector(item: var): string {
        if (!item) return "";
        if (item.name === "dynamic" || item.isDynamic)
            return `dynamic wallpaper material you ${item.flavour ?? ""}`.trim();
        return `${item.name ?? ""} ${item.flavour ?? ""}`.trim();
    }

    function reload(): void {
        if (loaded)
            getSchemes.running = true;
    }

    list: schemes.instances
    useFuzzy: GlobalConfig.launcher.useFuzzy?.schemes ?? false
    keys: ["name", "flavour"]
    weights: [0.9, 0.1]

    Variants {
        id: schemes

        Scheme {}
    }

    Process {
        id: getSchemes

        running: false
        command: ["caelestia", "scheme", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const schemeData = JSON.parse(text);
                    const list = Object.entries(schemeData).map(([name, f]) => Object.entries(f).map(([flavour, colours]) => ({
                                    name,
                                    flavour,
                                    colours
                                })));

                    const dynamicItems = [];
                    const staticItems = [];
                    for (const s of list) {
                        for (const f of s) {
                            if (f.name === "dynamic") {
                                f.isDynamic = true;
                                dynamicItems.push(f);
                            } else {
                                staticItems.push(f);
                            }
                        }
                    }

                    if (dynamicItems.length === 0) {
                        dynamicItems.push({
                            name: "dynamic",
                            flavour: "default",
                            isDynamic: true,
                            colours: {}
                        });
                    } else {
                        dynamicItems.sort((a, b) => a.flavour === "default" ? -1 : b.flavour === "default" ? 1 : a.flavour.localeCompare(b.flavour));
                    }

                    const sorted = staticItems.sort((a, b) => String(a.name + a.flavour).localeCompare(String(b.name + b.flavour)));
                    schemes.model = [...dynamicItems, ...sorted];
                    root.loaded = true;
                } catch (e) {
                    console.warn("Failed to parse scheme list:", e);
                }
            }
        }
    }

    component Scheme: QtObject {
        required property var modelData
        readonly property string name: modelData?.name ?? ""
        readonly property string flavour: modelData?.flavour ?? ""
        readonly property var colours: modelData?.colours ?? ({})
        readonly property bool isDynamic: modelData?.isDynamic ?? (name === "dynamic")

        function onClicked(list: var): void {
            list.screenState.launcher = false;
            Quickshell.execDetached(["caelestia", "scheme", "set", "-n", name, "-f", flavour || "default"]);
        }
    }
}
