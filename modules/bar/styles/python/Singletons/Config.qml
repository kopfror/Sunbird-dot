pragma Singleton

import QtQuick
import Quickshell
import qs.config as QsConfig

Singleton {
    id: root

    readonly property var appearance: QsConfig.Config.appearance
    readonly property var general: QsConfig.Config.general
    readonly property var services: QsConfig.Config.services
    readonly property var notifications: QsConfig.Config.notifications
    readonly property var bar: QsConfig.Config.bar
    property var python: ({})
    property string fontFamily: (QsConfig.Config.appearance && QsConfig.Config.appearance.fontPrimary) ? QsConfig.Config.appearance.fontPrimary : ""

    signal settingsLoaded()
}
