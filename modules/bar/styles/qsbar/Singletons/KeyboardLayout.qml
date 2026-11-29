pragma Singleton

import QtQuick
import Quickshell
import qs.services as SunbirdServices

Singleton {
    id: root

    readonly property string variant: SunbirdServices.Hypr.keyboardLayout || ""
}
