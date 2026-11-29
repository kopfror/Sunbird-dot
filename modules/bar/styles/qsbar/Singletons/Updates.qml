pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property bool available: false
    readonly property int pending: 0
    readonly property list<var> commits: []
    readonly property list<var> packages: []
    readonly property string channel: ""
    readonly property string installed: ""
    readonly property string latest: ""
    readonly property string installedName: ""
    readonly property string latestName: ""
}
