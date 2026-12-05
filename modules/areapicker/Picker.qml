pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Caelestia
import qs.components
import qs.components.effects
import qs.services

MouseArea {
    id: root

    required property LazyLoader loader
    required property ShellScreen screen

    property bool onClient
    property string captureMode: "window" // "window" | "region" | "fullscreen"
    property string clientTitle: ""

    property real realBorderWidth: onClient ? (Hypr.options["general:border_size"] ?? 1) : 2
    property real realRounding: onClient ? (Hypr.options["decoration:rounding"] ?? 0) : 0

    property real ssx
    property real ssy

    property real sx: 0
    property real sy: 0
    property real ex: screen.width
    property real ey: screen.height

    property real rsx: Math.min(sx, ex)
    property real rsy: Math.min(sy, ey)
    property real sw: Math.abs(sx - ex)
    property real sh: Math.abs(sy - ey)

    property list<var> clients: {
        const mon = Hypr.monitorFor(screen);
        if (!mon)
            return [];

        const special = mon.lastIpcObject?.specialWorkspace;
        const wsId = special?.name ? special.id : mon.activeWorkspace?.id;
        if (wsId === undefined)
            return [];

        return Hypr.toplevelsForWs(wsId).sort((a, b) => {
            // Pinned first, then fullscreen, then floating, then any other
            const ac = a?.lastIpcObject;
            const bc = b?.lastIpcObject;
            if (!ac || !bc)
                return !ac - !bc; // Missing IPC last
            return (bc.pinned - ac.pinned) || ((bc.fullscreen !== 0) - (ac.fullscreen !== 0)) || (bc.floating - ac.floating);
        });
    }

    function checkClientRects(x: real, y: real): void {
        for (const client of clients) {
            if (!client)
                continue;

            const ipc = client.lastIpcObject;
            if (!ipc?.at || !ipc?.size)
                continue;

            let {
                at: [cx, cy],
                size: [cw, ch]
            } = ipc;
            cx -= screen.x;
            cy -= screen.y;
            if (cx <= x && cy <= y && cx + cw >= x && cy + ch >= y) {
                onClient = true;
                clientTitle = (ipc.title || ipc.class || Tr.tr("Window")).trim();
                sx = cx;
                sy = cy;
                ex = cx + cw;
                ey = cy + ch;
                break;
            }
        }
    }

    function save(): void {
        SoundEffects.playCapture();
        const tmpfile = Qt.resolvedUrl(`/tmp/caelestia-picker-${Quickshell.processId}-${Date.now()}.png`);
        CUtils.saveItem(screencopy, tmpfile, Qt.rect(Math.ceil(rsx), Math.ceil(rsy), Math.floor(sw), Math.floor(sh)), path => {
            // NOTE(fork): the capture always goes to the clipboard, and the preview
            // (which outlives this window) offers the editor and clears the temporary
            // file once it is no longer needed.
            Quickshell.execDetached(["sh", "-c", "wl-copy --type image/png < " + path]);
            root.loader.capture(path, root.screen);
            closeAnim.start();
        });
    }

    onClientsChanged: checkClientRects(mouseX, mouseY)

    anchors.fill: parent
    opacity: 0
    hoverEnabled: true
    cursorShape: root.captureMode === "region" ? Qt.CrossCursor : (root.captureMode === "window" ? Qt.PointingHandCursor : Qt.ArrowCursor)

    Component.onCompleted: {
        Hypr.extras.refreshOptions();

        // Break binding if frozen
        if (loader.freeze)
            clients = clients;

        opacity = 1;

        const ipc = clients[0]?.lastIpcObject;
        if (ipc?.at && ipc?.size) {
            const cx = ipc.at[0] - screen.x;
            const cy = ipc.at[1] - screen.y;
            onClient = true;
            sx = cx;
            sy = cy;
            ex = cx + ipc.size[0];
            ey = cy + ipc.size[1];
        } else {
            sx = screen.width / 2 - 100;
            sy = screen.height / 2 - 100;
            ex = screen.width / 2 + 100;
            ey = screen.height / 2 + 100;
        }
    }

    onPressed: event => {
        ssx = event.x;
        ssy = event.y;
        if (captureMode === "region") {
            onClient = false;
            sx = ssx;
            sy = ssy;
            ex = ssx;
            ey = ssy;
        }
    }

    onReleased: {
        if (closeAnim.running)
            return;

        if (captureMode === "fullscreen") {
            sx = 0;
            sy = 0;
            ex = screen.width;
            ey = screen.height;
        } else if (captureMode === "region" && (sw < 4 || sh < 4)) {
            sx = 0;
            sy = 0;
            ex = 0;
            ey = 0;
            return;
        }

        if (root.loader.freeze) {
            save();
        } else {
            overlay.visible = border.visible = false;
            modeBar.visible = false;
            screencopy.visible = false;
            screencopy.active = true;
        }
    }

    onPositionChanged: event => {
        const x = event.x;
        const y = event.y;

        if (pressed) {
            const dragDist = Math.hypot(x - ssx, y - ssy);
            if (captureMode === "region" || (captureMode === "window" && dragDist > 12)) {
                onClient = false;
                sx = ssx;
                sy = ssy;
                ex = x;
                ey = y;
            }
        } else {
            if (captureMode === "window") {
                checkClientRects(x, y);
            }
        }
    }

    focus: true
    Keys.onEscapePressed: closeAnim.start()

    SequentialAnimation {
        id: closeAnim

        PropertyAction {
            target: root.loader
            property: "closing"
            value: true
        }
        ParallelAnimation {
            Anim {
                target: root
                property: "opacity"
                to: 0
                type: Anim.StandardLarge
            }
            Anim {
                target: root
                properties: "rsx,rsy"
                to: 0
            }
            Anim {
                target: root
                property: "sw"
                to: root.screen.width
            }
            Anim {
                target: root
                property: "sh"
                to: root.screen.height
            }
        }
        PropertyAction {
            target: root.loader
            property: "activeAsync"
            value: false
        }
    }

    Process {
        running: true
        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                const pos = JSON.parse(text);
                root.checkClientRects(pos.x - root.screen.x, pos.y - root.screen.y);
            }
        }
    }

    Loader {
        id: screencopy

        asynchronous: true
        anchors.fill: parent

        active: root.loader.freeze

        sourceComponent: ScreencopyView {
            captureSource: root.screen

            onHasContentChanged: {
                if (hasContent && !root.loader.freeze) {
                    overlay.visible = border.visible = true;
                    root.save();
                }
            }
        }
    }

    StyledRect {
        id: overlay

        anchors.fill: parent
        color: Colours.palette.m3secondaryContainer
        opacity: 0.3

        layer.enabled: true
        layer.effect: Mask {
            maskSource: selectionWrapper
            maskInverted: true
        }
    }

    Item {
        id: selectionWrapper

        anchors.fill: parent
        layer.enabled: true
        visible: false

        Rectangle {
            id: selectionRect

            radius: root.realRounding
            x: root.rsx
            y: root.rsy
            implicitWidth: root.sw
            implicitHeight: root.sh
        }
    }

    Rectangle {
        id: border

        visible: root.sw > 0 && root.sh > 0
        color: "transparent"
        radius: root.realRounding > 0 ? root.realRounding + root.realBorderWidth : 0
        border.width: root.realBorderWidth
        border.color: Colours.palette.m3primary

        x: selectionRect.x - root.realBorderWidth
        y: selectionRect.y - root.realBorderWidth
        implicitWidth: selectionRect.implicitWidth + root.realBorderWidth * 2
        implicitHeight: selectionRect.implicitHeight + root.realBorderWidth * 2

        Behavior on border.color {
            CAnim {}
        }
    }

    // Window title indicator tag when snapping
    StyledRect {
        id: windowTag
        visible: root.onClient && root.captureMode === "window" && !root.pressed && root.clientTitle !== ""
        x: Math.max(16, Math.min(root.screen.width - implicitWidth - 16, selectionRect.x + 8))
        y: Math.max(16, selectionRect.y - implicitHeight - 8 < 16 ? selectionRect.y + 12 : selectionRect.y - implicitHeight - 8)
        radius: Tokens.rounding.medium
        color: Colours.tPalette.m3surfaceContainerHigh
        border.width: 1
        border.color: Colours.palette.m3primary
        implicitWidth: tagRow.implicitWidth + 16
        implicitHeight: 28

        Row {
            id: tagRow
            anchors.centerIn: parent
            spacing: 6

            MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                text: "crop_square"
                fontStyle: Tokens.font.icon.small
                color: Colours.palette.m3primary
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: root.clientTitle
                font: Tokens.font.label.medium
                color: Colours.palette.m3onSurface
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }
    }

    // Top Mode Switcher Toolbar: Window Snap | Area Drag | Fullscreen
    StyledRect {
        id: modeBar
        anchors.top: parent.top
        anchors.topMargin: 36
        anchors.horizontalCenter: parent.horizontalCenter
        radius: Tokens.rounding.full
        color: Qt.alpha(Colours.palette.m3surfaceContainerLowest, 0.92)
        border.width: 1
        border.color: Qt.alpha(Colours.palette.m3outlineVariant, 0.5)
        implicitWidth: modeRow.implicitWidth + 16
        implicitHeight: 44
        z: 9999

        Row {
            id: modeRow
            anchors.centerIn: parent
            spacing: 6

            Rectangle {
                width: windowBtn.implicitWidth + 16
                height: 32
                radius: Tokens.rounding.full
                color: root.captureMode === "window" ? Colours.palette.m3primary : "transparent"
                anchors.verticalCenter: parent.verticalCenter

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        SoundEffects.playClick();
                        root.captureMode = "window";
                        root.checkClientRects(root.mouseX, root.mouseY);
                    }
                }

                Row {
                    id: windowBtn
                    anchors.centerIn: parent
                    spacing: 6

                    MaterialIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "crop_square"
                        fontStyle: Tokens.font.icon.small
                        color: root.captureMode === "window" ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                    }

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Tr.tr("Window Snap")
                        font: Tokens.font.label.medium
                        color: root.captureMode === "window" ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                    }
                }
            }

            Rectangle {
                width: areaBtn.implicitWidth + 16
                height: 32
                radius: Tokens.rounding.full
                color: root.captureMode === "region" ? Colours.palette.m3primary : "transparent"
                anchors.verticalCenter: parent.verticalCenter

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        SoundEffects.playClick();
                        root.captureMode = "region";
                        root.onClient = false;
                        root.sx = 0;
                        root.sy = 0;
                        root.ex = 0;
                        root.ey = 0;
                    }
                }

                Row {
                    id: areaBtn
                    anchors.centerIn: parent
                    spacing: 6

                    MaterialIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "crop"
                        fontStyle: Tokens.font.icon.small
                        color: root.captureMode === "region" ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                    }

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Tr.tr("Area Selection")
                        font: Tokens.font.label.medium
                        color: root.captureMode === "region" ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                    }
                }
            }

            Rectangle {
                width: fullBtn.implicitWidth + 16
                height: 32
                radius: Tokens.rounding.full
                color: root.captureMode === "fullscreen" ? Colours.palette.m3primary : "transparent"
                anchors.verticalCenter: parent.verticalCenter

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        SoundEffects.playClick();
                        root.captureMode = "fullscreen";
                        root.sx = 0;
                        root.sy = 0;
                        root.ex = root.screen.width;
                        root.ey = root.screen.height;
                    }
                }

                Row {
                    id: fullBtn
                    anchors.centerIn: parent
                    spacing: 6

                    MaterialIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "fullscreen"
                        fontStyle: Tokens.font.icon.small
                        color: root.captureMode === "fullscreen" ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                    }

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Tr.tr("Fullscreen")
                        font: Tokens.font.label.medium
                        color: root.captureMode === "fullscreen" ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                    }
                }
            }
        }
    }

    Behavior on opacity {
        Anim {
            type: Anim.StandardLarge
        }
    }

    Behavior on rsx {
        enabled: !root.pressed

        Anim {}
    }

    Behavior on rsy {
        enabled: !root.pressed

        Anim {}
    }

    Behavior on sw {
        enabled: !root.pressed

        Anim {}
    }

    Behavior on sh {
        enabled: !root.pressed

        Anim {}
    }
}
