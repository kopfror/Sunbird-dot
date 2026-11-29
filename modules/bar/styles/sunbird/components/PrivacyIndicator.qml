import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import qs.theme
import qs.components
import "." as Local

// Docked privacy indicator for the Sunbird top bar's right row (next to the
// keyboard layout chip). Shows an amber dot + mic icon while the microphone is
// in use, and a green dot + camera icon while the camera is in use.
// Clicking opens a compact popup listing the apps using mic / camera.
Item {
    id: root

    Local.PrivacyState {
        id: privacyState
    }

    property bool micActive: privacyState.micActive

    // Voice level 0..1 (scripts/mic-level.py), read only while the mic is in
    // use by another app; smoothed here so the glow breathes.
    property real micLevel: 0
    Behavior on micLevel { NumberAnimation { duration: 120 } }

    Process {
        running: root.micActive
        command: ["python3", "-u", Quickshell.shellDir + "/scripts/mic-level.py"]
        stdout: SplitParser {
            onRead: line => root.micLevel = Math.max(0, Math.min(1, Number(line) || 0))
        }
        onRunningChanged: if (!running) root.micLevel = 0
    }
    property bool camActive: privacyState.camActive
    property string micApp: privacyState.micApp
    property string camApp: privacyState.camApp
    property var micApps: privacyState.micApps
    property var camApps: privacyState.camApps

    property bool popupOpen: false
    readonly property bool active: micActive || camActive

    onActiveChanged: {
        if (!active)
            popupOpen = false;
    }

    implicitHeight: Tokens.bar.height - 9
    implicitWidth: active ? row.implicitWidth + 12 : 0
    visible: opacity > 0.01
    opacity: active ? 1 : 0
    clip: true

    Behavior on implicitWidth {
        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
    }
    Behavior on opacity {
        NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
    }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Theme.alpha(Theme.success, mouse.containsMouse || root.popupOpen ? 0.2 : 0.12)
        border.width: 1
        border.color: Theme.alpha(Theme.success, 0.35)
    }

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 6

        // Microphone badge: glows while you speak, dims when quiet (user).
        Row {
            visible: root.micActive
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6

                // Soft halo that swells with the voice.
                Rectangle {
                    anchors.centerIn: parent
                    width: 6 + 8 * root.micLevel
                    height: width
                    radius: width / 2
                    color: Theme.alpha(Theme.success, 0.35 * root.micLevel)
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 3
                    color: Theme.success
                    opacity: 0.45 + 0.55 * root.micLevel
                }
            }

            MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                icon: "mic"
                size: Tokens.font.size.body
                fill: 1
                color: Theme.success
                opacity: 0.5 + 0.5 * root.micLevel
            }
        }

        // Thin divider between mic and camera when both are on (user).
        Rectangle {
            visible: root.micActive && root.camActive
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 12
            color: Theme.alpha(Theme.success, 0.45)
        }

        // Camera badge (green/success)
        Row {
            visible: root.camActive
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                radius: 3
                color: Theme.success
            }

            // Video camera with soft rounded corners (user): body + lens.
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 11
                    height: 9
                    radius: 3
                    color: Theme.success
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 4
                    height: 7
                    radius: 2
                    color: Theme.success
                }
            }
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.popupOpen = !root.popupOpen
    }

    LazyLoader {
        active: root.popupOpen && root.active

        PanelWindow {
            id: popupWin

            screen: root.QsWindow.window?.screen ?? Quickshell.screens[0]
            anchors {
                top: true
                right: true
            }
            margins {
                top: Tokens.bar.height + 6
                right: {
                    const w = root.QsWindow.window;
                    if (!w)
                        return Tokens.padding.md;
                    const pt = root.mapToItem(null, root.width, 0);
                    return Math.max(Tokens.padding.md, Math.round(w.width - pt.x));
                }
            }
            implicitWidth: 240
            implicitHeight: card.implicitHeight
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "sunbird-privacy-popup"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

            HyprlandFocusGrab {
                active: root.popupOpen && root.active
                windows: [popupWin]
                onCleared: root.popupOpen = false
            }

            Item {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: root.popupOpen = false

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
                        y: -6

                        Behavior on y {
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
                        slideTx.y = 0;
                    }

                    ColumnLayout {
                        id: contentCol

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: Tokens.padding.lg
                        spacing: Tokens.spacing.md

                        // Microphone apps
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.xs
                            visible: root.micActive

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Tokens.spacing.xs

                                Rectangle {
                                    width: 7
                                    height: 7
                                    radius: 3.5
                                    color: Theme.success
                                }

                                MaterialIcon {
                                    icon: "mic"
                                    size: Tokens.font.size.body
                                    fill: 1
                                    color: Theme.success
                                }

                                StyledText {
                                    text: "Microphone"
                                    color: Theme.onSurfaceVariant
                                    font.pixelSize: Tokens.font.size.small
                                    font.weight: Font.DemiBold
                                }
                            }

                            Repeater {
                                model: root.micApps

                                StyledText {
                                    required property string modelData

                                    Layout.fillWidth: true
                                    Layout.leftMargin: 14
                                    text: modelData
                                    color: Theme.onSurface
                                    font.pixelSize: Tokens.font.size.small
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        // Camera apps
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.xs
                            visible: root.camActive

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Tokens.spacing.xs

                                Rectangle {
                                    width: 7
                                    height: 7
                                    radius: 3.5
                                    color: Theme.success
                                }

                                MaterialIcon {
                                    icon: "videocam"
                                    size: Tokens.font.size.body
                                    fill: 1
                                    color: Theme.success
                                }

                                StyledText {
                                    text: "Camera"
                                    color: Theme.onSurfaceVariant
                                    font.pixelSize: Tokens.font.size.small
                                    font.weight: Font.DemiBold
                                }
                            }

                            Repeater {
                                model: root.camApps

                                StyledText {
                                    required property string modelData

                                    Layout.fillWidth: true
                                    Layout.leftMargin: 14
                                    text: modelData
                                    color: Theme.onSurface
                                    font.pixelSize: Tokens.font.size.small
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
