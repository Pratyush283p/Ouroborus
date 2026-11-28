pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.utils

ColumnLayout {
    id: root

    required property PopoutState popouts
    property string view: "wireless"

    spacing: Tokens.spacing.small
    width: Tokens.sizes.bar.networkWidth

    // Header
    StyledText {
        Layout.topMargin: Tokens.padding.medium
        Layout.rightMargin: Tokens.padding.extraSmall
        text: Tr.tr("Network")
        font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
    }

    // Wi-Fi Power Toggle
    Toggle {
        Layout.fillWidth: true
        label: Tr.trCtx("Wi-Fi", "toggle label")
        checked: Nmcli.wifiEnabled
        toggle.onToggled: Nmcli.enableWifi(checked)
    }

    // Connected Network Card (only connected device)
    StyledRect {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.small
        implicitHeight: connectedRow.implicitHeight + Tokens.padding.medium * 2
        radius: Tokens.rounding.medium
        color: Colours.tPalette.m3surfaceContainer
        border.color: (Nmcli.active || Nmcli.activeEthernet) ? Qt.alpha(Colours.palette.m3primary, 0.5) : Colours.palette.m3outlineVariant
        border.width: 1

        RowLayout {
            id: connectedRow
            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            spacing: Tokens.spacing.medium

            StyledRect {
                implicitWidth: 36
                implicitHeight: 36
                radius: Tokens.rounding.full
                color: (Nmcli.active || Nmcli.activeEthernet) ? Qt.alpha(Colours.palette.m3primary, 0.15) : Qt.alpha(Colours.palette.m3outline, 0.1)

                MaterialIcon {
                    anchors.centerIn: parent
                    text: Nmcli.activeEthernet ? "cable" : (Nmcli.active ? Icons.getNetworkIcon(Nmcli.active.strength ?? 0) : "wifi_off")
                    color: (Nmcli.active || Nmcli.activeEthernet) ? Colours.palette.m3primary : Colours.palette.m3outline
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: {
                        if (Nmcli.activeEthernet)
                            return Nmcli.activeEthernet.connection || Nmcli.activeEthernet.iface || Tr.tr("Ethernet");
                        if (Nmcli.active)
                            return Nmcli.active.ssid;
                        return Tr.tr("Disconnected");
                    }
                    font: Tokens.font.body.builders.medium.weight(Font.DemiBold).build()
                    color: (Nmcli.active || Nmcli.activeEthernet) ? Colours.palette.m3onSurface : Colours.palette.m3outline
                }

                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: {
                        if (Nmcli.activeEthernet)
                            return Nmcli.activeEthernet.iface + (Nmcli.ethernetSpeed ? ` • ${Nmcli.ethernetSpeed}` : "") + (Nmcli.ethernetDeviceDetails?.ip ? ` • ${Nmcli.ethernetDeviceDetails.ip}` : "");
                        if (Nmcli.active)
                            return Tr.tr("%1% signal").arg(Nmcli.active.strength ?? 0) + (Nmcli.wirelessDeviceDetails?.ip ? ` • ${Nmcli.wirelessDeviceDetails.ip}` : "");
                        return Tr.tr("No network connected");
                    }
                    font: Tokens.font.label.small
                    color: Colours.palette.m3onSurfaceVariant
                }
            }

            // Quick Disconnect action if connected
            StyledRect {
                visible: !!Nmcli.active || !!Nmcli.activeEthernet
                implicitWidth: 32
                implicitHeight: 32
                radius: Tokens.rounding.full
                color: Qt.alpha(Colours.palette.m3error, 0.12)

                StateLayer {
                    color: Colours.palette.m3error
                    radius: Tokens.rounding.full
                    onClicked: {
                        if (Nmcli.activeEthernet && Nmcli.activeEthernet.connection) {
                            Nmcli.disconnectEthernet(Nmcli.activeEthernet.connection, () => {});
                        } else if (Nmcli.active) {
                            Nmcli.disconnectFromNetwork();
                        }
                    }
                }

                MaterialIcon {
                    anchors.centerIn: parent
                    text: "link_off"
                    fontStyle: Tokens.font.icon.small
                    color: Colours.palette.m3error
                }
            }
        }
    }

    // Go to Settings Button
    IconTextButton {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.medium
        inactiveColour: Colours.palette.m3primaryContainer
        inactiveOnColour: Colours.palette.m3onPrimaryContainer
        verticalPadding: Tokens.padding.extraSmall
        text: Tr.tr("Open settings")
        icon: "settings"

        onClicked: root.popouts.detachRequested("network")
    }

    component Toggle: RowLayout {
        required property string label
        property alias checked: toggle.checked
        property alias toggle: toggle

        Layout.fillWidth: true
        Layout.rightMargin: Tokens.padding.extraSmall
        spacing: Tokens.spacing.medium

        StyledText {
            Layout.fillWidth: true
            text: parent.label
        }

        StyledSwitch {
            id: toggle
        }
    }
}
