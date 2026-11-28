pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.components.filedialog
import qs.services
import qs.utils
import qs.modules.nexus.common

ConnectedRect {
    id: root

    property string currentTheme: "Adwaita"
    property string currentSize: "24"
    property list<string> availableThemes: []

    readonly property string scriptPath: Quickshell.shellPath("assets/manage-cursor.sh")

    function refresh(): void {
        getProc.running = true;
        listProc.running = true;
    }

    function applyCursor(theme: string, size: string): void {
        setProc.command = [root.scriptPath, "set", theme, size];
        setProc.targetTheme = theme;
        setProc.targetSize = size;
        setProc.running = true;
    }

    function resetCursor(): void {
        applyCursor("Adwaita", "24");
        Toaster.toast(Tr.tr("Cursor reset"), Tr.tr("Default cursor theme restored"), "settings_backup_restore", Toast.Info);
    }

    Component.onCompleted: refresh()

    Process {
        id: getProc

        command: [root.scriptPath, "get"]
        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("THEME:"))
                    root.currentTheme = line.slice(6).trim();
                else if (line.startsWith("SIZE:"))
                    root.currentSize = line.slice(5).trim();
            }
        }
    }

    Process {
        id: listProc

        property list<string> items: []

        command: [root.scriptPath, "list"]
        onStarted: items = []
        stdout: SplitParser {
            onRead: line => {
                const trimmed = line.trim();
                if (trimmed.length > 0 && !listProc.items.includes(trimmed))
                    listProc.items = [...listProc.items, trimmed];
            }
        }
        onExited: (code, status) => {
            if (code === 0 && listProc.items.length > 0)
                root.availableThemes = listProc.items;
        }
    }

    Process {
        id: setProc

        property string targetTheme
        property string targetSize

        onExited: (code, status) => {
            if (code === 0) {
                root.currentTheme = setProc.targetTheme;
                root.currentSize = setProc.targetSize;
                Toaster.toast(Tr.tr("Cursor updated"), `${root.currentTheme} (${root.currentSize}px)`, "mouse", Toast.Success);
            } else {
                Toaster.toast(Tr.tr("Failed to set cursor"), setProc.targetTheme, "error", Toast.Error);
            }
        }
    }

    Process {
        id: installProc

        property string sourcePath
        property string installedTheme

        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("INSTALLED:"))
                    installProc.installedTheme = line.slice(10).trim();
            }
        }

        onExited: (code, status) => {
            if (code === 0 && installProc.installedTheme) {
                root.currentTheme = installProc.installedTheme;
                root.refresh();
                Toaster.toast(Tr.tr("Cursor theme installed"), installProc.installedTheme, "mouse", Toast.Success);
            } else {
                Toaster.toast(Tr.tr("Failed to install cursor"), Paths.shortenHome(installProc.sourcePath), "error", Toast.Error);
            }
        }
    }

    FileDialog {
        id: fileDialog

        title: Tr.tr("Choose a cursor theme archive or directory")
        filterLabel: Tr.tr("Cursor archives (*.tar.gz, *.tar.xz, *.zip)")
        filters: ["*.tar.gz", "*.tar.xz", "*.zip", "*.tar.bz2", "*.tgz", "*"]
        onAccepted: path => {
            installProc.sourcePath = path;
            installProc.installedTheme = "";
            installProc.command = [root.scriptPath, "install", path];
            installProc.running = true;
            Toaster.toast(Tr.tr("Installing cursor..."), Paths.shortenHome(path), "hourglass_empty", Toast.Info);
        }
    }

    searchLabel: Tr.tr("Cursor theme")
    Layout.fillWidth: true
    implicitHeight: rowLayout.implicitHeight + rowLayout.anchors.margins * 2

    RowLayout {
        id: rowLayout

        anchors.fill: parent
        anchors.margins: Tokens.padding.medium
        anchors.leftMargin: Tokens.padding.largeIncreased
        anchors.rightMargin: Tokens.padding.largeIncreased
        spacing: Tokens.spacing.medium

        ClipRect {
            implicitWidth: Tokens.padding.extraExtraLarge
            implicitHeight: Tokens.padding.extraExtraLarge
            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainerHigh

            MaterialIcon {
                anchors.centerIn: parent
                text: "mouse"
                color: Colours.palette.m3primary
                fontStyle: Tokens.font.icon.builders.large.scale(1.2).build()
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                text: Tr.tr("Cursor theme")
                font: Tokens.font.body.small
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                text: Tr.tr("Current: %1 (%2px)").arg(root.currentTheme).arg(root.currentSize)
                color: Colours.palette.m3outline
                font: Tokens.font.label.small
                elide: Text.ElideRight
            }
        }

        // Theme picker dropdown
        IconButton {
            id: themeMenuButton

            Layout.alignment: Qt.AlignVCenter
            type: IconButton.Tonal
            icon: "palette"
            onClicked: themeMenu.expanded = !themeMenu.expanded

            Menu {
                id: themeMenu

                attachTo: themeMenuButton
                items: root.availableThemes.map(t => menuItemComp.createObject(root, {
                    text: t,
                    icon: t === root.currentTheme ? "check" : "mouse",
                    value: t
                }))

                onExpandedChanged: {
                    if (expanded)
                        root.refresh();
                }

                onItemSelected: item => {
                    if (item && item.value)
                        root.applyCursor(item.value, root.currentSize);
                }
            }
        }

        // Size picker dropdown
        IconButton {
            id: sizeMenuButton

            Layout.alignment: Qt.AlignVCenter
            type: IconButton.Tonal
            icon: "format_size"
            onClicked: sizeMenu.expanded = !sizeMenu.expanded

            Menu {
                id: sizeMenu

                attachTo: sizeMenuButton
                items: ["16", "24", "28", "32", "36", "48"].map(s => menuItemComp.createObject(root, {
                    text: `${s}px`,
                    icon: s === root.currentSize ? "check" : "straighten",
                    value: s
                }))

                onItemSelected: item => {
                    if (item && item.value)
                        root.applyCursor(root.currentTheme, item.value);
                }
            }
        }

        // Reset button
        IconButton {
            Layout.alignment: Qt.AlignVCenter
            type: IconButton.Tonal
            icon: "settings_backup_restore"
            onClicked: root.resetCursor()
        }

        // Upload button
        IconButton {
            Layout.alignment: Qt.AlignVCenter
            type: IconButton.Filled
            icon: "upload"
            onClicked: fileDialog.open()
        }
    }

    Component {
        id: menuItemComp

        MenuItem {}
    }
}
