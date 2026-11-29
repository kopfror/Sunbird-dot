pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property bool gpuAvailable: false
    readonly property real gpuPct: 0
    readonly property real gpuTempC: 0
    readonly property real gpuPowerW: 0
    readonly property real downBps: 0
    readonly property real upBps: 0
    readonly property real diskUsedGiB: 0
    readonly property real diskTotalGiB: 0
    readonly property var netDownHist: [0]
    readonly property var netUpHist: [0]

    function setActive(client, active) {}
}
