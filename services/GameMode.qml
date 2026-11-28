pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.services

Singleton {
    id: root

    property alias enabled: props.enabled
    property alias autoDetect: props.autoDetect
    property alias allowTearing: props.allowTearing
    property alias vrrEnabled: props.vrrEnabled
    property alias performanceGovernor: props.performanceGovernor

    readonly property list<string> gamePatterns: [
        "steam_app_", "gamescope", "wine", "proton", "heroic", "lutris",
        "genshin", "wutheringwaves", "honkaistarrail", "overwatch",
        "cs2", "dota2", "osu!", "minecraft", "yuzu", "ryujinx", "rpcs3"
    ]

    function setDynamicConfs(): void {
        Hypr.extras.applyOptions(GlobalConfig.utilities.gameMode.options);
        if (root.allowTearing)
            Hypr.extras.message("keyword general:allow_tearing true");
        if (root.vrrEnabled)
            Hypr.extras.message("keyword misc:vrr 1");
        
        if (root.performanceGovernor) {
            sysBoostProc.command = ["sh", "-c", "if command -v powerprofilesctl >/dev/null 2>&1; then powerprofilesctl set performance 2>/dev/null; fi; if command -v gamemoded >/dev/null 2>&1; then gamemoded -r >/dev/null 2>&1 & fi"];
            sysBoostProc.running = true;
        }
    }

    function restoreConfs(): void {
        Monitors.rememberForReload();
        Hypr.extras.message("reload");
        if (root.performanceGovernor) {
            sysBoostProc.command = ["sh", "-c", "if command -v powerprofilesctl >/dev/null 2>&1; then powerprofilesctl set balanced 2>/dev/null; fi; if command -v gamemoded >/dev/null 2>&1; then gamemoded -u >/dev/null 2>&1 & fi"];
            sysBoostProc.running = true;
        }
    }

    Process {
        id: sysBoostProc
    }

    onEnabledChanged: {
        if (enabled) {
            setDynamicConfs();
            if (GlobalConfig.utilities.toasts.gameModeChanged)
                Toaster.toast(Tr.tr("Game mode enabled"), Tr.tr("Performance profile active · VRR & Tearing unblocked · Hyprland effects paused"), "gamepad");
        } else {
            restoreConfs();
            if (GlobalConfig.utilities.toasts.gameModeChanged)
                Toaster.toast(Tr.tr("Game mode disabled"), Tr.tr("Restored balanced profile & normal desktop compositor effects"), "gamepad");
        }
    }

    // Auto-detect game windows
    Connections {
        target: Hypr
        function onActiveToplevelChanged(): void {
            if (!props.autoDetect)
                return;
            const winClass = (Hypr.activeToplevel?.lastIpcObject?.class ?? "").toLowerCase();
            const winTitle = (Hypr.activeToplevel?.title ?? "").toLowerCase();
            if (!winClass && !winTitle)
                return;

            const isGame = root.gamePatterns.some(p => winClass.includes(p) || winTitle.includes(p));
            if (isGame && !props.enabled) {
                props.enabled = true;
            }
        }
    }

    PersistentProperties {
        id: props

        // NOTE(fork): not derived from Hypr options, since BatteryMonitor may also
        // disable animations for power saving, which would falsely enable game mode.
        property bool enabled: false
        property bool autoDetect: true
        property bool allowTearing: true
        property bool vrrEnabled: true
        property bool performanceGovernor: true

        reloadableId: "gameMode"
    }

    Connections {
        function onConfigReloaded(): void {
            if (props.enabled)
                root.setDynamicConfs();
        }

        target: Hypr
    }

    IpcHandler {
        function isEnabled(): bool {
            return props.enabled;
        }

        function toggle(): void {
            props.enabled = !props.enabled;
        }

        function enable(): void {
            props.enabled = true;
        }

        function disable(): void {
            props.enabled = false;
        }

        target: "gameMode"
    }
}
