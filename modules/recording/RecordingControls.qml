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

        function region(geom: string): void {      // before started: the area, for the corners around it
            Recording.region = geom;
        }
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

    // Corners around the recorded area while it records, a little outside it so they are not in the video
    Variants {
        model: Quickshell.screens

        LazyLoader {
            id: frameLoader
            required property var modelData
            readonly property var box: {
                const m = /^(-?\d+),(-?\d+) (\d+)x(\d+)$/.exec((Recording.region || "").trim());
                return m ? { x: +m[1] - modelData.x, y: +m[2] - modelData.y, w: +m[3], h: +m[4] } : null;
            }
            readonly property bool onThisScreen: !!box && box.x < modelData.width && box.y < modelData.height
                && box.x + box.w > 0 && box.y + box.h > 0
            active: Recording.active && onThisScreen

            PanelWindow {
                screen: frameLoader.modelData
                WlrLayershell.namespace: "sunbird-recording-frame"
                WlrLayershell.layer: WlrLayer.Overlay
                exclusionMode: ExclusionMode.Ignore
                color: "transparent"
                anchors { top: true; bottom: true; left: true; right: true }
                mask: Region {}                // clicks go through

                // Drawn like the screenshot selection (frame, eight grips, a label above), all just outside the
                // recorded area so none of it ends up in the video
                Item {
                    id: frame
                    readonly property var b: frameLoader.box
                    readonly property int gap: 2
                    readonly property int dot: 9
                    readonly property color tint: Recording.paused ? Theme.outline : "#ff4d4d"
                    x: b.x - gap
                    y: b.y - gap
                    width: b.w + 2 * gap
                    height: b.h + 2 * gap

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -1.5
                        color: "transparent"
                        border.color: frame.tint
                        border.width: 1.5
                    }

                    Repeater {
                        model: ["tl", "t", "tr", "r", "br", "b", "bl", "l"]

                        Rectangle {
                            required property string modelData
                            readonly property real fx: modelData.indexOf("l") >= 0 ? 0 : modelData.indexOf("r") >= 0 ? 1 : 0.5
                            readonly property real fy: modelData.indexOf("t") >= 0 ? 0 : modelData.indexOf("b") >= 0 ? 1 : 0.5
                            // pushed outward so the grip never covers the recorded pixels
                            x: fx * frame.width - frame.dot / 2 + (fx === 0 ? -frame.dot / 2 : fx === 1 ? frame.dot / 2 : 0)
                            y: fy * frame.height - frame.dot / 2 + (fy === 0 ? -frame.dot / 2 : fy === 1 ? frame.dot / 2 : 0)
                            width: frame.dot
                            height: frame.dot
                            radius: 2
                            color: Theme.surface
                            border.color: frame.tint
                            border.width: 1.5
                        }
                    }

                    Text {
                        text: (Recording.paused ? "\u275a\u275a " : "\u25cf REC ") + Recording.clockText
                            + "   " + frameLoader.box.w + "\u00d7" + frameLoader.box.h
                        color: frame.tint
                        font.family: "JetBrains Mono"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        x: 0
                        y: frameLoader.box.y > 30 ? -height - frame.dot - 4 : frame.height + frame.dot + 4
                    }
                }
            }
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
