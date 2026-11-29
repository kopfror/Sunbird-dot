pragma Singleton

import QtQuick
import Quickshell
import qs.services as QsServices

Singleton {
    id: root

    readonly property var sink: QsServices.Audio.sink
    readonly property var source: QsServices.Audio.source
    readonly property real volume: QsServices.Audio.volume
    readonly property bool muted: QsServices.Audio.muted
    readonly property var outputs: QsServices.Audio.sinks
    readonly property var inputs: QsServices.Audio.sources
    readonly property var streams: QsServices.Audio.streams
    readonly property var captureStreams: []

    function alive(node) {
        return node !== null && node !== undefined && (node.ready ?? true);
    }

    function nodeIcon(node) {
        if (!node) return "speaker";
        if (node.isSink) return "speaker";
        return "mic";
    }

    function nodeLabel(node) {
        if (!node) return "";
        return node.description || node.nickname || node.name || "";
    }

    function streamIcon(stream) {
        return "";
    }

    function streamName(stream) {
        if (!stream) return "Application";
        return stream.description || stream.nickname || stream.name || "Application";
    }

    function setOutput(node) {}
    function setInput(node) {}
}
