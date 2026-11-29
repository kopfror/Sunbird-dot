pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.SystemTray
import qs.config as SunbirdConfig
import qs.theme as SunbirdTheme
import qs.services as SunbirdServices
import qs.components as SunbirdComponents

// Sumi Bar Style — "The built-in left rail: paper, ink, and a vertical working edge."
// Ported from Ryoku's Frame rail into Sunbird's bar contract.
Scope {
    id: root

    required property ShellScreen screen

    readonly property color colPaper: "#131312"
    readonly property color colPaperLift: "#1c1c1a"
    readonly property color colInk: "#eeeeee"
    readonly property color colSumi: "#a6a69c"
    readonly property color colSumiMuted: "#6e6e66"
    readonly property color colSeal: "#c83737"
    readonly property color colBorder: "#2a2a27"
    readonly property real railWidth: 48

    // 1. Left reservation window: keeps 48 px free on the left for client windows.
    PanelWindow {
        id: leftReserveZone

        screen: root.screen
        anchors {
            top: true
            bottom: true
            left: true
        }
        implicitWidth: root.railWidth
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: root.railWidth
        mask: Region {}
        color: "transparent"

        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "sunbird-bar-left-reserve"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    }

    // 2. Left vertical rail window: paper surface, ink glyphs, vertical spine.
    PanelWindow {
        id: barWindow

        screen: root.screen
        anchors {
            top: true
            bottom: true
            left: true
        }
        implicitWidth: root.railWidth
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"

        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "sunbird-bar"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        // Background paper slab with vertical ink spine border.
        Rectangle {
            id: bgPaper
            anchors.fill: parent
            color: root.colPaper

            // 1px right border (vertical spine)
            Rectangle {
                anchors {
                    top: parent.top
                    bottom: parent.bottom
                    right: parent.right
                }
                width: 1
                color: root.colBorder
            }
        }

        // Main vertical column containing top, center, and bottom sections.
        Item {
            anchors.fill: parent

            // --- TOP SECTION: Launcher & Workspaces ---
            Column {
                id: topSection
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    topMargin: 8
                }
                spacing: 8

                // Sunbird / Launcher logo button
                Rectangle {
                    id: launcherBtn
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 36
                    height: 36
                    radius: 8
                    color: launcherHover.hovered ? root.colPaperLift : "transparent"

                    Behavior on color { ColorAnimation { duration: 150 } }

                    HoverHandler { id: launcherHover }

                    SunbirdComponents.SunbirdLogo {
                        anchors.centerIn: parent
                        size: 22
                        color: launcherHover.hovered ? root.colSeal : root.colSumi
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "launcher", "toggle"]);
                        }
                    }
                }

                // Workspace pills (1..10)
                Column {
                    id: wsColumn
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 4

                    readonly property var wsList: {
                        var raw = SunbirdServices.Hypr.workspaces || [];
                        var list = [];
                        for (var i = 0; i < raw.length; i++) {
                            var w = raw[i];
                            if (w && w.id > 0) list.push(w);
                        }
                        if (list.length === 0) list.push({ id: 1, name: "1" });
                        return list;
                    }

                    Repeater {
                        model: wsColumn.wsList

                        delegate: Rectangle {
                            id: wsPill
                            required property var modelData

                            readonly property bool isFocused: modelData.id === (SunbirdServices.Hypr.focusedWorkspaceId ?? 1)
                            readonly property bool isHovered: wsHover.hovered

                            anchors.horizontalCenter: parent.horizontalCenter
                            width: isFocused ? 32 : (isHovered ? 28 : 24)
                            height: isFocused ? 22 : 14
                            radius: 4

                            color: isFocused ? root.colSeal : (isHovered ? root.colPaperLift : "transparent")
                            border.color: isFocused ? root.colSeal : (isHovered ? root.colSumi : root.colBorder)
                            border.width: isFocused ? 0 : 1

                            Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                            Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                            Behavior on color { ColorAnimation { duration: 150 } }

                            HoverHandler { id: wsHover }

                            Text {
                                anchors.centerIn: parent
                                text: String(wsPill.modelData.name || wsPill.modelData.id)
                                color: wsPill.isFocused ? "#ffffff" : (wsPill.isHovered ? root.colInk : root.colSumiMuted)
                                font.pixelSize: wsPill.isFocused ? 11 : 9
                                font.weight: wsPill.isFocused ? Font.Bold : Font.Normal
                                font.family: "Monospace"
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: SunbirdServices.Hypr.focusWorkspace(wsPill.modelData.id)
                            }
                        }
                    }

                    // Mouse wheel over workspace strip switches workspace
                    WheelHandler {
                        orientation: Qt.Vertical
                        onWheel: event => {
                            if (event.angleDelta.y > 0) {
                                SunbirdServices.Hypr.focusWorkspace("e-1");
                            } else if (event.angleDelta.y < 0) {
                                SunbirdServices.Hypr.focusWorkspace("e+1");
                            }
                        }
                    }
                }
            }

            // --- CENTER SECTION: Media Player ---
            Column {
                id: centerSection
                anchors.centerIn: parent
                spacing: 6
                visible: SunbirdServices.Media.hasPlayer

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 32
                    height: 32
                    radius: 16
                    color: mediaHover.hovered ? root.colPaperLift : "transparent"
                    border.color: root.colBorder
                    border.width: 1

                    HoverHandler { id: mediaHover }

                    SunbirdComponents.MaterialIcon {
                        anchors.centerIn: parent
                        icon: SunbirdServices.Media.isPlaying ? "pause" : "music_note"
                        size: 16
                        color: SunbirdServices.Media.isPlaying ? root.colSeal : root.colSumi
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: SunbirdServices.Media.togglePlaying()
                    }
                }
            }

            // --- BOTTOM SECTION: Tray, Indicators, Clock, Power ---
            Column {
                id: bottomSection
                anchors {
                    bottom: parent.bottom
                    left: parent.left
                    right: parent.right
                    bottomMargin: 10
                }
                spacing: 8

                // System Tray Icons
                Column {
                    id: trayCol
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 4
                    visible: SunbirdServices.Tray.count > 0

                    Repeater {
                        model: SunbirdServices.Tray.list

                        delegate: Item {
                            id: trayDelegate
                            required property SystemTrayItem modelData

                            width: 28
                            height: 28
                            anchors.horizontalCenter: parent.horizontalCenter

                            Image {
                                // Decode at about the shown size, not the full image (memory).
                                sourceSize.width: Math.max(64, Math.ceil(width * 2))
                                sourceSize.height: Math.max(64, Math.ceil(height * 2))
                                anchors.centerIn: parent
                                width: 16
                                height: 16
                                source: trayDelegate.modelData?.icon ?? ""
                                fillMode: Image.PreserveAspectFit
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton && trayDelegate.modelData?.hasMenu) {
                                        trayDelegate.modelData.secondaryActivate();
                                    } else {
                                        trayDelegate.modelData.activate();
                                    }
                                }
                            }
                        }
                    }
                }

                // Divider line
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 24
                    height: 1
                    color: root.colBorder
                }

                // System Indicators (Audio, Network, Battery)
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6

                    // Audio Volume
                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 24
                        height: 24

                        SunbirdComponents.MaterialIcon {
                            anchors.centerIn: parent
                            icon: SunbirdServices.Audio.muted ? "volume_off" : (SunbirdServices.Audio.volume > 0.5 ? "volume_up" : "volume_down")
                            size: 15
                            color: SunbirdServices.Audio.muted ? root.colSeal : root.colSumi
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: SunbirdServices.Audio.toggleMute()
                        }

                        WheelHandler {
                            orientation: Qt.Vertical
                            onWheel: event => {
                                SunbirdServices.Audio.changeVolume(event.angleDelta.y > 0 ? 0.05 : -0.05);
                            }
                        }
                    }

                    // Network (Wi-Fi / Ethernet)
                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 24
                        height: 24

                        SunbirdComponents.MaterialIcon {
                            anchors.centerIn: parent
                            icon: SunbirdServices.Network.type === "wifi"
                                ? (SunbirdServices.Network.connected ? "wifi" : "wifi_off")
                                : (SunbirdServices.Network.connected ? "lan" : "link_off")
                            size: 15
                            color: SunbirdServices.Network.connected ? root.colSumi : root.colSumiMuted
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "settings", "openPage", "Network"])
                        }
                    }

                    // Battery (if present)
                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 24
                        height: 24
                        visible: SunbirdServices.Battery.present

                        SunbirdComponents.MaterialIcon {
                            anchors.centerIn: parent
                            icon: SunbirdServices.Battery.charging
                                ? "battery_charging_full"
                                : (SunbirdServices.Battery.percent <= 20 ? "battery_alert" : "battery_full")
                            size: 15
                            color: SunbirdServices.Battery.percent <= 20 ? root.colSeal : root.colSumi
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "settings", "openPage", "Power"])
                        }
                    }
                }

                // Divider line
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 24
                    height: 1
                    color: root.colBorder
                }

                // Stacked Clock (RailClock style: HH on top, mm on bottom, day label)
                Item {
                    id: clockWidget
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 36
                    height: 48

                    SystemClock {
                        id: sysClock
                        precision: SystemClock.Minutes
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "settings", "openPage", "DateTime"])
                    }

                    Column {
                        anchors.centerIn: parent
                        spacing: 1

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDateTime(sysClock.date, SunbirdConfig.Config.general.clock24h ? "HH" : "hh")
                            color: root.colInk
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            font.family: "Monospace"
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDateTime(sysClock.date, "mm")
                            color: root.colSumi
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            font.family: "Monospace"
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDateTime(sysClock.date, "ddd").toUpperCase().slice(0, 3)
                            color: root.colSumiMuted
                            font.pixelSize: 8
                            font.weight: Font.Normal
                            font.letterSpacing: 0.5
                            font.family: "Monospace"
                        }
                    }
                }

                // Power button
                Rectangle {
                    id: powerBtn
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 32
                    height: 32
                    radius: 8
                    color: powerHover.hovered ? root.colPaperLift : "transparent"

                    Behavior on color { ColorAnimation { duration: 150 } }

                    HoverHandler { id: powerHover }

                    SunbirdComponents.MaterialIcon {
                        anchors.centerIn: parent
                        icon: "power_settings_new"
                        size: 16
                        color: powerHover.hovered ? root.colSeal : root.colSumiMuted
                        Behavior on color { ColorAnimation { duration: 150 } }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "session", "toggle"]);
                        }
                    }
                }
            }
        }
    }
}
