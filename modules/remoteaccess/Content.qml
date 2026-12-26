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

StyledRect {
    id: root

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
    property string statusMessage: Tr.tr("Loading remote access status…")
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
        runAction(["--mount-mobile", payload], false, Tr.tr("Mounting phone / USB storage to ~/MobileDrive…"));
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

    color: Colours.tPalette.m3surfaceContainer
    radius: Tokens.rounding.large
    implicitWidth: Math.min(920, Math.max(720, parent ? parent.width - 56 : 860))
    implicitHeight: 680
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
                            root.statusMessage = Tr.tr("Ready anywhere · Connect Moonlight to %1").arg(root.tsIp || root.tsHost);
                        else if (!root.tsConnected)
                            root.statusMessage = Tr.tr("Sign in to Tailscale so your PC is reachable from outside your home network");
                        else
                            root.statusMessage = Tr.tr("Start Sunshine to begin low-latency streaming");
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
                            root.errorText = Tr.tr("No storage server detected on %1. Turn on WebDAV/SFTP in MiXplorer, Owlfiles, or Primitive FTPd on your phone first.").arg(res.host ?? "");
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
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            Layout.rightMargin: 46
            spacing: Tokens.spacing.medium

            StyledRect {
                Layout.preferredWidth: 44
                Layout.minimumWidth: 44
                Layout.preferredHeight: 44
                implicitWidth: 44
                implicitHeight: 44
                radius: Tokens.rounding.medium
                color: Colours.palette.m3primaryContainer

                MaterialIcon {
                    anchors.centerIn: parent
                    text: "cast_connected"
                    color: Colours.palette.m3onPrimaryContainer
                    fontStyle: Tokens.font.icon.medium
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                StyledText {
                    text: Tr.tr("Remote Access")
                    font: Tokens.font.title.large
                    color: Colours.palette.m3onSurface
                }
                StyledText {
                    Layout.fillWidth: true
                    text: root.statusMessage
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                    elide: Text.ElideRight
                }
            }

            StatusPill {
                label: root.tsConnected ? (root.tsIp || Tr.tr("Tailscale On")) : Tr.tr("Tailscale Login")
                bg: root.tsConnected ? Colours.palette.m3secondaryContainer : Colours.palette.m3tertiaryContainer
                fg: root.tsConnected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onTertiaryContainer
                icon: root.tsConnected ? "vpn_lock" : "login"
            }

            ButtonBase {
                Layout.preferredWidth: 38
                Layout.minimumWidth: 38
                Layout.preferredHeight: 36
                implicitWidth: 38
                implicitHeight: 36
                enabled: !root.busy
                onClicked: root.refresh()

                MaterialIcon {
                    anchors.centerIn: parent
                    text: "refresh"
                    color: Colours.palette.m3onSurface
                    fontStyle: Tokens.font.icon.small
                }
            }
        }

        StyledRect {
            visible: root.errorText !== ""
            Layout.fillWidth: true
            Layout.preferredHeight: errorLbl.implicitHeight + Tokens.padding.small * 2
            radius: Tokens.rounding.medium
            color: Colours.palette.m3errorContainer

            StyledText {
                id: errorLbl

                anchors.fill: parent
                anchors.margins: Tokens.padding.small
                text: root.errorText
                font: Tokens.font.body.small
                color: Colours.palette.m3onErrorContainer
                wrapMode: Text.WordWrap
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: cardsCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: cardsCol

                width: parent.width
                spacing: Tokens.spacing.medium

                // Card 1: Tailscale Anywhere Mesh
                SectionCard {
                    title: Tr.tr("Anywhere Network · Tailscale Mesh")
                    icon: "public"
                    accent: Colours.palette.m3primary
                    badgeLabel: root.tsConnected ? Tr.tr("Connected") : (root.tailscale.backendState ?? Tr.tr("Offline"))
                    badgeBg: root.tsConnected ? Colours.palette.m3primaryContainer : Colours.tPalette.m3surfaceContainerHighest
                    badgeFg: root.tsConnected ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.medium

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            StyledText {
                                Layout.fillWidth: true
                                text: root.tsConnected
                                    ? Tr.tr("IP: %1 · Host: %2").arg(root.tsIp || "—").arg(root.tsHost)
                                    : Tr.tr("Encrypted P2P WireGuard tunnel — no router port forwarding required.")
                                font: Tokens.font.body.medium
                                color: Colours.palette.m3onSurface
                                elide: Text.ElideRight
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: root.tsConnected
                                    ? Tr.tr("Use this IP or hostname in Moonlight on your phone, tablet, or laptop.")
                                    : (root.loginUrl ? Tr.tr("Open or scan the QR below to link this PC to your Tailscale account:") : Tr.tr("Click Sign In to generate your Tailscale login link and QR code."))
                                font: Tokens.font.body.small
                                color: Colours.palette.m3onSurfaceVariant
                                wrapMode: Text.WordWrap
                            }
                        }

                        ActionBtn {
                            visible: root.tsConnected && root.tsIp !== ""
                            text: Tr.tr("Copy IP")
                            icon: "content_copy"
                            enabled: !root.busy
                            onClicked: {
                                Quickshell.execDetached(["wl-copy", root.tsIp]);
                                root.statusMessage = Tr.tr("Copied %1").arg(root.tsIp);
                            }
                        }

                        ActionBtn {
                            visible: !root.tsConnected
                            text: Tr.tr("Sign In / Connect")
                            icon: "login"
                            primary: true
                            enabled: !root.busy
                            onClicked: root.runAction(["--tailscale-up"], false, Tr.tr("Preparing Tailscale sign-in…"))
                        }

                        ActionBtn {
                            visible: root.tsConnected
                            text: Tr.tr("Disconnect")
                            icon: "link_off"
                            enabled: !root.busy
                            onClicked: root.runAction(["--tailscale-down"], false, Tr.tr("Disconnecting Tailscale…"))
                        }
                    }

                    StyledRect {
                        visible: !root.tsConnected && (root.loginUrl !== "" || root.loginQrUri !== "")
                        Layout.fillWidth: true
                        Layout.preferredHeight: qrRow.implicitHeight + Tokens.padding.medium * 2
                        radius: Tokens.rounding.medium
                        color: Colours.tPalette.m3surface

                        RowLayout {
                            id: qrRow

                            anchors.fill: parent
                            anchors.margins: Tokens.padding.medium
                            spacing: Tokens.spacing.medium

                            StyledRect {
                                visible: root.loginQrUri !== ""
                                Layout.preferredWidth: 112
                                Layout.minimumWidth: 112
                                Layout.preferredHeight: 112
                                radius: Tokens.rounding.small
                                color: "#ffffff"

                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    source: root.loginQrUri
                                    smooth: false
                                    fillMode: Image.PreserveAspectFit
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: Tokens.spacing.small

                                StyledText {
                                    Layout.fillWidth: true
                                    text: Tr.tr("Scan QR with phone or open link on desktop:")
                                    font: Tokens.font.label.large
                                    color: Colours.palette.m3onSurface
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: root.loginUrl
                                    font: Tokens.font.mono.small
                                    color: Colours.palette.m3primary
                                    elide: Text.ElideMiddle
                                }

                                RowLayout {
                                    spacing: Tokens.spacing.small

                                    ActionBtn {
                                        text: Tr.tr("Open Login Page")
                                        icon: "open_in_new"
                                        primary: true
                                        onClicked: Qt.openUrlExternally(root.loginUrl)
                                    }
                                    ActionBtn {
                                        text: Tr.tr("Copy Link")
                                        icon: "content_copy"
                                        onClicked: {
                                            Quickshell.execDetached(["wl-copy", root.loginUrl]);
                                            root.statusMessage = Tr.tr("Copied Tailscale login URL");
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Card 2: Sunshine NVENC Stream + Moonlight PIN Pairing
                SectionCard {
                    title: Tr.tr("Game & Desktop Stream · Sunshine")
                    icon: "sports_esports"
                    accent: Colours.palette.m3secondary
                    badgeLabel: root.sunRunning ? Tr.tr("RTX 4070 NVENC Active") : Tr.tr("Stopped")
                    badgeBg: root.sunRunning ? Colours.palette.m3secondaryContainer : Colours.palette.m3errorContainer
                    badgeFg: root.sunRunning ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onErrorContainer

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.medium

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            StyledText {
                                Layout.fillWidth: true
                                text: Tr.tr("%1 · Paired devices: %2").arg(root.sunshine.encoder ?? "NVENC").arg(root.pairedClients.length)
                                font: Tokens.font.body.medium
                                color: Colours.palette.m3onSurface
                                elide: Text.ElideRight
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: root.pendingPairings.length > 0
                                    ? Tr.tr("%1 Moonlight pairing request waiting — enter the 4-digit PIN below").arg(root.pendingPairings.length)
                                    : Tr.tr("Web UI: https://localhost:47990 (default user/pass: %1)").arg(root.sunshine.credsUser ?? "ouroborus")
                                font: Tokens.font.body.small
                                color: root.pendingPairings.length > 0 ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                                elide: Text.ElideRight
                            }
                        }

                        ActionBtn {
                            text: root.sunRunning ? Tr.tr("Restart") : Tr.tr("Start")
                            icon: root.sunRunning ? "restart_alt" : "play_arrow"
                            enabled: !root.busy
                            onClicked: root.runAction(["--sunshine", root.sunRunning ? "restart" : "start"], false, Tr.tr("Updating Sunshine service…"))
                        }
                        ActionBtn {
                            text: Tr.tr("Web UI")
                            icon: "open_in_new"
                            onClicked: Qt.openUrlExternally("https://localhost:47990")
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.small

                        StyledTextField {
                            id: pinInput

                            Layout.preferredWidth: 150
                            horizontalPadding: Tokens.padding.medium
                            verticalPadding: Tokens.padding.small
                            placeholderText: Tr.tr("4-digit PIN")
                            maximumLength: 4
                            onAccepted: root.submitPairing()
                        }

                        StyledTextField {
                            id: deviceNameInput

                            Layout.fillWidth: true
                            horizontalPadding: Tokens.padding.medium
                            verticalPadding: Tokens.padding.small
                            placeholderText: Tr.tr("Device name (e.g. Phone, Laptop)")
                            onAccepted: root.submitPairing()
                        }

                        ActionBtn {
                            text: Tr.tr("Pair Device")
                            icon: "phonelink_setup"
                            primary: root.pendingPairings.length > 0
                            enabled: !root.busy && root.sunRunning
                            onClicked: root.submitPairing()
                        }
                    }

                    Flow {
                        visible: root.pairedClients.length > 0
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.small

                        Repeater {
                            model: root.pairedClients

                            delegate: StyledRect {
                                id: devChip

                                required property var modelData

                                implicitWidth: devRow.implicitWidth + Tokens.padding.medium * 2
                                implicitHeight: 30
                                radius: Tokens.rounding.full
                                color: Colours.tPalette.m3surfaceContainerHighest

                                RowLayout {
                                    id: devRow

                                    anchors.centerIn: parent
                                    spacing: Tokens.spacing.extraSmall

                                    MaterialIcon {
                                        text: "devices"
                                        color: Colours.palette.m3onSurface
                                        fontStyle: Tokens.font.icon.small
                                    }
                                    StyledText {
                                        text: devChip.modelData.name || Tr.tr("Paired Device")
                                        font: Tokens.font.label.medium
                                        color: Colours.palette.m3onSurface
                                    }
                                    ButtonBase {
                                        Layout.preferredWidth: 20
                                        Layout.minimumWidth: 20
                                        Layout.preferredHeight: 20
                                        implicitWidth: 20
                                        implicitHeight: 20
                                        onClicked: root.runAction(["--unpair", JSON.stringify({ uuid: devChip.modelData.uuid })], false, Tr.tr("Unpairing device…"))

                                        MaterialIcon {
                                            anchors.centerIn: parent
                                            text: "close"
                                            color: Colours.palette.m3onSurfaceVariant
                                            fontStyle: Tokens.font.icon.small
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Card 3: SmartLife Unattended Power-On & Headless Guard
                SectionCard {
                    title: Tr.tr("SmartLife Power-On Boot & Display Guard")
                    icon: "power_settings_new"
                    accent: Colours.palette.m3tertiary
                    badgeLabel: root.autoLoginOn && root.bootLockOn ? Tr.tr("Auto-Boot + Lock Ready") : (root.autoLoginOn ? Tr.tr("Auto-Login Only") : Tr.tr("Manual Login"))
                    badgeBg: root.autoLoginOn ? Colours.palette.m3tertiaryContainer : Colours.tPalette.m3surfaceContainerHighest
                    badgeFg: root.autoLoginOn ? Colours.palette.m3onTertiaryContainer : Colours.palette.m3onSurfaceVariant

                    ToggleRow {
                        title: Tr.tr("Unattended Power-On Boot (Auto-Login)")
                        desc: Tr.tr("Automatically logs into Hyprland after SmartLife powers the PC on so Tailscale & Sunshine start immediately.")
                        checked: root.autoLoginOn
                        enabled: !root.busy
                        onToggled: nextVal => root.runAction(["--set-autologin", nextVal ? "on" : "off"], true, Tr.tr("Updating unattended boot setting…"))
                    }

                    ToggleRow {
                        title: Tr.tr("Lock Session Automatically on Boot")
                        desc: Tr.tr("Keeps the PC locked at your desk after boot — type your Linux password remotely inside Moonlight to unlock.")
                        checked: root.bootLockOn
                        enabled: !root.busy
                        onToggled: nextVal => root.runAction(["--set-bootlock", nextVal ? "on" : "off"], false, "")
                    }

                    ToggleRow {
                        title: Tr.tr("Disable System Sleep / Suspend / Hibernate")
                        desc: Tr.tr("Masks sleep targets so the PC never drops Tailscale or Moonlight while waiting (Shutdown and Reboot still work normally).")
                        checked: root.sleepDisabled
                        enabled: !root.busy
                        onToggled: nextVal => root.runAction(["--set-sleep-disabled", nextVal ? "on" : "off"], true, Tr.tr("Updating sleep policy…"))
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.medium

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            StyledText {
                                Layout.fillWidth: true
                                text: Tr.tr("Virtual Monitor Fallback (HEADLESS-1)")
                                font: Tokens.font.body.medium
                                color: Colours.palette.m3onSurface
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: root.headlessActive
                                    ? Tr.tr("Virtual 1920x1080@100Hz display is currently active.")
                                    : Tr.tr("Auto-creates a virtual 1080p@100Hz display if your physical monitor is turned off.")
                                font: Tokens.font.body.small
                                color: Colours.palette.m3onSurfaceVariant
                                elide: Text.ElideRight
                            }
                        }

                        ActionBtn {
                            text: root.headlessActive ? Tr.tr("Remove Virtual") : Tr.tr("Create Virtual")
                            icon: root.headlessActive ? "desktop_access_disabled" : "monitor"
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

                // Card 4: Phone & USB OTG Pendrive Cloud Drive Bridge
                SectionCard {
                    title: Tr.tr("Phone & USB Pendrive Virtual Drive")
                    icon: "usb"
                    accent: Colours.palette.m3primary
                    badgeLabel: root.mobileMounted ? Tr.tr("Mounted · ~/MobileDrive") : Tr.tr("On-Demand Virtual Drive")
                    badgeBg: root.mobileMounted ? Colours.palette.m3primaryContainer : Colours.tPalette.m3surfaceContainerHighest
                    badgeFg: root.mobileMounted ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurfaceVariant

                    StyledText {
                        Layout.fillWidth: true
                        text: Tr.tr("Emulates your phone + attached OTG pendrive as a live cloud folder at ~/MobileDrive without transferring files to PC storage. Enable WebDAV/SFTP on your phone (e.g. MiXplorer, Owlfiles, or Primitive FTPd) and mount below.")
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSurfaceVariant
                        wrapMode: Text.WordWrap
                    }

                    Flow {
                        visible: root.tsPeers.length > 0
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.small

                        Repeater {
                            model: root.tsPeers

                            delegate: ActionBtn {
                                id: peerBtn

                                required property var modelData

                                text: `${modelData.name} (${modelData.ip})`
                                icon: /android|ios/i.test(modelData.os ?? "") ? "smartphone" : "computer"
                                primary: mobileHostInput.text.trim() === (modelData.ip ?? "")
                                onClicked: mobileHostInput.text = peerBtn.modelData.ip ?? ""
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.small

                        StyledTextField {
                            id: mobileHostInput

                            Layout.fillWidth: true
                            horizontalPadding: Tokens.padding.medium
                            verticalPadding: Tokens.padding.small
                            placeholderText: Tr.tr("Phone Tailscale IP (100.x.y.z)")
                        }

                        ActionBtn {
                            text: Tr.tr("Scan Phone")
                            icon: "radar"
                            enabled: !root.busy && mobileHostInput.text.trim() !== ""
                            onClicked: root.runAction(["--probe-mobile", mobileHostInput.text.trim()], false, Tr.tr("Probing phone file servers…"))
                        }
                    }

                    Flow {
                        visible: root.detectedPorts.length > 0
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.small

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

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.small

                        Repeater {
                            model: ["webdav", "sftp", "ftp", "smb"]

                            delegate: ActionBtn {
                                id: protoBtn

                                required property string modelData

                                text: modelData.toUpperCase()
                                primary: root.selectedProto === modelData
                                onClicked: root.selectMobileProto(protoBtn.modelData)
                            }
                        }

                        StyledTextField {
                            id: mobilePortInput

                            Layout.preferredWidth: 84
                            horizontalPadding: Tokens.padding.medium
                            verticalPadding: Tokens.padding.small
                            placeholderText: Tr.tr("Port")
                        }

                        StyledTextField {
                            id: mobileUserInput

                            Layout.fillWidth: true
                            horizontalPadding: Tokens.padding.medium
                            verticalPadding: Tokens.padding.small
                            placeholderText: Tr.tr("User (optional)")
                        }

                        StyledTextField {
                            id: mobilePassInput

                            Layout.fillWidth: true
                            horizontalPadding: Tokens.padding.medium
                            verticalPadding: Tokens.padding.small
                            placeholderText: Tr.tr("Password (optional)")
                            echoMode: TextInput.Password
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.small

                        ActionBtn {
                            visible: !root.mobileMounted
                            text: Tr.tr("Mount to PC (~/MobileDrive)")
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
                            onClicked: root.runAction(["--receive-taildrop"], false, Tr.tr("Receiving Taildrop files to ~/Downloads/Taildrop…"))
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: Tr.tr("MobileDrive stays hidden from Thunar until you click Show in Thunar (while the phone server is active), so Super+E never hangs or crashes when offline.")
                        font: Tokens.font.body.small
                        color: Colours.palette.m3onSurfaceVariant
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            text: Tr.tr("From any PC, laptop, or phone: install Tailscale + Moonlight -> sign in to Tailscale -> add host IP in Moonlight -> enter PIN here -> unlock PC with your login password.")
            font: Tokens.font.body.small
            color: Colours.palette.m3onSurfaceVariant
            wrapMode: Text.WordWrap
        }
    }

    ButtonBase {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: Tokens.padding.large
        anchors.rightMargin: Tokens.padding.large
        z: 1
        implicitWidth: 40
        implicitHeight: 36
        onClicked: root.closeRequested()

        MaterialIcon {
            anchors.centerIn: parent
            text: "close"
            color: Colours.palette.m3onSurface
            fontStyle: Tokens.font.icon.small
        }
    }

    component StatusPill: StyledRect {
        id: pillRoot

        required property string label
        required property color bg
        required property color fg
        required property string icon

        Layout.preferredHeight: 34
        Layout.preferredWidth: pillRow.implicitWidth + Tokens.padding.medium * 2
        Layout.minimumWidth: pillRow.implicitWidth + Tokens.padding.medium * 2
        radius: Tokens.rounding.full
        color: bg

        RowLayout {
            id: pillRow

            anchors.centerIn: parent
            spacing: Tokens.spacing.extraSmall

            MaterialIcon {
                text: pillRoot.icon
                color: pillRoot.fg
                fontStyle: Tokens.font.icon.small
            }
            StyledText {
                text: pillRoot.label
                font: Tokens.font.label.medium
                color: pillRoot.fg
            }
        }
    }

    component ActionBtn: ButtonBase {
        id: btnRoot

        required property string text
        property string icon: ""
        property bool primary: false

        Layout.preferredWidth: btnRow.implicitWidth + Tokens.padding.large * 2
        Layout.minimumWidth: btnRow.implicitWidth + Tokens.padding.large * 2
        Layout.preferredHeight: 36
        implicitWidth: btnRow.implicitWidth + Tokens.padding.large * 2
        implicitHeight: 36
        inactiveColour: primary ? Colours.palette.m3primary : Colours.tPalette.m3surfaceContainerHighest
        inactiveOnColour: primary ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface

        RowLayout {
            id: btnRow

            anchors.centerIn: parent
            spacing: Tokens.spacing.extraSmall

            MaterialIcon {
                visible: btnRoot.icon !== ""
                text: btnRoot.icon
                color: btnRoot.onColour
                fontStyle: Tokens.font.icon.small
            }
            StyledText {
                text: btnRoot.text
                font: Tokens.font.label.medium
                color: btnRoot.onColour
            }
        }
    }

    component SectionCard: StyledRect {
        id: cardRoot

        required property string title
        required property string icon
        required property color accent
        required property string badgeLabel
        required property color badgeBg
        required property color badgeFg
        default property alias body: innerCol.data

        Layout.fillWidth: true
        Layout.preferredHeight: innerCol.implicitHeight + Tokens.padding.large * 2
        radius: Tokens.rounding.medium
        color: Colours.tPalette.m3surfaceContainerLow
        border.width: 1
        border.color: Colours.palette.m3outlineVariant

        ColumnLayout {
            id: innerCol

            anchors.fill: parent
            anchors.margins: Tokens.padding.large
            spacing: Tokens.spacing.medium

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                MaterialIcon {
                    text: cardRoot.icon
                    color: cardRoot.accent
                    fontStyle: Tokens.font.icon.small
                }
                StyledText {
                    Layout.fillWidth: true
                    text: cardRoot.title
                    font: Tokens.font.title.medium
                    color: Colours.palette.m3onSurface
                    elide: Text.ElideRight
                }
                StyledRect {
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: bText.implicitWidth + Tokens.padding.medium * 2
                    Layout.minimumWidth: bText.implicitWidth + Tokens.padding.medium * 2
                    radius: Tokens.rounding.full
                    color: cardRoot.badgeBg

                    StyledText {
                        id: bText

                        anchors.centerIn: parent
                        text: cardRoot.badgeLabel
                        font: Tokens.font.label.small
                        color: cardRoot.badgeFg
                    }
                }
            }
        }
    }

    component ToggleRow: RowLayout {
        id: toggleRoot

        required property string title
        required property string desc
        required property bool checked
        property bool enabled: true

        signal toggled(bool nextVal)

        Layout.fillWidth: true
        spacing: Tokens.spacing.medium

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            StyledText {
                Layout.fillWidth: true
                text: toggleRoot.title
                font: Tokens.font.body.medium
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
}
