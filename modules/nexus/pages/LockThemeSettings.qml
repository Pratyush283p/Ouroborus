pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.components.effects
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root

    title: Tr.tr("Lock Theme")

    property string activeCategory: "All"

    // Selected Clockwork variant in gallery card: "orbital" | "neo-orbital" | "tape"
    property string selectedClockworkStyle: {
        if (LockThemes.currentTheme === "neo-orbital") return "neo-orbital";
        if (LockThemes.currentTheme === "tape") return "tape";
        return "orbital";
    }

    readonly property var currentThemeData: LockThemes.currentThemeData
    readonly property var displayedThemes: {
        let list = LockThemes.list || [];
        if (activeCategory !== "All") {
            list = list.filter(t => t.category === activeCategory);
        }
        return list;
    }

    readonly property var clockworkVariants: [
        {
            id: "orbital",
            name: "Orbital",
            shortName: "Orbital",
            description: "Minimalist rotating clock on deep black",
            preview: Qt.resolvedUrl(`${Paths.data}/lockthemes/thumbnails/orbital.png`),
            gif: Qt.resolvedUrl(`${Paths.data}/lockthemes/gifs/clockwork_orbital.gif`)
        },
        {
            id: "tape",
            name: "Tape",
            shortName: "Tape",
            description: "Precision mechanical rolling tape gauge",
            preview: Qt.resolvedUrl(`${Paths.data}/lockthemes/thumbnails/tape.png`),
            gif: Qt.resolvedUrl(`${Paths.data}/lockthemes/gifs/clockwork_tape.gif`)
        },
        {
            id: "neo-orbital",
            name: "Neo-Brutalism",
            shortName: "Neo",
            description: "High-contrast neo dials & typography",
            preview: Qt.resolvedUrl(`${Paths.data}/lockthemes/thumbnails/neo-orbital.png`),
            gif: Qt.resolvedUrl(`${Paths.data}/lockthemes/gifs/neo_orbital.gif`)
        }
    ]

    function getClockworkVariant(id: string) {
        return clockworkVariants?.find(v => v.id === id) ?? clockworkVariants?.[0];
    }

    ColumnLayout {
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        anchors.top: parent ? parent.top : undefined
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        // 1. Hero Card: Current Lock Screen Theme
        SectionHeader {
            first: true
            text: Tr.tr("Current lockscreen theme")
        }

        ClipRect {
            id: heroBanner

            Layout.fillWidth: true
            implicitHeight: Math.min(240, width / 16 * 9)
            radius: Tokens.rounding.largeIncreased
            color: Colours.tPalette.m3surfaceContainer

            // Background preview image / gif
            Image {
                id: heroThumb
                anchors.fill: parent
                source: LockThemes.currentPreview
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: !heroGif.visible
                sourceSize.width: Math.round(parent.width)
                sourceSize.height: Math.round(parent.height)
            }

            AnimatedImage {
                id: heroGif
                anchors.fill: parent
                source: LockThemes.currentGif
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: LockThemes.currentGif !== "" && status === AnimatedImage.Ready
                playing: heroBanner.visible
                sourceSize.width: Math.round(parent.width)
                sourceSize.height: Math.round(parent.height)
            }

            // Bottom gradient tint for readability
            StyledRect {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                implicitHeight: 110
                color: Qt.rgba(0, 0, 0, 0.82)
                radius: 0
            }

            // Floating Minimalist Quick Switcher in Hero Banner (Top-Right)
            StyledRect {
                id: heroCapsule
                z: 4
                visible: Boolean(root.currentThemeData && root.currentThemeData.hasVariants)
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: Tokens.padding.medium
                anchors.rightMargin: 32
                implicitHeight: 32
                implicitWidth: heroCapsuleRow.implicitWidth + 8
                radius: Tokens.rounding.full
                color: Qt.rgba(0, 0, 0, 0.78)
                border.width: 1
                border.color: Qt.rgba(255, 255, 255, 0.15)

                Row {
                    id: heroCapsuleRow
                    anchors.centerIn: parent
                    spacing: 3

                    Repeater {
                        model: root.clockworkVariants

                        Item {
                            id: heroPill
                            required property var modelData

                            implicitWidth: heroPillContent.implicitWidth + 14
                            implicitHeight: 24

                            readonly property bool isActuallyActive: LockThemes.currentTheme === heroPill.modelData.id

                            StyledRect {
                                anchors.fill: parent
                                radius: Tokens.rounding.full
                                color: heroPill.isActuallyActive ? Colours.palette.m3primary : "transparent"

                                Behavior on color {
                                    ColorAnimation { duration: 150 }
                                }

                                Row {
                                    id: heroPillContent
                                    anchors.centerIn: parent
                                    spacing: 4

                                    MaterialIcon {
                                        visible: heroPill.isActuallyActive
                                        text: "check"
                                        fontStyle: Tokens.font.icon.small
                                        color: Colours.palette.m3onPrimary
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    StyledText {
                                        text: heroPill.modelData.shortName
                                        font: Tokens.font.label.small
                                        color: heroPill.isActuallyActive ? Colours.palette.m3onPrimary : Qt.rgba(1, 1, 1, 0.85)
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                HoverHandler {
                                    onHoveredChanged: if (hovered) {
                                        root.selectedClockworkStyle = heroPill.modelData.id;
                                    }
                                }

                                StateLayer {
                                    radius: Tokens.rounding.full
                                    onClicked: {
                                        root.selectedClockworkStyle = heroPill.modelData.id;
                                        LockThemes.applyTheme(heroPill.modelData.id);
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Hero Details & Controls
            RowLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: Tokens.padding.medium
                anchors.bottomMargin: Tokens.padding.medium
                anchors.rightMargin: 28
                spacing: Tokens.spacing.medium

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Row {
                        spacing: Tokens.spacing.small

                        StyledRect {
                            color: Colours.palette.m3primary
                            radius: Tokens.rounding.small
                            implicitWidth: activeBadgeRow.implicitWidth + Tokens.padding.small * 2
                            implicitHeight: activeBadgeRow.implicitHeight + Tokens.padding.extraSmall * 2

                            Row {
                                id: activeBadgeRow
                                anchors.centerIn: parent
                                spacing: Tokens.spacing.extraSmall

                                MaterialIcon {
                                    text: "check_circle"
                                    fontStyle: Tokens.font.icon.small
                                    color: Colours.palette.m3onPrimary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                StyledText {
                                    text: {
                                        let vName = LockThemes.currentVariantName(root.currentThemeData);
                                        return vName ? `Active: ${vName}` : "Active";
                                    }
                                    font: Tokens.font.label.small
                                    color: Colours.palette.m3onPrimary
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }

                        StyledText {
                            text: root.currentThemeData ? (root.currentThemeData.category || "Qylock") : "Qylock"
                            font: Tokens.font.label.medium
                            color: Qt.rgba(1, 1, 1, 0.8)
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    StyledText {
                        text: {
                            if (root.currentThemeData) {
                                if (root.currentThemeData.hasVariants) {
                                    let vName = LockThemes.currentVariantName(root.currentThemeData);
                                    return vName ? `${root.currentThemeData.name} — ${vName}` : root.currentThemeData.name;
                                }
                                return root.currentThemeData.name;
                            }
                            return LockThemes.currentTheme;
                        }
                        font: Tokens.font.title.large
                        color: "#ffffff"
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }

                    StyledText {
                        text: root.currentThemeData ? (root.currentThemeData.description || "") : ""
                        font: Tokens.font.body.small
                        color: Qt.rgba(1, 1, 1, 0.75)
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                Row {
                    spacing: Tokens.spacing.small
                    Layout.alignment: Qt.AlignVCenter

                    IconTextButton {
                        icon: "visibility"
                        text: Tr.tr("Preview")
                        onClicked: LockThemes.testTheme(LockThemes.currentTheme)
                    }

                    IconTextButton {
                        icon: "shuffle"
                        text: Tr.tr("Random")
                        type: IconTextButton.Tonal
                        onClicked: Quickshell.execDetached(["sddm-theme", "-r"])
                    }
                }
            }
        }

        // 2. Theme Gallery Filter Tabs
        SectionHeader {
            text: Tr.tr("Theme gallery")
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            Repeater {
                model: LockThemes.categories

                IconTextButton {
                    required property string modelData
                    text: modelData
                    isToggle: true
                    checked: root.activeCategory === modelData
                    onClicked: root.activeCategory = modelData
                }
            }
        }

        // 3. Grid of Themes
        GridLayout {
            Layout.fillWidth: true
            columns: 2
            rowSpacing: Tokens.spacing.large
            columnSpacing: Tokens.spacing.large

            Repeater {
                model: root.displayedThemes

                Item {
                    id: themeCard
                    required property var modelData

                    readonly property bool isClockwork: Boolean(modelData && modelData.hasVariants)
                    readonly property var clockworkCurVar: isClockwork ? root.getClockworkVariant(root.selectedClockworkStyle) : null
                    readonly property bool isCurrent: LockThemes.isCurrent(modelData)
                    readonly property string activeVarName: LockThemes.currentVariantName(modelData)

                    Layout.fillWidth: true
                    implicitHeight: cardBox.implicitHeight + labelLayout.implicitHeight + Tokens.spacing.small

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: Tokens.spacing.small

                        ClipRect {
                            id: cardBox

                            Layout.fillWidth: true
                            implicitHeight: width > 0 ? Math.round(width / 16 * 9) : 140
                            radius: Tokens.rounding.large
                            color: Colours.tPalette.m3surfaceContainer

                            StateLayer {
                                radius: Tokens.rounding.large
                                onClicked: {
                                    if (themeCard.isClockwork) {
                                        LockThemes.applyTheme(root.selectedClockworkStyle);
                                    } else if (themeCard.modelData && themeCard.modelData.id) {
                                        LockThemes.applyTheme(themeCard.modelData.id);
                                    }
                                }
                            }

                            // Static preview (Dynamic for Clockwork based on selectedClockworkStyle)
                            Image {
                                anchors.fill: parent
                                source: themeCard.isClockwork ? (themeCard.clockworkCurVar ? themeCard.clockworkCurVar.preview : "") : (themeCard.modelData ? (themeCard.modelData.preview || "") : "")
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: true
                                sourceSize.width: Math.round(parent.width)
                                sourceSize.height: Math.round(parent.height)
                            }

                            // Active checkmark badge
                            StyledRect {
                                visible: themeCard.isCurrent
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: Tokens.spacing.small
                                color: Colours.palette.m3primary
                                radius: Tokens.rounding.small
                                implicitWidth: checkRow.implicitWidth + Tokens.padding.small * 2
                                implicitHeight: checkRow.implicitHeight + Tokens.padding.extraSmall * 2

                                Row {
                                    id: checkRow
                                    anchors.centerIn: parent
                                    spacing: Tokens.spacing.extraSmall
                                    MaterialIcon {
                                        text: "check"
                                        fontStyle: Tokens.font.icon.small
                                        color: Colours.palette.m3onPrimary
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    StyledText {
                                        text: themeCard.activeVarName ? `Active: ${themeCard.activeVarName}` : "Active"
                                        font: Tokens.font.label.small
                                        color: Colours.palette.m3onPrimary
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                            }

                            // Category badge
                            StyledRect {
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.margins: Tokens.spacing.small
                                color: Qt.rgba(0, 0, 0, 0.75)
                                radius: Tokens.rounding.small
                                implicitWidth: cBadge.implicitWidth + Tokens.padding.small * 2
                                implicitHeight: cBadge.implicitHeight + Tokens.padding.extraSmall * 2

                                StyledText {
                                    id: cBadge
                                    anchors.centerIn: parent
                                    text: themeCard.isClockwork ? "Clockwork" : (themeCard.modelData ? (themeCard.modelData.category || "") : "")
                                    font: Tokens.font.label.small
                                    color: "#ffffff"
                                }
                            }

                            // Floating Minimalist Variant HUD Capsule (Clockwork Only)
                            StyledRect {
                                id: cardVariantCapsule
                                z: 4
                                visible: themeCard.isClockwork
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: Tokens.spacing.small

                                implicitHeight: 32
                                implicitWidth: cardVariantRow.implicitWidth + 8
                                radius: Tokens.rounding.full
                                color: Qt.rgba(0, 0, 0, 0.8)
                                border.width: 1
                                border.color: Qt.rgba(255, 255, 255, 0.15)

                                Row {
                                    id: cardVariantRow
                                    anchors.centerIn: parent
                                    spacing: 3

                                    Repeater {
                                        model: root.clockworkVariants

                                        Item {
                                            id: cvPill
                                            required property var modelData

                                            implicitWidth: cvPillContent.implicitWidth + 16
                                            implicitHeight: 26

                                            readonly property bool isSelected: root?.selectedClockworkStyle === cvPill.modelData.id
                                            readonly property bool isActuallyActive: LockThemes.currentTheme === cvPill.modelData.id

                                            StyledRect {
                                                anchors.fill: parent
                                                radius: Tokens.rounding.full
                                                color: cvPill.isSelected ? Colours.palette.m3primary : "transparent"

                                                Behavior on color {
                                                    ColorAnimation { duration: 150 }
                                                }

                                                Row {
                                                    id: cvPillContent
                                                    anchors.centerIn: parent
                                                    spacing: 4

                                                    MaterialIcon {
                                                        visible: cvPill.isActuallyActive
                                                        text: "check"
                                                        fontStyle: Tokens.font.icon.small
                                                        color: cvPill.isSelected ? Colours.palette.m3onPrimary : Colours.palette.m3primary
                                                        anchors.verticalCenter: parent.verticalCenter
                                                    }

                                                    StyledText {
                                                        text: cvPill.modelData.name
                                                        font: Tokens.font.label.small
                                                        color: cvPill.isSelected ? Colours.palette.m3onPrimary : Qt.rgba(1, 1, 1, 0.85)
                                                        anchors.verticalCenter: parent.verticalCenter
                                                    }
                                                }

                                                HoverHandler {
                                                    onHoveredChanged: if (hovered) root.selectedClockworkStyle = cvPill.modelData.id
                                                }

                                                StateLayer {
                                                    radius: Tokens.rounding.full
                                                    onClicked: {
                                                        root.selectedClockworkStyle = cvPill.modelData.id;
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Theme title & info below thumbnail
                        RowLayout {
                            id: labelLayout
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.small

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                StyledText {
                                    Layout.fillWidth: true
                                    text: themeCard.isClockwork ? `Clockwork — ${themeCard.clockworkCurVar?.name ?? ""}` : (themeCard.modelData ? themeCard.modelData.name : "")
                                    font: Tokens.font.label.large
                                    elide: Text.ElideRight
                                    color: (themeCard.isClockwork && LockThemes.currentTheme === root.selectedClockworkStyle) || (!themeCard.isClockwork && themeCard.isCurrent) ? Colours.palette.m3primary : Colours.palette.m3onSurface
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    text: themeCard.isClockwork ? (themeCard.clockworkCurVar?.description ?? "") : (themeCard.modelData ? (themeCard.modelData.description || "") : "")
                                    font: Tokens.font.body.small
                                    color: Colours.palette.m3onSurfaceVariant
                                    elide: Text.ElideRight
                                }
                            }

                            Row {
                                spacing: Tokens.spacing.extraSmall

                                IconTextButton {
                                    icon: "visibility"
                                    text: Tr.tr("Preview")
                                    onClicked: {
                                        if (themeCard.isClockwork) {
                                            LockThemes.testTheme(root.selectedClockworkStyle);
                                        } else if (themeCard.modelData && themeCard.modelData.id) {
                                            LockThemes.testTheme(themeCard.modelData.id);
                                        }
                                    }
                                }

                                IconTextButton {
                                    icon: "check"
                                    text: {
                                        if (themeCard.isClockwork) {
                                            return LockThemes.currentTheme === root.selectedClockworkStyle ? Tr.tr("Active") : Tr.tr("Apply");
                                        }
                                        return themeCard.isCurrent ? Tr.tr("Active") : Tr.tr("Apply");
                                    }
                                    checked: {
                                        if (themeCard.isClockwork) {
                                            return LockThemes.currentTheme === root.selectedClockworkStyle;
                                        }
                                        return themeCard.isCurrent;
                                    }
                                    onClicked: {
                                        if (themeCard.isClockwork) {
                                            LockThemes.applyTheme(root.selectedClockworkStyle);
                                        } else if (themeCard.modelData && themeCard.modelData.id) {
                                            LockThemes.applyTheme(themeCard.modelData.id);
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
