pragma Singleton

import QtQuick
import Quickshell
import qs.config as QsConfig

Singleton {
    id: root

    property int watchers: 0
    readonly property string user: Quickshell.env("USER") || "user"
    readonly property string host: Quickshell.env("HOSTNAME") || "host"
    readonly property string uptimeText: "a while"

    readonly property string wallpaper: QsConfig.Config.appearance.wallpaper || ""
    readonly property bool wallIsVideo: false
    readonly property string livePoster: ""
}
