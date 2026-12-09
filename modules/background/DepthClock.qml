pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.components
import qs.services

// Depth-Effect Time & Day Widget: sits behind the wallpaper's main foreground subject cutout
Item {
    id: root

    required property string wallpaperPath
    property string cutoutPath: ""
    property real subjectTop: 0.34
    property real subjectCenterX: 0.5

    anchors.fill: parent
    visible: DepthClockState.enabled

    onWallpaperPathChanged: refreshCutout()
    Component.onCompleted: refreshCutout()

    function refreshCutout(): void {
        if (!DepthClockState.enabled || !root.wallpaperPath)
            return;
        cutoutProc.command = ["python3", Quickshell.shellPath("scripts/caelestia-depth-cutout.py"), root.wallpaperPath];
        cutoutProc.running = true;
    }

    Connections {
        target: DepthClockState
        function onEnabledChanged(): void {
            if (DepthClockState.enabled)
                root.refreshCutout();
        }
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
                } catch (e) {}
            }
        }
    }

    // Background-less Time & Day typography layer (z: 1, under the foreground subject cutout)
    ColumnLayout {
        id: clockBox

        z: 1
        spacing: -6 * DepthClockState.scale
        opacity: DepthClockState.opacity
        x: Math.max(24, Math.min(root.width - width - 24, root.width * (root.subjectCenterX + DepthClockState.offsetX) - width / 2))
        y: Math.max(24, Math.min(root.height - height - 24, root.height * (root.subjectTop + DepthClockState.offsetY) - height * 0.62))

        layer.enabled: PowerSaving.shadows
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.55)
            shadowBlur: 0.65
            shadowVerticalOffset: 4
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: `${Time.format("dddd").toUpperCase()} · ${Time.format("MMM dd").toUpperCase()}`
            font: Tokens.font.clock.size(20 * DepthClockState.scale).letterSpacing(5).weight(Font.DemiBold).build()
            color: Qt.alpha(Colours.palette.m3onSurface, 0.92)
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: `${Time.hourStr}:${Time.minuteStr}`
            font: Tokens.font.clock.size(116 * DepthClockState.scale).letterSpacing(-2).weight(Font.Bold).build()
            color: Colours.palette.m3onSurface
        }
    }

    // Foreground subject cutout overlay (z: 2, overlaps the lower portion of the clock)
    Image {
        id: foregroundCutout

        z: 2
        anchors.fill: parent
        source: root.cutoutPath ? Qt.resolvedUrl(root.cutoutPath) : ""
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        smooth: true
        visible: root.cutoutPath !== "" && status === Image.Ready
    }
}
