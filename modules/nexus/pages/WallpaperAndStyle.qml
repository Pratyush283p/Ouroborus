pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.components.widgets
import qs.components.images
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root

    // TRANSLATORS: %1 = an opacity from 0 to 100
    function percent(value: real): string {
        return Tr.tr("%1%").arg(Math.round(value * 100));
    }

    readonly property var shaderOptions: [
        { id: "normal", label: Tr.tr("Normal"), icon: "contrast" },
        { id: "warm", label: Tr.tr("Warm"), icon: "wb_sunny" },
        { id: "dark", label: Tr.tr("Dimmed"), icon: "brightness_2" },
        { id: "grayscale", label: Tr.tr("Cool Dim"), icon: "ac_unit" }
    ]

    title: Tr.tr("Wallpaper & style")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        ClipRect {
            id: wallWrapper

            Layout.alignment: Qt.AlignHCenter
            implicitWidth: {
                const screen = root.nState.screen;
                return implicitHeight / screen.height * screen.width;
            }
            implicitHeight: {
                const screen = root.nState.screen;
                const cWidth = root.cappedWidth;
                return Math.min(Math.round(cWidth * 0.4), cWidth / screen.width * screen.height);
            }

            color: Colours.tPalette.m3surfaceContainer
            radius: Tokens.rounding.large

            Loader {
                anchors.centerIn: parent
                opacity: 0
                active: false

                sourceComponent: ColumnLayout {
                    spacing: Tokens.spacing.small

                    MaterialIcon {
                        Layout.alignment: Qt.AlignHCenter
                        text: "wallpaper"
                        color: Colours.palette.m3primary
                        fontStyle: Tokens.font.icon.extraLarge
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: Tr.tr("skwd-wall-v2 Native Engine Active")
                        color: Colours.palette.m3onSurface
                        font: Tokens.font.title.small
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: Tr.tr("Wallpapers, widgets, depth outlines, and dynamic colours are managed by skwd-wall-v2")
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.label.small
                    }

                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: Tokens.spacing.small
                        spacing: Tokens.spacing.small

                        TextButton {
                            text: Tr.tr("Open Selector")
                            type: TextButton.Filled
                            onClicked: Quickshell.execDetached(["skwd-wall-v2"])
                        }

                        TextButton {
                            text: Tr.tr("Engine Settings")
                            type: TextButton.Tonal
                            onClicked: Quickshell.execDetached(["skwd-wall-v2", "--settings"])
                        }
                    }
                }

                Behavior on opacity {
                    Anim {
                        type: Anim.SlowEffects
                    }
                }
            }

            Item {
                id: mediaPreview

                anchors.fill: parent
                opacity: 1

                readonly property bool isLive: Wallpapers.isVideoPath(Wallpapers.current)
                readonly property string liveSource: isLive ? Wallpapers.playbackPath(Wallpapers.current) : ""
                readonly property string thumbSource: isLive ? Wallpapers.videoThumbSource(Wallpapers.current) : ""

                Behavior on opacity {
                    Anim {
                        type: Anim.SlowEffects
                    }
                }

                Component.onDestruction: {
                    if (previewPlayer.playbackState === MediaPlayer.PlayingState)
                        previewPlayer.stop();
                }

                // Live Wallpaper Video Preview
                VideoOutput {
                    id: previewVideoOutput

                    anchors.fill: parent
                    fillMode: VideoOutput.PreserveAspectCrop
                    visible: mediaPreview.isLive && previewPlayer.playbackState === MediaPlayer.PlayingState
                }

                MediaPlayer {
                    id: previewPlayer

                    videoOutput: previewVideoOutput
                    audioOutput: null
                    loops: MediaPlayer.Infinite
                    source: mediaPreview.isLive && mediaPreview.liveSource ? (mediaPreview.liveSource.startsWith("file://") ? mediaPreview.liveSource : ("file://" + mediaPreview.liveSource)) : ""

                    Component.onCompleted: {
                        if (mediaPreview.isLive)
                            play();
                    }

                    onSourceChanged: {
                        if (mediaPreview.isLive && source)
                            play();
                        else
                            stop();
                    }
                }

                // Static Wallpaper or Live Wallpaper Thumbnail fallback
                CachingImage {
                    id: previewImage

                    anchors.fill: parent
                    visible: !mediaPreview.isLive || previewPlayer.playbackState !== MediaPlayer.PlayingState
                    path: mediaPreview.isLive ? mediaPreview.thumbSource : Wallpapers.current
                }

                // "LIVE" badge indicator for live wallpapers
                StyledRect {
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    anchors.margins: Tokens.spacing.medium
                    visible: mediaPreview.isLive
                    color: Qt.rgba(Colours.palette.m3surfaceContainer.r, Colours.palette.m3surfaceContainer.g, Colours.palette.m3surfaceContainer.b, 0.8)
                    radius: Tokens.rounding.full
                    implicitWidth: liveBadgeRow.implicitWidth + Tokens.padding.medium * 2
                    implicitHeight: liveBadgeRow.implicitHeight + Tokens.padding.extraSmall * 2

                    Row {
                        id: liveBadgeRow

                        anchors.centerIn: parent
                        spacing: Tokens.spacing.extraSmall

                        MaterialIcon {
                            text: "smart_display"
                            fontStyle: Tokens.font.icon.small
                            color: Colours.palette.m3primary
                        }

                        StyledText {
                            text: qsTr("LIVE")
                            font: Tokens.font.label.small
                            color: Colours.palette.m3onSurface
                        }
                    }
                }
            }
        }

        ButtonRow {
            Layout.alignment: Qt.AlignHCenter
            spacing: Tokens.spacing.small

            IconTextButton {
                icon: "wallpaper"
                text: Tr.tr("Wallpapers")
                font: Tokens.font.body.large
                isRound: true
                shapeMorph: true
                type: IconTextButton.Tonal
                horizontalPadding: Tokens.padding.extraLarge
                verticalPadding: Tokens.padding.medium
                disabled: false
                onClicked: root.nState.openSubPage(1) // Wallpaper page
            }

            IconTextButton {
                icon: "palette"
                text: Tr.tr("Colours")
                font: Tokens.font.body.large
                isRound: true
                shapeMorph: true
                type: IconTextButton.Tonal
                horizontalPadding: Tokens.padding.extraLarge
                verticalPadding: Tokens.padding.medium
                onClicked: root.nState.openSubPage(3) // Colours page
            }

            IconTextButton {
                icon: "tune"
                text: Tr.tr("Settings")
                font: Tokens.font.body.large
                isRound: true
                shapeMorph: true
                type: IconTextButton.Tonal
                horizontalPadding: Tokens.padding.extraLarge
                verticalPadding: Tokens.padding.medium
                disabled: false
                onClicked: Quickshell.execDetached(["skwd-wall-v2", "--settings"])
            }
        }

        ToggleRow {
            first: true
            // SEARCH: opacity translucent see through
            text: Tr.tr("Transparency")
            // TRANSLATORS: %1/%2 = opacity values from 0 to 1 for the base surface and layered surfaces
            subtext: Tr.tr("Base %1, layers %2").arg(Colours.transparency.base).arg(Colours.transparency.layers)
            checked: Colours.transparency.enabled
            onToggled: GlobalConfig.appearance.transparency.enabled = checked
        }

        // NOTE(fork): how long everything the shell animates takes, as a multiplier on the whole
        // set of durations at once. The defaults are Material 3's expressive ones, which are on the
        // slow side for a panel that opens and closes all day; below 1 the shell moves the same way,
        // just more briskly. 0 would stop the motion being animation at all, so it stops short of it.
        StepperRow {
            last: true
            label: Tr.tr("Animation speed")
            subtext: Tr.tr("How long the shell's own animations take, as a multiple of the usual; lower is quicker")
            value: Config.appearance.anim.durations.scale
            from: 0.1
            to: 2
            stepSize: 0.05
            onMoved: v => GlobalConfig.appearance.anim.durations.scale = v
        }

        // NOTE(fork): window transparency is Hyprland's, not the shell's - the Transparency
        // switch above only reaches the shell's own panels and popups, while this reaches every
        // window on screen. It is one value rather than a focused/unfocused pair because the
        // dots pin all non-fullscreen windows to a single opacity; see services/WindowSettings.
        SectionHeader {
            text: Tr.tr("Windows")
        }

        StepperRow {
            first: true
            // SEARCH: corner radius rounded corners window rounding
            label: Tr.tr("Window corner radius")
            subtext: Tr.tr("Radius of every window's corners, in pixels; the border around the desktop follows it")
            value: WindowSettings.rounding
            from: 0
            to: 40
            stepSize: 1
            onMoved: v => WindowSettings.setRounding(v)
        }

        SliderRow {
            last: false
            icon: "web_asset"
            label: Tr.tr("Window opacity")
            valueLabel: root.percent(WindowSettings.value)
            value: WindowSettings.value
            // A window you are working in has to stay readable, so it can go a little
            // see-through but not far
            from: 0.5
            to: 1
            stepSize: 0.01
            onMoved: v => WindowSettings.set(v)
        }

        ToggleRow {
            Layout.topMargin: Tokens.spacing.extraSmall / 2 - parent.spacing
            last: true
            text: Tr.tr("Wallpaper behavior")
            subtext: Tr.tr("Smart pause, battery limits and performance rules")
            checked: Wallpapers.behaviorEnabled
            onToggled: {
                Wallpapers.behaviorEnabled = checked;
                Wallpapers.saveSettings();
            }
        }

        SectionHeader {
            text: Tr.tr("Screen shader")
        }

        ConnectedRect {
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: shaderLayout.implicitHeight + Tokens.padding.medium * 2

            RowLayout {
                id: shaderLayout

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.small

                Repeater {
                    model: root.shaderOptions

                    StyledRect {
                        id: shaderChip

                        required property var modelData
                        readonly property bool active: ScreenShaders.preset === modelData.id

                        Layout.fillWidth: true
                        implicitHeight: 40
                        radius: Tokens.rounding.normal
                        color: active ? Colours.palette.m3primary : Colours.tPalette.m3surfaceContainerHigh

                        StateLayer {
                            radius: parent.radius
                            color: shaderChip.active ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                            onClicked: ScreenShaders.setPreset(shaderChip.modelData.id)
                        }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: Tokens.spacing.extraSmall

                            MaterialIcon {
                                text: shaderChip.modelData.icon
                                color: shaderChip.active ? Colours.palette.m3onPrimary : Colours.palette.m3onSurfaceVariant
                            }

                            StyledText {
                                text: shaderChip.modelData.label
                                color: shaderChip.active ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                                font: Tokens.font.label.medium
                            }
                        }
                    }
                }
            }
        }
    }
}
