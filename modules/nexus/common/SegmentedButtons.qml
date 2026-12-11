pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components.controls
import qs.services

// A row of connected buttons with one selected, e.g. Custom / Native
RowLayout {
    id: root

    // [{ text, icon?, value }]
    required property var options
    property string value
    property bool fillWidth: true

    signal picked(string value)

    spacing: Tokens.spacing.extraSmall / 2

    Repeater {
        model: root.options

        IconTextButton {
            id: button

            required property var modelData
            required property int index
            readonly property bool selected: root.value === modelData.value

            Layout.fillWidth: root.fillWidth
            icon: modelData.icon ?? ""
            iconLabel.visible: !!modelData.icon
            text: modelData.text
            font: Tokens.font.body.small
            radiusMorph: false
            horizontalPadding: Tokens.padding.medium
            verticalPadding: Tokens.padding.small

            // Outer corners rounded, inner ones tight, like Material's connected button group
            topLeftRadius: index === 0 || selected ? Tokens.rounding.full : Tokens.rounding.extraSmall
            bottomLeftRadius: topLeftRadius
            topRightRadius: index === (root?.options?.length ?? 0) - 1 || selected ? Tokens.rounding.full : Tokens.rounding.extraSmall
            bottomRightRadius: topRightRadius

            inactiveColour: selected ? Colours.palette.m3primary : Colours.tPalette.m3surfaceContainerHigh
            inactiveOnColour: selected ? Colours.palette.m3onPrimary : Colours.palette.m3onSurfaceVariant

            onClicked: {
                root.value = modelData.value;
                root.picked(modelData.value);
            }
        }
    }
}
