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

    property var processes: []
    property int selectedPid: -1
    property int selectedStartTime: -1
    property var selectedTargets: []
    property string sortKey: "cpu"
    property bool descending: true
    property string filterText: ""
    property string statusText: Tr.tr("Live view · updates every 2s")
    property string stopOutput: ""
    property bool active
    readonly property var appProcesses: {
        const byPid = Object.create(null);
        for (const process of processes)
            byPid[process.pid] = process;
        const appNames = Object.create(null);
        for (const window of Hypr.toplevels.values) {
            const info = window.lastIpcObject ?? {};
            const pid = Number(info.pid ?? -1);
            if (pid > 1) {
                const rawClass = info.class || info.initialClass || "";
                const fallback = info.title || window.title || "";
                const meta = canonicalApp(rawClass, fallback, byPid[pid]);
                if (!appNames[pid] || rawClass)
                    appNames[pid] = meta;
            }
        }
        const groups = Object.create(null);
        for (const process of processes) {
            let pid = process.pid;
            let app = null;
            let windowPid = -1;
            for (let depth = 0; pid > 1 && depth < 32; depth++) {
                if (appNames[pid]) {
                    app = appNames[pid];
                    windowPid = pid;
                    break;
                }
                pid = byPid[pid]?.ppid ?? 0;
            }
            if (!app)
                continue;
            const normKey = app.key;
            let group = groups[normKey];
            if (!group) {
                group = groups[normKey] = {
                    name: app.name,
                    icon: app.icon,
                    cpu: 0,
                    memory: 0,
                    gpu: 0,
                    hasGpu: false,
                    disk_rate: 0,
                    network: 0,
                    targetsByPid: Object.create(null)
                };
            }
            group.cpu += Number(process.cpu ?? 0);
            group.memory += Number(process.memory ?? 0);
            group.disk_rate += Number(process.disk_rate ?? 0);
            group.network += Number(process.network ?? 0);
            if (process.gpu != null) {
                group.gpu += Number(process.gpu);
                group.hasGpu = true;
            }
            const owner = byPid[windowPid];
            if (owner)
                group.targetsByPid[windowPid] = { pid: windowPid, start_time: owner.start_time };
        }
        return Object.values(groups).map(group => {
            const targets = Object.values(group.targetsByPid);
            const target = targets[0] ?? { pid: -1, start_time: -1 };
            return {
                name: group.name,
                icon: group.icon,
                pid: target.pid,
                start_time: target.start_time,
                targets,
                cpu: group.cpu,
                memory: group.memory,
                gpu: group.hasGpu ? group.gpu : null,
                disk_rate: group.disk_rate,
                network: group.network
            };
        });
    }
    readonly property var sortedProcesses: {
        const needle = filterText.trim().toLowerCase();
        const rows = needle
            ? appProcesses.filter(p => String(p.name ?? "").toLowerCase().includes(needle))
            : [...appProcesses];
        const key = sortKey;
        const direction = descending ? -1 : 1;
        rows.sort((a, b) => {
            const av = a[key] ?? 0;
            const bv = b[key] ?? 0;
            const comparison = typeof av === "number" && typeof bv === "number"
                ? av - bv : String(av).localeCompare(String(bv));
            return comparison * direction || a.pid - b.pid;
        });
        return rows;
    }
    readonly property var selectedRow: appProcesses.find(p => p.pid === selectedPid && p.start_time === selectedStartTime) ?? null
    readonly property real processCpu: appProcesses.reduce((total, process) => total + Number(process.cpu ?? 0), 0)
    readonly property real processRam: appProcesses.reduce((total, process) => total + Number(process.memory ?? 0), 0)
    readonly property real processGpu: appProcesses.reduce((total, process) => total + Number(process.gpu ?? 0), 0)

    signal closeRequested()

    function normalizeAppKey(raw: string): string {
        return String(raw ?? "").toLowerCase().replace(/(\.desktop|\.bin|-bin|\.exe)$/i, "").replace(/[^a-z0-9]+/g, "");
    }

    function canonicalApp(rawClass: string, fallbackTitle: string, owner: var): var {
        const cls = String(rawClass ?? "").trim();
        const entry = cls ? DesktopEntries.heuristicLookup(cls) : null;
        if (entry) {
            const label = entry.name || cls;
            return {
                name: label,
                icon: entry.icon || cls,
                key: normalizeAppKey(entry.id || label)
            };
        }
        const unit = String(owner?.app_unit ?? "").trim();
        if (unit) {
            const cleanUnit = unit.replace(/^app-(?:[^-]+-)?/, "").replace(/(?:[@-][0-9a-f]+)?(?:\.scope|\.service)$/, "");
            const label = cls || owner?.name || cleanUnit || fallbackTitle || Tr.tr("App");
            return {
                name: label,
                icon: cls || cleanUnit || "",
                key: normalizeAppKey(cls || cleanUnit || unit)
            };
        }
        const exe = String(owner?.exe ?? "").trim();
        const label = cls || exe || fallbackTitle || Tr.tr("App");
        return {
            name: label,
            icon: cls || exe || "",
            key: normalizeAppKey(cls || exe || fallbackTitle || Tr.tr("App"))
        };
    }

    function setSort(key: string): void {
        if (sortKey === key)
            descending = !descending;
        else {
            sortKey = key;
            descending = key !== "name" && key !== "command";
        }
    }

    function refresh(): void {
        if (!monitorProc.running)
            monitorProc.running = true;
    }

    function endSelectedTask(): void {
        if (selectedPid <= 1 || stopProc.running)
            return;
        statusText = Tr.tr("Stopping %1…").arg(selectedRow?.name ?? Tr.tr("task"));
        stopOutput = "";
        stopProc.command = ["python3", Quickshell.shellPath("scripts/caelestia-process-monitor.py"), "--stop-many", JSON.stringify(selectedTargets)];
        stopProc.running = true;
    }

    function formatRate(value: real): string {
        if (value >= 1024 * 1024)
            return `${(value / (1024 * 1024)).toFixed(1)} MiB/s`;
        if (value >= 1024)
            return `${(value / 1024).toFixed(1)} KiB/s`;
        return `${Math.round(value)} B/s`;
    }

    function heatColor(pct: real, baseColor: color): color {
        if (pct >= 70)
            return Colours.palette.m3error;
        if (pct >= 35)
            return Colours.palette.m3tertiary;
        return baseColor;
    }

    color: Colours.palette.m3surfaceContainer
    clip: true
    focus: active

    Keys.onEscapePressed: event => {
        if (filterInput.text !== "")
            filterInput.text = "";
        else
            root.closeRequested();
        event.accepted = true;
    }

    onActiveChanged: {
        if (active) {
            Hypr.refreshToplevels();
            refresh();
        } else {
            monitorProc.running = false;
            retry.stop();
        }
    }

    Process {
        id: monitorProc

        command: ["python3", Quickshell.shellPath("scripts/caelestia-process-monitor.py")]
        stdout: SplitParser {
            onRead: line => {
                try {
                    root.processes = JSON.parse(line);
                    if (root.selectedPid > 1 && !root.processes.some(p => p.pid === root.selectedPid && p.start_time === root.selectedStartTime)) {
                        root.selectedPid = -1;
                        root.selectedTargets = [];
                    }
                } catch (error) {
                    console.warn("Task manager received invalid process data", error);
                }
            }
        }
        onExited: exitCode => {
            if (root.active && exitCode !== 0)
                retry.restart();
        }
    }

    Process {
        id: stopProc

        stdout: SplitParser {
            onRead: line => root.stopOutput += `${line}\n`
        }
        stderr: SplitParser {
            onRead: line => root.stopOutput += `${line}\n`
        }
        onExited: exitCode => {
            const message = root.stopOutput.trim();
            root.statusText = message || (exitCode === 0 ? Tr.tr("Task stopped cleanly") : Tr.tr("Could not stop task"));
            root.selectedPid = -1;
            root.selectedTargets = [];
            Qt.callLater(root.refresh);
        }
    }

    Timer {
        id: retry

        interval: 1500
        onTriggered: root.refresh()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 14

        // Header bar
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 44
                Layout.minimumWidth: 44
                Layout.preferredHeight: 44
                radius: 12
                color: Colours.palette.m3primaryContainer

                MaterialIcon {
                    anchors.centerIn: parent
                    text: "monitor_heart"
                    color: Colours.palette.m3onPrimaryContainer
                    fontStyle: Tokens.font.icon.medium
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 2

                StyledText {
                    Layout.fillWidth: true
                    text: Tr.tr("Task Manager")
                    font: Tokens.font.headline.small
                    color: Colours.palette.m3onSurface
                    elide: Text.ElideRight
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        width: 7
                        height: 7
                        radius: 4
                        color: monitorProc.running ? Colours.palette.m3primary : Colours.palette.m3outline
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: root.statusText
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSurfaceVariant
                        elide: Text.ElideRight
                    }
                }
            }

            KpiPill {
                icon: "memory"
                label: Tr.tr("CPU")
                value: `${root.processCpu.toFixed(0)}%`
                ratio: Math.min(1, root.processCpu / 100)
                accent: root.heatColor(root.processCpu, Colours.palette.m3primary)
            }

            KpiPill {
                icon: "storage"
                label: Tr.tr("RAM")
                value: `${root.processRam.toFixed(0)}%`
                ratio: Math.min(1, root.processRam / 100)
                accent: root.heatColor(root.processRam, Colours.palette.m3secondary)
            }

            KpiPill {
                icon: "apps"
                label: Tr.tr("Apps")
                value: String(root.appProcesses.length)
                ratio: Math.min(1, root.appProcesses.length / 16)
                accent: Colours.palette.m3tertiary
            }

            IconActionBtn {
                icon: "refresh"
                onClicked: root.refresh()
            }

            IconActionBtn {
                icon: "close"
                onClicked: root.closeRequested()
            }
        }

        // Filter & GPU bar
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredHeight: 40
                radius: 20
                color: Colours.palette.m3surfaceContainerLow
                border.width: filterInput.activeFocus ? 1.5 : 1
                border.color: filterInput.activeFocus ? Colours.palette.m3primary : Colours.palette.m3outlineVariant
                clip: true

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 8
                    spacing: 8

                    MaterialIcon {
                        text: "search"
                        color: filterInput.activeFocus ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                        fontStyle: Tokens.font.icon.small
                    }

                    TextInput {
                        id: filterInput

                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        verticalAlignment: TextInput.AlignVCenter
                        color: Colours.palette.m3onSurface
                        font.family: Tokens.font.body.medium.family
                        font.pixelSize: Tokens.font.body.medium.pixelSize
                        selectionColor: Colours.palette.m3primaryContainer
                        selectedTextColor: Colours.palette.m3onPrimaryContainer
                        clip: true
                        onTextChanged: root.filterText = text

                        StyledText {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: Tr.tr("Filter running apps…")
                            font: Tokens.font.body.medium
                            color: Colours.palette.m3onSurfaceVariant
                            visible: !filterInput.text && !filterInput.activeFocus
                            elide: Text.ElideRight
                        }
                    }

                    ButtonBase {
                        visible: filterInput.text !== ""
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        implicitWidth: 26
                        implicitHeight: 26
                        type: ButtonBase.Text
                        onClicked: filterInput.text = ""

                        MaterialIcon {
                            anchors.centerIn: parent
                            text: "close"
                            color: Colours.palette.m3onSurfaceVariant
                            fontStyle: Tokens.font.icon.small
                        }
                    }
                }
            }

            Rectangle {
                Layout.preferredHeight: 40
                Layout.preferredWidth: gpuBadgeRow.implicitWidth + 28
                Layout.minimumWidth: gpuBadgeRow.implicitWidth + 28
                radius: 20
                color: Colours.palette.m3surfaceContainerLow
                border.width: 1
                border.color: Colours.palette.m3outlineVariant
                clip: true

                RowLayout {
                    id: gpuBadgeRow

                    anchors.centerIn: parent
                    spacing: 6

                    MaterialIcon {
                        text: "sports_esports"
                        color: root.heatColor(root.processGpu, Colours.palette.m3tertiary)
                        fontStyle: Tokens.font.icon.small
                    }
                    StyledText {
                        text: Tr.tr("GPU %1%").arg(root.processGpu.toFixed(0))
                        font: Tokens.font.label.medium
                        color: Colours.palette.m3onSurface
                    }
                }
            }
        }

        // Process table card (100% opaque)
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            color: Colours.palette.m3surfaceContainerLow
            radius: 16
            border.width: 1
            border.color: Colours.palette.m3outlineVariant
            clip: true

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Table header
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    color: Colours.palette.m3surfaceContainerHigh
                    clip: true

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        spacing: 8

                        Header { title: Tr.tr("Application"); key: "name"; fill: true }
                        Header { title: Tr.tr("CPU"); key: "cpu"; widthValue: 104; alignRight: true }
                        Header { title: Tr.tr("Memory"); key: "memory"; widthValue: 104; alignRight: true }
                        Header { title: Tr.tr("GPU"); key: "gpu"; widthValue: 96; alignRight: true }
                        Header { title: Tr.tr("Disk I/O"); key: "disk_rate"; widthValue: 96; alignRight: true }
                        Header { title: Tr.tr("Network"); key: "network"; widthValue: 96; alignRight: true }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Colours.palette.m3outlineVariant
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    StyledListView {
                        id: processList

                        anchors.fill: parent
                        topMargin: 6
                        bottomMargin: 6
                        leftMargin: 8
                        rightMargin: 8
                        clip: true
                        model: root.sortedProcesses
                        spacing: 3

                        delegate: Item {
                            id: row

                            required property var modelData
                            readonly property bool selected: root.selectedPid === modelData.pid && root.selectedStartTime === modelData.start_time
                            readonly property real cpuVal: Number(modelData.cpu ?? 0)
                            readonly property real ramVal: Number(modelData.memory ?? 0)
                            readonly property bool hasGpu: modelData.gpu != null
                            readonly property real gpuVal: hasGpu ? Number(modelData.gpu) : 0
                            readonly property string iconSource: modelData.icon ? Quickshell.iconPath(modelData.icon, "application-x-executable") : ""

                            width: Math.max(0, processList.width - 16)
                            height: 50
                            clip: true

                            Rectangle {
                                anchors.fill: parent
                                radius: 10
                                color: row.selected
                                    ? Colours.palette.m3secondaryContainer
                                    : hover.hovered
                                        ? Colours.palette.m3surfaceContainerHigh
                                        : "transparent"
                                border.width: row.selected ? 1 : 0
                                border.color: Colours.palette.m3primary
                            }

                            Rectangle {
                                visible: row.selected
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: 3
                                width: 3
                                height: 24
                                radius: 2
                                color: Colours.palette.m3primary
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 120
                                    spacing: 10

                                    Rectangle {
                                        Layout.preferredWidth: 32
                                        Layout.minimumWidth: 32
                                        Layout.preferredHeight: 32
                                        radius: 8
                                        color: row.selected ? Colours.palette.m3surfaceContainerLow : Colours.palette.m3surfaceContainerHighest

                                        Image {
                                            anchors.centerIn: parent
                                            width: 22
                                            height: 22
                                            source: row.iconSource
                                            sourceSize: Qt.size(44, 44)
                                            fillMode: Image.PreserveAspectFit
                                            asynchronous: true
                                            mipmap: true
                                            visible: status === Image.Ready
                                        }

                                        MaterialIcon {
                                            anchors.centerIn: parent
                                            visible: !row.iconSource
                                            text: "apps"
                                            color: Colours.palette.m3onSurfaceVariant
                                            fontStyle: Tokens.font.icon.small
                                        }
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.minimumWidth: 0
                                        spacing: 1

                                        StyledText {
                                            Layout.fillWidth: true
                                            text: row.modelData.name
                                            font: Tokens.font.body.builders.medium.weight(row.selected ? Font.DemiBold : Font.Medium).build()
                                            color: row.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                                            elide: Text.ElideRight
                                        }

                                        StyledText {
                                            Layout.fillWidth: true
                                            text: row.modelData.targets.length > 1
                                                ? Tr.tr("%1 windows · PID %2").arg(row.modelData.targets.length).arg(row.modelData.pid)
                                                : Tr.tr("PID %1").arg(row.modelData.pid)
                                            font: Tokens.font.mono.small
                                            color: row.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                                            elide: Text.ElideRight
                                        }
                                    }
                                }

                                MeterCell {
                                    widthValue: 104
                                    valueText: `${row.cpuVal.toFixed(1)}%`
                                    ratio: Math.min(1, row.cpuVal / 100)
                                    barColor: root.heatColor(row.cpuVal, Colours.palette.m3primary)
                                    selected: row.selected
                                }

                                MeterCell {
                                    widthValue: 104
                                    valueText: `${row.ramVal.toFixed(1)}%`
                                    ratio: Math.min(1, row.ramVal / 100)
                                    barColor: root.heatColor(row.ramVal, Colours.palette.m3secondary)
                                    selected: row.selected
                                }

                                MeterCell {
                                    widthValue: 96
                                    valueText: row.hasGpu ? `${row.gpuVal.toFixed(1)}%` : "—"
                                    ratio: row.hasGpu ? Math.min(1, row.gpuVal / 100) : 0
                                    barColor: root.heatColor(row.gpuVal, Colours.palette.m3tertiary)
                                    selected: row.selected
                                    dim: !row.hasGpu
                                }

                                RateCell {
                                    widthValue: 96
                                    valueText: root.formatRate(Number(row.modelData.disk_rate ?? 0))
                                    active: Number(row.modelData.disk_rate ?? 0) > 1024
                                    selected: row.selected
                                }

                                RateCell {
                                    widthValue: 96
                                    valueText: root.formatRate(Number(row.modelData.network ?? 0))
                                    active: Number(row.modelData.network ?? 0) > 1024
                                    selected: row.selected
                                }
                            }

                            TapHandler {
                                onTapped: {
                                    root.selectedPid = row.modelData.pid;
                                    root.selectedStartTime = row.modelData.start_time;
                                    root.selectedTargets = row.modelData.targets;
                                }
                            }

                            HoverHandler {
                                id: hover
                            }
                        }
                    }

                    // Empty state centered inside list area
                    ColumnLayout {
                        visible: root.sortedProcesses.length === 0
                        anchors.centerIn: parent
                        spacing: 8

                        MaterialIcon {
                            Layout.alignment: Qt.AlignHCenter
                            text: root.filterText ? "search_off" : "hourglass_empty"
                            color: Colours.palette.m3outline
                            fontStyle: Tokens.font.icon.large
                        }
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: root.filterText
                                ? Tr.tr("No apps match \"%1\"").arg(root.filterText)
                                : Tr.tr("Loading running applications…")
                            font: Tokens.font.body.medium
                            color: Colours.palette.m3onSurfaceVariant
                        }
                    }
                }
            }
        }

        // Bottom action dock (100% opaque)
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 60
            radius: 16
            color: root.selectedRow ? Colours.palette.m3errorContainer : Colours.palette.m3surfaceContainerLow
            border.width: 1
            border.color: root.selectedRow ? Colours.palette.m3error : Colours.palette.m3outlineVariant
            clip: true

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 10
                spacing: 12

                MaterialIcon {
                    text: root.selectedRow ? "warning" : "info"
                    color: root.selectedRow ? Colours.palette.m3onErrorContainer : Colours.palette.m3onSurfaceVariant
                    fontStyle: Tokens.font.icon.small
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 1

                    StyledText {
                        Layout.fillWidth: true
                        text: root.selectedRow
                            ? root.selectedRow.name
                            : Tr.tr("Select an app to inspect or end its task")
                        font: Tokens.font.body.builders.medium.weight(root.selectedRow ? Font.DemiBold : Font.Normal).build()
                        color: root.selectedRow ? Colours.palette.m3onErrorContainer : Colours.palette.m3onSurface
                        elide: Text.ElideRight
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: root.selectedRow
                            ? Tr.tr("CPU %1%  ·  RAM %2%  ·  Stops user service when available").arg(Number(root.selectedRow.cpu).toFixed(1)).arg(Number(root.selectedRow.memory).toFixed(1))
                            : Tr.tr("System daemons are protected and hidden from this list")
                        font: Tokens.font.body.small
                        color: root.selectedRow ? Colours.palette.m3onErrorContainer : Colours.palette.m3onSurfaceVariant
                        elide: Text.ElideRight
                    }
                }

                Rectangle {
                    id: endBtn

                    readonly property bool canEnd: root.selectedPid > 1 && !stopProc.running

                    Layout.preferredWidth: endRow.implicitWidth + 32
                    Layout.minimumWidth: endRow.implicitWidth + 32
                    Layout.preferredHeight: 40
                    radius: 20
                    color: canEnd ? Colours.palette.m3error : Colours.palette.m3surfaceContainerHighest

                    RowLayout {
                        id: endRow

                        anchors.centerIn: parent
                        spacing: 6

                        MaterialIcon {
                            text: "stop_circle"
                            color: endBtn.canEnd ? Colours.palette.m3onError : Colours.palette.m3onSurfaceVariant
                            fontStyle: Tokens.font.icon.small
                        }
                        StyledText {
                            text: stopProc.running ? Tr.tr("Stopping…") : Tr.tr("End Task")
                            font: Tokens.font.label.large
                            color: endBtn.canEnd ? Colours.palette.m3onError : Colours.palette.m3onSurfaceVariant
                        }
                    }

                    TapHandler {
                        enabled: endBtn.canEnd
                        onTapped: root.endSelectedTask()
                    }

                    HoverHandler {
                        cursorShape: endBtn.canEnd ? Qt.PointingHandCursor : Qt.ArrowCursor
                    }
                }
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

    component KpiPill: Rectangle {
        id: kpi

        required property string icon
        required property string label
        required property string value
        required property real ratio
        required property color accent

        Layout.preferredWidth: 108
        Layout.minimumWidth: 96
        Layout.preferredHeight: 48
        radius: 12
        color: Colours.palette.m3surfaceContainerLow
        border.width: 1
        border.color: Colours.palette.m3outlineVariant
        clip: true

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.topMargin: 6
            anchors.bottomMargin: 6
            spacing: 4

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                MaterialIcon {
                    text: kpi.icon
                    color: kpi.accent
                    fontStyle: Tokens.font.icon.small
                }
                StyledText {
                    text: kpi.label
                    font: Tokens.font.label.small
                    color: Colours.palette.m3onSurfaceVariant
                }
                Item {
                    Layout.fillWidth: true
                }
                StyledText {
                    text: kpi.value
                    font: Tokens.font.label.medium
                    color: Colours.palette.m3onSurface
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 4
                radius: 2
                color: Colours.palette.m3surfaceContainerHighest

                Rectangle {
                    width: parent.width * Math.max(0.04, Math.min(1, kpi.ratio))
                    height: parent.height
                    radius: 2
                    color: kpi.accent
                }
            }
        }
    }

    component Header: Item {
        id: hdr

        required property string title
        required property string key
        property bool fill
        property bool alignRight
        property real widthValue

        readonly property bool activeSort: root.sortKey === hdr.key

        Layout.preferredWidth: hdr.fill ? 0 : hdr.widthValue
        Layout.minimumWidth: hdr.fill ? 120 : hdr.widthValue
        Layout.fillWidth: hdr.fill
        Layout.fillHeight: true
        clip: true

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 4
            anchors.rightMargin: 4
            spacing: 2

            Item {
                Layout.fillWidth: hdr.alignRight
                visible: hdr.alignRight
            }

            StyledText {
                text: hdr.title
                font: Tokens.font.label.medium
                color: hdr.activeSort ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                elide: Text.ElideRight
            }

            MaterialIcon {
                visible: hdr.activeSort
                text: root.descending ? "arrow_downward" : "arrow_upward"
                color: Colours.palette.m3primary
                fontStyle: Tokens.font.icon.small
            }

            Item {
                Layout.fillWidth: !hdr.alignRight
                visible: !hdr.alignRight
            }
        }

        TapHandler {
            onTapped: root.setSort(hdr.key)
        }

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }
    }

    component MeterCell: Item {
        id: mCell

        required property real widthValue
        required property string valueText
        required property real ratio
        required property color barColor
        property bool selected
        property bool dim

        Layout.preferredWidth: mCell.widthValue
        Layout.minimumWidth: mCell.widthValue
        implicitHeight: 36
        clip: true

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 4
            anchors.topMargin: 5
            anchors.bottomMargin: 5
            spacing: 4

            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                text: mCell.valueText
                font: Tokens.font.mono.small
                color: mCell.dim
                    ? Colours.palette.m3onSurfaceVariant
                    : (mCell.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface)
                elide: Text.ElideRight
            }

            Rectangle {
                Layout.fillWidth: true
                height: 4
                radius: 2
                color: mCell.selected ? Colours.palette.m3surfaceContainerLow : Colours.palette.m3surfaceContainerHighest

                Rectangle {
                    visible: mCell.ratio > 0
                    width: parent.width * Math.min(1, Math.max(0.03, mCell.ratio))
                    height: parent.height
                    radius: 2
                    color: mCell.barColor
                }
            }
        }
    }

    component RateCell: Item {
        id: rCell

        required property real widthValue
        required property string valueText
        property bool active
        property bool selected

        Layout.preferredWidth: rCell.widthValue
        Layout.minimumWidth: rCell.widthValue
        implicitHeight: 36
        clip: true

        StyledText {
            anchors.fill: parent
            anchors.rightMargin: 4
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignRight
            text: rCell.valueText
            font: Tokens.font.mono.small
            color: rCell.selected
                ? Colours.palette.m3onSecondaryContainer
                : (rCell.active ? Colours.palette.m3onSurface : Colours.palette.m3onSurfaceVariant)
            elide: Text.ElideRight
        }
    }
}
