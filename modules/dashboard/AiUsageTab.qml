pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services

Item {
    id: root

    required property bool selected
    required property real screenWidth
    required property real screenHeight
    property double now: Date.now()

    function remainingText(value: real): string {
        if (value > 0 && value < 0.1)
            return Tr.tr("<0.1%");
        if (value < 100 && value > 99.9)
            return Tr.tr(">99.9%");
        return Tr.tr("%1%").arg(Number(value.toFixed(1)));
    }

    function refillText(epoch: var): string {
        if (!epoch)
            return Tr.tr("Refill time unavailable");
        const reset = new Date(epoch * 1000);
        if (reset.getTime() <= root.now)
            return Tr.tr("Refill due · refresh to check");
        return Tr.tr("Refills %1\n%2").arg(Qt.formatDate(reset, "ddd, MMM d")).arg(Qt.formatTime(reset, "h:mm AP"));
    }

    implicitWidth: Math.min(704, screenWidth - 96)
    implicitHeight: Math.min(screenHeight * 0.62, Math.max(112,
        toolbar.implicitHeight + toolbar.Layout.margins * 2 + content.spacing + providerList.implicitHeight))

    onSelectedChanged: {
        if (selected) {
            root.now = Date.now();
            AiUsage.refresh(false);
        }
    }
    Component.onCompleted: {
        if (selected)
            AiUsage.refresh(false);
    }

    Timer {
        interval: 30000
        running: root.selected
        repeat: true
        onTriggered: {
            root.now = Date.now();
            AiUsage.refresh(false);
        }
    }

    ColumnLayout {
        id: content

        anchors.fill: parent
        spacing: Tokens.spacing.small

        RowLayout {
            id: toolbar

            Layout.fillWidth: true
            Layout.margins: Tokens.padding.small

            StyledText {
                Layout.fillWidth: true
                text: AiUsage.refreshing ? (AiUsage.lastChecked.getTime() ? Tr.tr("Refreshing · last check %1").arg(Qt.formatTime(AiUsage.lastChecked, "h:mm AP")) : Tr.tr("Checking usage…"))
                    : AiUsage.failed ? Tr.tr("Refresh failed")
                    : AiUsage.lastChecked.getTime() ? Tr.tr("Checked %1").arg(Qt.formatTime(AiUsage.lastChecked, "h:mm AP"))
                    : Tr.tr("Quota remaining")
                font: Tokens.font.body.small
                color: Colours.palette.m3onSurfaceVariant
            }

            TextButton {
                text: Tr.tr("Refresh")
                enabled: !AiUsage.refreshing
                onClicked: AiUsage.refresh(true)
            }
        }

        StyledFlickable {
            id: scroll

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: providerList.implicitHeight
            flickableDirection: Flickable.VerticalFlick

            GridLayout {
                id: providerList

                width: scroll.width
                columns: width >= 620 ? 2 : 1
                columnSpacing: Tokens.spacing.medium
                rowSpacing: Tokens.spacing.medium

                StyledText {
                    Layout.fillWidth: true
                    Layout.columnSpan: providerList.columns
                    padding: Tokens.padding.large
                    visible: AiUsage.providers.length === 0 && !AiUsage.refreshing
                    text: AiUsage.failed ? Tr.tr("Unable to read AI usage.") : Tr.tr("No subscription quota sources detected.")
                    wrapMode: Text.WordWrap
                }

                Repeater {
                    model: AiUsage.providers

                    delegate: StyledRect {
                        id: providerCard

                        required property var modelData
                        readonly property var groups: modelData.groups

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        Layout.minimumWidth: 0
                        implicitHeight: detail.implicitHeight + Tokens.padding.medium * 2
                        radius: Tokens.rounding.large
                        color: Qt.alpha(Colours.palette.m3surfaceContainerHigh, 0.96)
                        border.color: Qt.alpha(Colours.palette.m3outline, 0.32)

                        ColumnLayout {
                            id: detail

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: Tokens.padding.medium
                            spacing: Tokens.spacing.medium

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Tokens.spacing.small

                                StyledText {
                                    Layout.fillWidth: true
                                    text: providerCard.modelData.provider
                                    font: Tokens.font.title.medium
                                    elide: Text.ElideRight
                                }

                                StyledText {
                                    Layout.maximumWidth: detail.width * 0.5
                                    visible: text !== ""
                                    text: providerCard.groups.length === 1 ? providerCard.groups[0].name || "" : ""
                                    textFormat: Text.PlainText
                                    font: Tokens.font.label.medium
                                    color: Colours.palette.m3onSurfaceVariant
                                    elide: Text.ElideRight
                                }
                            }

                            StyledText {
                                Layout.fillWidth: true
                                visible: providerCard.modelData.status !== "ok"
                                text: {
                                    switch (providerCard.modelData.status) {
                                    case "setup": return Tr.tr("Sign in to Claude Code to view account quota.");
                                    case "unavailable": return Tr.tr("Usage unavailable. Check the app’s sign-in and try again.");
                                    case "stale": return Tr.tr("Refresh unavailable · showing saved usage");
                                    case "no_limits": return Tr.tr("No quota windows were reported for this account.");
                                    default: return Tr.tr("This tool does not have a usage source wired into the dashboard.");
                                    }
                                }
                                font: Tokens.font.body.small
                                color: Colours.palette.m3onSurfaceVariant
                                wrapMode: Text.WordWrap
                            }

                            Repeater {
                                model: providerCard.groups

                                delegate: ColumnLayout {
                                    id: group

                                    required property var modelData

                                    Layout.fillWidth: true
                                    spacing: Tokens.spacing.small

                                    StyledText {
                                        Layout.fillWidth: true
                                        visible: providerCard.groups.length > 1 && text !== ""
                                        text: group.modelData.name || ""
                                        textFormat: Text.PlainText
                                        font: Tokens.font.label.large
                                        color: Colours.palette.m3onSurfaceVariant
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        visible: !!group.modelData.observed
                                        text: visible ? Tr.tr("Reported %1").arg(Qt.formatDateTime(new Date(group.modelData.observed * 1000), "MMM d · h:mm AP")) : ""
                                        font: Tokens.font.label.small
                                        color: Colours.palette.m3onSurfaceVariant
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        visible: !!group.modelData.totals
                                        text: visible ? Object.entries(group.modelData.totals).map(([label, value]) => `${Tr.tr(label)} ${value}`).join(" · ") : ""
                                        textFormat: Text.PlainText
                                        font: Tokens.font.body.small
                                        wrapMode: Text.WordWrap
                                    }

                                    Flow {
                                        id: meterFlow

                                        readonly property int columns: Math.max(1, Math.min(group.modelData.meters.length, Math.floor((width + spacing) / (130 + spacing))))

                                        Layout.fillWidth: true
                                        spacing: Tokens.spacing.medium

                                        Repeater {
                                            model: group.modelData.meters

                                            delegate: ColumnLayout {
                                                id: quota

                                                required property var modelData
                                                readonly property color liquid: modelData.remaining < 15
                                                    ? Colours.palette.m3error : Colours.palette.m3primary

                                                width: (meterFlow.width - meterFlow.spacing * (meterFlow.columns - 1)) / meterFlow.columns
                                                spacing: Tokens.spacing.extraSmall

                                                StyledText {
                                                    Layout.alignment: Qt.AlignHCenter
                                                    text: Tr.tr(quota.modelData.label)
                                                    font: Tokens.font.label.large
                                                }

                                                ClipRect {
                                                    Layout.alignment: Qt.AlignHCenter
                                                    Layout.preferredWidth: 48
                                                    Layout.preferredHeight: 98
                                                    radius: 24
                                                    color: Colours.palette.m3surfaceContainerLowest

                                                    Rectangle {
                                                        anchors.left: parent.left
                                                        anchors.right: parent.right
                                                        anchors.bottom: parent.bottom
                                                        height: parent.height * quota.modelData.remaining / 100
                                                        gradient: Gradient {
                                                            GradientStop { position: 0; color: Qt.lighter(quota.liquid, 1.08) }
                                                            GradientStop { position: 1; color: Qt.darker(quota.liquid, 1.19) }
                                                        }

                                                        Behavior on height {
                                                            NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
                                                        }

                                                        Rectangle {
                                                            anchors.left: parent.left
                                                            anchors.right: parent.right
                                                            anchors.top: parent.top
                                                            height: Math.min(parent.height, 3)
                                                            radius: 1.5
                                                            color: Qt.lighter(quota.liquid, 1.24)
                                                        }
                                                    }

                                                    Rectangle {
                                                        width: 4
                                                        height: parent.height - 20
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        x: 8
                                                        radius: width / 2
                                                        color: Qt.alpha(Colours.palette.m3onSurface, 0.10)
                                                    }

                                                    Rectangle {
                                                        anchors.fill: parent
                                                        radius: 24
                                                        color: "transparent"
                                                        border.color: Qt.alpha(Colours.palette.m3outline, 0.65)
                                                    }
                                                }

                                                StyledText {
                                                    Layout.alignment: Qt.AlignHCenter
                                                    text: Tr.tr("%1 left").arg(root.remainingText(quota.modelData.remaining))
                                                    font: Tokens.font.title.small
                                                }

                                                StyledText {
                                                    Layout.fillWidth: true
                                                    Layout.minimumHeight: font.pixelSize * 2.5
                                                    verticalAlignment: Text.AlignTop
                                                    horizontalAlignment: Text.AlignHCenter
                                                    text: root.refillText(quota.modelData.reset)
                                                    font: Tokens.font.label.small
                                                    color: Colours.palette.m3onSurfaceVariant
                                                    wrapMode: Text.WordWrap
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
