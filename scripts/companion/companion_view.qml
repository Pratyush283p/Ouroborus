import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

/**
 * companion_view.qml - Standalone Desktop Interface for Ouroborus Companion AI (Ava).
 *
 * This file is self-contained inside scripts/companion/ and can be run independently:
 *   qs -p ~/.local/share/caelestia-shell/scripts/companion/companion_view.qml
 *
 * It provides:
 *   - Native 3D Holographic Gyroscope Orb with particle core & soundwave pulse.
 *   - Live Personality & Emotional Telemetry (Mood, Affection, Loyalty, Stress, Energy).
 *   - Dialogue history bubble with typewriter effect and agentic tool badges.
 *   - Real-time command / chat input with quick action triggers.
 *   - Asynchronous IPC communication with companion_daemon.py.
 */
PanelWindow {
    id: root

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
        bottom: 36
    }

    implicitWidth: 380
    implicitHeight: 620
    color: "transparent"

    // --- State & Emotional Properties ---
    property string companionName: "Ava"
    property string currentMood: "attentive"
    property string currentExpression: "neutral"
    property int loyalty: 85
    property int affection: 72
    property int energy: 90
    property int stress: 15
    property bool isThinking: false
    property bool isSpeaking: false
    property string lastDialogue: "Greetings. I am Ava, your desktop companion and executive butler. How may I serve you today?"
    property var activeTools: []
    property string displayMode: "orb" // "orb" or "avatar"

    // --- Color Theme Helper ---
    readonly property color moodColor: {
        switch (currentMood) {
            case "happy": return "#00ffaa";
            case "affectionate": return "#ff007f";
            case "smug": return "#ffaa00";
            case "focused": return "#3b82f6";
            case "annoyed": return "#ef4444";
            case "thoughtful": return "#bd00ff";
            default: return "#00f2fe";
        }
    }

    // --- Main Glassmorphic Container ---
    Rectangle {
        id: mainCard
        anchors.fill: parent
        radius: 20
        color: Qt.rgba(0.05, 0.07, 0.12, 0.88)
        border.color: Qt.rgba(root.moodColor.r, root.moodColor.g, root.moodColor.b, 0.45)
        border.width: 1.5

        // Ambient Outer Glow
        Rectangle {
            anchors.fill: parent
            anchors.margins: -4
            radius: 24
            z: -1
            color: "transparent"
            border.color: Qt.rgba(root.moodColor.r, root.moodColor.g, root.moodColor.b, 0.25)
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
                    color: root.isThinking ? "#ffaa00" : root.moodColor

                    SequentialAnimation on opacity {
                        running: root.isThinking || root.isSpeaking
                        loops: Animation.Infinite
                        NumberAnimation { from: 0.4; to: 1.0; duration: 600 }
                        NumberAnimation { from: 1.0; to: 0.4; duration: 600 }
                    }
                }

                Text {
                    text: root.companionName.toUpperCase() + " // OUROBORUS"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.5
                    color: "#e2e8f0"
                }

                Item { Layout.fillWidth: true }

                // Web 3D Mode Toggle / Launch Button
                Rectangle {
                    width: 60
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
                        color: "#94a3b8"
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Quickshell.execDetached(["xdg-open", Quickshell.env("HOME") + "/.local/share/caelestia-shell/scripts/companion/companion_avatar.html"]);
                        }
                    }
                }

                // Close / Dismiss
                Rectangle {
                    width: 24
                    height: 24
                    radius: 12
                    color: Qt.rgba(1, 1, 1, 0.06)

                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        font.pixelSize: 11
                        color: "#94a3b8"
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.visible = false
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
                        var baseR = 54 + (root.isSpeaking ? Math.sin(pulse * 3) * 8 : Math.sin(pulse) * 3);

                        // 1. Ambient Glow
                        var grad = ctx.createRadialGradient(cx, cy, 10, cx, cy, baseR * 1.5);
                        grad.addColorStop(0, Qt.rgba(root.moodColor.r, root.moodColor.g, root.moodColor.b, 0.35));
                        grad.addColorStop(1, "transparent");
                        ctx.fillStyle = grad;
                        ctx.beginPath();
                        ctx.arc(cx, cy, baseR * 1.5, 0, Math.PI * 2);
                        ctx.fill();

                        // 2. Gyroscopic Wireframe Rings
                        ctx.lineWidth = 1.6;
                        ctx.strokeStyle = root.moodColor;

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
                        ctx.fillStyle = root.isThinking ? "#ffaa00" : "#ffffff";
                        ctx.beginPath();
                        ctx.arc(cx, cy, 12 + Math.sin(pulse * 2) * 2, 0, Math.PI * 2);
                        ctx.fill();
                    }
                }

                Timer {
                    interval: 33 // ~30 fps
                    running: root.visible
                    repeat: true
                    onTriggered: {
                        orbCanvas.angleX += root.isThinking ? 0.08 : 0.03;
                        orbCanvas.angleY += root.isThinking ? 0.06 : 0.02;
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
                    border.color: Qt.rgba(root.moodColor.r, root.moodColor.g, root.moodColor.b, 0.4)

                    Text {
                        id: statusText
                        anchors.centerIn: parent
                        text: (root.isThinking ? "PROCESSING" : (root.isSpeaking ? "SPEAKING" : root.currentMood)).toUpperCase()
                        font.pixelSize: 9
                        font.weight: Font.Bold
                        font.letterSpacing: 1.2
                        color: root.moodColor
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

                    // Stat item helper
                    Repeater {
                        model: [
                            { label: "LOYALTY", val: root.loyalty, col: "#00f2fe" },
                            { label: "AFFECTION", val: root.affection, col: "#ff007f" },
                            { label: "ENERGY", val: root.energy, col: "#00ffaa" },
                            { label: "STRESS", val: root.stress, col: "#f59e0b" }
                        ]

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3

                            RowLayout {
                                Text {
                                    text: modelData.label
                                    font.pixelSize: 8
                                    font.weight: Font.Bold
                                    color: "#64748b"
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: modelData.val + "%"
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                    color: modelData.col
                                }
                            }

                            // Meter Bar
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

                        // Active Tools Badge
                        Flow {
                            Layout.fillWidth: true
                            spacing: 4
                            visible: root.activeTools.length > 0

                            Repeater {
                                model: root.activeTools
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

                        // Dialogue Text
                        Text {
                            Layout.fillWidth: true
                            text: root.lastDialogue
                            wrapMode: Text.WordWrap
                            font.pixelSize: 12
                            font.family: "JetBrains Mono, Segoe UI, Roboto, sans-serif"
                            lineHeight: 1.35
                            color: "#f1f5f9"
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
                        { label: "🧹 Butler Clean", prompt: "Organize my active windows and workspaces" }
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
                            color: "#cbd5e1"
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
                    border.color: chatInput.activeFocus ? root.moodColor : Qt.rgba(1, 1, 1, 0.15)

                    TextInput {
                        id: chatInput
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        font.pixelSize: 12
                        color: "#f8fafc"
                        selectByMouse: true

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "Type a command or message for Ava..."
                            font.pixelSize: 12
                            color: "#64748b"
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

                // Send Button
                Rectangle {
                    width: 38
                    height: 38
                    radius: 8
                    color: root.moodColor
                    opacity: root.isThinking ? 0.5 : 1.0

                    Text {
                        anchors.centerIn: parent
                        text: "➤"
                        font.pixelSize: 14
                        color: "#050914"
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: !root.isThinking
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
            root.isThinking = false;
            if (code === 0 && companionProc.rawOutput.trim().length > 0) {
                try {
                    var resp = JSON.parse(companionProc.rawOutput.trim());
                    if (resp.reply) {
                        root.lastDialogue = resp.reply;
                    }
                    if (resp.expression) {
                        root.currentExpression = resp.expression;
                    }
                    if (resp.mood) {
                        root.currentMood = resp.mood;
                    }
                    if (resp.tools_used) {
                        root.activeTools = resp.tools_used;
                    }
                    // Speech animation timer
                    root.isSpeaking = true;
                    speechTimer.restart();
                } catch (e) {
                    root.lastDialogue = companionProc.rawOutput;
                }
            } else if (code !== 0) {
                root.lastDialogue = "I apologize, my daemon encountered an issue (Exit code: " + code + "). Please ensure the companion daemon is active.";
            }
        }
    }

    Timer {
        id: speechTimer
        interval: 4500
        repeat: false
        onTriggered: root.isSpeaking = false
    }

    function sendUserQuery(message) {
        root.isThinking = true;
        root.activeTools = [];
        var scriptPath = Quickshell.env("HOME") + "/.local/share/caelestia-shell/scripts/companion/companion_daemon.py";
        companionProc.command = ["python3", scriptPath, "chat", message];
        companionProc.running = true;
    }
}
