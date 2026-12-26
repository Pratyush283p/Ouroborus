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

// NOTE(fork): one entry so far - the scheduling rule that stops ananicy running the shell as a
// background daemon. See services/Scheduling.qml for what it reads and what it runs.
PageBase {
    id: root

    property int activeTab: 0
    property string authMode: "ask_everytime"
    property string selectedAiCli: "agy"
    property var installedAiClis: [{ id: "agy", label: "Antigravity" }]

    readonly property var aiCatalog: [
        { id: "agy", label: "Antigravity", bin: "agy" },
        { id: "claude", label: "Claude Code", bin: "claude" },
        { id: "codex", label: "Codex", bin: "codex" },
        { id: "opencode", label: "OpenCode", bin: "opencode" },
        { id: "deepseek", label: "DeepSeek", bin: "deepseek" },
        { id: "aider", label: "Aider", bin: "aider" },
        { id: "gemini", label: "Gemini CLI", bin: "gemini" },
        { id: "goose", label: "Goose", bin: "goose" }
    ]

    function selectedAiLabel(): string {
        const found = aiCatalog.find(a => a.id === selectedAiCli);
        return found ? found.label : "Antigravity";
    }

    function refreshAiClis(): void {
        if (!aiDetectProc.running)
            aiDetectProc.running = true;
    }

    onVisibleChanged: {
        if (visible)
            refreshAiClis();
    }

    readonly property Process aiDetectProc: Process {
        id: aiDetectProc
        command: ["sh", "-c", "export PATH=\"$HOME/.local/bin:$PATH\"; for b in agy claude codex opencode deepseek aider gemini goose; do command -v \"$b\" >/dev/null 2>&1 && echo \"$b\"; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const foundSet = {};
                for (const line of text.trim().split(/\s+/)) {
                    if (line)
                        foundSet[line] = true;
                }
                const list = [];
                for (const entry of root.aiCatalog) {
                    if (foundSet[entry.bin])
                        list.push({ id: entry.id, label: entry.label });
                }
                if (list.length === 0)
                    list.push({ id: "agy", label: "Antigravity" });
                root.installedAiClis = list;
                if (!list.some(item => item.id === root.selectedAiCli))
                    root.selectedAiCli = list[0].id;
            }
        }
    }

    function setAuthMode(mode: string): void {
        authMode = mode;
        Quickshell.execDetached([
            "python3",
            "-c",
            "import json, sys; p, m, u = sys.argv[1:4]\nwith open(p, 'w') as f: json.dump({'auth_mode': m, 'saved_user': u}, f)",
            `${Paths.config}/antigravity-auth.json`,
            mode,
            Quickshell.env("USER") || "user"
        ]);
    }

    // Only worth showing once the check has actually run
    readonly property bool conflictVisible: Scheduling.checked && Scheduling.conflict !== ""

    // Running fast already, but not because of this rule - something else set it, so it will not
    // survive a restart. Worth saying, rather than calling the shell a background daemon when the
    // priority plainly says otherwise
    readonly property bool fastButUnruled: Scheduling.available && !Scheduling.ruleInstalled && Scheduling.nice <= Scheduling.targetNice

    readonly property string headline: {
        if (!Scheduling.checked)
            return Tr.tr("Checking…");
        if (!Scheduling.available)
            return Tr.tr("Nothing to fix here");
        if (Scheduling.pendingRestart)
            return Tr.tr("Applied, waiting on a restart");
        if (Scheduling.applied)
            return Tr.tr("Applied");
        if (root.fastButUnruled)
            return Tr.tr("Set by something else");
        return Tr.tr("Not applied");
    }

    readonly property string explanation: {
        if (!Scheduling.checked)
            return Tr.tr("Reading the scheduling rules.");
        if (!Scheduling.available)
            return Tr.tr("ananicy is not installed, so nothing is renicing the shell. The shell runs at the priority it was started with.");
        if (Scheduling.pendingRestart)
            return Tr.tr("The rule is in place, but ananicy never revisits a process it has already classified. The shell picks it up the next time it starts, or straight away if you apply it again.");
        if (Scheduling.applied)
            return Tr.tr("The shell is scheduled as a desktop shell rather than a background daemon.");
        if (root.fastButUnruled)
            // TRANSLATORS: %1 = a nice value, e.g. -6
            return Tr.tr("The shell is already running at nice %1, but no rule of ours is in place, so it will go back to whatever ananicy says the next time it starts.").arg(Scheduling.nice);
        return Tr.tr("The shell is being scheduled as a background daemon, so it loses the CPU to ordinary applications and drops frames while scrolling.");
    }

    readonly property string statusIcon: {
        if (!Scheduling.checked)
            return "sync";
        if (!Scheduling.available)
            return "info";
        if (Scheduling.pendingRestart)
            return "restart_alt";
        if (Scheduling.applied)
            return "check_circle";
        if (root.fastButUnruled)
            return "help";
        return "speed";
    }

    readonly property color statusColour: {
        if (!Scheduling.checked || !Scheduling.available)
            return Colours.palette.m3onSurfaceVariant;
        if (Scheduling.applied)
            return Colours.palette.m3tertiary;
        if (Scheduling.pendingRestart || root.fastButUnruled)
            return Colours.palette.m3primary;
        return Colours.palette.m3error;
    }

    title: Tr.tr("Plugins")

    Component.onCompleted: {
        Scheduling.refresh();
        refreshAiClis();
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        FileView {
            id: authConfigView
            path: `${Paths.config}/antigravity-auth.json`
            watchChanges: true
            onLoaded: {
                try {
                    let data = JSON.parse(text());
                    if (data && data.auth_mode)
                        root.authMode = data.auth_mode;
                } catch(e) {}
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: Tokens.spacing.medium
            spacing: Tokens.spacing.small

            TextButton {
                text: Tr.tr("Ouroborus Plugins")
                type: root.activeTab === 0 ? TextButton.Filled : TextButton.Tonal
                onClicked: root.activeTab = 0
            }

            TextButton {
                text: Tr.tr("Caelestia Native")
                type: root.activeTab === 1 ? TextButton.Filled : TextButton.Tonal
                onClicked: root.activeTab = 1
            }

            Item {
                Layout.fillWidth: true
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            visible: root.activeTab === 1
            spacing: Tokens.spacing.medium

            ConnectedRect {
                first: true
                last: true
                Layout.fillWidth: true
                implicitHeight: nativeCol.implicitHeight + Tokens.padding.large * 2

                ColumnLayout {
                    id: nativeCol

                    anchors.centerIn: parent
                    width: parent.width - Tokens.padding.large * 2
                    spacing: Tokens.spacing.small

                    MaterialIcon {
                        Layout.alignment: Qt.AlignHCenter
                        text: "handyman"
                        color: Colours.palette.m3outlineVariant
                        fontStyle: Tokens.font.icon.extraLarge
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: Tr.tr("Page under construction")
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.title.medium
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: Tr.tr("Caelestia 2.6.0's native Plugins page is still a placeholder upstream (0 loaded plugins). This separate tab preserves the upstream native slot without affecting your Ouroborus Plugins page.")
                        color: Colours.palette.m3outline
                        font: Tokens.font.body.small
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            visible: root.activeTab === 0
            spacing: Tokens.spacing.extraSmall / 2

            SectionHeader {
                first: true
                text: Tr.tr("AI Plugin Engine")
            }

        ConnectedRect {
            first: true
            Layout.fillWidth: true
            implicitHeight: aiStatusRow.implicitHeight + Tokens.padding.large * 2

            RowLayout {
                id: aiStatusRow

                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                spacing: Tokens.spacing.large

                MaterialIcon {
                    text: "psychology"
                    color: Colours.palette.m3primary
                    fontStyle: Tokens.font.icon.extraLarge
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        text: Tr.tr("Autonomous Plugin Core")
                        color: Colours.palette.m3primary
                        font: Tokens.font.title.small
                    }

                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: Tr.tr("Seamless AI-powered plugin installer and generator. Enter any desired capability or pick from curated extensions.")
                        color: Colours.palette.m3outline
                        font: Tokens.font.label.medium
                    }
                }
            }
        }

        // Custom plugin prompt bar
        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: promptRow.implicitHeight + Tokens.padding.medium * 2

            RowLayout {
                id: promptRow

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.medium

                TextInput {
                    id: customPluginInput

                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    font: Tokens.font.body.medium
                    color: Colours.palette.m3onSurface
                    clip: true

                    Text {
                        anchors.fill: parent
                        visible: !customPluginInput.text && !customPluginInput.activeFocus
                        text: Tr.tr("Type any plugin to install or generate (e.g. Spotify lyrics, Pomodoro timer)...")
                        color: Colours.palette.m3outline
                        font: customPluginInput.font
                        elide: Text.ElideRight
                    }

                    onAccepted: {
                        if (text.trim().length > 0) {
                            Quickshell.execDetached(["bash", Quickshell.shellPath("assets/antigravity-terminal.sh"), text.trim(), "install", root.selectedAiCli]);
                            text = "";
                        }
                    }
                }

                TextButton {
                    text: Tr.tr("Build with %1").arg(root.selectedAiLabel())
                    type: TextButton.Filled
                    onClicked: {
                        let val = customPluginInput.text.trim();
                        if (val.length === 0)
                            val = "custom_feature";
                        Quickshell.execDetached(["bash", Quickshell.shellPath("assets/antigravity-terminal.sh"), val, "install", root.selectedAiCli]);
                        customPluginInput.text = "";
                    }
                }
            }
        }

        // Installed AI Engine Selector (auto-detected)
        ConnectedRect {
            Layout.fillWidth: true
            last: true
            implicitHeight: aiEngineRow.implicitHeight + Tokens.padding.small * 2

            RowLayout {
                id: aiEngineRow

                anchors.fill: parent
                anchors.margins: Tokens.padding.small
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                StyledText {
                    text: Tr.tr("AI Engine:")
                    font: Tokens.font.label.medium
                    color: Colours.palette.m3onSurfaceVariant
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    Repeater {
                        model: root.installedAiClis

                        TextButton {
                            required property var modelData
                            text: modelData.label
                            type: root.selectedAiCli === modelData.id ? TextButton.Filled : TextButton.Tonal
                            onClicked: root.selectedAiCli = modelData.id
                        }
                    }
                }

                IconButton {
                    icon: "refresh"
                    type: IconButton.Text
                    onClicked: root.refreshAiClis()
                }
            }
        }

        // Curated Plugins List
        SectionHeader {
            text: Tr.tr("Curated Seamless Plugins")
        }

        ConnectedRect {
            first: true
            Layout.fillWidth: true
            implicitHeight: p1Row.implicitHeight + Tokens.padding.medium * 2

            RowLayout {
                id: p1Row

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.medium

                MaterialIcon {
                    text: "timer"
                    color: Colours.palette.m3secondary
                    fontStyle: Tokens.font.icon.medium
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        text: Tr.tr("Pomodoro Focus Engine")
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font: Tokens.font.body.small
                    }

                    StyledText {
                        text: Tr.tr("Interactive interval timers with Dynamic Island Notch alerts and break notifications")
                        color: Colours.palette.m3outline
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font: Tokens.font.label.small
                    }
                }

                RowLayout {
                    Layout.preferredWidth: 170
                    Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                    spacing: Tokens.spacing.small
                    Item { Layout.fillWidth: true }

                    IconButton {
                        icon: "terminal"
                        type: IconButton.Tonal
                        isRound: true
                        font: Tokens.font.icon.small
                        onClicked: Quickshell.execDetached(["bash", Quickshell.shellPath("assets/antigravity-terminal.sh"), "pomodoro", "customize"])
                    }

                    TextButton {
                        text: Tr.tr("Install")
                        type: TextButton.Tonal
                        onClicked: Quickshell.execDetached(["bash", Quickshell.shellPath("assets/antigravity-plugin.sh"), "install", "pomodoro"])
                    }
                }
            }
        }

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: p2Row.implicitHeight + Tokens.padding.medium * 2

            RowLayout {
                id: p2Row

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.medium

                MaterialIcon {
                    text: "lyrics"
                    color: Colours.palette.m3primary
                    fontStyle: Tokens.font.icon.medium
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        text: Tr.tr("Synced Lyrics Karaoke Streamer")
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font: Tokens.font.body.small
                    }

                    StyledText {
                        text: Tr.tr("Floating synchronized karaoke lyrics matched to active MPRIS music player")
                        color: Colours.palette.m3outline
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font: Tokens.font.label.small
                    }
                }

                RowLayout {
                    Layout.preferredWidth: 170
                    Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                    spacing: Tokens.spacing.small
                    Item { Layout.fillWidth: true }

                    IconButton {
                        icon: "terminal"
                        type: IconButton.Tonal
                        isRound: true
                        font: Tokens.font.icon.small
                        onClicked: Quickshell.execDetached(["bash", Quickshell.shellPath("assets/antigravity-terminal.sh"), "lyrics", "customize"])
                    }

                    TextButton {
                        text: Tr.tr("Install")
                        type: TextButton.Tonal
                        onClicked: Quickshell.execDetached(["bash", Quickshell.shellPath("assets/antigravity-plugin.sh"), "install", "lyrics"])
                    }
                }
            }
        }

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: p3Row.implicitHeight + Tokens.padding.medium * 2

            RowLayout {
                id: p3Row

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.medium

                MaterialIcon {
                    text: "movie"
                    color: Colours.palette.m3tertiary
                    fontStyle: Tokens.font.icon.medium
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        text: Tr.tr("Moewall & Wallhaven Live Wallpaper Feeder")
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font: Tokens.font.body.small
                    }

                    StyledText {
                        text: Tr.tr("Fetches high-resolution anime and live wallpapers straight into your 3D carousel")
                        color: Colours.palette.m3outline
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font: Tokens.font.label.small
                    }
                }

                RowLayout {
                    Layout.preferredWidth: 170
                    Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                    spacing: Tokens.spacing.small
                    Item { Layout.fillWidth: true }

                    IconButton {
                        icon: "terminal"
                        type: IconButton.Tonal
                        isRound: true
                        font: Tokens.font.icon.small
                        onClicked: Quickshell.execDetached(["bash", Quickshell.shellPath("assets/antigravity-terminal.sh"), "moewall", "customize"])
                    }

                    TextButton {
                        text: Tr.tr("Install")
                        type: TextButton.Tonal
                        onClicked: Quickshell.execDetached(["bash", Quickshell.shellPath("assets/antigravity-plugin.sh"), "install", "moewall"])
                    }
                }
            }
        }

        ConnectedRect {
            last: true
            Layout.fillWidth: true
            implicitHeight: p4Row.implicitHeight + Tokens.padding.medium * 2

            RowLayout {
                id: p4Row

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.medium

                MaterialIcon {
                    text: "speed"
                    color: Colours.palette.m3error
                    fontStyle: Tokens.font.icon.medium
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        text: Tr.tr("System Memory Optimizer & Cache Trim")
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font: Tokens.font.body.small
                    }

                    StyledText {
                        text: Tr.tr("Background automated compaction and clean memory reclamation")
                        color: Colours.palette.m3outline
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font: Tokens.font.label.small
                    }
                }

                RowLayout {
                    Layout.preferredWidth: 170
                    Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                    spacing: Tokens.spacing.small
                    Item { Layout.fillWidth: true }

                    IconButton {
                        icon: "terminal"
                        type: IconButton.Tonal
                        isRound: true
                        font: Tokens.font.icon.small
                        onClicked: Quickshell.execDetached(["bash", Quickshell.shellPath("assets/antigravity-terminal.sh"), "cleaner", "customize"])
                    }

                    TextButton {
                        text: Tr.tr("Install")
                        type: TextButton.Tonal
                        onClicked: Quickshell.execDetached(["bash", Quickshell.shellPath("assets/antigravity-plugin.sh"), "install", "cleaner"])
                    }
                }
            }
        }

        // Sudo / Admin Password Preference for Antigravity
        SectionHeader {
            text: Tr.tr("Antigravity Sudo & Admin Password Memory")
        }

        ConnectedRect {
            first: true
            Layout.fillWidth: true
            implicitHeight: authRow1.implicitHeight + Tokens.padding.medium * 2

            RowLayout {
                id: authRow1
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.medium

                MaterialIcon {
                    text: "lock_clock"
                    color: Colours.palette.m3primary
                    fontStyle: Tokens.font.icon.medium
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        text: Tr.tr("Ask Password Every Time (Secure)")
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font: Tokens.font.body.small
                    }

                    StyledText {
                        text: Tr.tr("Always prompt interactively in the terminal whenever elevated sudo commands run")
                        color: Colours.palette.m3outline
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font: Tokens.font.label.small
                    }
                }

                StyledSwitch {
                    checked: root.authMode === "ask_everytime"
                    onToggled: root.setAuthMode("ask_everytime")
                }
            }
        }

        ConnectedRect {
            last: true
            Layout.fillWidth: true
            implicitHeight: authRow2.implicitHeight + Tokens.padding.medium * 2

            RowLayout {
                id: authRow2
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.medium

                MaterialIcon {
                    text: "key"
                    color: Colours.palette.m3tertiary
                    fontStyle: Tokens.font.icon.medium
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        text: Tr.tr("Auto-Use Admin Password (Seamless)")
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font: Tokens.font.body.small
                    }

                    StyledText {
                        text: Tr.tr("Automatically authorize administrative operations without asking every single prompt")
                        color: Colours.palette.m3outline
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font: Tokens.font.label.small
                    }
                }

                StyledSwitch {
                    checked: root.authMode === "auto_use"
                    onToggled: root.setAuthMode("auto_use")
                }
            }
        }

        SectionHeader {
            text: Tr.tr("Background daemon fix")
        }

        // Status
        ConnectedRect {
            Layout.fillWidth: true
            first: true
            implicitHeight: statusRow.implicitHeight + Tokens.padding.large * 2

            RowLayout {
                id: statusRow

                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                spacing: Tokens.spacing.large

                MaterialIcon {
                    text: root.statusIcon
                    color: root.statusColour
                    fontStyle: Tokens.font.icon.extraLarge
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        Layout.fillWidth: true
                        text: root.headline
                        color: root.statusColour
                        font: Tokens.font.title.small
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: root.explanation
                        color: Colours.palette.m3outline
                        font: Tokens.font.label.medium
                    }
                }
            }
        }

        InfoRow {
            label: Tr.tr("Shell priority")
            subtext: Tr.tr("What the running shell is scheduled at now")
            // TRANSLATORS: %1 = a nice value, e.g. -6
            value: Scheduling.checked ? Tr.tr("nice %1").arg(Scheduling.nice) : "…"
        }

        InfoRow {
            label: Tr.tr("Rule file")
            subtext: "/etc/ananicy.d/99-caelestia.rules"
            value: Scheduling.ruleInstalled ? Tr.tr("Installed") : Tr.tr("Not installed")
        }

        InfoRow {
            last: !root.conflictVisible
            label: Tr.tr("Scheduler")
            subtext: Tr.tr("The daemon that applies the rule")
            value: Scheduling.available ? (Scheduling.serviceActive ? Scheduling.service : Tr.tr("%1 (stopped)").arg(Scheduling.service)) : Tr.tr("None")
        }

        // Another rule naming "qs" would fight ours, and ananicy does not define which wins
        InfoRow {
            last: true
            visible: root.conflictVisible
            label: Tr.tr("Conflicting rule")
            subtext: Scheduling.conflict
            value: Tr.tr("May win")
            icon: "warning"
            iconColour: Colours.palette.m3error
        }

        // Actions
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            spacing: Tokens.spacing.small

            TextButton {
                text: Scheduling.pendingRestart ? Tr.tr("Apply again") : Tr.tr("Apply the fix")
                type: TextButton.Filled
                disabled: Scheduling.busy || !Scheduling.available || Scheduling.applied
                onClicked: Scheduling.apply()
            }

            TextButton {
                text: Tr.tr("Remove")
                type: TextButton.Tonal
                disabled: Scheduling.busy || !Scheduling.ruleInstalled
                onClicked: Scheduling.remove()
            }

            Item {
                Layout.fillWidth: true
            }

            StyledText {
                visible: Scheduling.busy
                text: Tr.tr("Working…")
                color: Colours.palette.m3outline
                font: Tokens.font.label.medium
            }
        }

        // Error
        ConnectedRect {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small
            first: true
            last: true
            visible: Scheduling.errorText !== ""
            implicitHeight: visible ? errorText.implicitHeight + Tokens.padding.large * 2 : 0
            color: Colours.palette.m3errorContainer

            StyledText {
                id: errorText

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: Tokens.padding.large

                wrapMode: Text.Wrap
                text: Scheduling.errorText
                color: Colours.palette.m3onErrorContainer
                font: Tokens.font.label.medium
            }
        }

        SectionHeader {
            text: Tr.tr("What it changes")
        }

        ConnectedRect {
            Layout.fillWidth: true
            first: true
            last: true
            implicitHeight: aboutColumn.implicitHeight + Tokens.padding.large * 2

            ColumnLayout {
                id: aboutColumn

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: Tokens.padding.large

                spacing: Tokens.spacing.small

                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: Tr.tr("The stock ananicy rulesets classify the quickshell binary as a background service and give it nice 10. That is a fair call where quickshell only draws a bar. Here it is the whole desktop shell, so it loses wakeup latency to every ordinary application and misses frames while scrolling or opening a panel.")
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.label.medium
                }

                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    // TRANSLATORS: %1 = a nice value, e.g. -6
                    text: Tr.tr("This writes a rule that asks for nice %1 instead, the same as plasmashell gets in those rulesets, and renices the running shell so the change lands without a restart.").arg(Scheduling.targetNice)
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.label.medium
                }
            }
        }
        }
    }
}
