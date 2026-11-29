pragma Singleton

import QtQuick
import Quickshell
import qs.services as QsServices

Singleton {
    id: root

    readonly property bool present: QsServices.Battery.present
    readonly property int pct: Math.round(QsServices.Battery.percent)
    readonly property real percent: QsServices.Battery.percent
    readonly property bool charging: QsServices.Battery.charging
    readonly property bool full: QsServices.Battery.full
    readonly property bool discharging: present && !charging && !full
    readonly property bool onBattery: QsServices.Battery.onBattery
    readonly property bool hasTime: QsServices.Battery.timeRemaining > 0
    readonly property string timeStr: QsServices.Battery.timeRemainingText
}
