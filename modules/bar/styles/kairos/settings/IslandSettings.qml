pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.services
import "../IslandMetrics.js" as M

// Kairos settings: holds geometry, feature toggles and scales.
// Persisted to ~/.config/sunbird/kairos.json.
Scope {
    id: s

    readonly property string configPath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/sunbird/kairos.json"

    FileView {
        id: fileView
        path: s.configPath
        watchChanges: true
        atomicWrites: true
        printErrors: false

        onFileChanged: fileView.reload()

        JsonAdapter {
            id: adapter
            property real scale: 1.0
            property real topGap: M.topGap
            property bool clock12h: !Time.use24h
            property bool clockSeconds: false
            property bool dateWheel: true
            property bool music: true
            property bool tray: true
            property real musicPeek: M.musicPeekHeight
            property bool showLocation: true
        }
    }

    property alias scale: adapter.scale
    property alias topGap: adapter.topGap
    property alias clock12h: adapter.clock12h
    property alias clockSeconds: adapter.clockSeconds
    property alias dateWheel: adapter.dateWheel
    property alias music: adapter.music
    property alias tray: adapter.tray
    property alias musicPeek: adapter.musicPeek
    property alias showLocation: adapter.showLocation

    readonly property real restHeight: M.restHeight * s.scale
    readonly property real restFontSize: M.restFontSize * s.scale
    readonly property real restPadX: M.restPadX * s.scale
    readonly property real hoverWidth: M.hoverWidth * s.scale
    readonly property real hoverHeight: (s.dateWheel ? M.hoverHeight : M.hoverHeight * 0.7) * s.scale
    readonly property real hoverRadius: M.hoverRadius * s.scale
    readonly property real hoverFontSize: M.hoverFontSize * s.scale
    readonly property real hoverClockCentreY: M.hoverClockCentreY * s.scale
    readonly property real wheelTop: M.wheelTop * s.scale
    readonly property real wheelHeight: M.wheelHeight * s.scale

    function save(): void {
        fileView.writeAdapter();
    }

    function defaults() {
        return {
            scale: 1.0,
            topGap: M.topGap,
            clockSeconds: false,
            dateWheel: true,
            music: true,
            tray: true,
            musicPeek: M.musicPeekHeight,
            showLocation: true
        };
    }

    function set(key, value) {
        if (key === "scale") s.scale = Math.max(0.8, Math.min(1.3, value));
        else if (key === "topGap") s.topGap = Math.max(0, Math.min(24, value));
        else if (key === "clock12h") s.clock12h = !!value;
        else if (key === "clockSeconds") s.clockSeconds = !!value;
        else if (key === "dateWheel") s.dateWheel = !!value;
        else if (key === "music") s.music = !!value;
        else if (key === "tray") s.tray = !!value;
        else if (key === "musicPeek") s.musicPeek = Math.max(70, Math.min(140, value));
        else if (key === "showLocation") s.showLocation = !!value;
        save();
    }

    function reset() {
        const d = defaults();
        for (const k in d) {
            set(k, d[k]);
        }
        save();
    }
}
