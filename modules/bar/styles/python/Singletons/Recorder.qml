pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property bool active: false
    readonly property bool paused: false
    readonly property string elapsedText: "00:00"
    readonly property real elapsedSec: 0
    readonly property string regionGeom: ""

    function stop() {}
}
