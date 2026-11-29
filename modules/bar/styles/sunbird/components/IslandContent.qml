import QtQuick
import qs.theme
import qs.components
import "." as Local

// Expanded event content inside the live clock island, with per-event
// micro-animations. All animations stop when `shown` is false.
Item {
    id: root

    required property string kind
    required property var payload
    required property int seq
    required property bool shown

    implicitWidth: activeRow ? Math.min(420, activeRow.implicitWidth) : 0
    implicitHeight: 22

    readonly property Item activeRow: kind === "volume" || kind === "brightness" ? levelRow
                                   : kind === "notification" ? notifRow
                                   : kind === "media" ? mediaRow
                                   : kind === "charger" ? chargerRow
                                   : kind === "recording" ? recRow
                                   : kind === "privacy" ? privacyRow
                                   : null

    onSeqChanged: _playMicro()
    onPayloadChanged: {
        if (shown && (kind === "volume" || kind === "brightness"))
            _updateLevelTarget();
    }
    onShownChanged: {
        if (shown)
            _playMicro();
    }

    function _updateLevelTarget(): void {
        const target = Math.max(0, Math.min(1, payload.value ?? 0));
        levelFill.targetRatio = (kind === "volume" && payload.muted) ? 0 : target;
    }

    function _playMicro(): void {
        if (kind === "volume" || kind === "brightness") {
            _updateLevelTarget();
        } else if (kind === "notification") {
            notifSlideAnim.restart();
        } else if (kind === "charger") {
            boltPopAnim.restart();
        }
    }

    // 1. Volume / Brightness: icon + filling level bar + percent
    Row {
        id: levelRow

        visible: root.kind === "volume" || root.kind === "brightness"
        anchors.centerIn: parent
        spacing: 8

        readonly property real val: Math.max(0, Math.min(1, root.payload.value ?? 0))
        readonly property bool isMuted: root.kind === "volume" && (root.payload.muted ?? false)

        MaterialIcon {
            anchors.verticalCenter: parent.verticalCenter
            size: Tokens.font.size.large
            fill: 1
            color: levelRow.isMuted ? Theme.error : Theme.primary
            icon: {
                if (root.kind === "brightness")
                    return levelRow.val < 0.33 ? "brightness_low" : levelRow.val < 0.66 ? "brightness_medium" : "brightness_high";
                if (levelRow.isMuted || levelRow.val <= 0)
                    return "volume_off";
                return levelRow.val < 0.33 ? "volume_down" : "volume_up";
            }
        }

        Rectangle {
            id: levelTrack

            anchors.verticalCenter: parent.verticalCenter
            width: 112
            height: 6
            radius: 3
            color: Theme.alpha(Theme.onSurface, 0.16)
            clip: true

            Rectangle {
                id: levelFill

                property real targetRatio: 0

                height: parent.height
                radius: parent.radius
                width: root.shown ? parent.width * targetRatio : 0
                color: levelRow.isMuted ? Theme.error : Theme.primary

                Behavior on width {
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }
            }
        }

        TextMetrics {
            id: pctMetrics
            font: pctText.font
            text: "100%"
        }

        TextMetrics {
            id: mutedMetrics
            font: pctText.font
            text: "Muted"
        }

        StyledText {
            id: pctText

            anchors.verticalCenter: parent.verticalCenter
            width: Math.ceil(Math.max(pctMetrics.advanceWidth, mutedMetrics.advanceWidth))
            horizontalAlignment: Text.AlignRight
            text: levelRow.isMuted ? "Muted" : Math.round(levelRow.val * 100) + "%"
            color: levelRow.isMuted ? Theme.error : Theme.onSurface
            font.pixelSize: Tokens.font.size.small
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            elide: Text.ElideNone
        }
    }

    // 2. Notification: app icon/name slides in from right + summary text (elided max ~360 px)
    Row {
        id: notifRow

        visible: root.kind === "notification"
        anchors.centerIn: parent
        spacing: 8

        Row {
            id: notifBadge

            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            opacity: 1

            transform: Translate { id: notifSlide; x: 0 }

            Local.AppIcon {
                anchors.verticalCenter: parent.verticalCenter
                iconName: root.payload.appIcon || (root.payload.appName ?? "").toLowerCase()
                size: 16
                fallbackGlyph: "notifications"
                fallbackColour: Theme.primary
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: root.payload.appName ?? ""
                color: Theme.primary
                font.pixelSize: Tokens.font.size.small
                font.weight: Font.DemiBold
                elide: Text.ElideNone
            }
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, Math.max(120, 360 - notifBadge.width - notifRow.spacing))
            text: root.payload.summary ?? ""
            color: Theme.onSurface
            font.pixelSize: Tokens.font.size.small
            font.weight: Font.Medium
            elide: Text.ElideRight
        }

        ParallelAnimation {
            id: notifSlideAnim

            NumberAnimation { target: notifSlide; property: "x"; from: 14; to: 0; duration: 220; easing.type: Easing.OutCubic }
            NumberAnimation { target: notifBadge; property: "opacity"; from: 0; to: 1; duration: 180; easing.type: Easing.OutCubic }
        }
    }

    // 3. Media: animated equalizer bars + title
    Row {
        id: mediaRow

        visible: root.kind === "media"
        anchors.centerIn: parent
        spacing: 8

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            height: 14

            Repeater {
                model: [
                    { minH: 4, maxH: 13, dur: 380 },
                    { minH: 5, maxH: 14, dur: 290 },
                    { minH: 3, maxH: 11, dur: 430 },
                    { minH: 5, maxH: 13, dur: 340 }
                ]

                Rectangle {
                    required property var modelData
                    anchors.bottom: parent.bottom
                    width: 2.5
                    height: modelData.maxH
                    radius: 1.25
                    color: Theme.primary

                    SequentialAnimation on height {
                        running: root.shown && root.kind === "media"
                        loops: Animation.Infinite
                        NumberAnimation { to: modelData.minH; duration: modelData.dur; easing.type: Easing.InOutSine }
                        NumberAnimation { to: modelData.maxH; duration: modelData.dur; easing.type: Easing.InOutSine }
                    }
                }
            }
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 350)
            text: (root.payload.title ?? "") + (root.payload.artist ? " · " + root.payload.artist : "")
            color: Theme.onSurface
            font.pixelSize: Tokens.font.size.small
            font.weight: Font.Medium
            elide: Text.ElideRight
        }
    }

    // 4. Charger: bolt icon pops (scale 0.6 -> 1.1 -> 1) + percent
    Row {
        id: chargerRow

        visible: root.kind === "charger"
        anchors.centerIn: parent
        spacing: 7

        readonly property bool isCharging: root.payload.charging ?? false

        MaterialIcon {
            id: boltIcon

            anchors.verticalCenter: parent.verticalCenter
            icon: chargerRow.isCharging ? "bolt" : "power_off"
            size: Tokens.font.size.large
            fill: 1
            color: chargerRow.isCharging ? Theme.success : Theme.onSurfaceVariant

            SequentialAnimation {
                id: boltPopAnim

                NumberAnimation { target: boltIcon; property: "scale"; from: 0.6; to: 1.1; duration: 150; easing.type: Easing.OutCubic }
                NumberAnimation { target: boltIcon; property: "scale"; from: 1.1; to: 1.0; duration: 130; easing.type: Easing.OutCubic }
            }
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: (chargerRow.isCharging ? "Charging · " : "Unplugged · ") + (root.payload.percent ?? 0) + "%"
            color: Theme.onSurface
            font.pixelSize: Tokens.font.size.small
            font.weight: Font.DemiBold
            font.features: ({ "tnum": 1 })
            elide: Text.ElideNone
        }
    }

    // 5. Screen recording: pulsing red dot + "Recording started" or "Recording saved"
    Row {
        id: recRow

        visible: root.kind === "recording"
        anchors.centerIn: parent
        spacing: 8

        readonly property bool isSaved: (root.payload.state ?? "") === "saved"

        Rectangle {
            visible: !recRow.isSaved
            anchors.verticalCenter: parent.verticalCenter
            width: 8
            height: 8
            radius: 4
            color: Theme.error

            SequentialAnimation on opacity {
                running: root.shown && root.kind === "recording" && !recRow.isSaved
                loops: Animation.Infinite
                NumberAnimation { to: 0.35; duration: 650; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1.0; duration: 650; easing.type: Easing.InOutSine }
            }
        }

        MaterialIcon {
            visible: recRow.isSaved
            anchors.verticalCenter: parent.verticalCenter
            icon: "check_circle"
            size: Tokens.font.size.large
            fill: 1
            color: Theme.success
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: recRow.isSaved ? "Recording saved" : "Recording started"
            color: Theme.onSurface
            font.pixelSize: Tokens.font.size.small
            font.weight: Font.DemiBold
            elide: Text.ElideNone
        }
    }

    // 6. Privacy (mic / camera): dot + icon + "Microphone in use · <app>"
    Row {
        id: privacyRow

        visible: root.kind === "privacy"
        anchors.centerIn: parent
        spacing: 7

        readonly property bool isCam: root.payload.privacyKind === "cam"
        readonly property color accent: Theme.success

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 7
            height: 7
            radius: 3.5
            color: privacyRow.accent

            SequentialAnimation on opacity {
                running: root.shown && root.kind === "privacy"
                loops: Animation.Infinite
                NumberAnimation { to: 0.4; duration: 600; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1.0; duration: 600; easing.type: Easing.InOutSine }
            }
        }

        MaterialIcon {
            anchors.verticalCenter: parent.verticalCenter
            icon: privacyRow.isCam ? "videocam" : "mic"
            size: Tokens.font.size.body
            fill: 1
            color: privacyRow.accent
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 340)
            text: (privacyRow.isCam ? "Camera in use · " : "Microphone in use · ") + (root.payload.app ?? "App")
            color: Theme.onSurface
            font.pixelSize: Tokens.font.size.small
            font.weight: Font.Medium
            elide: Text.ElideRight
        }
    }
}
