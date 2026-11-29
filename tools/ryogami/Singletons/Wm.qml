pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property QtObject caps: QtObject {
        readonly property bool windowGeometry: false
        readonly property bool overviewBackdrop: false
    }
    readonly property var outputs: []
    readonly property var windows: []
    readonly property var workspaces: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
}
