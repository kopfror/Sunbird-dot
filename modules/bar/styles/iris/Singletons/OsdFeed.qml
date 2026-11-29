pragma Singleton
import QtQuick
import qs.services as SunbirdServices

QtObject {
    id: root
    readonly property real brightness: SunbirdServices.Brightness?.value ?? 1.0
    signal previewSeqChanged()
    signal volumeRequested()
    signal brightnessRequested()
    signal micRequested()
    signal keyboardRequested()
    signal mediaRequested(string action)
    signal hideRequested()
    function acceptsMicVolume(vol) { return true; }
}
