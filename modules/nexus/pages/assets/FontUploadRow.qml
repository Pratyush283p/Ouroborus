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

    readonly property string scriptPath: Quickshell.shellPath("assets/manage-font.sh")

    signal fontInstalled(family: string)

    function resetFonts(): void {
        GlobalConfig.appearance.font.body.family = "GoogleSansFlex";
        GlobalConfig.appearance.font.label.family = "GoogleSansFlex";
        GlobalConfig.appearance.font.title.family = "GoogleSansFlex";
        GlobalConfig.appearance.font.headline.family = "GoogleSansFlex";
        GlobalConfig.appearance.font.clock = "Rubik";
        GlobalConfig.appearance.font.workspaces = "Rubik";
        Toaster.toast(Tr.tr("Fonts reset"), Tr.tr("Default Google Sans Flex & Rubik restored"), "settings_backup_restore", Toast.Info);
    }

    Process {
        id: installProc

        property string sourcePath
        property string installedFamily

        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("INSTALLED:"))
                    installProc.installedFamily = line.slice(10).trim();
            }
        }

        onExited: (code, status) => {
            if (code === 0 && installProc.installedFamily) {
                const fam = installProc.installedFamily;
                GlobalConfig.appearance.font.body.family = fam;
                GlobalConfig.appearance.font.label.family = fam;
                GlobalConfig.appearance.font.title.family = fam;
                GlobalConfig.appearance.font.headline.family = fam;
                root.fontInstalled(fam);
                Toaster.toast(Tr.tr("Font installed and applied"), fam, "font_download", Toast.Success);
            } else {
                Toaster.toast(Tr.tr("Failed to install font"), Paths.shortenHome(installProc.sourcePath), "error", Toast.Error);
            }
        }
    }

    FileDialog {
        id: fileDialog

        title: Tr.tr("Choose a font file (.ttf, .otf, .woff2) or .zip archive")
        filterLabel: Tr.tr("Font files (*.ttf, *.otf, *.woff2, *.zip)")
        filters: ["*.ttf", "*.otf", "*.woff2", "*.woff", "*.zip", "*"]
        onAccepted: path => {
            installProc.sourcePath = path;
            installProc.installedFamily = "";
            installProc.command = [root.scriptPath, "install", path];
            installProc.running = true;
            Toaster.toast(Tr.tr("Installing font..."), Paths.shortenHome(path), "hourglass_empty", Toast.Info);
        }
    }

    searchLabel: Tr.tr("Upload custom font")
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
                text: "font_download"
                color: Colours.palette.m3primary
                fontStyle: Tokens.font.icon.builders.large.scale(1.2).build()
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                text: Tr.tr("Upload custom font")
                font: Tokens.font.body.small
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                text: Tr.tr("Install TrueType (.ttf), OpenType (.otf), or .zip archive")
                color: Colours.palette.m3outline
                font: Tokens.font.label.small
                elide: Text.ElideRight
            }
        }

        // Reset to default fonts
        IconButton {
            Layout.alignment: Qt.AlignVCenter
            type: IconButton.Tonal
            icon: "settings_backup_restore"
            onClicked: root.resetFonts()
        }

        // Upload font button
        IconButton {
            Layout.alignment: Qt.AlignVCenter
            type: IconButton.Filled
            icon: "upload"
            onClicked: fileDialog.open()
        }
    }
}
