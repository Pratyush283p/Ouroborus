import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services
import qs.utils
import qs.modules.nexus.common
import qs.modules.nexus.pages.assets

// NOTE(fork): lets the shell's own images be changed from the settings instead of by
// editing the files (or the config) by hand.
PageBase {
    id: root

    title: Tr.tr("Shell assets")

    property list<string> fontSuggestions: ["GoogleSansFlex", "Rubik", "Adwaita Sans", "Cantarell", "Inter", "Roboto", "Ubuntu", "JetBrains Mono NF", "CaskaydiaCove NF"]

    readonly property string fontScript: Quickshell.shellPath("assets/manage-font.sh")

    function refreshFonts() {
        fontProc.running = true;
    }

    Component.onCompleted: refreshFonts()

    Item {
        visible: false

        Process {
            id: fontProc

            property list<string> items: []

            command: [root.fontScript, "list"]
            onStarted: items = []
            stdout: SplitParser {
                onRead: line => {
                    const trimmed = line.trim();
                    if (trimmed.length > 0 && !fontProc.items.includes(trimmed))
                        fontProc.items = [...fontProc.items, trimmed];
                }
            }
            onExited: (code, status) => {
                if (code === 0 && fontProc.items.length > 0)
                    root.fontSuggestions = fontProc.items;
            }
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        // Custom shell identity & branding
        SectionHeader {
            first: true
            text: Tr.tr("Custom shell identity")
        }

        ToggleRow {
            first: true
            last: !ShellBranding.enabled
            text: Tr.tr("Enable custom shell branding")
            subtext: Tr.tr("Customize shell display name, CLI command alias, and logo without affecting updates")
            checked: ShellBranding.enabled
            onToggled: ShellBranding.setEnabled(checked)
        }

        TextFieldRow {
            visible: ShellBranding.enabled
            label: Tr.tr("Shell display name")
            subtext: Tr.tr("Name displayed across Settings, About page, and notifications")
            value: ShellBranding.displayName
            placeholderText: "Caelestia"
            onEditingFinished: text => {
                if (text && text.trim()) ShellBranding.setDisplayName(text.trim());
                else ShellBranding.setDisplayName("Caelestia");
            }
        }

        TextFieldRow {
            id: cliField
            visible: ShellBranding.enabled
            label: Tr.tr("Command line alias (synonym)")
            subtext: {
                if (ShellBranding.cliError) return ShellBranding.cliError;
                if (ShellBranding.cliStatus === "valid") return Tr.tr("✓ Available! Will run as a terminal synonym for 'caelestia'");
                if (ShellBranding.cliStatus === "checking") return Tr.tr("Checking availability…");
                return Tr.tr("Custom terminal command name (e.g. 'myshell', 'ae')");
            }
            errorText: ShellBranding.cliError
            value: ShellBranding.cliName
            placeholderText: Tr.tr("e.g. myshell")
            onValueEdited: text => {
                ShellBranding.validateCli(text);
            }
            onEditingFinished: text => {
                ShellBranding.validateCli(text);
                if (!ShellBranding.cliError && text.trim()) {
                    ShellBranding.setCliName(text.trim());
                    Toaster.toast(Tr.tr("Command alias updated"), Tr.tr("'%1' is now a synonym for 'caelestia'").arg(text.trim()), "terminal", Toast.Success);
                } else if (!text.trim()) {
                    ShellBranding.setCliName("");
                }
            }
        }

        AssetRow {
            visible: ShellBranding.enabled
            last: true
            label: Tr.tr("Caelestia logo replacement")
            subtext: Tr.tr("Replaces the black hole / planet logo in About hero, bar icon and dashboard")
            value: ShellBranding.logo
            defaultValue: ""
            previewSource: ShellBranding.logo ? ("file://" + ShellBranding.logo.replace(/^file:\/\//, "")) : Quickshell.shellPath("assets/logo.svg")
            fallbackIcon: "image"
            write: v => ShellBranding.setCustomLogo(v)
            reset: () => ShellBranding.resetLogo()
        }

        // Profile picture
        SectionHeader {
            text: Tr.tr("Profile")
        }

        // The one asset that lives in the home directory rather than the shell's assets
        AssetRow {
            first: true
            last: true
            label: Tr.tr("Profile picture")
            subtext: Tr.tr("Shown on the dashboard and the lock screen")
            targetPath: `${Paths.home}/.face`
            fallbackIcon: "person"
        }

        // Logo
        SectionHeader {
            text: Tr.tr("Logo")
        }

        AssetRow {
            first: true
            last: true
            label: Tr.tr("System logo")
            subtext: Tr.tr("Shown in the bar, dashboard and on the lock screen")
            option: "logo"
            value: GlobalConfig.general.logo
            defaultValue: GlobalConfig.general.descriptorFor("logo").defaultValue
            previewSource: SysInfo.osLogo
            write: v => GlobalConfig.general.logo = v
            reset: () => GlobalConfig.general.resetOption("logo")
        }

        // Animated images
        SectionHeader {
            text: Tr.tr("Animated images")
        }

        StyledText {
            Layout.fillWidth: true
            text: Tr.tr("Gifs played by the shell")
            color: Colours.palette.m3outline
            font: Tokens.font.label.small
            wrapMode: Text.WordWrap
        }

        AssetRow {
            first: true
            previewAnimated: true
            filters: Images.validImageExtensions.concat(["gif"])
            label: Tr.tr("Session screen gif")
            subtext: Tr.tr("Played on the power menu")
            option: "sessionGif"
            value: GlobalConfig.paths.sessionGif
            defaultValue: GlobalConfig.paths.descriptorFor("sessionGif").defaultValue
            previewSource: Paths.absolutePath(GlobalConfig.paths.sessionGif)
            write: v => GlobalConfig.paths.sessionGif = v
            reset: () => GlobalConfig.paths.resetOption("sessionGif")
        }

        AssetRow {
            last: false
            previewAnimated: true
            filters: Images.validImageExtensions.concat(["gif"])
            label: Tr.tr("Media gif")
            subtext: Tr.tr("Played on the dashboard's media tab")
            option: "mediaGif"
            value: GlobalConfig.paths.mediaGif
            defaultValue: GlobalConfig.paths.descriptorFor("mediaGif").defaultValue
            previewSource: Paths.absolutePath(GlobalConfig.paths.mediaGif)
            write: v => GlobalConfig.paths.mediaGif = v
            reset: () => GlobalConfig.paths.resetOption("mediaGif")
        }

        SliderRow {
            readonly property bool isDefaultMediaGif: GlobalConfig.paths.mediaGif === GlobalConfig.paths.descriptorFor("mediaGif").defaultValue

            last: true
            icon: "speed"
            label: Tr.tr("Media gif speed")
            from: 0.2
            to: 3.0
            stepSize: 0.1
            value: isDefaultMediaGif ? MediaGifConfig.defaultMultiplier : MediaGifConfig.customMultiplier
            valueLabel: `${value.toFixed(1)}x`
            onMoved: v => {
                if (isDefaultMediaGif)
                    MediaGifConfig.setDefaultMultiplier(v);
                else
                    MediaGifConfig.setCustomMultiplier(v);
            }
        }

        // Placeholder images
        SectionHeader {
            text: Tr.tr("Placeholder images")
        }

        StyledText {
            Layout.fillWidth: true
            text: Tr.tr("Images shown where a list is empty")
            color: Colours.palette.m3outline
            font: Tokens.font.label.small
            wrapMode: Text.WordWrap
        }

        AssetRow {
            first: true
            label: Tr.tr("Sidebar image")
            subtext: Tr.tr("Shown when there are no notifications")
            option: "noNotifsPic"
            value: GlobalConfig.paths.noNotifsPic
            defaultValue: GlobalConfig.paths.descriptorFor("noNotifsPic").defaultValue
            previewSource: Paths.absolutePath(GlobalConfig.paths.noNotifsPic)
            write: v => GlobalConfig.paths.noNotifsPic = v
            reset: () => GlobalConfig.paths.resetOption("noNotifsPic")
        }

        AssetRow {
            last: true
            label: Tr.tr("Lock screen image")
            subtext: Tr.tr("Shown on the lock screen when there are no notifications")
            option: "lockNoNotifsPic"
            value: GlobalConfig.paths.lockNoNotifsPic
            defaultValue: GlobalConfig.paths.descriptorFor("lockNoNotifsPic").defaultValue
            previewSource: Paths.absolutePath(GlobalConfig.paths.lockNoNotifsPic)
            write: v => GlobalConfig.paths.lockNoNotifsPic = v
            reset: () => GlobalConfig.paths.resetOption("lockNoNotifsPic")
        }

        // Cursor
        SectionHeader {
            text: Tr.tr("Cursor")
        }

        CursorRow {
            first: true
            last: true
        }

        // Fonts
        SectionHeader {
            text: Tr.tr("Fonts")
        }

        ComboBoxRow {
            id: mainFontRow
            first: true
            label: Tr.tr("Main font family")
            subtext: Tr.tr("Body, labels and titles throughout the shell")
            value: GlobalConfig.appearance.font.body.family
            suggestions: root.fontSuggestions
            suggestionIcon: "font_download"
            onOpened: root.refreshFonts()
            onEditingFinished: text => {
                if (text && text.trim().length > 0) {
                    const fam = text.trim();
                    GlobalConfig.appearance.font.body.family = fam;
                    GlobalConfig.appearance.font.label.family = fam;
                    GlobalConfig.appearance.font.title.family = fam;
                    GlobalConfig.appearance.font.headline.family = fam;
                    Toaster.toast(Tr.tr("Main font updated"), fam, "font_download", Toast.Success);
                }
            }
        }

        ComboBoxRow {
            id: clockFontRow
            label: Tr.tr("Clock font family")
            subtext: Tr.tr("Lock screen and bar clocks")
            value: GlobalConfig.appearance.font.clock
            suggestions: root.fontSuggestions
            suggestionIcon: "schedule"
            onOpened: root.refreshFonts()
            onEditingFinished: text => {
                if (text && text.trim().length > 0) {
                    const fam = text.trim();
                    GlobalConfig.appearance.font.clock = fam;
                    GlobalConfig.appearance.font.workspaces = fam;
                    Toaster.toast(Tr.tr("Clock font updated"), fam, "schedule", Toast.Success);
                }
            }
        }

        FontUploadRow {
            last: true
            onFontInstalled: fam => {
                root.refreshFonts();
            }
        }

        Item {
            Layout.fillHeight: true
            Layout.fillWidth: true
        }
    }
}
