pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Scope {
    id: root

    Variants {
        model: Screens.screens

        OsSwitcherWindow {
            required property ShellScreen modelData

            screen: modelData
        }
    }

    IpcHandler {
        function open(): void {
            const mon = Hypr.focusedMonitor;
            const s = Screens.screens.find(sc => Hypr.monitorFor(sc) === mon) ?? Screens.screens[0];
            const state = ShellState.forScreen(s);
            if (state)
                state.osSwitcher = true;
        }

        function close(): void {
            for (const s of Screens.screens) {
                const state = ShellState.forScreen(s);
                if (state)
                    state.osSwitcher = false;
            }
        }

        function toggle(): void {
            const anyOpen = Screens.screens.some(s => ShellState.forScreen(s)?.osSwitcher);
            if (anyOpen)
                close();
            else
                open();
        }

        target: "osSwitcher"
    }
}
