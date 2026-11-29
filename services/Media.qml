pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// MPRIS players via the native Quickshell.Services.Mpris module.
//
// `player` is the one a UI should show: the user's explicit choice
// (select()) if it is still around, else the first playing player, else the
// first player. Position is a live value; while something is playing the
// service nudges it once per second so bindings on `position` update.
Singleton {
    id: root

    readonly property list<MprisPlayer> players: Mpris.players.values
    readonly property MprisPlayer player: (_selected && players.includes(_selected)) ? _selected : (players.find(p => p.isPlaying) ?? players[0] ?? null)
    readonly property bool hasPlayer: player !== null

    readonly property bool isPlaying: player?.isPlaying ?? false
    readonly property string title: player?.trackTitle ?? ""
    readonly property string artist: player?.trackArtist ?? ""
    readonly property string album: player?.trackAlbum ?? ""
    readonly property string artUrl: player?.trackArtUrl ?? ""
    readonly property string identity: player?.identity ?? ""
    readonly property string desktopEntry: player?.desktopEntry ?? ""
    // Seconds.
    readonly property real position: player?.position ?? 0
    readonly property real length: player?.lengthSupported ? player.length : 0

    readonly property bool canTogglePlaying: player?.canTogglePlaying ?? false
    readonly property bool canNext: player?.canGoNext ?? false
    readonly property bool canPrevious: player?.canGoPrevious ?? false
    readonly property bool canSeek: player?.canSeek ?? false

    property MprisPlayer _selected: null

    // Pins a specific player as the active one (null to go back to automatic).
    function select(p: MprisPlayer): void {
        _selected = p;
    }
    function togglePlaying(): void {
        if (player?.canTogglePlaying)
            player.togglePlaying();
    }
    function play(): void {
        if (player?.canPlay)
            player.play();
    }
    function pause(): void {
        if (player?.canPause)
            player.pause();
    }
    function next(): void {
        if (player?.canGoNext)
            player.next();
    }
    function previous(): void {
        if (player?.canGoPrevious)
            player.previous();
    }
    // Absolute position in seconds.
    function setPosition(sec: real): void {
        if (player?.canSeek && player.positionSupported)
            player.position = sec;
    }

    function snapshot(): var {
        return {
            players: players.map(p => p.identity),
            active: identity || null,
            playing: isPlaying,
            title: title,
            artist: artist,
            album: album,
            position: Math.round(position),
            length: Math.round(length)
        };
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.isPlaying && (root.player?.positionSupported ?? false)
        onTriggered: root.player.positionChanged()
    }
}
