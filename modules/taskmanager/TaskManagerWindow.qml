pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services

FloatingWindow {
    id: root

    required property ShellScreen screen
    readonly property ScreenState screenState: ShellState.forScreen(screen)
    readonly property bool open: screenState?.taskManager ?? false

    title: Tr.tr("Ouroborus Task Manager")
    visible: open
    color: Colours.palette.m3surfaceContainer
    surfaceFormat.opaque: true
    implicitWidth: 1120
    implicitHeight: 680
    minimumSize.width: 900
    minimumSize.height: 540

    contentItem.Config.screen: screen.name
    contentItem.Tokens.screen: screen.name

    onOpenChanged: {
        if (!open || !screenState)
            return;
        screenState.launcher = false;
        screenState.dashboard = false;
        screenState.session = false;
        screenState.sidebar = false;
    }

    onVisibleChanged: {
        if (!visible && root.screenState && root.screenState.taskManager)
            root.screenState.taskManager = false;
    }

    Content {
        anchors.fill: parent
        active: root.open
        onCloseRequested: {
            if (root.screenState)
                root.screenState.taskManager = false;
        }
    }
}
