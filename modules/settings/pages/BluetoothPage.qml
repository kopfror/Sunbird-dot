import QtQuick 2.15
import QtQuick.Layouts
import qs.services
import "../components"

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    Text {
        text: "Bluetooth"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── Global Bluetooth ───────────────────────
    SectionLabel {
        text: "Bluetooth radio"
    }

    Card {
        SettingRow {
            icon: "bluetooth"
            title: "Bluetooth"
            description: "Allow connections to wireless headphones, keyboards, and mice"
            Toggle {
                checked: Bluetooth.powered
                onClicked: Bluetooth.togglePowered()
            }
        }

        SettingRow {
            icon: "visibility"
            title: "Discoverable"
            description: "Make this computer visible to nearby devices"
            showDivider: true
            Toggle {
                checked: Bluetooth.adapter ? Bluetooth.adapter.discoverable : false
                enabled: Bluetooth.powered
                onToggled: function(c) { if (Bluetooth.adapter) Bluetooth.adapter.discoverable = c; }
            }
        }
    }

    // ── Paired Devices ─────────────────────────
    SectionLabel {
        text: "Paired devices"
        Layout.topMargin: 4
        visible: Bluetooth.powered
    }

    Card {
        visible: Bluetooth.powered

        Item {
            visible: Bluetooth.pairedDevices.length === 0
            Layout.fillWidth: true
            implicitHeight: 48
            Text {
                anchors.centerIn: parent
                text: "No paired Bluetooth devices"
                font.family: "Inter"
                font.pixelSize: 13
                color: Palette.muted
            }
        }

        Repeater {
            model: Bluetooth.pairedDevices

            SettingRow {
                id: pairedRow
                required property var modelData
                required property int index

                readonly property string devName: pairedRow.modelData.name || pairedRow.modelData.address
                readonly property string iconGlyph: {
                    const n = pairedRow.devName.toLowerCase();
                    if (n.includes("head") || n.includes("wh-") || n.includes("ear") || n.includes("airpod")) return "headphones";
                    if (n.includes("mouse") || n.includes("trackball")) return "mouse";
                    if (n.includes("key") || n.includes("board")) return "keyboard";
                    return "bluetooth";
                }

                icon: iconGlyph
                title: devName
                description: (pairedRow.modelData.connected ? "Connected" : "Not connected")
                             + (pairedRow.modelData.batteryAvailable ? (" · " + pairedRow.modelData.battery + "% battery") : "")
                showDivider: pairedRow.index > 0

                RowLayout {
                    spacing: 8

                    Text {
                        text: pairedRow.modelData.battery + "%"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 12
                        color: Palette.text
                        visible: pairedRow.modelData.batteryAvailable
                    }

                    Chip {
                        text: pairedRow.modelData.connected ? "Disconnect" : "Connect"
                        checked: pairedRow.modelData.connected
                        onClicked: pairedRow.modelData.connected ? Bluetooth.disconnectDevice(pairedRow.modelData) : Bluetooth.connectDevice(pairedRow.modelData)
                    }

                    Chip {
                        text: "Forget"
                        onClicked: Bluetooth.forget(pairedRow.modelData)
                    }
                }
            }
        }
    }

    // ── Device Pairing ─────────────────────────
    SectionLabel {
        text: "Device pairing"
        Layout.topMargin: 4
        visible: Bluetooth.powered
    }

    Card {
        visible: Bluetooth.powered

        SettingRow {
            icon: "search"
            title: "Pair new device"
            description: Bluetooth.discovering ? "Scanning for nearby discoverable devices…" : "Put your device into pairing mode"
            Chip {
                text: Bluetooth.discovering ? "Stop" : "Scan"
                checked: Bluetooth.discovering
                onClicked: Bluetooth.setDiscovering(!Bluetooth.discovering)
            }
        }

        Repeater {
            model: Bluetooth.devices.filter(d => !d.paired)

            SettingRow {
                id: unpairedRow
                required property var modelData
                required property int index

                icon: "bluetooth_searching"
                title: unpairedRow.modelData.name || unpairedRow.modelData.address
                description: unpairedRow.modelData.address
                showDivider: true

                Chip {
                    text: "Pair"
                    onClicked: Bluetooth.pair(unpairedRow.modelData)
                }
            }
        }
    }
}
