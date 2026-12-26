pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services

StyledRect {
    id: root

    property bool active
    property bool scanning
    property bool deepMode
    property bool hasDeepData
    property bool switching
    property var items: []
    property string currentOs: "Linux"
    property string kernel: ""
    property string bootCurrent: ""
    property string bootNext: ""
    property string defaultBootNum: ""
    property bool isCurrentDefault: true
    property bool efiAvailable: true
    property var selectedTarget: null
    property var armedTarget: null
    property string statusText: Tr.tr("Scanning UEFI, Limine, and connected drives…")
    property string errorText: ""

    readonly property bool authBusy: (deepMode && scanning) || switching
    readonly property var switchableItems: items.filter(i => i.canSwitch)

    signal closeRequested()

    function runScan(deep: bool): void {
        if (scanProc.running || switching)
            return;
        root.scanning = true;
        root.deepMode = deep;
        if (!deep)
            root.hasDeepData = false;
        root.errorText = "";
        if (deep)
            root.statusText = Tr.tr("Authenticating deep scan across disks and Limine…");
        const script = Quickshell.shellPath("scripts/os-switcher.py");
        scanProc.command = deep ? ["pkexec", "python3", script, "--scan", "--deep"] : ["python3", script, "--scan"];
        scanProc.running = true;
    }

    function armTarget(item: var): void {
        if (!item || !item.canSwitch || switching)
            return;
        root.selectedTarget = item;
        root.armedTarget = item;
        root.errorText = "";
    }

    function moveSelection(delta: int): void {
        if (items.length === 0)
            return;
        let idx = selectedTarget ? items.findIndex(i => i.id === selectedTarget.id) : -1;
        if (idx < 0)
            idx = delta > 0 ? 0 : items.length - 1;
        else
            idx = (idx + delta + items.length) % items.length;
        selectedTarget = items[idx];
        osList.positionViewAtIndex(idx, ListView.Contain);
    }

    function executeSwitch(): void {
        if (!armedTarget || switchProc.running)
            return;
        root.switching = true;
        root.errorText = "";
        root.statusText = Tr.tr("Preparing one-shot boot to %1…").arg(armedTarget.title);
        const script = Quickshell.shellPath("scripts/os-switcher.py");
        switchProc.command = ["pkexec", "python3", script, "--switch", JSON.stringify(armedTarget)];
        switchProc.running = true;
    }

    function applyScanOutput(raw: string): void {
        const trimmed = raw.trim();
        if (!trimmed)
            return;
        try {
            const data = JSON.parse(trimmed);
            root.items = data.items ?? [];
            root.currentOs = data.currentOs ?? "Linux";
            root.kernel = data.kernel ?? "";
            root.bootCurrent = data.bootCurrent ?? "";
            root.bootNext = data.bootNext ?? "";
            root.defaultBootNum = data.defaultBootNum ?? "";
            root.isCurrentDefault = Boolean(data.isCurrentDefault);
            root.efiAvailable = Boolean(data.efiAvailable);
            root.hasDeepData = Boolean(data.deep);

            if (root.selectedTarget) {
                const match = root.items.find(i => i.id === root.selectedTarget.id);
                root.selectedTarget = match ?? (root.switchableItems[0] ?? root.items[0] ?? null);
            } else {
                root.selectedTarget = root.switchableItems[0] ?? root.items[0] ?? null;
            }

            const extCount = root.items.filter(i => i.isExternal && i.canSwitch).length;
            if (extCount > 0)
                root.statusText = Tr.tr("%1 OS targets (%2 plug-and-play)").arg(root.switchableItems.length).arg(extCount);
            else if (root.switchableItems.length > 0)
                root.statusText = Tr.tr("%1 other OS · %2 stays default").arg(root.switchableItems.length).arg(root.currentOs);
            else
                root.statusText = Tr.tr("Plug in a bootable SSD and click Refresh");
        } catch (err) {
            root.errorText = Tr.tr("Failed to parse OS scan output: %1").arg(String(err));
        }
    }

    color: Colours.tPalette.m3surfaceContainer
    radius: Tokens.rounding.large
    implicitWidth: Math.min(880, Math.max(700, parent ? parent.width - 56 : 820))
    implicitHeight: 600
    focus: active

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            if (root.armedTarget && !root.switching)
                root.armedTarget = null;
            else
                root.closeRequested();
            event.accepted = true;
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
            root.moveSelection(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
            root.moveSelection(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (root.armedTarget)
                root.executeSwitch();
            else if (root.selectedTarget && root.selectedTarget.canSwitch)
                root.armTarget(root.selectedTarget);
            event.accepted = true;
        } else if (event.key === Qt.Key_F5 || (event.key === Qt.Key_R && (event.modifiers & Qt.ControlModifier))) {
            root.runScan(false);
            event.accepted = true;
        }
    }

    onActiveChanged: {
        if (active) {
            root.armedTarget = null;
            root.errorText = "";
            root.forceActiveFocus();
            root.runScan(false);
        } else {
            hotplugPoll.stop();
        }
    }

    Process {
        id: scanProc

        stdout: StdioCollector {
            onStreamFinished: root.applyScanOutput(text)
        }
        onExited: exitCode => {
            root.scanning = false;
            if (exitCode !== 0 && root.deepMode)
                root.errorText = Tr.tr("Deep scan requires administrator permission or was cancelled.");
            if (root.active)
                root.forceActiveFocus();
        }
    }

    Process {
        id: switchProc

        stderr: StdioCollector {}
        onExited: exitCode => {
            root.switching = false;
            if (exitCode === 0) {
                root.statusText = Tr.tr("Rebooting cleanly into %1…").arg(root.armedTarget?.title ?? "target OS");
                return;
            }
            const errRaw = switchProc.stderr.text.trim();
            let msg = "";
            if (errRaw) {
                try {
                    const parsed = JSON.parse(errRaw.split("\n").pop());
                    msg = parsed.error ?? "";
                } catch (e) {
                    msg = errRaw;
                }
            }
            root.errorText = msg || Tr.tr("OS switch cancelled or failed.");
            root.statusText = Tr.tr("Ready");
            if (root.active)
                root.forceActiveFocus();
        }
    }

    Timer {
        id: hotplugPoll

        interval: 3000
        repeat: true
        running: root.active && !root.hasDeepData && !root.armedTarget && !root.switching && !root.scanning
        onTriggered: root.runScan(false)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            Layout.rightMargin: 46
            spacing: Tokens.spacing.medium

            StyledRect {
                Layout.preferredWidth: 44
                Layout.minimumWidth: 44
                Layout.preferredHeight: 44
                implicitWidth: 44
                implicitHeight: 44
                radius: Tokens.rounding.medium
                color: Colours.palette.m3primaryContainer

                MaterialIcon {
                    anchors.centerIn: parent
                    text: "swap_horiz"
                    color: Colours.palette.m3onPrimaryContainer
                    fontStyle: Tokens.font.icon.medium
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                StyledText {
                    text: Tr.tr("OS Switcher")
                    font: Tokens.font.title.large
                    color: Colours.palette.m3onSurface
                }
                StyledText {
                    Layout.fillWidth: true
                    text: root.statusText
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                    elide: Text.ElideRight
                }
            }

            StyledRect {
                Layout.preferredHeight: 34
                Layout.preferredWidth: defaultRow.implicitWidth + Tokens.padding.medium * 2
                Layout.minimumWidth: defaultRow.implicitWidth + Tokens.padding.medium * 2
                radius: Tokens.rounding.full
                color: root.isCurrentDefault ? Colours.palette.m3secondaryContainer : Colours.palette.m3errorContainer

                RowLayout {
                    id: defaultRow

                    anchors.centerIn: parent
                    spacing: Tokens.spacing.extraSmall

                    MaterialIcon {
                        text: root.isCurrentDefault ? "verified_user" : "warning"
                        color: root.isCurrentDefault ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onErrorContainer
                        fontStyle: Tokens.font.icon.small
                    }
                    StyledText {
                        text: root.isCurrentDefault ? Tr.tr("%1 Default").arg(root.currentOs) : Tr.tr("Default Guard")
                        font: Tokens.font.label.medium
                        color: root.isCurrentDefault ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onErrorContainer
                    }
                }
            }

            ButtonBase {
                Layout.preferredWidth: deepRow.implicitWidth + Tokens.padding.medium * 2
                Layout.minimumWidth: deepRow.implicitWidth + Tokens.padding.medium * 2
                Layout.preferredHeight: 36
                implicitWidth: deepRow.implicitWidth + Tokens.padding.medium * 2
                implicitHeight: 36
                enabled: !root.scanning && !root.switching
                onClicked: root.runScan(true)

                RowLayout {
                    id: deepRow

                    anchors.centerIn: parent
                    spacing: Tokens.spacing.extraSmall

                    MaterialIcon {
                        text: "manage_search"
                        color: Colours.palette.m3onSurface
                        fontStyle: Tokens.font.icon.small
                    }
                    StyledText {
                        text: Tr.tr("Deep Scan")
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSurface
                    }
                }
            }

            ButtonBase {
                Layout.preferredWidth: 38
                Layout.minimumWidth: 38
                Layout.preferredHeight: 36
                implicitWidth: 38
                implicitHeight: 36
                enabled: !root.scanning && !root.switching
                onClicked: root.runScan(false)

                MaterialIcon {
                    anchors.centerIn: parent
                    text: "refresh"
                    color: Colours.palette.m3onSurface
                    fontStyle: Tokens.font.icon.small
                }
            }
        }

        StyledRect {
            visible: root.errorText !== ""
            Layout.fillWidth: true
            Layout.preferredHeight: errorLbl.implicitHeight + Tokens.padding.small * 2
            radius: Tokens.rounding.medium
            color: Colours.palette.m3errorContainer

            StyledText {
                id: errorLbl

                anchors.fill: parent
                anchors.margins: Tokens.padding.small
                text: root.errorText
                font: Tokens.font.body.small
                color: Colours.palette.m3onErrorContainer
                wrapMode: Text.WordWrap
            }
        }

        StyledRect {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: Colours.tPalette.m3surface
            radius: Tokens.rounding.medium
            clip: true

            StyledListView {
                id: osList

                anchors.fill: parent
                anchors.margins: Tokens.padding.small
                spacing: Tokens.spacing.small
                clip: true
                model: root.items

                delegate: StyledRect {
                    id: card

                    required property var modelData
                    readonly property bool isSelected: root.selectedTarget?.id === modelData.id
                    readonly property bool isArmed: root.armedTarget?.id === modelData.id

                    width: osList.width
                    height: 88
                    radius: Tokens.rounding.medium
                    color: isArmed ? Colours.palette.m3primaryContainer : isSelected ? Colours.tPalette.m3surfaceContainerHigh : cardHover.hovered ? Colours.tPalette.m3surfaceContainer : Colours.tPalette.m3surfaceContainerLow
                    border.width: isSelected || isArmed ? 1 : 0
                    border.color: isArmed ? Colours.palette.m3primary : Colours.palette.m3outlineVariant

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.medium
                        spacing: Tokens.spacing.medium

                        StyledRect {
                            Layout.preferredWidth: 46
                            Layout.preferredHeight: 46
                            radius: Tokens.rounding.medium
                            color: card.modelData.isCurrent ? Colours.palette.m3secondaryContainer : card.isArmed ? Colours.palette.m3primary : Colours.tPalette.m3surfaceContainerHighest

                            MaterialIcon {
                                anchors.centerIn: parent
                                text: card.modelData.icon || "dns"
                                color: card.modelData.isCurrent ? Colours.palette.m3onSecondaryContainer : card.isArmed ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                                fontStyle: Tokens.font.icon.medium
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Tokens.spacing.small

                                StyledText {
                                    text: card.modelData.title ?? ""
                                    font: Tokens.font.title.medium
                                    color: card.isArmed ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                                    elide: Text.ElideRight
                                }

                                BadgeChip {
                                    visible: Boolean(card.modelData.isCurrent)
                                    label: card.modelData.isDefault ? Tr.tr("Current · Default") : Tr.tr("Current")
                                    bg: Colours.palette.m3primary
                                    fg: Colours.palette.m3onPrimary
                                }

                                BadgeChip {
                                    visible: Boolean(card.modelData.isExternal)
                                    label: Tr.tr("Plug & Play · %1").arg(card.modelData.transport || "USB")
                                    bg: Colours.palette.m3tertiaryContainer
                                    fg: Colours.palette.m3onTertiaryContainer
                                }

                                BadgeChip {
                                    visible: Boolean(card.modelData.sourceLabel)
                                    label: card.modelData.sourceLabel ?? ""
                                    bg: Colours.tPalette.m3surfaceContainerHighest
                                    fg: Colours.palette.m3onSurfaceVariant
                                }
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: card.modelData.subtitle ?? ""
                                font: Tokens.font.body.small
                                color: card.isArmed ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                                elide: Text.ElideRight
                            }

                            StyledText {
                                Layout.fillWidth: true
                                visible: Boolean(card.modelData.details)
                                text: card.modelData.details ?? ""
                                font: Tokens.font.mono.small
                                color: card.isArmed ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3outline
                                elide: Text.ElideRight
                            }
                        }

                        ButtonBase {
                            visible: Boolean(card.modelData.canSwitch)
                            Layout.preferredWidth: switchLbl.implicitWidth + Tokens.padding.large * 2
                            Layout.minimumWidth: switchLbl.implicitWidth + Tokens.padding.large * 2
                            Layout.preferredHeight: 36
                            implicitWidth: switchLbl.implicitWidth + Tokens.padding.large * 2
                            implicitHeight: 36
                            enabled: !root.switching
                            onClicked: root.armTarget(card.modelData)

                            StyledText {
                                id: switchLbl

                                anchors.centerIn: parent
                                text: card.isArmed ? Tr.tr("Selected") : Tr.tr("Boot Once →")
                                font: Tokens.font.label.medium
                                color: Colours.palette.m3onSurface
                            }
                        }

                        StyledRect {
                            visible: !card.modelData.canSwitch
                            Layout.preferredWidth: runningLbl.implicitWidth + Tokens.padding.large * 2
                            Layout.minimumWidth: runningLbl.implicitWidth + Tokens.padding.large * 2
                            Layout.preferredHeight: 32
                            radius: Tokens.rounding.full
                            color: Colours.tPalette.m3surfaceContainerHighest

                            StyledText {
                                id: runningLbl

                                anchors.centerIn: parent
                                text: Tr.tr("Active")
                                font: Tokens.font.label.small
                                color: Colours.palette.m3onSurfaceVariant
                            }
                        }
                    }

                    TapHandler {
                        onTapped: {
                            root.selectedTarget = card.modelData;
                            if (card.modelData.canSwitch)
                                root.armTarget(card.modelData);
                            else
                                root.armedTarget = null;
                        }
                    }

                    HoverHandler {
                        id: cardHover
                    }
                }
            }
        }

        StyledRect {
            visible: root.armedTarget !== null
            Layout.fillWidth: true
            Layout.preferredHeight: confirmRow.implicitHeight + Tokens.padding.medium * 2
            radius: Tokens.rounding.medium
            color: Colours.palette.m3secondaryContainer

            RowLayout {
                id: confirmRow

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.medium

                MaterialIcon {
                    text: "restart_alt"
                    color: Colours.palette.m3onSecondaryContainer
                    fontStyle: Tokens.font.icon.medium
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        Layout.fillWidth: true
                        text: Tr.tr("Shut down %1 and boot %2 once?").arg(root.currentOs).arg(root.armedTarget?.title ?? "")
                        font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
                        color: Colours.palette.m3onSecondaryContainer
                        elide: Text.ElideRight
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: root.armedTarget?.kind === "esp"
                            ? Tr.tr("Creates a non-default one-shot UEFI boot entry for this drive. Restarting later returns automatically to %1.").arg(root.currentOs)
                            : Tr.tr("All Linux processes stop cleanly (0 resource usage). Restarting later returns automatically to %1.").arg(root.currentOs)
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSecondaryContainer
                        wrapMode: Text.WordWrap
                    }
                }

                ButtonBase {
                    Layout.preferredWidth: 84
                    Layout.minimumWidth: 84
                    Layout.preferredHeight: 38
                    implicitWidth: 84
                    implicitHeight: 38
                    enabled: !root.switching
                    onClicked: root.armedTarget = null

                    StyledText {
                        anchors.centerIn: parent
                        text: Tr.tr("Cancel")
                        font: Tokens.font.label.large
                        color: Colours.palette.m3onSurface
                    }
                }

                StyledRect {
                    Layout.preferredWidth: rebootRow.implicitWidth + Tokens.padding.large * 2
                    Layout.minimumWidth: rebootRow.implicitWidth + Tokens.padding.large * 2
                    Layout.preferredHeight: 38
                    radius: Tokens.rounding.full
                    color: Colours.palette.m3primary
                    opacity: root.switching ? 0.6 : 1

                    RowLayout {
                        id: rebootRow

                        anchors.centerIn: parent
                        spacing: Tokens.spacing.extraSmall

                        MaterialIcon {
                            text: "power_settings_new"
                            color: Colours.palette.m3onPrimary
                            fontStyle: Tokens.font.icon.small
                        }
                        StyledText {
                            text: root.switching ? Tr.tr("Rebooting…") : Tr.tr("Reboot Now")
                            font: Tokens.font.label.large
                            color: Colours.palette.m3onPrimary
                        }
                    }

                    TapHandler {
                        enabled: !root.switching
                        onTapped: root.executeSwitch()
                    }
                }
            }
        }

        StyledText {
            visible: root.armedTarget === null
            Layout.fillWidth: true
            text: Tr.tr("Uses UEFI BootNext and Limine default protection so %1 stays your default on every normal boot and restart. Plug in any bootable SSD and click Refresh or Deep Scan.").arg(root.currentOs)
            font: Tokens.font.body.small
            color: Colours.palette.m3onSurfaceVariant
            wrapMode: Text.WordWrap
        }
    }

    ButtonBase {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: Tokens.padding.large
        anchors.rightMargin: Tokens.padding.large
        z: 1
        implicitWidth: 40
        implicitHeight: 36
        onClicked: root.closeRequested()

        MaterialIcon {
            anchors.centerIn: parent
            text: "close"
            color: Colours.palette.m3onSurface
            fontStyle: Tokens.font.icon.small
        }
    }

    component BadgeChip: StyledRect {
        required property string label
        required property color bg
        required property color fg

        Layout.preferredHeight: 22
        Layout.preferredWidth: chipText.implicitWidth + Tokens.padding.small * 2
        radius: Tokens.rounding.full
        color: bg

        StyledText {
            id: chipText

            anchors.centerIn: parent
            text: parent.label
            font: Tokens.font.label.small
            color: parent.fg
        }
    }
}
