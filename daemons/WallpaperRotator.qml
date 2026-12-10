import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.services

// NOTE(fork): switches to a random wallpaper when the shell starts and, while cycling is on, on a
// timer. Both are off by default and are set from Nexus -> Wallpaper & style -> Wallpapers. This is
// the same random pick the Random button uses, so the colour scheme follows it when the smart scheme
// is on.
Scope {
    id: root

    function scheduleRestore(): void {
        restoreTimer.remainingChecks = 2;
        restoreTimer.interval = 2000;
        restoreTimer.restart();
    }

    function rotate(): void {
        // The wallpaper is hidden, so a switch would recolour the shell with nothing to show for it
        if (!GlobalConfig.background.wallpaperEnabled)
            return;

        Wallpapers.setRandom();
    }

    Component.onCompleted: {
        root.scheduleRestore();
        if (GlobalConfig.background.randomWallpaperOnStart)
            root.rotate();
    }

    Connections {
        function onScreensChanged(): void {
            root.scheduleRestore();
        }

        target: Quickshell
    }

    Timer {
        id: restoreTimer

        property int remainingChecks: 0

        // Let the external wallpaper daemon reconcile output changes first.
        interval: 2000
        onTriggered: {
            if (restoreProc.running) {
                restart();
                return;
            }
            restoreProc.running = true;
            remainingChecks--;
            if (remainingChecks > 0) {
                interval = 3000;
                restart();
            }
        }
    }

    Process {
        id: restoreProc

        command: ["python3", Quickshell.shellPath("scripts/skwd-apply-wallpaper.py"), "--restore-missing"]
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    console.warn("Wallpaper renderer recovery:", text.trim());
            }
        }
    }

    Timer {
        // A zero interval would switch wallpapers as fast as the CLI can run
        interval: Math.max(1000, GlobalConfig.background.wallpaperCycleInterval)
        running: GlobalConfig.background.wallpaperCycle && GlobalConfig.background.wallpaperEnabled && !GameMode.enabled
        repeat: true

        // A new interval counts from where it was set, instead of keeping the old deadline
        onIntervalChanged: if (running) restart()
        onTriggered: root.rotate()
    }
}
