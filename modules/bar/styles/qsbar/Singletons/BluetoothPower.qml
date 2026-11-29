pragma Singleton

import QtQuick
import Quickshell
import qs.services as SunbirdServices

Singleton {
    id: root

    readonly property bool available: SunbirdServices.Bluetooth.available
    readonly property bool enabled: SunbirdServices.Bluetooth.powered
    readonly property bool blocked: SunbirdServices.Bluetooth.state === "Blocked"

    function toggle(): void {
        SunbirdServices.Bluetooth.togglePowered()
    }

    function setEnabled(on: bool): void {
        SunbirdServices.Bluetooth.setPowered(on)
    }
}
