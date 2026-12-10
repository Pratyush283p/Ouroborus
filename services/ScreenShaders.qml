pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Caelestia
import qs.components
import qs.utils

// Software brightness + tint overlay using a click-through Wayland overlay window.
Singleton {
    id: root

    readonly property var presets: ["normal", "warm", "dark", "grayscale"]
    property string preset: "normal"
    property real brightness: 1.0

    function presetLabel(): string {
        if (preset === "warm")
            return qsTr("Warm");
        if (preset === "dark")
            return qsTr("Dimmed");
        if (preset === "grayscale")
            return qsTr("Cool Dim");
        return qsTr("Normal");
    }

    function presetIcon(): string {
        if (preset === "warm")
            return "wb_sunny";
        if (preset === "dark")
            return "brightness_2";
        if (preset === "grayscale")
            return "ac_unit";
        return "contrast";
    }

    function setPreset(name: string): void {
        if (presets.includes(name))
            preset = name;
    }

    function cyclePreset(): void {
        const idx = presets.indexOf(preset);
        preset = presets[(idx + 1) % presets.length];
    }

    function setBrightness(value: real): void {
        brightness = Math.max(0.15, Math.min(1.0, value));
    }

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            required property ShellScreen modelData

            readonly property real dimAlpha: Math.max(0, Math.min(0.85, (1.0 - root.brightness) * 0.88 + (root.preset === "dark" ? 0.25 : 0.0)))
            readonly property color tintColor: {
                if (root.preset === "warm")
                    return Qt.rgba(0.95, 0.48, 0.08, Math.max(0.16, dimAlpha * 0.65));
                if (root.preset === "grayscale")
                    return Qt.rgba(0.08, 0.12, 0.20, Math.max(0.18, dimAlpha));
                return Qt.rgba(0, 0, 0, dimAlpha);
            }

            screen: modelData
            visible: dimAlpha > 0.005 || root.preset !== "normal"
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "caelestia-screen-dimmer"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            anchors.right: true

            Rectangle {
                anchors.fill: parent
                color: tintColor

                Behavior on color {
                    ColorAnimation {
                        duration: 120
                    }
                }
            }
        }
    }
}
