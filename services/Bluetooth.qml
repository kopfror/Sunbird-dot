pragma Singleton

import QtQuick
import Quickshell
import qs.config
import Quickshell.Bluetooth as QsBt

// BlueZ adapter and devices via the native Quickshell.Bluetooth module.
// Note: consumers importing both qs.services and Quickshell.Bluetooth should
// alias one of them, since both export a type named `Bluetooth`.
Singleton {
    id: root

    readonly property QsBt.BluetoothAdapter adapter: QsBt.Bluetooth.defaultAdapter
    readonly property bool available: adapter !== null
    readonly property bool powered: adapter?.enabled ?? false
    readonly property bool discovering: adapter?.discovering ?? false
    // "Disabled" | "Enabled" | "Enabling" | "Disabling" | "Blocked" | "Unavailable"
    readonly property string state: adapter ? QsBt.BluetoothAdapterState.toString(adapter.state) : "Unavailable"

    // All known/visible devices on the default adapter (BluetoothDevice objects:
    // name, address, icon, connected, paired, trusted, battery, batteryAvailable, state).
    readonly property list<QsBt.BluetoothDevice> devices: adapter ? adapter.devices.values.slice().sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || a.name.localeCompare(b.name)) : []
    readonly property list<QsBt.BluetoothDevice> connectedDevices: devices.filter(d => d.connected)
    readonly property list<QsBt.BluetoothDevice> pairedDevices: devices.filter(d => d.paired)

    // The user's choice is remembered (Config.services.bluetoothOn, default off)
    // and re-applied whenever the adapter appears, because BlueZ powers the
    // adapter on by itself at boot.
    function setPowered(on: bool): void {
        Config.set("services.bluetoothOn", on);
        if (adapter)
            adapter.enabled = on;
    }
    onAdapterChanged: if (adapter) adapter.enabled = Config.services.bluetoothOn
    Component.onCompleted: if (adapter) adapter.enabled = Config.services.bluetoothOn
    function togglePowered(): void {
        setPowered(!powered);
    }
    function setDiscovering(on: bool): void {
        if (adapter)
            adapter.discovering = on;
    }

    function connectDevice(device: QsBt.BluetoothDevice): void {
        device?.connect();
    }
    function disconnectDevice(device: QsBt.BluetoothDevice): void {
        device?.disconnect();
    }
    function pair(device: QsBt.BluetoothDevice): void {
        device?.pair();
    }
    function forget(device: QsBt.BluetoothDevice): void {
        device?.forget();
    }
    function byAddress(address: string): QsBt.BluetoothDevice {
        return devices.find(d => d.address === address) ?? null;
    }

    function snapshot(): var {
        return {
            available: available,
            adapter: adapter?.name ?? null,
            state: state,
            powered: powered,
            discovering: discovering,
            devices: devices.length,
            paired: pairedDevices.length,
            connected: connectedDevices.map(d => d.name)
        };
    }
}
