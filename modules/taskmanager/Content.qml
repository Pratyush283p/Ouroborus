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

    property var processes: []
    property int selectedPid: -1
    property int selectedStartTime: -1
    property var selectedTargets: []
    property string sortKey: "cpu"
    property bool descending: true
    property string statusText: Tr.tr("Select an app to end its task")
    property string stopOutput: ""
    property bool active
    readonly property var sortedProcesses: {
        const rows = [...appProcesses];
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
                    name: app.name, cpu: 0, memory: 0, gpu: 0, hasGpu: false,
                    disk_rate: 0, network: 0, targetsByPid: Object.create(null)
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
                name: group.name, pid: target.pid, start_time: target.start_time,
                targets, cpu: group.cpu, memory: group.memory,
                gpu: group.hasGpu ? group.gpu : null,
                disk_rate: group.disk_rate, network: group.network
            };
        });
    }
    readonly property real processCpu: appProcesses.reduce((total, process) => total + Number(process.cpu ?? 0), 0)

    signal closeRequested()

    function normalizeAppKey(raw: string): string {
        return String(raw ?? "").toLowerCase().replace(/(\.desktop|\.bin|-bin|\.exe)$/i, "").replace(/[^a-z0-9]+/g, "");
    }

    function canonicalApp(rawClass: string, fallbackTitle: string, owner: var): var {
        const cls = String(rawClass ?? "").trim();
        const entry = cls ? DesktopEntries.heuristicLookup(cls) : null;
        if (entry) {
            const label = entry.name || cls;
            return { name: label, key: normalizeAppKey(entry.id || label) };
        }
        const unit = String(owner?.app_unit ?? "").trim();
        if (unit) {
            const cleanUnit = unit.replace(/^app-(?:[^-]+-)?/, "").replace(/(?:[@-][0-9a-f]+)?(?:\.scope|\.service)$/, "");
            const label = cls || owner?.name || cleanUnit || fallbackTitle || Tr.tr("App");
            return { name: label, key: normalizeAppKey(cls || cleanUnit || unit) };
        }
        const exe = String(owner?.exe ?? "").trim();
        const label = cls || exe || fallbackTitle || Tr.tr("App");
        return { name: label, key: normalizeAppKey(cls || exe || fallbackTitle || Tr.tr("App")) };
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
        statusText = Tr.tr("Stopping task…");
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

    color: Colours.tPalette.m3surfaceContainer
    radius: Tokens.rounding.large
    implicitWidth: Math.min(1080, Math.max(760, parent ? parent.width - 48 : 900))
    implicitHeight: 620
    focus: active

    Keys.onEscapePressed: event => {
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
            root.statusText = message || (exitCode === 0 ? Tr.tr("Task stopped") : Tr.tr("Could not stop task"));
            root.selectedPid = -1;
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
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            Layout.rightMargin: 48
            spacing: Tokens.spacing.medium

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall

                StyledText {
                    text: Tr.tr("Task Manager")
                    font: Tokens.font.title.large
                    color: Colours.palette.m3onSurface
                }
                StyledText {
                    text: root.statusText
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                    elide: Text.ElideRight
                }
            }

            SummaryCard {
                title: Tr.tr("App CPU")
                value: `${root.processCpu.toFixed(0)}%`
                detail: Tr.tr("visible processes")
                accent: Colours.palette.m3primary
            }
            SummaryCard {
                title: Tr.tr("Processes")
                value: String(root.appProcesses.length)
                detail: Tr.tr("running")
                accent: Colours.palette.m3secondary
            }

            ButtonBase {
                implicitWidth: 86
                implicitHeight: 38
                onClicked: root.refresh()

                StyledText { anchors.centerIn: parent; text: Tr.tr("Refresh"); font: Tokens.font.body.small; color: Colours.palette.m3onSurface }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            StyledText {
                Layout.fillWidth: true
                text: Tr.tr("Apps and processes")
                font: Tokens.font.title.medium
                color: Colours.palette.m3onSurface
            }
            StyledText {
                text: Tr.tr("Updates every 2 seconds")
                font: Tokens.font.body.small
                color: Colours.palette.m3onSurfaceVariant
            }
            ButtonBase {
                implicitWidth: 104
                implicitHeight: 38
                enabled: root.selectedPid > 1 && !stopProc.running
                onClicked: root.endSelectedTask()

                StyledText { anchors.centerIn: parent; text: Tr.tr("End task"); font: Tokens.font.body.small; color: parent.enabled ? Colours.palette.m3onSurface : Colours.palette.m3onSurfaceVariant }
            }
        }

        StyledRect {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: Colours.tPalette.m3surface
            radius: Tokens.rounding.medium
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Tokens.padding.small
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall

                    Header { title: Tr.tr("App"); key: "name"; widthValue: 190 }
                    Header { title: "% CPU"; key: "cpu"; widthValue: 82 }
                    Header { title: "% RAM"; key: "memory"; widthValue: 82 }
                    Header { title: "% GPU"; key: "gpu"; widthValue: 82 }
                    Header { title: Tr.tr("Disk I/O"); key: "disk_rate"; widthValue: 140 }
                    Header { title: Tr.tr("Network"); key: "network"; fill: true }
                }

                StyledListView {
                    id: processList

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: root.sortedProcesses
                    spacing: 2

                    delegate: Item {
                        id: row

                        required property var modelData
                        readonly property bool selected: root.selectedPid === modelData.pid && root.selectedStartTime === modelData.start_time

                        width: processList.width
                        height: 38

                        StyledRect {
                            anchors.fill: parent
                            radius: Tokens.rounding.small
                            color: row.selected ? Colours.palette.m3secondaryContainer : hover.hovered ? Colours.tPalette.m3surfaceContainerHigh : "transparent"
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Tokens.padding.small
                            anchors.rightMargin: Tokens.padding.small
                            spacing: Tokens.spacing.extraSmall

                            Cell { text: row.modelData.name; widthValue: 190; strong: true }
                            Cell { text: `${Number(row.modelData.cpu).toFixed(1)}%`; widthValue: 82 }
                            Cell { text: `${Number(row.modelData.memory).toFixed(1)}%`; widthValue: 82 }
                            Cell { text: row.modelData.gpu == null ? "—" : `${Number(row.modelData.gpu).toFixed(1)}%`; widthValue: 82 }
                            Cell { text: root.formatRate(Number(row.modelData.disk_rate ?? 0)); widthValue: 140 }
                            Cell { text: root.formatRate(Number(row.modelData.network ?? 0)); fill: true }
                        }

                        TapHandler {
                            onTapped: {
                                root.selectedPid = row.modelData.pid;
                                root.selectedStartTime = row.modelData.start_time;
                                root.selectedTargets = row.modelData.targets;
                            }
                        }
                        HoverHandler { id: hover }
                    }
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            text: Tr.tr("End task stops the app’s user service when available, otherwise it stops the process and its children. System tasks are left alone.")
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
        implicitWidth: 42
        implicitHeight: 38
        onClicked: root.closeRequested()

        MaterialIcon { anchors.centerIn: parent; text: "close"; color: Colours.palette.m3onSurface; fontStyle: Tokens.font.icon.small }
    }

    component SummaryCard: StyledRect {
        required property string title
        required property string value
        required property string detail
        required property color accent

        Layout.preferredWidth: 132
        Layout.preferredHeight: 66
        radius: Tokens.rounding.medium
        color: Colours.tPalette.m3surface

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Tokens.padding.small
            spacing: 1

            StyledText { text: parent.parent.title; font: Tokens.font.label.small; color: parent.parent.accent }
            StyledText { text: parent.parent.value; font: Tokens.font.title.medium; color: Colours.palette.m3onSurface }
            StyledText { text: parent.parent.detail; font: Tokens.font.label.small; color: Colours.palette.m3onSurfaceVariant; elide: Text.ElideRight }
        }
    }

    component Header: ButtonBase {
        required property string title
        required property string key
        property bool fill
        property real widthValue

        Layout.preferredWidth: fill ? 0 : widthValue
        Layout.fillWidth: fill
        implicitWidth: fill ? 0 : widthValue
        implicitHeight: 34
        type: ButtonBase.Text
        onClicked: root.setSort(key)

        StyledText {
            anchors.fill: parent
            anchors.leftMargin: Tokens.padding.extraSmall
            verticalAlignment: Text.AlignVCenter
            text: `${parent.title}${root.sortKey === parent.key ? (root.descending ? " ↓" : " ↑") : ""}`
            font: Tokens.font.body.builders.small.weight(Font.Medium).build()
            color: root.sortKey === parent.key ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
            elide: Text.ElideRight
        }
    }

    component Cell: Item {
        required property string text
        property bool fill
        property bool strong
        property real widthValue

        Layout.preferredWidth: fill ? 0 : widthValue
        Layout.fillWidth: fill
        implicitHeight: 36

        StyledText {
            anchors.fill: parent
            anchors.leftMargin: Tokens.padding.extraSmall
            verticalAlignment: Text.AlignVCenter
            text: parent.text
            font: parent.strong ? Tokens.font.body.builders.small.weight(Font.Medium).build() : Tokens.font.body.small
            color: Colours.palette.m3onSurface
            elide: Text.ElideRight
        }
    }
}
