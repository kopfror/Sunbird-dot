pragma Singleton

import QtQuick
import Quickshell
import qs.services

Singleton {
    id: root

    readonly property bool micMuted: Audio.sourceMuted
    property bool dnd: Notifications.doNotDisturb
    property bool nightOn: false
    property bool keepAwake: false

    function toggleMic() {
        Audio.toggleSourceMute();
    }

    function toggleDnd() {
        Notifications.toggleDoNotDisturb();
    }

    function toggleNight() {
        nightOn = !nightOn;
    }

    function toggleCaffeine() {
        keepAwake = !keepAwake;
    }

    function toggleWifi() {
        Quickshell.execDetached(["nmcli", "radio", "wifi", Network.wifiConnected ? "off" : "on"]);
    }

    function toggleBt() {
        Quickshell.execDetached(["bluetoothctl", "power", Bluetooth.powered ? "off" : "on"]);
    }
}
