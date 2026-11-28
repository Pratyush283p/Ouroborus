pragma Singleton
import QtQuick
import Caelestia.Config
import qs.services

Item {
    id: root

    property string fontFamily: (typeof GlobalConfig !== "undefined" && GlobalConfig.appearance && GlobalConfig.appearance.font && GlobalConfig.appearance.font.body) ? GlobalConfig.appearance.font.body.family : "sans-serif"
    property int borderRadius: 12
    readonly property bool liquidGlass: false
    readonly property real glassTint: 0.14
    readonly property real glassFrost: 0.35
    readonly property real glassElementOpacity: 0.1
    property int clampedBorderRadius: 12

    readonly property color base: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3surfaceContainerLowest : "#11111b"
    readonly property color mantle: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3surfaceContainerLow : "#181825"
    readonly property color crust: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3surfaceDim : "#11111b"
    readonly property color text: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3onSurface : "#cdd6f4"
    readonly property color subtext0: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3onSurfaceVariant : "#a6adc8"
    readonly property color subtext1: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3outline : "#bac2de"
    readonly property color surface0: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3surfaceContainer : "#313244"
    readonly property color surface1: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3surfaceContainerHigh : "#45475a"
    readonly property color surface2: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3surfaceContainerHighest : "#585b70"
    readonly property color overlay0: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3outline : "#6c7086"
    readonly property color overlay1: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3outlineVariant : "#7f849c"
    readonly property color overlay2: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3outline : "#9399b2"
    readonly property color blue: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3secondary : "#89b4fa"
    readonly property color sapphire: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3tertiary : "#74c7ec"
    readonly property color peach: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3tertiaryFixed : "#fab387"
    readonly property color green: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3success : "#a6e3a1"
    readonly property color red: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3error : "#f38ba8"
    readonly property color mauve: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3primary : "#cba6f7"
    readonly property color pink: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3primaryFixed : "#f5c2e7"
    readonly property color yellow: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3tertiary : "#f9e2af"
    readonly property color maroon: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3errorContainer : "#eba0ac"
    readonly property color teal: (typeof Colours !== "undefined" && Colours.palette) ? Colours.palette.m3tertiaryFixedDim : "#94e2d5"

    readonly property string iconFont: "JetBrainsMono Nerd Font"
    readonly property bool iconFontReady: true
}
