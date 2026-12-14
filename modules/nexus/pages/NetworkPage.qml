pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common
import "network/gargantua" as Gargantua

PageBase {
    id: root

    property bool gargantuaView: true
    property bool sideDrawerOpen: false
    property string initialMode: "wifi"

    readonly property PersistentProperties adapterPreferences: PersistentProperties {
        id: adapterPrefs

        property string wifiName: ""
        property string bluetoothId: ""

        reloadableId: "networkAdapterPreferences"
    }

    hideHeader: root.gargantuaView
    contentInsets: !root.gargantuaView
    title: root.gargantuaView ? "" : (root.initialMode === "bt" ? Tr.tr("Connected devices") : Tr.tr("Network & Devices"))

    ColumnLayout {
        id: mainLayout
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.gargantuaView ? root.width : root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Timer {
            running: root.visible && !root.gargantuaView && Nmcli.wifiEnabled
            repeat: true
            triggeredOnStart: true
            interval: GlobalConfig.nexus.networkRescanInterval
            onTriggered: Nmcli.rescanWifi()
        }

        Timer {
            id: wifiScanDelay
            interval: 100
            onTriggered: Nmcli.rescanWifi()
        }

        Connections {
            function onWifiEnabledChanged(): void {
                if (!root.gargantuaView && Nmcli.wifiEnabled)
                    wifiScanDelay.start();
            }
            target: Nmcli
        }

        Binding {
            target: root.flickable
            property: "interactive"
            value: !root.gargantuaView
        }

        Binding {
            target: root.flickable
            property: "contentY"
            value: -root.flickable.topMargin
            when: root.gargantuaView
        }

        Binding {
            target: root.flickable
            property: "boundsBehavior"
            value: root.gargantuaView ? Flickable.StopAtBounds : Flickable.DragAndOvershootBounds
        }

        // =====================================================================
        // FULL-WINDOW GARGANTUA BLACK HOLE ORBIT VIEW
        // =====================================================================
        ClipRect {
            id: gargantuaContainer
            Layout.fillWidth: true
            Layout.preferredHeight: root.gargantuaView ? root.flickable.height : 0
            visible: root.gargantuaView
            radius: Tokens.rounding.large

            Gargantua.NetworkStyleShell {
                id: styleShell
                anchors.fill: parent
                style: "gargantua"
                initialMode: root.initialMode
                modeSwitcherRightMargin: 18 + (root.nState.isWindow ? 44 : 32)
                shown: root.visible && gargantuaContainer.visible
                netStore.wifiAdapterName: adapterPrefs.wifiName
                netStore.bluetoothAdapterId: adapterPrefs.bluetoothId
            }

            // Top-Left Floating HUD: Ethernet Status Badge
            StyledRect {
                id: ethHudBadge
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.margins: Tokens.padding.large
                z: 40
                radius: Tokens.rounding.full
                color: Qt.rgba(0.06, 0.06, 0.10, 0.85)
                border.width: 1
                border.color: Nmcli.activeEthernet ? Colours.palette.m3primary : Qt.rgba(1, 1, 1, 0.16)
                implicitHeight: 38
                implicitWidth: ethBadgeLayout.implicitWidth + Tokens.padding.medium * 2

                RowLayout {
                    id: ethBadgeLayout
                    anchors.centerIn: parent
                    spacing: Tokens.spacing.small

                    MaterialIcon {
                        text: Nmcli.activeEthernet ? "settings_ethernet" : "lan"
                        fontStyle: Tokens.font.icon.small
                        color: Nmcli.activeEthernet ? Colours.palette.m3primary : Colours.palette.m3outline
                    }

                    StyledText {
                        text: Nmcli.activeEthernet
                            ? (Nmcli.activeEthernet.iface + " (" + (Nmcli.ethernetSpeed || "1 Gbps") + ")")
                            : Tr.tr("Ethernet Disconnected")
                        font: Tokens.font.label.medium
                        color: Nmcli.activeEthernet ? Colours.palette.m3onSurface : Colours.palette.m3outline
                    }

                    StyledText {
                        visible: !!Nmcli.activeEthernet && !!Nmcli.ethernetDeviceDetails?.ip
                        text: "• " + (Nmcli.ethernetDeviceDetails?.ip ?? "")
                        font: Tokens.font.label.small
                        color: Colours.palette.m3onSurfaceVariant
                    }
                }

                StateLayer {
                    radius: parent.radius
                    onClicked: root.sideDrawerOpen = !root.sideDrawerOpen
                }
            }

            // Top-Right Floating Icon Button: Options & Classic View toggle
            StyledRect {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: Tokens.padding.large + 48
                anchors.rightMargin: Tokens.padding.large
                z: 40
                visible: !root.sideDrawerOpen
                radius: Tokens.rounding.full
                color: Qt.rgba(0.06, 0.06, 0.10, 0.85)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.2)
                implicitWidth: 38
                implicitHeight: 38

                MaterialIcon {
                    anchors.centerIn: parent
                    text: "tune"
                    fontStyle: Tokens.font.icon.small
                    color: Colours.palette.m3onSurface
                }

                StateLayer {
                    radius: parent.radius
                    onClicked: root.sideDrawerOpen = !root.sideDrawerOpen
                }
            }

            // Semi-translucent backdrop scrim when side drawer is open
            Rectangle {
                anchors.fill: parent
                z: 45
                color: Qt.rgba(0, 0, 0, 0.45)
                visible: root.sideDrawerOpen
                opacity: root.sideDrawerOpen ? 1.0 : 0.0
                Behavior on opacity {
                    Anim { type: Anim.DefaultEffects }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.sideDrawerOpen = false
                }
            }

            // =================================================================
            // SLIDING OPTIONS SIDE DRAWER ("normal view options")
            // =================================================================
            StyledRect {
                id: sideDrawer
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                width: Math.min(420, parent.width * 0.65)
                z: 50
                radius: Tokens.rounding.large
                color: Qt.alpha(Colours.palette.m3surfaceContainerLow, 1)
                border.width: 1
                border.color: Colours.tPalette.m3outlineVariant
                clip: true
                visible: root.sideDrawerOpen

                Flickable {
                    anchors.fill: parent
                    anchors.margins: Tokens.padding.large
                    contentHeight: drawerContent.implicitHeight + Tokens.padding.extraLarge
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: drawerContent
                        width: parent.width
                        spacing: Tokens.spacing.medium

                        // Drawer Header
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.medium

                            MaterialIcon {
                                text: "hub"
                                fontStyle: Tokens.font.icon.medium
                                color: Colours.palette.m3primary
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: Tr.tr("Options")
                                font: Tokens.font.title.small
                                color: Colours.palette.m3onSurface
                            }

                            IconButton {
                                icon: "close"
                                onClicked: root.sideDrawerOpen = false
                            }
                        }

                        StyledText {
                            text: Tr.tr("Wi-Fi adapter")
                            font: Tokens.font.title.small
                        }

                        Repeater {
                            model: root.sideDrawerOpen ? styleShell.netStore.wifiAdapters : []

                            delegate: RowButton {
                                id: wifiAdapterRow

                                required property var modelData
                                property string vendor

                                icon: "wifi"
                                text: vendor || modelData.name
                                subtext: modelData.name
                                disabled: styleShell.netStore.connectingId !== ""
                                trailingIcon: styleShell.netStore.wifiDevice === modelData ? "check" : ""
                                onClicked: adapterPrefs.wifiName = modelData.name

                                Process {
                                    running: true
                                    command: ["nmcli", "-g", "GENERAL.VENDOR", "device", "show", wifiAdapterRow.modelData.name]
                                    stdout: StdioCollector {
                                        onStreamFinished: wifiAdapterRow.vendor = text.trim()
                                    }
                                }
                            }
                        }

                        StyledText {
                            text: Tr.tr("Bluetooth adapter")
                            font: Tokens.font.title.small
                        }

                        Repeater {
                            model: root.sideDrawerOpen ? styleShell.netStore.bluetoothAdapters : []

                            delegate: RowButton {
                                required property var modelData

                                icon: "bluetooth"
                                text: modelData.name || modelData.adapterId
                                subtext: modelData.adapterId
                                disabled: styleShell.netStore.connectingId !== ""
                                trailingIcon: styleShell.netStore.adapter === modelData ? "check" : ""
                                onClicked: adapterPrefs.bluetoothId = modelData.adapterId
                            }
                        }

                        // Switch to Classic View Button
                        RowButton {
                            icon: "format_list_bulleted"
                            text: Tr.tr("Switch to Classic Normal View")
                            trailingIcon: "swap_horiz"
                            onClicked: {
                                root.sideDrawerOpen = false;
                                root.gargantuaView = false;
                            }
                        }

                        // --- Ethernet Sub-Section ---
                        StyledRect {
                            Layout.fillWidth: true
                            implicitHeight: ethDrawerLayout.implicitHeight + Tokens.padding.medium * 2
                            radius: Tokens.rounding.medium
                            color: Colours.tPalette.m3surfaceContainer

                            ColumnLayout {
                                id: ethDrawerLayout
                                anchors.fill: parent
                                anchors.margins: Tokens.padding.medium
                                spacing: Tokens.spacing.small

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Tokens.spacing.small

                                    MaterialIcon {
                                        text: Nmcli.activeEthernet ? "settings_ethernet" : "lan"
                                        fontStyle: Tokens.font.icon.small
                                        color: Nmcli.activeEthernet ? Colours.palette.m3primary : Colours.palette.m3outline
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: Tr.tr("Ethernet")
                                        font: Tokens.font.label.large
                                    }

                                    StyledText {
                                        text: Nmcli.activeEthernet ? Tr.tr("Connected") : Tr.tr("Disconnected")
                                        color: Nmcli.activeEthernet ? Colours.palette.m3primary : Colours.palette.m3outline
                                        font: Tokens.font.label.small
                                    }
                                }

                                StyledText {
                                    visible: !!Nmcli.activeEthernet
                                    Layout.fillWidth: true
                                    text: Nmcli.activeEthernet ? (Nmcli.activeEthernet.iface + " • " + (Nmcli.ethernetSpeed || "1000 Mb/s") + (Nmcli.ethernetDeviceDetails?.ip ? (" • IP: " + Nmcli.ethernetDeviceDetails.ip) : "")) : ""
                                    font: Tokens.font.body.small
                                    color: Colours.palette.m3onSurfaceVariant
                                }

                                RowButton {
                                    visible: Nmcli.hasAvailableEthernet
                                    icon: "info"
                                    text: Tr.tr("Ethernet Details")
                                    trailingIcon: "chevron_right"
                                    onClicked: {
                                        root.sideDrawerOpen = false;
                                        root.nState.openSubPage(1);
                                    }
                                }
                            }
                        }

                        // --- Wi-Fi Actions ---
                        StyledRect {
                            Layout.fillWidth: true
                            implicitHeight: wifiDrawerLayout.implicitHeight + Tokens.padding.medium * 2
                            radius: Tokens.rounding.medium
                            color: Colours.tPalette.m3surfaceContainer

                            ColumnLayout {
                                id: wifiDrawerLayout
                                anchors.fill: parent
                                anchors.margins: Tokens.padding.medium
                                spacing: Tokens.spacing.extraSmall

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Tokens.spacing.small

                                    MaterialIcon {
                                        text: "wifi"
                                        fontStyle: Tokens.font.icon.small
                                        color: Colours.palette.m3primary
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: Tr.tr("Wi-Fi Actions")
                                        font: Tokens.font.label.large
                                    }
                                }

                                RowButton {
                                    icon: "expand_content"
                                    text: Tr.tr("Show All Wi-Fi Networks (%1)").arg(Nmcli.networks.length)
                                    trailingIcon: "chevron_right"
                                    onClicked: {
                                        root.sideDrawerOpen = false;
                                        root.nState.openSubPage(5);
                                    }
                                }

                                RowButton {
                                    icon: "bookmark"
                                    text: Tr.tr("Saved Wi-Fi Networks")
                                    trailingIcon: "chevron_right"
                                    onClicked: {
                                        root.sideDrawerOpen = false;
                                        root.nState.openSubPage(6);
                                    }
                                }

                                RowButton {
                                    icon: "add"
                                    text: Tr.tr("Add Hidden / New Wi-Fi")
                                    trailingIcon: "chevron_right"
                                    onClicked: {
                                        root.sideDrawerOpen = false;
                                        root.nState.openSubPage(2);
                                    }
                                }
                            }
                        }

                        // --- Bluetooth Actions ---
                        StyledRect {
                            Layout.fillWidth: true
                            implicitHeight: btDrawerLayout.implicitHeight + Tokens.padding.medium * 2
                            radius: Tokens.rounding.medium
                            color: Colours.tPalette.m3surfaceContainer

                            ColumnLayout {
                                id: btDrawerLayout
                                anchors.fill: parent
                                anchors.margins: Tokens.padding.medium
                                spacing: Tokens.spacing.extraSmall

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Tokens.spacing.small

                                    MaterialIcon {
                                        text: "bluetooth"
                                        fontStyle: Tokens.font.icon.small
                                        color: Colours.palette.m3secondary
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: Tr.tr("Bluetooth Actions")
                                        font: Tokens.font.label.large
                                    }

                                    StyledText {
                                        text: styleShell.netStore.btPower ? Tr.tr("Enabled") : Tr.tr("Disabled")
                                        color: styleShell.netStore.btPower ? Colours.palette.m3primary : Colours.palette.m3outline
                                        font: Tokens.font.label.small
                                    }
                                }

                                RowButton {
                                    icon: "bluetooth_searching"
                                    text: Tr.tr("Pair New Bluetooth Device")
                                    trailingIcon: "chevron_right"
                                    onClicked: {
                                        root.sideDrawerOpen = false;
                                        root.nState.networkBluetoothAdapter = styleShell.netStore.adapter;
                                        root.nState.openSubPage(8);
                                    }
                                }
                            }
                        }

                        // --- VPN Quick Actions ---
                        StyledRect {
                            Layout.fillWidth: true
                            implicitHeight: vpnDrawerLayout.implicitHeight + Tokens.padding.medium * 2
                            radius: Tokens.rounding.medium
                            color: Colours.tPalette.m3surfaceContainer

                            ColumnLayout {
                                id: vpnDrawerLayout
                                anchors.fill: parent
                                anchors.margins: Tokens.padding.medium
                                spacing: Tokens.spacing.extraSmall

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: Tokens.spacing.small

                                    MaterialIcon {
                                        text: "vpn_key"
                                        fontStyle: Tokens.font.icon.small
                                        color: Colours.palette.m3tertiary
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: Tr.tr("VPN Connections")
                                        font: Tokens.font.label.large
                                    }

                                    StyledText {
                                        text: VPN.connected ? Tr.tr("Connected") : Tr.tr("Disconnected")
                                        color: VPN.connected ? Colours.palette.m3primary : Colours.palette.m3outline
                                        font: Tokens.font.label.small
                                    }
                                }

                                RowButton {
                                    icon: "add"
                                    text: Tr.tr("Add VPN Profile")
                                    trailingIcon: "chevron_right"
                                    onClicked: {
                                        root.sideDrawerOpen = false;
                                        root.nState.openSubPage(4);
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // CLASSIC NORMAL VIEW (Fallback / Alternative)
        // =====================================================================
        RowButton {
            visible: !root.gargantuaView
            Layout.topMargin: Nmcli.hasAvailableEthernet ? Tokens.spacing.large : 0
            first: true
            icon: "travel_explore"
            text: Tr.tr("Switch back to Orbit View (Gargantua)")
            trailingIcon: "swap_horiz"
            onClicked: root.gargantuaView = true
        }

        Loader {
            Layout.fillWidth: true
            active: !root.gargantuaView && Nmcli.hasAvailableEthernet
            visible: active
            asynchronous: true

            sourceComponent: EthernetSection {
                nState: root.nState
                cappedWidth: root.cappedWidth
            }
        }

        ToggleRow {
            visible: !root.gargantuaView
            text: Tr.tr("Wi-Fi")
            font: Tokens.font.body.medium
            horizontalPadding: Tokens.padding.largeIncreased
            checked: Nmcli.wifiEnabled
            onToggled: Nmcli.enableWifi(checked)
        }

        NetworkList {
            visible: !root.gargantuaView
            Layout.bottomMargin: !root.gargantuaView && Nmcli.wifiEnabled && Nmcli.networks.length > GlobalConfig.nexus.maxNetworksShown ? 0 : -parent.spacing
            nState: root.nState
            limit: GlobalConfig.nexus.maxNetworksShown

            Behavior on Layout.bottomMargin {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }

        RowButton {
            visible: !root.gargantuaView
            Layout.preferredHeight: !root.gargantuaView && Nmcli.wifiEnabled && Nmcli.networks.length > GlobalConfig.nexus.maxNetworksShown ? implicitHeight : 0
            clip: true

            icon: "expand_content"
            text: Tr.tr("Show all networks (%1)").arg(Nmcli.networks.length)
            trailingIcon: "chevron_right"
            onClicked: root.nState.openSubPage(5)

            Behavior on Layout.preferredHeight {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }

        RowButton {
            visible: !root.gargantuaView
            icon: "bookmark"
            text: Tr.tr("Saved networks")
            trailingIcon: "chevron_right"
            onClicked: root.nState.openSubPage(6)
        }

        RowButton {
            visible: !root.gargantuaView
            icon: "add"
            text: Tr.tr("Add network")
            disabled: !Nmcli.wifiEnabled
            onClicked: root.nState.openSubPage(2)
        }

        // Bluetooth section in Classic View
        ToggleRow {
            visible: !root.gargantuaView
            Layout.topMargin: Tokens.spacing.large
            Layout.fillWidth: true
            first: true
            text: Tr.tr("Bluetooth")
            font: Tokens.font.body.medium
            horizontalPadding: Tokens.padding.largeIncreased
            checked: Bluetooth.defaultAdapter?.enabled ?? false
            onToggled: {
                if (Bluetooth.defaultAdapter)
                    Bluetooth.defaultAdapter.enabled = checked;
            }
        }

        // VPN Section in Classic View
        ToggleRow {
            visible: !root.gargantuaView
            Layout.topMargin: Tokens.spacing.large
            Layout.fillWidth: true
            first: true
            text: Tr.tr("VPN")
            font: Tokens.font.body.medium
            horizontalPadding: Tokens.padding.largeIncreased
            checked: VPN.connected
            disabled: VPN.connecting || VPN.disconnecting || VPN.providers.length === 0
            onToggled: VPN.toggle()

            Timer {
                running: root.visible && !root.gargantuaView
                repeat: true
                triggeredOnStart: true
                interval: 5000
                onTriggered: {
                    VPN.checkStatus();
                    if (VPN.connected)
                        VPN.refreshStats();
                }
            }
        }

        ItemList {
            id: providerList
            visible: !root.gargantuaView
            showList: !root.gargantuaView
            placeholderIcon: "add_circle"
            placeholderText: Tr.tr("No VPN providers configured")

            model: ScriptModel {
                values: [...VPN.providers]
            }

            delegate: Item {
                id: provider

                required property var modelData
                required property int index
                readonly property bool isSelected: modelData.id === VPN.selectedProvider
                readonly property bool isConnected: isSelected && VPN.connected

                anchors.left: providerList.list.contentItem.left
                anchors.right: providerList.list.contentItem.right
                implicitHeight: providerLayout.implicitHeight + providerLayout.anchors.margins * 2

                StateLayer {
                    disabled: provider.isSelected
                    radius: Tokens.rounding.extraSmall
                    onClicked: {
                        if (!provider.isSelected)
                            VPN.setActiveProvider(provider.index);
                    }
                }

                RowLayout {
                    id: providerLayout
                    anchors.fill: parent
                    anchors.margins: Tokens.padding.medium
                    anchors.leftMargin: Tokens.padding.largeIncreased
                    anchors.rightMargin: Tokens.padding.medium
                    spacing: Tokens.spacing.medium

                    StyledRect {
                        implicitWidth: implicitHeight
                        implicitHeight: providerIcon.implicitHeight + Tokens.padding.small * 2
                        radius: Tokens.rounding.full
                        color: provider.isConnected ? Colours.palette.m3primaryContainer : provider.isSelected ? Colours.palette.m3secondaryContainer : Colours.palette.m3surfaceContainerHighest

                        MaterialIcon {
                            id: providerIcon
                            anchors.centerIn: parent
                            text: provider.isConnected || provider.isSelected ? "vpn_key" : "vpn_key_off"
                            fill: provider.isConnected ? 1 : 0
                            color: provider.isConnected ? Colours.palette.m3onPrimaryContainer : provider.isSelected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                            fontStyle: Tokens.font.icon.medium
                            animate: true
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: provider.modelData.displayName || provider.modelData.name
                            font: Tokens.font.body.medium
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: {
                                if (!provider.isSelected)
                                    return Tr.tr("Tap to select");
                                if (VPN.connecting)
                                    return Tr.tr("Connecting...");
                                if (VPN.disconnecting)
                                    return Tr.tr("Disconnecting...");
                                if (VPN.connected)
                                    return Tr.tr("Connected");
                                return Tr.tr("Disconnected");
                            }
                            font: Tokens.font.body.small
                            color: Colours.palette.m3onSurfaceVariant
                        }
                    }
                }
            }
        }

        RowButton {
            visible: !root.gargantuaView
            last: true
            icon: "add"
            text: Tr.tr("Add VPN provider")
            onClicked: root.nState.openSubPage(4)
        }
    }
}
