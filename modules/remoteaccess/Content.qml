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

Rectangle {
    id: root

    property int tabIndex: 0
    property bool active
    property bool busy
    property bool authBusy
    property var tailscale: ({})
    property var sunshine: ({})
    property var boot: ({})
    property var mobile: ({})
    property var detectedPorts: []
    property bool mobileSynced: false
    property string selectedProto: "webdav"
    property string loginQrUri: ""
    property string loginUrl: ""
    property string selectedPairingId: ""
    property string statusMessage: Tr.tr("Checking Tailscale and Sunshine…")
    property string errorText: ""

    readonly property bool tsConnected: (tailscale.backendState ?? "") === "Running"
    readonly property string tsIp: tailscale.ip ?? ""
    readonly property string tsHost: tailscale.magicDns || tailscale.hostName || "Akashic-Records"
    readonly property var tsPeers: tailscale.peers ?? []
    readonly property bool sunRunning: Boolean(sunshine.active)
    readonly property var pairedClients: sunshine.pairedClients ?? []
    readonly property var pendingPairings: sunshine.pendingPairings ?? []
    readonly property bool autoLoginOn: Boolean(boot.autoLoginEnabled)
    readonly property bool bootLockOn: Boolean(boot.bootLockEnabled)
    readonly property bool headlessFallbackOn: Boolean(boot.headlessFallbackEnabled)
    readonly property bool headlessActive: Boolean(boot.headlessActive)
    readonly property bool sleepDisabled: Boolean(boot.sleepDisabled)
    readonly property bool mobileMounted: Boolean(mobile.mounted)
    readonly property string mobileMountDir: mobile.mountDir ?? ""
    readonly property bool thunarVisible: Boolean(mobile.thunarVisible)
    readonly property bool allReady: tsConnected && sunRunning

    signal closeRequested()

    function selectMobileProto(proto: string): void {
        root.selectedProto = proto;
        const defaults = { webdav: "8080", sftp: "2222", ftp: "2121", smb: "445" };
        mobilePortInput.text = defaults[proto] ?? "8080";
    }

    function submitMountMobile(): void {
        const host = mobileHostInput.text.trim();
        if (!host) {
            root.errorText = Tr.tr("Select a Tailscale device or enter its IP first.");
            return;
        }
        const payload = JSON.stringify({
            host: host,
            proto: root.selectedProto,
            port: parseInt(mobilePortInput.text.trim(), 10) || 8080,
            user: mobileUserInput.text.trim(),
            password: mobilePassInput.text
        });
        runAction(["--mount-mobile", payload], false, Tr.tr("Mounting ~/MobileDrive…"));
    }

    function refresh(): void {
        if (statusProc.running)
            return;
        statusProc.command = ["python3", Quickshell.shellPath("scripts/remote-access.py"), "--status"];
        statusProc.running = true;
    }

    function runAction(args: var, requireRoot: bool, pendingMsg: string): void {
        if (actionProc.running)
            return;
        root.busy = true;
        root.authBusy = requireRoot;
        root.errorText = "";
        if (pendingMsg)
            root.statusMessage = pendingMsg;
        const script = Quickshell.shellPath("scripts/remote-access.py");
        actionProc.command = requireRoot ? ["pkexec", "python3", script, ...args] : ["python3", script, ...args];
        actionProc.running = true;
    }

    function submitPairing(): void {
        const pin = pinInput.text.trim();
        if (!/^\d{4}$/.test(pin)) {
            root.errorText = Tr.tr("Enter the 4-digit PIN displayed in Moonlight.");
            return;
        }
        const pid = root.selectedPairingId || (root.pendingPairings.length > 0 ? root.pendingPairings[0].id : "");
        const payload = JSON.stringify({
            pairing_id: pid,
            pin: pin,
            name: deviceNameInput.text.trim() || "Moonlight Device"
        });
        runAction(["--pair", payload], false, Tr.tr("Pairing Moonlight device…"));
    }

    color: Colours.palette.m3surfaceContainer
    clip: true
    focus: active

    Keys.onEscapePressed: event => {
        root.closeRequested();
        event.accepted = true;
    }

    onActiveChanged: {
        if (active) {
            root.errorText = "";
            root.forceActiveFocus();
            root.refresh();
        } else {
            pollTimer.stop();
        }
    }

    Process {
        id: statusProc

        stdout: StdioCollector {
            onStreamFinished: {
                const raw = text.trim();
                if (!raw)
                    return;
                try {
                    const data = JSON.parse(raw);
                    root.tailscale = data.tailscale ?? {};
                    root.sunshine = data.sunshine ?? {};
                    root.boot = data.boot ?? {};
                    root.mobile = data.mobile ?? {};

                    if (!root.mobileSynced) {
                        root.mobileSynced = true;
                        root.selectedProto = root.mobile.proto || "webdav";
                        mobilePortInput.text = String(root.mobile.port ?? 8080);
                        mobileUserInput.text = root.mobile.user ?? "";
                        if (root.mobile.host) {
                            mobileHostInput.text = root.mobile.host;
                        } else if (root.tsPeers.length > 0) {
                            const phone = root.tsPeers.find(p => /android|ios/i.test(p.os ?? "") && p.online) ?? root.tsPeers.find(p => p.online) ?? root.tsPeers[0];
                            if (phone?.ip)
                                mobileHostInput.text = phone.ip;
                        }
                    }

                    if (root.tailscale.authUrl)
                        root.loginUrl = root.tailscale.authUrl;
                    if (root.tailscale.qrDataUri)
                        root.loginQrUri = root.tailscale.qrDataUri;
                    if (root.tsConnected) {
                        root.loginUrl = "";
                        root.loginQrUri = "";
                    }

                    const pending = root.pendingPairings;
                    if (pending.length > 0 && !pending.some(p => p.id === root.selectedPairingId))
                        root.selectedPairingId = pending[0].id;
                    else if (pending.length === 0)
                        root.selectedPairingId = "";

                    if (!root.busy) {
                        if (root.tsConnected && root.sunRunning)
                            root.statusMessage = Tr.tr("Ready anywhere · %1").arg(root.tsIp || root.tsHost);
                        else if (!root.tsConnected)
                            root.statusMessage = Tr.tr("Sign in to Tailscale to enable remote connections");
                        else
                            root.statusMessage = Tr.tr("Start Sunshine to enable Moonlight streaming");
                    }
                } catch (err) {
                    root.errorText = Tr.tr("Failed to read remote access status: %1").arg(String(err));
                }
            }
        }
    }

    Process {
        id: actionProc

        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onExited: exitCode => {
            const wasAuth = root.authBusy;
            root.busy = false;
            root.authBusy = false;
            const outRaw = actionProc.stdout.text.trim();
            const errRaw = actionProc.stderr.text.trim();

            if (exitCode !== 0) {
                let msg = "";
                if (errRaw) {
                    try {
                        const parsed = JSON.parse(errRaw.split("\n").pop());
                        msg = parsed.error ?? "";
                    } catch (e) {
                        msg = errRaw;
                    }
                }
                root.errorText = msg || (wasAuth ? Tr.tr("Administrator authentication cancelled or failed.") : Tr.tr("Remote action failed."));
                root.refresh();
                if (root.active)
                    root.forceActiveFocus();
                return;
            }

            if (outRaw) {
                try {
                    const res = JSON.parse(outRaw);
                    if (res.authUrl) {
                        root.loginUrl = res.authUrl;
                        if (res.qrDataUri)
                            root.loginQrUri = res.qrDataUri;
                        Quickshell.execDetached(["wl-copy", res.authUrl]);
                    }
                    if (Array.isArray(res.detected)) {
                        root.detectedPorts = res.detected;
                        if (res.detected.length > 0) {
                            root.selectedProto = res.detected[0].proto;
                            mobilePortInput.text = String(res.detected[0].port);
                        } else {
                            root.errorText = Tr.tr("No storage server detected on %1. Enable WebDAV/SFTP on your phone first.").arg(res.host ?? "");
                        }
                    }
                } catch (e) {
                }
            }

            if (pinInput.text.trim() !== "")
                pinInput.text = "";
            if (deviceNameInput.text.trim() !== "")
                deviceNameInput.text = "";

            root.statusMessage = Tr.tr("Updated successfully");
            root.refresh();
            if (root.active)
                root.forceActiveFocus();
        }
    }

    Timer {
        id: pollTimer

        interval: 2500
        repeat: true
        running: root.active && !root.busy
        onTriggered: root.refresh()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 14

        // Header bar
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 44
                Layout.minimumWidth: 44
                Layout.preferredHeight: 44
                radius: 12
                color: root.allReady ? Colours.palette.m3primaryContainer : Colours.palette.m3tertiaryContainer

                MaterialIcon {
                    anchors.centerIn: parent
                    text: "cast_connected"
                    color: root.allReady ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onTertiaryContainer
                    fontStyle: Tokens.font.icon.medium
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 2

                StyledText {
                    Layout.fillWidth: true
                    text: Tr.tr("Remote Access")
                    font: Tokens.font.headline.small
                    color: Colours.palette.m3onSurface
                    elide: Text.ElideRight
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        width: 7
                        height: 7
                        radius: 4
                        color: root.allReady ? Colours.palette.m3primary : Colours.palette.m3tertiary
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: root.statusMessage
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSurfaceVariant
                        elide: Text.ElideRight
                    }
                }
            }

            MiniStatusPill {
                label: Tr.tr("Tailscale")
                online: root.tsConnected
                onClicked: root.tabIndex = 0
            }

            MiniStatusPill {
                label: Tr.tr("Sunshine")
                online: root.sunRunning
                onClicked: root.tabIndex = 0
            }

            MiniStatusPill {
                label: Tr.tr("No Sleep")
                online: root.sleepDisabled
                onClicked: root.tabIndex = 1
            }

            IconActionBtn {
                icon: "refresh"
                enabled: !root.busy
                onClicked: root.refresh()
            }

            IconActionBtn {
                icon: "close"
                onClicked: root.closeRequested()
            }
        }

        // Segmented pill tabs
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 46
            radius: 23
            color: Colours.palette.m3surfaceContainerLow
            border.width: 1
            border.color: Colours.palette.m3outlineVariant
            clip: true

            RowLayout {
                anchors.fill: parent
                anchors.margins: 4
                spacing: 4

                TabBtn {
                    tabId: 0
                    icon: "hub"
                    label: Tr.tr("Overview")
                }

                TabBtn {
                    tabId: 1
                    icon: "power_settings_new"
                    label: Tr.tr("Boot & Power")
                }

                TabBtn {
                    tabId: 2
                    icon: "usb"
                    label: Tr.tr("Phone Drive")
                    badge: root.mobileMounted ? "ON" : ""
                }
            }
        }

        // Error banner
        Rectangle {
            visible: root.errorText !== ""
            Layout.fillWidth: true
            Layout.preferredHeight: errorRow.implicitHeight + 16
            radius: 12
            color: Colours.palette.m3errorContainer
            clip: true

            RowLayout {
                id: errorRow

                anchors.fill: parent
                anchors.margins: 10
                spacing: 8

                MaterialIcon {
                    text: "error"
                    color: Colours.palette.m3onErrorContainer
                    fontStyle: Tokens.font.icon.small
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: root.errorText
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onErrorContainer
                    wrapMode: Text.WordWrap
                }
            }
        }

        // Tab views (each strictly clipped and bounded inside remaining height)
        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            currentIndex: root.tabIndex

            // ── Tab 0: Overview ──────────────────────────────────────────────────
            ColumnLayout {
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 0
                    spacing: 14

                    // Left card: Tailscale Mesh
                    PanelCard {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: 1
                        title: Tr.tr("Tailscale Mesh")
                        icon: "public"
                        accent: Colours.palette.m3primary
                        badgeLabel: root.tsConnected ? Tr.tr("Connected") : (root.tailscale.backendState ?? Tr.tr("Offline"))
                        badgeActive: root.tsConnected

                        // Big IP readout
                        Rectangle {
                            visible: root.tsConnected
                            Layout.fillWidth: true
                            Layout.preferredHeight: 74
                            radius: 12
                            color: Colours.palette.m3primaryContainer
                            clip: true

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 10
                                spacing: 10

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    spacing: 1

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: root.tsIp || "—"
                                        font: Tokens.font.headline.small
                                        color: Colours.palette.m3onPrimaryContainer
                                        elide: Text.ElideRight
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        text: root.tsHost
                                        font: Tokens.font.mono.small
                                        color: Colours.palette.m3onPrimaryContainer
                                        elide: Text.ElideMiddle
                                    }
                                }

                                ActionBtn {
                                    text: Tr.tr("Copy")
                                    icon: "content_copy"
                                    primary: true
                                    onClicked: {
                                        Quickshell.execDetached(["wl-copy", root.tsIp]);
                                        root.statusMessage = Tr.tr("Copied %1").arg(root.tsIp);
                                    }
                                }
                            }
                        }

                        // Offline sign-in box
                        Rectangle {
                            visible: !root.tsConnected
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.max(108, qrContent.implicitHeight + 24)
                            radius: 12
                            color: Colours.palette.m3surfaceContainerHigh
                            clip: true

                            RowLayout {
                                id: qrContent

                                anchors.fill: parent
                                anchors.margins: 12
                                spacing: 12

                                Rectangle {
                                    visible: root.loginQrUri !== ""
                                    Layout.preferredWidth: 84
                                    Layout.minimumWidth: 84
                                    Layout.preferredHeight: 84
                                    radius: 8
                                    color: "#ffffff"

                                    Image {
                                        anchors.fill: parent
                                        anchors.margins: 4
                                        source: root.loginQrUri
                                        smooth: false
                                        fillMode: Image.PreserveAspectFit
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    spacing: 8

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: root.loginUrl ? Tr.tr("Scan QR or open the login link:") : Tr.tr("Sign in to link this PC over encrypted WireGuard.")
                                        font: Tokens.font.body.small
                                        color: Colours.palette.m3onSurfaceVariant
                                        wrapMode: Text.WordWrap
                                    }

                                    ActionBtn {
                                        visible: !root.loginUrl
                                        text: Tr.tr("Sign In")
                                        icon: "login"
                                        primary: true
                                        enabled: !root.busy
                                        onClicked: root.runAction(["--tailscale-up"], false, Tr.tr("Preparing Tailscale sign-in…"))
                                    }

                                    ActionBtn {
                                        visible: root.loginUrl !== ""
                                        text: Tr.tr("Open Link")
                                        icon: "open_in_new"
                                        primary: true
                                        onClicked: Qt.openUrlExternally(root.loginUrl)
                                    }
                                }
                            }
                        }

                        StyledText {
                            visible: root.tsPeers.length > 0
                            Layout.fillWidth: true
                            text: Tr.tr("Devices on your network")
                            font: Tokens.font.label.medium
                            color: Colours.palette.m3onSurfaceVariant
                        }

                        Flow {
                            id: peersFlow

                            visible: root.tsPeers.length > 0
                            Layout.fillWidth: true
                            spacing: 8

                            Repeater {
                                model: root.tsPeers

                                delegate: Rectangle {
                                    id: peerPill

                                    required property var modelData

                                    width: Math.min(peersFlow.width, peerRow.implicitWidth + 24)
                                    height: 32
                                    radius: 16
                                    color: Colours.palette.m3surfaceContainerHighest
                                    clip: true

                                    RowLayout {
                                        id: peerRow

                                        anchors.centerIn: parent
                                        width: Math.min(implicitWidth, parent.width - 16)
                                        spacing: 6

                                        Rectangle {
                                            width: 7
                                            height: 7
                                            radius: 4
                                            color: peerPill.modelData.online ? Colours.palette.m3primary : Colours.palette.m3outline
                                        }
                                        MaterialIcon {
                                            text: /android|ios/i.test(peerPill.modelData.os ?? "") ? "smartphone" : "computer"
                                            color: Colours.palette.m3onSurface
                                            fontStyle: Tokens.font.icon.small
                                        }
                                        StyledText {
                                            Layout.fillWidth: true
                                            text: peerPill.modelData.name
                                            font: Tokens.font.label.medium
                                            color: Colours.palette.m3onSurface
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }
                        }

                        Item {
                            Layout.fillHeight: true
                        }

                        RowLayout {
                            Layout.fillWidth: true

                            Item {
                                Layout.fillWidth: true
                            }

                            ActionBtn {
                                visible: root.tsConnected
                                text: Tr.tr("Disconnect")
                                icon: "link_off"
                                enabled: !root.busy
                                onClicked: root.runAction(["--tailscale-down"], false, Tr.tr("Disconnecting Tailscale…"))
                            }
                        }
                    }

                    // Right card: Sunshine NVENC Stream
                    PanelCard {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: 1
                        title: Tr.tr("Sunshine Stream")
                        icon: "sports_esports"
                        accent: Colours.palette.m3secondary
                        badgeLabel: root.sunRunning ? Tr.tr("NVENC Active") : Tr.tr("Stopped")
                        badgeActive: root.sunRunning

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 68
                            radius: 12
                            color: Colours.palette.m3surfaceContainerHigh
                            clip: true

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 10
                                spacing: 8

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    spacing: 2

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: root.sunshine.encoder ?? "RTX 4070 NVENC"
                                        font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
                                        color: Colours.palette.m3onSurface
                                        elide: Text.ElideRight
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        text: root.pendingPairings.length > 0
                                            ? Tr.tr("%1 pairing request waiting").arg(root.pendingPairings.length)
                                            : Tr.tr("User: %1 · Port 47990").arg(root.sunshine.credsUser ?? "ouroborus")
                                        font: Tokens.font.body.small
                                        color: root.pendingPairings.length > 0 ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                                        elide: Text.ElideRight
                                    }
                                }

                                ActionBtn {
                                    text: root.sunRunning ? Tr.tr("Restart") : Tr.tr("Start")
                                    icon: root.sunRunning ? "restart_alt" : "play_arrow"
                                    enabled: !root.busy
                                    onClicked: root.runAction(["--sunshine", root.sunRunning ? "restart" : "start"], false, Tr.tr("Updating Sunshine…"))
                                }

                                IconActionBtn {
                                    icon: "open_in_new"
                                    onClicked: Qt.openUrlExternally("https://localhost:47990")
                                }
                            }
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: Tr.tr("Pair Moonlight Device")
                            font: Tokens.font.label.medium
                            color: root.pendingPairings.length > 0 ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            StyledTextField {
                                id: pinInput

                                Layout.preferredWidth: 88
                                Layout.minimumWidth: 72
                                horizontalPadding: 12
                                verticalPadding: 8
                                placeholderText: Tr.tr("PIN")
                                maximumLength: 4
                                onAccepted: root.submitPairing()
                            }

                            StyledTextField {
                                id: deviceNameInput

                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                horizontalPadding: 12
                                verticalPadding: 8
                                placeholderText: Tr.tr("Device name")
                                onAccepted: root.submitPairing()
                            }

                            ActionBtn {
                                text: Tr.tr("Pair")
                                icon: "phonelink_setup"
                                primary: root.pendingPairings.length > 0
                                enabled: !root.busy && root.sunRunning
                                onClicked: root.submitPairing()
                            }
                        }

                        StyledText {
                            visible: root.pairedClients.length > 0
                            Layout.fillWidth: true
                            text: Tr.tr("Paired Devices")
                            font: Tokens.font.label.medium
                            color: Colours.palette.m3onSurfaceVariant
                        }

                        Flow {
                            id: clientsFlow

                            visible: root.pairedClients.length > 0
                            Layout.fillWidth: true
                            spacing: 8

                            Repeater {
                                model: root.pairedClients

                                delegate: Rectangle {
                                    id: devChip

                                    required property var modelData

                                    width: Math.min(clientsFlow.width, devRow.implicitWidth + 28)
                                    height: 34
                                    radius: 17
                                    color: Colours.palette.m3surfaceContainerHighest
                                    clip: true

                                    RowLayout {
                                        id: devRow

                                        anchors.centerIn: parent
                                        spacing: 6

                                        MaterialIcon {
                                            text: "devices"
                                            color: Colours.palette.m3onSurface
                                            fontStyle: Tokens.font.icon.small
                                        }
                                        StyledText {
                                            text: devChip.modelData.name || Tr.tr("Device")
                                            font: Tokens.font.label.medium
                                            color: Colours.palette.m3onSurface
                                            elide: Text.ElideRight
                                        }
                                        Rectangle {
                                            width: 22
                                            height: 22
                                            radius: 11
                                            color: "transparent"

                                            MaterialIcon {
                                                anchors.centerIn: parent
                                                text: "close"
                                                color: Colours.palette.m3onSurfaceVariant
                                                fontStyle: Tokens.font.icon.small
                                            }

                                            TapHandler {
                                                onTapped: root.runAction(["--unpair", JSON.stringify({ uuid: devChip.modelData.uuid })], false, Tr.tr("Unpairing device…"))
                                            }

                                            HoverHandler {
                                                cursorShape: Qt.PointingHandCursor
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Item {
                            Layout.fillHeight: true
                        }
                    }
                }

                // Bottom quick status tiles (fixed clean height)
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 62
                    spacing: 12

                    QuickTile {
                        icon: "power_settings_new"
                        label: Tr.tr("Auto-Boot Login")
                        value: root.autoLoginOn ? Tr.tr("Enabled") : Tr.tr("Manual")
                        active: root.autoLoginOn
                        onClicked: root.tabIndex = 1
                    }

                    QuickTile {
                        icon: "lock"
                        label: Tr.tr("Boot Lockscreen")
                        value: root.bootLockOn ? Tr.tr("Locked + Keyring") : Tr.tr("Off")
                        active: root.bootLockOn
                        onClicked: root.tabIndex = 1
                    }

                    QuickTile {
                        icon: "bedtime_off"
                        label: Tr.tr("System Sleep")
                        value: root.sleepDisabled ? Tr.tr("Disabled") : Tr.tr("Allowed")
                        active: root.sleepDisabled
                        onClicked: root.tabIndex = 1
                    }

                    QuickTile {
                        icon: "usb"
                        label: Tr.tr("Phone Drive")
                        value: root.mobileMounted ? Tr.tr("Mounted") : Tr.tr("Idle")
                        active: root.mobileMounted
                        onClicked: root.tabIndex = 2
                    }
                }
            }

            // ── Tab 1: Boot & Power ──────────────────────────────────────────────
            Flickable {
                clip: true
                contentWidth: width
                contentHeight: bootCol.implicitHeight + 4
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: bootCol

                    width: parent.width
                    spacing: 14

                    AutoPanelCard {
                        Layout.fillWidth: true
                        title: Tr.tr("SmartLife Unattended Boot & Sleep Guard")
                        icon: "power_settings_new"
                        accent: Colours.palette.m3tertiary
                        badgeLabel: root.sleepDisabled ? Tr.tr("Always Reachable") : Tr.tr("Sleep Enabled")
                        badgeActive: root.sleepDisabled

                        ToggleRow {
                            icon: "login"
                            title: Tr.tr("Unattended Power-On Boot (Auto-Login)")
                            desc: Tr.tr("Logs straight into Hyprland on power-on so Tailscale & Sunshine start with no one home.")
                            checked: root.autoLoginOn
                            enabled: !root.busy
                            onToggled: nextVal => root.runAction(["--set-autologin", nextVal ? "on" : "off"], true, Tr.tr("Updating unattended boot…"))
                        }

                        RowDivider {}

                        ToggleRow {
                            icon: "lock"
                            title: Tr.tr("Lock Session on Boot (with Keyring Unlock)")
                            desc: Tr.tr("Locks the desktop immediately after boot. Typing your password unlocks both Hyprland and gnome-keyring.")
                            checked: root.bootLockOn
                            enabled: !root.busy
                            onToggled: nextVal => root.runAction(["--set-bootlock", nextVal ? "on" : "off"], false, "")
                        }

                        RowDivider {}

                        ToggleRow {
                            icon: "bedtime_off"
                            title: Tr.tr("Disable System Sleep / Suspend / Hibernate")
                            desc: Tr.tr("Masks systemd sleep targets so Tailscale & Moonlight stay alive indefinitely. Shutdown and Reboot still work.")
                            checked: root.sleepDisabled
                            enabled: !root.busy
                            onToggled: nextVal => root.runAction(["--set-sleep-disabled", nextVal ? "on" : "off"], true, Tr.tr("Updating sleep policy…"))
                        }
                    }

                    AutoPanelCard {
                        Layout.fillWidth: true
                        title: Tr.tr("Virtual Display Fallback")
                        icon: "monitor"
                        accent: Colours.palette.m3secondary
                        badgeLabel: root.headlessActive ? Tr.tr("HEADLESS-1 Active") : Tr.tr("Standby")
                        badgeActive: root.headlessActive

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 2

                                StyledText {
                                    Layout.fillWidth: true
                                    text: root.headlessActive
                                        ? Tr.tr("Virtual 1920×1080 @ 100Hz monitor is active")
                                        : Tr.tr("Auto-creates a 1080p virtual display if your monitor is off")
                                    font: Tokens.font.body.medium
                                    color: Colours.palette.m3onSurface
                                    elide: Text.ElideRight
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: Tr.tr("Prevents black screens in Moonlight when your physical display is powered down.")
                                    font: Tokens.font.body.small
                                    color: Colours.palette.m3onSurfaceVariant
                                    wrapMode: Text.WordWrap
                                }
                            }

                            ActionBtn {
                                text: root.headlessActive ? Tr.tr("Remove Virtual") : Tr.tr("Create Virtual")
                                icon: root.headlessActive ? "desktop_access_disabled" : "add_to_queue"
                                enabled: !root.busy
                                onClicked: root.runAction([root.headlessActive ? "--remove-headless" : "--create-headless"], false, Tr.tr("Updating virtual display…"))
                            }

                            StyledSwitch {
                                checked: root.headlessFallbackOn
                                disabled: root.busy
                                onClicked: root.runAction(["--set-headless-fallback", checked ? "on" : "off"], false, "")
                            }
                        }
                    }
                }
            }

            // ── Tab 2: Phone Drive ───────────────────────────────────────────────
            Flickable {
                clip: true
                contentWidth: width
                contentHeight: driveCol.implicitHeight + 4
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: driveCol

                    width: parent.width
                    spacing: 14

                    AutoPanelCard {
                        Layout.fillWidth: true
                        title: Tr.tr("Phone & USB OTG Virtual Drive")
                        icon: "usb"
                        accent: Colours.palette.m3primary
                        badgeLabel: root.mobileMounted ? Tr.tr("Mounted") : Tr.tr("On-Demand")
                        badgeActive: root.mobileMounted

                        StyledText {
                            Layout.fillWidth: true
                            text: Tr.tr("Mounts your phone and attached OTG pendrive virtually at ~/MobileDrive with zero local file copying.")
                            font: Tokens.font.body.small
                            color: Colours.palette.m3onSurfaceVariant
                            wrapMode: Text.WordWrap
                        }

                        Flow {
                            visible: root.tsPeers.length > 0
                            Layout.fillWidth: true
                            spacing: 8

                            Repeater {
                                model: root.tsPeers

                                delegate: ActionBtn {
                                    id: peerBtn

                                    required property var modelData

                                    text: `${modelData.name} · ${modelData.ip}`
                                    icon: /android|ios/i.test(modelData.os ?? "") ? "smartphone" : "computer"
                                    primary: mobileHostInput.text.trim() === (modelData.ip ?? "")
                                    onClicked: mobileHostInput.text = peerBtn.modelData.ip ?? ""
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            StyledTextField {
                                id: mobileHostInput

                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                horizontalPadding: 12
                                verticalPadding: 8
                                placeholderText: Tr.tr("Phone Tailscale IP (100.x.y.z)")
                            }

                            ActionBtn {
                                text: Tr.tr("Scan Phone")
                                icon: "radar"
                                primary: true
                                enabled: !root.busy && mobileHostInput.text.trim() !== ""
                                onClicked: root.runAction(["--probe-mobile", mobileHostInput.text.trim()], false, Tr.tr("Scanning phone file servers…"))
                            }
                        }

                        Flow {
                            visible: root.detectedPorts.length > 0
                            Layout.fillWidth: true
                            spacing: 8

                            Repeater {
                                model: root.detectedPorts

                                delegate: ActionBtn {
                                    id: detBtn

                                    required property var modelData

                                    text: `${modelData.label} :${modelData.port}`
                                    icon: "check_circle"
                                    primary: root.selectedProto === modelData.proto && mobilePortInput.text.trim() === String(modelData.port)
                                    onClicked: {
                                        root.selectedProto = detBtn.modelData.proto;
                                        mobilePortInput.text = String(detBtn.modelData.port);
                                    }
                                }
                            }
                        }

                        // Row 1: Protocol segmented bar + Port
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            Rectangle {
                                Layout.preferredHeight: 38
                                Layout.preferredWidth: protoRow.implicitWidth + 8
                                radius: 19
                                color: Colours.palette.m3surfaceContainerHighest

                                RowLayout {
                                    id: protoRow

                                    anchors.centerIn: parent
                                    spacing: 2

                                    Repeater {
                                        model: ["webdav", "sftp", "ftp", "smb"]

                                        delegate: Rectangle {
                                            id: pChip

                                            required property string modelData
                                            readonly property bool sel: root.selectedProto === modelData

                                            Layout.preferredHeight: 30
                                            Layout.preferredWidth: pText.implicitWidth + 22
                                            radius: 15
                                            color: pChip.sel ? Colours.palette.m3primary : "transparent"

                                            StyledText {
                                                id: pText

                                                anchors.centerIn: parent
                                                text: pChip.modelData.toUpperCase()
                                                font: Tokens.font.label.small
                                                color: pChip.sel ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                                            }

                                            TapHandler {
                                                onTapped: root.selectMobileProto(pChip.modelData)
                                            }

                                            HoverHandler {
                                                cursorShape: Qt.PointingHandCursor
                                            }
                                        }
                                    }
                                }
                            }

                            StyledTextField {
                                id: mobilePortInput

                                Layout.preferredWidth: 100
                                Layout.minimumWidth: 80
                                horizontalPadding: 12
                                verticalPadding: 8
                                placeholderText: Tr.tr("Port")
                            }

                            Item {
                                Layout.fillWidth: true
                            }
                        }

                        // Row 2: Credentials (never cramped!)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            StyledTextField {
                                id: mobileUserInput

                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                horizontalPadding: 12
                                verticalPadding: 8
                                placeholderText: Tr.tr("Username (optional)")
                            }

                            StyledTextField {
                                id: mobilePassInput

                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                horizontalPadding: 12
                                verticalPadding: 8
                                placeholderText: Tr.tr("Password (optional)")
                                echoMode: TextInput.Password
                            }
                        }
                    }

                    AutoPanelCard {
                        Layout.fillWidth: true
                        title: Tr.tr("Drive Controls & Thunar Guard")
                        icon: "folder_open"
                        accent: Colours.palette.m3secondary
                        badgeLabel: root.thunarVisible ? Tr.tr("Visible in Thunar") : Tr.tr("Hidden (Safe)")
                        badgeActive: root.thunarVisible

                        Flow {
                            Layout.fillWidth: true
                            spacing: 8

                            ActionBtn {
                                visible: !root.mobileMounted
                                text: Tr.tr("Mount ~/MobileDrive")
                                icon: "usb"
                                primary: true
                                enabled: !root.busy
                                onClicked: root.submitMountMobile()
                            }

                            ActionBtn {
                                visible: root.mobileMounted
                                text: Tr.tr("Open ~/MobileDrive")
                                icon: "folder_open"
                                primary: true
                                onClicked: Quickshell.execDetached(["thunar", root.mobileMountDir])
                            }

                            ActionBtn {
                                visible: root.mobileMounted
                                text: Tr.tr("Unmount")
                                icon: "eject"
                                enabled: !root.busy
                                onClicked: root.runAction(["--unmount-mobile"], false, Tr.tr("Unmounting ~/MobileDrive…"))
                            }

                            ActionBtn {
                                text: root.thunarVisible ? Tr.tr("Hide in Thunar") : Tr.tr("Show in Thunar")
                                icon: root.thunarVisible ? "visibility_off" : "visibility"
                                primary: root.mobileMounted && !root.thunarVisible
                                enabled: !root.busy && (root.mobileMounted || root.thunarVisible)
                                onClicked: root.runAction(["--set-thunar", root.thunarVisible ? "off" : "on"], false, Tr.tr("Updating Thunar sidebar…"))
                            }

                            ActionBtn {
                                text: Tr.tr("Receive Taildrop")
                                icon: "download"
                                enabled: !root.busy
                                onClicked: root.runAction(["--receive-taildrop"], false, Tr.tr("Receiving Taildrop files…"))
                            }
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: Tr.tr("MobileDrive stays hidden from Thunar until toggled on while the phone server is running, preventing Super+E hangs.")
                            font: Tokens.font.body.small
                            color: Colours.palette.m3onSurfaceVariant
                            wrapMode: Text.WordWrap
                        }
                    }
                }
            }
        }
    }

    component IconActionBtn: Rectangle {
        id: iconBtn

        required property string icon
        property bool enabled: true

        signal clicked()

        Layout.preferredWidth: 40
        Layout.minimumWidth: 40
        Layout.preferredHeight: 40
        radius: 20
        color: iconHover.hovered ? Colours.palette.m3surfaceContainerHighest : Colours.palette.m3surfaceContainerHigh
        border.width: 1
        border.color: Colours.palette.m3outlineVariant
        opacity: iconBtn.enabled ? 1 : 0.5

        MaterialIcon {
            anchors.centerIn: parent
            text: iconBtn.icon
            color: Colours.palette.m3onSurface
            fontStyle: Tokens.font.icon.small
        }

        TapHandler {
            enabled: iconBtn.enabled
            onTapped: iconBtn.clicked()
        }

        HoverHandler {
            id: iconHover

            cursorShape: iconBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        }
    }

    component MiniStatusPill: Rectangle {
        id: mini

        required property string label
        required property bool online

        signal clicked()

        Layout.preferredHeight: 34
        Layout.preferredWidth: miniRow.implicitWidth + 22
        Layout.minimumWidth: miniRow.implicitWidth + 22
        radius: 17
        color: mini.online ? Colours.palette.m3primaryContainer : Colours.palette.m3surfaceContainerLow
        border.width: 1
        border.color: mini.online ? Colours.palette.m3primary : Colours.palette.m3outlineVariant
        clip: true

        RowLayout {
            id: miniRow

            anchors.centerIn: parent
            spacing: 6

            Rectangle {
                width: 7
                height: 7
                radius: 4
                color: mini.online ? Colours.palette.m3primary : Colours.palette.m3outline
            }
            StyledText {
                text: mini.label
                font: Tokens.font.label.small
                color: mini.online ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
            }
        }

        TapHandler {
            onTapped: mini.clicked()
        }

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }
    }

    component TabBtn: Rectangle {
        id: tab

        required property int tabId
        required property string icon
        required property string label
        property string badge: ""

        readonly property bool selected: root.tabIndex === tab.tabId

        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: 19
        color: tab.selected ? Colours.palette.m3primary : "transparent"
        clip: true

        RowLayout {
            anchors.centerIn: parent
            spacing: 6

            MaterialIcon {
                text: tab.icon
                color: tab.selected ? Colours.palette.m3onPrimary : Colours.palette.m3onSurfaceVariant
                fontStyle: Tokens.font.icon.small
            }
            StyledText {
                text: tab.label
                font: Tokens.font.label.large
                color: tab.selected ? Colours.palette.m3onPrimary : Colours.palette.m3onSurfaceVariant
            }
            Rectangle {
                visible: tab.badge !== ""
                Layout.preferredHeight: 18
                Layout.preferredWidth: bTxt.implicitWidth + 12
                radius: 9
                color: tab.selected ? Colours.palette.m3surfaceContainerHigh : Colours.palette.m3primaryContainer

                StyledText {
                    id: bTxt

                    anchors.centerIn: parent
                    text: tab.badge
                    font: Tokens.font.label.small
                    color: tab.selected ? Colours.palette.m3onSurface : Colours.palette.m3onPrimaryContainer
                }
            }
        }

        TapHandler {
            onTapped: root.tabIndex = tab.tabId
        }

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }
    }

    component ActionBtn: Rectangle {
        id: btnRoot

        required property string text
        property string icon: ""
        property bool primary: false
        property bool enabled: true

        signal clicked()

        implicitWidth: btnRow.implicitWidth + 24
        implicitHeight: 36
        Layout.preferredWidth: btnRow.implicitWidth + 24
        Layout.minimumWidth: btnRow.implicitWidth + 24
        Layout.preferredHeight: 36
        radius: 18
        color: btnRoot.primary ? Colours.palette.m3primary : Colours.palette.m3surfaceContainerHighest
        border.width: btnRoot.primary ? 0 : 1
        border.color: Colours.palette.m3outlineVariant
        opacity: btnRoot.enabled ? 1 : 0.45
        clip: true

        RowLayout {
            id: btnRow

            anchors.centerIn: parent
            spacing: 6

            MaterialIcon {
                visible: btnRoot.icon !== ""
                text: btnRoot.icon
                color: btnRoot.primary ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                fontStyle: Tokens.font.icon.small
            }
            StyledText {
                text: btnRoot.text
                font: Tokens.font.label.medium
                color: btnRoot.primary ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
            }
        }

        TapHandler {
            enabled: btnRoot.enabled
            onTapped: btnRoot.clicked()
        }

        HoverHandler {
            cursorShape: btnRoot.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        }
    }

    // Fill-height card for 2-column Overview grid (no preferredHeight fighting fillHeight!)
    component PanelCard: Rectangle {
        id: cardRoot

        required property string title
        required property string icon
        required property color accent
        required property string badgeLabel
        property bool badgeActive: false
        default property alias body: innerCol.data

        radius: 16
        color: Colours.palette.m3surfaceContainerLow
        border.width: 1
        border.color: Colours.palette.m3outlineVariant
        clip: true

        ColumnLayout {
            id: innerCol

            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.minimumWidth: 32
                    Layout.preferredHeight: 32
                    radius: 8
                    color: Colours.palette.m3surfaceContainerHighest

                    MaterialIcon {
                        anchors.centerIn: parent
                        text: cardRoot.icon
                        color: cardRoot.accent
                        fontStyle: Tokens.font.icon.small
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: cardRoot.title
                    font: Tokens.font.title.medium
                    color: Colours.palette.m3onSurface
                    elide: Text.ElideRight
                }

                Rectangle {
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: Math.min(132, bText.implicitWidth + 18)
                    Layout.maximumWidth: 132
                    radius: 12
                    color: cardRoot.badgeActive ? Colours.palette.m3primaryContainer : Colours.palette.m3surfaceContainerHighest
                    clip: true

                    StyledText {
                        id: bText

                        anchors.fill: parent
                        anchors.leftMargin: 9
                        anchors.rightMargin: 9
                        verticalAlignment: Text.AlignVCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: cardRoot.badgeLabel
                        font: Tokens.font.label.small
                        color: cardRoot.badgeActive ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    // Auto-height card for scrollable tab views
    component AutoPanelCard: Rectangle {
        id: autoCard

        required property string title
        required property string icon
        required property color accent
        required property string badgeLabel
        property bool badgeActive: false
        default property alias body: autoInnerCol.data

        Layout.preferredHeight: autoInnerCol.implicitHeight + 36
        radius: 16
        color: Colours.palette.m3surfaceContainerLow
        border.width: 1
        border.color: Colours.palette.m3outlineVariant
        clip: true

        ColumnLayout {
            id: autoInnerCol

            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.minimumWidth: 32
                    Layout.preferredHeight: 32
                    radius: 8
                    color: Colours.palette.m3surfaceContainerHighest

                    MaterialIcon {
                        anchors.centerIn: parent
                        text: autoCard.icon
                        color: autoCard.accent
                        fontStyle: Tokens.font.icon.small
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: autoCard.title
                    font: Tokens.font.title.medium
                    color: Colours.palette.m3onSurface
                    elide: Text.ElideRight
                }

                Rectangle {
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: Math.min(148, abText.implicitWidth + 18)
                    Layout.maximumWidth: 148
                    radius: 12
                    color: autoCard.badgeActive ? Colours.palette.m3primaryContainer : Colours.palette.m3surfaceContainerHighest
                    clip: true

                    StyledText {
                        id: abText

                        anchors.fill: parent
                        anchors.leftMargin: 9
                        anchors.rightMargin: 9
                        verticalAlignment: Text.AlignVCenter
                        horizontalAlignment: Text.AlignHCenter
                        text: autoCard.badgeLabel
                        font: Tokens.font.label.small
                        color: autoCard.badgeActive ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    component QuickTile: Rectangle {
        id: qTile

        required property string icon
        required property string label
        required property string value
        required property bool active

        signal clicked()

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredWidth: 1
        Layout.preferredHeight: 62
        radius: 14
        color: qTile.active ? Colours.palette.m3primaryContainer : Colours.palette.m3surfaceContainerLow
        border.width: 1
        border.color: qTile.active ? Colours.palette.m3primary : Colours.palette.m3outlineVariant
        clip: true

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 10

            MaterialIcon {
                text: qTile.icon
                color: qTile.active ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                fontStyle: Tokens.font.icon.small
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 1

                StyledText {
                    Layout.fillWidth: true
                    text: qTile.label
                    font: Tokens.font.label.small
                    color: qTile.active ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                    elide: Text.ElideRight
                }
                StyledText {
                    Layout.fillWidth: true
                    text: qTile.value
                    font: Tokens.font.label.large
                    color: qTile.active ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                    elide: Text.ElideRight
                }
            }
        }

        TapHandler {
            onTapped: qTile.clicked()
        }

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }
    }

    component ToggleRow: RowLayout {
        id: toggleRoot

        required property string icon
        required property string title
        required property string desc
        required property bool checked
        property bool enabled: true

        signal toggled(bool nextVal)

        Layout.fillWidth: true
        spacing: 12

        Rectangle {
            Layout.preferredWidth: 38
            Layout.minimumWidth: 38
            Layout.preferredHeight: 38
            radius: 10
            color: toggleRoot.checked ? Colours.palette.m3primaryContainer : Colours.palette.m3surfaceContainerHighest

            MaterialIcon {
                anchors.centerIn: parent
                text: toggleRoot.icon
                color: toggleRoot.checked ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant
                fontStyle: Tokens.font.icon.small
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 2

            StyledText {
                Layout.fillWidth: true
                text: toggleRoot.title
                font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
                color: Colours.palette.m3onSurface
                elide: Text.ElideRight
            }
            StyledText {
                Layout.fillWidth: true
                text: toggleRoot.desc
                font: Tokens.font.body.small
                color: Colours.palette.m3onSurfaceVariant
                wrapMode: Text.WordWrap
            }
        }

        StyledSwitch {
            checked: toggleRoot.checked
            disabled: !toggleRoot.enabled
            onClicked: toggleRoot.toggled(checked)
        }
    }

    component RowDivider: Rectangle {
        Layout.fillWidth: true
        height: 1
        color: Colours.palette.m3outlineVariant
    }
}
