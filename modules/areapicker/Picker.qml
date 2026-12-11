pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.effects
import qs.services

Item {
    id: root

    required property LazyLoader loader
    required property ShellScreen screen

    property bool onClient
    property string captureMode: "region" // "window" | "region" | "fullscreen"
    property string clientTitle: ""
    property bool capturing: false
    property rect captureRect
    readonly property bool showControls: !loader.closing && (!loader.freeze || (screencopy.item as ScreencopyView)?.hasContent === true)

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
        if (captureMode !== "window" || capturing)
            return;

        onClient = false;
        clientTitle = "";
        sx = ex = x;
        sy = ey = y;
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
        CUtils.saveItem(screencopy, tmpfile, captureRect, path => {
            if (!path) {
                root.loader.closePicker();
                return;
            }
            // NOTE(fork): the capture always goes to the clipboard, and the preview
            // (which outlives this window) offers the editor and clears the temporary
            // file once it is no longer needed.
            Quickshell.execDetached(["sh", "-c", "wl-copy --type image/png < " + path]);
            root.loader.capture(path, root.screen);
        });
    }

    function captureSelection(): void {
        const left = Math.max(0, Math.floor(Math.min(sx, ex)));
        const top = Math.max(0, Math.floor(Math.min(sy, ey)));
        const right = Math.min(screen.width, Math.ceil(Math.max(sx, ex)));
        const bottom = Math.min(screen.height, Math.ceil(Math.max(sy, ey)));
        if (right - left < 4 || bottom - top < 4)
            return;

        captureRect = Qt.rect(left, top, right - left, bottom - top);
        capturing = true;
        loader.closing = true;
        if (loader.freeze)
            save();
        else
            captureDelay.start();
    }

    anchors.fill: parent
    opacity: 0
    focus: true

    Keys.onEscapePressed: {
        captureDelay.stop();
        closeAnim.start();
    }

    onClientsChanged: {
        if (!selection.pressed)
            checkClientRects(selection.mouseX, selection.mouseY);
    }

    Component.onCompleted: {
        Hypr.extras.refreshOptions();
        if (loader.freeze)
            clients = clients;
        opacity = 1;
    }

    MouseArea {
        id: selection

        anchors.fill: parent
        z: 1
        enabled: root.showControls
        hoverEnabled: true
        cursorShape: root.captureMode === "region" ? Qt.CrossCursor : (root.captureMode === "window" ? Qt.PointingHandCursor : Qt.ArrowCursor)

        onPressed: event => {
            root.ssx = event.x;
            root.ssy = event.y;
            if (root.captureMode === "region") {
                root.onClient = false;
                root.sx = root.ex = event.x;
                root.sy = root.ey = event.y;
            } else if (root.captureMode === "window") {
                root.checkClientRects(event.x, event.y);
            }
        }

        onReleased: event => {
            if (root.captureMode === "fullscreen") {
                root.sx = root.sy = 0;
                root.ex = root.screen.width;
                root.ey = root.screen.height;
            } else if (root.captureMode === "region" || Math.hypot(event.x - root.ssx, event.y - root.ssy) > 12) {
                root.sx = root.ssx;
                root.sy = root.ssy;
                root.ex = event.x;
                root.ey = event.y;
            }
            root.captureSelection();
        }

        onPositionChanged: event => {
            if (pressed && (root.captureMode === "region" || (root.captureMode === "window" && Math.hypot(event.x - root.ssx, event.y - root.ssy) > 12))) {
                root.onClient = false;
                root.sx = root.ssx;
                root.sy = root.ssy;
                root.ex = event.x;
                root.ey = event.y;
            } else if (!pressed) {
                root.checkClientRects(event.x, event.y);
            }
        }
    }

    Timer {
        id: captureDelay

        // Allow the compositor to present the surface with its controls hidden before sampling it.
        interval: 100
        onTriggered: screencopy.active = true
    }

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

    Loader {
        id: screencopy

        asynchronous: true
        anchors.fill: parent

        active: root.loader.freeze
        visible: root.loader.freeze

        sourceComponent: ScreencopyView {
            captureSource: root.screen

            onHasContentChanged: {
                if (hasContent && !root.loader.freeze)
                    root.save();
            }
        }
    }

    StyledRect {
        id: overlay

        visible: root.showControls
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

        visible: root.showControls && root.sw > 0 && root.sh > 0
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

        visible: root.showControls && root.onClient && root.captureMode === "window" && !selection.pressed && root.clientTitle !== ""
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

        visible: root.showControls
        anchors.top: parent.top
        anchors.topMargin: 36
        anchors.horizontalCenter: parent.horizontalCenter
        radius: Tokens.rounding.full
        color: Colours.tPalette.m3surfaceContainer
        border.width: 1
        border.color: Qt.alpha(Colours.palette.m3outlineVariant, 0.5)
        implicitWidth: modeRow.implicitWidth + 16
        implicitHeight: 44
        z: 9999

        MouseArea {
            anchors.fill: parent
        }

        Row {
            id: modeRow

            anchors.centerIn: parent
            spacing: 6

            ModeButton {
                mode: "window"
                glyph: "crop_square"
                label: Tr.tr("Window Snap")
            }

            ModeButton {
                mode: "region"
                glyph: "crop"
                label: Tr.tr("Area Selection")
            }

            ModeButton {
                mode: "fullscreen"
                glyph: "fullscreen"
                label: Tr.tr("Fullscreen")
            }
        }
    }

    Behavior on opacity {
        Anim {
            type: Anim.StandardLarge
        }
    }

    Behavior on rsx {
        enabled: !selection.pressed

        Anim {}
    }

    Behavior on rsy {
        enabled: !selection.pressed

        Anim {}
    }

    Behavior on sw {
        enabled: !selection.pressed

        Anim {}
    }

    Behavior on sh {
        enabled: !selection.pressed

        Anim {}
    }

    component ModeButton: Rectangle {
        id: button

        required property string mode
        required property string glyph
        required property string label

        readonly property bool selected: root.captureMode === mode
        readonly property color foreground: selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface

        width: labelRow.implicitWidth + 16
        height: 32
        radius: Tokens.rounding.full
        color: selected ? Colours.palette.m3secondaryContainer : pointer.containsMouse ? Colours.palette.m3surfaceContainerHighest : "transparent"
        anchors.verticalCenter: parent.verticalCenter

        MouseArea {
            id: pointer

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                SoundEffects.playClick();
                root.captureMode = button.mode;
                root.onClient = false;
                root.sx = root.sy = 0;
                root.ex = button.mode === "fullscreen" ? root.screen.width : 0;
                root.ey = button.mode === "fullscreen" ? root.screen.height : 0;
            }
        }

        Row {
            id: labelRow

            anchors.centerIn: parent
            spacing: 6

            MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                text: button.glyph
                fontStyle: Tokens.font.icon.small
                color: button.foreground
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: button.label
                font: Tokens.font.label.medium
                color: button.foreground
            }
        }
    }
}
