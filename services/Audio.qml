pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import Quickshell.Io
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
    // Microphones: the real ones, and EasyEffects' cleaned-up one ("Easy Effects Source") in front of them
    // (EasyEffects' source is a virtual node, not in `sources`: looked for among all nodes)
    readonly property PwNode cleanSource: _byName(Pipewire.nodes.values, "easyeffects_source")
    readonly property list<PwNode> mics: sources.filter(n => n.name !== "easyeffects_source")
    readonly property bool cleanMicOn: source !== null && cleanSource !== null && source === cleanSource
    // The real microphone in use: the default one, or the one behind the clean one (as chosen in Settings)
    readonly property PwNode mic: cleanMicOn
        ? (_byName(mics, Config.services.micName) ?? (mics.length ? mics[0] : null))
        : source
    readonly property real micVolume: mic?.audio?.volume ?? 0
    readonly property bool micMuted: mic?.audio?.muted ?? false

    // (a plain loop: list<PwNode> properties have no .find)
    function _byName(list: var, name: string): var {
        for (let i = 0; i < list.length; i++)
            if (list[i] && list[i].name === name)
                return list[i];
        return null;
    }

    // Picks the real microphone. With the clean one on, EasyEffects follows the default input, so the real one is
    // made default for a moment, then the clean one again (EasyEffects never takes its own source as input).
    function setMic(node: PwNode): void {
        if (!node)
            return;
        Config.set("services.micName", node.name);
        Pipewire.preferredDefaultAudioSource = node;
        if (Config.services.cleanMic && cleanSource)
            backToClean.restart();
    }
    function setCleanMic(on: bool): void {
        Config.set("services.cleanMic", on);
        eeBypass.command = ["easyeffects", "-b", on ? "2" : "1"];
        eeBypass.running = true;
        if (on && cleanSource)
            Pipewire.preferredDefaultAudioSource = cleanSource;
        else if (!on && mic)
            Pipewire.preferredDefaultAudioSource = mic;
    }
    Timer {
        id: backToClean
        interval: 700
        onTriggered: if (root.cleanSource) Pipewire.preferredDefaultAudioSource = root.cleanSource
    }
    Process {
        id: eeBypass
    }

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
        objects: [root.sink, root.source, root.mic, ...root.streams]
    }
}
