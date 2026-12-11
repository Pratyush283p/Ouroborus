pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.launcher.services

Item {
    id: root

    required property SearchBar search
    required property ScreenState screenState
    default property alias content: scene.data

    readonly property var entries: Apps.search("").map(adapt)
    readonly property string query: search.text
    property string settledQuery: ""
    property int debounce: 70
    property string hints
    property var keyHandler
    property var wheelHandler
    property real shown: 0
    property bool launching
    readonly property real freeL: 12
    readonly property real freeT: 0
    readonly property real freeW: width - 24
    readonly property real freeH: height
    readonly property real cy: height / 2
    readonly property string themeId: "terminal"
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
            return Tr.tr("Apps");
        }
    }

    function setQuery(text: string): void {
        search.text = text;
        search.cursorPosition = text.length;
        settledQuery = text;
    }

    function launch(app: var, action: var): void {
        if (!app || launching)
            return;
        launching = true;
        if (action)
            action.execute();
        else
            Apps.launch(app.entry);
        screenState.launcher = false;
    }

    function handleKey(event: var): bool {
        if (!keyHandler)
            return false;
        settledQuery = query;
        return keyHandler(event);
    }

    onQueryChanged: settle.restart()
    Component.onCompleted: {
        settledQuery = query;
        shown = 1;
    }

    Timer {
        id: settle

        interval: root.debounce
        onTriggered: root.settledQuery = root.query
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
    }

    // The reference stage puts navigation hints along the lower edge.
    Text {
        x: root.freeL + 40
        y: root.height - height - 24
        width: root.freeW - 80
        opacity: root.shown
        text: root.hints
        elide: Text.ElideRight
        font.family: root.monoFont
        font.pixelSize: 12
        font.letterSpacing: 1
        color: Qt.alpha(root.light, 0.50)
    }
}
