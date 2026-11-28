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

Item {
    id: root

    property var history: [
        {
            role: "assistant",
            content: Tr.tr("Hello! I am your Antigravity Desktop Companion. I can inspect system health, manage tasks, summarize media, and execute agentic actions across your desktop. Speak or type below!"),
            time: "Ready"
        }
    ]
    property bool listening: false
    property bool autoSpeak: false
    property bool busy: false
    property string statusMessage: Tr.tr("Agentic Core Online • Speech Engine: espeak-ng")

    function sendQuery(text: string): void {
        const q = text.trim();
        if (!q || root.busy)
            return;

        root.busy = true;
        NotchIsland.companionThinking = true;
        root.history = [...root.history, { role: "user", content: q, time: Qt.formatTime(new Date(), "hh:mm") }];

        const args = ["python3", Quickshell.shellPath("scripts/caelestia-companion.py"), "query", q];
        if (root.autoSpeak)
            args.push("--speak");

        queryProc.command = args;
        queryProc.running = true;
    }

    function toggleListening(): void {
        if (root.listening) {
            root.listening = false;
            NotchIsland.companionListening = false;
            sttProc.running = false;
            root.statusMessage = Tr.tr("Stopped listening.");
            return;
        }

        root.listening = true;
        NotchIsland.companionListening = true;
        root.statusMessage = Tr.tr("Listening to your microphone...");
        sttProc.command = ["python3", Quickshell.shellPath("scripts/caelestia-companion.py"), "listen"];
        sttProc.running = true;
    }

    function speakText(text: string): void {
        if (!text)
            return;
        NotchIsland.companionSpeaking = true;
        ttsProc.command = ["python3", Quickshell.shellPath("scripts/caelestia-companion.py"), "speak", text];
        ttsProc.running = true;
    }

    function clearChat(): void {
        clearProc.command = ["python3", Quickshell.shellPath("scripts/caelestia-companion.py"), "clear"];
        clearProc.running = true;
        root.history = [];
    }

    Component.onCompleted: {
        loadHistoryProc.command = ["python3", Quickshell.shellPath("scripts/caelestia-companion.py"), "history"];
        loadHistoryProc.running = true;
    }

    implicitWidth: 840
    implicitHeight: layout.implicitHeight

    Process {
        id: loadHistoryProc

        stdout: SplitParser {
            onRead: line => {
                try {
                    const data = JSON.parse(line);
                    if (data.history && data.history.length > 0)
                        root.history = data.history;
                } catch (e) {}
            }
        }
    }

    Process {
        id: queryProc

        stdout: SplitParser {
            onRead: line => {
                try {
                    const data = JSON.parse(line);
                    if (data.reply) {
                        const now = Qt.formatTime(new Date(), "hh:mm");
                        root.history = [...root.history, { role: "assistant", content: data.reply, time: now }];
                    }
                } catch (e) {}
            }
        }

        onExited: (code, status) => {
            root.busy = false;
            NotchIsland.companionThinking = false;
            root.statusMessage = Tr.tr("Agentic Core Online • Ready");
        }
    }

    Process {
        id: sttProc

        stdout: SplitParser {
            onRead: line => {
                if (!root.listening)
                    return;
                try {
                    const data = JSON.parse(line);
                    if (data.text && data.text.trim().length > 0) {
                        root.sendQuery(data.text);
                    } else {
                        root.statusMessage = Tr.tr("No speech detected. Ready.");
                    }
                } catch (e) {}
            }
        }

        onExited: (code, status) => {
            root.listening = false;
            NotchIsland.companionListening = false;
        }
    }

    Process {
        id: ttsProc
        onExited: (code, status) => {
            NotchIsland.companionSpeaking = false;
        }
    }

    Process {
        id: clearProc
    }

    ColumnLayout {
        id: layout

        anchors.fill: parent
        spacing: Tokens.spacing.medium

        // Companion Header Card
        StyledRect {
            Layout.fillWidth: true
            implicitHeight: headerRow.implicitHeight + Tokens.padding.medium * 2
            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainerLow

            RowLayout {
                id: headerRow

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.medium

                // Animated Avatar Hologram
                StyledRect {
                    implicitWidth: 48
                    implicitHeight: 48
                    radius: 24
                    color: root.listening ? Colours.palette.m3errorContainer : Colours.palette.m3primaryContainer

                    MaterialIcon {
                        anchors.centerIn: parent
                        text: root.listening ? "graphic_eq" : "smart_toy"
                        color: root.listening ? Colours.palette.m3error : Colours.palette.m3primary
                        fontStyle: Tokens.font.icon.large
                    }

                    SequentialAnimation on scale {
                        running: root.listening || root.busy
                        loops: Animation.Infinite
                        PropertyAnimation { to: 1.15; duration: 600; easing.type: Easing.InOutQuad }
                        PropertyAnimation { to: 1.0; duration: 600; easing.type: Easing.InOutQuad }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        text: Tr.tr("Antigravity Desktop Companion")
                        font: Tokens.font.title.small
                    }

                    StyledText {
                        text: root.statusMessage
                        color: root.listening ? Colours.palette.m3error : Colours.palette.m3outline
                        font: Tokens.font.label.small
                    }
                }

                IconButton {
                    icon: root.autoSpeak ? "volume_up" : "volume_off"
                    type: root.autoSpeak ? IconButton.Filled : IconButton.Tonal
                    isRound: true
                    onClicked: root.autoSpeak = !root.autoSpeak
                }

                IconButton {
                    icon: "delete_outline"
                    type: IconButton.Tonal
                    isRound: true
                    onClicked: root.clearChat()
                }
            }
        }

        // Quick Agentic Action Chips
        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            Repeater {
                model: [
                    { label: Tr.tr("🩺 Health"), query: "Show system health and hardware specs" },
                    { label: Tr.tr("🧹 Clean RAM"), query: "Clean memory and drop inactive caches" },
                    { label: Tr.tr("⏱️ 15m Timer"), query: "Set a 15 minute timer" },
                    { label: Tr.tr("📸 Screen"), query: "Take a screenshot of screen" },
                    { label: Tr.tr("🎵 Song"), query: "What's playing right now?" }
                ]

                TextButton {
                    required property var modelData
                    text: modelData.label
                    type: TextButton.Tonal
                    onClicked: root.sendQuery(modelData.query)
                }
            }
        }

        // Chat Feed
        StyledRect {
            Layout.fillWidth: true
            Layout.preferredHeight: 320
            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainerLow
            clip: true

            ListView {
                id: chatList

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.medium
                model: root.history
                boundsBehavior: Flickable.StopAtBounds

                onCountChanged: chatList.positionViewAtEnd()

                delegate: RowLayout {
                    id: msgDelegate

                    required property var modelData
                    readonly property bool isUser: modelData.role === "user"

                    width: chatList.width
                    layoutDirection: isUser ? Qt.RightToLeft : Qt.LeftToRight
                    spacing: Tokens.spacing.small

                    StyledRect {
                        Layout.maximumWidth: chatList.width * 0.75
                        implicitWidth: msgCol.implicitWidth + Tokens.padding.medium * 2
                        implicitHeight: msgCol.implicitHeight + Tokens.padding.small * 2
                        radius: Tokens.rounding.medium
                        color: msgDelegate.isUser ? Colours.palette.m3primaryContainer : Colours.tPalette.m3surfaceContainerHigh

                        ColumnLayout {
                            id: msgCol

                            anchors.fill: parent
                            anchors.margins: Tokens.padding.small
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                StyledText {
                                    text: msgDelegate.isUser ? Tr.tr("You") : Tr.tr("Antigravity")
                                    font: Tokens.font.label.small
                                    color: Colours.palette.m3primary
                                }

                                StyledText {
                                    text: msgDelegate.modelData.time || ""
                                    font: Tokens.font.label.small
                                    color: Colours.palette.m3outline
                                }

                                Item { Layout.fillWidth: true }

                                IconButton {
                                    visible: !msgDelegate.isUser
                                    icon: "volume_up"
                                    type: IconButton.Text
                                    onClicked: root.speakText(msgDelegate.modelData.content)
                                }
                            }

                            StyledText {
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                text: msgDelegate.modelData.content || ""
                                font: Tokens.font.body.small
                                color: msgDelegate.isUser ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                            }
                        }
                    }
                }
            }
        }

        // Bottom Input Dock (Speech-to-Text & Typed input)
        StyledRect {
            Layout.fillWidth: true
            implicitHeight: inputRow.implicitHeight + Tokens.padding.small * 2
            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainerLow

            RowLayout {
                id: inputRow

                anchors.fill: parent
                anchors.margins: Tokens.padding.small
                anchors.leftMargin: Tokens.padding.medium
                anchors.rightMargin: Tokens.padding.medium
                spacing: Tokens.spacing.medium

                // Voice Recording Mic Button (STT)
                IconButton {
                    icon: root.listening ? "graphic_eq" : "mic"
                    type: root.listening ? IconButton.Filled : IconButton.Tonal
                    isRound: true
                    onClicked: root.toggleListening()
                }

                TextInput {
                    id: promptField

                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    font: Tokens.font.body.medium
                    color: Colours.palette.m3onSurface
                    clip: true
                    selectByMouse: true
                    focus: true

                    Text {
                        anchors.fill: parent
                        visible: !promptField.text && !promptField.activeFocus
                        text: root.listening ? Tr.tr("Listening to your voice...") : Tr.tr("Ask Antigravity or give a system command...")
                        color: Colours.palette.m3outline
                        font: promptField.font
                        elide: Text.ElideRight
                    }

                    onAccepted: {
                        if (text.trim().length > 0) {
                            root.sendQuery(text);
                            text = "";
                        }
                    }
                }

                IconButton {
                    icon: "send"
                    type: IconButton.Filled
                    isRound: true
                    disabled: promptField.text.trim().length === 0 || root.busy
                    onClicked: {
                        if (promptField.text.trim().length > 0) {
                            root.sendQuery(promptField.text);
                            promptField.text = "";
                        }
                    }
                }
            }
        }
    }
}
