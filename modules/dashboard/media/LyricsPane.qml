pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls

Item {
    id: root

    required property MediaSource source
    property bool active: true
    property bool singleSentenceMode: false

    ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.medium
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.bottomMargin: -Tokens.spacing.medium
            spacing: Tokens.spacing.medium
            z: 1

            MaterialIcon {
                Layout.topMargin: Math.round(fontInfo.pointSize * 0.12)
                text: "lyrics"
                fontStyle: Tokens.font.icon.medium
            }

            StyledText {
                Layout.fillWidth: true
                text: root.singleSentenceMode ? Tr.tr("Lyrics · Focus Mode") : Tr.tr("Lyrics")
                font: Tokens.font.title.medium
            }

            IconButton {
                icon: root.singleSentenceMode ? "view_agenda" : "subtitles"
                type: IconButton.Tonal
                padding: Tokens.padding.extraSmall / 2
                font: Tokens.font.icon.small
                onClicked: root.singleSentenceMode = !root.singleSentenceMode
            }

            LyricsInfo {}
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            LyricList {
                anchors.fill: parent
                source: root.source
                paneActive: root.active
                visible: opacity > 0
                opacity: root.singleSentenceMode ? 0 : 1

                Behavior on opacity {
                    NumberAnimation { duration: 200 }
                }
            }

            Loader {
                anchors.fill: parent
                active: root.singleSentenceMode || opacity > 0
                visible: opacity > 0
                opacity: root.singleSentenceMode ? 1 : 0

                sourceComponent: SingleLyricView {
                    source: root.source
                    paneActive: root.active
                }

                Behavior on opacity {
                    NumberAnimation { duration: 200 }
                }
            }
        }
    }
}
