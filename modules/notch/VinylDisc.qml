pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

Item {
    id: root

    property real size: 42
    property string artUrl: ""
    property bool spinning: false

    implicitWidth: size
    implicitHeight: size
    Layout.preferredWidth: size
    Layout.preferredHeight: size
    Layout.alignment: Qt.AlignVCenter

    Item {
        id: discBody

        anchors.fill: parent

        // Stepped decorative rotation timer that preserves rotation angle across pauses
        Timer {
            property real last: Date.now()

            interval: PowerSaving.frameMs
            repeat: true
            running: root.spinning && PowerSaving.animations && !PowerSaving.onBattery && root.visible
            onRunningChanged: last = Date.now()
            onTriggered: {
                const now = Date.now();
                discBody.rotation = (discBody.rotation + (now - last) / 12000 * 360) % 360;
                last = now;
            }
        }

        // Vinyl outer disc body
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: "#0e0e12"
            border.color: Qt.alpha(Colours.palette.m3outlineVariant, 0.45)
            border.width: 1
        }

        // Concentric vinyl grooves
        Repeater {
            model: 4

            Rectangle {
                required property int index

                anchors.centerIn: parent
                width: parent.width * (0.92 - index * 0.10)
                height: width
                radius: width / 2
                color: "transparent"
                border.color: Qt.alpha("#ffffff", 0.06 + index * 0.02)
                border.width: 1
            }
        }

        // Inner circular album art clipped cleanly with ClipRect
        Item {
            id: artContainer

            anchors.centerIn: parent
            width: Math.round(parent.width * 0.60)
            height: width

            ClipRect {
                anchors.fill: parent
                radius: width / 2
                color: Colours.palette.m3surfaceContainerHigh

                Image {
                    id: artImg

                    anchors.fill: parent
                    source: root.artUrl !== "" ? root.artUrl : ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: root.artUrl !== ""
                    cache: true
                }

                // Fallback note icon if no album art or while loading
                MaterialIcon {
                    anchors.centerIn: parent
                    visible: root.artUrl === "" || artImg.status !== Image.Ready
                    text: "music_note"
                    fontStyle: Tokens.font.icon.small
                    color: Colours.palette.m3primary
                }
            }

            // Light sheen over art so rotation is discernible even on flat color art
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                gradient: Gradient {
                    orientation: Gradient.Horizontal

                    GradientStop {
                        position: 0
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.12)
                    }
                    GradientStop {
                        position: 0.5
                        color: "transparent"
                    }
                    GradientStop {
                        position: 1
                        color: Qt.alpha(Colours.palette.m3shadow, 0.20)
                    }
                }
            }

            // Center spindle hole
            Rectangle {
                anchors.centerIn: parent
                width: Math.round(parent.width * 0.24)
                height: width
                radius: width / 2
                color: "#0a0a0d"
                border.color: Qt.alpha("#ffffff", 0.4)
                border.width: 1
            }
        }
    }
}
