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

PageBase {
    id: root

    title: Tr.tr("Ava Companion (Hitodama)")

    readonly property string companionConfigPath: `${Paths.config}/companion_settings.json`

    property bool companionEnabled: true
    property string visualMode: "orb" // "orb" or "avatar"
    property string targetMonitor: "Primary"
    property bool pauseOnFullscreen: true
    property bool speechEnabled: true
    property int speechSpeed: 155
    property string companionName: "Ava"

    function loadConfig() {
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
                if (cfg.name) root.companionName = cfg.name;
            } catch(e) {}
        });
    }

    function saveConfig() {
        const payload = JSON.stringify({
            enabled: root.companionEnabled,
            visualMode: root.visualMode,
            targetMonitor: root.targetMonitor,
            pauseOnFullscreen: root.pauseOnFullscreen,
            speechEnabled: root.speechEnabled,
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
        spacing: Tokens.spacing.medium

        // Banner Card
        StyledRect {
            Layout.fillWidth: true
            implicitHeight: bannerRow.implicitHeight + Tokens.padding.medium * 2
            color: Qt.rgba(Colours.palette.m3primary.r, Colours.palette.m3primary.g, Colours.palette.m3primary.b, 0.12)
            radius: Tokens.rounding.large
            border.color: Colours.palette.m3primary
            border.width: 1

            RowLayout {
                id: bannerRow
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
        SectionHeader {
            first: true
            text: Tr.tr("General Activation")
        }

        StyledRect {
            Layout.fillWidth: true
            implicitHeight: genCol.implicitHeight + Tokens.padding.medium * 2
            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainer

            ColumnLayout {
                id: genCol
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.medium

                RowLayout {
                    Layout.fillWidth: true
                    StyledText {
                        text: Tr.tr("Enable Companion Subsystem")
                        font: Tokens.font.body.medium
                        color: Colours.palette.m3onSurface
                    }
                    Item { Layout.fillWidth: true }
                    StyledSwitch {
                        checked: root.companionEnabled
                        onToggled: { root.companionEnabled = checked; root.saveConfig(); }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    StyledText {
                        text: Tr.tr("Speech & Voice Synthesis (espeak-ng / piper)")
                        font: Tokens.font.body.medium
                        color: Colours.palette.m3onSurface
                    }
                    Item { Layout.fillWidth: true }
                    StyledSwitch {
                        checked: root.speechEnabled
                        onToggled: { root.speechEnabled = checked; root.saveConfig(); }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    StyledText {
                        text: Tr.tr("Zero-Resource Fullscreen Pause (Gaming guard)")
                        font: Tokens.font.body.medium
                        color: Colours.palette.m3onSurface
                    }
                    Item { Layout.fillWidth: true }
                    StyledSwitch {
                        checked: root.pauseOnFullscreen
                        onToggled: { root.pauseOnFullscreen = checked; root.saveConfig(); }
                    }
                }
            }
        }

        // Section: Visual Mode
        SectionHeader {
            text: Tr.tr("Visual Interface & Mode")
        }

        StyledRect {
            Layout.fillWidth: true
            implicitHeight: visualCol.implicitHeight + Tokens.padding.medium * 2
            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainer

            ColumnLayout {
                id: visualCol
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.small

                RowLayout {
                    Layout.fillWidth: true
                    StyledText {
                        text: Tr.tr("Active Visual Renderer")
                        font: Tokens.font.body.medium
                        color: Colours.palette.m3onSurface
                    }
                    Item { Layout.fillWidth: true }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 8

                    TextButton {
                        text: "3D Gyroscope Orb (Hitodama)"
                        type: root.visualMode === "orb" ? TextButton.Filled : TextButton.Outlined
                        onClicked: { root.visualMode = "orb"; root.saveConfig(); }
                    }

                    TextButton {
                        text: "3D Anime Avatar Bust"
                        type: root.visualMode === "avatar" ? TextButton.Filled : TextButton.Outlined
                        onClicked: { root.visualMode = "avatar"; root.saveConfig(); }
                    }
                }
            }
        }

        // Section: Diagnostics & Controls
        SectionHeader {
            text: Tr.tr("Diagnostics & State Controls")
        }

        StyledRect {
            Layout.fillWidth: true
            implicitHeight: diagCol.implicitHeight + Tokens.padding.medium * 2
            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainer

            ColumnLayout {
                id: diagCol
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.small

                Flow {
                    Layout.fillWidth: true
                    spacing: 8

                    TextButton {
                        text: Tr.tr("Toggle Ava HUD")
                        type: TextButton.Outlined
                        onClicked: CompanionState.toggle()
                    }

                    TextButton {
                        text: Tr.tr("Run Subsystem Test")
                        type: TextButton.Outlined
                        onClicked: {
                            Quickshell.execDetached([
                                Quickshell.env("HOME") + "/.local/share/caelestia-shell/scripts/companion/companion_cli.sh",
                                "test"
                            ]);
                        }
                    }

                    TextButton {
                        text: Tr.tr("Reset Emotions & Memory")
                        type: TextButton.Outlined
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
    }
}
