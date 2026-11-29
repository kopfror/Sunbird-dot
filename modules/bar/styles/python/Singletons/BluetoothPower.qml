pragma Singleton

import QtQuick
import Quickshell
import qs.services as SunbirdServices

Singleton {
    id: root

    readonly property bool enabled: SunbirdServices.Bluetooth.powered

    function setEnabled(val) {
        SunbirdServices.Bluetooth.setPowered(val);
    }
}
