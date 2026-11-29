pragma Singleton

import QtQuick
import Quickshell
import qs.config as QsConfig

Singleton {
    id: root

    readonly property var formatLoc: Qt.locale()
    readonly property string launcherTarget: "control"

    readonly property var appearance: QsConfig.Config.appearance
    readonly property var services: QsConfig.Config.services
    readonly property var bar: QsConfig.Config.bar

    property var qsbar: ({})
}
