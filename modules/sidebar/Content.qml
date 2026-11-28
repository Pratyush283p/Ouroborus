import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.notifpopout as NotifPopout

Item {
    id: root

    required property Props props
    required property ScreenState screenState

    ColumnLayout {
        id: layout

        anchors.fill: parent
        spacing: Tokens.spacing.medium

        // Network & Ethernet Status Card
        StyledRect {
            Layout.fillWidth: true
            implicitHeight: netRow.implicitHeight + Tokens.padding.medium * 2
            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainerLow

            RowLayout {
                id: netRow
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.medium

                StyledRect {
                    implicitWidth: 36
                    implicitHeight: 36
                    radius: Tokens.rounding.full
                    color: (Nmcli.activeEthernet || Nmcli.activeWifi) ? Colours.palette.m3primaryContainer : Colours.palette.m3surfaceContainerHighest

                    MaterialIcon {
                        anchors.centerIn: parent
                        text: Nmcli.activeEthernet ? "settings_ethernet" : (!Nmcli.wifiEnabled ? "wifi_off" : (Nmcli.activeWifi ? "wifi" : "wifi_find"))
                        color: (Nmcli.activeEthernet || Nmcli.activeWifi) ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                        fontStyle: Tokens.font.icon.small
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: Nmcli.activeEthernet
                            ? (Nmcli.activeEthernet.iface + " (" + (Nmcli.ethernetSpeed || "1 Gbps") + ")")
                            : (!Nmcli.wifiEnabled ? Tr.tr("Wi-Fi is off") : (Nmcli.activeWifi ? Nmcli.activeWifi.name : Tr.tr("Disconnected")))
                        font: Tokens.font.label.large
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: Nmcli.activeEthernet
                            ? (Nmcli.ethernetDeviceDetails?.ip ? ("Connected • " + Nmcli.ethernetDeviceDetails.ip) : Tr.tr("Ethernet Connected"))
                            : (!Nmcli.wifiEnabled ? Tr.tr("Turn on in Settings") : (Nmcli.activeWifi ? (Nmcli.activeWifi.ip || Tr.tr("Connected")) : Tr.tr("Tap to view networks")))
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSurfaceVariant
                        elide: Text.ElideRight
                    }
                }

                Row {
                    spacing: Tokens.spacing.extraSmall

                    IconButton {
                        icon: "travel_explore"
                        onClicked: {
                            root.screenState.notifPopoutTabKey = "network";
                        }
                    }

                    IconButton {
                        icon: "settings"
                        onClicked: {
                            root.screenState.sidebar = false;
                            Quickshell.execDetached(["caelestia", "shell", "nexus", "openPage", "network"]);
                        }
                    }
                }
            }

            StateLayer {
                radius: parent.radius
                onClicked: {
                    root.screenState.sidebar = false;
                    Quickshell.execDetached(["caelestia", "shell", "nexus", "openPage", "network"]);
                }
            }
        }

        StyledRect {
            Layout.fillWidth: true
            Layout.fillHeight: true

            radius: Tokens.rounding.large
            color: Colours.tPalette.m3surfaceContainerLow

            // The tabs that are turned on (the notification dock always is), as tabs of one card
            // (see services/SidebarTabs.qml, modules/notifpopout/Content.qml, shared with the
            // swipe gesture)
            NotifPopout.Content {
                objectName: "sidebarNotifications"
                anchors.fill: parent
                anchors.margins: Tokens.padding.large

                shown: root.screenState.sidebar
                props: root.props
                screenState: root.screenState
            }
        }

        StyledRect {
            Layout.topMargin: Tokens.padding.large - layout.spacing
            Layout.fillWidth: true
            implicitHeight: 1

            color: Colours.tPalette.m3outlineVariant
        }
    }
}
