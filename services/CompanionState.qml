pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

/**
 * CompanionState.qml - Global singleton managing Ouroborus Companion (Ava) lifecycle.
 * Supports dual operating modes:
 *   - "normal": Notch Hitodama voice listening AI.
 *   - "graphical": Ava HUD 3D glassmorphic overlay.
 * Ensures zero-resource footprint when inactive by driving lazy loaders.
 */
Singleton {
    id: root

    property bool active: false
    property string aiMode: "graphical" // "normal" or "graphical"
    property string visualMode: "orb"   // "orb" or "avatar"
    property string currentMood: "attentive"
    property string currentExpression: "neutral"
    property string companionName: "Ava"

    property int loyalty: 85
    property int affection: 72
    property int energy: 90
    property int stress: 15

    readonly property string modeConfigPath: Quickshell.env("HOME") + "/.config/caelestia/companion_mode.txt"

    function loadMode() {
        Quickshell.execDetached([
            "python3",
            "-c",
            "import os, sys\np = sys.argv[1]\nif os.path.exists(p):\n with open(p) as f: print(f.read().strip())\nelse: print('graphical')",
            root.modeConfigPath
        ], (stdout) => {
            const m = stdout.trim();
            if (m === "normal" || m === "graphical") {
                root.aiMode = m;
            }
        });
    }

    function saveMode() {
        Quickshell.execDetached([
            "python3",
            "-c",
            "import os, sys\np = sys.argv[1]\nos.makedirs(os.path.dirname(p), exist_ok=True)\nwith open(p, 'w') as f: f.write(sys.argv[2])",
            root.modeConfigPath,
            root.aiMode
        ]);
    }

    Component.onCompleted: loadMode()

    function toggleAiMode() {
        if (root.aiMode === "normal") {
            root.aiMode = "graphical";
            NotchIsland.stopVoice();
            Toaster.toast("Companion Mode", "Switched to Graphical Mode (Ava HUD). Super+Alt+A will open Ava.", "smart_toy");
        } else {
            root.aiMode = "normal";
            root.close();
            Toaster.toast("Companion Mode", "Switched to Normal Mode (Notch Voice). Super+Alt+A will listen in Notch.", "mic");
        }
        root.saveMode();
    }

    function setMode(mode) {
        if (mode === "normal" || mode === "graphical") {
            root.aiMode = mode;
            if (mode === "normal") {
                root.close();
            } else {
                NotchIsland.stopVoice();
            }
            root.saveMode();
        }
    }

    function trigger() {
        if (root.aiMode === "graphical") {
            // Normal one won't work if toggled to graphical
            NotchIsland.stopVoice();
            root.toggle();
        } else {
            // Graphical one won't work if in normal mode
            root.close();
            NotchIsland.toggleVoice();
        }
    }

    function toggle() {
        root.active = !root.active;
        if (!root.active) {
            NotchIsland.companionListening = false;
            NotchIsland.companionSpeaking = false;
            NotchIsland.companionThinking = false;
        }
    }

    function open() {
        root.active = true;
    }

    function close() {
        root.active = false;
        NotchIsland.companionListening = false;
        NotchIsland.companionSpeaking = false;
        NotchIsland.companionThinking = false;
    }
}
