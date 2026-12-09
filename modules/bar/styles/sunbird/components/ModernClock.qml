import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.config
import qs.theme
import qs.services
import qs.components
import "." as Local

// Sunbird top-bar clock & live island.
// Idle look:
//   - soft capsule in Theme.primary tint with a thin glowing edge
//   - minute ring (or pulsing red dot + timer while screen-recording)
//   - rolling digits HH:MM (:SS when Show seconds is on), softly blinking colon, letter-spaced AM/PM
//   - tiny 3-bar equalizer next to the time while media plays
//   - hover: capsule widens and date slides in; click: dashboard
// Active event:
//   - capsule expands smoothly, clock slides/fades out, event fades up in,
//     holds ~2 s, then reverses and rolls the clock digits back in.
Item {
    id: root

    // Emitted when a privacy event finishes holding so Style.qml can glide a dot
    // across topBar into PrivacyIndicator.
    signal privacyGlideRequested(string privacyKind, color accentColor)

    readonly property bool h12: !Time.use24h
    // Qt's "h" is only 12-hour when "AP" is in the same format string.
    readonly property string hh: Time.use24h ? Qt.formatDateTime(Time.date, "HH")
                                             : Qt.formatDateTime(Time.date, "h AP").split(" ")[0]
    readonly property string mm: Qt.formatDateTime(Time.date, "mm")
    // Settings > Date & time > Show seconds (Time ticks every second while it is on).
    readonly property bool showSeconds: Time.showSeconds
    readonly property string ss: Qt.formatDateTime(Time.date, "ss")
    readonly property string ap: Qt.formatDateTime(Time.date, "AP")
    readonly property bool hovered: mouse.containsMouse && !events.active

    readonly property int pad: 10
    readonly property int capsuleH: Tokens.bar.height - 9
    readonly property int expandedH: Math.min(Tokens.bar.height - 4, capsuleH + 4)

    property int _rollNonce: 0

    implicitHeight: Tokens.bar.height
    implicitWidth: capsule.width

    Local.PrivacyState {
        id: privacyState
    }

    Local.IslandEvents {
        id: events

        privacy: privacyState

        onActiveChanged: {
            if (!active)
                root._rollNonce += 1;
        }
        onPrivacyGliding: function(pk, acc) {
            localGlideDot.color = acc;
            localGlideAnim.restart();
            root.privacyGlideRequested(pk, acc);
        }
    }

    // Ticks every second only for the ring and the colon (cheap).
    SystemClock {
        id: secClock

        precision: SystemClock.Seconds
    }

    Rectangle {
        id: capsule

        anchors.centerIn: parent
        height: events.active ? root.expandedH : root.capsuleH
        width: events.active
               ? Math.min(440, Math.max(content.implicitWidth, islandContent.implicitWidth) + root.pad * 2)
               : content.implicitWidth + root.pad * 2
        radius: height / 2
        color: Theme.alpha(Theme.primary, events.active ? 0.14 : (root.hovered ? 0.16 : 0.09))
        border.width: 1
        border.color: Theme.alpha(
            events.active && events.kind === "recording" ? ((events.payload.state ?? "") === "saved" ? Theme.success : Theme.error)
          : events.active && events.kind === "privacy" ? (events.payload.accent ?? Theme.warning)
          : Theme.primary,
            events.active ? 0.42 : (root.hovered ? 0.45 : 0.22)
        )
        clip: true

        Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutBack; easing.overshoot: 0.85 } }
        Behavior on height { NumberAnimation { duration: 280; easing.type: Easing.OutBack; easing.overshoot: 1.0 } }
        Behavior on color { ColorAnimation { duration: 160 } }
        Behavior on border.color { ColorAnimation { duration: 160 } }

        // ---- Idle clock content ----
        Row {
            id: content

            anchors.verticalCenter: parent.verticalCenter
            x: root.pad
            spacing: 8
            opacity: events.active ? 0 : 1
            visible: opacity > 0.01

            transform: Translate {
                y: events.active ? -6 : 0
                Behavior on y { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            }

            Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

            // Minute ring (idle).
            Item {
                id: ring

                anchors.verticalCenter: parent.verticalCenter
                width: 13
                height: 13

                readonly property real progress: secClock.seconds / 60

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        strokeWidth: 1.6
                        strokeColor: Theme.alpha(Theme.primary, 0.25)
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        PathAngleArc { centerX: 6.5; centerY: 6.5; radiusX: 5.5; radiusY: 5.5; startAngle: 0; sweepAngle: 360 }
                    }
                    ShapePath {
                        strokeWidth: 1.6
                        strokeColor: Theme.primary
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        PathAngleArc {
                            centerX: 6.5; centerY: 6.5; radiusX: 5.5; radiusY: 5.5
                            startAngle: -90
                            sweepAngle: Math.max(1, 360 * ring.progress)
                        }
                    }
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 3.5
                    height: 3.5
                    radius: width / 2
                    color: Theme.primary
                    opacity: secClock.seconds % 2 === 0 ? 1 : 0.35

                    Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.InOutSine } }
                }
            }

            // HH:MM with rolling digits.
            Row {
                id: digits

                anchors.verticalCenter: parent.verticalCenter
                spacing: 0

                Repeater {
                    model: root.hh.length

                    RollingDigit {
                        required property int index

                        ch: root.hh.charAt(index)
                        rollNonce: root._rollNonce
                    }
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -1
                    leftPadding: 1
                    rightPadding: 1
                    text: ":"
                    color: Theme.primary
                    font.pixelSize: Tokens.font.size.body + 1
                    font.weight: Font.Bold
                    opacity: secClock.seconds % 2 === 0 ? 1 : 0.4

                    Behavior on opacity { NumberAnimation { duration: 450; easing.type: Easing.InOutSine } }
                }

                Repeater {
                    model: root.mm.length

                    RollingDigit {
                        required property int index

                        ch: root.mm.charAt(index)
                        rollNonce: root._rollNonce
                    }
                }

                // :SS when Show seconds is on (steady colon, the first one blinks).
                StyledText {
                    visible: root.showSeconds
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: -1
                    leftPadding: 1
                    rightPadding: 1
                    text: ":"
                    color: Theme.primary
                    font.pixelSize: Tokens.font.size.body + 1
                    font.weight: Font.Bold
                }

                Repeater {
                    model: root.showSeconds ? root.ss.length : 0

                    RollingDigit {
                        required property int index

                        ch: root.ss.charAt(index)
                        rollNonce: root._rollNonce
                    }
                }
            }

            StyledText {
                visible: root.h12
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 1
                text: root.ap.toLowerCase()
                color: Theme.alpha(Theme.onSurface, 0.6)
                font.pixelSize: Tokens.font.size.tiny
                font.weight: Font.DemiBold
                font.letterSpacing: 1
                elide: Text.ElideNone
            }

            // Tiny 3-bar equalizer while media keeps playing and island is idle.
            Row {
                id: idleMediaEq

                visible: Media.isPlaying
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1.5
                height: 11

                Repeater {
                    model: [
                        { minH: 3, maxH: 10, dur: 400 },
                        { minH: 4, maxH: 11, dur: 310 },
                        { minH: 3, maxH: 9, dur: 460 }
                    ]

                    Rectangle {
                        required property var modelData
                        anchors.bottom: parent.bottom
                        width: 2
                        height: modelData.maxH
                        radius: 1
                        color: Theme.primary

                        SequentialAnimation on height {
                            running: Media.isPlaying && !events.active
                            loops: Animation.Infinite
                            NumberAnimation { to: modelData.minH; duration: modelData.dur; easing.type: Easing.InOutSine }
                            NumberAnimation { to: modelData.maxH; duration: modelData.dur; easing.type: Easing.InOutSine }
                        }
                    }
                }
            }

            // Date: slides in on hover.
            Item {
                id: dateBox

                anchors.verticalCenter: parent.verticalCenter
                width: root.hovered && Config.bar.showDate ? dateText.implicitWidth + 10 : 0
                height: dateText.implicitHeight
                clip: true

                Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 0
                    width: 1
                    height: 12
                    color: Theme.alpha(Theme.primary, 0.4)
                }

                StyledText {
                    id: dateText

                    anchors.verticalCenter: parent.verticalCenter
                    x: 10
                    text: Qt.formatDateTime(Time.date, "ddd d MMM")
                    color: Theme.onSurfaceVariant
                    font.pixelSize: Tokens.font.size.small
                    font.weight: Font.Medium
                    opacity: root.hovered ? 1 : 0
                    elide: Text.ElideNone

                    Behavior on opacity { NumberAnimation { duration: 200 } }
                }
            }
        }

        // ---- Expanded island event content ----
        Local.IslandContent {
            id: islandContent

            anchors.centerIn: parent
            kind: events.kind
            payload: events.payload
            seq: events.seq
            shown: events.active
            opacity: events.active ? 1 : 0
            visible: opacity > 0.01

            transform: Translate {
                y: events.active ? 0 : 6
                Behavior on y { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            }

            Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }
    }

    // Local exit-glide dot when a privacy event collapses back to clock.
    Rectangle {
        id: localGlideDot

        visible: localGlideAnim.running
        y: (root.height - height) / 2
        width: 7
        height: 7
        radius: 3.5
        color: Theme.warning

        ParallelAnimation {
            id: localGlideAnim

            NumberAnimation {
                target: localGlideDot
                property: "x"
                from: capsule.x + capsule.width - 8
                to: capsule.x + capsule.width + 64
                duration: 280
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: localGlideDot
                property: "opacity"
                from: 1
                to: 0
                duration: 280
                easing.type: Easing.OutCubic
            }
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: capsule
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "dashboard", "toggle"])
    }

    // One digit that rolls up when it changes or when the island collapses.
    component RollingDigit: Item {
        id: d

        property string ch: "0"
        property int rollNonce: 0
        property string _shown: ch
        property string _old: ch

        width: metrics.advanceWidth
        height: Tokens.bar.height - 12
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        clip: true

        TextMetrics {
            id: metrics

            font: cur.font
            text: "0"
        }

        onChChanged: {
            if (ch === _shown)
                return;
            _old = _shown;
            _shown = ch;
            roll.restart();
        }

        onRollNonceChanged: {
            if (rollNonce > 0) {
                _old = _shown;
                roll.restart();
            }
        }

        StyledText {
            id: old

            anchors.horizontalCenter: parent.horizontalCenter
            y: (d.height - height) / 2
            text: d._old
            color: Theme.onSurface
            font.pixelSize: Tokens.font.size.body + 1
            font.weight: Font.Bold
            font.features: ({ "tnum": 1 })
            opacity: 0
            elide: Text.ElideNone
        }

        StyledText {
            id: cur

            anchors.horizontalCenter: parent.horizontalCenter
            y: (d.height - height) / 2
            text: d._shown
            color: Theme.onSurface
            font.pixelSize: Tokens.font.size.body + 1
            font.weight: Font.Bold
            font.features: ({ "tnum": 1 })
            elide: Text.ElideNone
        }

        ParallelAnimation {
            id: roll

            NumberAnimation { target: old; property: "y"; from: (d.height - old.height) / 2; to: -old.height; duration: 380; easing.type: Easing.OutCubic }
            NumberAnimation { target: old; property: "opacity"; from: 1; to: 0; duration: 300 }
            NumberAnimation { target: cur; property: "y"; from: d.height; to: (d.height - cur.height) / 2; duration: 380; easing.type: Easing.OutCubic }
            NumberAnimation { target: cur; property: "opacity"; from: 0; to: 1; duration: 300 }
        }
    }
}
