pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.components
import qs.services

Item {
    id: root

    required property MediaSource source
    property bool paneActive: true

    readonly property LyricsClock clock: LyricsClock {
        source: root.source
        wordTimed: false
        active: root.paneActive && root.visible && root.opacity > 0
    }

    readonly property int currentIndex: Lyrics.hasLyrics ? Lyrics.indexForTime(clock.position) : -1
    readonly property var currentLine: (Lyrics.hasLyrics && currentIndex >= 0 && currentIndex < Lyrics.lines.length) ? Lyrics.lines[currentIndex] : null
    readonly property string currentText: currentLine?.text ?? ""

    readonly property var prevLine: (Lyrics.hasLyrics && currentIndex > 0 && currentIndex <= Lyrics.lines.length) ? Lyrics.lines[currentIndex - 1] : null
    readonly property string prevText: prevLine?.text ?? ""

    readonly property var nextLine: (Lyrics.hasLyrics && currentIndex >= 0 && currentIndex + 1 < Lyrics.lines.length) ? Lyrics.lines[currentIndex + 1] : null
    readonly property string nextText: nextLine?.text ?? ""

    clip: true

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width - Tokens.padding.large * 2, 600)
        spacing: Tokens.spacing.large

        // Previous line context (dimmed, smaller)
        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            text: root.prevText
            visible: text !== ""
            color: Qt.alpha(Colours.palette.m3outline, 0.5)
            font: Tokens.font.body.medium
            opacity: 0.7

            Behavior on text {
                SequentialAnimation {
                    NumberAnimation { target: parent; property: "opacity"; to: 0.2; duration: 120 }
                    NumberAnimation { target: parent; property: "opacity"; to: 0.7; duration: 180 }
                }
            }
        }

        // Active sentence (Hero focus: Large, bold, vivid onSurface)
        Item {
            Layout.fillWidth: true
            implicitHeight: activeLineText.implicitHeight + Tokens.padding.medium * 2

            StyledRect {
                anchors.centerIn: parent
                width: Math.min(parent.width, activeLineText.implicitWidth + Tokens.padding.large * 2)
                height: activeLineText.implicitHeight + Tokens.padding.medium * 2
                radius: Tokens.rounding.large
                color: Qt.alpha(Colours.palette.m3primaryContainer, 0.25)
                visible: root.currentText !== ""
            }

            StyledText {
                id: activeLineText

                anchors.centerIn: parent
                width: parent.width - Tokens.padding.large * 2
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                text: root.currentText !== "" ? root.currentText : (Lyrics.loading ? Tr.tr("Loading lyrics...") : (Lyrics.hasLyrics ? "♪   ♪   ♪" : Tr.tr("No lyrics available")))
                color: root.currentText !== "" ? Colours.palette.m3onSurface : Colours.palette.m3primary
                font: Tokens.font.headline.small
                style: Text.Normal

                Behavior on text {
                    SequentialAnimation {
                        NumberAnimation { target: activeLineText; property: "scale"; to: 0.96; duration: 100 }
                        NumberAnimation { target: activeLineText; property: "scale"; to: 1.0; duration: 150 }
                    }
                }
            }
        }

        // Next line context (dimmed, anticipatory)
        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            text: root.nextText
            visible: text !== ""
            color: Qt.alpha(Colours.palette.m3outline, 0.6)
            font: Tokens.font.body.medium
            opacity: 0.7

            Behavior on text {
                SequentialAnimation {
                    NumberAnimation { target: parent; property: "opacity"; to: 0.2; duration: 120 }
                    NumberAnimation { target: parent; property: "opacity"; to: 0.7; duration: 180 }
                }
            }
        }
    }
}
