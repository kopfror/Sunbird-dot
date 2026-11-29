pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property int msaa: 0
    property bool ambientMotion: true
    property bool reduceMotion: false
    property bool pillFrozen: false
    readonly property real pollFactor: 1.0
    readonly property bool fullRate: true
    property bool ambientBarMotionPref: true

    function setAmbientBarMotion(val) {
        ambientBarMotionPref = val;
        ambientMotion = val;
    }
}
