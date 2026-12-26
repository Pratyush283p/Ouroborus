pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Scope {
    id: root

    Variants {
        model: Screens.screens

        RemoteAccessWindow {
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
                state.remoteAccess = true;
        }

        function close(): void {
            for (const s of Screens.screens) {
                const state = ShellState.forScreen(s);
                if (state)
                    state.remoteAccess = false;
            }
        }

        function toggle(): void {
            const anyOpen = Screens.screens.some(s => ShellState.forScreen(s)?.remoteAccess);
            if (anyOpen)
                close();
            else
                open();
        }

        target: "remoteAccess"
    }
}
