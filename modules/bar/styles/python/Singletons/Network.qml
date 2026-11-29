pragma Singleton

import QtQuick
import Quickshell
import qs.services as QsServices

Singleton {
    id: root

    readonly property bool connected: QsServices.Network.connected
    readonly property bool wifiConnected: QsServices.Network.wifiConnected
    readonly property bool wiredConnected: QsServices.Network.wiredConnected
    readonly property string wifiConnectivity: QsServices.Network.wifiConnected ? "Connected" : "Disconnected"
    readonly property real wifiStrength: QsServices.Network.wifiStrength
    readonly property bool wifiEnabled: QsServices.Network.wifiEnabled
    readonly property bool wifiRadio: QsServices.Network.wifiEnabled
    readonly property string activeSsid: QsServices.Network.wifiSsid || ""
    readonly property string kind: QsServices.Network.wifiConnected ? "wifi" : (QsServices.Network.wiredConnected ? "ethernet" : "none")
    readonly property real level: QsServices.Network.wifiStrength / 100.0

    readonly property var vpnTunnels: []
    readonly property var accessPoints: (QsServices.Network.networks || []).map(n => ({
        ssid: n.name,
        name: n.name,
        strength: Math.round(n.signalStrength * 100),
        active: n.connected,
        security: n.security || "",
        known: n.known
    }))

    function connect(ap, password) {}
    function requestScan() {}
    function releaseScan() {}
}
