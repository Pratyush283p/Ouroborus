pragma Singleton

import Quickshell
import Caelestia.Config

// NOTE(fork): rich system sound effects & micro-interactions from Anserin + system fallbacks.
// Each call is a detached, one-off sound player (pw-play / paplay) so overlapping sounds
// don't cut each other off.
Singleton {
    id: root

    readonly property string baseDir: Quickshell.shellPath("assets/sounds")

    readonly property var paths: ({
            click: baseDir + "/reusables/clickbutton/click.wav",
            click2: baseDir + "/reusables/clickbutton/click2.wav",
            toggle: baseDir + "/reusables/toggle/sfx.wav",
            switchTone: baseDir + "/network/switch.wav",
            connect: baseDir + "/network/connect.wav",
            disconnect: baseDir + "/network/disconnect.wav",
            snap: baseDir + "/network/silk_drag.wav",
            cameraClick: baseDir + "/claude/shot.wav",
            ocr: baseDir + "/claude/tick-1.wav",
            notification: baseDir + "/notifications/Botanica.wav",
            tip: baseDir + "/tutorial/tip.wav",
            lock: baseDir + "/reusables/draggable/lock.wav",
            screenLock: baseDir + "/reusables/draggable/lock.wav",
            screenUnlock: baseDir + "/start/start.wav",
            volumeTick: baseDir + "/reusables/draggable/tick.wav",
            chargingStarted: baseDir + "/network/bh_charge_up.wav",
            lowBattery: baseDir + "/warning/alert.wav",
            screenRecord: baseDir + "/claude/wave.wav",
            timerEnd: baseDir + "/notifications/Progress.wav"
        })

    // Status alerts use the notification volume; direct interaction feedback uses the SFX one
    readonly property var notificationEvents: ["lowBattery", "chargingStarted", "notification", "timerEnd"]

    function getCfg() {
        if (GlobalConfig.services && GlobalConfig.services.soundEffects)
            return GlobalConfig.services.soundEffects;
        return null;
    }

    function enabledFor(event) {
        const cfg = root.getCfg();
        if (!cfg || cfg.enabled === false)
            return true; // Enabled by default for rich micro-interactions
        return cfg[event] !== false;
    }

    function playFile(filePath, volumeScale) {
        const vScale = (typeof volumeScale === "number") ? volumeScale : 1.0;
        const cfg = root.getCfg();
        const baseVol = (cfg && cfg.sfxVolume !== undefined) ? cfg.sfxVolume : 0.7;
        const volume = baseVol * vScale;
        const scaled = Math.round(Math.max(0, Math.min(1, volume)) * 65536);
        Quickshell.execDetached(["sh", "-c", `if command -v pw-play >/dev/null 2>&1; then pw-play --volume ${volume} "${filePath}"; else paplay --volume ${scaled} "${filePath}"; fi`]);
    }

    function play(event) {
        if (!root.enabledFor(event))
            return;

        const path = root.paths[event];
        if (!path)
            return;

        const cfg = root.getCfg();
        let baseVol = 0.7;
        if (cfg) {
            baseVol = root.notificationEvents.includes(event) ? (cfg.notificationVolume !== undefined ? cfg.notificationVolume : 0.8) : (cfg.sfxVolume !== undefined ? cfg.sfxVolume : 0.7);
        }
        const scaled = Math.round(Math.max(0, Math.min(1, baseVol)) * 65536);
        Quickshell.execDetached(["sh", "-c", `if command -v pw-play >/dev/null 2>&1; then pw-play --volume ${baseVol} "${path}"; else paplay --volume ${scaled} "${path}"; fi`]);
    }

    function playClick() { root.play("click"); }
    function playToggle() { root.play("toggle"); }
    function playSnap() { root.play("snap"); }
    function playCapture() { root.play("cameraClick"); }
    function playOcr() { root.play("ocr"); }
    function playNotification() { root.play("notification"); }

    function playAlert(event) {
        const path = root.paths[event];
        if (!path)
            return;

        const cfg = root.getCfg();
        const volume = (cfg && cfg.notificationVolume !== undefined) ? cfg.notificationVolume : 0.7;
        const scaled = Math.round(Math.max(0, Math.min(1, volume)) * 65536);
        Quickshell.execDetached(["sh", "-c", `if command -v pw-play >/dev/null 2>&1; then pw-play --volume ${volume} "${path}"; else paplay --volume ${scaled} "${path}"; fi`]);
    }
}
