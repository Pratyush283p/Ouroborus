pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.services
import qs.utils

StyledRect {
    id: root

    readonly property bool busy: DownloadTracker.isDownloading
    readonly property bool completed: !root.busy && DownloadTracker.hasRecent && !DownloadTracker.dismissed
    readonly property var item: Downloads.primary
    readonly property real progress: root.busy ? (root.item?.progress ?? DownloadTracker.currentProgress) : (root.completed ? 1.0 : -1)
    readonly property bool known: root.progress >= 0
    readonly property bool steam: root.busy ? ((root.item?.kind ?? "") === "steam") : (DownloadTracker.lastKind === "steam")
    readonly property int size: Tokens.sizes.bar.innerWidth

    implicitWidth: root.size
    implicitHeight: root.size

    color: Colours.tPalette.m3surfaceContainer
    radius: Tokens.rounding.full

    CircularProgress {
        id: ring

        anchors.fill: parent
        anchors.margins: Tokens.padding.extraSmall / 2

        strokeWidth: 3
        value: root.completed ? 1.0 : (root.known ? root.progress : 0.25)
        fgColour: root.completed ? Colours.palette.m3tertiary : Colours.palette.m3primary
        bgColour: Qt.alpha(Colours.palette.m3outlineVariant, 0.6)

        RotationAnimator on rotation {
            running: root.visible && root.busy && !root.known && PowerSaving.animations
            loops: Animation.Infinite
            from: 0
            to: 360
            duration: 1800
        }

        // The animator leaves the ring wherever it stopped, which would offset a real progress arc
        Binding {
            target: ring
            property: "rotation"
            value: 0
            when: !root.busy || root.known || !PowerSaving.animations
        }
    }

    StyledText {
        anchors.centerIn: parent

        visible: root.known && !root.completed
        width: ring.width - ring.strokeWidth * 2
        horizontalAlignment: Text.AlignHCenter
        text: Math.round(root.progress * 100)
        color: Colours.palette.m3onSurface
        font: Tokens.font.label.small
        fontSizeMode: Text.Fit
        minimumPixelSize: 8
    }

    MaterialIcon {
        anchors.centerIn: parent

        visible: root.busy && !root.known
        text: root.steam ? "sports_esports" : "download"
        color: Colours.palette.m3primary
        fontStyle: Tokens.font.icon.small
    }

    MaterialIcon {
        anchors.centerIn: parent

        visible: root.completed
        text: "check"
        color: Colours.palette.m3tertiary
        fontStyle: Tokens.font.icon.small
    }
}
