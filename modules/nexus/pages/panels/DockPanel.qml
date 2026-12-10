pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

PageBase {
    id: root

    property string searchQuery: ""

    readonly property var availableApps: {
        const q = root.searchQuery.trim().toLowerCase();
        const pinned = new Set(DockState.pinnedApps.map(a => a.toLowerCase()));
        return [...DesktopEntries.applications.values]
            .filter(app => {
                if (!app || app.noDisplay)
                    return false;
                const id = (app.id ?? "").toLowerCase();
                if (!id || pinned.has(id))
                    return false;
                if (!q)
                    return true;
                return (app.name ?? "").toLowerCase().includes(q) || id.includes(q);
            })
            .sort((a, b) => (a.name ?? a.id).localeCompare(b.name ?? b.id));
    }

    title: Tr.tr("App dock")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader {
            first: true
            text: Tr.tr("General")
        }

        ToggleRow {
            first: true
            last: true
            text: Tr.trCtx("Enabled", "toggle label")
            subtext: Tr.tr("Auto-hide floating dock revealed on bottom-edge hover (SUPER+ALT+D)")
            checked: DockState.enabled
            onToggled: DockState.setEnabled(checked)
        }

        SectionHeader {
            text: Tr.tr("Pinned apps")
        }

        ConnectedRect {
            first: true
            last: true
            visible: DockState.pinnedApps.length === 0
            Layout.fillWidth: true
            implicitHeight: 56

            StyledText {
                anchors.centerIn: parent
                text: Tr.tr("No apps pinned yet — pick one below")
                color: Colours.palette.m3outline
                font: Tokens.font.body.small
            }
        }

        Repeater {
            model: DockState.pinnedApps

            ConnectedRect {
                id: pinnedRow

                required property string modelData
                required property int index

                readonly property var entry: DesktopEntries.heuristicLookup(pinnedRow.modelData)
                readonly property string iconName: entry?.icon ?? pinnedRow.modelData
                readonly property string iconSource: Quickshell.hasThemeIcon(iconName) ? Quickshell.iconPath(iconName) : ""

                first: index === 0
                last: index === DockState.pinnedApps.length - 1
                Layout.fillWidth: true
                implicitHeight: rowLayout.implicitHeight + Tokens.padding.medium * 2

                RowLayout {
                    id: rowLayout

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.medium
                    anchors.leftMargin: Tokens.padding.largeIncreased
                    anchors.rightMargin: Tokens.padding.medium
                    spacing: Tokens.spacing.medium

                    Image {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        source: pinnedRow.iconSource
                        visible: source !== ""
                        asynchronous: true
                    }

                    MaterialIcon {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        visible: pinnedRow.iconSource === ""
                        text: "apps"
                        color: Colours.palette.m3onSurfaceVariant
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: pinnedRow.entry?.name ?? pinnedRow.modelData
                            font: Tokens.font.body.small
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: pinnedRow.modelData
                            color: Colours.palette.m3outline
                            font: Tokens.font.label.small
                            elide: Text.ElideRight
                        }
                    }

                    IconButton {
                        icon: "delete"
                        type: IconButton.Text
                        onClicked: DockState.removeApp(pinnedRow.modelData)
                    }
                }
            }
        }

        SectionHeader {
            text: Tr.tr("Add apps")
        }

        ConnectedRect {
            first: true
            last: root.availableApps.length === 0
            Layout.fillWidth: true
            implicitHeight: searchField.implicitHeight + Tokens.padding.medium * 2

            RowLayout {
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                MaterialIcon {
                    text: "search"
                    color: Colours.palette.m3onSurfaceVariant
                }

                StyledTextField {
                    id: searchField

                    Layout.fillWidth: true
                    placeholderText: Tr.tr("Search installed apps...")
                    onTextChanged: root.searchQuery = text
                }
            }
        }

        Repeater {
            model: root.availableApps

            ConnectedRect {
                id: addRow

                required property var modelData
                required property int index

                readonly property string iconSource: Quickshell.hasThemeIcon(modelData.icon ?? "") ? Quickshell.iconPath(modelData.icon) : ""

                first: false
                last: index === root.availableApps.length - 1
                Layout.fillWidth: true
                implicitHeight: addLayout.implicitHeight + Tokens.padding.medium * 2

                StateLayer {
                    radius: parent.radius
                    onClicked: DockState.addApp(addRow.modelData.id)
                }

                RowLayout {
                    id: addLayout

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.medium
                    anchors.leftMargin: Tokens.padding.largeIncreased
                    anchors.rightMargin: Tokens.padding.medium
                    spacing: Tokens.spacing.medium

                    Image {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        source: addRow.iconSource
                        visible: source !== ""
                        asynchronous: true
                    }

                    MaterialIcon {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        visible: addRow.iconSource === ""
                        text: "apps"
                        color: Colours.palette.m3onSurfaceVariant
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: addRow.modelData.name ?? addRow.modelData.id
                            font: Tokens.font.body.small
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            visible: Boolean(addRow.modelData.comment)
                            text: addRow.modelData.comment ?? ""
                            color: Colours.palette.m3outline
                            font: Tokens.font.label.small
                            elide: Text.ElideRight
                        }
                    }

                    IconButton {
                        icon: "add"
                        type: IconButton.Tonal
                        onClicked: DockState.addApp(addRow.modelData.id)
                    }
                }
            }
        }
    }
}
