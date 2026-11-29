pragma Singleton
import QtQuick
import Quickshell
import qs.services as SunbirdServices

Singleton {
    id: root

    readonly property string kind: SunbirdServices.Network?.type === "ethernet" ? "ethernet" : "wifi"
    readonly property bool wifiRadio: SunbirdServices.Network?.wifiEnabled ?? true
    readonly property string wifiConnectivity: SunbirdServices.Network?.wifiConnected ? "Connected" : "Disconnected"
    readonly property string connectivity: (SunbirdServices.Network?.connectivity ?? "full").toLowerCase()
    readonly property bool online: connectivity === "full" || connectivity === "unknown"
    readonly property string activeSsid: SunbirdServices.Network?.connectionName || "Wi-Fi"
    readonly property real level: SunbirdServices.Network?.wifiStrength ?? 0.8

    signal connectionChanged()
    signal wifiChanged()
    signal wiredChanged()
    signal vpnProfilesChanged()
    signal wgTunnelsChanged()

    Connections {
        target: SunbirdServices.Network ?? null
        function onConnectedChanged() { root.connectionChanged() }
        function onWifiConnectedChanged() { root.wifiChanged() }
        function onWiredConnectedChanged() { root.wiredChanged() }
    }
}
