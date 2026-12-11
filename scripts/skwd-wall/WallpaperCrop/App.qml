import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: win

    property string rawPath: Quickshell.env("SKWD_CROP_PATH") || ""
    property string imagePath: rawPath
    property string previewPath: ""
    property var savedCrops: ({})
    property real panX: 0.0
    property real panY: 0.0
    property real zoom: 1.0
    property bool saving: false
    property string saveError: ""
    property var pendingCrop
    readonly property string cropScript: `${Quickshell.env("HOME")}/.config/quickshell/WallpaperCrop/crop_wallpaper.py`

    function isVideo(p: string): bool {
        return /\.(mp4|webm|mkv|mov|avi)$/i.test(p);
    }

    function loadSavedForPath(): void {
        if (!rawPath) return;
        let orig = rawPath;
        for (const k in savedCrops) {
            if (savedCrops[k] && savedCrops[k].croppedPath === rawPath) {
                orig = k;
                break;
            }
        }
        imagePath = orig;
        const rec = savedCrops[orig];
        if (rec) {
            panX = typeof rec.panX === "number" ? rec.panX : 0.0;
            panY = typeof rec.panY === "number" ? rec.panY : 0.0;
            zoom = typeof rec.zoom === "number" ? rec.zoom : 1.0;
        }
        if (isVideo(orig)) {
            previewPath = "";
            videoFrameProc.command = ["python3", cropScript, "--video-preview", orig];
            videoFrameProc.running = true;
        } else {
            previewPath = orig;
        }
    }

    function pan(dx: real, dy: real): void {
        panX = Math.max(-0.5, Math.min(0.5, panX + dx));
        panY = Math.max(-0.5, Math.min(0.5, panY + dy));
    }

    function saveAndApply(): void {
        if (!imagePath || !previewPath || saving) return;
        saving = true;
        saveError = "";
        pendingCrop = { panX: panX, panY: panY, zoom: zoom };
        cropProc.command = [
            "python3",
            cropScript,
            imagePath,
            String(Math.round(win.width)),
            String(Math.round(win.height)),
            String(panX),
            String(panY),
            String(zoom)
        ];
        cropProc.running = true;
    }

    anchors { top: true; bottom: true; left: true; right: true }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "caelestia-wallpaper-crop"
    color: "#090b0e"

    Process {
        id: videoFrameProc

        stdout: StdioCollector {
            id: videoFrameOutput
        }
        onExited: code => {
            if (code === 0 && videoFrameOutput.text.trim())
                win.previewPath = videoFrameOutput.text.trim();
            else
                win.saveError = "Could not load a video preview.";
        }
    }

    FileView {
        id: cropStore

        printErrors: false
        blockWrites: true
        path: `${Quickshell.env("HOME")}/.local/share/caelestia/wallpaper_crops.json`
        onLoaded: {
            try {
                win.savedCrops = JSON.parse(text());
            } catch (e) {}
            win.loadSavedForPath();
        }
        onLoadFailed: win.loadSavedForPath()
    }

    Process {
        id: cropProc

        stdout: StdioCollector {
            id: cropOutput
        }
        onExited: code => {
            const out = cropOutput.text.trim();
            if (code !== 0 || !out) {
                win.saving = false;
                win.saveError = "Could not save the crop.";
                return;
            }
            applyProc.croppedPath = out;
            applyProc.running = true;
        }
    }

    Process {
        id: applyProc

        property string croppedPath

        command: ["python3", Quickshell.env("HOME") + "/.local/share/caelestia-shell/scripts/skwd-apply-wallpaper.py",
            win.imagePath, Quickshell.env("HOME") + "/.local/share/caelestia",
            (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/skwd-wall-v2/config.json", croppedPath]
        onExited: code => {
            if (code !== 0) {
                win.saving = false;
                win.saveError = "Could not apply the wallpaper.";
                return;
            }
            const copy = Object.assign({}, win.savedCrops);
            copy[win.imagePath] = Object.assign({}, win.pendingCrop, { croppedPath: croppedPath });
            cropStore.setText(JSON.stringify(copy));
            Quickshell.execDetached(["python3", win.cropScript, "--prepare-preview", win.imagePath, croppedPath]);
            Qt.quit();
        }
    }

    Item {
        id: rootFocus
        anchors.fill: parent
        focus: true
        Component.onCompleted: forceActiveFocus()

        Keys.onPressed: event => {
            if (win.saving) return;
            if (event.key === Qt.Key_Escape) Qt.quit();
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) win.saveAndApply();
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_A) win.pan(0.03, 0);
            else if (event.key === Qt.Key_Right || event.key === Qt.Key_D) win.pan(-0.03, 0);
            else if (event.key === Qt.Key_Up || event.key === Qt.Key_W) win.pan(0, 0.03);
            else if (event.key === Qt.Key_Down || event.key === Qt.Key_S) win.pan(0, -0.03);
            else if (event.key === Qt.Key_R) { win.panX = 0; win.panY = 0; win.zoom = 1.0; }
            else return;
            event.accepted = true;
        }

        Item {
            anchors.fill: parent
            clip: true

            Image {
                id: fullImg

                readonly property real imgAspect: (status === Image.Ready && implicitWidth > 0 && implicitHeight > 0) ? (implicitWidth / implicitHeight) : (16 / 9)
                readonly property real winAspect: (win.width > 0 && win.height > 0) ? (win.width / win.height) : (16 / 9)
                readonly property real baseW: imgAspect > winAspect ? (win.height * imgAspect) : win.width
                readonly property real baseH: imgAspect > winAspect ? win.height : (win.width / imgAspect)

                width: baseW * win.zoom
                height: baseH * win.zoom
                x: (win.width - width) * 0.5 + win.panX * Math.max(0, width - win.width)
                y: (win.height - height) * 0.5 + win.panY * Math.max(0, height - win.height)
                source: win.previewPath ? ("file://" + win.previewPath) : ""
                fillMode: Image.Stretch
                asynchronous: true
            }
        }

        // Subtle rule-of-thirds crop guide overlay
        Item {
            anchors.fill: parent
            Rectangle { x: parent.width / 3; width: 1; height: parent.height; color: Qt.rgba(1, 1, 1, 0.16) }
            Rectangle { x: parent.width * 2 / 3; width: 1; height: parent.height; color: Qt.rgba(1, 1, 1, 0.16) }
            Rectangle { y: parent.height / 3; height: 1; width: parent.width; color: Qt.rgba(1, 1, 1, 0.16) }
            Rectangle { y: parent.height * 2 / 3; height: 1; width: parent.width; color: Qt.rgba(1, 1, 1, 0.16) }
        }

        MouseArea {
            anchors.fill: parent
            property real lx: 0
            property real ly: 0
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            onPressed: mouse => { lx = mouse.x; ly = mouse.y; }
            onPositionChanged: mouse => {
                if (pressed) {
                    const maxDx = Math.max(1, fullImg.width - win.width);
                    const maxDy = Math.max(1, fullImg.height - win.height);
                    win.pan((mouse.x - lx) / maxDx, (mouse.y - ly) / maxDy);
                    lx = mouse.x; ly = mouse.y;
                }
            }
            onWheel: wheel => {
                win.zoom = Math.max(1.0, Math.min(3.0, win.zoom + (wheel.angleDelta.y > 0 ? 0.1 : -0.1)));
            }
        }

        // Bottom controls pill
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 28
            width: row.implicitWidth + 28
            height: 46
            radius: 23
            color: Qt.rgba(0.10, 0.11, 0.10, 0.92)
            border.width: 1
            border.color: Qt.rgba(0.75, 0.80, 0.60, 0.28)

            RowLayout {
                id: row
                anchors.centerIn: parent
                spacing: 10

                Text {
                    text: win.saveError || (videoFrameProc.running ? "Preparing preview…" : "Drag to pan")
                    color: "#c5ccb0"
                    font.pixelSize: 12
                }
                Text {
                    text: "Zoom " + win.zoom.toFixed(1) + "×"
                    color: "#edf3d4"
                    font.pixelSize: 12
                    font.weight: Font.Medium
                }
                Slider {
                    id: zoomSlider
                    Layout.preferredWidth: 130
                    from: 1.0
                    to: 3.0
                    stepSize: 0.05
                    value: win.zoom
                    onMoved: win.zoom = value
                }
                CropBtn { label: "Reset"; onClicked: { win.panX = 0; win.panY = 0; win.zoom = 1.0; } }
                CropBtn { label: "Cancel"; onClicked: { if (!win.saving) Qt.quit(); } }
                CropBtn { label: win.saving ? "Saving…" : "Save & Apply"; accent: true; onClicked: win.saveAndApply() }
            }
        }
    }

    component CropBtn: Rectangle {
        id: b
        property string label: ""
        property bool accent: false
        signal clicked
        Layout.preferredWidth: t.implicitWidth + 20
        Layout.preferredHeight: 30
        radius: 15
        color: accent ? "#a7b476" : (ma.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06))
        Text {
            id: t
            anchors.centerIn: parent
            text: b.label
            color: b.accent ? "#1a1d14" : "#edf3d4"
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: b.clicked()
        }
    }
}
