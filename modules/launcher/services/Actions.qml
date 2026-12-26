pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.services
import qs.utils
import qs.modules.launcher

Searcher {
    id: root

    property var usage: ({})
    property var pendingWidgetScreenState: null
    property string pendingWidgetMonitor: ""

    function recordUse(id: string): void {
        const previous = root.usage[id];
        root.usage = Object.assign({}, root.usage, {
            [id]: { count: (previous?.count ?? 0) + 1, time: Date.now() }
        });
        usageStorage.setText(JSON.stringify(root.usage));
    }

    function recordAutocomplete(name: string): void {
        const action = variants.instances.find(item => item.command[0] === "autocomplete" && item.command[1] === name);
        if (action)
            recordUse(action.usageId);
    }

    function ranking(): var {
        const scores = Object.create(null);
        const now = Date.now();
        for (const action of variants.instances) {
            const record = root.usage[action.usageId];
            const count = record?.count ?? 0;
            const age = Math.max(0, now - (record?.time ?? 0));
            scores[action.usageId] = 1 + Math.log2(1 + count) + 8 * Math.exp(-age / (3 * 86400000));
        }
        return scores;
    }

    function transformSearch(search: string): string {
        return search.slice(GlobalConfig.launcher.actionPrefix.length);
    }

    list: variants.instances
    useFuzzy: GlobalConfig.launcher.useFuzzy.actions

    Timer {
        id: widgetPrepareTimer

        interval: 80
        onTriggered: {
            if (!widgetPrepareProc.running)
                widgetPrepareProc.running = true;
        }
    }

    Process {
        id: widgetPrepareProc

        command: ["python3", Quickshell.shellPath("scripts/widget-edit-workspace.py"), "--enter", root.pendingWidgetMonitor]
        stdout: StdioCollector {
            onStreamFinished: {
                const state = root.pendingWidgetScreenState;
                root.pendingWidgetScreenState = null;
                if (!state)
                    return;
                try {
                    state.widgetEditReturn = JSON.parse(text.trim());
                } catch (e) {
                    state.widgetEditReturn = null;
                }
                GlobalConfig.background.desktopWidgets.enabled = true;
                state.widgetEdit = true;
                state.launcher = false;
            }
        }
    }

    FileView {
        id: usageStorage

        path: Paths.state + "/launcher-command-usage.json"
        blockLoading: true
        blockWrites: true
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const data = JSON.parse(text());
                if (data && typeof data === "object" && !Array.isArray(data)) {
                    const valid = {};
                    for (const key of Object.keys(data)) {
                        const value = data[key];
                        if (key.startsWith("action:") && value && Number.isFinite(value.count) && value.count >= 0 && Number.isFinite(value.time))
                            valid[key] = value;
                    }
                    root.usage = valid;
                }
            } catch (err) {
                root.usage = {};
            }
        }
    }

    Variants {
        id: variants

        model: [
            {
                name: "Lock Theme",
                description: "Select SDDM lock screen theme",
                icon: "lock_clock",
                command: ["autocomplete", "lock"]
            },
            {
                name: "Task Manager",
                description: "See app resource use and end a task",
                icon: "monitor_heart",
                command: ["autocomplete", "tasks"]
            },
            {
                name: "OS Switcher",
                description: "Boot once into another OS and return on restart",
                icon: "swap_horiz",
                command: ["autocomplete", "os"]
            },
            {
                name: "Remote Access",
                description: "Stream desktop and games from anywhere via Tailscale + Sunshine",
                icon: "cast_connected",
                command: ["autocomplete", "remote"]
            },
            {
                name: "Random Wallpaper",
                description: "Apply a random wallpaper",
                icon: "shuffle",
                command: ["autocomplete", "random"]
            },
            {
                name: "Control Room",
                description: "Open Cybercenter sci-fi telemetry wall",
                icon: "radar",
                command: ["cybercenter"]
            },
            {
                name: "Clipboard",
                description: "Open Stashd clipboard manager",
                icon: "content_paste",
                command: ["stashd-toggle"]
            },
            ...GlobalConfig.launcher.actions.filter(a => (a.enabled ?? true) && (GlobalConfig.launcher.enableDangerousActions || !(a.dangerous ?? false)) && !(a.command?.[0] === "caelestia" && a.command?.[1] === "wallpaper" && a.command?.[2] === "-r") && (a.command?.[0] !== "autocomplete" || a.command?.[1] !== "gpu" || Config.launcher.enableSupergfxctl) && (a.command?.[0] !== "autocomplete" || a.command?.[1] !== "ai" || GlobalConfig.launcher.enableAiSearch))
        ]

        Action {}
    }

    component Action: QtObject {
        required property var modelData
        readonly property string name: modelData.name ? Tr.trMarked(modelData.name) : Tr.trCtx("Unnamed", "launcher action with no name")
        readonly property string desc: command[0] === "autocomplete" && command[1] === "calc" ? Tr.tr("Open the Qalculate! calculator") : modelData.description ? Tr.trMarked(modelData.description) : Tr.trCtx("No description", "launcher action with no description")
        readonly property string icon: modelData.icon ?? "help_outline"
        readonly property list<string> command: modelData.command ?? []
        readonly property string usageId: "action:" + JSON.stringify(Array.from(command))
        readonly property bool enabled: modelData.enabled ?? true
        readonly property bool dangerous: modelData.dangerous ?? false

        function onClicked(list: var): void {
            if (command.length === 0)
                return;

            root.recordUse(usageId);
            if (command[0] === "autocomplete" && command.length > 1) {
                if (command[1] === "calc") {
                    list.screenState.launcher = false;
                    Calculator.openGui();
                } else if (command[1] === "wallpaper") {
                    list.screenState.launcher = false;
                    Quickshell.execDetached([`${Paths.home}/.local/bin/skwd-wall-v2`]);
                } else if (command[1] === "random") {
                    Wallpapers.setRandom();
                    list.screenState.launcher = false;
                } else if (command[1] === "tasks") {
                    list.screenState.taskManager = true;
                    list.screenState.launcher = false;
                } else if (command[1] === "os") {
                    list.screenState.osSwitcher = true;
                    list.screenState.launcher = false;
                } else if (command[1] === "remote") {
                    list.screenState.remoteAccess = true;
                    list.screenState.launcher = false;
                } else {
                    list.search.text = `${GlobalConfig.launcher.actionPrefix}${command[1]} `;
                }
            } else if (command[0] === "caelestia" && command[1] === "wallpaper" && command[2] === "-r") {
                Wallpapers.setRandom();
                list.screenState.launcher = false;
            } else if (command[0] === "widgets") {
                const screen = list.screenState.modelData;
                const mon = Hypr.monitorFor(screen);
                root.pendingWidgetScreenState = list.screenState;
                root.pendingWidgetMonitor = mon?.name ?? screen?.name ?? "";
                list.screenState.launcher = false;
                widgetPrepareTimer.restart();
            } else if (command[0] === "cybercenter") {
                list.screenState.launcher = false;
                Quickshell.execDetached([
                    `${Paths.home}/.local/bin/kitty`,
                    "--class", "ouroborus-cybercenter",
                    "--title", "Ouroborus Control Room",
                    "-o", "font_family=JetBrains Mono Nerd Font",
                    "-o", "font_size=10.5",
                    "-o", "window_padding_width=8",
                    "-o", "confirm_os_window_close=0",
                    "-e", `${Paths.home}/.local/bin/cybercenter`
                ]);
            } else if (command[0] === "stashd-toggle") {
                list.screenState.launcher = false;
                Quickshell.execDetached([`${Paths.home}/.local/bin/stashd`, "toggle"]);
            } else if (["ocr", "lens", "colourpicker"].includes(command[0])) {
                list.screenState.launcher = false;
                // Lens ends in a browser, so it is handed the one picked in Nexus → Apps (nothing,
                // when none is, leaves it to xdg-open)
                const extra = command[0] === "lens" ? GlobalConfig.general.apps.browser : [];
                Quickshell.execDetached(["bash", `${Quickshell.shellDir}/assets/${command[0]}.sh`, ...extra]);
            } else {
                list.screenState.launcher = false;
                if (!SessionManager.exec(command))
                    Quickshell.execDetached(command);
            }
        }
    }
}
