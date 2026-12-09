pragma ComponentBehavior: Bound;

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import M3Shapes
import Caelestia.Config
import qs.components
import qs.components.filedialog
import qs.components.images
import qs.services
import qs.utils
import QtMultimedia
import Quickshell.Services.UPower

Item {
    id: root

    property var screen
    property bool occupied: false
    readonly property var shapes: Wallpapers.shapes || [MaterialShape.Circle, MaterialShape.Square, MaterialShape.Diamond, MaterialShape.ClamShell, MaterialShape.Pentagon, MaterialShape.Gem, MaterialShape.Clover4Leaf, MaterialShape.SoftBurst, MaterialShape.Cookie6Sided]

    property string source: Wallpapers.current
    property var current
    property bool completed
    property string previousThumb: ""
    property string transitionCutoutPath: ""
    property string transitionAccentColor: "#88d4ff"
    property bool subjectTransitionActive: false

    function triggerSubjectTransition(path: string): void {
        if (!path || !Wallpapers.animsEnabled)
            return;
        root.transitionCutoutPath = "";
        const venvPy = Quickshell.shellPath("scripts/companion/.venv/bin/python");
        const script = Quickshell.shellPath("scripts/caelestia-depth-cutout.py");
        cutoutLookupProc.command = ["sh", "-c", `if [ -x "$1" ]; then "$1" "$2" "$3"; else python3 "$2" "$3"; fi`, "sh", venvPy, script, path];
        cutoutLookupProc.running = true;
    }

    function isVideoSource(path) {
        return typeof path === 'string' && path.match(/\.(mp4|mkv|webm|avi|mov)$/i);
    }

    function videoThumbSource(path) {
        if (!path || !isVideoSource(path))
            return "";

        const clean = String(path).replace(/^file:\/\//, "");
        const fileName = clean.split("/").pop();
        return fileName ? `${Paths.cache}/live_thumbs/${fileName}.jpg` : "";
    }

    function createMediaForSource(path) {
        if (isVideoSource(path)) {
            return videoComp.createObject(root, {
                path: path,
                thumbnailSource: videoThumbSource(path)
            });
        }
        return imgComp.createObject(root, { path: path });
    }

    onSourceChanged: {
        if (!source) {
            if (current) {
                current.destroy();
            }
            current = null;
            previousThumb = "";
            return;
        }

        if (current) {
            current.z = 0;
            current.opacity = 1;
            current.visible = true;
        }

        const newMedia = createMediaForSource(source);
        newMedia.z = 1;
        newMedia.opacity = 0;
        current = newMedia;
        previousThumb = "";
        triggerSubjectTransition(source);
    }

    Component.onCompleted: {
        completed = true;
        if (!current && source) {
            Qt.callLater(() => {
                if (!current && source) {
                    current = createMediaForSource(source);
                }
            });
        }
    }

    Loader {
        asynchronous: true
        anchors.fill: parent

        active: root.completed && !root.source

        sourceComponent: StyledRect {
            color: Colours.palette.m3surfaceContainer

            Row {
                anchors.centerIn: parent
                spacing: Tokens.spacing.largeIncreased

                MaterialIcon {
                    text: "sentiment_stressed"
                    color: Colours.palette.m3onSurfaceVariant
                    fontStyle: Tokens.font.icon.builders.extraLarge.scale(5).build()
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.spacing.small

                    StyledText {
                        text: qsTr("Wallpaper missing?")
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.builders.large.size(28 * 2).weight(Font.Bold).build()
                    }

                    StyledRect {
                        implicitWidth: selectWallText.implicitWidth + Tokens.padding.extraLargeIncreased
                        implicitHeight: selectWallText.implicitHeight + Tokens.padding.small

                        radius: Tokens.rounding.full
                        color: Colours.palette.m3primary

                        FileDialog {
                            id: dialog

                            title: qsTr("Select a wallpaper")
                            filterLabel: qsTr("Image files")
                            filters: Images.validImageExtensions
                            onAccepted: path => Wallpapers.setWallpaper(path)
                        }

                        StateLayer {
                            radius: parent.radius
                            color: Colours.palette.m3onPrimary
                            onClicked: dialog.open()
                        }

                        StyledText {
                            id: selectWallText

                            anchors.centerIn: parent

                            text: qsTr("Set it now!")
                            color: Colours.palette.m3onPrimary
                            font: Tokens.font.body.large
                        }
                    }
                }
            }
        }
    }

    Component {
        id: videoComp

        Item {
            id: vidRoot
            property bool isVideo: true
            property string path
            property string thumbnailSource: ""
            property bool hasPlayedOnce: false
            property bool failedPermanent: false
            property int retryCount: 0
            readonly property bool inGameMode: GameMode.enabled
            readonly property string resolvedPlayback: {
                const cache = Wallpapers.propertiesCache;
                return path ? Wallpapers.playbackPath(path) : "";
            }
            property bool isReady: failedPermanent || player.mediaStatus === MediaPlayer.LoadedMedia || player.mediaStatus === MediaPlayer.BufferedMedia || player.mediaStatus === MediaPlayer.BufferingMedia || player.playbackState === MediaPlayer.PlayingState || player.playbackState === MediaPlayer.PausedState
            readonly property real maxRadius: Math.sqrt(width * width + height * height)
            property real maskRadius: 0
            property int currentShape: root.shapes[Math.floor(Math.random() * root.shapes.length)] ?? MaterialShape.Circle
            anchors.fill: parent
            opacity: 0
            layer.enabled: maskAnim.running
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: maskSourceItem
            }

            Component.onDestruction: {
                player.stop();
                player.source = "";
            }

            function beginTransition() {
                if (!Wallpapers.animsEnabled) {
                    opacity = 1;
                    maskRadius = maxRadius;
                    return;
                }
                // When animations are enabled, set opacity immediately and let mask control visibility
                opacity = 1;
                currentShape = root.shapes[Math.floor(Math.random() * root.shapes.length)] ?? MaterialShape.Circle;
                maskRadius = 0;
                maskAnim.restart();
            }

            onIsReadyChanged: {
                if (isReady && opacity === 0) {
                    beginTransition();
                }
            }

            MediaPlayer {
                id: player
                source: (!vidRoot.failedPermanent && vidRoot.resolvedPlayback) ? "file://" + vidRoot.resolvedPlayback : ""
                videoOutput: videoOutput
                audioOutput: null
                loops: MediaPlayer.Infinite

                function safePlay(): void {
                    if (vidRoot.failedPermanent)
                        return;
                    vidRoot.hasPlayedOnce = true;
                    play();
                }

                property bool isCovered: {
                    if (vidRoot.inGameMode) return true;
                    try {
                        if (Wallpapers.showPreview) return false;

                        // Master switch: if behavior is disabled, don't auto-pause
                        if (!Wallpapers.behaviorEnabled) return false;

                        if (Wallpapers.pauseOnGameMode && GameMode.enabled) return true;
                        
                        if (Wallpapers.batteryLimitEnabled && Wallpapers.batteryLimit > 0 && UPower.displayDevice && UPower.displayDevice.isPresent && UPower.displayDevice.isLaptopBattery) {
                            if (UPower.displayDevice.state === UPowerDeviceState.Discharging && (UPower.displayDevice.percentage * 100) <= Wallpapers.batteryLimit) {
                                return true;
                            }
                        }

                        if (Wallpapers.pauseOnFullscreen && typeof Hypr !== 'undefined' && Hypr && Hypr.activeToplevel && Hypr.activeToplevel.lastIpcObject && Hypr.activeToplevel.lastIpcObject.fullscreen) {
                            return true;
                        }

                        if (Wallpapers.pauseWhenCovered && (root.occupied || (typeof Hypr !== 'undefined' && Hypr && (() => {
                            const mon = root.screen ? Hypr.monitorFor(root.screen) : Hypr.focusedMonitor;
                            const ws = mon?.activeWorkspace;
                            if (ws && ws.toplevels && ws.toplevels.values && ws.toplevels.values.length > 0) {
                                return !ws.toplevels.values.every(t => t.lastIpcObject?.floating);
                            }
                            return false;
                        })()))) {
                            return true;
                        }

                        return false;
                    } catch (e) {
                        return false;
                    }
                }

                onIsCoveredChanged: {
                    if (isCovered) {
                        player.pause();
                    } else if (root.current === vidRoot) {
                        if (player.playbackState === MediaPlayer.PausedState || player.playbackState === MediaPlayer.StoppedState) {
                            player.safePlay();
                        }
                    }
                }

                onErrorOccurred: (error, errorString) => {
                    if (error !== MediaPlayer.NoError && vidRoot.path && !vidRoot.failedPermanent) {
                        if (vidRoot.retryCount < 3) {
                            vidRoot.retryCount++;
                            retryTimer.interval = vidRoot.retryCount * 500;
                            retryTimer.restart();
                        } else {
                            vidRoot.failedPermanent = true;
                        }
                    }
                }

                Component.onCompleted: {
                    if (!isCovered)
                        safePlay();
                }
            }

            Timer {
                id: retryTimer

                repeat: false
                onTriggered: {
                    if (!vidRoot.path || vidRoot.failedPermanent)
                        return;
                    if (!player.isCovered && root.current === vidRoot) {
                        player.safePlay();
                    }
                }
            }

            Item {
                id: maskWrapper
                anchors.fill: parent
                visible: maskAnim.running

                MaterialShape {
                    anchors.centerIn: parent
                    width: vidRoot.maxRadius * 2
                    height: vidRoot.maxRadius * 2
                    shape: vidRoot.currentShape
                    color: "white"
                    scale: vidRoot.maxRadius > 0 ? (vidRoot.maskRadius / vidRoot.maxRadius) : 0
                }
            }

            ShaderEffectSource {
                id: maskSourceItem
                sourceItem: maskWrapper
                anchors.fill: parent
                hideSource: true
                live: maskAnim.running
                visible: false
            }

            CachingImage {
                id: thumbPreview
                anchors.fill: parent
                path: vidRoot.thumbnailSource || ""
                visible: !!path && opacity > 0
                opacity: (vidRoot.failedPermanent || vidRoot.inGameMode || !vidRoot.hasPlayedOnce || player.playbackState !== MediaPlayer.PlayingState) ? 1 : 0
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                smooth: true
                Behavior on opacity {
                    NumberAnimation {
                        duration: Math.max(1, Math.min(2000, Wallpapers.animationDuration || 500))
                        easing.type: Easing.InOutCubic
                    }
                }
            }

            VideoOutput {
                id: videoOutput
                anchors.fill: parent
                fillMode: VideoOutput.PreserveAspectCrop
            }

            NumberAnimation {
                id: animVid
                target: vidRoot
                property: "opacity"
                duration: Math.max(1, Math.min(2000, Wallpapers.animationDuration || 500))
                from: 0
                to: 1
            }

            NumberAnimation {
                id: maskAnim
                target: vidRoot
                property: "maskRadius"
                duration: Math.max(1, Math.min(2000, Wallpapers.animationDuration || 500))
                from: 0
                to: vidRoot.maxRadius
                easing.type: Easing.InOutCubic
            }

            Timer {
                running: root.current !== vidRoot && root.current?.isReady
                interval: typeof maskAnim !== 'undefined' ? maskAnim.duration : 500
                onTriggered: {
                    player.stop();
                    player.source = "";
                    vidRoot.destroy();
                }
            }

            Timer {
                running: root.current !== vidRoot
                interval: 5000
                onTriggered: {
                    player.stop();
                    player.source = "";
                    vidRoot.destroy();
                }
            }

            onPathChanged: {
                if (!path) {
                    player.stop();
                    player.source = "";
                    return;
                }

                retryCount = 0;
                failedPermanent = false;
                hasPlayedOnce = false;
                root.previousThumb = "";
                thumbnailSource = root.videoThumbSource(path);
                opacity = 0;

                Wallpapers.ensurePlaybackCache(path);

                if (!player.isCovered) {
                    player.safePlay();
                }
            }

            onResolvedPlaybackChanged: {
                if (!resolvedPlayback || !path)
                    return;
                if (!player.isCovered)
                    player.safePlay();
            }
        }
    }

    Component {
        id: imgComp

        CachingImage {
            id: img

            property bool isVideo: false
            property bool isReady: status === Image.Ready
            readonly property real maxRadius: Math.sqrt(width * width + height * height)
            property real maskRadius: 0
            property int currentShape: root.shapes[Math.floor(Math.random() * root.shapes.length)] ?? MaterialShape.Circle

            anchors.fill: parent
            opacity: 0
            layer.enabled: maskAnim.running
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: maskSourceItem
            }

            function beginTransition() {
                if (!Wallpapers.animsEnabled) {
                    opacity = 1;
                    maskRadius = maxRadius;
                    return;
                }
                // When animations are enabled, set opacity immediately and let mask control visibility
                opacity = 1;
                currentShape = root.shapes[Math.floor(Math.random() * root.shapes.length)] ?? MaterialShape.Circle;
                maskRadius = 0;
                maskAnim.restart();
            }

            onStatusChanged: {
                if (status === Image.Ready)
                    beginTransition();
            }

            Item {
                id: maskWrapper
                anchors.fill: parent
                visible: maskAnim.running

                MaterialShape {
                    anchors.centerIn: parent
                    width: img.maxRadius * 2
                    height: img.maxRadius * 2
                    shape: img.currentShape
                    color: "white"
                    scale: img.maxRadius > 0 ? (img.maskRadius / img.maxRadius) : 0
                }
            }

            ShaderEffectSource {
                id: maskSourceItem
                sourceItem: maskWrapper
                anchors.fill: parent
                hideSource: true
                live: maskAnim.running
                visible: false
            }

            Anim on opacity {
                id: anim

                type: Anim.SlowEffects
                running: false
                from: 0
                to: 1
            }

            NumberAnimation {
                id: maskAnim
                target: img
                property: "maskRadius"
                duration: Math.max(1, Math.min(2000, Wallpapers.animationDuration || 500))
                from: 0
                to: img.maxRadius
                easing.type: Easing.InOutCubic
            }

            Timer {
                running: root.current !== img && (root.current?.isReady || img.status === Image.Error)
                interval: maskAnim.duration || 500
                onTriggered: {
                    img.source = "";
                    img.destroy();
                }
            }

            Timer {
                running: root.current !== img
                interval: 5000
                onTriggered: {
                    img.source = "";
                    img.destroy();
                }
            }
        }
    }

    Process {
        id: cutoutLookupProc

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const info = JSON.parse(text.trim());
                    if (typeof info.accentColor === "string" && info.accentColor)
                        root.transitionAccentColor = info.accentColor;
                    if (info.cutout && !root.isVideoSource(root.source)) {
                        root.transitionCutoutPath = info.cutout;
                        subjectPopAnim.restart();
                    }
                } catch (e) {}
            }
        }
    }

    // Subject-aware inter-wallpaper transition overlay (skwd-wall inspired):
    // Pops the incoming wallpaper's ONNX subject cutout forward with depth motion
    // while the background sweeps in, then fades cleanly away once settled.
    Item {
        id: subjectTransitionLayer

        z: 10
        anchors.fill: parent
        visible: root.subjectTransitionActive && root.transitionCutoutPath !== ""

        property real prog: 0

        Image {
            id: transitionCutoutImg

            anchors.fill: parent
            source: root.transitionCutoutPath ? Qt.resolvedUrl(root.transitionCutoutPath) : ""
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
            smooth: true
            scale: 1.09 - 0.09 * subjectTransitionLayer.prog
            transform: Translate {
                y: 26 * (1.0 - subjectTransitionLayer.prog)
            }
            opacity: subjectTransitionLayer.prog < 0.72
                ? Math.min(1.0, subjectTransitionLayer.prog / 0.28)
                : Math.max(0.0, (1.0 - subjectTransitionLayer.prog) / 0.28)
        }

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: Math.max(0.05, Math.min(0.95, subjectTransitionLayer.prog)); color: Qt.alpha(root.transitionAccentColor, 0.22 * (1.0 - subjectTransitionLayer.prog)) }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }
    }

    NumberAnimation {
        id: subjectPopAnim

        target: subjectTransitionLayer
        property: "prog"
        from: 0.0
        to: 1.0
        duration: Math.max(350, Math.min(2000, (Wallpapers.animationDuration || 500) + 220))
        easing.type: Easing.OutCubic
        onStarted: root.subjectTransitionActive = true
        onFinished: {
            root.subjectTransitionActive = false;
            root.transitionCutoutPath = "";
        }
    }
}
