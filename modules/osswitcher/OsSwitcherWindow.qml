pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.components
import qs.components.containers
import qs.services

StyledWindow {
    id: root

    readonly property ScreenState screenState: ShellState.forScreen(screen)
    readonly property bool open: screenState?.osSwitcher ?? false
    readonly property bool holdFocusForAuth: content.authBusy || NotchIsland.authActive

    name: "os-switcher"
    visible: open
    implicitWidth: screen.width
    implicitHeight: screen.height
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    onHoldFocusForAuthChanged: {
        if (!holdFocusForAuth && open)
            content.forceActiveFocus();
    }

    onOpenChanged: {
        if (!open || !screenState)
            return;
        screenState.launcher = false;
        screenState.dashboard = false;
        screenState.session = false;
        screenState.sidebar = false;
    }

    HyprlandFocusGrab {
        active: root.open && !root.holdFocusForAuth
        windows: [root]
        onCleared: {
            if (root.screenState && !root.holdFocusForAuth)
                root.screenState.osSwitcher = false;
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0.015, 0.012, 0.02, 0.56)

        TapHandler {
            onTapped: {
                if (root.screenState)
                    root.screenState.osSwitcher = false;
            }
        }
    }

    Content {
        id: content

        anchors.centerIn: parent
        width: Math.min(880, parent.width - 56)
        height: Math.min(600, parent.height - 56)
        active: root.open
        onCloseRequested: {
            if (root.screenState)
                root.screenState.osSwitcher = false;
        }
    }
}
