pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Caelestia.Config
import qs.components
import qs.components.containers
import qs.services
import qs.modules.launcher.services

Variants {
    id: root

    property ShellScreen targetScreen
    readonly property bool opened: targetScreen !== null

    property Connections wheelConnection: Connections {
        function onWheelRequested(screen: ShellScreen): void {
            root.toggle(screen);
        }

        target: DockState
    }

    function toggle(screen = null): void {
        if (opened) {
            targetScreen = null;
        } else if (DockState.enabled) {
            targetScreen = screen ?? Quickshell.screens.find(screen => Hypr.monitorFor(screen)?.focused) ?? Quickshell.screens[0] ?? null;
        }
    }

    model: root.opened && DockState.enabled ? [root.targetScreen] : []

    delegate: StyledWindow {
        id: win

        required property ShellScreen modelData
        readonly property var apps: DockState.pinnedApps
        readonly property int pageSize: 10
        readonly property int pages: Math.max(1, Math.ceil(apps.length / pageSize))
        property int page: 0
        property int selected: 0
        readonly property var entries: apps.slice(page * pageSize, (page + 1) * pageSize)

        function launch(index: int): void {
            const name = entries[index];
            if (!name)
                return;
            const entry = DesktopEntries.heuristicLookup(name);
            const ids = [name, entry?.id, entry?.startupClass].filter(Boolean).map(value => value.toLowerCase().replace(/\.desktop$/, ""));
            const window = Hypr.toplevels.values.find(t => ids.includes((t.lastIpcObject?.class ?? "").toLowerCase()));
            root.targetScreen = null;
            if (entry)
                Apps.recordUse(entry);
            if (window?.address)
                Hypr.focusWindow(window.address);
            else if (entry)
                entry.execute();
            else
                Quickshell.execDetached([name]);
        }

        function step(direction: int): void {
            if (apps.length === 0)
                return;
            const index = (page * pageSize + selected + direction + apps.length) % apps.length;
            page = Math.floor(index / pageSize);
            selected = index % pageSize;
        }

        screen: modelData
        name: "dock"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        anchors.top: true
        anchors.bottom: true
        anchors.left: true
        anchors.right: true

        Item {
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: root.targetScreen = null
            Keys.onTabPressed: root.targetScreen = null
            Keys.onLeftPressed: win.step(-1)
            Keys.onUpPressed: win.step(-1)
            Keys.onRightPressed: win.step(1)
            Keys.onDownPressed: win.step(1)
            Keys.onReturnPressed: win.launch(win.selected)
            Keys.onEnterPressed: win.launch(win.selected)

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0.03, 0.04, 0.08, 0.47)
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.targetScreen = null
            }

            Item {
                id: wheel

                readonly property real diameter: Math.min(480, parent.width - 64, parent.height - 64)
                readonly property real orbit: diameter * 0.357

                function choosePoint(x: real, y: real): void {
                    const dx = x - width / 2;
                    const dy = y - height / 2;
                    if (!win.entries.length || Math.hypot(dx, dy) < orbit * 0.38)
                        return;
                    const angle = Math.atan2(dx, -dy);
                    win.selected = (Math.round(angle * win.entries.length / (2 * Math.PI)) + win.entries.length) % win.entries.length;
                }

                width: diameter
                height: diameter
                x: DockState.position === "left" ? 32 : DockState.position === "right" ? parent.width - width - 32 : (parent.width - width) / 2
                y: DockState.position === "top" ? 32 : DockState.position === "bottom" ? parent.height - height - 32 : (parent.height - height) / 2
                transformOrigin: Item.Center
                scale: 0.55
                opacity: 0

                Component.onCompleted: {
                    scale = 1;
                    opacity = 1;
                }

                Behavior on scale {
                    enabled: PowerSaving.animations

                    NumberAnimation { duration: 260; easing.type: Easing.OutBack }
                }
                Behavior on opacity {
                    enabled: PowerSaving.animations

                    NumberAnimation { duration: 160 }
                }

                Repeater {
                    model: [0.91, 0.77, 0.62]

                    Rectangle {
                        required property real modelData

                        anchors.centerIn: wheel
                        width: wheel.width * modelData
                        height: width
                        radius: width / 2
                        color: modelData === 0.91 ? Qt.alpha(Colours.palette.m3surface, 0.92) : "transparent"
                        border.width: modelData === 0.77 ? 2 : 1
                        border.color: Qt.alpha(Colours.palette.m3primary, modelData === 0.77 ? 0.38 : 0.24)
                    }
                }

                Canvas {
                    readonly property int selection: win.selected
                    readonly property int sectors: win.entries.length
                    readonly property color accent: Colours.palette.m3primary

                    anchors.fill: parent

                    onSelectionChanged: requestPaint()
                    onSectorsChanged: requestPaint()
                    onAccentChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()

                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        if (!sectors)
                            return;
                        const center = width / 2;
                        const inner = width * 0.24;
                        const outer = width * 0.44;
                        const slice = Math.PI * 2 / sectors;
                        for (let i = 0; i < sectors; i++) {
                            const a = i * slice - Math.PI / 2;
                            const start = a - slice * 0.43;
                            const end = a + slice * 0.43;
                            ctx.beginPath();
                            ctx.arc(center, center, outer, start, end);
                            ctx.arc(center, center, inner, end, start, true);
                            ctx.closePath();
                            ctx.fillStyle = Qt.alpha(accent, selection === i ? 0.26 : 0.05);
                            ctx.strokeStyle = Qt.alpha(accent, selection === i ? 0.74 : 0.15);
                            ctx.lineWidth = selection === i ? 2 : 1;
                            ctx.fill();
                            ctx.stroke();
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onPositionChanged: event => {
                        if (pressed)
                            wheel.choosePoint(event.x, event.y);
                    }
                    onReleased: win.launch(win.selected)
                    onWheel: event => win.step(event.angleDelta.y > 0 ? -1 : 1)
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: wheel.diameter * 0.43
                    height: width
                    radius: width / 2
                    color: Colours.palette.m3surfaceContainerHigh
                    border.width: 1
                    border.color: Qt.alpha(Colours.palette.m3primary, 0.5)

                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 28
                        spacing: 10

                        MaterialIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "cyclone"
                            color: Colours.palette.m3primary
                            fontStyle: Tokens.font.icon.medium
                        }

                        StyledText {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: win.entries.length ? DesktopEntries.heuristicLookup(win.entries[win.selected])?.name ?? win.entries[win.selected] ?? "" : qsTr("No pinned apps")
                            font: Tokens.font.title.small
                            elide: Text.ElideRight
                        }

                        StyledText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: win.pages > 1
                            text: qsTr("%1 / %2").arg(win.page + 1).arg(win.pages)
                            color: Colours.palette.m3onSurfaceVariant
                            font: Tokens.font.label.small
                        }
                    }
                }

                Repeater {
                    model: win.entries

                    Rectangle {
                        id: item

                        required property string modelData
                        required property int index
                        readonly property bool chosen: index === win.selected
                        readonly property real angle: index * 2 * Math.PI / Math.max(1, win.entries.length)
                        readonly property real distance: wheel.orbit + (chosen ? 9 : 0)
                        readonly property var desktopEntry: DesktopEntries.heuristicLookup(modelData)

                        width: wheel.diameter * 0.145
                        height: width
                        x: wheel.width / 2 + Math.sin(angle) * distance - width / 2
                        y: wheel.height / 2 - Math.cos(angle) * distance - height / 2
                        radius: width / 2
                        scale: chosen ? 1.18 : 1
                        color: chosen ? Colours.palette.m3primaryContainer : Colours.palette.m3surfaceContainerHighest
                        border.width: chosen ? 2 : 1
                        border.color: chosen ? Colours.palette.m3primary : Colours.palette.m3outlineVariant

                        Behavior on scale {
                            enabled: PowerSaving.animations

                            NumberAnimation { duration: 175; easing.type: Easing.OutBack }
                        }

                        IconImage {
                            anchors.centerIn: parent
                            implicitSize: parent.width * 0.53
                            source: Quickshell.iconPath(item.desktopEntry?.icon ?? item.modelData, "application-x-executable")
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: win.selected = item.index
                            onPositionChanged: event => {
                                if (pressed) {
                                    const at = mapToItem(wheel, event.x, event.y);
                                    wheel.choosePoint(at.x, at.y);
                                }
                            }
                            onReleased: win.launch(win.selected)
                            onWheel: event => win.step(event.angleDelta.y > 0 ? -1 : 1)
                        }
                    }
                }
            }
        }
    }
}
