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

    property string trackTitle: ""
    property string trackArtist: ""
    property bool isPlaying: false
    property bool expanded: false
    property real maxWidth: expanded ? 640 : 440

    property real playbackPos: 0

    readonly property int currentIndex: Lyrics.hasLyrics ? Lyrics.indexForTime(root.playbackPos) : -1
    readonly property var currentLine: (Lyrics.hasLyrics && currentIndex >= 0 && currentIndex < Lyrics.lines.length) ? Lyrics.lines[currentIndex] : null
    readonly property string currentText: currentLine?.text ?? ""
    readonly property var words: currentLine?.words ?? []
    readonly property bool hasActiveLine: Lyrics.hasLyrics && currentText.trim().length > 0

    readonly property var nextLine: (Lyrics.hasLyrics && currentIndex >= 0 && currentIndex + 1 < Lyrics.lines.length) ? Lyrics.lines[currentIndex + 1] : null
    readonly property string nextText: nextLine?.text ?? ""

    // Auto-fit scale factor: smoothly shrinks long lines down so they don't get cut off
    readonly property real fit: ruler.implicitWidth > 0 ? Math.max(0.68, Math.min(1.0, root.maxWidth / ruler.implicitWidth)) : 1.0
    readonly property font activeFont: (root.expanded ? Tokens.font.title.builders.small.weight(Font.Bold) : Tokens.font.body.builders.medium.weight(Font.SemiBold)).scale(root.fit).build()

    visible: root.expanded || root.hasActiveLine

    implicitHeight: root.expanded ? (expandedColumn.implicitHeight + 4) : Math.max(28, ruler.implicitHeight + 4)
    implicitWidth: {
        if (!root.visible)
            return 0;
        if (root.expanded)
            return Math.min(root.maxWidth, Math.max(expandedColumn.implicitWidth, 340));
        if (!root.hasActiveLine)
            return 0;
        return Math.min(root.maxWidth, ruler.implicitWidth * root.fit + Tokens.spacing.small);
    }

    Timer {
        interval: 60
        repeat: true
        running: root.visible && root.isPlaying
        onTriggered: {
            const raw = Players.recentPlayer ? (Players.recentPlayer.position ?? 0) : (Music.position ?? 0);
            root.playbackPos = raw;
        }
    }

    // Hidden measure ruler to calculate text scaling
    Text {
        id: ruler

        visible: false
        text: root.currentText.length > 0 ? root.currentText : ". . ."
        font: (root.expanded ? Tokens.font.title.builders.small.weight(Font.Bold) : Tokens.font.body.builders.medium.weight(Font.SemiBold)).build()
        renderType: Text.NativeRendering
    }

    TextMetrics {
        id: spaceMetrics

        font: root.activeFont
        text: " "
    }

    // -------------------------------------------------------------
    // EXPANDED MODE (Super + I): 2-Tier Live Lyrics Theater
    // -------------------------------------------------------------
    ColumnLayout {
        id: expandedColumn

        visible: root.expanded
        anchors.centerIn: parent
        spacing: 2

        // Active Line (Hero focus: glowing, karaoke sweep or bold primary text)
        Item {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: root.words.length > 0 ? sweepRowExpanded.implicitWidth : activeFallbackText.implicitWidth
            implicitHeight: Math.max(activeFallbackText.implicitHeight, 22)

            // Karaoke word sweep when word timestamps are available
            Row {
                id: sweepRowExpanded

                anchors.centerIn: parent
                visible: root.hasActiveLine && root.words.length > 0
                spacing: 0

                Repeater {
                    model: root.words

                    Item {
                        id: wordExpItem

                        required property var modelData
                        required property int index

                        readonly property real progress: Lyrics.wordProgress(root.currentIndex, wordExpItem.index, root.playbackPos)
                        readonly property real wordWidth: wordExpLabel.implicitWidth + (wordExpItem.modelData.joinNext ? 0 : spaceMetrics.advanceWidth)

                        implicitWidth: wordWidth
                        implicitHeight: wordExpLabel.implicitHeight

                        // Unsung base text
                        StyledText {
                            id: wordExpLabel

                            text: wordExpItem.modelData.text
                            color: Qt.alpha(Colours.palette.m3onSurfaceVariant, 0.6)
                            font: root.activeFont
                        }

                        // Lit overlay
                        Item {
                            width: Math.round(wordExpLabel.implicitWidth * Math.max(0, Math.min(1, wordExpItem.progress)))
                            height: wordExpLabel.implicitHeight
                            clip: true
                            visible: width > 0

                            StyledText {
                                width: wordExpLabel.implicitWidth
                                text: wordExpItem.modelData.text
                                color: Colours.palette.m3primary
                                font: root.activeFont
                            }
                        }
                    }
                }
            }

            // Fallback active line when word timestamps are not present
            StyledText {
                id: activeFallbackText

                anchors.centerIn: parent
                visible: root.hasActiveLine && root.words.length === 0
                text: root.currentText
                color: Colours.palette.m3primary
                font: root.activeFont
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                width: Math.min(root.maxWidth, implicitWidth)
            }

            // Placeholder when instrumental or no active line
            StyledText {
                anchors.centerIn: parent
                visible: !root.hasActiveLine
                text: root.isPlaying ? (Lyrics.loading ? Tr.tr("Loading lyrics…") : Tr.tr("♪  Listening for lyrics  ♪")) : Tr.tr("Paused")
                color: Colours.palette.m3outline
                font: root.activeFont
                horizontalAlignment: Text.AlignHCenter
            }
        }

        // Upcoming Line Preview (Context preview so lyrics never feel cut off)
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            visible: root.hasActiveLine && root.nextText.length > 0
            text: root.nextText
            color: Qt.alpha(Colours.palette.m3onSurfaceVariant, 0.55)
            font: Tokens.font.label.small
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            Layout.maximumWidth: root.maxWidth - 40
        }
    }

    // -------------------------------------------------------------
    // STANDING MODE (Pill in notch): Fluid Single-Row Karaoke Sweep
    // -------------------------------------------------------------
    Row {
        id: sweepRowStanding

        anchors.verticalCenter: parent.verticalCenter
        visible: !root.expanded && root.hasActiveLine && root.words.length > 0
        spacing: 0

        Repeater {
            model: root.words

            Item {
                id: standingWordItem

                required property var modelData
                required property int index

                readonly property real progress: Lyrics.wordProgress(root.currentIndex, standingWordItem.index, root.playbackPos)
                readonly property real wordWidth: standingWordLabel.implicitWidth + (standingWordItem.modelData.joinNext ? 0 : spaceMetrics.advanceWidth)

                implicitWidth: wordWidth
                implicitHeight: standingWordLabel.implicitHeight

                StyledText {
                    id: standingWordLabel

                    text: standingWordItem.modelData.text
                    color: Qt.alpha(Colours.palette.m3onSurfaceVariant, 0.65)
                    font: root.activeFont
                }

                Item {
                    width: Math.round(standingWordLabel.implicitWidth * Math.max(0, Math.min(1, standingWordItem.progress)))
                    height: standingWordLabel.implicitHeight
                    clip: true
                    visible: width > 0

                    StyledText {
                        width: standingWordLabel.implicitWidth
                        text: standingWordItem.modelData.text
                        color: Colours.palette.m3primary
                        font: root.activeFont
                    }
                }
            }
        }
    }

    // Standing single-line fallback
    StyledText {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(root.maxWidth, implicitWidth)
        visible: !root.expanded && root.hasActiveLine && root.words.length === 0
        horizontalAlignment: Text.AlignLeft
        elide: Text.ElideRight
        text: root.currentText
        color: Colours.palette.m3primary
        font: root.activeFont
    }
}
