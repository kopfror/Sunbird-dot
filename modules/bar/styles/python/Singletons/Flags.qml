pragma Singleton

import QtQuick
import Quickshell
import qs.services as SunbirdServices

Singleton {
    id: root

    readonly property bool dnd: SunbirdServices.Notifications.doNotDisturb
}
