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

// The desktop's widget cards: which ones show, their look, and the settings the individual cards read
PageBase {
    id: root

    readonly property var widgetsConfig: GlobalConfig.background.desktopWidgets

    title: Tr.tr("Widgets")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader {
            first: true
            text: Tr.tr("Cards")
        }

        ToggleRow {
            first: true
            text: Tr.trCtx("Enabled", "toggle label")
            subtext: Tr.tr("Show widget cards on the desktop")
            checked: root.widgetsConfig.enabled
            onToggled: GlobalConfig.background.desktopWidgets.enabled = checked
        }

        ToggleRow {
            text: Tr.tr("Hide when windows are open")
            subtext: Tr.tr("Fade the widget cards out while the workspace has windows on it")
            checked: root.widgetsConfig.hideWithWindows
            onToggled: GlobalConfig.background.desktopWidgets.hideWithWindows = checked
        }

        ToggleRow {
            text: Tr.tr("Blur background")
            subtext: Tr.tr("Blur the wallpaper behind each card")
            checked: root.widgetsConfig.blur
            onToggled: GlobalConfig.background.desktopWidgets.blur = checked
        }

        StepperRow {
            last: true
            label: Tr.tr("Card opacity")
            subtext: Tr.tr("How opaque the card backgrounds are (%)")
            value: Math.round(root.widgetsConfig.opacity * 100)
            from: 10
            to: 100
            stepSize: 5
            onMoved: v => GlobalConfig.background.desktopWidgets.opacity = Math.round(v) / 100
        }

        SectionHeader {
            text: Tr.tr("Widget list")
        }

        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.largeIncreased
            Layout.rightMargin: Tokens.padding.largeIncreased
            Layout.bottomMargin: Tokens.spacing.small
            visible: root.widgetsConfig.entries.values.length === 0
            wrapMode: Text.Wrap
            text: Tr.tr("Nothing on the desktop yet. Add a widget below to show one.")
            color: Colours.palette.m3outline
            font: Tokens.font.label.small
        }

        ListEditor {
            function labelFor(item: var): string {
                const name = WidgetCatalog.nameFor(item.id);
                const type = WidgetCatalog.typeNameFor(item.id, item.type);
                return type === "" ? name : `${name} · ${type}`;
            }

            function toggledFor(item: var): bool {
                return item.enabled;
            }

            z: 1
            first: true
            values: root.widgetsConfig.entries.values
            onItemMoved: (from, to) => GlobalConfig.background.desktopWidgets.entries.move(from, to)
            onItemRemoved: index => GlobalConfig.background.desktopWidgets.entries.remove(index)
            onItemToggled: (index, checked) => GlobalConfig.background.desktopWidgets.entries.at(index).enabled = checked
        }

        NavRow {
            first: root.widgetsConfig.entries.values.length === 0
            last: true
            icon: "add"
            text: Tr.tr("Add widget")
            subtext: Tr.tr("Pick a widget, then its style")
            onClicked: root.nState.openSubPage(19)
        }

        SectionHeader {
            text: Tr.tr("Widget settings")
        }

        ConnectedRect {
            first: true
            last: false
            // Without this the row keeps its (zero) implicit width inside the page's ColumnLayout
            Layout.fillWidth: true
            implicitHeight: folderRow.implicitHeight + Tokens.padding.medium * 2

            RowLayout {
                id: folderRow

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.medium
                spacing: Tokens.spacing.medium

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    StyledText {
                        Layout.fillWidth: true
                        text: Tr.tr("Folder")
                        font: Tokens.font.body.small
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: Paths.shortenHome(root.widgetsConfig.photoDir)
                        color: Colours.palette.m3outline
                        font: Tokens.font.label.small
                        elide: Text.ElideMiddle
                    }
                }

                IconButton {
                    icon: "folder_open"
                    type: IconButton.Text
                    onClicked: folderDialog.open()
                }
            }

            FileDialog {
                id: folderDialog

                title: Tr.tr("Select a folder")
                folderMode: true
                onAccepted: path => GlobalConfig.background.desktopWidgets.photoDir = path
            }
        }

        TextFieldRow {
            last: true
            label: Tr.tr("GitHub name")
            subtext: Tr.tr("Shown on the contributions widget")
            value: root.widgetsConfig.githubUser
            onEditingFinished: value => GlobalConfig.background.desktopWidgets.githubUser = value
        }

        SectionHeader {
            text: Tr.tr("Card content")
        }

        NavRow {
            first: true
            last: false
            icon: "trending_up"
            text: Tr.tr("Stocks")
            subtext: Tr.tr("Tickers, holdings and card values")
            onClicked: root.nState.openSubPage(21)
        }

        NavRow {
            icon: "hourglass_top"
            text: Tr.tr("Progress")
            subtext: Tr.tr("Milestone dates and intervals")
            onClicked: root.nState.openSubPage(22)
        }

        NavRow {
            last: true
            icon: "monitoring"
            text: Tr.tr("System")
            subtext: Tr.tr("Which readings the rings, bars and line graph show")
            onClicked: root.nState.openSubPage(23)
        }

        SectionHeader {
            text: Tr.tr("Depth clock & living wallpaper")
        }

        ToggleRow {
            first: true
            text: Tr.tr("Enable depth clock")
            subtext: Tr.tr("Large transparent time and day placed behind the main wallpaper subject")
            checked: DepthClockState.enabled
            onToggled: {
                DepthClockState.enabled = checked;
                DepthClockState.save();
            }
        }

        ToggleRow {
            text: Tr.tr("Animate wallpaper depth & particles")
            subtext: Tr.tr("Auto-generate and cache subtle subject parallax and ambient particles per wallpaper")
            checked: DepthClockState.animateWallpaper
            onToggled: {
                DepthClockState.animateWallpaper = checked;
                DepthClockState.save();
            }
        }

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: styleCol.implicitHeight + Tokens.padding.medium * 2

            ColumnLayout {
                id: styleCol
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                StyledText {
                    text: Tr.tr("Layout style")
                    font: Tokens.font.body.small
                }

                SegmentedButtons {
                    options: [
                        { text: Tr.tr("Wide (17:42)"), value: "wide" },
                        { text: Tr.tr("Stacked"), value: "stacked" }
                    ]
                    value: DepthClockState.style
                    onPicked: v => {
                        DepthClockState.style = v;
                        DepthClockState.save();
                    }
                }
            }
        }

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: fontCol.implicitHeight + Tokens.padding.medium * 2

            ColumnLayout {
                id: fontCol
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                StyledText {
                    text: Tr.tr("Font")
                    font: Tokens.font.body.small
                }

                SegmentedButtons {
                    options: [
                        { text: Tr.tr("Condensed"), value: "condensed" },
                        { text: Tr.tr("Clock"), value: "clock" },
                        { text: Tr.tr("Sans"), value: "sans" },
                        { text: Tr.tr("Mono"), value: "mono" }
                    ]
                    value: DepthClockState.fontStyle
                    onPicked: v => {
                        DepthClockState.fontStyle = v;
                        DepthClockState.save();
                    }
                }
            }
        }

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: colorCol.implicitHeight + Tokens.padding.medium * 2

            ColumnLayout {
                id: colorCol
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                StyledText {
                    text: Tr.tr("Text colour")
                    font: Tokens.font.body.small
                }

                SegmentedButtons {
                    options: [
                        { text: Tr.tr("White"), value: "white" },
                        { text: Tr.tr("Theme"), value: "primary" },
                        { text: Tr.tr("Wallpaper"), value: "accent" },
                        { text: Tr.tr("Custom"), value: "custom" }
                    ]
                    value: DepthClockState.colorMode
                    onPicked: v => {
                        DepthClockState.colorMode = v;
                        DepthClockState.save();
                    }
                }
            }
        }

        TextFieldRow {
            visible: DepthClockState.colorMode === "custom"
            label: Tr.tr("Custom colour (hex)")
            subtext: Tr.tr("e.g. #ffffff, #ffaa44, #88d4ff")
            value: DepthClockState.customColor
            onEditingFinished: value => {
                DepthClockState.customColor = value;
                DepthClockState.save();
            }
        }

        SliderRow {
            icon: "zoom_out_map"
            label: Tr.tr("Text size")
            from: 0.5
            to: 2.0
            stepSize: 0.05
            value: DepthClockState.scale
            valueLabel: `${Math.round(value * 100)}%`
            onMoved: v => {
                DepthClockState.scale = Math.round(v * 20) / 20;
                DepthClockState.save();
            }
        }

        SliderRow {
            icon: "swap_horiz"
            label: Tr.tr("Horizontal position")
            from: -0.45
            to: 0.45
            stepSize: 0.02
            value: DepthClockState.offsetX
            valueLabel: `${Math.round(value * 100)}%`
            onMoved: v => {
                DepthClockState.offsetX = Math.round(v * 50) / 50;
                DepthClockState.save();
            }
        }

        SliderRow {
            icon: "height"
            label: Tr.tr("Vertical position")
            from: -0.45
            to: 0.45
            stepSize: 0.02
            value: DepthClockState.offsetY
            valueLabel: `${Math.round(value * 100)}%`
            onMoved: v => {
                DepthClockState.offsetY = Math.round(v * 50) / 50;
                DepthClockState.save();
            }
        }

        SliderRow {
            last: true
            icon: "opacity"
            label: Tr.tr("Opacity")
            from: 0.2
            to: 1.0
            stepSize: 0.05
            value: DepthClockState.opacity
            valueLabel: `${Math.round(value * 100)}%`
            onMoved: v => {
                DepthClockState.opacity = Math.round(v * 20) / 20;
                DepthClockState.save();
            }
        }
    }
}
