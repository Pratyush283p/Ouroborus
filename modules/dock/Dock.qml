pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Caelestia
import Caelestia.Config
import qs.components
import qs.components.containers
import qs.components.controls
import qs.components.effects
import qs.services
import qs.utils

// Floating auto-hide Material 3 dock (inspired by Anserin dock).
Variants {
    id: root

    property bool enabled: DockState.enabled
    readonly property var pinnedApps: DockState.pinnedApps
    readonly property string position: DockState.position

    model: root.enabled ? Quickshell.screens : []

    delegate: StyledWindow {
        id: win

        required property ShellScreen modelData

        property bool revealHover: false
        readonly property bool launcherOpen: ShellState.anyLauncherOpen()
        readonly property string edge: root.position
        readonly property bool isVertical: edge === "left" || edge === "right"
        readonly property bool shown: win.revealHover && !win.launcherOpen

        Timer {
            id: initialRevealTimer

            interval: 2000
            onTriggered: {
                if (!hoverTarget.containsMouse)
                    win.revealHover = false;
            }
        }

        Component.onCompleted: {
            revealHover = true;
            initialRevealTimer.restart();
        }

        onEdgeChanged: {
            revealHover = true;
            initialRevealTimer.restart();
        }

        screen: modelData
        name: "dock"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        anchors.top: edge === "top" || isVertical
        anchors.bottom: edge === "bottom" || isVertical
        anchors.left: edge === "left" || !isVertical
        anchors.right: edge === "right" || !isVertical
        implicitWidth: isVertical ? 74 : 0
        implicitHeight: isVertical ? 0 : 74
        mask: Region {
            item: hoverTarget
        }

        MouseArea {
            id: hoverTarget

            x: win.edge === "right" ? win.width - width : (win.isVertical ? 0 : (win.width - width) / 2)
            y: win.edge === "bottom" ? win.height - height : (win.isVertical ? (win.height - height) / 2 : 0)
            width: win.isVertical ? (win.revealHover ? win.width : Tokens.padding.medium) : (pill.width + Tokens.padding.medium * 2)
            height: win.isVertical ? (pill.height + Tokens.padding.medium * 2) : (win.revealHover ? win.height : Tokens.padding.medium)
            hoverEnabled: true
            onEntered: win.revealHover = true
            onExited: win.revealHover = false

            StyledRect {
                id: pill

                property real slideOffset: win.shown ? Tokens.padding.medium : -(win.isVertical ? width : height)

                x: win.edge === "left" ? slideOffset : (win.edge === "right" ? parent.width - width - slideOffset : (parent.width - width) / 2)
                y: win.edge === "top" ? slideOffset : (win.edge === "bottom" ? parent.height - height - slideOffset : (parent.height - height) / 2)
                width: win.isVertical ? 54 : (row.implicitWidth + Tokens.padding.medium * 2)
                height: win.isVertical ? (row.implicitHeight + Tokens.padding.medium * 2) : 54
                radius: 27
                color: Colours.tPalette.m3surfaceContainer
                border.width: 1
                border.color: Qt.alpha(Colours.palette.m3outlineVariant, 0.5)

                Behavior on slideOffset {
                    enabled: PowerSaving.animations

                    NumberAnimation {
                        duration: 220
                        easing.type: Easing.OutCubic
                    }
                }

                Elevation {
                    z: -1
                    anchors.fill: parent
                    radius: parent.radius
                    visible: PowerSaving.shadows
                    level: 3
                }

                GridLayout {
                    id: row

                    anchors.centerIn: parent
                    columns: win.isVertical ? 1 : Math.max(1, root.pinnedApps.length)
                    rows: win.isVertical ? Math.max(1, root.pinnedApps.length) : 1
                    rowSpacing: Tokens.spacing.small
                    columnSpacing: Tokens.spacing.small

                    Repeater {
                        model: root.pinnedApps

                        Item {
                            id: appItem

                            required property string modelData
                            readonly property var entry: DesktopEntries.heuristicLookup(modelData)
                            readonly property string iconName: entry?.icon ?? modelData
                            readonly property string iconSource: Quickshell.hasThemeIcon(iconName) ? Quickshell.iconPath(iconName) : ""
                            readonly property bool running: [...Hypr.toplevels.values].some(t => {
                                const cls = (t.lastIpcObject?.class ?? "").toLowerCase();
                                const target = modelData.toLowerCase();
                                const sc = (entry?.startupClass ?? "").toLowerCase();
                                return (cls && cls.includes(target)) || (sc && cls.includes(sc));
                            })

                            Layout.preferredWidth: 40
                            Layout.preferredHeight: 42

                            Image {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.top: parent.top
                                anchors.topMargin: hoverArea.containsMouse ? 0 : 4
                                width: 32
                                height: 32
                                source: appItem.iconSource
                                visible: source !== ""
                                asynchronous: true

                                Behavior on anchors.topMargin {
                                    enabled: PowerSaving.animations

                                    NumberAnimation {
                                        duration: 140
                                    }
                                }
                            }

                            MaterialIcon {
                                anchors.centerIn: parent
                                visible: appItem.iconSource === ""
                                text: "apps"
                                fontStyle: Tokens.font.icon.medium
                                color: Colours.palette.m3onSurface
                            }

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                width: appItem.running ? 14 : 0
                                height: 3
                                radius: 1.5
                                color: Colours.palette.m3primary
                                visible: appItem.running
                            }

                            MouseArea {
                                id: hoverArea

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const match = [...Hypr.toplevels.values].find(t => (t.lastIpcObject?.class ?? "").toLowerCase().includes(appItem.modelData.toLowerCase()));
                                    if (match?.address)
                                        Hypr.focusWindow(match.address);
                                    else if (appItem.entry)
                                        appItem.entry.execute();
                                    else
                                        Quickshell.execDetached([appItem.modelData]);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
