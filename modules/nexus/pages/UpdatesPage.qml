pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.components.filedialog
import qs.services
import qs.utils
import qs.modules.nexus.common

// Unified shell release and system packages update page
PageBase {
    id: root

    // Set when the user pressed Install with uncommitted changes and has to choose what to do with them
    property bool askingAboutChanges: false

    readonly property bool upToDate: ShellUpdater.checked && ShellUpdater.behind === 0

    // The backend reports commit dates as ISO strings; show them as a plain local date
    function formatDate(iso: string): string {
        if (!iso)
            return "";

        const date = new Date(iso);
        if (isNaN(date.getTime()))
            return "";

        return date.toLocaleDateString(Qt.locale(), "d MMM yyyy");
    }

    function fileList(files: list<string>): string {
        const shown = files.slice(0, 4);
        const rest = files.length - shown.length;
        if (rest > 0)
            return Tr.tr("%1 and %2 more").arg(shown.join(", ")).arg(rest);
        return shown.join(", ");
    }

    title: Tr.tr("Updates")

    Component.onCompleted: {
        ShellUpdater.check();
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        // Status
        SectionHeader {
            first: true
            text: Tr.tr("Status")
        }

        ConnectedRect {
            Layout.fillWidth: true
            first: true
            last: true
            implicitHeight: statusRow.implicitHeight + Tokens.padding.large * 2

            RowLayout {
                id: statusRow

                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                spacing: Tokens.spacing.large

                MaterialIcon {
                    text: ShellUpdater.state === "error" ? "error" : ShellUpdater.state === "done" ? "check_circle" : ShellUpdater.busy ? "sync" : root.upToDate ? "check_circle" : ShellUpdater.behind > 0 ? "system_update" : "update"
                    color: ShellUpdater.state === "error" ? Colours.palette.m3error : root.upToDate || ShellUpdater.state === "done" ? Colours.palette.m3tertiary : Colours.palette.m3primary
                    fontStyle: Tokens.font.icon.extraLarge
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        Layout.fillWidth: true
                        text: {
                            if (ShellUpdater.state === "checking")
                                return Tr.tr("Checking for updates...");
                            if (ShellUpdater.state === "installing")
                                return Tr.tr("Updating...");
                            if (ShellUpdater.state === "done")
                                return Tr.tr("Updated. Restarting the shell...");
                            if (ShellUpdater.state === "error")
                                return Tr.tr("Something went wrong");
                            if (!ShellUpdater.checked)
                                return Tr.tr("Not checked yet");
                            if (ShellUpdater.behind === 0)
                                return Tr.tr("%1 is up to date").arg(ShellUpdater.shellReleaseName);
                            return ShellUpdater.behind === 1
                                ? Tr.tr("1 update available for %1").arg(ShellUpdater.shellReleaseName)
                                : Tr.tr("%1 updates available for %2").arg(ShellUpdater.behind).arg(ShellUpdater.shellReleaseName);
                        }
                        font: Tokens.font.title.small
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: ShellUpdater.state === "error" ? ShellUpdater.errorText : ShellUpdater.state === "installing" ? ShellUpdater.currentStep : ShellUpdater.head ? Tr.tr("On %1 at %2, tracking %3").arg(ShellUpdater.localBranch).arg(ShellUpdater.head).arg(ShellUpdater.branch) : ShellUpdater.repoPath
                        color: ShellUpdater.state === "error" ? Colours.palette.m3error : Colours.palette.m3outline
                        font: Tokens.font.label.small
                        wrapMode: Text.Wrap
                    }
                }

                TextButton {
                    text: Tr.tr("Check for Updates")
                    type: TextButton.Tonal
                    disabled: ShellUpdater.busy
                    onClicked: ShellUpdater.check()
                }

                TextButton {
                    text: Tr.tr("Install Update")
                    type: TextButton.Filled
                    visible: ShellUpdater.checked && ShellUpdater.behind > 0
                    disabled: ShellUpdater.busy || ShellUpdater.state === "done"
                    onClicked: {
                        if (ShellUpdater.dirty)
                            root.askingAboutChanges = true;
                        else
                            ShellUpdater.install("no");
                    }
                }
            }
        }

        // How old this build is next to the newest update on the tracked branch
        SectionHeader {
            text: Tr.tr("Update dates")
        }

        InfoRow {
            first: true
            label: Tr.tr("Current build")
            subtext: Tr.tr("The commit this build is running on")
            value: root.formatDate(ShellUpdater.currentDate) || "…"
        }

        InfoRow {
            last: true
            label: Tr.tr("Most recent release")
            subtext: Tr.tr("The newest commit on %1").arg(ShellUpdater.branch)
            value: root.formatDate(ShellUpdater.latestDate) || "…"
        }

        // Uncommitted changes: let the user choose
        ConnectedRect {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small
            first: true
            last: true
            visible: root.askingAboutChanges && ShellUpdater.dirty && !ShellUpdater.busy
            implicitHeight: visible ? changesColumn.implicitHeight + Tokens.padding.large * 2 : 0
            color: Colours.palette.m3errorContainer

            ColumnLayout {
                id: changesColumn

                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                spacing: Tokens.spacing.medium

                StyledText {
                    Layout.fillWidth: true
                    text: Tr.tr("The checkout has uncommitted changes")
                    color: Colours.palette.m3onErrorContainer
                    font: Tokens.font.title.small
                }

                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: ShellUpdater.stashSafe ? Tr.tr("They can be stashed while the update is pulled and built, then put back afterwards. Nothing in them clashes with this update, so they will come back cleanly.") : Tr.tr("They can be stashed while the update is pulled and built, but putting them back will conflict: the update changes the same files. You can update anyway and leave them in the stash to sort out by hand.")
                    color: Colours.palette.m3onErrorContainer
                    font: Tokens.font.label.medium
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: ShellUpdater.dirtyFiles.length > 0
                    wrapMode: Text.Wrap
                    text: Tr.tr("Changed here: %1").arg(root.fileList(ShellUpdater.dirtyFiles))
                    color: Colours.palette.m3onErrorContainer
                    font: Tokens.font.label.small
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: ShellUpdater.riskFiles.length > 0
                    wrapMode: Text.Wrap
                    text: Tr.tr("Would conflict: %1").arg(root.fileList(ShellUpdater.riskFiles))
                    color: Colours.palette.m3onErrorContainer
                    font: Tokens.font.label.small
                }

                RowLayout {
                    spacing: Tokens.spacing.small

                    TextButton {
                        text: ShellUpdater.stashSafe ? Tr.tr("Stash, update and restore") : Tr.tr("Try it anyway")
                        type: ShellUpdater.stashSafe ? TextButton.Filled : TextButton.Tonal
                        onClicked: {
                            root.askingAboutChanges = false;
                            ShellUpdater.install("stash");
                        }
                    }

                    TextButton {
                        text: Tr.tr("Update, keep changes stashed")
                        type: ShellUpdater.stashSafe ? TextButton.Tonal : TextButton.Filled
                        onClicked: {
                            root.askingAboutChanges = false;
                            ShellUpdater.install("overwrite");
                        }
                    }

                    TextButton {
                        text: Tr.tr("Cancel")
                        type: TextButton.Text
                        onClicked: root.askingAboutChanges = false
                    }
                }
            }
        }

        // Warnings from the last install
        Repeater {
            model: ShellUpdater.warnings

            StyledText {
                required property string modelData

                Layout.fillWidth: true
                Layout.topMargin: Tokens.spacing.small
                wrapMode: Text.Wrap
                text: modelData
                color: Colours.palette.m3error
                font: Tokens.font.label.medium
            }
        }

        // New commits
        SectionHeader {
            visible: ShellUpdater.commits.length > 0
            text: Tr.tr("What's new")
        }

        Repeater {
            model: ShellUpdater.commits

            ConnectedRect {
                id: commitRow

                required property string modelData
                required property int index

                Layout.fillWidth: true
                first: index === 0
                last: index === ShellUpdater.commits.length - 1
                implicitHeight: commitText.implicitHeight + Tokens.padding.medium * 2

                StyledText {
                    id: commitText

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.medium
                    anchors.leftMargin: Tokens.padding.largeIncreased
                    verticalAlignment: Text.AlignVCenter
                    text: commitRow.modelData
                    font: Tokens.font.body.small
                    elide: Text.ElideRight
                }
            }
        }

        // Progress output while installing
        SectionHeader {
            visible: ShellUpdater.log.length > 0 && ShellUpdater.state !== "idle"
            text: Tr.tr("Output")
        }

        StyledText {
            Layout.fillWidth: true
            visible: ShellUpdater.log.length > 0 && ShellUpdater.state !== "idle"
            text: ShellUpdater.log.join("\n")
            wrapMode: Text.Wrap
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.mono.small
        }

        // Upstream & Integrated Projects
        SectionHeader {
            text: Tr.tr("Upstream & Integrated Projects")
        }

        Repeater {
            model: UpdateChecker.trackedRepos

            ConnectedRect {
                id: upstreamRow

                required property var modelData
                required property int index

                readonly property var st: UpdateChecker.statusFor(modelData.id)

                Layout.fillWidth: true
                first: index === 0
                last: index === UpdateChecker.trackedRepos.length - 1
                implicitHeight: upstreamLayout.implicitHeight + Tokens.padding.large * 2

                RowLayout {
                    id: upstreamLayout

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.large
                    spacing: Tokens.spacing.large

                    MaterialIcon {
                        Layout.alignment: Qt.AlignVCenter
                        text: upstreamRow.st.hasUpdate ? "new_releases" : upstreamRow.st.error ? "warning" : "check_circle"
                        fontStyle: Tokens.font.icon.medium
                        color: upstreamRow.st.hasUpdate ? Colours.palette.m3primary : upstreamRow.st.error ? Colours.palette.m3error : Colours.palette.m3outline
                    }

                    ColumnLayout {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.fillWidth: true
                        Layout.preferredWidth: 0
                        spacing: 2

                        StyledText {
                            Layout.fillWidth: true
                            text: `${upstreamRow.modelData.name} (${upstreamRow.modelData.repo})`
                            font: Tokens.font.body.small
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: upstreamRow.st.error ? upstreamRow.st.error : upstreamRow.st.sha ? `${upstreamRow.st.sha} · ${upstreamRow.st.message}${upstreamRow.st.date ? " (" + root.formatDate(upstreamRow.st.date) + ")" : ""}` : UpdateChecker.checkPending ? Tr.tr("Checking...") : Tr.tr("Not checked yet")
                            color: Colours.palette.m3outline
                            font: Tokens.font.label.small
                            elide: Text.ElideRight
                        }
                    }

                    TextButton {
                        visible: upstreamRow.modelData.updater === "skwd"
                        text: Tr.tr("Update")
                        type: upstreamRow.st.hasUpdate ? TextButton.Filled : TextButton.Tonal
                        onClicked: UpdateChecker.runSkwdUpdate()
                    }

                    TextButton {
                        visible: upstreamRow.st.hasUpdate
                        text: Tr.tr("Mark seen")
                        type: TextButton.Text
                        onClicked: UpdateChecker.markSeen(upstreamRow.modelData.id)
                    }

                    TextButton {
                        text: Tr.tr("Commits")
                        type: TextButton.Tonal
                        onClicked: UpdateChecker.openRepo(upstreamRow.modelData.repo)
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small

            Item {
                Layout.fillWidth: true
            }

            TextButton {
                text: UpdateChecker.checkPending ? Tr.tr("Checking upstreams...") : Tr.tr("Check all upstreams")
                type: TextButton.Tonal
                enabled: !UpdateChecker.checkPending
                onClicked: UpdateChecker.check()
            }
        }

        // CachyOS System Package Manager
        SectionHeader {
            text: Tr.tr("System Packages (CachyOS / Arch)")
        }

        ConnectedRect {
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: cachyRow.implicitHeight + Tokens.padding.large * 2

            RowLayout {
                id: cachyRow

                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                spacing: Tokens.spacing.large

                MaterialIcon {
                    Layout.alignment: Qt.AlignVCenter
                    text: "terminal"
                    fontStyle: Tokens.font.icon.large
                    color: Colours.palette.m3primary
                }

                ColumnLayout {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    spacing: 2

                    StyledText {
                        Layout.fillWidth: true
                        text: Tr.tr("CachyOS Update Manager")
                        font: Tokens.font.body.small
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: Tr.tr("Launch cachy-update in a terminal to update your system packages.")
                        color: Colours.palette.m3outline
                        font: Tokens.font.label.small
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                }

                TextButton {
                    Layout.alignment: Qt.AlignVCenter
                    text: Tr.tr("Open CachyOS Update")
                    type: TextButton.Tonal
                    onClicked: ShellUpdater.openCachyUpdate()
                }
            }
        }

        // Reload the shell without updating it; restarting comes back to this page
        SectionHeader {
            text: Tr.tr("Shell")
        }

        ConnectedRect {
            Layout.fillWidth: true
            first: true
            last: true
            implicitHeight: shellRow.implicitHeight + Tokens.padding.large * 2

            RowLayout {
                id: shellRow

                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                spacing: Tokens.spacing.large

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        Layout.fillWidth: true
                        text: Tr.tr("Restart the shell")
                        font: Tokens.font.body.small
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: Tr.tr("Stop unloads the shell; restart starts it again and opens Nexus back here")
                        color: Colours.palette.m3outline
                        font: Tokens.font.label.small
                        wrapMode: Text.Wrap
                    }
                }

                TextButton {
                    text: Tr.tr("Stop")
                    type: TextButton.Tonal
                    onClicked: ShellUpdater.kill()
                }

                TextButton {
                    text: Tr.tr("Restart")
                    type: TextButton.Filled
                    onClicked: ShellUpdater.restartAndReopen("updates")
                }
            }
        }
    }
}
