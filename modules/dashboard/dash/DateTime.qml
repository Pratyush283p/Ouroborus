pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.services
import qs.modules.lock.center as LockCenter

Item {
    id: root

    // Analogue dial instead of the stacked digital readout, as on the lock screen
    readonly property bool analogue: Config.dashboard.analogueClock

    anchors.top: parent.top
    anchors.bottom: parent.bottom
    implicitWidth: Tokens.sizes.dashboard.dateTimeWidth
    // What the stacked readout needs to show without clipping. The card itself stretches to
    // whatever height its column gives it, but DashColumn.qml floors that at this so a clock
    // sharing a short column cannot squeeze the digits off the bottom. The analogue dial
    // scales to fit whatever it gets, so it has nothing to ask for here
    implicitHeight: root.analogue ? 0 : digital.implicitHeight + Tokens.padding.largeIncreased * 2

    // This card only needs per-second ticks while the analogue dial or seconds readout is shown
    readonly property bool needsSeconds: root.analogue || Config.dashboard.showClockSeconds
    property bool holdingSeconds: false

    function syncSeconds(): void {
        if (needsSeconds && !holdingSeconds) {
            holdingSeconds = true;
            Time.secondsUsers++;
        } else if (!needsSeconds && holdingSeconds) {
            holdingSeconds = false;
            Time.secondsUsers--;
        }
    }

    onNeedsSecondsChanged: syncSeconds()
    Component.onCompleted: syncSeconds()
    Component.onDestruction: {
        if (holdingSeconds) {
            holdingSeconds = false;
            Time.secondsUsers--;
        }
    }

    ColumnLayout {
        id: digital

        visible: !root.analogue
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0

        StyledText {
            Layout.bottomMargin: -(font.pointSize * 0.4)
            Layout.alignment: Qt.AlignHCenter
            text: Time.hourStr
            color: Colours.palette.m3secondary
            font: Tokens.font.clock.size(28).weight(Font.DemiBold).build()
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: "•••"
            color: Colours.palette.m3primary
            font: Tokens.font.clock.size(28 * 0.9).build()
        }

        StyledText {
            Layout.topMargin: -(font.pointSize * 0.4)
            Layout.alignment: Qt.AlignHCenter
            text: Time.minuteStr
            color: Colours.palette.m3secondary
            font: Tokens.font.clock.size(28).weight(Font.DemiBold).build()
        }

        Loader {
            Layout.topMargin: -(((item as StyledText)?.font.pointSize ?? 0) * 0.4)
            Layout.alignment: Qt.AlignHCenter
            asynchronous: true
            active: Config.dashboard.showClockSeconds
            visible: active

            sourceComponent: StyledText {
                text: "•••"
                color: Colours.palette.m3primary
                font: Tokens.font.clock.size(28 * 0.9).build()
            }
        }
        Loader {
            Layout.topMargin: -(((item as StyledText)?.font.pointSize ?? 0) * 0.4)
            Layout.alignment: Qt.AlignHCenter
            asynchronous: true
            active: Config.dashboard.showClockSeconds
            visible: active

            sourceComponent: StyledText {
                text: Time.format("ss")
                color: Colours.palette.m3secondary
                font: Tokens.font.clock.size(28).weight(Font.DemiBold).build()
            }
        }

        Loader {
            asynchronous: true
            Layout.alignment: Qt.AlignHCenter

            active: Units.twelveHourClock
            visible: active

            sourceComponent: StyledText {
                text: Time.amPmStr
                color: Colours.palette.m3primary
                font: Tokens.font.clock.size(18).weight(Font.DemiBold).build()
            }
        }
    }

    // Same dial the lock screen uses, scaled to fit inside the card
    Loader {
        anchors.centerIn: parent
        active: root.analogue
        visible: active

        sourceComponent: LockCenter.AnalogueClock {
            centerScale: Math.max(0.4, Math.min(1, (Math.min(root.width, root.height) - Tokens.padding.largeIncreased * 2) / 220))
        }
    }
}
