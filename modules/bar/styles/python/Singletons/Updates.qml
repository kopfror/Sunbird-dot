pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property int pending: 0
    readonly property string channel: ""
    readonly property string installed: ""
    readonly property string latest: ""

    signal frameChanged()

    function check() {}
}
