pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components
import "artcolor.js" as ArtColor
import "."

Item {
    id: media

    required property var band
    readonly property bool horizontal: media.band.horizontal
    readonly property real depth: media.band.baseSize
    readonly property bool chipHovered: chipHover.hovered

    readonly property bool playing: Media.isPlaying
    readonly property string artUrl: Media.artUrl
    readonly property real art: Math.max(16, media.depth - 10)

    ColorQuantizer {
        id: quant
        source: media.artUrl
        depth: 3
        rescaleSize: 48
    }
    readonly property color accent: ArtColor.accentOf(quant.colors, Theme.primary)

    implicitWidth: media.horizontal ? row.implicitWidth + 12 : media.depth
    implicitHeight: media.horizontal ? media.depth : col.implicitHeight + 12

    Rectangle {
        id: chip
        anchors.fill: parent
        radius: media.band.radius
        color: Qt.rgba(Theme.surfaceContainer.r, Theme.surfaceContainer.g, Theme.surfaceContainer.b, media.band.frost ? 0.6 : 0.94)
        border.width: 1
        border.color: Qt.rgba(Theme.onSurface.r, Theme.onSurface.g, Theme.onSurface.b, 0.12)

        RectangularShadow {
            anchors.fill: parent
            radius: parent.radius
            blur: 12
            spread: 0
            offset: media.horizontal
                ? Qt.vector2d(0, media.band.edge === "bottom" ? -2 : 2)
                : Qt.vector2d(media.band.edge === "right" ? -2 : 2, 0)
            color: Qt.rgba(Theme.shadow.r, Theme.shadow.g, Theme.shadow.b, 0.5)
            visible: media.band.shadow && !Perf.shadowsDisabled
            z: -1
        }
    }

    component Cover: ClippingRectangle {
        radius: 5
        color: Theme.surfaceContainerHigh
        Image {
            id: cover
            anchors.fill: parent
            source: media.artUrl
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: Math.round(media.art * 2)
            sourceSize.height: Math.round(media.art * 2)
            smooth: true
            cache: true
            asynchronous: true
        }
        MaterialIcon {
            visible: cover.status !== Image.Ready
            anchors.centerIn: parent
            size: Math.round(parent.width * 0.5)
            icon: "music_note"
            color: Theme.onSurfaceVariant
        }
    }

    component TBtn: Item {
        id: tb
        property string glyph: ""
        property bool accentFill: false
        signal act()
        width: 22
        height: 22
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: tb.accentFill ? media.accent
                : (tbHover.hovered ? Qt.rgba(Theme.onSurface.r, Theme.onSurface.g, Theme.onSurface.b, 0.1) : "transparent")
        }
        MaterialIcon {
            anchors.centerIn: parent
            size: tb.accentFill ? 14 : 13
            icon: tb.glyph
            color: tb.accentFill ? (Theme.isDark ? "#000000" : "#ffffff") : Theme.onSurface
        }
        HoverHandler { id: tbHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onSingleTapped: tb.act() }
    }

    // ── Horizontal Band ──────────────────────────────────────────────────────
    Row {
        id: row
        visible: media.horizontal
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: 6
        spacing: 6

        Cover {
            anchors.verticalCenter: parent.verticalCenter
            width: media.art
            height: media.art
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: 118
            spacing: 0
            Text {
                width: parent.width
                text: Media.title || "Unknown title"
                color: Theme.onSurface
                font.family: Tokens.font.family.sans
                font.pixelSize: 11
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                visible: text.length > 0
                text: Media.artist || ""
                color: Theme.onSurfaceVariant
                font.family: Tokens.font.family.sans
                font.pixelSize: 9
                elide: Text.ElideRight
            }
        }

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            TBtn {
                glyph: media.playing ? "pause" : "play_arrow"
                accentFill: true
                onAct: Media.togglePlaying()
            }
            TBtn {
                glyph: "skip_next"
                onAct: Media.next()
            }
        }
    }

    // ── Vertical Band ────────────────────────────────────────────────────────
    Column {
        id: col
        visible: !media.horizontal
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 6
        spacing: 6

        Cover {
            anchors.horizontalCenter: parent.horizontalCenter
            width: media.art
            height: media.art
        }

        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 2
            TBtn {
                glyph: media.playing ? "pause" : "play_arrow"
                accentFill: true
                onAct: Media.togglePlaying()
            }
            TBtn {
                glyph: "skip_next"
                onAct: Media.next()
            }
        }
    }

    HoverHandler { id: chipHover }
}
