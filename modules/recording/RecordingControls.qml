import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.services
import qs.components

// On-screen controls while a screen recording runs (ryoshot > Record):
// a red dot, the elapsed time, a microphone mute button and a stop button.
// ryoshot reports start and end over IPC:
//   qs -c sunbird ipc call recording started <file> <audio 0|1>
//   qs -c sunbird ipc call recording stopped <file>
Scope {
    id: root

    readonly property bool active: Recording.active
    readonly property bool paused: Recording.paused
    readonly property bool withAudio: Recording.withAudio
    readonly property string file: Recording.file
    readonly property real startedAt: Recording.startedAt
    readonly property int elapsed: Recording.elapsed

    function stop(): void {
        Recording.stop();
    }

    IpcHandler {
        target: "recording"

        function started(file: string, audio: string): void {
            Recording.start(file, audio === "1");
        }
        function stopped(file: string): void {
            Recording.markStopped(file);
        }
        function stop(): void {
            Recording.stop();
        }
    }

    // With the Sunbird L bar the controls live in the top bar (RecordingBar);
    // the floating pill at the bottom is only for the other bar styles.
    LazyLoader {
        active: Recording.active && (Config.bar.style || "sunbird") !== "sunbird"

        PanelWindow {
            id: win

            screen: Quickshell.screens.find(s => s.name === (Hypr.focusedMonitor?.name ?? "")) ?? Quickshell.screens[0]
            WlrLayershell.namespace: "sunbird-recording"
            WlrLayershell.layer: WlrLayer.Overlay
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"

            anchors.bottom: true
            margins.bottom: 18
            implicitWidth: pill.width
            implicitHeight: pill.height

            Rectangle {
                id: pill
                width: row.implicitWidth + 16
                height: 40
                radius: height / 2
                color: Theme.alpha(Theme.surfaceContainer, 0.96)
                border.width: 1
                border.color: Theme.alpha(Theme.outlineVariant, 0.6)

                Row {
                    id: row
                    anchors.centerIn: parent
                    spacing: 6

                    // Recording dot + time
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        leftPadding: 6
                        rightPadding: 4

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 10
                            height: 10
                            radius: 5
                            color: Recording.paused ? Theme.warning : "#e5484d"
                            SequentialAnimation on opacity {
                                running: Recording.active && !Recording.paused
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.35; duration: 700 }
                                NumberAnimation { to: 1; duration: 700 }
                            }
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Recording.clockText
                            color: Recording.paused ? Theme.onSurfaceVariant : Theme.onSurface
                            font.features: ({ "tnum": 1 })
                        }
                    }

                    // Microphone mute (the default input)
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 30
                        height: 30
                        radius: 15
                        color: micArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.12) : "transparent"
                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: Recording.micMuted ? "mic_off" : "mic"
                            size: 18
                            color: Recording.micMuted ? Theme.error : Theme.onSurface
                        }
                        MouseArea {
                            id: micArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Recording.toggleMic()
                        }
                    }

                    // Stop
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 30
                        height: 30
                        radius: 15
                        color: stopArea.containsMouse ? "#e5484d" : Theme.alpha("#e5484d", 0.85)
                        Rectangle {
                            anchors.centerIn: parent
                            width: 10
                            height: 10
                            radius: 2
                            color: "white"
                        }
                        MouseArea {
                            id: stopArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Recording.stop()
                        }
                    }
                }
            }
        }
    }
}
