pragma ComponentBehavior: Bound

// Ported from dhrruvsharma/shell at 7b79d0f (GPL-3.0).
import "AppTrie.js" as AppTrie
import QtQuick
import QtQuick.Shapes
import Quickshell
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.launcher.services

// One branch of the launcher's tree (LauncherTrie) and what's at its end:
// a fork (its knot), a bud (a branch not opened yet: its knot, how many
// apps and the first few of them), or an app (its icon and name; the
// chosen one blooms, with what it is and its actions). The branch carries
// its letters just before its end, and grows out of its parent when it
// comes, withers and droops when the query rules it out.
Item {
    id: node

    required property LauncherTrie scene
    required property string nkey
    required property string kind
    required property string path
    required property string label
    required property int depth
    required property real nx
    required property real ny
    required property real px
    required property real py
    required property real wn
    required property bool lit
    required property bool sel
    required property string appId
    required property int count
    required property string icons
    required property bool graft
    required property bool gone

    readonly property var app: appId ? scene.trie.byId[appId] ?? null : null
    readonly property bool isApp: kind === "leaf"
    readonly property bool isBud: kind === "bud"
    readonly property string style: scene.branchStyle
    readonly property color ink: scene.light

    // Where it is, gliding as the tree is laid out again.
    property real ax: nx
    property real ay: ny
    property real apx: px
    property real apy: py

    // 0 → 1 as the branch grows out of its parent, then what's at its end
    // opens. Each root gets its own deterministic timing so lines arrive and
    // reveal their apps independently rather than in lockstep.
    property real grow: 0
    property real bloom: 0
    property real life: gone ? 0 : 1

    readonly property real droop: (1 - life) * 16
    // Deterministic pseudo-random [0, 1) per branch key.
    readonly property real seedHash: {
        let h = 2166136261;
        for (let i = 0; i < nkey.length; i++) {
            h ^= nkey.charCodeAt(i);
            h = Math.imul(h, 16777619);
        }
        return ((h >>> 0) % 1000) / 1000;
    }
    readonly property real seedHash2: {
        let h = 5381;
        for (let i = nkey.length - 1; i >= 0; i--)
            h = Math.imul(h, 33) ^ nkey.charCodeAt(i);
        return ((h >>> 0) % 1000) / 1000;
    }
    readonly property real branchLength: Math.hypot(nx - px, ny - py)
    readonly property int rootDelay: (scene.initialOpen ? 150 : 0) + Math.min(4, Math.max(0, depth - 1)) * 65 + Math.round(seedHash * (scene.initialOpen ? 230 : 75))
    readonly property int rootDuration: Math.round(Math.min(540, Math.max(170, branchLength * 1.15)) * (0.72 + seedHash2 * 0.62))
    readonly property var branchGeom: {
        const pad = 12;
        const x0 = Math.min(node.apx, node.ax);
        const y0 = Math.min(node.apy, node.ay + node.droop) - pad;
        return {
            x0: x0,
            y0: y0,
            w: Math.max(1, Math.max(node.ax, node.apx) - x0 + 2),
            h: Math.abs(node.ay + node.droop - node.apy) + 2 * pad,
            part: AppTrie.branchPartial(node.style, node.apx - x0, node.apy - y0, node.ax - x0, node.ay + node.droop - y0, node.grow)
        };
    }

    Behavior on ax {
        NumberAnimation {
            duration: 280
            easing.type: Easing.OutCubic
        }
    }
    Behavior on ay {
        NumberAnimation {
            duration: 280
            easing.type: Easing.OutCubic
        }
    }
    Behavior on apx {
        NumberAnimation {
            duration: 280
            easing.type: Easing.OutCubic
        }
    }
    Behavior on apy {
        NumberAnimation {
            duration: 280
            easing.type: Easing.OutCubic
        }
    }

    Behavior on life {
        NumberAnimation {
            duration: 260
            easing.type: Easing.InCubic
        }
    }

    Component.onCompleted: {
        if (PowerSaving.animations) {
            growIn.start();
        } else {
            grow = 1;
            bloom = 1;
        }
    }

    SequentialAnimation {
        id: growIn

        PauseAnimation {
            duration: node.rootDelay
        }
        NumberAnimation {
            target: node
            property: "grow"
            to: 1
            duration: node.rootDuration
            easing.type: Easing.InOutCubic
        }
        NumberAnimation {
            target: node
            property: "bloom"
            to: 1
            duration: 190
            easing.type: Easing.OutBack
            easing.overshoot: 1.35
        }
    }

    anchors.fill: parent
    // Fading out towards the top and bottom of the screen, where the rows
    // that don't fit run off.

    readonly property real edgeFade: Math.max(0, Math.min(1, (ay - scene.freeT - 40) / 110, (scene.freeT + scene.freeH - 70 - ay) / 110))

    opacity: life * (lit ? Math.max(0.35, edgeFade) : edgeFade)

    z: lit ? 2 : 1

    readonly property real stroke: (lit ? 1.4 : 1) * (1.1 + 3.4 * Math.sqrt(wn))

    readonly property color branchColor: lit ? scene.accent : graft ? Qt.alpha(ink, 0.35) : Qt.alpha(ink, 0.2 + 0.5 * Math.sqrt(wn))

    // ── The branch ───────────────────────────────────────────────────────────

    Item {
        id: edgeBox

        x: node.branchGeom.x0
        y: node.branchGeom.y0
        width: node.branchGeom.w
        height: node.branchGeom.h
        visible: node.grow > 0.005

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: node.branchColor
                strokeWidth: node.stroke
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                strokeStyle: node.graft ? ShapePath.DashLine : ShapePath.SolidLine
                dashPattern: [3, 3]

                PathSvg {
                    path: node.branchGeom.part.path
                }
            }
        }

        // Subtle glowing tip riding the frontier of the growing root.
        Rectangle {
            visible: node.grow > 0.01 && node.grow < 0.995
            x: node.branchGeom.part.tipX - width / 2
            y: node.branchGeom.part.tipY - height / 2
            width: Math.max(5, node.stroke * 2.2)
            height: width
            radius: width / 2
            color: node.lit ? node.scene.accent : node.ink
            opacity: Math.min(1, node.grow * 4) * Math.min(1, (1 - node.grow) * 8) * 0.9
            antialiasing: true
        }
    }

    // The branch's letters, just before its end.
    ReadableText {
        id: letters

        readonly property real room: Math.max(20, node.ax - node.apx - 16)

        visible: node.label.length > 0
        x: node.ax - 8 - Math.min(implicitWidth, room)
        y: node.ay + node.droop - height - Math.max(2, node.stroke / 2 + 1)
        width: Math.min(implicitWidth, room)
        opacity: Math.max(0, Math.min(1, (node.grow - 0.55) / 0.45))
        text: node.label.replace(/ /g, " · ")
        elide: Text.ElideLeft
        font.family: node.style === "circuit" ? node.scene.monoFont : node.scene.displayFont
        font.pixelSize: node.isApp ? 14 : 18
        font.weight: node.lit ? Font.DemiBold : Font.Normal
        font.italic: node.style === "chart" && node.isApp
        color: node.lit ? node.scene.accent : Qt.alpha(node.ink, node.isApp ? 0.5 : 0.8)
    }

    // ── The knot at a fork or a bud ──────────────────────────────────────────

    Item {
        visible: !node.isApp
        x: node.ax
        y: node.ay + node.droop
        opacity: Math.max(0, Math.min(1, (node.grow - 0.85) / 0.15))
        scale: (knotMouse.containsMouse ? 1.4 : 1) * (0.35 + 0.65 * Math.min(1, Math.max(0, (node.grow - 0.85) / 0.15)))

        Behavior on scale {
            NumberAnimation {
                duration: 120
            }
        }

        // a round knot, a pad on a board, a box in a family tree
        Rectangle {
            visible: node.style !== "constellation"

            readonly property real s: node.isBud ? 11 : 8
            x: -s / 2
            y: -s / 2
            width: s
            height: s
            rotation: node.style === "circuit" ? 45 : 0
            radius: node.style === "organic" ? s / 2 : 0
            color: node.isBud ? "transparent" : node.branchColor
            border.width: node.isBud ? 1.6 : 0
            border.color: node.lit ? node.scene.accent : Qt.alpha(node.ink, 0.75)
            antialiasing: true
        }

        // a star
        ReadableText {
            visible: node.style === "constellation"
            anchors.centerIn: parent
            text: node.isBud ? "✧" : "✦"
            font.pixelSize: node.isBud ? 17 : 13
            color: node.lit ? node.scene.accent : Qt.alpha(node.ink, 0.85)
        }

        MouseArea {
            id: knotMouse

            x: -14
            y: -14
            width: 28
            height: 28
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: node.open()
        }
    }

    function open() {
        scene.setQuery(path);
    }

    // ── A bud: how many, and the first of them ───────────────────────────────

    Row {
        visible: node.isBud
        x: node.ax + 14
        y: node.ay + node.droop - height / 2
        spacing: 6
        opacity: Math.max(0, Math.min(1, node.bloom))
        scale: 0.78 + 0.22 * node.bloom
        transformOrigin: Item.Left

        ReadableText {
            anchors.verticalCenter: parent.verticalCenter
            text: node.count
            font.family: node.scene.uiFont
            font.pixelSize: 13
            color: node.sel ? node.scene.accent : Qt.alpha(node.ink, 0.6)
        }

        Repeater {
            model: node.isBud ? node.icons.split("\n") : []

            Image {
                required property string modelData
                readonly property var a: node.scene.trie.byId[modelData]

                width: 24
                height: 24
                opacity: node.sel ? 1 : 0.7
                source: a && !a.commandIcon ? Quickshell.iconPath(a.icon, "image-missing") : ""
                mirror: node.scene.mirrored
                sourceSize: Qt.size(40, 40)
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                mipmap: true

                MaterialIcon {
                    anchors.centerIn: parent
                    visible: !!parent.a?.commandIcon
                    text: parent.a?.icon ?? ""
                    color: node.scene.accent
                }
            }
        }

        ReadableText {
            visible: node.count > 3
            anchors.verticalCenter: parent.verticalCenter
            text: "…"
            font.pixelSize: 13
            color: Qt.alpha(node.ink, 0.5)
        }
    }

    // A bud is opened by a click anywhere on it.
    MouseArea {
        visible: node.isBud
        x: node.ax - 10
        y: node.ay + node.droop - 17
        width: 170
        height: 34
        cursorShape: Qt.PointingHandCursor
        onClicked: node.open()
    }

    // A ring round the chosen bud.
    Rectangle {
        visible: node.isBud && node.sel
        x: node.ax - 9
        y: node.ay + node.droop - 17
        width: 150
        height: 34
        radius: 17
        color: Qt.alpha(node.scene.accent, 0.12)
        border.width: 1
        border.color: Qt.alpha(node.scene.accent, 0.6)
        z: -1
    }

    // ── An app ───────────────────────────────────────────────────────────────

    Item {
        id: fruit

        visible: node.isApp && node.app !== null
        x: node.ax + 8
        y: node.ay + node.droop - iconSize / 2
        width: 560
        height: column.height
        opacity: Math.max(0, Math.min(1, node.bloom))
        scale: 0.78 + 0.22 * node.bloom
        transformOrigin: Item.Left

        property real iconSize: node.sel ? 48 : 30

        readonly property bool hovered: appMouse.containsMouse

        Behavior on iconSize {
            NumberAnimation {
                duration: 200
                easing.type: Easing.OutCubic
            }
        }

        Image {
            id: icon

            width: fruit.iconSize
            height: fruit.iconSize
            source: node.app && !node.app.commandIcon ? Quickshell.iconPath(node.app.icon, "image-missing") : ""
            mirror: node.scene.mirrored
            sourceSize: Qt.size(96, 96)
            asynchronous: true
            fillMode: Image.PreserveAspectFit
            mipmap: true
            scale: node.sel && node.scene.launching ? 1.35 : fruit.hovered ? 1.12 : 1

            Behavior on scale {
                NumberAnimation {
                    duration: 160
                    easing.type: Easing.OutBack
                }
            }

            MaterialIcon {
                anchors.centerIn: parent
                visible: !!node.app?.commandIcon
                text: node.app?.icon ?? ""
                color: node.sel ? node.scene.accent : node.ink
                fontStyle: Tokens.font.icon.medium
            }

            // Runs in a terminal.
            Rectangle {
                visible: !!node.app?.terminal
                x: parent.width - width * 0.75
                y: parent.height - height * 0.75
                width: Math.round(parent.width * 0.42)
                height: width
                radius: width * 0.3
                color: Colours.palette.m3surfaceContainerHighest
                border.width: 1
                border.color: node.scene.accent

                MaterialIcon {
                    anchors.centerIn: parent
                    text: "terminal"
                    font.pixelSize: Math.round(parent.width * 0.7)
                    color: node.scene.accent
                }
            }
        }

        Column {
            id: column

            x: icon.width + 12
            width: fruit.width - x
            spacing: 4

            ReadableText {
                width: parent.width
                height: fruit.iconSize
                verticalAlignment: Text.AlignVCenter
                text: node.app ? node.app.name : ""
                elide: Text.ElideRight
                font.family: node.sel ? node.scene.displayFont : node.scene.bodyFont
                font.pixelSize: node.sel ? 27 : 17
                font.weight: node.sel ? Font.DemiBold : Font.Normal
                color: node.sel || fruit.hovered ? node.ink : Qt.alpha(node.ink, 0.78)
            }

            ReadableText {
                visible: node.sel && text.length > 0
                width: parent.width
                text: node.app ? node.app.comment || node.app.genericName : ""
                elide: Text.ElideRight
                font.family: node.scene.bodyFont
                font.pixelSize: 13
                color: Qt.alpha(node.ink, 0.62)
            }

            Flow {
                visible: node.sel && (node.scene.actions.length > 0 || !!node.app?.terminal)
                width: parent.width
                spacing: 6

                ReadableText {
                    visible: !!node.app?.terminal
                    height: 24
                    verticalAlignment: Text.AlignVCenter
                    text: "in " + (GlobalConfig.general.apps.terminal[0]?.split("/").pop() ?? "") + "   "
                    font.family: node.scene.monoFont
                    font.pixelSize: 12
                    color: Qt.alpha(node.scene.accent, 0.9)
                }

                Repeater {
                    model: node.sel ? node.scene.actions : []

                    Rectangle {
                        id: chip

                        required property var modelData
                        required property int index
                        readonly property bool chosen: node.scene.actionIndex === index

                        width: chipText.implicitWidth + 18
                        height: 24
                        radius: 12
                        color: chosen ? Qt.alpha(node.scene.accent, 0.3) : chipMouse.containsMouse ? Qt.alpha(node.ink, 0.14) : Qt.alpha(node.ink, 0.07)
                        border.width: 1
                        border.color: chosen ? node.scene.accent : Qt.alpha(node.ink, 0.18)

                        ReadableText {
                            id: chipText

                            anchors.centerIn: parent
                            text: chip.modelData.name
                            font.family: node.scene.bodyFont
                            font.pixelSize: 12
                            color: chip.chosen ? node.ink : Qt.alpha(node.ink, 0.8)
                        }

                        MouseArea {
                            id: chipMouse

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: node.scene.launch(node.app, chip.modelData)
                        }
                    }
                }
            }
        }

        // The icon and name launch it.
        MouseArea {
            id: appMouse

            width: icon.width + 12 + Math.min(column.width, 320)
            height: fruit.iconSize
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: node.scene.launch(node.app)
        }
    }

    component ReadableText: Text {
        id: readable

        horizontalAlignment: node.scene.mirrored ? Text.AlignRight : Text.AlignLeft
        transform: Scale {
            origin.x: readable.width / 2
            xScale: node.scene.mirrored ? -1 : 1
        }
    }
}
