pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.components
import qs.services

// Depth-Effect Time/Day & Auto-Animated Subject Parallax Layer:
// Base wallpaper (Background) -> Ambient particles + Background-less Clock (z: 1) -> Foreground ONNX Subject Cutout (z: 2)
Item {
    id: root

    required property string wallpaperPath
    property bool occupied: false
    property string cutoutPath: ""
    property real subjectTop: 0.30
    property real subjectCenterX: 0.50
    property string accentColor: "#88d4ff"

    readonly property bool isVideoWallpaper: /\.(mp4|mkv|webm|mov|avi|gif)$/i.test(root.wallpaperPath)
    readonly property bool animActive: DepthClockState.animateWallpaper && PowerSaving.animations && !GameMode.enabled && !root.occupied
    readonly property color resolvedTextColor: {
        if (DepthClockState.colorMode === "primary")
            return Colours.palette.m3primary;
        if (DepthClockState.colorMode === "accent")
            return root.accentColor;
        if (DepthClockState.colorMode === "custom")
            return DepthClockState.customColor || "#ffffff";
        return "#ffffff";
    }
    readonly property string resolvedFontFamily: {
        if (DepthClockState.fontStyle === "condensed" && condensedFont.status === FontLoader.Ready)
            return condensedFont.name;
        if (DepthClockState.fontStyle === "mono")
            return Tokens.font.mono.family;
        if (DepthClockState.fontStyle === "sans")
            return Tokens.font.display.family;
        return Tokens.font.clock.family;
    }

    anchors.fill: parent
    visible: DepthClockState.enabled || DepthClockState.animateWallpaper

    onWallpaperPathChanged: refreshCutout()
    Component.onCompleted: refreshCutout()

    function refreshCutout(): void {
        if ((!DepthClockState.enabled && !DepthClockState.animateWallpaper) || !root.wallpaperPath)
            return;
        const venvPy = Quickshell.shellPath("scripts/companion/.venv/bin/python");
        const script = Quickshell.shellPath("scripts/caelestia-depth-cutout.py");
        cutoutProc.command = ["sh", "-c", `if [ -x "$1" ]; then "$1" "$2" "$3"; else python3 "$2" "$3"; fi`, "sh", venvPy, script, root.wallpaperPath];
        cutoutProc.running = true;
    }

    Connections {
        target: DepthClockState
        function onEnabledChanged(): void { root.refreshCutout(); }
        function onAnimateWallpaperChanged(): void { root.refreshCutout(); }
    }

    FontLoader {
        id: condensedFont
        source: Quickshell.shellPath("assets/fonts/RobotoCondensed-Bold.ttf")
    }

    Process {
        id: cutoutProc

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const info = JSON.parse(text.trim());
                    root.cutoutPath = info.cutout || "";
                    if (typeof info.subjectTop === "number")
                        root.subjectTop = info.subjectTop;
                    if (typeof info.subjectCenterX === "number")
                        root.subjectCenterX = info.subjectCenterX;
                    if (typeof info.accentColor === "string" && info.accentColor)
                        root.accentColor = info.accentColor;
                } catch (e) {}
            }
        }
    }

    // Subtle auto-generated ambient particles between background and foreground subject
    Item {
        id: particleLayer

        z: 0
        anchors.fill: parent
        visible: root.animActive

        Repeater {
            model: 18

            Rectangle {
                id: mote

                required property int index
                property real phase: (index * 1.37) % 6.28
                property real baseX: ((index * 73) % 94 + 3) / 100.0
                property real baseY: ((index * 41) % 88 + 6) / 100.0

                width: 3 + (index % 4) * 2
                height: width
                radius: width / 2
                color: root.accentColor
                opacity: 0.14 + 0.18 * Math.abs(Math.sin(mote.phase + breath.t * 1.4))
                x: root.width * mote.baseX + Math.sin(breath.t * 0.7 + mote.phase) * 22
                y: root.height * mote.baseY + Math.cos(breath.t * 0.55 + mote.phase) * 18
            }
        }
    }

    // Background-less large Depth Clock & Day typography (z: 1, behind foreground cutout)
    ColumnLayout {
        id: clockBox

        z: 1
        visible: DepthClockState.enabled
        spacing: (DepthClockState.style === "stacked" ? -28 : -10) * DepthClockState.scale
        opacity: DepthClockState.opacity
        x: Math.max(16, Math.min(root.width - width - 16, root.width * (root.subjectCenterX + DepthClockState.offsetX) - width / 2))
        y: Math.max(24, Math.min(root.height - height - 24, root.height * (root.subjectTop + DepthClockState.offsetY) - height * 0.45))

        layer.enabled: PowerSaving.shadows
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.45)
            shadowBlur: 0.55
            shadowVerticalOffset: 4
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: `${Time.format("dddd").toUpperCase()} · ${Time.format("MMM dd").toUpperCase()}`
            font.family: root.resolvedFontFamily
            font.pixelSize: Math.round(22 * DepthClockState.scale)
            font.letterSpacing: 6
            font.weight: Font.DemiBold
            color: Qt.alpha(root.resolvedTextColor, 0.9)
        }

        Text {
            visible: DepthClockState.style !== "stacked"
            Layout.alignment: Qt.AlignHCenter
            text: `${Time.hourStr}:${Time.minuteStr}`
            font.family: root.resolvedFontFamily
            font.pixelSize: Math.round(250 * DepthClockState.scale)
            font.letterSpacing: -4
            font.weight: Font.Bold
            color: root.resolvedTextColor
        }

        ColumnLayout {
            visible: DepthClockState.style === "stacked"
            Layout.alignment: Qt.AlignHCenter
            spacing: Math.round(-48 * DepthClockState.scale)

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: Time.hourStr
                font.family: root.resolvedFontFamily
                font.pixelSize: Math.round(185 * DepthClockState.scale)
                font.weight: Font.Bold
                color: root.resolvedTextColor
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: Time.minuteStr
                font.family: root.resolvedFontFamily
                font.pixelSize: Math.round(185 * DepthClockState.scale)
                font.weight: Font.Bold
                color: root.resolvedTextColor
            }
        }
    }

    // Foreground ONNX subject cutout overlay (z: 2) for static wallpapers only.
    // Must stay 1:1 pixel-aligned with the background wallpaper (no independent offset/scale)
    // to prevent double-edge ghosting, and must never draw a frozen frame over live video.
    Image {
        id: foregroundCutout

        z: 2
        anchors.fill: parent
        source: (!root.isVideoWallpaper && root.cutoutPath) ? Qt.resolvedUrl(root.cutoutPath) : ""
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        smooth: true
        visible: !root.isVideoWallpaper && root.cutoutPath !== "" && status === Image.Ready
    }

    QtObject {
        id: breath
        property real t: 0
    }

    NumberAnimation {
        target: breath
        property: "t"
        from: 0
        to: Math.PI * 2
        duration: 14000
        loops: Animation.Infinite
        running: root.animActive
    }
}
