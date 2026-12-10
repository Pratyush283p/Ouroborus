pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.components.effects
import qs.services
import qs.utils

// Material 3 live window switcher (inspired by skwd switch).
Variants {
    id: root

    property bool active: false
    property int currentIndex: 0
    readonly property list<var> windows: {
        if (!root.active)
            return [];
        const list = [...Hypr.toplevels.values];
        list.sort((a, b) => (a.workspace?.id ?? 0) - (b.workspace?.id ?? 0));
        return list;
    }

    function toggle(): void {
        if (!active) {
            active = true;
            if (windows.length === 0) {
                active = false;
                return;
            }
            const focusedIndex = windows.findIndex(window => window.address === Hypr.activeToplevel?.address);
            currentIndex = (focusedIndex + 1) % windows.length;
        } else {
            step(1);
        }
    }

    function step(delta: int): void {
        if (windows.length === 0) {
            active = false;
            return;
        }
        currentIndex = (currentIndex + delta + windows.length) % windows.length;
    }

    function commit(): void {
        const target = windows[currentIndex];
        active = false;
        if (target?.address)
            Hypr.focusWindow(target.address);
    }

    model: root.active && Hypr.focusedMonitor ? Quickshell.screens.filter(screen => screen.name === Hypr.focusedMonitor.name) : []

    delegate: StyledWindow {
        id: win

        required property ShellScreen modelData

        screen: modelData
        name: "window-switcher"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        anchors.top: true
        anchors.bottom: true
        anchors.left: true
        anchors.right: true

        MouseArea {
            anchors.fill: parent
            onClicked: root.active = false
        }

        StyledRect {
            id: card

            anchors.centerIn: parent
            width: Math.min(parent.width - Tokens.padding.large * 2, 480)
            height: col.implicitHeight + Tokens.padding.large * 2
            color: Colours.tPalette.m3surfaceContainer
            radius: Tokens.rounding.extraLarge
            border.width: 1
            border.color: Qt.alpha(Colours.palette.m3outlineVariant, 0.55)
            focus: true

            Keys.onEscapePressed: root.active = false
            Keys.onReturnPressed: root.commit()
            Keys.onEnterPressed: root.commit()
            Keys.onTabPressed: root.step(1)
            Keys.onRightPressed: root.step(1)
            Keys.onDownPressed: root.step(1)
            Keys.onLeftPressed: root.step(-1)
            Keys.onUpPressed: root.step(-1)

            Elevation {
                z: -1
                anchors.fill: parent
                radius: parent.radius
                level: 4
            }

            ColumnLayout {
                id: col

                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                spacing: Tokens.spacing.small

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    MaterialIcon {
                        text: "view_carousel"
                        color: Colours.palette.m3primary
                        fontStyle: Tokens.font.icon.medium
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: Tr.tr("Window Switcher")
                        font: Tokens.font.title.small
                    }

                    StyledText {
                        text: `${root.currentIndex + 1} / ${root.windows.length}`
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.label.small
                    }
                }

                ListView {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(0, Math.min(420, win.height - 140, root.windows.length * 52 - spacing))
                    clip: true
                    spacing: 4
                    model: root.windows
                    currentIndex: root.currentIndex
                    highlightFollowsCurrentItem: true

                    delegate: StyledRect {
                        id: windowRow

                        required property var modelData
                        required property int index

                        readonly property bool selected: index === root.currentIndex
                        readonly property var ipc: modelData.lastIpcObject
                        readonly property string iconName: DesktopEntries.heuristicLookup(ipc?.class ?? "")?.icon ?? ""
                        readonly property string iconSource: iconName !== "" && Quickshell.hasThemeIcon(iconName) ? Quickshell.iconPath(iconName) : ""

                        width: ListView.view.width
                        height: 48
                        radius: Tokens.rounding.large
                        color: selected ? Colours.palette.m3secondaryContainer : "transparent"
                        border.width: selected ? 1 : 0
                        border.color: Colours.palette.m3outlineVariant

                        StateLayer {
                            onClicked: {
                                root.currentIndex = windowRow.index;
                                root.commit();
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: Tokens.spacing.small

                            Image {
                                Layout.preferredWidth: 26
                                Layout.preferredHeight: 26
                                source: windowRow.iconSource
                                visible: source !== ""
                                asynchronous: true
                            }

                            MaterialIcon {
                                visible: windowRow.iconSource === ""
                                text: "web_asset"
                                fontStyle: Tokens.font.icon.medium
                                color: windowRow.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                StyledText {
                                    Layout.fillWidth: true
                                    text: windowRow.ipc?.title || windowRow.ipc?.class || Tr.tr("Window")
                                    font: Tokens.font.body.medium
                                    color: windowRow.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                                    elide: Text.ElideRight
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    text: windowRow.ipc?.class ?? ""
                                    font: Tokens.font.label.small
                                    color: windowRow.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                                    elide: Text.ElideRight
                                }
                            }

                            StyledRect {
                                implicitWidth: Math.min(wsTxt.implicitWidth + 14, 112)
                                implicitHeight: 22
                                radius: 11
                                color: windowRow.selected ? Colours.palette.m3primary : Colours.tPalette.m3surfaceContainerHigh

                                StyledText {
                                    id: wsTxt

                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: 7
                                    anchors.rightMargin: 7
                                    anchors.verticalCenter: parent.verticalCenter
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: windowRow.modelData.workspace?.name || String(windowRow.modelData.workspace?.id ?? "?")
                                    font: Tokens.font.label.small
                                    color: windowRow.selected ? Colours.palette.m3onPrimary : Colours.palette.m3onSurfaceVariant
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
