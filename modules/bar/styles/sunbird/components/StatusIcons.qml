// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from caelestia-shell modules/bar/components/StatusIcons.qml,
// status/BluetoothStatus.qml, status/BatteryStatus.qml and the icon helpers
// getNetworkIcon / getBatteryIcon from utils/Icons.qml.
// Copyright (C) Caelestia contributors
// Modified for Sunbird, 2026-11: adds Audio (scroll volume, click mute, right
// click Settings > Audio), hides Bluetooth when unpowered and Battery when absent,
// adds click-to-Settings and hover tooltips, gated by Config.bar.railWidgets.

pragma ComponentBehavior: Bound

import QtQuick
import qs.theme
import qs.services
import qs.components
import "." as Local

Rectangle {
    id: root

    required property Local.RailTokens tokens

    property bool showAudio: true
    property bool showNetwork: true
    property bool showBluetooth: true
    property bool showBattery: true

    // Inputs, bound in RailItems from RailData.status.
    property real audioVolume: 0
    property bool audioMuted: false
    property bool wifiConnected: true
    property int wifiStrength: 100 // 0..100
    property bool wifiEnabled: true
    property bool wiredDevice: false
    property bool networkConnected: true
    property string networkTooltip: ""
    property bool ethernet: false
    property bool bluetoothPowered: false
    property bool bluetoothConnected: false
    property string bluetoothTooltip: ""
    property bool batteryPresent: false
    property real batteryLevel: 1 // 0..1
    property bool batteryCharging: false
    property bool batteryLow: false
    property string batteryTooltip: ""

    signal openSettings(string page)
    // Left click on any icon opens the small quick-settings popup.
    signal quickSettings()

    property color colour: Theme.secondary

    readonly property string audioGlyph: (root.audioMuted || root.audioVolume <= 0.001) ? "volume_off"
        : root.audioVolume < 0.34 ? "volume_mute"
        : root.audioVolume < 0.67 ? "volume_down"
        : "volume_up"

    readonly property string networkGlyph: {
        if (root.ethernet)
            return "cable";
        if (!root.wifiConnected)
            return (!root.wifiEnabled && !root.wiredDevice) ? "wifi_off" : "signal_wifi_off";
        const icons = ["signal_wifi_0_bar", "network_wifi_1_bar", "network_wifi_2_bar", "network_wifi_3_bar", "network_wifi"];
        return icons[Math.max(0, Math.min(4, Math.floor(root.wifiStrength / 20)))];
    }

    readonly property string bluetoothGlyph: root.bluetoothConnected ? "bluetooth_connected" : "bluetooth"

    readonly property string batteryGlyph: {
        if (!root.batteryPresent)
            return "battery_full";
        if (root.batteryLevel >= 1)
            return root.batteryCharging ? "battery_charging_full" : "battery_full";
        let level = Math.floor(root.batteryLevel * 7);
        if (root.batteryCharging && (level === 4 || level === 1))
            level--;
        return root.batteryCharging ? `battery_charging_${(level + 3) * 10}` : `battery_${level}_bar`;
    }

    readonly property int entryGap: Math.round(root.tokens.spacingMedium / 2)
    readonly property int slotSize: root.tokens.iconSmall + 4

    readonly property bool anyVisible: root.showAudio || root.showNetwork
        || (root.showBluetooth && root.bluetoothPowered)
        || (root.showBattery && root.batteryPresent)

    visible: anyVisible
    color: root.tokens.capsuleColour
    radius: width / 2
    implicitWidth: root.tokens.innerWidth
    implicitHeight: anyVisible ? column.implicitHeight + root.tokens.paddingMedium * 2 : 0

    Column {
        id: column

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.tokens.paddingMedium
        spacing: root.entryGap

        // Audio: wheel = volume, left click = mute, right click = Settings > Audio.
        Item {
            id: audioSlot

            visible: root.showAudio
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.tokens.innerWidth
            height: root.slotSize

            MaterialIcon {
                anchors.centerIn: parent
                icon: root.audioGlyph
                size: root.tokens.iconSmall
                color: root.audioMuted ? Theme.alpha(root.colour, 0.55) : root.colour
            }

            MouseArea {
                id: audioMouse

                property real wheelAcc: 0
                property bool tipReady: false

                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: m => {
                    if (m.button === Qt.RightButton)
                        root.openSettings("Audio");
                    else if (m.button === Qt.LeftButton)
                        root.quickSettings();
                }
                onWheel: w => {
                    wheelAcc += w.angleDelta.y;
                    while (wheelAcc >= 120) {
                        wheelAcc -= 120;
                        Audio.changeVolume(Audio.step);
                    }
                    while (wheelAcc <= -120) {
                        wheelAcc += 120;
                        Audio.changeVolume(-Audio.step);
                    }
                }
                onContainsMouseChanged: {
                    if (!containsMouse) {
                        tipReady = false;
                        wheelAcc = 0;
                    }
                }
            }

            Timer {
                interval: 450
                running: audioMouse.containsMouse && !audioMouse.tipReady
                onTriggered: audioMouse.tipReady = true
            }

            Local.RailTooltip {
                target: audioSlot
                text: root.audioMuted ? "Muted" : `Volume ${Math.round(root.audioVolume * 100)}%`
                shown: audioMouse.containsMouse && audioMouse.tipReady
            }
        }

        // Network: click = Settings > Network.
        Item {
            id: netSlot

            visible: root.showNetwork
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.tokens.innerWidth
            height: root.slotSize

            MaterialIcon {
                anchors.centerIn: parent
                icon: root.networkGlyph
                size: root.tokens.iconSmall
                color: root.networkConnected ? root.colour : Theme.alpha(root.colour, 0.55)
            }

            MouseArea {
                id: netMouse

                property bool tipReady: false

                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: m => m.button === Qt.RightButton ? root.openSettings("Network") : root.quickSettings()
                onContainsMouseChanged: if (!containsMouse) tipReady = false
            }

            Timer {
                interval: 450
                running: netMouse.containsMouse && !netMouse.tipReady
                onTriggered: netMouse.tipReady = true
            }

            Local.RailTooltip {
                target: netSlot
                text: root.networkTooltip
                shown: netMouse.containsMouse && netMouse.tipReady
            }
        }

        // Bluetooth (only while powered): click = Settings > Bluetooth.
        Item {
            id: btSlot

            visible: root.showBluetooth && root.bluetoothPowered
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.tokens.innerWidth
            height: root.slotSize

            MaterialIcon {
                anchors.centerIn: parent
                icon: root.bluetoothGlyph
                size: root.tokens.iconSmall
                color: root.colour
            }

            MouseArea {
                id: btMouse

                property bool tipReady: false

                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: m => m.button === Qt.RightButton ? root.openSettings("Bluetooth") : root.quickSettings()
                onContainsMouseChanged: if (!containsMouse) tipReady = false
            }

            Timer {
                interval: 450
                running: btMouse.containsMouse && !btMouse.tipReady
                onTriggered: btMouse.tipReady = true
            }

            Local.RailTooltip {
                target: btSlot
                text: root.bluetoothTooltip
                shown: btMouse.containsMouse && btMouse.tipReady
            }
        }

        // Battery (only if a battery exists): click = Settings > Power.
        Item {
            id: batSlot

            visible: root.showBattery && root.batteryPresent
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.tokens.innerWidth
            height: root.slotSize

            MaterialIcon {
                anchors.centerIn: parent
                icon: root.batteryGlyph
                size: root.tokens.iconSmall
                fill: 1
                color: root.batteryLow ? Theme.error : root.colour
            }

            MouseArea {
                id: batMouse

                property bool tipReady: false

                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: m => m.button === Qt.RightButton ? root.openSettings("Power") : root.quickSettings()
                onContainsMouseChanged: if (!containsMouse) tipReady = false
            }

            Timer {
                interval: 450
                running: batMouse.containsMouse && !batMouse.tipReady
                onTriggered: batMouse.tipReady = true
            }

            Local.RailTooltip {
                target: batSlot
                text: root.batteryTooltip
                shown: batMouse.containsMouse && batMouse.tipReady
            }
        }
    }
}
