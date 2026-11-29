pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.services as SunbirdServices

Singleton {
    id: root

    readonly property bool ready: SunbirdServices.Audio.ready
    readonly property var sink: SunbirdServices.Audio.sink
    readonly property var source: SunbirdServices.Audio.source
    readonly property real volume: SunbirdServices.Audio.volume
    readonly property bool muted: SunbirdServices.Audio.muted
    readonly property string sinkName: SunbirdServices.Audio.sinkName
    readonly property real sourceVolume: SunbirdServices.Audio.sourceVolume
    readonly property bool sourceMuted: SunbirdServices.Audio.sourceMuted
    readonly property string sourceName: SunbirdServices.Audio.sourceName
    readonly property var sinks: SunbirdServices.Audio.sinks
    readonly property var sources: SunbirdServices.Audio.sources
    readonly property var streams: SunbirdServices.Audio.streams
    readonly property var outputs: SunbirdServices.Audio.sinks
    readonly property var inputs: SunbirdServices.Audio.sources

    function setVolume(v) { SunbirdServices.Audio.setVolume(v); }
    function changeVolume(d) { SunbirdServices.Audio.changeVolume(d); }
    function setMuted(m) { SunbirdServices.Audio.setMuted(m); }
    function toggleMute() { SunbirdServices.Audio.toggleMute(); }
    function setOutput(node) { SunbirdServices.Audio.setDefaultSink(node); }
    function setInput(node) { SunbirdServices.Audio.setDefaultSource(node); }

    function alive(node) { return node && node.ready; }
    function nodeLabel(node) {
        if (!node) return "";
        return node.description || node.nickname || node.name || "";
    }
    function nodeIcon(node) {
        if (!node) return "speaker";
        let desc = (node.description || node.name || "").toLowerCase();
        if (desc.includes("headphone") || desc.includes("headset")) return "headphones";
        if (desc.includes("hdmi") || desc.includes("displayport")) return "tv";
        return "speaker";
    }
}
