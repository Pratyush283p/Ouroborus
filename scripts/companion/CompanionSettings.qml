pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils
import qs.modules.nexus.common

/**
 * CompanionSettings.qml - Nexus Settings Page for Ouroborus Companion (Project Ava).
 * Kept modular in scripts/companion/ ready to be wired into Nexus when desired.
 */
PageBase {
    id: root

    title: Tr.tr("Ava Companion (Hitodama)")

    readonly property string companionConfigPath: `${Paths.config}/companion_settings.json`

    property bool companionEnabled: false
    property string visualMode: "orb" // "orb" or "avatar"
    property string targetMonitor: "Primary"
    property bool pauseOnFullscreen: true
    property bool speechEnabled: true
    property int speechSpeed: 155
    property int formalityLevel: 80
    property string companionName: "Ava"

    function loadConfig(): void {
        Quickshell.execDetached([
            "python3",
            "-c",
            "import json, sys\ntry:\n with open(sys.argv[1]) as f: d = json.load(f)\n print(json.dumps(d))\nexcept: print('{}')",
            root.companionConfigPath
        ], (stdout) => {
            try {
                const cfg = JSON.parse(stdout);
                if (cfg.enabled !== undefined) root.companionEnabled = cfg.enabled;
                if (cfg.visualMode) root.visualMode = cfg.visualMode;
                if (cfg.targetMonitor) root.targetMonitor = cfg.targetMonitor;
                if (cfg.pauseOnFullscreen !== undefined) root.pauseOnFullscreen = cfg.pauseOnFullscreen;
                if (cfg.speechEnabled !== undefined) root.speechEnabled = cfg.speechEnabled;
                if (cfg.formalityLevel !== undefined) root.formalityLevel = cfg.formalityLevel;
                if (cfg.name) root.companionName = cfg.name;
            } catch(e) {}
        });
    }

    function saveConfig(): void {
        const payload = JSON.stringify({
            enabled: root.companionEnabled,
            visualMode: root.visualMode,
            targetMonitor: root.targetMonitor,
            pauseOnFullscreen: root.pauseOnFullscreen,
            speechEnabled: root.speechEnabled,
            formalityLevel: root.formalityLevel,
            name: root.companionName
        }, null, 2);

        Quickshell.execDetached([
            "python3",
            "-c",
            "import json, sys\nwith open(sys.argv[1], 'w') as f: f.write(sys.argv[2])",
            root.companionConfigPath,
            payload
        ]);
    }

    Component.onCompleted: loadConfig()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        // Banner Card
        StyledRect {
            Layout.fillWidth: true
            implicitHeight: 88
            color: Qt.rgba(Colours.palette.m3primary.r, Colours.palette.m3primary.g, Colours.palette.m3primary.b, 0.12)
            radius: Tokens.rounding.medium
            border.color: Colours.palette.m3primary
            border.width: 1

            RowLayout {
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.medium

                MaterialIcon {
                    text: "smart_toy"
                    fontStyle: Tokens.font.icon.extraLarge
                    color: Colours.palette.m3primary
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        text: Tr.tr("Project Ava // Agentic Desktop Butler")
                        font: Tokens.font.title.small
                        color: Colours.palette.m3onSurface
                    }

                    StyledText {
                        text: Tr.tr("Autonomous humanoid companion with emotional matrix, desktop vision, and 3D avatar.")
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSurfaceVariant
                    }
                }
            }
        }

        // Section: General Activation
        Section {
            title: Tr.tr("General Activation")

            SwitchRow {
                text: Tr.tr("Enable Companion Subsystem")
                description: Tr.tr("Allow Ava to run in background and respond to hotkeys")
                checked: root.companionEnabled
                onCheckedChanged: {
                    root.companionEnabled = checked;
                    root.saveConfig();
                }
            }

            SwitchRow {
                text: Tr.tr("Speech & Voice Synthesis")
                description: Tr.tr("Speak responses aloud using local neural voice (espeak-ng / piper)")
                checked: root.speechEnabled
                onCheckedChanged: {
                    root.speechEnabled = checked;
                    root.saveConfig();
                }
            }

            SwitchRow {
                text: Tr.tr("Zero-Resource Fullscreen Pause")
                description: Tr.tr("Freeze companion rendering while playing fullscreen games (Genshin, WuWa)")
                checked: root.pauseOnFullscreen
                onCheckedChanged: {
                    root.pauseOnFullscreen = checked;
                    root.saveConfig();
                }
            }
        }

        // Section: Visual Mode
        Section {
            title: Tr.tr("Visual Interface")

            ValueRow {
                text: Tr.tr("Rendering Mode")
                description: root.visualMode === "orb" ? Tr.tr("3D Holographic Gyroscope Orb (Hitodama)") : Tr.tr("3D Anime Humanoid Avatar Bust")
                actionText: Tr.tr("Toggle")
                onClicked: {
                    root.visualMode = root.visualMode === "orb" ? "avatar" : "orb";
                    root.saveConfig();
                }
            }

            ValueRow {
                text: Tr.tr("Target Monitor")
                description: root.targetMonitor
                actionText: Tr.tr("Detect")
                onClicked: {
                    root.targetMonitor = "HDMI-A-1";
                    root.saveConfig();
                }
            }
        }

        // Section: Actions & State Reset
        Section {
            title: Tr.tr("Memory & Diagnostics")

            ButtonRow {
                text: Tr.tr("Run Subsystem Diagnostics")
                description: Tr.tr("Audit personality engine, voice synthesizer, and tools")
                buttonText: Tr.tr("Run Test")
                onClicked: {
                    Quickshell.execDetached([
                        Quickshell.env("HOME") + "/.local/share/caelestia-shell/scripts/companion/companion_cli.sh",
                        "test"
                    ]);
                }
            }

            ButtonRow {
                text: Tr.tr("Reset Emotional Matrix")
                description: Tr.tr("Restore butler personality and memory to pristine baseline")
                buttonText: Tr.tr("Reset")
                onClicked: {
                    Quickshell.execDetached([
                        Quickshell.env("HOME") + "/.local/share/caelestia-shell/scripts/companion/companion_cli.sh",
                        "reset"
                    ]);
                }
            }
        }
    }
}
