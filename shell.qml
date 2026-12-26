//@ pragma Env QS_CRASHREPORT_URL=https://github.com/caelestia-dots/shell/issues/new?template=crash.yml
//@ pragma DefaultEnv QS_NO_RELOAD_POPUP=1
//@ pragma DefaultEnv QS_DROP_EXPENSIVE_FONTS=1
// Keep the threaded renderer, but avoid the DRM syncobj protocol that can deadlock Qt after NVIDIA resume.
//@ pragma DefaultEnv QT_WAYLAND_DISABLED_INTERFACES=wp_linux_drm_syncobj_manager_v1
//@ pragma DefaultEnv __NV_DISABLE_EXPLICIT_SYNC=1
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded
//@ pragma DefaultEnv QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000
//@ pragma DefaultEnv MALLOC_ARENA_MAX=2
//@ pragma DefaultEnv MALLOC_TRIM_THRESHOLD_=131072

import "modules"
import "modules/drawers"
import "modules/background"
import "modules/bottomtext"
import "modules/areapicker"
import "modules/notifpopout"
import "modules/overview"
import "modules/taskmanager"
import "modules/osswitcher"
import "modules/remoteaccess"
import "modules/polkit"
import "modules/todopopout"
import "modules/notepadpopout"
import "modules/aichatpopout"
import "modules/dock"
import "modules/windowswitcher"
import "modules/lock"
import QtQuick
import Quickshell
import Caelestia
import Caelestia.Config
import qs.services
import qs.modules.areapicker
import qs.modules.background
import qs.modules.bottomtext
import qs.modules.drawers
import qs.modules.taskmanager
import qs.modules.osswitcher
import qs.modules.remoteaccess
import qs.modules.lock
import qs.daemons

ShellRoot {
    id: root

    settings.watchFiles: false

    Component.onCompleted: {
        // Force certain singletons to load on shell init instead of lazily (others are loaded by ServiceLoader)
        NotchIsland;
        // NOTE(fork): nothing else holds a reference to the alarms until the timer panel is opened,
        // and a singleton nobody has asked for is never built - which would leave every alarm
        // waiting on someone to go and look at it before it could ring
        Alarms;
        ShellBranding;
        WindowLayout;
        AiUsage;
    }

    FontLoader {
        source: Quickshell.shellPath("assets/google-sans-flex/GoogleSansFlex-VariableFont_GRAD,ROND,opsz,slnt,wdth,wght.ttf")
    }

    Binding {
        target: ShellState
        property: "shellRoot"
        value: root
    }

    // Modules

    // Scales continuous (trackpad) scroll deltas for every scrollable in the shell
    ScrollGain {}

    ServiceLoader {}
    // Asks for privileged actions in the shell's own prompt; see modules/polkit
    Polkit {}

    Background {}
    // TextOverlay {}
    Drawers {}
    AreaPicker {}
    NotifPopout {}
    Overview {}
    TaskManager {}
    OsSwitcher {}
    RemoteAccess {}
    TodoPopout {}
    NotepadPopout {}
    AiChatPopout {}
    Dock {
        id: appWheel
    }
    WindowSwitcher {
        id: windowSwitcher
    }
    Lock {
        id: lock
    }

    // Daemons
    Shortcuts {
        windowSwitcher: windowSwitcher
        dock: appWheel
    }
    BatteryMonitor {}
    IdleMonitors {
        lock: lock
    }
    WallpaperRotator {}
    MonitorIdentifier {
        id: monitorIdentifier
    }

    // Periodically reclaim transient QML/JS heap allocations from closed drawers and previews
    Timer {
        interval: 300000
        repeat: true
        running: true
        onTriggered: gc()
    }
}
