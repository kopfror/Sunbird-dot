pragma Singleton

import QtQuick
import Quickshell
import qs.services as SunbirdServices

Singleton {
    id: root

    readonly property bool playing: SunbirdServices.Media.isPlaying ?? false
    readonly property var current: SunbirdServices.Media.player
}
