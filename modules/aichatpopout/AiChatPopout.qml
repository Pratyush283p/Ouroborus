import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Scope {
    id: root

    function setActive(open: bool): void {
        const state = ShellState.forActive();
        if (!state)
            return;

        if (open) {
            if (!SidebarTabs.isEnabled("aiChat"))
                return;
            state.notifPopoutTabKey = "aiChat";
        }
        state.sidebar = open;
    }

    function toggle(): void {
        const state = ShellState.forActive();
        if (state)
            root.setActive(!(state.sidebar && state.notifPopoutTabKey === "aiChat"));
    }

    IpcHandler {
        function open(): void {
            root.setActive(true);
        }

        function close(): void {
            root.setActive(false);
        }

        function toggle(): void {
            root.toggle();
        }

        target: "aichat"
    }
}
