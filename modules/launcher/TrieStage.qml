pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.launcher.services

Item {
    id: root

    required property ScreenState screenState
    default property alias content: scene.data

    readonly property string prefix: GlobalConfig.launcher.actionPrefix
    readonly property string query: field.text
    readonly property bool commands: query.startsWith(prefix)
    readonly property string actionQuery: commands ? query.slice(prefix.length) : ""
    readonly property string command: actionQuery.split(" ")[0].toLowerCase()
    readonly property string argument: actionQuery.slice(command.length).trim()
    readonly property bool expandedCommand: /^(calc|b|ai|gpu|ssh|scheme|variant|lock|locktheme|task|tasks|taskmanager|os|osswitcher|switchos|boot|remote|remoteaccess|sunshine|tailscale|stream|moonlight|random)$/.test(command) && actionQuery.includes(" ")
    readonly property var commandContext: ({ screenState, search: field })
    readonly property var entries: commands ? commandEntries() : Apps.search("").map(adapt)
    property string settledQuery: ""
    property int debounce: 70
    property string hints
    property var keyHandler
    property var wheelHandler
    property real shown: 0
    property bool launching
    property string evaluatedQuery
    property string openedCommand
    readonly property bool mirrored: LauncherPlacement.fromRight
    readonly property real freeW: Math.max(1, Math.min(width - 40, 1200))
    readonly property real freeL: 8
    readonly property real freeT: 20
    readonly property real freeH: height - 42
    readonly property real cy: height * ({ top: 0.30, center: 0.50, bottom: 0.70 })[LauncherPlacement.heightSlot]
    readonly property string themeId: "zen"
    readonly property color light: "#f8f5ff"
    readonly property color accent: Colours.palette.m3primary
    readonly property color accent2: Colours.palette.m3secondary
    readonly property color danger: Colours.palette.m3error
    readonly property string bodyFont: Tokens.font.mono.family || "monospace"
    readonly property string uiFont: bodyFont
    readonly property string monoFont: bodyFont
    readonly property string displayFont: bodyFont
    readonly property bool upper: false
    readonly property real labelSpacing: 1

    function adapt(entry: var): var {
        return {
            id: entry.id, name: entry.name, icon: entry.icon, comment: entry.comment,
            genericName: entry.genericName, keywords: entry.keywords, command: entry.command,
            terminal: entry.runInTerminal, actions: entry.actions ?? [], entry
        };
    }

    function asCommand(entry: var, index: int): var {
        return {
            id: entry.usageId ?? ("command-" + index + "-" + entry.name),
            name: entry.name,
            icon: entry.icon ?? "system-run",
            comment: entry.desc ?? "",
            keywords: entry.command ?? [],
            actions: [],
            terminal: false,
            commandIcon: true,
            run: () => {
                if (entry.usageId && entry.command[0] === "autocomplete")
                    root.openedCommand = entry.command[1];
                entry.onClicked(commandContext);
            }
        };
    }

    function commandEntries(): var {
        if (!expandedCommand) {
            const actions = Actions.query(prefix);
            return actions.filter((action, index) => actions.findIndex(other => other.name === action.name) === index).map(asCommand);
        }
        const result = (name, desc, run) => [{ id: "result-" + command, name, comment: desc, icon: "functions", keywords: [], command: [command === "calc" ? "calculator" : command], actions: [], terminal: false, commandIcon: true, run }];
        switch (command) {
        case "calc":
            return result(Calculator.rawResult || Calculator.error || (argument ? Tr.tr("Calculating…") : Tr.tr("Calculator")), argument || Tr.tr("Enter an expression or open Qalculate"), () => {
                if (Calculator.rawResult) {
                    Quickshell.execDetached(["wl-copy", Calculator.rawResult]);
                    screenState.launcher = false;
                } else if (!argument) {
                    Calculator.openGui();
                    screenState.launcher = false;
                }
            });
        case "b":
            return result(Tr.tr("Open in browser"), argument, () => {
                const url = Browser.urlFor(argument);
                if (url) {
                    Browser.open(url);
                    screenState.launcher = false;
                }
            });
        case "ai":
            if (!GlobalConfig.launcher.enableAiSearch)
                return [];
            return result(Tr.tr("AI search"), Ai.answer || Ai.errorText || Tr.tr("Waiting for an answer"), () => {
                if (Ai.answer && !Ai.errorText) {
                    Quickshell.execDetached(["wl-copy", Ai.answer]);
                    screenState.launcher = false;
                }
            });
        case "gpu":
            return Supergfxctl.modeData.map(asCommand);
        case "ssh":
            SSH.hostRevision;
            return SSH.search(query).map(asCommand);
        case "scheme":
            return LauncherSchemes.query(query).map(asCommand);
        case "variant":
            return M3Variants.query(query).map(asCommand);
        case "task":
        case "tasks":
        case "taskmanager":
            return result(Tr.tr("Open Task Manager"), Tr.tr("View resource use and end a running task"), () => {
                screenState.taskManager = true;
                screenState.launcher = false;
            });
        case "os":
        case "osswitcher":
        case "switchos":
        case "boot":
            return result(Tr.tr("Open OS Switcher"), Tr.tr("Boot once into another OS and return on restart"), () => {
                screenState.osSwitcher = true;
                screenState.launcher = false;
            });
        case "remote":
        case "remoteaccess":
        case "sunshine":
        case "tailscale":
        case "stream":
        case "moonlight":
            return result(Tr.tr("Open Remote Access"), Tr.tr("Stream desktop and games anywhere via Tailscale + Sunshine"), () => {
                screenState.remoteAccess = true;
                screenState.launcher = false;
            });
        case "random":
            return result(Tr.tr("Apply random wallpaper"), Tr.tr("Choose and apply a random wallpaper"), () => {
                Wallpapers.setRandom();
                screenState.launcher = false;
            });
        default:
            return LockThemes.query(argument).map((entry, index) => asCommand({
                name: entry.name || entry.id, desc: entry.description, icon: "preferences-desktop-screensaver",
                onClicked: () => {
                    LockThemes.applyTheme(entry.id);
                    screenState.launcher = false;
                }
            }, index));
        }
    }

    function fallback(): var {
        return commands ? (expandedCommand ? entries : Actions.query(query).map(asCommand)) : Apps.search(query).map(adapt);
    }

    function applyQuery(): void {
        settledQuery = commands ? (expandedCommand ? "" : actionQuery) : query;
        if (evaluatedQuery === query)
            return;
        evaluatedQuery = query;
        Calculator.evaluate(expandedCommand && command === "calc" ? argument : "");
        if (expandedCommand && command === "ai" && GlobalConfig.launcher.enableAiSearch)
            Ai.setQuery(argument);
    }

    function acceptRequest(): void {
        const request = screenState.launcherSearchRequest;
        if (request === "")
            return;
        screenState.launcherSearchRequest = "";
        field.text = request;
        field.cursorPosition = request.length;
        applyQuery();
    }

    function label(text: string): string {
        return text;
    }

    function word(key: string): string {
        switch (key) {
        case "launcherSearch":
            return Tr.tr("Type to search");
        case "launcherEmpty":
            return Tr.tr("No matching apps");
        default:
            return commands ? Tr.tr("Commands") : Tr.tr("Apps");
        }
    }

    function setQuery(text: string): void {
        field.text = commands ? prefix + text : text;
        field.cursorPosition = field.text.length;
        applyQuery();
    }

    function launch(app: var, action: var): void {
        if (!app || launching)
            return;
        if (app.run) {
            if (expandedCommand && openedCommand !== command) {
                Actions.recordAutocomplete(command);
                openedCommand = command;
            }
            app.run();
            return;
        }
        launching = true;
        if (action) {
            Apps.recordUse(app.entry);
            action.execute();
        } else
            Apps.launch(app.entry);
        screenState.launcher = false;
    }

    function handleKey(event: var): bool {
        if (!keyHandler)
            return false;
        applyQuery();
        return keyHandler(event);
    }

    onQueryChanged: {
        if (query === prefix + "wallpaper ") {
            Actions.recordAutocomplete("wallpaper");
            screenState.launcher = false;
            Quickshell.execDetached([Paths.home + "/.local/bin/skwd-wall-v2"]);
        } else if (query.trim().toLowerCase() === prefix + "random") {
            Actions.recordAutocomplete("random");
            Wallpapers.setRandom();
            screenState.launcher = false;
        }
        settle.restart();
    }

    onCommandChanged: {
        if (command === "gpu")
            Supergfxctl.reload();
        else if (command === "ssh")
            SSH.reload();
        else if (command === "scheme" || command === "variant")
            LauncherSchemes.reload();
    }

    Component.onCompleted: {
        field.forceActiveFocus();
        acceptRequest();
        applyQuery();
        shown = 1;
    }

    Connections {
        function onLauncherChanged(): void {
            if (!root.screenState.launcher)
                Calculator.evaluate("");
        }

        function onLauncherSearchRequestChanged(): void {
            root.acceptRequest();
        }

        target: root.screenState
    }

    TextInput {
        id: field

        width: 1
        height: 1
        opacity: 0
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                root.screenState.launcher = false;
                event.accepted = true;
            } else if (root.handleKey(event)) {
                event.accepted = true;
            }
        }
    }

    Timer {
        id: settle

        interval: root.debounce
        onTriggered: root.applyQuery()
    }

    Behavior on shown {
        NumberAnimation {
            duration: 560
            easing.type: Easing.OutCubic
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.screenState.launcher = false
        onWheel: wheel => root.wheelHandler?.(wheel)
    }

    Item {
        id: scene

        anchors.fill: parent
        clip: true
        transform: Scale {
            origin.x: scene.width / 2
            xScale: root.mirrored ? -1 : 1
        }
    }

    // The reference stage puts navigation hints along the lower edge.
    Text {
        x: root.mirrored ? root.width - width - 40 : root.freeL + 40
        y: root.height - height - 24
        width: root.freeW - 80
        opacity: root.shown
        text: root.hints
        elide: Text.ElideRight
        horizontalAlignment: root.mirrored ? Text.AlignRight : Text.AlignLeft
        font.family: root.monoFont
        font.pixelSize: 12
        font.letterSpacing: 1
        color: Qt.alpha(root.light, 0.50)
    }
}
