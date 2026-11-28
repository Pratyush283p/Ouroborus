pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.services
import qs.utils

Item {
    id: root

    // How far the bubble has opened, and which way it opened
    property real expandProg
    property bool mirrored

    // What the bubble has to grow by to fit the detail
    readonly property real detailWidth: detail.implicitWidth

    readonly property bool busy: DownloadTracker.isDownloading
    readonly property bool completed: !root.busy && DownloadTracker.hasRecent && !DownloadTracker.dismissed
    readonly property var item: Downloads.primary
    readonly property bool steam: root.busy ? ((root.item?.kind ?? "") === "steam") : (DownloadTracker.lastKind === "steam")
    readonly property real progress: root.busy ? (root.item?.progress ?? DownloadTracker.currentProgress) : (root.completed ? 1.0 : -1)
    readonly property bool known: root.progress >= 0
    readonly property int others: Math.max(0, Downloads.count - 1)

    // A file name can be any length at all, so it gets a budget of its own and elides
    readonly property int nameWidth: 200

    // The text only arrives once there is room for it, so it is never drawn squashed
    readonly property real textProg: Math.max(0, Math.min(1, (root.expandProg - 0.4) / 0.6))

    readonly property string name: {
        if (root.busy)
            return root.item?.name || (root.steam ? Tr.tr("Steam download") : Tr.tr("Download"));
        return DownloadTracker.lastName || Tr.tr("Downloaded");
    }

    // How far along, and how fast
    readonly property string status: {
        if (root.completed)
            return `${Strings.bytes(DownloadTracker.lastSize)} · ${Tr.tr("Done")}`;

        const parts = [];
        if (root.known)
            parts.push(Strings.percentOne(root.progress));
        else if ((root.item?.done ?? DownloadTracker.currentDone) > 0)
            parts.push(Strings.bytes(root.item?.done ?? DownloadTracker.currentDone));

        const speed = root.item?.speed ?? DownloadTracker.currentSpeed;
        if (speed > 0)
            parts.push(Tr.trCtx("%1/s", "a transfer rate").arg(Strings.bytes(speed)));

        return parts.join(Tr.trCtx(" · ", "separates status fields"));
    }

    signal dismissed

    // The circle itself, at the end the bubble grew from so it stays put as the detail opens out
    Item {
        id: circle

        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: root.mirrored ? undefined : parent.left
        anchors.right: root.mirrored ? parent.right : undefined

        implicitWidth: height

        CircularProgress {
            id: ring

            anchors.fill: parent
            anchors.margins: Tokens.padding.extraSmall

            strokeWidth: Math.max(3, Math.round(width / 12))
            value: root.completed ? 1.0 : (root.known ? root.progress : 0.25)
            fgColour: root.completed ? Colours.palette.m3tertiary : Colours.palette.m3primary
            bgColour: Qt.alpha(Colours.palette.m3outlineVariant, 0.6)

            RotationAnimator on rotation {
                running: root.busy && !root.known && PowerSaving.animations
                loops: Animation.Infinite
                from: 0
                to: 360
                duration: 1800
            }

            // Keep rotation at 0 when progress is known or completed
            Binding {
                target: ring
                property: "rotation"
                value: 0
                when: !root.busy || root.known || !PowerSaving.animations
            }
        }

        // Percentage text when known
        StyledText {
            anchors.centerIn: parent

            visible: root.known && !root.completed
            width: ring.width - ring.strokeWidth * 3
            horizontalAlignment: Text.AlignHCenter
            text: Math.round(root.progress * 100)
            color: Colours.palette.m3onSurface
            font: Tokens.font.label.large
            fontSizeMode: Text.Fit
            minimumPixelSize: 8
        }

        // Icon for indeterminate busy download
        MaterialIcon {
            anchors.centerIn: parent

            visible: root.busy && !root.known
            text: root.steam ? "sports_esports" : "download"
            color: Colours.palette.m3primary
            fontStyle: Tokens.font.icon.small
        }

        // Success checkmark icon when completed
        MaterialIcon {
            anchors.centerIn: parent

            visible: root.completed
            text: "check"
            color: Colours.palette.m3tertiary
            fontStyle: Tokens.font.icon.small
        }

        StyledRect {
            anchors.right: parent.right
            anchors.bottom: parent.bottom

            visible: root.others > 0
            implicitWidth: Math.max(implicitHeight, othersText.implicitWidth + Tokens.padding.small)
            implicitHeight: othersText.implicitHeight + Tokens.padding.extraSmall / 2
            radius: Tokens.rounding.full
            color: Colours.palette.m3primary

            StyledText {
                id: othersText

                anchors.centerIn: parent

                text: "+" + root.others
                color: Colours.palette.m3onPrimary
                font: Tokens.font.label.small
            }
        }
    }

    // What the circle has no room for, uncovered as the bubble opens
    Item {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: root.mirrored ? parent.left : circle.right
        anchors.right: root.mirrored ? circle.left : parent.right

        visible: root.expandProg > 0.001
        clip: true

        RowLayout {
            id: detail

            LayoutMirroring.enabled: root.mirrored
            LayoutMirroring.childrenInherit: true

            anchors.verticalCenter: parent.verticalCenter
            anchors.left: root.mirrored ? undefined : parent.left
            anchors.right: root.mirrored ? parent.right : undefined
            anchors.leftMargin: root.mirrored ? 0 : Tokens.spacing.small
            anchors.rightMargin: root.mirrored ? Tokens.spacing.small : 0

            opacity: root.textProg
            spacing: Tokens.spacing.small

            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 0

                StyledText {
                    Layout.maximumWidth: root.nameWidth
                    text: root.name
                    color: Colours.palette.m3onSurface
                    font: Tokens.font.label.large
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.maximumWidth: root.nameWidth
                    visible: text !== ""
                    text: root.status
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.label.small
                    elide: Text.ElideRight
                }
            }

            // Tucks the bubble away / dismisses
            IconButton {
                Layout.alignment: Qt.AlignVCenter
                Layout.rightMargin: Tokens.spacing.extraSmall

                icon: "close"
                type: IconButton.Text
                padding: Tokens.padding.extraSmall / 2
                font: Tokens.font.icon.small
                onClicked: {
                    DownloadTracker.dismiss();
                    root.dismissed();
                }
            }
        }
    }
}
