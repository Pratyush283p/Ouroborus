pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.Services
import qs.components
import qs.services

// NOTE(fork): Hitodama AI Companion Island - a live, expressive floating spirit
// in the Notch inspired by Hitodama AI. Dedicated to real-time audio visualizer
// waveforms, dancing reactive bubbles, and expressive companion states with zero text clutter.
Item {
    id: root

    readonly property bool isListening: NotchIsland.companionListening
    readonly property bool isSpeaking: NotchIsland.companionSpeaking
    readonly property bool isThinking: NotchIsland.companionThinking

    // Audio frequency readings from Cava or simulated speech wave
    readonly property var cava: root.isListening ? Audio.cava.values : []

    ServiceRef {
        service: root.isListening ? Audio.cava : null
    }

    implicitWidth: layout.implicitWidth + Tokens.spacing.medium * 2
    implicitHeight: Math.max(34, layout.implicitHeight)

    // Breathing / floating spirit animation
    property real floatOffset: 0
    property real pulseScale: 1.0

    SequentialAnimation on floatOffset {
        loops: Animation.Infinite
        running: root.visible

        NumberAnimation {
            to: -2.5
            duration: 1200
            easing.type: Easing.InOutQuad
        }
        NumberAnimation {
            to: 2.5
            duration: 1200
            easing.type: Easing.InOutQuad
        }
    }

    SequentialAnimation on pulseScale {
        loops: Animation.Infinite
        running: root.visible

        NumberAnimation {
            to: 1.08
            duration: 900
            easing.type: Easing.InOutSine
        }
        NumberAnimation {
            to: 0.96
            duration: 900
            easing.type: Easing.InOutSine
        }
    }

    // Blinking animation for spirit eyes
    property bool eyesClosed: false
    Timer {
        interval: 3200
        repeat: true
        running: root.visible
        onTriggered: {
            root.eyesClosed = true;
            blinkTimer.restart();
        }
    }
    Timer {
        id: blinkTimer
        interval: 160
        onTriggered: root.eyesClosed = false
    }

    // Dynamic aura colour based on Hitodama state
    readonly property color spiritColor: {
        if (root.isListening) return "#A855F7"; // Electric Violet
        if (root.isThinking)  return "#F59E0B"; // Ethereal Amber
        if (root.isSpeaking)  return "#06B6D4"; // Cyan / Teal
        return Colours.palette.m3primary;       // Natural theme accent
    }

    RowLayout {
        id: layout
        anchors.centerIn: parent
        spacing: Tokens.spacing.small

        // Left Audio-Reactive Soundwave Bubbles
        Row {
            Layout.alignment: Qt.AlignVCenter
            spacing: 3

            Repeater {
                model: 4

                Rectangle {
                    required property int index
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3.5
                    // Modulate height based on state and Cava readings
                    readonly property real baseAmp: {
                        if (root.isListening) {
                            const val = root.cava && root.cava.length > index ? (root.cava[index] || 0) : 0;
                            return Math.max(0.2, val * 1.4);
                        }
                        if (root.isSpeaking) {
                            return Math.sin((index + 1) * 1.5 + root.floatOffset) * 0.4 + 0.6;
                        }
                        if (root.isThinking) {
                            return 0.35 + (index % 2) * 0.25;
                        }
                        return 0.18;
                    }

                    height: Math.max(3, 18 * baseAmp)
                    radius: width / 2
                    color: Qt.alpha(root.spiritColor, 0.4 + baseAmp * 0.5)

                    Behavior on height {
                        NumberAnimation {
                            duration: 80
                            easing.type: Easing.OutQuad
                        }
                    }
                }
            }
        }

        // Central Hitodama Spirit Orb
        Item {
            id: spirit
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: 28
            implicitHeight: 28
            transform: [
                Translate { y: root.floatOffset },
                Scale {
                    origin.x: 14; origin.y: 14
                    xScale: root.pulseScale
                    yScale: root.pulseScale
                }
            ]

            // Soft glowing aura
            Rectangle {
                anchors.centerIn: parent
                width: parent.width + 6
                height: parent.height + 6
                radius: width / 2
                color: Qt.alpha(root.spiritColor, 0.25)
                opacity: root.isListening || root.isSpeaking ? 1.0 : 0.6

                Behavior on color {
                    ColorAnimation { duration: 250 }
                }
            }

            // Spirit Body Orb
            Rectangle {
                id: spiritOrb
                anchors.centerIn: parent
                width: 22
                height: 22
                radius: width / 2
                color: root.spiritColor

                Behavior on color {
                    ColorAnimation { duration: 250 }
                }

                // Inner spirit core highlight
                Rectangle {
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.topMargin: 3
                    width: 8
                    height: 5
                    radius: 3
                    color: Qt.alpha("#FFFFFF", 0.6)
                }

                // Spirit Eyes
                Row {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 1
                    spacing: 5
                    visible: !root.eyesClosed

                    // Left Eye
                    Rectangle {
                        width: root.isListening ? 3 : (root.isSpeaking ? 3.5 : 2.5)
                        height: root.isSpeaking ? 1.5 : (root.isListening ? 3.5 : 2.5)
                        radius: 1.5
                        color: "#FFFFFF"
                    }

                    // Right Eye
                    Rectangle {
                        width: root.isListening ? 3 : (root.isSpeaking ? 3.5 : 2.5)
                        height: root.isSpeaking ? 1.5 : (root.isListening ? 3.5 : 2.5)
                        radius: 1.5
                        color: "#FFFFFF"
                    }
                }

                // Blinking closed eye slits
                Row {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 1
                    spacing: 5
                    visible: root.eyesClosed

                    Rectangle { width: 3; height: 1; radius: 0.5; color: "#FFFFFF" }
                    Rectangle { width: 3; height: 1; radius: 0.5; color: "#FFFFFF" }
                }
            }

            // Orbiting energy particle for thinking state
            Rectangle {
                id: orbitParticle
                anchors.centerIn: parent
                width: 4
                height: 4
                radius: 2
                color: "#FFFFFF"
                visible: root.isThinking

                property real angle: 0
                NumberAnimation on angle {
                    from: 0; to: 360; duration: 1000
                    loops: Animation.Infinite
                    running: root.visible && root.isThinking && PowerSaving.animations
                }

                transform: [
                    Translate {
                        x: 14 * Math.cos(orbitParticle.angle * Math.PI / 180)
                        y: 14 * Math.sin(orbitParticle.angle * Math.PI / 180)
                    }
                ]
            }
        }

        // Right Audio-Reactive Soundwave Bubbles
        Row {
            Layout.alignment: Qt.AlignVCenter
            spacing: 3

            Repeater {
                model: 4

                Rectangle {
                    required property int index
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3.5
                    readonly property real baseAmp: {
                        if (root.isListening) {
                            const val = root.cava && root.cava.length > (index + 4) ? (root.cava[index + 4] || 0) : 0;
                            return Math.max(0.2, val * 1.4);
                        }
                        if (root.isSpeaking) {
                            return Math.cos((index + 1) * 1.5 + root.floatOffset) * 0.4 + 0.6;
                        }
                        if (root.isThinking) {
                            return 0.35 + ((index + 1) % 2) * 0.25;
                        }
                        return 0.18;
                    }

                    height: Math.max(3, 18 * baseAmp)
                    radius: width / 2
                    color: Qt.alpha(root.spiritColor, 0.4 + baseAmp * 0.5)

                    Behavior on height {
                        NumberAnimation {
                            duration: 80
                            easing.type: Easing.OutQuad
                        }
                    }
                }
            }
        }
    }
}
