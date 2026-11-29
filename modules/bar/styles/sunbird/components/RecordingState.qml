import QtQuick

// Shared screen-recording state for the Sunbird live clock island.
// Updated by RecordingControls (modules/recording/RecordingControls.qml) when
// ryoshot reports recording start/stop over IPC.
Item {
    id: root

    visible: false
    width: 0
    height: 0

    property bool active: false
    property bool withAudio: false
    property string file: ""
    property real startedAt: 0
    property int elapsed: 0

    readonly property string clockText: {
        const s = Math.max(0, elapsed);
        const m = Math.floor(s / 60);
        const r = s % 60;
        return (m < 10 ? "0" : "") + m + ":" + (r < 10 ? "0" : "") + r;
    }

    function start(filePath: string, audioOn: bool): void {
        file = filePath;
        withAudio = audioOn;
        startedAt = Date.now();
        elapsed = 0;
        active = true;
    }

    function stop(): void {
        active = false;
    }

    // Ticks only while recording is active.
    Timer {
        running: root.active
        interval: 1000
        repeat: true
        onTriggered: root.elapsed = Math.floor((Date.now() - root.startedAt) / 1000)
    }
}
