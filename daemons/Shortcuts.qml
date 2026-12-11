import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import qs.components.misc
import qs.services
import qs.modules.nexus

Scope {
    id: root

    property bool launcherInterrupted
    readonly property bool hasFullscreen: Hypr.focusedWorkspace?.toplevels.values.some(t => t.lastIpcObject.fullscreen > 1) ?? false

    // qmllint disable unresolved-type
    property var windowSwitcher: null
    property var dock: null

    CustomShortcut {
        // qmllint enable unresolved-type
        name: "windowSwitcher"
        description: "Toggle live window switcher"
        onPressed: root.windowSwitcher?.toggle()
    }

    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dock"
        description: "Enable or disable the app wheel"
        onPressed: {
            DockState.toggle();
            Toaster.toast(qsTr("App wheel"), DockState.enabled ? qsTr("Enabled") : qsTr("Disabled"), "cyclone", Toast.Info);
        }
    }

    CustomShortcut {
        name: "dockWheel"
        description: "Open app wheel"
        onPressed: root.dock?.toggle()
    }

    IpcHandler {
        function toggle(): void {
            root.dock?.toggle();
        }

        target: "dock"
    }

    CustomShortcut {
        // qmllint enable unresolved-type
        name: "screenShader"
        description: "Cycle screen shader preset"
        onPressed: {
            ScreenShaders.cyclePreset();
            Toaster.toast(qsTr("Screen Shader"), ScreenShaders.presetLabel(), "contrast", Toast.Info);
        }
    }

    CustomShortcut {
        // qmllint enable unresolved-type
        name: "nexus"
        description: "Open nexus"
        onPressed: WindowFactory.create()
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "showall"
        description: "Toggle launcher, dashboard and osd"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const v = ShellState.forActive();
            v.launcher = v.dashboard = v.osd = v.utilities = !(v.launcher || v.dashboard || v.osd || v.utilities);
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "hitodama"
        description: "Toggle Hitodama AI companion voice in Notch"
        onPressed: {
            NotchIsland.toggleVoice();
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "notchExpanded"
        description: "Toggle Dynamic Notch Expanded Mode"
        onPressed: {
            NotchIsland.toggleExpanded();
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "notchSettings"
        description: "Open Notch settings in Nexus"
        onPressed: {
            WindowFactory.create(null, {
                startPage: "notch"
            });
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dashboard"
        description: "Toggle dashboard"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            screenState.dashboard = !screenState.dashboard;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "session"
        description: "Toggle session menu"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            screenState.session = !screenState.session;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcher"
        description: "Toggle launcher"
        onPressed: root.launcherInterrupted = false
        onReleased: {
            if (!root.launcherInterrupted && !root.hasFullscreen) {
                const screenState = ShellState.forActive();
                if (!screenState.launcher && Date.now() - ShellState.lastLauncherClearedAt < 450) {
                    ShellState.lastLauncherClearedAt = 0;
                } else {
                    screenState.launcher = !screenState.launcher;
                }
            }
            root.launcherInterrupted = false;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcherInterrupt"
        description: "Interrupt launcher keybind"
        onPressed: root.launcherInterrupted = true
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        // The notification dock, media library, to-do list, notepad and AI chat are tabs of the
        // sidebar's own top card (see modules/sidebar/Content.qml), rather than a separate popout
        name: "notifPopoutOpen"
        description: "Open the sidebar"
        onPressed: {
            if (!root.hasFullscreen) {
                const screenState = ShellState.forActive();
                screenState.notifPopoutTabKey = "notifications";
                screenState.sidebar = true;
            }
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "notifPopoutClose"
        description: "Close the sidebar"
        onPressed: {
            const screenState = ShellState.forActive();
            // With the overview up the same swipe turns its page instead
            if (screenState.overview)
                screenState.overviewPageRequested(-1);
            else
                screenState.sidebar = false;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        // What the sidebar's left swipe does: opening it the first time, then moving between its
        // tabs on every swipe after that, since a gesture can only carry one action
        name: "notifPopoutOpenOrNextTab"
        description: "Open the sidebar, or switch its tab"
        onPressed: {
            const screenState = ShellState.forActive();
            if (screenState.overview) {
                screenState.overviewPageRequested(1);
                return;
            }

            if (!screenState.sidebar) {
                screenState.sidebar = true;
                return;
            }

            // Every enabled tab in the tab bar's order, then back to the first. The notification
            // dock always comes first
            const tabs = SidebarTabs.keys;
            screenState.notifPopoutTabKey = tabs[(tabs.indexOf(screenState.notifPopoutTabKey) + 1) % tabs.length];
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "overviewOpen"
        description: "Open the overview"
        onPressed: {
            if (!root.hasFullscreen)
                ShellState.forActive().overview = true;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "overviewClose"
        description: "Close the overview"
        onPressed: ShellState.forActive().overview = false
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "overview"
        description: "Toggle the overview"
        onPressed: {
            const screenState = ShellState.forActive();
            if (!screenState.overview && root.hasFullscreen)
                return;
            screenState.overview = !screenState.overview;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        // The to-do list is a tab of the sidebar rather than a panel of its own
        name: "todoPopout"
        description: "Toggle the to-do list"
        onPressed: {
            const screenState = ShellState.forActive();
            const isTodoOpen = screenState.sidebar && screenState.notifPopoutTabKey === "todo";
            if (isTodoOpen) {
                screenState.sidebar = false;
            } else {
                if (root.hasFullscreen || !SidebarTabs.isEnabled("todo"))
                    return;
                screenState.notifPopoutTabKey = "todo";
                screenState.sidebar = true;
            }
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "todo"
        description: "Toggle the to-do list"
        onPressed: {
            const screenState = ShellState.forActive();
            const isTodoOpen = screenState.sidebar && screenState.notifPopoutTabKey === "todo";
            if (isTodoOpen) {
                screenState.sidebar = false;
            } else {
                if (root.hasFullscreen || !SidebarTabs.isEnabled("todo"))
                    return;
                screenState.notifPopoutTabKey = "todo";
                screenState.sidebar = true;
            }
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        // The notepad is a tab of the sidebar rather than a panel of its own
        name: "notepadPopout"
        description: "Toggle the notepad"
        onPressed: {
            const screenState = ShellState.forActive();
            const isNotepadOpen = screenState.sidebar && screenState.notifPopoutTabKey === "notes";
            if (isNotepadOpen) {
                screenState.sidebar = false;
            } else {
                if (root.hasFullscreen || !SidebarTabs.isEnabled("notes"))
                    return;
                screenState.notifPopoutTabKey = "notes";
                screenState.sidebar = true;
            }
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "notepad"
        description: "Toggle the notepad"
        onPressed: {
            const screenState = ShellState.forActive();
            const isNotepadOpen = screenState.sidebar && screenState.notifPopoutTabKey === "notes";
            if (isNotepadOpen) {
                screenState.sidebar = false;
            } else {
                if (root.hasFullscreen || !SidebarTabs.isEnabled("notes"))
                    return;
                screenState.notifPopoutTabKey = "notes";
                screenState.sidebar = true;
            }
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "sidebar"
        description: "Toggle sidebar"
        onPressed: {
            if (root.hasFullscreen || !GlobalConfig.sidebar.enabled)
                return;
            const screenState = ShellState.forActive();
            if (!screenState.sidebar)
                screenState.notifPopoutTabKey = "notifications";
            screenState.sidebar = !screenState.sidebar;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "utilities"
        description: "Toggle utilities"
        onPressed: {
            if (root.hasFullscreen)
                return;
            const screenState = ShellState.forActive();
            screenState.utilities = !screenState.utilities;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        // Same script the launcher's own "ocr"/"lens" action runs (see
        // modules/launcher/services/Actions.qml), just reachable without opening the launcher first
        name: "ocr"
        description: "Run OCR"
        onPressed: Quickshell.execDetached(["bash", Quickshell.shellPath("assets/ocr.sh")])
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "lens"
        description: "Run Google Lens"
        onPressed: {
            const extra = GlobalConfig.general.apps.browser ?? [];
            Quickshell.execDetached(["bash", Quickshell.shellPath("assets/lens.sh"), ...extra]);
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "aiChatPopout"
        description: "Toggle AI Chat"
        onPressed: {
            const screenState = ShellState.forActive();
            const isOpen = screenState.sidebar && screenState.notifPopoutTabKey === "aiChat";
            if (isOpen) {
                screenState.sidebar = false;
            } else {
                if (root.hasFullscreen || !SidebarTabs.isEnabled("aiChat"))
                    return;
                screenState.notifPopoutTabKey = "aiChat";
                screenState.sidebar = true;
            }
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "aichat"
        description: "Toggle AI Chat"
        onPressed: {
            const screenState = ShellState.forActive();
            const isOpen = screenState.sidebar && screenState.notifPopoutTabKey === "aiChat";
            if (isOpen) {
                screenState.sidebar = false;
            } else {
                if (root.hasFullscreen || !SidebarTabs.isEnabled("aiChat"))
                    return;
                screenState.notifPopoutTabKey = "aiChat";
                screenState.sidebar = true;
            }
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "timerPane"
        description: "Toggle Timer / Stopwatch / Alarm"
        onPressed: {
            const screenState = ShellState.forActive();
            const isOpen = screenState.sidebar && (screenState.notifPopoutTabKey === "timer" || screenState.timerPane);
            if (isOpen) {
                screenState.sidebar = false;
            } else {
                if (root.hasFullscreen)
                    return;
                screenState.notifPopoutTabKey = "timer";
                screenState.timerPane = false;
                screenState.sidebar = true;
            }
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "timer"
        description: "Toggle Timer / Stopwatch / Alarm"
        onPressed: {
            const screenState = ShellState.forActive();
            const isOpen = screenState.sidebar && (screenState.notifPopoutTabKey === "timer" || screenState.timerPane);
            if (isOpen) {
                screenState.sidebar = false;
            } else {
                if (root.hasFullscreen)
                    return;
                screenState.notifPopoutTabKey = "timer";
                screenState.timerPane = false;
                screenState.sidebar = true;
            }
        }
    }

    IpcHandler {
        function toggle(drawer: string): void {
            if (list().split("\n").includes(drawer)) {
                if (root.hasFullscreen && ["launcher", "session", "dashboard"].includes(drawer))
                    return;
                const screenState = ShellState.forActive();
                screenState[drawer] = !screenState[drawer];
            } else {
                console.warn(lc, `Drawer "${drawer}" does not exist`);
            }
        }

        function list(): string {
            const screenState = ShellState.forActive();
            return Object.keys(screenState).filter(k => typeof screenState[k] === "boolean").join("\n");
        }

        function isOpen(drawer: string): string {
            const screenState = ShellState.forActive();
            if (typeof screenState[drawer] !== "boolean")
                return "unknown";
            return screenState[drawer] ? "1" : "0";
        }

        target: "drawers"
    }

    IpcHandler {
        function open(query: string): void {
            const screenState = ShellState.forActive();
            if (!screenState)
                return;
            if (query !== undefined && query !== null && query !== "") {
                screenState.launcherSearchRequest = query;
            }
            screenState.launcher = true;
        }

        function close(): void {
            const screenState = ShellState.forActive();
            if (screenState)
                screenState.launcher = false;
        }

        target: "launcher"
    }

    IpcHandler {
        function open(): void {
            WindowFactory.create();
        }

        // Opens Nexus on one settings page, e.g. `caelestia shell nexus openPage updates` (see PageRegistry)
        function openPage(page: string): void {
            WindowFactory.create(null, {
                startPage: page
            });
        }

        target: "nexus"
    }

    IpcHandler {
        function open(tabName: string): void {
            const screenState = ShellState.forActive();
            if (tabName === "companion") {
                screenState.dashboardTab = 4;
            } else if (tabName === "weather") {
                screenState.dashboardTab = 3;
            } else if (tabName === "performance") {
                screenState.dashboardTab = 2;
            } else if (tabName === "media") {
                screenState.dashboardTab = 1;
            } else {
                screenState.dashboardTab = 0;
            }
            screenState.dashboard = true;
        }

        function close(): void {
            const screenState = ShellState.forActive();
            screenState.dashboard = false;
        }

        function toggle(): void {
            const screenState = ShellState.forActive();
            screenState.dashboard = !screenState.dashboard;
        }

        target: "dashboard"
    }

    IpcHandler {
        function info(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Info);
        }

        function success(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Success);
        }

        function warn(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Warning);
        }

        function error(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Error);
        }

        target: "toaster"
    }

    IpcHandler {
        function toggle(): void {
            NotchIsland.toggleVoice();
        }

        function listen(): void {
            NotchIsland.startVoice();
        }

        function stop(): void {
            NotchIsland.stopVoice();
        }

        target: "hitodama"
    }

    IpcHandler {
        function toggle(): void {
            NotchIsland.toggleExpanded();
        }

        function expand(): void {
            NotchIsland.expandedMode = true;
            NotchIsland.visibleWithWindows = true;
        }

        function collapse(): void {
            NotchIsland.expandedMode = false;
            NotchIsland.visibleWithWindows = false;
        }

        function toggleVisibility(): void {
            NotchIsland.toggleVisibleWithWindows();
        }

        function isExpanded(): bool {
            return NotchIsland.expandedMode;
        }

        target: "notch"
    }

    LoggingCategory {
        id: lc

        name: "caelestia.qml.shortcuts"
        defaultLogLevel: LoggingCategory.Info
    }
}
