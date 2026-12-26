pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.components
import qs.services
import qs.modules.dashboard.media

// Floating borderless synced lyrics backed directly by Lyrics.lines / Lyrics.indexForTime
// (matching LyricsLineView & LyricsHighlightView), preserving the centered floating karaoke look.
Item {
    id: root

    required property MediaSource source
    required property real position
    required property int currentLine
    required property bool preview
    required property bool editing

    readonly property bool hasLive: source.available && Lyrics.hasLyrics
    readonly property bool playing: source.isPlaying || editing || preview
    readonly property bool showSample: !hasLive && (preview || editing)
    readonly property int activeIndex: hasLive ? (currentLine >= 0 ? currentLine : 0) : 1
    readonly property int pad: 12
    readonly property int gap: 6
    readonly property color ink: Colours.palette.m3onSurface
    readonly property color shade: ink.hslLightness > 0.5 ? "black" : "white"
    readonly property font lineFont: Qt.font({ pixelSize: 22, weight: Font.Medium })
    readonly property font sungFont: Qt.font({ pixelSize: 23, weight: Font.DemiBold })
    readonly property var sampleLines: [
        Tr.tr("Lyrics follow the song here"),
        Tr.tr("The line being sung, as it’s sung"),
        Tr.tr("The next line arrives below")
    ]

    function lineText(entry: var): string {
        if (!entry)
            return "♪";
        if (typeof entry.text === "string" && entry.text.trim() !== "")
            return entry.text.trim();
        if (Array.isArray(entry.words) && entry.words.length > 0) {
            const joined = entry.words.map((w, i) => `${w?.text ?? ""}${i < entry.words.length - 1 && !w?.joinNext ? " " : ""}`).join("").trim();
            if (joined !== "")
                return joined;
        }
        return "♪";
    }

    implicitWidth: 632
    // Bounded safely below 6 grid cells (6 * 40 - 8 = 232px) so WidgetCard never rounds up past its placement box
    implicitHeight: 220

    opacity: hasLive || showSample ? 1 : (source.available && Lyrics.loading ? 0.85 : 0)
    visible: opacity > 0

    Behavior on opacity {
        Anim {
            type: Anim.DefaultEffects
        }
    }

    Text {
        id: probe

        visible: false
        text: "Ag"
        font: root.sungFont
    }

    ListView {
        id: listView

        anchors.fill: parent
        anchors.margins: root.pad
        visible: root.hasLive
        clip: true
        interactive: false
        spacing: root.gap
        model: Lyrics.lines

        currentIndex: root.hasLive ? root.activeIndex : -1
        highlightRangeMode: ListView.ApplyRange
        highlightMoveDuration: PowerSaving.animations ? 420 : 0
        highlightMoveVelocity: -1
        preferredHighlightBegin: Math.max(0, (height - probe.implicitHeight) / 2)
        preferredHighlightEnd: Math.min(height, (height + probe.implicitHeight) / 2)
        displayMarginBeginning: height
        displayMarginEnd: height

        Component.onCompleted: {
            if (currentIndex >= 0 && count > 0)
                positionViewAtIndex(currentIndex, ListView.Center);
        }

        onModelChanged: {
            if (currentIndex >= 0 && count > 0)
                positionViewAtIndex(currentIndex, ListView.Center);
        }

        delegate: Item {
            id: row

            required property var modelData
            required property int index

            readonly property int off: index - root.activeIndex
            readonly property string words: root.lineText(modelData)

            width: listView.width
            height: lineLabel.implicitHeight

            Text {
                id: shadowLabel

                width: parent.width
                y: 1
                text: row.words
                font: row.off === 0 ? root.sungFont : root.lineFont
                color: Qt.rgba(root.shade.r, root.shade.g, root.shade.b, 0.55)
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                transformOrigin: Item.Center
                opacity: lineLabel.opacity
                scale: lineLabel.scale
                visible: opacity > 0
            }

            Text {
                id: lineLabel

                width: parent.width
                text: row.words
                font: row.off === 0 ? root.sungFont : root.lineFont
                color: root.ink
                style: Text.Outline
                styleColor: Qt.rgba(root.shade.r, root.shade.g, root.shade.b, 0.35)
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                transformOrigin: Item.Center
                opacity: row.off === 0 ? 1 : (root.playing && Math.abs(row.off) === 1 ? 0.55 : 0)
                scale: row.off === 0 ? 1 : 0.82
                visible: opacity > 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: PowerSaving.animations ? 320 : 0
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: PowerSaving.animations ? 420 : 0
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }

    Column {
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: root.pad
        visible: root.showSample
        spacing: root.gap

        Repeater {
            model: root.sampleLines

            Item {
                id: sampleRow

                required property string modelData
                required property int index

                readonly property bool isMid: index === 1

                width: parent.width
                height: sampleLabel.implicitHeight

                Text {
                    width: parent.width
                    y: 1
                    text: sampleRow.modelData
                    font: sampleRow.isMid ? root.sungFont : root.lineFont
                    color: Qt.rgba(root.shade.r, root.shade.g, root.shade.b, 0.55)
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    transformOrigin: Item.Center
                    opacity: sampleLabel.opacity
                    scale: sampleLabel.scale
                }

                Text {
                    id: sampleLabel

                    width: parent.width
                    text: sampleRow.modelData
                    font: sampleRow.isMid ? root.sungFont : root.lineFont
                    color: root.ink
                    style: Text.Outline
                    styleColor: Qt.rgba(root.shade.r, root.shade.g, root.shade.b, 0.35)
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    transformOrigin: Item.Center
                    opacity: sampleRow.isMid ? 1 : 0.55
                    scale: sampleRow.isMid ? 1 : 0.82
                }
            }
        }
    }

    Text {
        anchors.centerIn: parent
        width: Math.max(1, parent.width - root.pad * 2)
        visible: !root.hasLive && !root.showSample && root.source.available && Lyrics.loading
        text: Tr.tr("♪  Loading lyrics…")
        font: root.lineFont
        color: root.ink
        style: Text.Outline
        styleColor: Qt.rgba(root.shade.r, root.shade.g, root.shade.b, 0.35)
        horizontalAlignment: Text.AlignHCenter
        opacity: 0.75
    }
}
