import QtQuick
import qs.theme
import qs.services
import qs.components

// Screen-recording indicator & controls in a red-tinted capsule, on the right
// of the Sunbird top bar left of the keyboard layout. Hidden when not recording.
Item {
    id: root

    visible: Recording.active
    implicitHeight: Tokens.bar.height - 9
    implicitWidth: Recording.active ? row.implicitWidth + 20 : 0

    // Capsule in the error (red) tint, same shape as the clock (user).
    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Theme.alpha(Theme.error, 0.10)
        border.width: 1
        border.color: Theme.alpha(Theme.error, 0.30)
    }

    Row {
        id: row

        anchors.verticalCenter: parent.verticalCenter
        x: 10
        spacing: 8

        // Pulsing red dot (amber when paused) + mm:ss timer.
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 7
                height: 7
                radius: 3.5
                color: Recording.paused ? Theme.warning : Theme.error
                opacity: 1

                SequentialAnimation on opacity {
                    running: Recording.active && !Recording.paused
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.35; duration: 700; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0; duration: 700; easing.type: Easing.InOutSine }
                }
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: Recording.clockText
                color: Recording.paused ? Theme.onSurfaceVariant : Theme.onSurface
                font.pixelSize: Tokens.font.size.small
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                elide: Text.ElideNone
            }
        }

        // Controls: pause/resume, stop, mic mute/unmute.
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            // Pause / Resume
            Item {
                width: 22
                height: 22
                anchors.verticalCenter: parent.verticalCenter

                MaterialIcon {
                    anchors.centerIn: parent
                    icon: Recording.paused ? "play_arrow" : "pause"
                    size: Tokens.font.size.large
                    color: pauseMouse.containsMouse ? Theme.primary : Theme.onSurfaceVariant

                    Behavior on color { ColorAnimation { duration: 160 } }
                }

                MouseArea {
                    id: pauseMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Recording.togglePause()
                }
            }

            // Stop
            Item {
                width: 22
                height: 22
                anchors.verticalCenter: parent.verticalCenter

                MaterialIcon {
                    anchors.centerIn: parent
                    icon: "stop"
                    size: Tokens.font.size.large
                    fill: 1
                    color: stopMouse.containsMouse ? Theme.error : Theme.onSurfaceVariant

                    Behavior on color { ColorAnimation { duration: 160 } }
                }

                MouseArea {
                    id: stopMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Recording.stop()
                }
            }

            // Mic mute / unmute
            Item {
                width: 22
                height: 22
                anchors.verticalCenter: parent.verticalCenter

                MaterialIcon {
                    anchors.centerIn: parent
                    icon: Recording.micMuted ? "mic_off" : "mic"
                    size: Tokens.font.size.large
                    color: Recording.micMuted
                         ? Theme.error
                         : (micMouse.containsMouse ? Theme.primary : Theme.onSurfaceVariant)

                    Behavior on color { ColorAnimation { duration: 160 } }
                }

                MouseArea {
                    id: micMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Recording.toggleMic()
                }
            }
        }
    }
}
