pragma Singleton

import QtQuick
import Quickshell
import qs.services

Singleton {
    id: root

    readonly property bool backlightAvailable: Brightness.available
    readonly property int backlightPct: Brightness.percent
    readonly property var ddcMonitors: []

    function setBacklight(pct) {
        Brightness.set(pct / 100);
    }

    function setBrightness(bus, percent) {
        Brightness.set(percent / 100);
    }

    function startProbes(page) {}
    function stopProbes(page) {}
    function parseBrightness(str) { return 50; }
}
