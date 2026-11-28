pragma ComponentBehavior: Bound

import "items"
import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.components.effects
import qs.services

Item {
    id: root

    required property SearchBar search
    required property var screenState
    required property var panels
    required property var content

    readonly property int itemWidth: Tokens.sizes.launcher.wallpaperWidth * 0.8 + Tokens.padding.medium * 2

    readonly property string filterText: {
        let txt = root.search.text;
        let prefix = GlobalConfig.launcher.actionPrefix;
        if (txt.toLowerCase().startsWith(`${prefix}lock theme `)) {
            return txt.slice(`${prefix}lock theme `.length).trim();
        } else if (txt.toLowerCase() === `${prefix}lock theme`) {
            return "";
        } else if (txt.toLowerCase().startsWith(`${prefix}locktheme `)) {
            return txt.slice(`${prefix}locktheme `.length).trim();
        } else if (txt.toLowerCase() === `${prefix}locktheme`) {
            return "";
        } else if (txt.toLowerCase().startsWith(`${prefix}lock `)) {
            return txt.slice(`${prefix}lock `.length).trim();
        } else if (txt.toLowerCase() === `${prefix}lock`) {
            return "";
        }
        return "";
    }

    readonly property var filteredThemes: LockThemes.query(filterText)

    readonly property int numItems: {
        const screen = (QsWindow.window as QsWindow)?.screen;
        if (!screen)
            return 0;

        const barMargins = Math.max(Config.border.thickness, root.panels.bar.implicitWidth);
        let outerMargins = 0;
        if (root.panels.popouts.hasCurrent && root.panels.popouts.currentCenter + root.panels.popouts.nonAnimHeight / 2 > screen.height - root.content.implicitHeight - Config.border.thickness * 2)
            outerMargins = root.panels.popouts.nonAnimWidth;
        if ((root.screenState.utilities || root.screenState.sidebar) && root.panels.utilities.implicitWidth > outerMargins)
            outerMargins = root.panels.utilities.implicitWidth;
        const maxWidth = screen.width - Config.border.rounding * 4 - (barMargins + outerMargins) * 2;

        if (maxWidth <= 0)
            return 0;

        const maxItemsOnScreen = Math.floor(maxWidth / itemWidth);
        const visible = Math.min(maxItemsOnScreen, Config.launcher.maxWallpapers, filteredThemes.length);

        if (visible === 2)
            return 1;
        if (visible > 1 && visible % 2 === 0)
            return visible - 1;
        return visible;
    }

    readonly property int count: filteredThemes.length
    property alias currentIndex: pathView.currentIndex

    function incrementCurrentIndex(): void {
        pathView.incrementCurrentIndex();
    }

    function decrementCurrentIndex(): void {
        pathView.decrementCurrentIndex();
    }

    function positionViewAtIndex(idx: int, mode: int): void {
        pathView.positionViewAtIndex(idx, mode);
    }

    implicitWidth: LockThemes.variantModalOpen ? 580 : Math.min(numItems, count) * itemWidth
    implicitHeight: Tokens.sizes.launcher.wallpaperHeight

    // Sleek, Minimalist Variant Card for the Selector Mode
    component LauncherVariantCard: StyledRect {
        id: lvCard

        required property string name
        required property string desc
        required property string preview
        required property string gif
        required property string themeId

        property bool isHovered: false

        Layout.fillWidth: true
        Layout.fillHeight: true

        readonly property bool isCurrent: LockThemes.currentTheme === themeId

        radius: Tokens.rounding.medium
        color: isCurrent ? Colours.tPalette.m3surfaceContainerHighest : Colours.tPalette.m3surfaceContainerHigh

        border.width: isCurrent ? 2 : 1
        border.color: isCurrent ? Colours.palette.m3primary : Qt.rgba(255, 255, 255, 0.1)

        HoverHandler {
            onHoveredChanged: lvCard.isHovered = hovered
        }

        StateLayer {
            radius: Tokens.rounding.medium
            onClicked: {
                LockThemes.applyTheme(lvCard.themeId);
                LockThemes.closeVariantPicker();
                root.screenState.launcher = false;
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 6
            spacing: 2

            ClipRect {
                id: lvThumbBox
                Layout.fillWidth: true
                implicitHeight: Math.round(width / 16 * 9)
                radius: Tokens.rounding.small
                color: Qt.rgba(0, 0, 0, 0.5)

                Image {
                    anchors.fill: parent
                    source: lvCard.preview
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    visible: !hoverGif.visible
                    sourceSize.width: Math.round(parent.width)
                    sourceSize.height: Math.round(parent.height)
                }

                AnimatedImage {
                    id: hoverGif
                    anchors.fill: parent
                    source: lvCard.isHovered ? lvCard.gif : ""
                    fillMode: Image.PreserveAspectCrop
                    visible: lvCard.isHovered && status === AnimatedImage.Ready
                    playing: lvCard.isHovered
                    asynchronous: true
                    sourceSize.width: Math.round(parent.width)
                    sourceSize.height: Math.round(parent.height)
                }

                // Active checkmark badge
                StyledRect {
                    visible: lvCard.isCurrent
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: 4
                    color: Colours.palette.m3primary
                    radius: Tokens.rounding.small
                    implicitWidth: 20
                    implicitHeight: 20

                    MaterialIcon {
                        anchors.centerIn: parent
                        text: "check"
                        fontStyle: Tokens.font.icon.small
                        color: Colours.palette.m3onPrimary
                    }
                }
            }

            StyledText {
                text: lvCard.name
                font: Tokens.font.label.large
                color: lvCard.isCurrent ? Colours.palette.m3primary : Colours.palette.m3onSurface
                Layout.alignment: Qt.AlignHCenter
                elide: Text.ElideRight
            }

            StyledText {
                text: lvCard.desc
                font: Tokens.font.body.small
                color: lvCard.isCurrent ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                elide: Text.ElideRight
                Layout.alignment: Qt.AlignHCenter
            }
        }
    }

    // 1. Fluid 3D PathView for Carousel Browsing
    PathView {
        id: pathView
        anchors.fill: parent
        visible: !LockThemes.variantModalOpen

        model: root.filteredThemes
        pathItemCount: root.numItems
        cacheItemCount: 4

        snapMode: PathView.SnapToItem
        preferredHighlightBegin: 0.5
        preferredHighlightEnd: 0.5
        highlightRangeMode: PathView.StrictlyEnforceRange

        delegate: LockThemeItem {
            screenState: root.screenState
        }

        path: Path {
            startY: pathView.height / 2

            PathAttribute {
                name: "z"
                value: 0
            }
            PathLine {
                x: pathView.width / 2
                relativeY: 0
            }
            PathAttribute {
                name: "z"
                value: 1
            }
            PathLine {
                x: pathView.width
                relativeY: 0
            }
        }

        CustomMouseArea {
            function onWheel(event: WheelEvent): void {
                if (LockThemes.variantModalOpen) return;
                let delta = event.angleDelta.y;
                if (delta === 0)
                    delta = event.angleDelta.x;
                if (delta === 0)
                    delta = event.pixelDelta.y + event.pixelDelta.x;

                if (delta > 0)
                    pathView.decrementCurrentIndex();
                else if (delta < 0)
                    pathView.incrementCurrentIndex();
            }

            anchors.fill: parent
        }

        onModelChanged: {
            if (root.filteredThemes.length > 0) {
                let idx = root.filteredThemes.findIndex(t => LockThemes.isCurrent(t));
                if (idx < 0) idx = 0;
                currentIndex = idx;
                Qt.callLater(() => {
                    pathView.positionViewAtIndex(idx, PathView.SnapPosition);
                });
            }
        }

        Component.onCompleted: {
            if (root.filteredThemes.length > 0) {
                let idx = Math.max(0, root.filteredThemes.findIndex(t => LockThemes.isCurrent(t)));
                currentIndex = idx;
                Qt.callLater(() => {
                    pathView.positionViewAtIndex(idx, PathView.SnapPosition);
                });
            }
        }
    }

    // 2. High-End Frosted Glass Trio Selector Mode (Proportionate, 1-Click Enable, Esc Return)
    StyledRect {
        id: launcherVariantChooser
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: 0
        anchors.bottomMargin: 0
        width: 580
        visible: LockThemes.variantModalOpen
        color: "transparent"
        border.width: 0

        Keys.onEscapePressed: event => {
            LockThemes.closeVariantPicker();
            event.accepted = true;
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Tokens.padding.small
            spacing: 4

            // Header Bar: Title, Dark Mode Tag, Esc Hint
            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                Row {
                    spacing: Tokens.spacing.extraSmall
                    Layout.alignment: Qt.AlignVCenter

                    MaterialIcon {
                        text: "schedule"
                        fontStyle: Tokens.font.icon.small
                        color: Colours.palette.m3primary
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    StyledText {
                        text: Tr.tr("Clockwork Styles")
                        font: Tokens.font.title.small
                        color: Colours.palette.m3onSurface
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    StyledRect {
                        color: Qt.rgba(0, 0, 0, 0.6)
                        radius: Tokens.rounding.full
                        implicitWidth: 46
                        implicitHeight: 20
                        anchors.verticalCenter: parent.verticalCenter

                        StyledText {
                            anchors.centerIn: parent
                            text: "Dark"
                            font: Tokens.font.label.small
                            color: Colours.palette.m3primary
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                }

                StyledText {
                    text: Tr.tr("Click to enable · Esc to return")
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            // 3-Trio Cards Row: Orbital, Tape, Neo-Brutalism (Neo at end!)
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                LauncherVariantCard {
                    name: "Orbital"
                    desc: "Rotating black dial"
                    preview: Qt.resolvedUrl(`${Paths.data}/lockthemes/thumbnails/orbital.png`)
                    gif: Qt.resolvedUrl(`${Paths.data}/lockthemes/gifs/clockwork_orbital.gif`)
                    themeId: "orbital"
                }

                LauncherVariantCard {
                    name: "Tape"
                    desc: "Precision gauge clock"
                    preview: Qt.resolvedUrl(`${Paths.data}/lockthemes/thumbnails/tape.png`)
                    gif: Qt.resolvedUrl(`${Paths.data}/lockthemes/gifs/clockwork_tape.gif`)
                    themeId: "tape"
                }

                LauncherVariantCard {
                    name: "Neo-Brutalism"
                    desc: "High-contrast dials"
                    preview: Qt.resolvedUrl(`${Paths.data}/lockthemes/thumbnails/neo-orbital.png`)
                    gif: Qt.resolvedUrl(`${Paths.data}/lockthemes/gifs/neo_orbital.gif`)
                    themeId: "neo-orbital"
                }
            }
        }
    }
}
