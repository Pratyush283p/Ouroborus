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

Rectangle {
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
                root.statusText = Tr.tr("%1 boot targets · %2 plug-and-play drive").arg(root.switchableItems.length).arg(extCount);
            else if (root.switchableItems.length > 0)
                root.statusText = Tr.tr("%1 alternate OS · %2 remains default").arg(root.switchableItems.length).arg(root.currentOs);
            else
                root.statusText = Tr.tr("Connect a bootable drive and refresh");
        } catch (err) {
            root.errorText = Tr.tr("Failed to parse OS scan output: %1").arg(String(err));
        }
    }

    function accentFor(item: var): color {
        if (!item)
            return Colours.palette.m3primary;
        const t = `${item.title ?? ""} ${item.subtitle ?? ""}`.toLowerCase();
        if (item.isCurrent)
            return Colours.palette.m3primary;
        if (item.isExternal)
            return Colours.palette.m3secondary;
        if (t.includes("windows"))
            return Colours.palette.m3tertiary;
        return Colours.palette.m3secondary;
    }

    color: Colours.palette.m3surfaceContainer
    clip: true
    focus: active

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            if (root.armedTarget && !root.switching)
                root.armedTarget = null;
            else
                root.closeRequested();
            event.accepted = true;
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Right || event.key === Qt.Key_J || event.key === Qt.Key_L) {
            root.moveSelection(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Left || event.key === Qt.Key_K || event.key === Qt.Key_H) {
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
        anchors.margins: 20
        spacing: 14

        // Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 44
                Layout.minimumWidth: 44
                Layout.preferredHeight: 44
                radius: 12
                color: Colours.palette.m3tertiaryContainer

                MaterialIcon {
                    anchors.centerIn: parent
                    text: "swap_horiz"
                    color: Colours.palette.m3onTertiaryContainer
                    fontStyle: Tokens.font.icon.medium
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 2

                StyledText {
                    Layout.fillWidth: true
                    text: Tr.tr("OS Switcher")
                    font: Tokens.font.headline.small
                    color: Colours.palette.m3onSurface
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.statusText
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                Layout.preferredHeight: 36
                Layout.preferredWidth: defaultRow.implicitWidth + 24
                Layout.minimumWidth: defaultRow.implicitWidth + 24
                radius: 18
                color: root.isCurrentDefault ? Colours.palette.m3secondaryContainer : Colours.palette.m3errorContainer
                clip: true

                RowLayout {
                    id: defaultRow

                    anchors.centerIn: parent
                    spacing: 6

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

            Rectangle {
                id: deepBtn

                Layout.preferredWidth: deepRow.implicitWidth + 26
                Layout.minimumWidth: deepRow.implicitWidth + 26
                Layout.preferredHeight: 40
                radius: 20
                color: deepHover.hovered ? Colours.palette.m3surfaceContainerHighest : Colours.palette.m3surfaceContainerHigh
                border.width: 1
                border.color: Colours.palette.m3outlineVariant
                opacity: (!root.scanning && !root.switching) ? 1 : 0.55

                RowLayout {
                    id: deepRow

                    anchors.centerIn: parent
                    spacing: 6

                    MaterialIcon {
                        text: "manage_search"
                        color: Colours.palette.m3onSurface
                        fontStyle: Tokens.font.icon.small
                    }
                    StyledText {
                        text: Tr.tr("Deep Scan")
                        font: Tokens.font.label.medium
                        color: Colours.palette.m3onSurface
                    }
                }

                TapHandler {
                    enabled: !root.scanning && !root.switching
                    onTapped: root.runScan(true)
                }

                HoverHandler {
                    id: deepHover

                    cursorShape: Qt.PointingHandCursor
                }
            }

            IconActionBtn {
                icon: "refresh"
                enabled: !root.scanning && !root.switching
                onClicked: root.runScan(false)
            }

            IconActionBtn {
                icon: "close"
                onClicked: root.closeRequested()
            }
        }

        // Error banner
        Rectangle {
            visible: root.errorText !== ""
            Layout.fillWidth: true
            Layout.preferredHeight: errorRow.implicitHeight + 16
            radius: 12
            color: Colours.palette.m3errorContainer
            clip: true

            RowLayout {
                id: errorRow

                anchors.fill: parent
                anchors.margins: 10
                spacing: 8

                MaterialIcon {
                    text: "error"
                    color: Colours.palette.m3onErrorContainer
                    fontStyle: Tokens.font.icon.small
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: root.errorText
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onErrorContainer
                    wrapMode: Text.WordWrap
                }
            }
        }

        // Boot target grid (100% opaque cards, zero overflow)
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            clip: true

            Flickable {
                anchors.fill: parent
                clip: true
                contentWidth: width
                contentHeight: osGrid.implicitHeight + 4
                boundsBehavior: Flickable.StopAtBounds

                GridLayout {
                    id: osGrid

                    width: parent.width
                    columns: width >= 620 ? 2 : 1
                    columnSpacing: 14
                    rowSpacing: 14

                    Repeater {
                        model: root.items

                        delegate: Rectangle {
                            id: card

                            required property var modelData
                            readonly property bool isSelected: root.selectedTarget?.id === modelData.id
                            readonly property bool isArmed: root.armedTarget?.id === modelData.id
                            readonly property color accent: root.accentFor(modelData)

                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.preferredWidth: 1
                            Layout.preferredHeight: Math.max(176, cardInner.implicitHeight + 32)
                            radius: 16
                            color: isArmed
                                ? Colours.palette.m3primaryContainer
                                : (isSelected || cardHover.hovered)
                                    ? Colours.palette.m3surfaceContainerHigh
                                    : Colours.palette.m3surfaceContainerLow
                            border.width: isArmed ? 2 : (isSelected ? 1.5 : 1)
                            border.color: isArmed ? accent : (isSelected ? accent : Colours.palette.m3outlineVariant)
                            clip: true

                            ColumnLayout {
                                id: cardInner

                                anchors.fill: parent
                                anchors.margins: 16
                                spacing: 10

                                // Top row: emblem + badges
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Rectangle {
                                        Layout.preferredWidth: 44
                                        Layout.minimumWidth: 44
                                        Layout.preferredHeight: 44
                                        radius: 12
                                        color: card.isArmed ? card.accent : Colours.palette.m3surfaceContainerHighest

                                        MaterialIcon {
                                            anchors.centerIn: parent
                                            text: card.modelData.icon || "dns"
                                            color: card.isArmed ? Colours.palette.m3onPrimary : card.accent
                                            fontStyle: Tokens.font.icon.medium
                                        }
                                    }

                                    Item {
                                        Layout.fillWidth: true
                                    }

                                    RowLayout {
                                        Layout.maximumWidth: Math.max(80, card.width - 90)
                                        spacing: 6

                                        BadgeChip {
                                            visible: Boolean(card.modelData.isCurrent)
                                            label: card.modelData.isDefault ? Tr.tr("DEFAULT") : Tr.tr("CURRENT")
                                            bg: card.accent
                                            fg: Colours.palette.m3onPrimary
                                        }

                                        BadgeChip {
                                            visible: Boolean(card.modelData.isExternal)
                                            label: Tr.tr("USB · %1").arg(card.modelData.transport || "EXT")
                                            bg: Colours.palette.m3secondaryContainer
                                            fg: Colours.palette.m3onSecondaryContainer
                                        }

                                        BadgeChip {
                                            visible: Boolean(card.modelData.sourceLabel)
                                            label: card.modelData.sourceLabel ?? ""
                                            bg: Colours.palette.m3surfaceContainerHighest
                                            fg: Colours.palette.m3onSurfaceVariant
                                        }
                                    }
                                }

                                // Title & subtitle
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    spacing: 2

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: card.modelData.title ?? ""
                                        font: Tokens.font.title.large
                                        color: card.isArmed ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                                        elide: Text.ElideRight
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: card.modelData.subtitle ?? ""
                                        font: Tokens.font.body.small
                                        color: card.isArmed ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                                        elide: Text.ElideRight
                                    }
                                }

                                Item {
                                    Layout.fillHeight: true
                                }

                                // Bottom row: device path + action pill
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    StyledText {
                                        Layout.fillWidth: true
                                        Layout.minimumWidth: 0
                                        visible: Boolean(card.modelData.details)
                                        text: card.modelData.details ?? ""
                                        font: Tokens.font.mono.small
                                        color: card.isArmed ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                                        elide: Text.ElideMiddle
                                    }

                                    Item {
                                        Layout.fillWidth: true
                                        visible: !card.modelData.details
                                    }

                                    Rectangle {
                                        visible: Boolean(card.modelData.canSwitch)
                                        Layout.preferredHeight: 32
                                        Layout.preferredWidth: actionRow.implicitWidth + 24
                                        Layout.minimumWidth: actionRow.implicitWidth + 24
                                        radius: 16
                                        color: card.isArmed ? card.accent : Colours.palette.m3surfaceContainerHighest

                                        RowLayout {
                                            id: actionRow

                                            anchors.centerIn: parent
                                            spacing: 4

                                            MaterialIcon {
                                                text: card.isArmed ? "check" : "arrow_forward"
                                                color: card.isArmed ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                                                fontStyle: Tokens.font.icon.small
                                            }
                                            StyledText {
                                                text: card.isArmed ? Tr.tr("Armed") : Tr.tr("Boot Once")
                                                font: Tokens.font.label.medium
                                                color: card.isArmed ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                                            }
                                        }

                                        TapHandler {
                                            enabled: !root.switching
                                            onTapped: root.armTarget(card.modelData)
                                        }
                                    }

                                    Rectangle {
                                        visible: !card.modelData.canSwitch
                                        Layout.preferredHeight: 28
                                        Layout.preferredWidth: activeLbl.implicitWidth + 22
                                        Layout.minimumWidth: activeLbl.implicitWidth + 22
                                        radius: 14
                                        color: Colours.palette.m3surfaceContainerHighest

                                        StyledText {
                                            id: activeLbl

                                            anchors.centerIn: parent
                                            text: Tr.tr("Running Now")
                                            font: Tokens.font.label.small
                                            color: Colours.palette.m3onSurfaceVariant
                                        }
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

                                cursorShape: Qt.PointingHandCursor
                            }
                        }
                    }
                }
            }
        }

        // Bottom confirmation bar (100% opaque)
        Rectangle {
            visible: root.armedTarget !== null
            Layout.fillWidth: true
            Layout.preferredHeight: 68
            radius: 16
            color: Colours.palette.m3primaryContainer
            border.width: 1
            border.color: Colours.palette.m3primary
            clip: true

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 14
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 38
                    Layout.minimumWidth: 38
                    Layout.preferredHeight: 38
                    radius: 19
                    color: Colours.palette.m3surfaceContainerHigh

                    MaterialIcon {
                        anchors.centerIn: parent
                        text: "restart_alt"
                        color: Colours.palette.m3primary
                        fontStyle: Tokens.font.icon.small
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 1

                    StyledText {
                        Layout.fillWidth: true
                        text: Tr.tr("Reboot into %1 once?").arg(root.armedTarget?.title ?? "")
                        font: Tokens.font.title.medium
                        color: Colours.palette.m3onPrimaryContainer
                        elide: Text.ElideRight
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: Tr.tr("One-shot UEFI boot · restarting returns to %1 automatically").arg(root.currentOs)
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onPrimaryContainer
                        elide: Text.ElideRight
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 84
                    Layout.minimumWidth: 84
                    Layout.preferredHeight: 38
                    radius: 19
                    color: Colours.palette.m3surfaceContainerHigh
                    border.width: 1
                    border.color: Colours.palette.m3outlineVariant

                    StyledText {
                        anchors.centerIn: parent
                        text: Tr.tr("Cancel")
                        font: Tokens.font.label.large
                        color: Colours.palette.m3onSurface
                    }

                    TapHandler {
                        enabled: !root.switching
                        onTapped: root.armedTarget = null
                    }

                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                    }
                }

                Rectangle {
                    Layout.preferredWidth: rebootRow.implicitWidth + 32
                    Layout.minimumWidth: rebootRow.implicitWidth + 32
                    Layout.preferredHeight: 38
                    radius: 19
                    color: Colours.palette.m3primary
                    opacity: root.switching ? 0.65 : 1

                    RowLayout {
                        id: rebootRow

                        anchors.centerIn: parent
                        spacing: 6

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

                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                    }
                }
            }
        }

        // Subtle hint bar when idle
        Rectangle {
            visible: root.armedTarget === null
            Layout.fillWidth: true
            Layout.preferredHeight: 44
            radius: 22
            color: Colours.palette.m3surfaceContainerLow
            border.width: 1
            border.color: Colours.palette.m3outlineVariant
            clip: true

            RowLayout {
                anchors.centerIn: parent
                spacing: 20

                HintChip { key: "↑↓←→"; label: Tr.tr("Navigate") }
                HintChip { key: "Enter"; label: Tr.tr("Boot once") }
                HintChip { key: "F5"; label: Tr.tr("Refresh") }
                HintChip { key: "Esc"; label: Tr.tr("Close") }
            }
        }
    }

    component IconActionBtn: Rectangle {
        id: iconBtn

        required property string icon

        signal clicked()

        Layout.preferredWidth: 40
        Layout.minimumWidth: 40
        Layout.preferredHeight: 40
        radius: 20
        color: iconHover.hovered ? Colours.palette.m3surfaceContainerHighest : Colours.palette.m3surfaceContainerHigh
        border.width: 1
        border.color: Colours.palette.m3outlineVariant

        MaterialIcon {
            anchors.centerIn: parent
            text: iconBtn.icon
            color: Colours.palette.m3onSurface
            fontStyle: Tokens.font.icon.small
        }

        TapHandler {
            onTapped: iconBtn.clicked()
        }

        HoverHandler {
            id: iconHover

            cursorShape: Qt.PointingHandCursor
        }
    }

    component BadgeChip: Rectangle {
        id: chip

        required property string label
        required property color bg
        required property color fg

        Layout.preferredHeight: 22
        Layout.preferredWidth: Math.min(130, chipText.implicitWidth + 16)
        Layout.maximumWidth: 130
        radius: 11
        color: chip.bg
        clip: true

        StyledText {
            id: chipText

            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
            text: chip.label
            font: Tokens.font.label.small
            color: chip.fg
            elide: Text.ElideRight
        }
    }

    component HintChip: RowLayout {
        id: hint

        required property string key
        required property string label

        spacing: 6

        Rectangle {
            Layout.preferredHeight: 22
            Layout.preferredWidth: keyText.implicitWidth + 12
            radius: 6
            color: Colours.palette.m3surfaceContainerHighest

            StyledText {
                id: keyText

                anchors.centerIn: parent
                text: hint.key
                font: Tokens.font.mono.small
                color: Colours.palette.m3onSurface
            }
        }

        StyledText {
            text: hint.label
            font: Tokens.font.body.small
            color: Colours.palette.m3onSurfaceVariant
        }
    }
}
