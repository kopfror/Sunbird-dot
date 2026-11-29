pragma Singleton

import QtQuick
import Quickshell
import qs.services as SunbirdServices

Singleton {
    id: root

    readonly property string kind: SunbirdServices.Network.type
    readonly property string activeSsid: SunbirdServices.Network.connectionName
    readonly property real level: SunbirdServices.Network.wifiStrength
    readonly property real downBps: 0
    readonly property real upBps: 0
    readonly property string dnsProvider: ""
    readonly property var dnsServers: []

    signal replied(var id, bool ok, string error)

    function setTrafficActive(token, active) {}
    function setDnsProvider(provider, servers) { return 0; }
    function connectWifi(ssid, password, bssid, hidden) { return 0; }
}
