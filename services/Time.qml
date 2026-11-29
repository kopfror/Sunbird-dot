pragma Singleton

import QtQuick
import Quickshell
import qs.config

// Wall clock (native SystemClock). Ticks per minute, or per second when
// Config.general.clockSeconds is on.
Singleton {
    id: root

    readonly property date date: clock.date
    readonly property int hours: clock.hours
    readonly property int minutes: clock.minutes
    readonly property int seconds: clock.seconds

    readonly property bool use24h: Config.general.clock24h
    readonly property bool showSeconds: Config.general.clockSeconds

    // "14:05" / "2:05 PM" (with ":ss" when clockSeconds is on).
    readonly property string timeString: Qt.formatDateTime(date, (use24h ? "HH:mm" : "h:mm") + (showSeconds ? ":ss" : "") + (use24h ? "" : " AP"))
    // Using Config.general.dateFormat, e.g. "Mon 16 Nov".
    readonly property string dateString: Qt.formatDateTime(date, Config.general.dateFormat)
    readonly property string longDateString: Qt.formatDateTime(date, "dddd, d MMMM yyyy")

    // Arbitrary Qt date format, re-evaluated on each tick when bound.
    function format(fmt: string): string {
        return Qt.formatDateTime(clock.date, fmt);
    }

    function snapshot(): var {
        return {
            time: timeString,
            date: dateString,
            iso: date.toISOString(),
            use24h: use24h
        };
    }

    SystemClock {
        id: clock

        precision: root.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }
}
