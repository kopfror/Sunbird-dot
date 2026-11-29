pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.config
import qs.services
import "../settings" as S

// The Kairos clock, shared by the bar island and quick settings.
Item {
    id: clock

    S.IslandSettings { id: cfg }

    readonly property bool twelve: cfg.clock12h
    readonly property bool seconds: cfg.clockSeconds

    readonly property date now: systemClock.date
    readonly property string time: {
        var h = now.getHours();
        var m = now.getMinutes();
        var text;
        if (clock.twelve) {
            var h12 = h % 12;
            if (h12 === 0) h12 = 12;
            text = h12 + ":" + clock.pad(m);
        } else {
            text = clock.pad(h) + ":" + clock.pad(m);
        }
        if (clock.seconds)
            text += ":" + clock.pad(now.getSeconds());
        return text;
    }
    readonly property string date: now.toLocaleDateString(Qt.locale(), "ddd d MMM").toUpperCase()

    function pad(n) { return (n < 10 ? "0" : "") + n }

    SystemClock {
        id: systemClock
        precision: clock.seconds ? SystemClock.Seconds : SystemClock.Minutes
    }
}
