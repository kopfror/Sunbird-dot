pragma Singleton

import QtQuick
import Quickshell
import qs.services

Singleton {
    id: root

    readonly property real cpu: SystemStats.cpu
    readonly property real mem: SystemStats.memPercent
    readonly property real memUsedGiB: SystemStats.memUsed / 1073741824
    readonly property real memTotalGiB: SystemStats.memTotal / 1073741824
    readonly property real tempC: isNaN(SystemStats.cpuTemp) ? 0 : SystemStats.cpuTemp
    readonly property bool hasTemp: SystemStats.hasTemp
    readonly property var cpuHistory: [0.1, 0.2, 0.15, 0.3, 0.2, cpu]

    function setActive(client, active) {
        if (active) SystemStats.acquire();
        else SystemStats.release();
    }
}
