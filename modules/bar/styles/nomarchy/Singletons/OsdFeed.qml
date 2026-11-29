pragma Singleton

import QtQuick
import qs.services as SunbirdServices

QtObject {
    id: root

    readonly property real brightness: SunbirdServices.Brightness.value ?? 1.0
    signal micRequested()
    signal brightnessSeqChanged()

    function acceptsMicVolume(vol) { return true; }
}
