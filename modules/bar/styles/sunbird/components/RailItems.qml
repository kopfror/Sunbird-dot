// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from caelestia-shell modules/bar/Bar.qml (entry column, spacing,
// vertical padding, spacer).
// Copyright (C) Caelestia contributors
// Modified for Sunbird, 2026-11: entry order is Sunbird logo (launcher),
// workspaces, spacer, activeWindow, spacer, tray, statusIcons (audio, network,
// bluetooth, battery), power; widget visibility driven by Config.bar.railWidgets.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.config
import qs.theme
import qs.components
import "." as Local

ColumnLayout {
    id: root

    required property Local.RailTokens tokens

    property var workspaces: []
    property int activeWorkspace: -1
    property string windowTitle: ""
    property string windowIcon: "desktop_windows"
    property var trayItems: []
    property bool showTray: Config.bar.showTray
    property var status: ({})
    // The logo now sits in the top-left corner of the L (Style.qml).
    property bool showLogo: true
    property var enabledWidgets: ["workspaces", "window", "tray", "audio", "network", "bluetooth", "battery"]

    signal workspaceClicked(int id)
    signal workspaceScrolled(int dir)
    signal launcherClicked()
    signal powerClicked()
    signal quickSettingsClicked()
    signal openSettings(string page)

    function hasWidget(name: string): bool {
        return root.enabledWidgets.indexOf(name) !== -1;
    }

    readonly property int vPadding: root.tokens.paddingLarge

    spacing: root.tokens.spacingMedium

    Local.RailButton {
        id: logoBtn

        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: root.vPadding
        visible: root.showLogo
        cell: root.tokens.innerWidth
        tooltip: "Launcher"
        onClicked: b => {
            if (b === Qt.LeftButton)
                root.launcherClicked();
        }

        SunbirdLogo {
            anchors.centerIn: parent
            size: Math.min(root.tokens.iconMedium, root.tokens.innerWidth - 6)
            color: logoBtn.hovered ? Theme.primary : Theme.onSurface
        }
    }

    Local.Workspaces {
        id: workspaces

        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: root.showLogo ? 0 : root.vPadding + 6
        visible: root.hasWidget("workspaces")
        tokens: root.tokens
        model: root.workspaces
        activeIndex: root.activeWorkspace
        onSlotClicked: id => root.workspaceClicked(id)
        onSlotScrolled: dir => root.workspaceScrolled(dir)
    }

    Item {
        Layout.fillHeight: true
    }

    Local.ActiveWindow {
        id: activeWindow

        Layout.alignment: Qt.AlignHCenter
        visible: root.hasWidget("window") && root.windowTitle.length > 0
        tokens: root.tokens
        title: root.windowTitle
        iconGlyph: root.windowIcon
        maxLength: Math.max(0, root.height
            - (logoBtn.visible ? logoBtn.implicitHeight + root.vPadding + root.spacing : 0)
            - (workspaces.visible ? workspaces.implicitHeight + (root.showLogo ? 0 : root.vPadding + 6) + root.spacing : 0)
            - (tray.visible ? tray.implicitHeight + root.spacing : 0)
            - (statusIcons.visible ? statusIcons.implicitHeight + root.spacing : 0)
            - powerBtn.implicitHeight
            - root.spacing * 3)
    }

    Item {
        Layout.fillHeight: true
    }

    Local.Tray {
        id: tray

        Layout.alignment: Qt.AlignHCenter
        visible: root.hasWidget("tray") && root.showTray && root.trayItems.length > 0
        tokens: root.tokens
        model: root.trayItems
    }

    Local.StatusIcons {
        id: statusIcons

        Layout.alignment: Qt.AlignHCenter
        tokens: root.tokens
        showAudio: root.hasWidget("audio")
        showNetwork: root.hasWidget("network")
        showBluetooth: root.hasWidget("bluetooth")
        showBattery: root.hasWidget("battery")
        audioVolume: root.status.audioVolume ?? 0
        audioMuted: root.status.audioMuted ?? false
        ethernet: root.status.ethernet ?? false
        wifiConnected: root.status.wifiConnected ?? false
        wifiStrength: root.status.wifiStrength ?? 0
        wifiEnabled: root.status.wifiEnabled ?? true
        wiredDevice: root.status.wiredDevice ?? false
        networkConnected: root.status.networkConnected ?? false
        networkTooltip: root.status.networkTooltip ?? ""
        bluetoothPowered: root.status.bluetoothPowered ?? false
        bluetoothConnected: root.status.bluetoothConnected ?? false
        bluetoothTooltip: root.status.bluetoothTooltip ?? ""
        batteryPresent: root.status.batteryPresent ?? false
        batteryLevel: root.status.batteryLevel ?? 0
        batteryCharging: root.status.batteryCharging ?? false
        batteryLow: root.status.batteryLow ?? false
        batteryTooltip: root.status.batteryTooltip ?? ""
        onOpenSettings: page => root.openSettings(page)
        onQuickSettings: root.quickSettingsClicked()
    }

    // Power button: opens Sunbird's session menu (lock, logout, reboot, ...).
    Local.RailButton {
        id: powerBtn

        Layout.alignment: Qt.AlignHCenter
        Layout.bottomMargin: 0
        cell: root.tokens.innerWidth
        tooltip: "Power"
        // 2 px lower than the layout puts it (user).
        transform: Translate { y: 2 }
        onClicked: b => {
            if (b === Qt.LeftButton)
                root.powerClicked();
        }

        MaterialIcon {
            anchors.centerIn: parent
            icon: "power_settings_new"
            size: root.tokens.iconSmall
            color: powerBtn.hovered ? Theme.error : Theme.onSurface
        }
    }
}
