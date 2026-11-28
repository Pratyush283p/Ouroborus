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

PageBase {
    id: root

    title: Tr.tr("Antigravity AI")

    readonly property string configPath: `${Paths.config}/antigravity-settings.json`

    property string modelName: "gemini-3.8-flash"
    property string apiKey: ""
    property string apiEndpoint: "https://generativelanguage.googleapis.com"
    property real temperature: 0.7
    property bool streamResponses: true
    property bool speechEnabled: true
    property string voiceSpeed: "1.0"
    property string systemPrompt: "You are Antigravity, a powerful agentic AI assistant designed by the Google DeepMind team."

    function loadConfig(): void {
        Quickshell.execDetached([
            "python3",
            "-c",
            "import json, sys\ntry:\n with open(sys.argv[1]) as f: d = json.load(f)\n print(json.dumps(d))\nexcept: print('{}')",
            root.configPath
        ], (stdout) => {
            try {
                const cfg = JSON.parse(stdout);
                if (cfg.modelName) root.modelName = cfg.modelName;
                if (cfg.apiKey) root.apiKey = cfg.apiKey;
                if (cfg.apiEndpoint) root.apiEndpoint = cfg.apiEndpoint;
                if (cfg.temperature !== undefined) root.temperature = cfg.temperature;
                if (cfg.streamResponses !== undefined) root.streamResponses = cfg.streamResponses;
                if (cfg.speechEnabled !== undefined) root.speechEnabled = cfg.speechEnabled;
                if (cfg.systemPrompt) root.systemPrompt = cfg.systemPrompt;
            } catch(e) {}
        });
    }

    function saveConfig(): void {
        const payload = JSON.stringify({
            modelName: root.modelName,
            apiKey: root.apiKey,
            apiEndpoint: root.apiEndpoint,
            temperature: root.temperature,
            streamResponses: root.streamResponses,
            speechEnabled: root.speechEnabled,
            systemPrompt: root.systemPrompt
        });

        Quickshell.execDetached([
            "python3",
            "-c",
            "import json, sys\nwith open(sys.argv[1], 'w') as f: f.write(sys.argv[2])",
            root.configPath,
            payload
        ]);

        Toaster.toast(Tr.tr("Antigravity AI"), Tr.tr("Settings saved successfully!"), "check_circle", Toast.Success);
        SoundEffects.playClick();
    }

    Component.onCompleted: loadConfig()

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.medium

        SectionHeader {
            first: true
            text: Tr.tr("Model & Engine")
        }

        StyledRect {
            Layout.fillWidth: true
            implicitHeight: modelCol.implicitHeight + Tokens.padding.medium * 2
            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainer

            ColumnLayout {
                id: modelCol
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.small

                RowLayout {
                    Layout.fillWidth: true
                    StyledText {
                        text: Tr.tr("Active Intelligence Model")
                        font: Tokens.font.body.builders.medium.weight(Font.DemiBold).build()
                        color: Colours.palette.m3onSurface
                    }
                    Item { Layout.fillWidth: true }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 8

                    TextButton {
                        text: "Gemini 3.8 Flash"
                        type: root.modelName === "gemini-3.8-flash" ? TextButton.Filled : TextButton.Outlined
                        onClicked: { root.modelName = "gemini-3.8-flash"; SoundEffects.playClick(); }
                    }
                    TextButton {
                        text: "Gemini 3.8 Pro"
                        type: root.modelName === "gemini-3.8-pro" ? TextButton.Filled : TextButton.Outlined
                        onClicked: { root.modelName = "gemini-3.8-pro"; SoundEffects.playClick(); }
                    }
                    TextButton {
                        text: "Gemini 3.5 Flash"
                        type: root.modelName === "gemini-3.5-flash" ? TextButton.Filled : TextButton.Outlined
                        onClicked: { root.modelName = "gemini-3.5-flash"; SoundEffects.playClick(); }
                    }
                    TextButton {
                        text: "Gemini 2.5 Flash"
                        type: root.modelName === "gemini-2.5-flash" ? TextButton.Filled : TextButton.Outlined
                        onClicked: { root.modelName = "gemini-2.5-flash"; SoundEffects.playClick(); }
                    }
                    TextButton {
                        text: "Claude 3.7 Sonnet"
                        type: root.modelName === "claude-3-7-sonnet" ? TextButton.Filled : TextButton.Outlined
                        onClicked: { root.modelName = "claude-3-7-sonnet"; SoundEffects.playClick(); }
                    }
                    TextButton {
                        text: "Custom / Local"
                        type: (root.modelName === "custom" || !["gemini-3.8-flash", "gemini-3.8-pro", "gemini-3.5-flash", "gemini-2.5-flash", "claude-3-7-sonnet"].includes(root.modelName)) ? TextButton.Filled : TextButton.Outlined
                        onClicked: { root.modelName = "custom"; SoundEffects.playClick(); }
                    }
                }

                SettingField {
                    visible: root.modelName === "custom" || !["gemini-3.8-flash", "gemini-3.8-pro", "gemini-3.5-flash", "gemini-2.5-flash", "claude-3-7-sonnet"].includes(root.modelName)
                    Layout.fillWidth: true
                    placeholder: "Enter custom model ID (e.g. gemini-3.8-flash, deepseek-r1)..."
                    text: root.modelName === "custom" ? "" : root.modelName
                    onTextChanged: if (text.trim()) root.modelName = text.trim()
                }
            }
        }

        SectionHeader {
            text: Tr.tr("Credentials & Endpoint")
        }

        StyledRect {
            Layout.fillWidth: true
            implicitHeight: credsCol.implicitHeight + Tokens.padding.medium * 2
            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainer

            ColumnLayout {
                id: credsCol
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.medium

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    StyledText {
                        text: Tr.tr("API Endpoint URL")
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSurfaceVariant
                    }
                    SettingField {
                        text: root.apiEndpoint
                        placeholder: "https://generativelanguage.googleapis.com"
                        onTextChanged: root.apiEndpoint = text
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    StyledText {
                        text: Tr.tr("API Key (Token)")
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSurfaceVariant
                    }
                    SettingField {
                        echoMode: TextInput.Password
                        text: root.apiKey
                        placeholder: Tr.tr("Enter API Key or token...")
                        onTextChanged: root.apiKey = text
                    }
                }
            }
        }

        SectionHeader {
            text: Tr.tr("Voice & Speech Companion (Hitodama in Notch)")
        }

        StyledRect {
            Layout.fillWidth: true
            implicitHeight: voiceCol.implicitHeight + Tokens.padding.medium * 2
            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainer

            ColumnLayout {
                id: voiceCol
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.small

                RowLayout {
                    Layout.fillWidth: true
                    StyledText {
                        text: Tr.tr("Enable Speech-to-Text & Text-to-Speech")
                        font: Tokens.font.body.medium
                        color: Colours.palette.m3onSurface
                    }
                    Item { Layout.fillWidth: true }
                    StyledSwitch {
                        checked: root.speechEnabled
                        onToggled: { root.speechEnabled = checked; SoundEffects.playToggle(); }
                    }
                }

                StyledText {
                    text: Tr.tr("Trigger companion anytime with Super + Alt + A to speak directly to Antigravity.")
                    font: Tokens.font.body.small
                    color: Colours.palette.m3outline
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }
        }

        SectionHeader {
            text: Tr.tr("System Instructions")
        }

        StyledRect {
            Layout.fillWidth: true
            implicitHeight: promptCol.implicitHeight + Tokens.padding.medium * 2
            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainer

            ColumnLayout {
                id: promptCol
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: 4

                SettingField {
                    text: root.systemPrompt
                    placeholder: Tr.tr("Enter custom instructions for Antigravity...")
                    onTextChanged: root.systemPrompt = text
                }
            }
        }

        Item { Layout.preferredHeight: 16 }

        RowLayout {
            Layout.fillWidth: true

            TextButton {
                text: Tr.tr("Save & Apply")
                type: TextButton.Filled
                onClicked: root.saveConfig()
            }

            Item { Layout.fillWidth: true }

            TextButton {
                text: Tr.tr("Reset Defaults")
                type: TextButton.Outlined
                onClicked: {
                    root.modelName = "gemini-3.8-flash";
                    root.apiEndpoint = "https://generativelanguage.googleapis.com";
                    root.temperature = 0.7;
                    root.speechEnabled = true;
                    root.systemPrompt = "You are Antigravity, a powerful agentic AI assistant designed by the Google DeepMind team.";
                    root.saveConfig();
                }
            }
        }

        Item { Layout.preferredHeight: 40 }
    }

    component SettingField: Rectangle {
        id: fieldRoot
        property alias text: input.text
        property alias echoMode: input.echoMode
        property string placeholder: ""

        Layout.fillWidth: true
        Layout.preferredHeight: 40
        radius: Tokens.rounding.medium
        color: Colours.tPalette.m3surfaceContainerHigh
        border.width: 1
        border.color: input.activeFocus ? Colours.palette.m3primary : Colours.palette.m3outlineVariant

        TextInput {
            id: input
            anchors.fill: parent
            anchors.leftMargin: Tokens.padding.medium
            anchors.rightMargin: Tokens.padding.medium
            verticalAlignment: TextInput.AlignVCenter
            color: Colours.palette.m3onSurface
            font: Tokens.font.body.medium
            selectByMouse: true

            StyledText {
                visible: !input.text && !input.activeFocus
                anchors.verticalCenter: parent.verticalCenter
                text: fieldRoot.placeholder
                color: Colours.palette.m3outline
                font: input.font
            }
        }
    }
}
