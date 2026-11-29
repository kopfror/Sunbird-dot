pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property var levels: []
    readonly property int bars: 0

    signal tick()

    function setActive(client, active) {}
    function setBars(count) {}
}
