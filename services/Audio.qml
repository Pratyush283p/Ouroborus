pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.components.misc
import qs.services
import qs.utils

Singleton {
    id: root

    property string previousSinkName: ""
    property string activeOutputId: ""
    property string lastToastOutputId: ""
    property bool initialOutputDone: false
    // The output the user picked last, and whether it has been put back yet this start
    property string lastOutput
    property bool outputStateLoaded
    property bool outputRestored
    property string previousSourceName: ""

    property list<PwNode> sinks: []
    property list<PwNode> sources: []
    property list<PwNode> streams: []

    // Port and multi-device mapping (Headphones vs Speakers / Line Out)
    property var portMap: ({})
    property var outputDevicesList: []
    property int hotplugRetriesLeft: 0

    readonly property PwNode sink: Pipewire.defaultAudioSink
    // The output device actually in use. While the equalizer is on the default sink is its filter chain, which is
    // not offered as a device, so this is the real one the chain hands the sound on to
    readonly property PwNode outputDevice: Equalizer.isInternalNode(sink) ? Equalizer.sinkByName(Equalizer.previousSink) : sink
    readonly property PwNode source: Pipewire.defaultAudioSource

    readonly property bool muted: !!sink?.audio?.muted
    readonly property real volume: sink?.audio?.volume ?? 0
    // Output counts as muted when it is turned all the way down as well as when the sink itself is muted: muting
    // here is a volume of 0 (see toggleMuted), but something else may still mute the sink
    readonly property bool silent: muted || volume <= 0
    // The level toggleMuted takes the volume back to
    property real volumeBeforeMute: 0

    readonly property bool sourceMuted: !!source?.audio?.muted
    readonly property real sourceVolume: source?.audio?.volume ?? 0

    readonly property alias cava: cava
    readonly property alias beatTracker: beatTracker

    // A tap on the OSD popping it out even when the value doesn't actually move
    signal volumeLimitReached()

    function setVolume(newVolume: real): void {
        if (sink?.ready && sink?.audio) {
            sink.audio.muted = false;
            sink.audio.volume = Math.max(0, Math.min(GlobalConfig.services.maxVolume, newVolume));
        }
    }

    // Mute is the volume at 0 rather than the sink's mute flag, so the slider shows it and moving the slider
    // is enough to undo it. Unmuting goes back to the level it was muted from, or half if there is none
    function toggleMuted(): void {
        if (!(sink?.ready && sink?.audio))
            return;

        const audio = sink.audio;
        if (audio.muted || audio.volume <= 0) {
            audio.muted = false;
            if (audio.volume <= 0)
                audio.volume = Math.min(GlobalConfig.services.maxVolume, root.volumeBeforeMute > 0 ? root.volumeBeforeMute : 0.5);
        } else {
            root.volumeBeforeMute = audio.volume;
            audio.volume = 0;
        }
    }

    // Keybind/scroll-wheel steps, as opposed to setVolume above: these shouldn't un-mute, since
    // stepping volume while muted is "change the level for when I unmute", not "unmute me now"
    function adjustVolume(newVolume: real): void {
        if (sink?.ready && sink?.audio)
            sink.audio.volume = Math.max(0, Math.min(GlobalConfig.services.maxVolume, newVolume));
    }

    function incrementVolume(amount: real): void {
        if (root.volume >= GlobalConfig.services.maxVolume) {
            root.volumeLimitReached();
            SoundEffects.play("volumeTick");
            return;
        }

        adjustVolume(volume + (amount || GlobalConfig.services.audioIncrement));
        SoundEffects.play("volumeTick");
    }

    function decrementVolume(amount: real): void {
        if (root.volume <= 0) {
            root.volumeLimitReached();
            SoundEffects.play("volumeTick");
            return;
        }

        adjustVolume(volume - (amount || GlobalConfig.services.audioIncrement));
        SoundEffects.play("volumeTick");
    }

    function setSourceVolume(newVolume: real): void {
        if (source?.ready && source?.audio) {
            source.audio.muted = false;
            source.audio.volume = Math.max(0, Math.min(GlobalConfig.services.maxVolume, newVolume));
        }
    }

    function incrementSourceVolume(amount: real): void {
        setSourceVolume(sourceVolume + (amount || GlobalConfig.services.audioIncrement));
    }

    function decrementSourceVolume(amount: real): void {
        setSourceVolume(sourceVolume - (amount || GlobalConfig.services.audioIncrement));
    }

    // Makes a device the output: through the equalizer when it is on, otherwise as the default sink itself
    function applyOutput(node: PwNode): void {
        if (Equalizer.chooseOutput(node))
            return;

        Pipewire.preferredDefaultAudioSink = node;
    }

    // What the user picks is remembered, so it is still the output after the shell restarts
    function setAudioSink(newSink: PwNode): void {
        if (!newSink)
            return;

        if (newSink.name !== lastOutput) {
            lastOutput = newSink.name;
            outputSaveTimer.restart();
        }

        // The device already in use: nothing more to change. This matters while the equalizer is on, because the
        // radio buttons in the bar popout report a click on the device they show as selected as soon as it is set,
        // and acting on that would take the default output back from the equalizer
        if (newSink === outputDevice)
            return;

        applyOutput(newSink);
    }

    // Puts the output the user last picked back once the device is there (and the equalizer, if it is on, is ready).
    // Only once per start, so a device chosen afterwards by other means is not overridden
    function restoreOutput(): void {
        if (outputRestored || !outputStateLoaded || !Pipewire.ready)
            return;

        const node = sinks.find(s => s.name === lastOutput);
        if (!node || (Equalizer.enabled && !Equalizer.available))
            return;

        outputRestored = true;
        if (node !== outputDevice)
            applyOutput(node);
    }

    function setAudioSource(newSource: PwNode): void {
        Pipewire.preferredDefaultAudioSource = newSource;
    }

    function cycleNextAudioOutput(): void {
        if (root.outputDevicesList.length > 1) {
            const currentIndex = root.outputDevicesList.findIndex(s => s.isCurrent);
            const nextIndex = (currentIndex + 1) % root.outputDevicesList.length;
            selectOutput(root.outputDevicesList[nextIndex]);
            return;
        }
        if (sinks.length === 0)
            return;

        const currentIndex = sinks.findIndex(s => s === outputDevice);
        const nextIndex = (currentIndex + 1) % sinks.length;
        setAudioSink(sinks[nextIndex]);
    }

    function getActiveOutputInfo(): var {
        if (root.outputDevicesList && root.outputDevicesList.length > 0) {
            const cur = root.outputDevicesList.find(d => d.isCurrent);
            if (cur) {
                return {
                    id: cur.id,
                    label: cur.label,
                    icon: cur.icon || "volume_up"
                };
            }
        }
        const s = root.outputDevice ?? root.sink;
        if (s) {
            const sinkInfo = root.portMap[s.name];
            const activePort = sinkInfo?.activePort ?? "";
            if (activePort.includes("headphone"))
                return { id: s.id + ":" + activePort, label: Tr.tr("Headphones"), icon: "headphones" };
            if (activePort.includes("lineout") || activePort.includes("speaker"))
                return { id: s.id + ":" + activePort, label: Tr.tr("Speakers"), icon: "speaker" };
            const clean = root.cleanDeviceName(s.description || s.name);
            return { id: s.id + ":" + activePort, label: clean || s.name, icon: "volume_up" };
        }
        return { id: "", label: Tr.trCtx("Unknown device", "unknown audio device"), icon: "volume_up" };
    }

    function selectOutput(item): void {
        if (!item)
            return;

        // Optimistic UI update so radio buttons switch instantly
        const updated = [];
        for (const dev of root.outputDevicesList) {
            dev.isCurrent = (dev.id === item.id);
            updated.push(dev);
        }
        root.outputDevicesList = updated;

        if (item.sink) {
            setAudioSink(item.sink);
        }
        if (item.portName && item.sinkName) {
            setSinkPort(item.sinkName, item.portName);
        }

        if (root.lastToastOutputId !== item.id) {
            root.lastToastOutputId = item.id;
            root.activeOutputId = item.id;
            previousSinkName = item.label;
            if (GlobalConfig.utilities.toasts.audioOutputChanged) {
                Toaster.toast(Tr.tr("Audio output changed"), Tr.tr("Now using: %1").arg(item.label), item.icon || "volume_up");
            }
        }
    }

    function setSinkPort(sinkName: string, portName: string): void {
        if (!sinkName || !portName)
            return;
        setPortProc.command = ["bash", Quickshell.shellPath("scripts/set-audio-output.sh"), sinkName, portName];
        setPortProc.running = true;
    }

    function refreshPorts(): void {
        if (!sinkPortsProc.running)
            sinkPortsProc.running = true;
    }

    function cleanDeviceName(raw: string): string {
        if (!raw)
            return "";
        return raw.replace(/\s*\([^)]*\)/g, "").replace(/analog stereo/gi, "").trim();
    }

    function rebuildOutputDevices(): void {
        const list = [];
        for (const s of root.sinks) {
            const sinkInfo = root.portMap[s.name];
            const ports = sinkInfo?.ports ?? [];
            const activePort = sinkInfo?.activePort ?? "";

            if (ports && ports.length > 1) {
                for (const port of ports) {
                    const isHeadphone = port.name.includes("headphone");
                    const isLineOut = port.name.includes("lineout") || port.name.includes("speaker");
                    let icon = "speaker";
                    let label = port.description || port.name;
                    if (isHeadphone) {
                        icon = "headphones";
                        label = Tr.tr("Headphones");
                    } else if (isLineOut) {
                        icon = "speaker";
                        label = Tr.tr("Speakers");
                    } else {
                        label = root.cleanDeviceName(label);
                    }

                    const isCur = ((root.outputDevice?.name ?? "") === s.name) && (activePort === port.name || (!activePort && isHeadphone));

                    list.push({
                        id: s.id + ":" + port.name,
                        sink: s,
                        sinkName: s.name,
                        portName: port.name,
                        label: label,
                        description: label,
                        icon: icon,
                        isCurrent: isCur
                    });
                }
            } else {
                let icon = "speaker";
                if (s.name.includes("bluez")) {
                    icon = "headphones";
                } else if (s.name.includes("hdmi")) {
                    icon = "tv";
                }
                const label = root.cleanDeviceName(s.description || s.name) || s.name;
                const isCur = (root.outputDevice?.name ?? "") === s.name;
                list.push({
                    id: s.id + ":default",
                    sink: s,
                    sinkName: s.name,
                    portName: activePort,
                    label: label,
                    description: label,
                    icon: icon,
                    isCurrent: isCur
                });
            }
        }
        root.outputDevicesList = list;

        const cur = list.find(d => d.isCurrent);
        if (cur) {
            root.activeOutputId = cur.id;
            if (!root.initialOutputDone) {
                root.initialOutputDone = true;
                root.lastToastOutputId = cur.id;
                previousSinkName = cur.label;
            } else if (root.lastToastOutputId && root.lastToastOutputId !== cur.id) {
                root.lastToastOutputId = cur.id;
                previousSinkName = cur.label;
                if (GlobalConfig.utilities.toasts.audioOutputChanged) {
                    Toaster.toast(Tr.tr("Audio output changed"), Tr.tr("Now using: %1").arg(cur.label), cur.icon || "volume_up");
                }
            }
        }
    }

    function setStreamVolume(stream: PwNode, newVolume: real): void {
        if (stream?.ready && stream?.audio) {
            stream.audio.muted = false;
            stream.audio.volume = Math.max(0, Math.min(GlobalConfig.services.maxVolume, newVolume));
        }
    }

    function setStreamMuted(stream: PwNode, muted: bool): void {
        if (stream?.ready && stream?.audio) {
            stream.audio.muted = muted;
        }
    }

    function getStreamVolume(stream: PwNode): real {
        return stream?.audio?.volume ?? 0;
    }

    function getStreamMuted(stream: PwNode): bool {
        return !!stream?.audio?.muted;
    }

    function getStreamName(stream: PwNode): string {
        if (!stream)
            return Tr.trCtx("Unknown", "unknown audio stream");
        // Try application name first, then description, then name
        return stream.properties["application.name"] || stream.description || stream.name || Tr.trCtx("Unknown application", "unknown application audio stream");
    }

    function sameNodes(current: var, next: var): bool {
        return current.length === next.length && Array.from(current).every((node, index) => node === next[index]);
    }

    function refreshNodes(): void {
        const newSinks = [];
        const newSources = [];
        const newStreams = [];

        for (const node of Pipewire.nodes.values) {
            if (!node.isStream) {
                if (node.isSink) {
                    // The equalizer's virtual sink is not an output device: offering it would
                    // route audio into something with no hardware behind it, and the shell
                    // remembers the pick, so it would stay routed there
                    if (Equalizer.isInternalNode(node))
                        continue;

                    newSinks.push(node);
                } else if (node.audio) {
                    newSources.push(node);
                }
            } else if (node.audio) {
                newStreams.push(node);
            }
        }

        if (!sameNodes(root.sinks, newSinks))
            root.sinks = newSinks;
        if (!sameNodes(root.sources, newSources))
            root.sources = newSources;
        if (!sameNodes(root.streams, newStreams))
            root.streams = newStreams;
    }

    onSinksChanged: {
        restoreOutput();
        root.rebuildOutputDevices();
        root.refreshPorts();
    }

    onSinkChanged: {
        root.refreshNodes();
        root.refreshPorts();
        if (!sink?.ready)
            return;

        const info = root.getActiveOutputInfo();
        if (root.initialOutputDone && root.lastToastOutputId && root.lastToastOutputId !== info.id) {
            root.lastToastOutputId = info.id;
            root.activeOutputId = info.id;
            previousSinkName = info.label;
            if (GlobalConfig.utilities.toasts.audioOutputChanged)
                Toaster.toast(Tr.tr("Audio output changed"), Tr.tr("Now using: %1").arg(info.label), info.icon || "volume_up");
        } else if (!root.initialOutputDone && info.id) {
            root.initialOutputDone = true;
            root.lastToastOutputId = info.id;
            previousSinkName = info.label;
        }
    }

    onSourceChanged: {
        root.refreshNodes();
        if (!source?.ready)
            return;

        const newSourceName = source.description || source.name || Tr.trCtx("Unknown device", "unknown audio device");

        if (previousSourceName && previousSourceName !== newSourceName && GlobalConfig.utilities.toasts.audioInputChanged)
            Toaster.toast(Tr.tr("Audio input changed"), Tr.tr("Now using: %1").arg(newSourceName), "mic");

        previousSourceName = newSourceName;
    }

    // Populate immediately: Pipewire.nodes may already be filled by the time this
    // lazily-loaded singleton is created, so onValuesChanged would never fire.
    Component.onCompleted: {
        refreshNodes();
        refreshPorts();
        previousSinkName = sink?.description || sink?.name || Tr.trCtx("Unknown device", "unknown audio device");
        previousSourceName = source?.description || source?.name || Tr.trCtx("Unknown device", "unknown audio device");
    }

    Connections {
        function onReadyChanged(): void {
            root.restoreOutput();
        }

        target: Pipewire
    }

    Connections {
        function onValuesChanged(): void {
            root.refreshNodes();
            root.refreshPorts();
            // PipeWire often exposes new USB/Bluetooth nodes before node.audio,
            // isSink, and description finish binding; re-check briefly so hotplug
            // devices appear in the taskbar audio popout right away.
            root.hotplugRetriesLeft = 4;
            hotplugRetryTimer.restart();
        }

        target: Pipewire.nodes
    }

    Connections {
        function onAvailableChanged(): void {
            root.restoreOutput();
        }

        target: Equalizer
    }

    FileView {
        id: outputState

        path: `${Paths.state}/audio-output.json`
        printErrors: false
        onLoaded: {
            try {
                const data = JSON.parse(text());
                if (typeof data.output === "string")
                    root.lastOutput = data.output;
            } catch (e) {
                // Nothing saved yet, or unreadable: nothing to put back
            }
            root.outputStateLoaded = true;
            root.restoreOutput();
        }
        onLoadFailed: root.outputStateLoaded = true
    }

    Timer {
        id: outputSaveTimer

        interval: 500
        onTriggered: outputState.setText(JSON.stringify({
            output: root.lastOutput
        }))
    }

    Timer {
        id: hotplugRetryTimer

        interval: 350
        repeat: true
        onTriggered: {
            root.refreshNodes();
            root.refreshPorts();
            if (--root.hotplugRetriesLeft <= 0)
                stop();
        }
    }

    Timer {
        id: periodicPortTimer

        interval: 20000
        running: true
        repeat: true
        onTriggered: root.refreshPorts()
    }

    // Always track the current defaults so volume/mute bind even if the lists
    // momentarily lag behind the default node.
    PwObjectTracker {
        objects: [root.sink, root.source, ...Pipewire.nodes.values].filter(n => n)
    }

    CavaProvider {
        id: cava

        bars: GlobalConfig.services.visualiserBars
    }

    BeatTracker {
        id: beatTracker
    }

    Process {
        id: sinkPortsProc

        command: ["pactl", "-f", "json", "list", "sinks"]
        stdout: StdioCollector {
            id: portCollector

            onStreamFinished: {
                try {
                    const parsed = JSON.parse(portCollector.text);
                    const map = {};
                    for (const s of parsed) {
                        map[s.name] = {
                            activePort: s.active_port || "",
                            ports: s.ports || []
                        };
                    }
                    root.portMap = map;
                    root.refreshNodes();
                    root.rebuildOutputDevices();
                } catch (e) {}
            }
        }
    }

    Process {
        id: setPortProc

        onExited: (code, status) => {
            sinkPortsProc.running = true;
        }
    }

    IpcHandler {
        function cycleOutput(): void {
            root.cycleNextAudioOutput();
        }

        function toggleOutput(): void {
            root.cycleNextAudioOutput();
        }

        function volumeUp(): void {
            root.incrementVolume(0);
        }

        function volumeDown(): void {
            root.decrementVolume(0);
        }

        function toggleMute(): void {
            root.toggleMuted();
        }

        target: "audio"
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "volumeUp"
        description: "Raise volume"
        onPressed: root.incrementVolume(0)
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "volumeDown"
        description: "Lower volume"
        onPressed: root.decrementVolume(0)
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "volumeMute"
        description: "Toggle mute"
        onPressed: root.toggleMuted()
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "cycleAudioOutput"
        description: "Cycle between Headphones, Speakers and connected outputs"
        onPressed: root.cycleNextAudioOutput()
    }
}
