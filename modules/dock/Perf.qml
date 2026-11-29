pragma Singleton

import QtQuick
import Quickshell
import qs.config

Singleton {
    id: root

    readonly property bool reduceMotion: Config.appearance.animationScale === 0
    readonly property bool shadowsDisabled: false
}
