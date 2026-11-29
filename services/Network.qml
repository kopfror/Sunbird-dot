pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Networking as QsNet

// NetworkManager state via the native Quickshell.Networking module.
//
// Wired is preferred over Wi-Fi when both are connected.
// Wi-Fi scanning is refcounted: call requestScan() / releaseScan() while a
// network list is visible.
Singleton {
    id: root

    readonly property bool available: QsNet.Networking.backend !== QsNet.NetworkBackendType.None
    readonly property list<QsNet.NetworkDevice> devices: QsNet.Networking.devices.values

    readonly property QsNet.NetworkDevice wifiDevice: devices.find(d => d.type === QsNet.DeviceType.Wifi) ?? null
    readonly property list<QsNet.NetworkDevice> wiredDevices: devices.filter(d => d.type === QsNet.DeviceType.Wired)
    readonly property QsNet.NetworkDevice wiredDevice: wiredDevices.find(d => d.connected) ?? wiredDevices[0] ?? null

    readonly property QsNet.Network wifiNetwork: wifiDevice?.networks.values.find(n => n.connected) ?? null
    readonly property bool wiredConnected: wiredDevice?.connected ?? false
    readonly property bool wifiConnected: wifiNetwork !== null

    readonly property bool connected: wiredConnected || wifiConnected
    // "ethernet" | "wifi" | "none"
    readonly property string type: wiredConnected ? "ethernet" : wifiConnected ? "wifi" : "none"
    // Connection profile name (ethernet) or SSID (wifi).
    readonly property string connectionName: wiredConnected ? _profileName(wiredDevice.network, wiredDevice.name) : wifiConnected ? wifiNetwork.name : ""
    readonly property string interfaceName: wiredConnected ? wiredDevice.name : wifiConnected ? wifiDevice.name : ""
    // "Unknown" | "None" | "Portal" | "Limited" | "Full"
    readonly property string connectivity: ({
            [QsNet.NetworkConnectivity.Unknown]: "Unknown",
            [QsNet.NetworkConnectivity.None]: "None",
            [QsNet.NetworkConnectivity.Portal]: "Portal",
            [QsNet.NetworkConnectivity.Limited]: "Limited",
            [QsNet.NetworkConnectivity.Full]: "Full"
        })[QsNet.Networking.connectivity] ?? "Unknown"

    // Signal strength of the connected Wi-Fi network, 0..1 (0 when not on Wi-Fi).
    readonly property real wifiStrength: wifiNetwork?.signalStrength ?? 0
    readonly property bool wifiEnabled: QsNet.Networking.wifiEnabled
    readonly property bool wifiHardwareEnabled: QsNet.Networking.wifiHardwareEnabled

    // Visible Wi-Fi networks sorted by signal strength (WifiNetwork objects:
    // name, signalStrength, security, connected, known, connect(), connectWithPsk()).
    readonly property list<QsNet.WifiNetwork> networks: wifiDevice ? wifiDevice.networks.values.slice().sort((a, b) => b.signalStrength - a.signalStrength) : []
    readonly property bool scanning: wifiDevice?.scannerEnabled ?? false

    // Emitted when a connect() attempt fails (reason is a human string).
    signal connectionFailed(string name, string reason)

    function setWifiEnabled(on: bool): void {
        QsNet.Networking.wifiEnabled = on;
    }
    function toggleWifi(): void {
        setWifiEnabled(!wifiEnabled);
    }

    property int _scanRefs: 0
    function requestScan(): void {
        _scanRefs++;
        _applyScan();
    }
    function releaseScan(): void {
        _scanRefs = Math.max(0, _scanRefs - 1);
        _applyScan();
    }
    function _applyScan(): void {
        if (wifiDevice)
            wifiDevice.scannerEnabled = _scanRefs > 0;
    }

    // Connects to a WifiNetwork. Pass `psk` for secured networks that are not
    // yet known; known networks and open networks need none.
    function connect(network: QsNet.WifiNetwork, psk: string): void {
        if (!network)
            return;
        _watch(network);
        if (psk && psk.length > 0)
            network.connectWithPsk(psk);
        else
            network.connect();
    }
    function connectByName(ssid: string, psk: string): bool {
        const n = networks.find(x => x.name === ssid);
        if (!n)
            return false;
        connect(n, psk);
        return true;
    }
    function disconnectWifi(): void {
        wifiNetwork?.disconnect();
    }
    function forget(network: QsNet.WifiNetwork): void {
        network?.forget();
    }

    // Network with a connect() in flight; its failure is re-emitted above.
    property QsNet.WifiNetwork _pending: null
    function _watch(network: QsNet.WifiNetwork): void {
        _pending = network;
    }

    // NetworkManager profile id (e.g. "Wired connection 1"), else `fallback`.
    function _profileName(network: QsNet.Network, fallback: string): string {
        const s = network?.nmSettings ?? [];
        return s.length > 0 && s[0].id ? s[0].id : (network?.name || fallback);
    }

    function snapshot(): var {
        return {
            available: available,
            connected: connected,
            type: type,
            connectionName: connectionName,
            interface: interfaceName,
            connectivity: connectivity,
            wifiEnabled: wifiEnabled,
            wifiStrength: Math.round(wifiStrength * 100) / 100,
            wifiDevice: wifiDevice?.name ?? null,
            visibleNetworks: networks.length,
            scanning: scanning
        };
    }

    Connections {
        target: root
        function onWifiDeviceChanged() {
            root._applyScan();
        }
    }

    Connections {
        target: root._pending
        function onConnectionFailed(reason) {
            root.connectionFailed(root._pending.name, QsNet.ConnectionFailReason.toString(reason));
            root._pending = null;
        }
        function onConnectedChanged() {
            if (root._pending?.connected)
                root._pending = null;
        }
    }
}
