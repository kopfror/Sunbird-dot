// Kairos: the island bar style. The clock is the centre island -- it rests as a
// small pill on the screen's centre line and expands there, symmetric, into the
// clock over the rolling date wheel. The music island is a bubble to its left
// that peeks open to the transport on hover and opens into the full now-playing
// panel on a click; the expanding clock pushes the bubble aside, and moving the
// pointer off the open panel closes it.

import QtQuick
import QtQuick.Effects
import qs.theme
import qs.services
import "../barkit" as Pill
import "../settings" as S
import "../quicksettings" as Q
import "../IslandMetrics.js" as Island
import ".." as Kairos
import "." as C

Item {
    id: island

    property bool suspended: false
    property bool quickOpen: false
    property real quickProgress: island.quickOpen ? 1 : 0
    readonly property real quickWidth: 472
    readonly property real quickHeight: 500
    Behavior on quickProgress {
        enabled: !Kairos.Motion.reduce
        NumberAnimation { duration: Kairos.Motion.morph; easing.type: Kairos.Motion.easeStandard }
    }

    signal settingsToggled()
    signal quickSettingsToggled()
    signal quickCloseRequested()

    S.IslandSettings { id: cfg }

    readonly property var player: Media.player
    readonly property bool hasTrack: Media.hasPlayer
    readonly property real topGap: cfg.topGap
    readonly property real restHeight: cfg.restHeight
    readonly property real restFontSize: cfg.restFontSize
    readonly property real band: topGap + restHeight
    readonly property real reach: topGap
        + Math.max(cfg.hoverHeight + island.trayMaxExtra, Island.musicHeight, island.quickHeight)
        + Island.shadowBleed

    // ── the music island ─────────────────────────────────────────────────────
    property bool pinnedFull: false
    onHasTrackChanged: if (!island.hasTrack) island.pinnedFull = false
    readonly property bool musicScrubbing: music.scrubbing
    onMusicHoveredChanged: if (!island.musicHovered && !island.musicScrubbing) island.pinnedFull = false
    onMusicScrubbingChanged: if (!island.musicScrubbing && !island.musicHovered) island.pinnedFull = false

    function toggleFull() { island.pinnedFull = !island.pinnedFull; }

    readonly property bool full: island.pinnedFull && !island.suspended
    property real fullProgress: island.full ? 1 : 0
    property real peekProgress:
        (island.musicHovered && island.hasTrack && !island.full && !island.suspended) ? 1 : 0
    property real trackPresence: (island.hasTrack && cfg.music) ? 1 : 0

    Behavior on fullProgress {
        enabled: !Kairos.Motion.reduce
        NumberAnimation { duration: Kairos.Motion.morph; easing.type: Kairos.Motion.easeStandard }
    }
    Behavior on peekProgress {
        enabled: !Kairos.Motion.reduce
        NumberAnimation { duration: Kairos.Motion.morph; easing.type: Kairos.Motion.easeStandard }
    }
    Behavior on trackPresence {
        enabled: !Kairos.Motion.reduce
        NumberAnimation { duration: Kairos.Motion.fast; easing.type: Kairos.Motion.easeStandard }
    }

    // ── the clock island ─────────────────────────────────────────────────────
    property real clockProgress: ((island.clockHovered || island.quickOpen) && !island.suspended) ? 1 : 0
    Behavior on clockProgress {
        enabled: !Kairos.Motion.reduce && !island.suspended
        NumberAnimation { duration: Kairos.Motion.morph; easing.type: Kairos.Motion.easeStandard }
    }
    onQuickOpenChanged: {
        island.quickArmed = false;
        if (island.quickOpen) {
            armTimer.restart();
            Qt.callLater(function () { clockPill.forceActiveFocus(); });
        }
    }
    property bool quickArmed: false
    Timer {
        id: armTimer
        interval: 500
        onTriggered: island.quickArmed = true
    }
    onClockHoveredChanged: if (!island.clockHovered && island.quickOpen && island.quickArmed) island.quickCloseRequested();

    property bool musicHovered: false
    property bool clockHovered: false
    Timer {
        id: clockGrace
        interval: 320
        onTriggered: island.clockHovered = false
    }
    Timer {
        id: musicGrace
        interval: 320
        onTriggered: island.musicHovered = false
    }

    // ── geometry ─────────────────────────────────────────────────────────────
    readonly property real restWidth: Math.round(metrics.implicitWidth + 2 * cfg.restPadX)
    readonly property real hoverWidth: Math.round(island.restWidth
        + (cfg.hoverWidth - island.restWidth) * island.clockProgress)
    readonly property bool trayHostActive: island.clockHovered && !island.suspended && !island.quickOpen
    property real trayExtra: trayFlyout.extraHeight
    Behavior on trayExtra {
        enabled: !Kairos.Motion.reduce
        NumberAnimation { duration: Kairos.Motion.fast; easing.type: Kairos.Motion.easeStandard }
    }
    readonly property real trayMaxExtra: trayFlyout.maxExtra
    readonly property real hoverHeight: Math.round(island.restHeight
        + (cfg.hoverHeight + island.trayExtra - island.restHeight) * island.clockProgress)
    readonly property real baseRadius: cfg.restHeight / 2
        + (cfg.hoverRadius - cfg.restHeight / 2) * island.clockProgress
    readonly property real clockWidth: Math.round(island.hoverWidth
        + (island.quickWidth - island.hoverWidth) * island.quickProgress)
    readonly property real clockHeight: Math.round(island.hoverHeight
        + (island.quickHeight - island.hoverHeight) * island.quickProgress)
    readonly property real clockRadius: island.baseRadius
        + (40 - island.baseRadius) * island.quickProgress

    readonly property real musicExtent: (music.width + Island.bubbleGap) * island.trackPresence
    readonly property real clockGrowMax: (Math.max(cfg.hoverWidth, island.quickWidth) - island.restWidth) / 2
    readonly property real clockRestLeft: Math.max(island.clockGrowMax, island.musicExtent)
    readonly property real clockRestCentre: island.clockRestLeft + island.restWidth / 2

    width: Math.round(island.clockRestCentre + island.clockWidth / 2)
    height: Math.round(Math.max(island.hasTrack ? music.height : 0, island.clockHeight))

    readonly property color fill: Theme.shadow
    readonly property color ink: Theme.isDark ? "#ffffff" : Theme.onSurface

    C.MusicSurface {
        id: music
        x: island.clockRestCentre - island.clockWidth / 2 - Island.bubbleGap - width
        z: 0
        player: island.player
        peek: island.peekProgress
        peekHeight: cfg.musicPeek
        full: island.fullProgress
        ink: island.ink
        accent: Theme.primary
        opacity: island.trackPresence * (island.quickOpen ? 0 : 1)
        onActivated: island.toggleFull()

        HoverHandler {
            id: musicHover
            onHoveredChanged: {
                if (hovered) {
                    musicGrace.stop();
                    island.musicHovered = true;
                } else {
                    musicGrace.restart();
                }
            }
        }
    }

    Rectangle {
        id: clockPill
        x: island.clockRestCentre - island.clockWidth / 2
        y: 0
        z: 2
        width: island.clockWidth
        height: island.clockHeight
        radius: island.clockRadius
        color: island.fill
        border.width: 1
        border.color: Qt.rgba(island.ink.r, island.ink.g, island.ink.b, 0.16)
        clip: true

        HoverHandler {
            id: clockHover
            onHoveredChanged: {
                if (hovered) {
                    clockGrace.stop();
                    island.clockHovered = true;
                } else {
                    clockGrace.restart();
                }
            }
        }

        focus: island.quickOpen
        Keys.onPressed: function (e) {
            if (!island.quickOpen) return;
            if (e.key !== Qt.Key_Escape) return;
            if (pane.page !== "home") pane.back();
            else island.quickCloseRequested();
            e.accepted = true;
        }

        C.Clock { id: clock }

        Text {
            id: metrics
            visible: false
            text: clock.time
            font.family: Tokens.font.family.mono
            font.pixelSize: cfg.restFontSize
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(cfg.restHeight / 2
                + (cfg.hoverClockCentreY - cfg.restHeight / 2) * island.clockProgress
                - height / 2)
            text: clock.time
            color: island.ink
            font.family: Tokens.font.family.mono
            font.pixelSize: Math.round(cfg.restFontSize
                + (cfg.hoverFontSize - cfg.restFontSize) * island.clockProgress)
            font.letterSpacing: 0.5 + 0.5 * island.clockProgress
            opacity: 1 - island.quickProgress
        }

        C.DateWheel {
            id: wheel
            visible: cfg.dateWheel && island.clockProgress > 0.01
            anchors.horizontalCenter: parent.horizontalCenter
            y: cfg.wheelTop
            width: parent.width
            height: cfg.wheelHeight
            ink: island.ink
            accent: Theme.primary
            locale: Qt.locale()
            reveal: Math.max(0, Math.min(1, (island.clockProgress - 0.3) / 0.55))
            opacity: wheel.reveal * (1 - island.quickProgress)
        }

        Q.QuickSettingsPane {
            id: pane
            anchors.fill: parent
            anchors.topMargin: 50
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.bottomMargin: 16
            visible: island.quickProgress > 0.01
            opacity: Math.max(0, Math.min(1, (island.quickProgress - 0.35) / 0.5))
            enabled: island.quickProgress > 0.95
            host: island
        }

        C.TrayFlyout {
            id: trayFlyout
            anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
            width: parent.width
            ink: island.ink
            accent: Theme.primary
            hostActive: island.trayHostActive
            visible: cfg.tray && island.clockProgress > 0.5 && !island.quickOpen
            opacity: Math.max(0, Math.min(1, (island.clockProgress - 0.5) / 0.4))
            enabled: island.clockProgress > 0.95
        }

        Item {
            id: quickButton
            anchors.top: parent.top
            anchors.right: settingsButton.left
            anchors.rightMargin: 6
            anchors.topMargin: 8
            width: 32
            height: 32
            visible: island.clockProgress > 0.01
            opacity: Math.max(0, Math.min(1, (island.clockProgress - 0.35) / 0.4))

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Qt.rgba(island.ink.r, island.ink.g, island.ink.b,
                    quickHover.hovered ? 0.14 : 0)
                Behavior on color {
                    enabled: !Kairos.Motion.reduce
                    ColorAnimation { duration: Kairos.Motion.fast; easing.type: Kairos.Motion.easeStandard }
                }
            }

            Pill.MaterialIcon {
                anchors.centerIn: parent
                text: "tune"
                color: island.ink
                opacity: 0.75
                font.pixelSize: 18
            }

            HoverHandler { id: quickHover }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: island.quickSettingsToggled()
            }
        }

        C.BatteryIndicator {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.topMargin: 12
            anchors.leftMargin: 18
            ink: island.ink
            reveal: Math.max(0, Math.min(1, (island.clockProgress - 0.35) / 0.4))
        }

        Item {
            id: settingsButton
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 8
            anchors.rightMargin: 10
            width: 32
            height: 32
            visible: island.clockProgress > 0.01
            opacity: Math.max(0, Math.min(1, (island.clockProgress - 0.35) / 0.4))

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Qt.rgba(island.ink.r, island.ink.g, island.ink.b,
                    settingsHover.hovered ? 0.14 : 0)
                Behavior on color {
                    enabled: !Kairos.Motion.reduce
                    ColorAnimation { duration: Kairos.Motion.fast; easing.type: Kairos.Motion.easeStandard }
                }
            }

            Pill.MaterialIcon {
                anchors.centerIn: parent
                text: "settings"
                color: island.ink
                opacity: 0.75
                font.pixelSize: 18
            }

            HoverHandler { id: settingsHover }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: island.settingsToggled()
            }
        }
    }

    Rectangle {
        id: lowBatteryRing
        anchors.fill: clockPill
        anchors.margins: -5
        radius: clockPill.radius + 5
        color: "transparent"
        border.width: 2
        border.color: Theme.error
        visible: Battery.present && Battery.low
        opacity: 1
        z: 1

        SequentialAnimation on opacity {
            running: lowBatteryRing.visible && !Kairos.Motion.reduce
            loops: Animation.Infinite
            PauseAnimation { duration: 4200 }
            NumberAnimation { from: 1; to: 0.35; duration: 500; easing.type: Easing.InOutSine }
            NumberAnimation { from: 0.35; to: 1; duration: 500; easing.type: Easing.InOutSine }
        }
    }

    RectangularShadow {
        anchors.fill: music
        radius: music.radius
        blur: 30
        spread: 2
        offset: Qt.vector2d(0, 6)
        color: Qt.rgba(0, 0, 0, 0.6)
        opacity: island.trackPresence * (island.quickOpen ? 0 : 1)
        z: -1
    }
    RectangularShadow {
        anchors.fill: clockPill
        radius: clockPill.radius
        blur: 24
        spread: 2
        offset: Qt.vector2d(0, 4)
        color: Qt.rgba(0, 0, 0, 0.6)
        z: 1
    }
}
