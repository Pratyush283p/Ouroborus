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

    property bool expanded: false

    readonly property bool busy: DownloadTracker.isDownloading
    readonly property bool hasRecent: DownloadTracker.hasRecent && !DownloadTracker.dismissed
    readonly property bool show: !DownloadTracker.dismissed && (root.busy || root.hasRecent)

    readonly property bool isSteam: root.busy ? ((DownloadTracker.activeItem?.kind ?? "") === "steam") : (DownloadTracker.lastKind === "steam")
    readonly property string name: root.busy ? (DownloadTracker.activeItem?.name || (root.isSteam ? Tr.tr("Steam") : Tr.tr("Downloading"))) : (DownloadTracker.lastName || Tr.tr("Downloaded"))

    readonly property real progress: DownloadTracker.currentProgress
    readonly property real speed: DownloadTracker.currentSpeed
    readonly property real done: DownloadTracker.currentDone
    readonly property real total: DownloadTracker.currentTotal
    readonly property int percent: DownloadTracker.currentPercent
    readonly property string etaString: DownloadTracker.etaString

    visible: root.show
    implicitHeight: 36
    implicitWidth: layout.implicitWidth

    RowLayout {
        id: layout

        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.spacing.small

        // Clickable area to open Downloads folder
        MouseArea {
            Layout.preferredWidth: contentRow.implicitWidth
            Layout.preferredHeight: contentRow.implicitHeight
            cursorShape: Qt.PointingHandCursor
            onClicked: DownloadTracker.openDownloadsFolder()

            RowLayout {
                id: contentRow

                anchors.centerIn: parent
                spacing: Tokens.spacing.small

                // Status icon circle
                Item {
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 28
                    implicitHeight: 28

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: root.busy ? Qt.alpha(Colours.palette.m3primary, 0.15) : Qt.alpha(Colours.palette.m3tertiary, 0.2)
                    }

                    MaterialIcon {
                        anchors.centerIn: parent
                        text: root.busy ? (root.isSteam ? "sports_esports" : "download") : "file_download_done"
                        fontStyle: Tokens.font.icon.small
                        color: root.busy ? Colours.palette.m3primary : Colours.palette.m3tertiary
                    }
                }

                // Title and metrics column
                ColumnLayout {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 2

                    RowLayout {
                        spacing: Tokens.spacing.extraSmall

                        StyledText {
                            text: root.name
                            font: Tokens.font.label.medium
                            color: Colours.palette.m3onSurface
                            elide: Text.ElideRight
                            Layout.maximumWidth: root.expanded ? 200 : 150
                        }

                        StyledText {
                            text: {
                                if (root.busy) {
                                    return root.percent >= 0 ? `${root.percent}%` : Tr.tr("Downloading");
                                }
                                return Tr.tr("Done");
                            }
                            font: Tokens.font.label.small
                            color: root.busy ? Colours.palette.m3primary : Colours.palette.m3tertiary
                        }

                        StyledText {
                            visible: root.busy && root.speed > 0
                            text: `· ${Strings.bytes(root.speed)}/s`
                            font: Tokens.font.label.small
                            color: Colours.palette.m3onSurfaceVariant
                        }

                        StyledText {
                            visible: !root.busy && root.done > 0
                            text: `· ${Strings.bytes(root.done)}`
                            font: Tokens.font.label.small
                            color: Colours.palette.m3onSurfaceVariant
                        }
                    }

                    // Sleek progress bar
                    Item {
                        id: barContainer

                        Layout.preferredWidth: root.expanded ? 180 : 150
                        Layout.preferredHeight: 4
                        clip: true

                        Rectangle {
                            anchors.fill: parent
                            radius: 2
                            color: Qt.alpha(Colours.palette.m3outlineVariant, 0.3)
                        }

                        // Definite progress bar when total is known or completed
                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: (root.progress >= 0) ? (parent.width * root.progress) : 0
                            visible: root.progress >= 0 || !root.busy
                            radius: 2
                            color: root.busy ? Colours.palette.m3primary : Colours.palette.m3tertiary

                            Behavior on width {
                                NumberAnimation {
                                    duration: 150
                                }
                            }
                        }

                        // Indeterminate sliding shimmer pulse when total is unknown while downloading
                        Rectangle {
                            id: streamShimmer

                            visible: root.busy && root.progress < 0
                            width: parent.width * 0.45
                            height: parent.height
                            radius: 2
                            color: Colours.palette.m3primary

                            PropertyAnimation on x {
                                running: root.busy && root.progress < 0 && PowerSaving.animations
                                loops: Animation.Infinite
                                from: -barContainer.width * 0.5
                                to: barContainer.width
                                duration: 1200
                            }
                        }
                    }

                    // Metrics row (Done / Total, or Transferred and ETA)
                    RowLayout {
                        spacing: 4

                        // Definite total
                        StyledText {
                            visible: root.busy && root.total > 0
                            text: `${Strings.bytes(root.done)} / ${Strings.bytes(root.total)}`
                            font: Tokens.font.label.small
                            color: Qt.alpha(Colours.palette.m3onSurfaceVariant, 0.8)
                        }

                        // Stream mode without known total
                        StyledText {
                            visible: root.busy && root.total <= 0
                            text: `${Strings.bytes(root.done)} transferred`
                            font: Tokens.font.label.small
                            color: Qt.alpha(Colours.palette.m3onSurfaceVariant, 0.8)
                        }

                        // ETA
                        StyledText {
                            visible: root.busy && root.etaString !== ""
                            text: `· ${root.etaString}`
                            font: Tokens.font.label.small
                            color: Colours.palette.m3tertiary
                        }

                        // Completed label
                        StyledText {
                            visible: !root.busy
                            text: Tr.tr("Saved in Downloads")
                            font: Tokens.font.label.small
                            color: Qt.alpha(Colours.palette.m3onSurfaceVariant, 0.7)
                        }
                    }
                }
            }
        }

        // Close / Dismiss button when completed
        IconButton {
            visible: !root.busy && root.hasRecent
            icon: "close"
            type: IconButton.Text
            padding: 2
            font: Tokens.font.icon.small
            Layout.alignment: Qt.AlignVCenter
            onClicked: DownloadTracker.dismiss()
        }
    }
}
