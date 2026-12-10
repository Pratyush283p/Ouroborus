pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import qs.utils

// Software brightness + end-4 style screen shader presets via Hyprland decoration:screen_shader.
Singleton {
    id: root

    readonly property var presets: ["normal", "warm", "dark", "grayscale"]
    property string preset: "normal"
    property real brightness: 1.0
    readonly property string shaderPath: `${Paths.cache}/screen_shader.frag`

    function presetLabel(): string {
        if (preset === "warm")
            return Tr.tr("Warm");
        if (preset === "dark")
            return Tr.tr("Anti-Flashbang");
        if (preset === "grayscale")
            return Tr.tr("Grayscale");
        return Tr.tr("Normal");
    }

    function cyclePreset(): void {
        const idx = presets.indexOf(preset);
        preset = presets[(idx + 1) % presets.length];
        apply();
    }

    function setBrightness(value: real): void {
        brightness = Math.max(0.15, Math.min(1.0, value));
        apply();
    }

    function apply(): void {
        if (preset === "normal" && brightness >= 0.995) {
            Quickshell.execDetached(["hyprctl", "keyword", "decoration:screen_shader", "[[EMPTY]]"]);
            return;
        }

        const b = brightness.toFixed(3);
        let body = "";
        if (preset === "warm") {
            body = "    pix.rgb *= vec3(1.0, 0.86, 0.68);\n";
        } else if (preset === "dark") {
            body = "    float luma = dot(pix.rgb, vec3(0.2126, 0.7152, 0.0722));\n"
                 + "    if (luma > 0.55) { pix.rgb = mix(pix.rgb, vec3(1.0) - pix.rgb, 0.82); }\n";
        } else if (preset === "grayscale") {
            body = "    float g = dot(pix.rgb, vec3(0.299, 0.587, 0.114));\n"
                 + "    pix.rgb = vec3(g);\n";
        }

        const src = "#version 300 es\n"
            + "precision mediump float;\n"
            + "in vec2 v_texcoord;\n"
            + "uniform sampler2D tex;\n"
            + "out vec4 fragColor;\n"
            + "void main() {\n"
            + "    vec4 pix = texture(tex, v_texcoord);\n"
            + body
            + `    pix.rgb *= ${b};\n`
            + "    fragColor = pix;\n"
            + "}\n";

        shaderFile.setText(src);
        applyTimer.restart();
    }

    Timer {
        id: applyTimer
        interval: 25
        onTriggered: Quickshell.execDetached(["hyprctl", "keyword", "decoration:screen_shader", root.shaderPath])
    }

    FileView {
        id: shaderFile
        path: root.shaderPath
        printErrors: false
    }
}
