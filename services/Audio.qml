pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.config

// PipeWire default sink/source and application streams (native module).
//
// Volumes are linear 0..1 (1.0 = 100 %). Setters clamp to
// [0, Config.services.audioMaxVolume].
Singleton {
    id: root

    readonly property bool ready: Pipewire.ready

    // Default output / input nodes (PwNode) or null.
    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource

    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property bool muted: sink?.audio?.muted ?? false
    readonly property string sinkName: sink?.description || sink?.nickname || sink?.name || ""

    readonly property real sourceVolume: source?.audio?.volume ?? 0
    readonly property bool sourceMuted: source?.audio?.muted ?? false
    readonly property string sourceName: source?.description || source?.nickname || source?.name || ""

    readonly property real maxVolume: Config.services.audioMaxVolume
    readonly property real step: Config.services.audioStep

    // All non-stream audio sinks / sources (for device pickers).
    readonly property list<PwNode> sinks: Pipewire.nodes.values.filter(n => n.audio && n.isSink && !n.isStream)
    readonly property list<PwNode> sources: Pipewire.nodes.values.filter(n => n.audio && !n.isSink && !n.isStream)
    // Application playback streams (e.g. a browser tab playing sound).
    readonly property list<PwNode> streams: Pipewire.nodes.values.filter(n => n.audio && n.isStream && n.isSink)

    function setVolume(v: real): void {
        if (sink?.ready && sink.audio)
            sink.audio.volume = _clamp(v);
    }
    function changeVolume(delta: real): void {
        setVolume(volume + delta);
    }
    function setMuted(m: bool): void {
        if (sink?.ready && sink.audio)
            sink.audio.muted = m;
    }
    function toggleMute(): void {
        setMuted(!muted);
    }

    function setSourceVolume(v: real): void {
        if (source?.ready && source.audio)
            source.audio.volume = _clamp(v);
    }
    function setSourceMuted(m: bool): void {
        if (source?.ready && source.audio)
            source.audio.muted = m;
    }
    function toggleSourceMute(): void {
        setSourceMuted(!sourceMuted);
    }

    // Per-node helpers, e.g. for stream sliders.
    function setNodeVolume(node: PwNode, v: real): void {
        if (node?.ready && node.audio)
            node.audio.volume = _clamp(v);
    }
    function setNodeMuted(node: PwNode, m: bool): void {
        if (node?.ready && node.audio)
            node.audio.muted = m;
    }

    function setDefaultSink(node: PwNode): void {
        Pipewire.preferredDefaultAudioSink = node;
    }
    function setDefaultSource(node: PwNode): void {
        Pipewire.preferredDefaultAudioSource = node;
    }

    function snapshot(): var {
        return {
            ready: ready,
            sink: sinkName,
            volume: Math.round(volume * 100) / 100,
            muted: muted,
            source: sourceName,
            sourceVolume: Math.round(sourceVolume * 100) / 100,
            sourceMuted: sourceMuted,
            sinks: sinks.length,
            sources: sources.length,
            streams: streams.map(s => s.properties["application.name"] || s.description || s.name)
        };
    }

    function _clamp(v: real): real {
        return Math.max(0, Math.min(maxVolume, v));
    }

    // Binding a node is required before its audio properties become valid.
    PwObjectTracker {
        objects: [root.sink, root.source, ...root.streams]
    }
}
