import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Caelestia
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.components.widgets
import qs.services

PanelWindow {
    id: win

    property var targetScreen: Quickshell.screens[0]
    screen: targetScreen

    WlrLayershell.namespace: "ouroborus-companion"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    exclusionMode: ExclusionMode.Ignore
    anchors {
        right: true
        bottom: true
    }

    margins {
        right: 28
        bottom: 40
    }

    implicitWidth: 380
    implicitHeight: 620
    color: "transparent"

    property bool isThinking: false
    property bool isSpeaking: false
    property string lastDialogue: "Greetings. I am Ava, your personal butler and companion. How may I assist you?"
    property var activeTools: []

    // Dynamic accent color based on Ava's mood
    readonly property color moodColor: {
        switch (CompanionState.currentMood) {
            case "happy": return "#00ffaa";
            case "affectionate": return "#ff007f";
            case "smug": return "#ffaa00";
            case "focused": return "#3b82f6";
            case "annoyed": return "#ef4444";
            case "thoughtful": return "#bd00ff";
            default: return Colours.palette.m3primary;
        }
    }

    // Main Glass Container
    Rectangle {
        id: card
        anchors.fill: parent
        radius: 20
        color: Qt.rgba(0.04, 0.06, 0.1, 0.88)
        border.color: Qt.rgba(win.moodColor.r, win.moodColor.g, win.moodColor.b, 0.45)
        border.width: 1.5

        // Ambient Outer Glow
        Rectangle {
            anchors.fill: parent
            anchors.margins: -4
            radius: 24
            z: -1
            color: "transparent"
            border.color: Qt.rgba(win.moodColor.r, win.moodColor.g, win.moodColor.b, 0.25)
            border.width: 2
            opacity: 0.6
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            // ================= HEADER =================
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    width: 10
                    height: 10
                    radius: 5
                    color: win.isThinking ? "#ffaa00" : win.moodColor

                    SequentialAnimation on opacity {
                        running: win.isThinking || win.isSpeaking
                        loops: Animation.Infinite
                        NumberAnimation { from: 0.4; to: 1.0; duration: 600 }
                        NumberAnimation { from: 1.0; to: 0.4; duration: 600 }
                    }
                }

                Text {
                    text: CompanionState.companionName.toUpperCase() + " // OUROBORUS"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.5
                    color: Colours.palette.m3onSurface
                }

                Item { Layout.fillWidth: true }

                // 3D Avatar Web Launch
                Rectangle {
                    width: 62
                    height: 24
                    radius: 12
                    color: Qt.rgba(1, 1, 1, 0.08)
                    border.color: Qt.rgba(1, 1, 1, 0.15)

                    Text {
                        anchors.centerIn: parent
                        text: "3D WEB"
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        font.letterSpacing: 1
                        color: Colours.palette.m3onSurfaceVariant
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Quickshell.execDetached(["xdg-open", Quickshell.env("HOME") + "/.local/share/caelestia-shell/scripts/companion/companion_avatar.html"]);
                        }
                    }
                }

                // Close Button
                Rectangle {
                    width: 24
                    height: 24
                    radius: 12
                    color: Qt.rgba(1, 1, 1, 0.06)

                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        font.pixelSize: 11
                        color: Colours.palette.m3onSurfaceVariant
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: CompanionState.close()
                    }
                }
            }

            // ================= 3D HOLOGRAPHIC ORB CANVAS =================
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 180

                Canvas {
                    id: orbCanvas
                    anchors.fill: parent

                    property real angleX: 0
                    property real angleY: 0
                    property real pulse: 0

                    onPaint: {
                        var ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);

                        var cx = width / 2;
                        var cy = height / 2;
                        var baseR = 54 + (win.isSpeaking ? Math.sin(pulse * 3) * 8 : Math.sin(pulse) * 3);

                        // 1. Ambient Glow
                        var grad = ctx.createRadialGradient(cx, cy, 10, cx, cy, baseR * 1.5);
                        grad.addColorStop(0, Qt.rgba(win.moodColor.r, win.moodColor.g, win.moodColor.b, 0.35));
                        grad.addColorStop(1, "transparent");
                        ctx.fillStyle = grad;
                        ctx.beginPath();
                        ctx.arc(cx, cy, baseR * 1.5, 0, Math.PI * 2);
                        ctx.fill();

                        // 2. Gyroscopic Wireframe Rings
                        ctx.lineWidth = 1.6;
                        ctx.strokeStyle = win.moodColor;

                        // Equatorial Ring (Yaw)
                        ctx.beginPath();
                        ctx.ellipse(cx, cy, baseR * Math.abs(Math.cos(angleY)), baseR, angleY * 0.5, 0, Math.PI * 2);
                        ctx.stroke();

                        // Polar Ring (Pitch)
                        ctx.beginPath();
                        ctx.ellipse(cx, cy, baseR, baseR * Math.abs(Math.sin(angleX)), angleX * 0.5, 0, Math.PI * 2);
                        ctx.stroke();

                        // Outer Meridian Ring
                        ctx.strokeStyle = Qt.rgba(1, 1, 1, 0.4);
                        ctx.beginPath();
                        ctx.arc(cx, cy, baseR * 1.15, 0, Math.PI * 2);
                        ctx.stroke();

                        // 3. Central Core Nucleus
                        ctx.fillStyle = win.isThinking ? "#ffaa00" : "#ffffff";
                        ctx.beginPath();
                        ctx.arc(cx, cy, 12 + Math.sin(pulse * 2) * 2, 0, Math.PI * 2);
                        ctx.fill();
                    }
                }

                Timer {
                    interval: 33 // ~30 fps
                    running: win.visible
                    repeat: true
                    onTriggered: {
                        orbCanvas.angleX += win.isThinking ? 0.08 : 0.03;
                        orbCanvas.angleY += win.isThinking ? 0.06 : 0.02;
                        orbCanvas.pulse += 0.05;
                        orbCanvas.requestPaint();
                    }
                }

                // Status Badge Overlay
                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottomMargin: 4
                    height: 20
                    width: statusText.implicitWidth + 18
                    radius: 10
                    color: Qt.rgba(0, 0, 0, 0.65)
                    border.color: Qt.rgba(win.moodColor.r, win.moodColor.g, win.moodColor.b, 0.4)

                    Text {
                        id: statusText
                        anchors.centerIn: parent
                        text: (win.isThinking ? "PROCESSING" : (win.isSpeaking ? "SPEAKING" : CompanionState.currentMood)).toUpperCase()
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        font.letterSpacing: 1.2
                        color: win.moodColor
                    }
                }
            }

            // ================= EMOTIONAL STATUS METERS =================
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                radius: 10
                color: Qt.rgba(0.08, 0.12, 0.2, 0.5)
                border.color: Qt.rgba(1, 1, 1, 0.08)

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 8

                    Repeater {
                        model: [
                            { label: "LOYALTY", val: CompanionState.loyalty, col: "#00f2fe" },
                            { label: "AFFECTION", val: CompanionState.affection, col: "#ff007f" },
                            { label: "ENERGY", val: CompanionState.energy, col: "#00ffaa" },
                            { label: "STRESS", val: CompanionState.stress, col: "#f59e0b" }
                        ]

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3

                            RowLayout {
                                Text {
                                    text: modelData.label
                                    font.pixelSize: 8
                                    font.weight: Font.Bold
                                    color: Colours.palette.m3onSurfaceVariant
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: modelData.val + "%"
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                    color: modelData.col
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                height: 4
                                radius: 2
                                color: Qt.rgba(1, 1, 1, 0.08)

                                Rectangle {
                                    height: parent.height
                                    width: parent.width * (modelData.val / 100)
                                    radius: 2
                                    color: modelData.col
                                }
                            }
                        }
                    }
                }
            }

            // ================= DIALOGUE BUBBLE =================
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 12
                color: Qt.rgba(0.08, 0.12, 0.2, 0.6)
                border.color: Qt.rgba(1, 1, 1, 0.1)

                ScrollView {
                    anchors.fill: parent
                    anchors.margins: 12
                    clip: true

                    ColumnLayout {
                        width: parent.width
                        spacing: 8

                        Flow {
                            Layout.fillWidth: true
                            spacing: 4
                            visible: win.activeTools.length > 0

                            Repeater {
                                model: win.activeTools
                                Rectangle {
                                    height: 18
                                    width: badgeText.implicitWidth + 12
                                    radius: 4
                                    color: Qt.rgba(0, 0.95, 0.99, 0.15)
                                    border.color: "#00f2fe"

                                    Text {
                                        id: badgeText
                                        anchors.centerIn: parent
                                        text: "⚙ " + modelData
                                        font.pixelSize: 9
                                        font.weight: Font.DemiBold
                                        color: "#00f2fe"
                                    }
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: win.lastDialogue
                            wrapMode: Text.WordWrap
                            font.pixelSize: 12
                            font.family: "JetBrains Mono, Segoe UI, Roboto, sans-serif"
                            lineHeight: 1.35
                            color: Colours.palette.m3onSurface
                        }
                    }
                }
            }

            // ================= QUICK PROMPT CHIPS =================
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: [
                        { label: "📸 Screen Vision", prompt: "Look at my screen and tell me what you see" },
                        { label: "⚡ Telemetry", prompt: "Report current system health and resources" },
                        { label: "🧹 Clean Windows", prompt: "Organize my active windows and workspaces" }
                    ]

                    Rectangle {
                        Layout.fillWidth: true
                        height: 24
                        radius: 6
                        color: Qt.rgba(1, 1, 1, 0.06)
                        border.color: Qt.rgba(1, 1, 1, 0.12)

                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            font.pixelSize: 10
                            color: Colours.palette.m3onSurfaceVariant
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: sendUserQuery(modelData.prompt)
                        }
                    }
                }
            }

            // ================= CHAT INPUT FIELD =================
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    height: 38
                    radius: 8
                    color: Qt.rgba(0.04, 0.06, 0.1, 0.7)
                    border.color: chatInput.activeFocus ? win.moodColor : Qt.rgba(1, 1, 1, 0.15)

                    TextInput {
                        id: chatInput
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        font.pixelSize: 12
                        color: Colours.palette.m3onSurface
                        selectByMouse: true

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "Ask Ava or issue an agentic command..."
                            font.pixelSize: 12
                            color: Colours.palette.m3onSurfaceVariant
                            visible: !chatInput.text && !chatInput.activeFocus
                        }

                        onAccepted: {
                            if (chatInput.text.trim().length > 0) {
                                sendUserQuery(chatInput.text.trim());
                                chatInput.text = "";
                            }
                        }
                    }
                }

                Rectangle {
                    width: 38
                    height: 38
                    radius: 8
                    color: win.moodColor
                    opacity: win.isThinking ? 0.5 : 1.0

                    Text {
                        anchors.centerIn: parent
                        text: "➤"
                        font.pixelSize: 14
                        color: "#050914"
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: !win.isThinking
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (chatInput.text.trim().length > 0) {
                                sendUserQuery(chatInput.text.trim());
                                chatInput.text = "";
                            }
                        }
                    }
                }
            }
        }
    }

    // ================= IPC DAEMON PROCESS RUNNER =================
    Process {
        id: companionProc

        property string rawOutput: ""

        stdout: StdioCollector {
            onStreamFinished: (text) => {
                companionProc.rawOutput = text;
            }
        }

        onExited: (code) => {
            win.isThinking = false;
            NotchIsland.companionThinking = false;

            if (code === 0 && companionProc.rawOutput.trim().length > 0) {
                try {
                    var resp = JSON.parse(companionProc.rawOutput.trim());
                    if (resp.reply) {
                        win.lastDialogue = resp.reply;
                    }
                    if (resp.expression) {
                        CompanionState.currentExpression = resp.expression.blendshape || "neutral";
                    }
                    if (resp.mood) {
                        CompanionState.currentMood = resp.mood;
                    }
                    if (resp.loyalty !== undefined) CompanionState.loyalty = resp.loyalty;
                    if (resp.affection !== undefined) CompanionState.affection = resp.affection;
                    if (resp.energy !== undefined) CompanionState.energy = resp.energy;

                    if (resp.tools_used) {
                        win.activeTools = resp.tools_used;
                    }

                    // Sync speaking state with NotchIsland
                    win.isSpeaking = true;
                    NotchIsland.companionSpeaking = true;
                    speechTimer.restart();
                } catch (e) {
                    win.lastDialogue = companionProc.rawOutput;
                }
            } else if (code !== 0) {
                win.lastDialogue = "Apologies, Master. My daemon encountered an issue (Exit code: " + code + ").";
            }
        }
    }

    Timer {
        id: speechTimer
        interval: 4500
        repeat: false
        onTriggered: {
            win.isSpeaking = false;
            NotchIsland.companionSpeaking = false;
        }
    }

    function sendUserQuery(message) {
        win.isThinking = true;
        NotchIsland.companionThinking = true;
        win.activeTools = [];
        var scriptPath = Quickshell.env("HOME") + "/.local/share/caelestia-shell/scripts/companion/companion_daemon.py";
        companionProc.command = ["python3", scriptPath, "chat", message, "--speak"];
        companionProc.running = true;
    }
}
