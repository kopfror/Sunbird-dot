pragma Singleton

import QtQuick
import Quickshell
import qs.services

// Shared screen-recording state and controls (used by RecordingControls,
// RecordingBar, and the Sunbird live clock island).
Singleton {
    id: root

    property bool active: false
    property bool paused: false
    property bool withAudio: false
    property string file: ""
    property string region: ""          // what is recorded, "x,y wxh" in screen points (corners drawn around it)
    property real startedAt: 0
    property int elapsed: 0

    property real _pauseStartedAt: 0
    property real _pausedOffsetMs: 0

    readonly property bool micMuted: Audio.sourceMuted

    readonly property string clockText: {
        const s = Math.max(0, elapsed);
        const m = Math.floor(s / 60);
        const r = s % 60;
        return (m < 10 ? "0" : "") + m + ":" + (r < 10 ? "0" : "") + r;
    }

    function start(filePath: string, audioOn: bool): void {
        file = filePath || "";
        withAudio = audioOn;
        startedAt = Date.now();
        _pauseStartedAt = 0;
        _pausedOffsetMs = 0;
        elapsed = 0;
        paused = false;
        active = true;
    }

    // Called when the external recorder (wf-recorder) stops or reports stopped.
    function markStopped(filePath: string): void {
        region = "";
        if (filePath && filePath.length > 0)
            file = filePath;
        paused = false;
        active = false;
    }

    function stop(): void {
        if (paused)
            Quickshell.execDetached(["pkill", "-CONT", "-x", "wf-recorder"]);
        Quickshell.execDetached(["pkill", "-INT", "-x", "wf-recorder"]);
    }

    function pause(): void {
        if (!active || paused)
            return;
        _pauseStartedAt = Date.now();
        paused = true;
        Quickshell.execDetached(["pkill", "-STOP", "-x", "wf-recorder"]);
    }

    function resume(): void {
        if (!active || !paused)
            return;
        if (_pauseStartedAt > 0)
            _pausedOffsetMs += Date.now() - _pauseStartedAt;
        _pauseStartedAt = 0;
        paused = false;
        Quickshell.execDetached(["pkill", "-CONT", "-x", "wf-recorder"]);
    }

    function togglePause(): void {
        if (paused)
            resume();
        else
            pause();
    }

    function toggleMic(): void {
        Audio.toggleSourceMute();
    }

    // Ticks only while recording is active and not paused.
    Timer {
        running: root.active && !root.paused
        interval: 1000
        repeat: true
        onTriggered: root.elapsed = Math.max(0, Math.floor((Date.now() - root.startedAt - root._pausedOffsetMs) / 1000))
    }
}
