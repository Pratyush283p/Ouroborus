pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.modules.background

WidgetCard {
    id: root

    readonly property var fortunes: [
        Tr.tr("A shortcut is a route you already know."),
        Tr.tr("The calendar asked for a day off. It had a full schedule."),
        Tr.tr("One task at a time is still progress."),
        Tr.tr("The terminal wanted a holiday. It needed an escape key.")
    ]
    property int current: 0

    title: Tr.tr("Fortune")
    icon: "format_quote"

    StyledText {
        Layout.fillWidth: true
        text: root.fortunes[root.current]
        wrapMode: Text.WordWrap
        font: Qt.font({ family: Tokens.font.body.medium.family, pixelSize: 16, italic: true })
    }

    IconButton {
        Layout.alignment: Qt.AlignRight
        icon: "autorenew"
        type: IconButton.Text
        Accessible.name: Tr.tr("Next fortune")
        onClicked: root.current = (root.current + 1) % root.fortunes.length
    }
}
