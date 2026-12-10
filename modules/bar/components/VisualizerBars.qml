pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.services

// Compact Material 3 audio spectrum bars driven by Audio.cava.values.
Item {
    id: root

    property color colour: Colours.palette.m3primary
    property int bars: 8
    readonly property bool hasAudio: Players.active?.isPlaying ?? false

    visible: hasAudio
    implicitWidth: visible ? row.implicitWidth : 0
    implicitHeight: 16

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 2

        Repeater {
            model: root.bars

            Rectangle {
                required property int index

                readonly property real rawVal: {
                    if (!root.hasAudio)
                        return 0;
                    const vals = Audio.cava.values;
                    if (!vals || vals.length === 0)
                        return 0;
                    const idx = Math.min(vals.length - 1, Math.floor(index * vals.length / root.bars));
                    return Math.max(0.15, Math.min(1.0, (vals[idx] ?? 0) / 100));
                }

                anchors.bottom: parent.bottom
                width: 2.5
                height: Math.max(3, Math.round(rawVal * 15))
                radius: 1.5
                color: root.colour

                Behavior on height {
                    NumberAnimation {
                        duration: 65
                    }
                }
            }
        }
    }
}
