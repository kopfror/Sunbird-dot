pragma Singleton

import QtQuick
import Quickshell
import qs.services as QsServices

Singleton {
    id: root

    readonly property bool present: QsServices.Media.hasPlayer
    readonly property bool playing: QsServices.Media.isPlaying
    readonly property string title: QsServices.Media.title
    readonly property string artist: QsServices.Media.artist
    readonly property string album: QsServices.Media.album
    readonly property string coverUrl: QsServices.Media.artUrl
    readonly property string artUrl: QsServices.Media.artUrl
    readonly property real position: QsServices.Media.position
    readonly property real length: QsServices.Media.length
    readonly property bool canTogglePlaying: QsServices.Media.canTogglePlaying
    readonly property bool canNext: QsServices.Media.canNext
    readonly property bool canPrevious: QsServices.Media.canPrevious
    readonly property var player: QsServices.Media.player
    readonly property var players: QsServices.Media.players

    function toggle() {
        QsServices.Media.togglePlaying();
    }
    function togglePlaying() {
        QsServices.Media.togglePlaying();
    }
    function next() {
        if (player && player.canGoNext) player.next();
    }
    function previous() {
        if (player && player.canGoPrevious) player.previous();
    }
}
