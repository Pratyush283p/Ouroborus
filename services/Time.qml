pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n

Singleton {
    id: root

    // Things that show seconds (the dashboard's clock card) hold a count here while they exist. With none of those
    // and no seconds in the bar's clock, the clock only ticks once a minute, which keeps the shell asleep in between.
    property int secondsUsers

    property alias enabled: clock.enabled
    readonly property date date: settle.displayedDate
    readonly property int hours: date.getHours()
    readonly property int minutes: date.getMinutes()
    readonly property int seconds: date.getSeconds()

    readonly property string timeStr: format(Units.twelveHourClock ? "hh:mm:A" : "hh:mm")
    readonly property list<string> timeComponents: timeStr.split(":")
    readonly property string hourStr: timeComponents[0] ?? ""
    readonly property string minuteStr: timeComponents[1] ?? ""
    readonly property string amPmStr: timeComponents[2] ?? ""

    function format(fmt: string): string {
        return Tr.formatDateTime(root.date, fmt);
    }

    function syncDate(): void {
        if (!clock.enabled)
            return;

        // The runtime's coarse timer can announce the next minute before it starts.
        const remaining = clock.date.getTime() - Date.now();
        if (remaining > 0) {
            settle.interval = remaining;
            settle.restart();
            return;
        }

        settle.stop();
        settle.displayedDate = clock.date;
    }

    Component.onCompleted: syncDate()

    SystemClock {
        id: clock

        precision: root.secondsUsers > 0 || GlobalConfig.bar.clock.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
        onDateChanged: root.syncDate()
    }

    Timer {
        id: settle

        property date displayedDate: new Date()

        onTriggered: root.syncDate()
    }
}
