pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.components.misc

Singleton {
    id: root

    readonly property var toplevels: Hyprland.toplevels
    readonly property var workspaces: Hyprland.workspaces
    readonly property var monitors: Hyprland.monitors
    readonly property bool usingLua: Hyprland.usingLua

    readonly property HyprlandToplevel activeToplevel: {
        const t = (root.activeWindowAddr ? root.toplevels.values.find(w => w.address?.replace(/^0x/, "") === root.activeWindowAddr) : null) ?? Hyprland.activeToplevel ?? null;
        if (!t)
            return null;
        const wsName = t.workspace?.name ?? t.lastIpcObject?.workspace?.name ?? "";
        return wsName.startsWith("special:") || (focusedWorkspace?.toplevels.values.length ?? 0) > 0 || toplevelsForWs(activeWsId).length > 0 ? t : null;
    }
    readonly property HyprlandMonitor focusedMonitor: monitors.values.find(m => m.name === root.focusedMonName) ?? Hyprland.focusedMonitor ?? monitors.values[0] ?? null
    readonly property HyprlandWorkspace focusedWorkspace: activeWorkspaceFor(focusedMonitor) ?? Hyprland.focusedWorkspace
    readonly property int activeWsId: activeWsIdFor(focusedMonitor)

    // Hyprland 0.57+ omits numeric `id` on specialWorkspace / special workspaces in JSON IPC,
    // which leaves Quickshell's monitor activeWorkspace/lastIpcObject empty; track both from Hyprctl + rawEvent.
    property var monActiveWsId: ({})
    property var monSpecialName: ({})
    property string focusedMonName: ""
    property string activeWindowAddr: ""

    readonly property HyprKeyboard keyboard: extras.devices.keyboards.find(kb => kb.main) ?? null
    readonly property bool capsLock: keyboard?.capsLock ?? false
    readonly property bool numLock: keyboard?.numLock ?? false
    readonly property string defaultKbLayout: keyboard?.layout.split(",")[0] ?? "??"
    readonly property string kbLayoutFull: keyboard?.activeKeymap ?? Tr.trCtx("Unknown", "keyboard layout")
    readonly property string kbLayout: (kbMapVersion >= 0 ? kbMap.get(kbLayoutFull) : null) || defaultKbLayout || "??"
    property int kbMapVersion: 0
    property var kbMap: new Map()

    readonly property alias extras: extras
    readonly property alias options: extras.options
    readonly property alias devices: extras.devices

    property string _pendingClearSpecialMon: ""
    property string lastSpecialWorkspace: ""
    property bool gesturesRegistered

    signal configReloaded

    function scheduleClearStaleSpecialFocus(mon: string): void {
        _pendingClearSpecialMon = mon;
        clearSpecialFocusTimer.restart();
    }

    function activeWsIdFor(monitor: var, screen = null): int {
        const name = monitor?.name ?? screen?.name ?? root.focusedMonName;
        if (name && (root.monActiveWsId[name] ?? 0) > 0)
            return root.monActiveWsId[name];
        const ipcId = monitor?.activeWorkspace?.id ?? 0;
        return ipcId > 0 ? ipcId : 1;
    }

    function specialNameFor(monitor: var, screen = null): string {
        const name = monitor?.name ?? screen?.name ?? root.focusedMonName;
        if (name && root.monSpecialName[name] !== undefined)
            return root.monSpecialName[name];
        const ipcSpecial = monitor?.lastIpcObject?.specialWorkspace?.name;
        return typeof ipcSpecial === "string" ? ipcSpecial : "";
    }

    function activeWorkspaceFor(monitor: var, screen = null): HyprlandWorkspace {
        const id = activeWsIdFor(monitor, screen);
        return root.workspaces.values.find(w => w.id === id) ?? monitor?.activeWorkspace ?? null;
    }

    function isWorkspaceEmpty(monitor: var, screen = null): bool {
        const ws = activeWorkspaceFor(monitor, screen);
        const wsId = activeWsIdFor(monitor, screen);
        const tops = (ws && ws.toplevels?.values?.length > 0) ? ws.toplevels.values : toplevelsForWs(wsId);
        return tops.length === 0 || tops.every(t => t.lastIpcObject?.floating);
    }

    function hasFullscreenOn(monitor: var, screen = null, specialOnly = false): bool {
        const specialName = specialNameFor(monitor, screen);
        if (specialOnly) {
            if (!specialName)
                return false;
            const sws = root.workspaces.values.find(w => w.name === specialName);
            const tops = (sws && sws.toplevels?.values?.length > 0) ? sws.toplevels.values : toplevelsForWs(0, [], specialName);
            return tops.some(t => t.lastIpcObject?.fullscreen > 1);
        }
        const ws = activeWorkspaceFor(monitor, screen);
        const wsId = activeWsIdFor(monitor, screen);
        const tops = (ws && ws.toplevels?.values?.length > 0) ? ws.toplevels.values : toplevelsForWs(wsId);
        return tops.some(t => t.lastIpcObject?.fullscreen > 1);
    }

    function syncMonitorsFromHyprctl(): void {
        const mons = Hyprctl.monitors;
        if (!mons || mons.length === 0)
            return;

        const nextWs = Object.assign({}, root.monActiveWsId);
        const nextSpecial = Object.assign({}, root.monSpecialName);
        let nextFocused = root.focusedMonName;
        for (const m of mons) {
            if (!m?.name)
                continue;
            const wsId = Number(m.activeWorkspace?.id ?? 0);
            if (wsId > 0)
                nextWs[m.name] = wsId;
            if (m.specialWorkspace !== undefined)
                nextSpecial[m.name] = String(m.specialWorkspace?.name ?? "");
            if (m.focused)
                nextFocused = m.name;
        }
        root.monActiveWsId = nextWs;
        root.monSpecialName = nextSpecial;
        if (nextFocused)
            root.focusedMonName = nextFocused;
    }

    function handleHyprEvent(n: string, data: string, fromWatcher = false): void {
        if (n === "workspace" || n === "workspacev2") {
            const parts = data.split(",");
            const id = parseInt(parts[0], 10);
            const mon = root.focusedMonName || root.monitors.values[0]?.name || "";
            if (mon && !isNaN(id) && id > 0)
                root.monActiveWsId = Object.assign({}, root.monActiveWsId, {
                    [mon]: id
                });
            if (fromWatcher)
                Hyprland.refreshWorkspaces();
        } else if (n === "focusedmon" || n === "focusedmonv2") {
            const parts = data.split(",");
            const mon = parts[0] ?? "";
            if (mon) {
                root.focusedMonName = mon;
                const parsedId = parseInt(parts[1], 10);
                const wsId = !isNaN(parsedId) && parsedId > 0 ? parsedId : (root.workspaces.values.find(w => w.name === parts[1])?.id ?? 0);
                if (wsId > 0)
                    root.monActiveWsId = Object.assign({}, root.monActiveWsId, {
                        [mon]: wsId
                    });
            }
            if (fromWatcher)
                Hyprland.refreshWorkspaces();
        } else if (n === "activespecial") {
            const parts = data.split(",");
            const rawSpecial = parts[0] ?? "";
            const specialName = rawSpecial.startsWith("special:") ? rawSpecial : "";
            const mon = parts[1] || root.focusedMonName || root.monitors.values[0]?.name || "";
            const prevSpecial = mon ? String(root.monSpecialName[mon] ?? "") : "";
            if (mon)
                root.monSpecialName = Object.assign({}, root.monSpecialName, {
                    [mon]: specialName
                });
            if (mon && prevSpecial.startsWith("special:") && !specialName)
                root.scheduleClearStaleSpecialFocus(mon);
            if (fromWatcher)
                Hyprland.refreshWorkspaces();
        } else if (n === "activespecialv2") {
            const parts = data.split(",");
            const specialName = parts.find(p => p.startsWith("special:")) ?? "";
            const mon = (parts.length > 1 ? parts[parts.length - 1] : "") || root.focusedMonName || root.monitors.values[0]?.name || "";
            const prevSpecial = mon ? String(root.monSpecialName[mon] ?? "") : "";
            if (mon)
                root.monSpecialName = Object.assign({}, root.monSpecialName, {
                    [mon]: specialName
                });
            if (mon && prevSpecial.startsWith("special:") && !specialName)
                root.scheduleClearStaleSpecialFocus(mon);
            if (fromWatcher)
                Hyprland.refreshWorkspaces();
        } else if (n === "activewindowv2") {
            root.activeWindowAddr = data.trim().replace(/^0x/, "");
            if (fromWatcher)
                Hyprland.refreshToplevels();
        } else if (n === "moveworkspace" || n === "moveworkspacev2") {
            Hyprctl.update(false);
            if (fromWatcher)
                Hyprland.refreshWorkspaces();
        } else if (fromWatcher) {
            if (n === "configreloaded") {
                root.configReloaded();
                root.gesturesRegistered = false;
                root.reloadDynamicConfs();
            } else if (["openwindow", "closewindow", "movewindow"].includes(n)) {
                Hyprland.refreshToplevels();
                Hyprland.refreshWorkspaces();
            } else if (n.includes("mon")) {
                Hyprctl.update();
                Hyprland.refreshWorkspaces();
                Hyprland.refreshToplevels();
            } else if (n.includes("workspace")) {
                Hyprland.refreshWorkspaces();
            } else if (n.includes("window") || n.includes("group") || ["pin", "fullscreen", "changefloatingmode", "minimize"].includes(n)) {
                Hyprland.refreshToplevels();
            }
        }
    }

    function dispatch(request: string): void {
        Hyprland.dispatch(request);
    }

    function refreshToplevels(): void {
        Hyprland.refreshToplevels();
    }

    function focusWorkspace(ws: var): void {
        dispatch(usingLua ? `hl.dsp.focus({ workspace = "${ws}" })` : `workspace ${ws}`);
    }

    // Shows a workspace on a given monitor rather than wherever it already is: with one bar per monitor, a click on a
    // workspace in a bar belongs to that bar's screen. Plain focusWorkspace would send the focus off to whichever monitor
    // holds the workspace, so on the second screen a click on another monitor's workspace seemed to do nothing
    function focusWorkspaceOnMonitor(ws: var, monitorName: string): void {
        dispatch(usingLua ? `hl.dsp.focus({ monitor = "${monitorName}" })` : `focusmonitor ${monitorName}`);
        dispatch(usingLua ? `hl.dsp.focus({ workspace = "${ws}", on_current_monitor = true })` : `focusworkspaceoncurrentmonitor ${ws}`);
    }

    function focusMonitor(monitorName: string): void {
        dispatch(usingLua ? `hl.dsp.focus({ monitor = "${monitorName}" })` : `focusmonitor ${monitorName}`);
    }

    function toggleSpecial(name: string): void {
        dispatch(usingLua ? `hl.dsp.workspace.toggle_special("${name}")` : `togglespecialworkspace ${name}`);
    }

    // Prefer an existing named/occupied special workspace (e.g. music/communication) over spawning an empty scratchpad `special:special`
    function togglePreferredSpecial(): void {
        const candidates = root.workspaces.values.filter(w => w.name.startsWith("special:") && w.name !== "special:minimized");
        const named = candidates.filter(w => w.name !== "special:special");
        if (root.lastSpecialWorkspace && named.some(w => w.name === root.lastSpecialWorkspace)) {
            toggleSpecial(trimWsName(root.lastSpecialWorkspace));
            return;
        }
        const occupied = named.find(w => toplevelsForWs(0, [], w.name).length > 0 || (w.lastIpcObject?.windows ?? 0) > 0);
        const chosen = occupied ?? named[0] ?? candidates.find(w => w.name === "special:special");
        toggleSpecial(chosen ? trimWsName(chosen.name) : "special");
    }

    // The address as exposed by HyprlandToplevel.address (hex, without the 0x prefix)
    function focusWindow(address: string): void {
        if (!address)
            return;

        dispatch(usingLua ? `hl.dsp.focus({ window = "address:0x${address}" })` : `focuswindow address:0x${address}`);
    }

    // Moves a window to a workspace without following it there
    function moveWindowToWorkspace(address: string, ws: int): void {
        if (!address)
            return;

        dispatch(usingLua ? `hl.dsp.window.move({ workspace = ${ws}, follow = false, window = "address:0x${address}" })` : `movetoworkspacesilent ${ws},address:0x${address}`);
    }

    // Moves a window to a workspace, splitting it in on the given side (l/r/u/d) of whatever it
    // lands next to there, instead of wherever the target workspace's layout heuristic would put
    // it. The "preselect" layoutmsg that does this splits relative to whatever window is
    // currently *focused* on the active workspace - not whichever one the pointer happened to be
    // over, and not even necessarily on the target workspace at all. So this briefly focuses the
    // target workspace, then the specific target window within it (besideAddress, if one was
    // dropped near), issues the preselect and the move, then restores whatever was focused
    // before - all of it invisible as long as something else (the overview, in practice) is
    // covering the screen while this runs
    function moveWindowToWorkspaceSplit(address: string, ws: int, dir: string, besideAddress: string): void {
        if (!address || !dir)
            return;

        const previous = root.activeWsId;
        dispatch(usingLua ? `hl.dsp.focus({ workspace = "${ws}" })` : `workspace ${ws}`);
        if (besideAddress)
            root.focusWindow(besideAddress);
        dispatch(usingLua ? `hl.dsp.layout("preselect ${dir}")` : `layoutmsg preselect ${dir}`);
        root.moveWindowToWorkspace(address, ws);
        dispatch(usingLua ? `hl.dsp.focus({ workspace = "${previous}" })` : `workspace ${previous}`);
    }

    // Trades the places of two windows in a workspace's layout
    function swapWindows(address: string, other: string): void {
        if (!address || !other)
            return;

        if (usingLua) {
            dispatch(`hl.dsp.window.swap({ window = "address:0x${address}", target = "address:0x${other}" })`);
        } else {
            // The old dispatcher swaps the focused window with the target
            dispatch(`focuswindow address:0x${address}`);
            dispatch(`swapwindow address:0x${other}`);
        }
    }

    function cycleSpecialWorkspace(direction: string): void {
        const openSpecials = workspaces.values.filter(w => w.name.startsWith("special:") && w.lastIpcObject.windows > 0);

        if (openSpecials.length === 0)
            return;

        const activeSpecial = specialNameFor(focusedMonitor);

        if (!activeSpecial) {
            if (lastSpecialWorkspace) {
                const workspace = workspaces.values.find(w => w.name === lastSpecialWorkspace);
                if (workspace && workspace.lastIpcObject.windows > 0) {
                    focusWorkspace(lastSpecialWorkspace);
                    return;
                }
            }
            focusWorkspace(openSpecials[0].name);
            return;
        }

        const currentIndex = openSpecials.findIndex(w => w.name === activeSpecial);
        let nextIndex = 0;

        if (currentIndex !== -1) {
            if (direction === "next")
                nextIndex = (currentIndex + 1) % openSpecials.length;
            else
                nextIndex = (currentIndex - 1 + openSpecials.length) % openSpecials.length;
        }

        focusWorkspace(openSpecials[nextIndex].name);
    }

    function monitorNames(): list<string> {
        return monitors.values.map(e => e.name);
    }

    function monitorFor(screen: ShellScreen): HyprlandMonitor {
        return Hyprland.monitorFor(screen);
    }

    function trimWsName(name: string): string {
        return name.startsWith("special:") ? name.slice("special:".length) : name;
    }

    function toplevelsForWs(ws: int, ignoredTags = [], wsName = ""): list<HyprlandToplevel> {
        return toplevels.values.filter(t => {
            if (isToplevelIgnored(t, ignoredTags))
                return false;
            if (wsName)
                return t.workspace?.name === wsName || t.lastIpcObject?.workspace?.name === wsName;
            const tid = t.workspace?.id ?? -1;
            const ipcId = t.lastIpcObject?.workspace?.id ?? -1;
            return tid > 0 ? tid === ws : ipcId === ws;
        });
    }

    function isToplevelIgnored(toplevel: HyprlandToplevel, ignoredTags = []): bool {
        const ipc = toplevel?.lastIpcObject;
        if (!ipc?.class || !ipc.mapped)
            return true;

        return ipc.tags?.some(tag => ignoredTags.includes(tag.replace(/\*$/, ""))) ?? false;
    }

    // Trackpad gestures, registered here so they work without anyone editing their
    // Hyprland config. Lua only: the shell has no known-good keyword form for these
    function gestureConf(fingers: int, direction: string, shortcut: string): string {
        return `eval hl.gesture({ fingers = ${fingers}, direction = "${direction}", action = function() hl.dispatch(hl.dsp.global("caelestia:${shortcut}")) end })`;
    }

    // A reload drops the gestures, and reloadDynamicConfs can run more than once around
    // one (Hyprland then complains the repeat is shadowed), so register them once per load
    function reloadDynamicConfs(): void {
        if (usingLua) {
            const confs = ['eval hl.bind("Caps_Lock", hl.dsp.global("caelestia:refreshDevices"), { locked = true, non_consuming = true, ignore_mods = true, release = true })', 'eval hl.bind("Num_Lock", hl.dsp.global("caelestia:refreshDevices"), { locked = true, non_consuming = true, ignore_mods = true, release = true })', 'eval hl.bind("code:66", hl.dsp.global("caelestia:refreshDevices"), { locked = true, non_consuming = true, ignore_mods = true, release = true })'];
            if (!gesturesRegistered) {
                gesturesRegistered = true;

                if (GlobalConfig.notifPopout.gestures) {
                    const fingers = GlobalConfig.notifPopout.gestureFingers;
                    // Left opens the popout, or moves it between its tabs once it is open;
                    // right closes it whichever tab it is showing
                    confs.push(gestureConf(fingers, "left", "notifPopoutOpenOrNextTab"), gestureConf(fingers, "right", "notifPopoutClose"));
                }

                if (GlobalConfig.overview.gestures) {
                    const fingers = GlobalConfig.overview.gestureFingers;
                    confs.push(gestureConf(fingers, "up", "overviewOpen"), gestureConf(fingers, "down", "overviewClose"));
                }
            }
            extras.batchMessage(confs);
        } else {
            extras.batchMessage(["keyword bindlni ,Caps_Lock,global,caelestia:refreshDevices", "keyword bindlni ,Num_Lock,global,caelestia:refreshDevices", "keyword bindlni ,code:66,global,caelestia:refreshDevices"]);
        }
    }

    onUsingLuaChanged: reloadDynamicConfs()
    onMonSpecialNameChanged: {
        const specialName = specialNameFor(focusedMonitor);
        if (specialName && specialName.startsWith("special:"))
            lastSpecialWorkspace = specialName;
    }
    Component.onCompleted: {
        reloadDynamicConfs();
        syncMonitorsFromHyprctl();
        scheduleClearStaleSpecialFocus("");
    }

    Connections {
        function onMonitorsChanged(): void {
            root.syncMonitorsFromHyprctl();
        }

        target: Hyprctl
    }

    // Whether a screen of the shell has no monitor of Hyprland's tracked for it. That happens when a display is plugged in
    // while the shell is running and its add is missed: nothing then knows which workspace the screen is on, so the notch
    // takes the screen for an empty desktop and the bar's workspaces have nothing to click. Reads the monitor list itself
    // (not monitorFor) so it is re-worked out when the list changes
    readonly property bool untrackedScreen: Quickshell.screens.some(s => !Hyprland.monitors.values.some(m => m.name === s.name))
    property int resyncAttempts

    onUntrackedScreenChanged: resyncAttempts = 0

    Timer {
        interval: 800
        repeat: true
        running: root.untrackedScreen && root.resyncAttempts < 15
        onTriggered: {
            root.resyncAttempts++;
            Hyprland.refreshMonitors();
            Hyprland.refreshWorkspaces();
            Hyprland.refreshToplevels();
        }
    }

    Connections {
        function onRawEvent(event: HyprlandEvent): void {
            const n = event.name;
            root.handleHyprEvent(n, event.data, false);

            if (n.endsWith("v2"))
                return;

            if (n === "configreloaded") {
                root.configReloaded();
                root.gesturesRegistered = false;
                root.reloadDynamicConfs();
            } else if (["workspace", "moveworkspace", "activespecial", "focusedmon"].includes(n)) {
                Hyprland.refreshWorkspaces();
                Hyprland.refreshMonitors();
            } else if (["openwindow", "closewindow", "movewindow"].includes(n)) {
                Hyprland.refreshToplevels();
                Hyprland.refreshWorkspaces();
            } else if (n.includes("mon")) {
                // A screen coming or going moves workspaces and windows about as well as adding a monitor
                Hyprland.refreshMonitors();
                Hyprland.refreshWorkspaces();
                Hyprland.refreshToplevels();
            } else if (n.includes("workspace")) {
                Hyprland.refreshWorkspaces();
            } else if (n.includes("window") || n.includes("group") || ["pin", "fullscreen", "changefloatingmode", "minimize"].includes(n)) {
                Hyprland.refreshToplevels();
            }
        }

        target: Hyprland
    }

    // Independent socket2 reader so terminal bell storms or startup stalls never drop Hyprland events
    Process {
        id: socket2Watcher

        running: true
        command: [
            "python3", "-u", "-c",
            "import os,socket,sys;sig=os.environ.get('HYPRLAND_INSTANCE_SIGNATURE','');rt=os.environ.get('XDG_RUNTIME_DIR',f'/run/user/{os.getuid()}');s=socket.socket(socket.AF_UNIX,socket.SOCK_STREAM);s.connect(f'{rt}/hypr/{sig}/.socket2.sock');buf=b''\nwhile True:\n c=s.recv(65536)\n if not c: break\n buf+=c\n while b'\\n' in buf:\n  l,buf=buf.split(b'\\n',1)\n  if not l.startswith(b'bell>>'): sys.stdout.buffer.write(l+b'\\n');sys.stdout.buffer.flush()"
        ]
        stdout: SplitParser {
            onRead: data => {
                const sep = data.indexOf(">>");
                if (sep <= 0)
                    return;
                root.handleHyprEvent(data.slice(0, sep), data.slice(sep + 2), true);
            }
        }
        onExited: socket2Restart.restart()
    }

    Timer {
        id: socket2Restart

        interval: 1000
        onTriggered: socket2Watcher.running = true
    }

    Timer {
        id: clearSpecialFocusTimer

        interval: 15
        onTriggered: {
            const mon = root._pendingClearSpecialMon;
            root._pendingClearSpecialMon = "";
            if (!clearSpecialFocusProc.running) {
                clearSpecialFocusProc.targetMon = mon;
                clearSpecialFocusProc.running = true;
            }
        }
    }

    Process {
        id: clearSpecialFocusProc

        property string targetMon: ""

        command: ["python3", Quickshell.shellPath("scripts/widget-edit-workspace.py"), "--clear-special", targetMon]
    }

    Connections {
        function onLastIpcObjectChanged(): void {
            const specialName = root.specialNameFor(root.focusedMonitor);

            if (specialName && specialName.startsWith("special:")) {
                root.lastSpecialWorkspace = specialName;
            }
        }

        target: root.focusedMonitor
    }

    FileView {
        id: kbLayoutFile

        path: Quickshell.env("CAELESTIA_XKB_RULES_PATH") || "/usr/share/X11/xkb/rules/base.lst"
        onLoaded: {
            const nextMap = new Map();
            const layoutMatch = text().match(/! layout\n([\s\S]*?)\n\n/);
            if (layoutMatch) {
                const lines = layoutMatch[1].split("\n");
                for (const line of lines) {
                    if (!line.trim() || line.trim().startsWith("!"))
                        continue;

                    const match = line.match(/^\s*([a-z]{2,})\s+([a-zA-Z() ]+)$/);
                    if (match)
                        nextMap.set(match[2], match[1]);
                }
            }

            const variantMatch = text().match(/! variant\n([\s\S]*?)\n\n/);
            if (variantMatch) {
                const lines = variantMatch[1].split("\n");
                for (const line of lines) {
                    if (!line.trim() || line.trim().startsWith("!"))
                        continue;

                    const match = line.match(/^\s*([a-zA-Z0-9_-]+)\s+([a-z]{2,}): (.+)$/);
                    if (match)
                        nextMap.set(match[3], match[2]);
                }
            }

            root.kbMap = nextMap;
            root.kbMapVersion++;
        }
    }

    IpcHandler {
        function refreshDevices(): void {
            extras.refreshDevices();
        }

        function cycleSpecialWorkspace(direction: string): void {
            root.cycleSpecialWorkspace(direction);
        }

        function listSpecialWorkspaces(): string {
            return root.workspaces.values.filter(w => w.name.startsWith("special:") && w.lastIpcObject.windows > 0).map(w => w.name).join("\n");
        }

        target: "hypr"
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "refreshDevices"
        description: "Reload devices"
        onPressed: extras.refreshDevices()
        onReleased: extras.refreshDevices()
    }

    HyprExtras {
        id: extras

        usingLua: Hyprland.usingLua
    }
}
