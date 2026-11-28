pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.components.effects
import qs.services

Item {
    id: root

    required property var modelData
    required property ScreenState screenState

    scale: 0.5
    opacity: 0
    z: PathView.z ?? 0

    readonly property bool isCurrent: PathView.isCurrentItem ?? false
    readonly property bool isClockwork: Boolean(root.modelData && root.modelData.hasVariants)
    readonly property bool isActive: LockThemes.isCurrent(root.modelData)
    readonly property string activeVariant: LockThemes.currentVariantName(root.modelData)

    property string selectedVariant: {
        if (LockThemes.currentTheme === "neo-orbital") return "neo-orbital";
        if (LockThemes.currentTheme === "tape") return "tape";
        return "orbital";
    }

    Component.onCompleted: {
        scale = Qt.binding(() => PathView.isCurrentItem ? 1 : PathView.onPath ? 0.8 : 0);
        opacity = Qt.binding(() => PathView.onPath ? 1 : 0);
    }

    implicitWidth: imageBox.width + Tokens.padding.medium * 2
    implicitHeight: imageBox.height + label.height + Tokens.spacing.extraSmall + Tokens.padding.large + Tokens.padding.medium

    StateLayer {
        radius: Tokens.rounding.large
        onClicked: {
            if (root.modelData) {
                if (root.isClockwork) {
                    LockThemes.openVariantPicker(root.modelData);
                } else if (root.modelData.id) {
                    LockThemes.applyTheme(root.modelData.id);
                    root.screenState.launcher = false;
                }
            }
        }
    }

    Elevation {
        anchors.fill: imageBox
        radius: imageBox.radius
        visible: opacity > 0
        opacity: root.isCurrent ? 1 : 0
        level: 4

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    ClipRect {
        id: imageBox

        anchors.horizontalCenter: parent.horizontalCenter
        y: Tokens.padding.large
        color: Colours.tPalette.m3surfaceContainer
        radius: Tokens.rounding.large

        implicitWidth: Tokens.sizes.launcher.wallpaperWidth
        implicitHeight: implicitWidth / 16 * 9

        MaterialIcon {
            anchors.centerIn: parent
            text: "lock_clock"
            color: Colours.tPalette.m3outline
            fontStyle: Tokens.font.icon.builders.extraLarge.scale(2).weight(Font.DemiBold).build()
        }

        // Static thumbnail preview
        Image {
            id: staticThumb
            anchors.fill: parent
            source: {
                if (root.isClockwork) {
                    if (root.selectedVariant === "neo-orbital") return "file:///home/pratyush283p/.local/share/caelestia/lockthemes/thumbnails/neo-orbital.png";
                    if (root.selectedVariant === "tape") return "file:///home/pratyush283p/.local/share/caelestia/lockthemes/thumbnails/tape.png";
                    return "file:///home/pratyush283p/.local/share/caelestia/lockthemes/thumbnails/orbital.png";
                }
                return root.modelData ? (root.modelData.preview || "") : "";
            }
            fillMode: Image.PreserveAspectCrop
            visible: !animGif.visible
            asynchronous: true
            cache: true
            sourceSize.width: Math.round(parent.width)
            sourceSize.height: Math.round(parent.height)
        }

        // Animated GIF when focused
        AnimatedImage {
            id: animGif
            anchors.fill: parent
            source: {
                if (!root.isCurrent) return "";
                if (root.isClockwork) {
                    if (root.selectedVariant === "neo-orbital") return "file:///home/pratyush283p/.local/share/caelestia/lockthemes/gifs/neo_orbital.gif";
                    if (root.selectedVariant === "tape") return "file:///home/pratyush283p/.local/share/caelestia/lockthemes/gifs/clockwork_tape.gif";
                    return "file:///home/pratyush283p/.local/share/caelestia/lockthemes/gifs/clockwork_orbital.gif";
                }
                return (root.modelData && root.modelData.gif) ? root.modelData.gif : "";
            }
            fillMode: Image.PreserveAspectCrop
            visible: root.isCurrent && ((root.isClockwork) || (root.modelData && root.modelData.gif)) && status === AnimatedImage.Ready
            playing: root.isCurrent
            asynchronous: true
            sourceSize.width: Math.round(parent.width)
            sourceSize.height: Math.round(parent.height)
        }

        // Category badge (Top-Left)
        StyledRect {
            z: 2
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: Tokens.spacing.small

            color: Qt.rgba(Colours.palette.m3surfaceContainer.r, Colours.palette.m3surfaceContainer.g, Colours.palette.m3surfaceContainer.b, 0.85)
            radius: Tokens.rounding.small
            implicitWidth: catLayout.implicitWidth + Tokens.padding.small * 2
            implicitHeight: catLayout.implicitHeight + Tokens.padding.extraSmall * 2

            Row {
                id: catLayout
                anchors.centerIn: parent
                spacing: Tokens.spacing.extraSmall

                MaterialIcon {
                    text: root.modelData && root.modelData.category === "Pixel Art" ? "videocam" : root.modelData && root.modelData.category === "Clockwork" ? "schedule" : "sports_esports"
                    fontStyle: Tokens.font.icon.small
                    color: Colours.palette.m3onSurface
                    anchors.verticalCenter: parent.verticalCenter
                }
                StyledText {
                    text: root.isClockwork ? "Clockwork" : (root.modelData ? (root.modelData.category || "Theme") : "Theme")
                    font: Tokens.font.label.small
                    color: Colours.palette.m3onSurface
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        // Active indicator badge (Top-Right)
        StyledRect {
            z: 2
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: Tokens.spacing.small
            visible: root.isActive

            color: Colours.palette.m3primary
            radius: Tokens.rounding.small
            implicitWidth: activeLayout.implicitWidth + Tokens.padding.small * 2
            implicitHeight: activeLayout.implicitHeight + Tokens.padding.extraSmall * 2

            Row {
                id: activeLayout
                anchors.centerIn: parent
                spacing: Tokens.spacing.extraSmall

                MaterialIcon {
                    text: "check_circle"
                    fontStyle: Tokens.font.icon.small
                    color: Colours.palette.m3onPrimary
                    anchors.verticalCenter: parent.verticalCenter
                }
                StyledText {
                    text: root.activeVariant ? `Active: ${root.activeVariant}` : "Active"
                    font: Tokens.font.label.small
                    color: Colours.palette.m3onPrimary
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        // Floating Minimalist Variant HUD Capsule (Clockwork Only)
        StyledRect {
            id: variantCapsule
            z: 4
            visible: root.isClockwork
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Tokens.spacing.small

            implicitHeight: 30
            implicitWidth: variantCapsuleRow.implicitWidth + 8
            radius: Tokens.rounding.full

            color: Qt.rgba(0, 0, 0, 0.8)
            border.width: 1
            border.color: Qt.rgba(255, 255, 255, 0.15)

            Row {
                id: variantCapsuleRow
                anchors.centerIn: parent
                spacing: 2

                readonly property var variants: [
                    { id: "orbital", name: "Orbital" },
                    { id: "tape", name: "Tape" },
                    { id: "neo-orbital", name: "Neo" }
                ]

                Repeater {
                    model: variantCapsuleRow.variants

                    Item {
                        id: varPill
                        required property var modelData

                        implicitWidth: varPillContent.implicitWidth + 14
                        implicitHeight: 24

                        readonly property bool isSelected: root.selectedVariant === modelData.id
                        readonly property bool isActuallyActive: LockThemes.currentTheme === modelData.id

                        StyledRect {
                            anchors.fill: parent
                            radius: Tokens.rounding.full
                            color: varPill.isSelected ? Colours.palette.m3primary : "transparent"

                            Behavior on color {
                                ColorAnimation { duration: 150 }
                            }

                            Row {
                                id: varPillContent
                                anchors.centerIn: parent
                                spacing: 3

                                MaterialIcon {
                                    visible: varPill.isActuallyActive
                                    text: "check"
                                    fontStyle: Tokens.font.icon.small
                                    color: varPill.isSelected ? Colours.palette.m3onPrimary : Colours.palette.m3primary
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                StyledText {
                                    text: varPill.modelData.name
                                    font: Tokens.font.label.small
                                    color: varPill.isSelected ? Colours.palette.m3onPrimary : Qt.rgba(1, 1, 1, 0.85)
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            HoverHandler {
                                onHoveredChanged: if (hovered) root.selectedVariant = varPill.modelData.id
                            }

                            StateLayer {
                                radius: Tokens.rounding.full
                                onClicked: {
                                    root.selectedVariant = varPill.modelData.id;
                                    LockThemes.applyTheme(varPill.modelData.id);
                                    root.screenState.launcher = false;
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    StyledText {
        id: label

        anchors.top: imageBox.bottom
        anchors.topMargin: Tokens.spacing.extraSmall
        anchors.horizontalCenter: parent.horizontalCenter

        width: imageBox.width - Tokens.padding.medium * 2
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        renderType: Text.QtRendering
        text: {
            if (!root.modelData) return "";
            if (root.isClockwork) {
                let vName = root.selectedVariant === "neo-orbital" ? "Neo-Brutalism" : root.selectedVariant === "tape" ? "Tape" : "Orbital";
                return `Clockwork — ${vName}`;
            }
            return root.modelData.name;
        }
        font: Tokens.font.label.medium
        color: root.isCurrent ? Colours.palette.m3primary : Colours.palette.m3onSurface
    }

    Behavior on scale {
        Anim {}
    }

    Behavior on opacity {
        Anim {
            type: Anim.DefaultEffects
        }
    }
}
