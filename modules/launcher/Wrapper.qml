pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia.Config
import qs.components
import qs.components.containers
import qs.services

Item {
    id: root

    required property ShellScreen screen
    required property ScreenState screenState
    required property var panels

    readonly property bool shouldBeActive: screenState.launcher && Config.launcher.enabled
    readonly property bool atTop: LauncherPlacement.heightSlot === "top"
    property real offsetScale: shouldBeActive ? 0 : 1

    implicitWidth: panels.width
    implicitHeight: panels.height
    visible: offsetScale < 1
    opacity: 1 - offsetScale

    Behavior on offsetScale {
        Anim {}
    }

    StyledWindow {
        screen: root.screen
        name: "app-trie"
        visible: root.visible
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.keyboardFocus: root.shouldBeActive ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        anchors.top: true
        anchors.bottom: true
        anchors.left: true
        anchors.right: true

        Rectangle {
            anchors.fill: parent
            color: "#0c0e16"
            opacity: 0.46 * (1 - root.offsetScale)
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.screenState.launcher = false
        }

        Loader {
            anchors.fill: parent
            anchors.leftMargin: root.panels.bar.insetLeft
            anchors.rightMargin: root.panels.bar.insetRight
            anchors.topMargin: root.panels.bar.insetTop
            anchors.bottomMargin: root.panels.bar.insetBottom
            opacity: 1 - root.offsetScale
            active: root.shouldBeActive || root.visible
            sourceComponent: LauncherTrie {
                screenState: root.screenState
            }
        }
    }
}
