// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from caelestia-shell modules/bar/popouts/ (Wrapper.qml, Network.qml,
// Bluetooth.qml, AudioPopout.qml, Battery.qml) and components/controls/
// (StyledSwitch.qml, StyledSlider.qml, IconTextButton.qml).
// Copyright (C) Caelestia contributors
// Modified for Sunbird, 2026-11: compact rail quick-settings popup using
// Sunbird's qs.services, qs.theme and qs.components; LazyLoader-backed
// PanelWindow anchored right of the L rail with HyprlandFocusGrab and Escape
// dismissal.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.theme
import qs.services
import qs.components

Scope {
    id: root

    required property ShellScreen screen
    property bool open: false

    function toggle(): void {
        root.open = !root.open;
    }

    function close(): void {
        root.open = false;
    }

    LazyLoader {
        active: root.open

        PanelWindow {
            id: panel

            screen: root.screen
            anchors {
                left: true
                bottom: true
            }
            margins {
                left: Tokens.bar.railWidth + 8
                bottom: 8
            }
            implicitWidth: 300
            implicitHeight: card.implicitHeight
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "sunbird-quick-settings"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

            HyprlandFocusGrab {
                active: root.open
                windows: [panel]
                onCleared: root.close()
            }

            Item {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: root.close()

                StyledRect {
                    id: card

                    width: parent.width
                    implicitHeight: contentCol.implicitHeight + Tokens.padding.lg * 2
                    color: Theme.alpha(Theme.surface, 0.94)
                    radius: Tokens.rounding.lg
                    border.width: 1
                    border.color: Theme.alpha(Theme.outlineVariant, 0.5)

                    opacity: 0
                    transform: Translate {
                        id: slideTx
                        x: -8

                        Behavior on x {
                            Anim {
                                duration: Tokens.anim.duration.fast
                            }
                        }
                    }

                    Behavior on opacity {
                        Anim {
                            duration: Tokens.anim.duration.fast
                        }
                    }

                    Component.onCompleted: {
                        opacity = 1;
                        slideTx.x = 0;
                    }

                    ColumnLayout {
                        id: contentCol

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: Tokens.padding.lg
                        spacing: Tokens.spacing.md

                        // 1. Wi-Fi row
                        ToggleRow {
                            icon: {
                                if (!Network.wifiEnabled)
                                    return "wifi_off";
                                if (!Network.wifiConnected)
                                    return "signal_wifi_off";
                                const icons = ["signal_wifi_0_bar", "network_wifi_1_bar", "network_wifi_2_bar", "network_wifi_3_bar", "network_wifi"];
                                return icons[Math.max(0, Math.min(4, Math.floor(Network.wifiStrength * 100 / 20)))];
                            }
                            iconColor: Network.wifiConnected ? Theme.primary : Theme.onSurfaceVariant
                            title: "Wi-Fi"
                            subtitle: !Network.wifiEnabled
                                ? "Off"
                                : Network.wifiConnected
                                    ? (Network.wifiNetwork?.name || "Connected")
                                    : "Not connected"
                            checked: Network.wifiEnabled
                            onToggled: Network.toggleWifi()
                        }

                        // 2. Bluetooth row (hidden if no adapter)
                        ToggleRow {
                            visible: Bluetooth.available
                            icon: !Bluetooth.powered
                                ? "bluetooth_disabled"
                                : Bluetooth.connectedDevices.length > 0
                                    ? "bluetooth_connected"
                                    : "bluetooth"
                            iconColor: Bluetooth.connectedDevices.length > 0 ? Theme.primary : Theme.onSurfaceVariant
                            title: "Bluetooth"
                            subtitle: !Bluetooth.powered
                                ? "Off"
                                : Bluetooth.connectedDevices.length > 0
                                    ? Bluetooth.connectedDevices.map(d => d.name).join(", ")
                                    : "On"
                            checked: Bluetooth.powered
                            onToggled: Bluetooth.togglePowered()
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 1
                            color: Theme.alpha(Theme.outlineVariant, 0.4)
                        }

                        // 3. Volume row
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.sm

                            StyledRect {
                                implicitWidth: 28
                                implicitHeight: 28
                                radius: Tokens.rounding.full
                                color: muteMouse.containsMouse
                                    ? Theme.layer(Theme.surfaceContainerHigh, Theme.onSurface, 0.08)
                                    : "transparent"

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    size: Tokens.font.size.icon
                                    icon: (Audio.muted || Audio.volume <= 0.001) ? "volume_off"
                                        : Audio.volume < 0.34 ? "volume_mute"
                                        : Audio.volume < 0.67 ? "volume_down"
                                        : "volume_up"
                                    color: Audio.muted ? Theme.alpha(Theme.onSurface, 0.5) : Theme.onSurface
                                }

                                MouseArea {
                                    id: muteMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Audio.toggleMute()
                                }
                            }

                            QuickSlider {
                                Layout.fillWidth: true
                                value: Math.max(0, Math.min(1, Audio.volume))
                                muted: Audio.muted
                                onMoved: v => Audio.setVolume(v)
                                onWheelStep: dir => Audio.changeVolume(dir * Audio.step)
                            }

                            StyledText {
                                Layout.preferredWidth: 40
                                horizontalAlignment: Text.AlignRight
                                font.pixelSize: Tokens.font.size.small
                                color: Theme.onSurfaceVariant
                                text: Audio.muted ? "Muted" : `${Math.round(Audio.volume * 100)}%`
                            }
                        }

                        // 4. Brightness row (only if available)
                        RowLayout {
                            visible: Brightness.available
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.sm

                            Item {
                                implicitWidth: 28
                                implicitHeight: 28

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    size: Tokens.font.size.icon
                                    icon: Brightness.value < 0.34 ? "brightness_low"
                                        : Brightness.value < 0.67 ? "brightness_medium"
                                        : "brightness_high"
                                    color: Theme.onSurface
                                }
                            }

                            QuickSlider {
                                Layout.fillWidth: true
                                value: Brightness.value
                                onMoved: v => Brightness.set(v)
                                onWheelStep: dir => Brightness.change(dir * Brightness.step)
                            }

                            StyledText {
                                Layout.preferredWidth: 40
                                horizontalAlignment: Text.AlignRight
                                font.pixelSize: Tokens.font.size.small
                                color: Theme.onSurfaceVariant
                                text: `${Brightness.percent}%`
                            }
                        }

                        // 5. Battery line (only if battery exists)
                        RowLayout {
                            visible: Battery.present
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.sm

                            Item {
                                implicitWidth: 28
                                implicitHeight: 24

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    size: Tokens.font.size.icon
                                    fill: 1
                                    color: Battery.low
                                        ? Theme.error
                                        : (Battery.charging || Battery.full) ? Theme.primary : Theme.onSurfaceVariant
                                    icon: {
                                        if (!Battery.present)
                                            return "battery_full";
                                        const levelNorm = Battery.percent / 100;
                                        const isCharging = Battery.charging || Battery.full;
                                        if (levelNorm >= 1)
                                            return isCharging ? "battery_charging_full" : "battery_full";
                                        let level = Math.floor(levelNorm * 7);
                                        if (isCharging && (level === 4 || level === 1))
                                            level--;
                                        return isCharging ? `battery_charging_${(level + 3) * 10}` : `battery_${level}_bar`;
                                    }
                                }
                            }

                            StyledText {
                                Layout.fillWidth: true
                                font.pixelSize: Tokens.font.size.small
                                color: Battery.low ? Theme.error : Theme.onSurfaceVariant
                                text: {
                                    const pct = `${Math.round(Battery.percent)}%`;
                                    if (Battery.full)
                                        return `${pct} · Full`;
                                    if (Battery.charging)
                                        return `${pct} · Charging` + (Battery.timeRemainingText ? ` (${Battery.timeRemainingText})` : "");
                                    if (Battery.timeRemainingText)
                                        return `${pct} · ${Battery.timeRemainingText} left`;
                                    return `${pct} · Discharging`;
                                }
                            }
                        }

                        // 6. Settings button
                        StyledRect {
                            Layout.fillWidth: true
                            Layout.topMargin: Tokens.spacing.xs
                            implicitHeight: 34
                            radius: Tokens.rounding.md
                            color: settingsMouse.containsMouse
                                ? Theme.layer(Theme.surfaceContainerHigh, Theme.onSurface, 0.08)
                                : Theme.surfaceContainerHigh

                            RowLayout {
                                anchors.centerIn: parent
                                spacing: Tokens.spacing.sm

                                MaterialIcon {
                                    icon: "settings"
                                    size: Tokens.font.size.large
                                    color: Theme.onSurface
                                }

                                StyledText {
                                    text: "Settings"
                                    font.pixelSize: Tokens.font.size.small
                                    font.weight: Tokens.font.weight.medium
                                    color: Theme.onSurface
                                }
                            }

                            MouseArea {
                                id: settingsMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "settings", "open"]);
                                    root.close();
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    component ToggleRow: RowLayout {
        id: rowRoot

        required property string icon
        property color iconColor: Theme.onSurfaceVariant
        required property string title
        required property string subtitle
        required property bool checked
        signal toggled()

        Layout.fillWidth: true
        spacing: Tokens.spacing.sm

        Item {
            implicitWidth: 28
            implicitHeight: 28

            MaterialIcon {
                anchors.centerIn: parent
                icon: rowRoot.icon
                size: Tokens.font.size.icon
                color: rowRoot.iconColor
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                text: rowRoot.title
                font.pixelSize: Tokens.font.size.small
                font.weight: Tokens.font.weight.medium
                color: Theme.onSurface
            }

            StyledText {
                Layout.fillWidth: true
                text: rowRoot.subtitle
                font.pixelSize: Tokens.font.size.tiny
                color: Theme.onSurfaceVariant
            }
        }

        // Ported from Caelestia StyledSwitch
        StyledRect {
            id: sw

            implicitWidth: 40
            implicitHeight: 22
            radius: Tokens.rounding.full
            color: rowRoot.checked ? Theme.primary : Theme.surfaceContainerHighest

            StyledRect {
                id: knob

                width: swMouse.pressed ? 18 : 16
                height: 16
                radius: Tokens.rounding.full
                anchors.verticalCenter: parent.verticalCenter
                x: rowRoot.checked ? parent.width - width - 3 : 3
                color: rowRoot.checked ? Theme.onPrimary : Theme.outline

                Behavior on x {
                    Anim {
                        duration: Tokens.anim.duration.fast
                    }
                }
                Behavior on width {
                    Anim {
                        duration: Tokens.anim.duration.fast
                    }
                }
            }

            MouseArea {
                id: swMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: rowRoot.toggled()
            }
        }
    }

    // Ported from Caelestia StyledSlider (compact track + fill + handle)
    component QuickSlider: Item {
        id: slRoot

        property real value: 0
        property bool muted: false
        signal moved(real v)
        signal wheelStep(int dir)

        implicitWidth: 140
        implicitHeight: 24

        readonly property color fgColour: muted ? Theme.alpha(Theme.onSurface, 0.38) : Theme.primary
        readonly property color bgColour: Theme.surfaceContainerHighest

        StyledRect {
            id: track

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 8
            radius: Tokens.rounding.full
            color: slRoot.bgColour

            StyledRect {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(0, Math.min(track.width, track.width * slRoot.value))
                radius: Tokens.rounding.full
                color: slRoot.fgColour
            }
        }

        StyledRect {
            id: handle

            width: 4
            height: slMouse.pressed ? 18 : 14
            radius: Tokens.rounding.full
            color: slRoot.fgColour
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(slRoot.width - width, slRoot.width * slRoot.value - width / 2))

            Behavior on height {
                Anim {
                    duration: Tokens.anim.duration.fast
                }
            }
        }

        MouseArea {
            id: slMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            preventStealing: true

            function updateFromX(mx: real): void {
                const v = Math.max(0, Math.min(1, mx / width));
                slRoot.moved(v);
            }

            onPressed: e => updateFromX(e.x)
            onPositionChanged: e => {
                if (pressed)
                    updateFromX(e.x);
            }
            onWheel: e => {
                if (e.angleDelta.y > 0)
                    slRoot.wheelStep(1);
                else if (e.angleDelta.y < 0)
                    slRoot.wheelStep(-1);
            }
        }
    }
}
