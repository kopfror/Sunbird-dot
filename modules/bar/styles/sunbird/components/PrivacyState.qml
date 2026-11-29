import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

// Reactive PipeWire privacy monitor (no polling timers).
// Detects active microphone capture streams and active camera/video sources.
Item {
    id: root

    visible: false
    width: 0
    height: 0

    readonly property var _links: Pipewire.ready ? Pipewire.links.values : []
    readonly property var _nodes: Pipewire.ready ? Pipewire.nodes.values : []

    // Capture streams: audio stream nodes that are not playback sinks.
    readonly property var _micStreamNodes: {
        const out = [];
        for (let i = 0; i < _nodes.length; i++) {
            const n = _nodes[i];
            if (n && n.audio && n.isStream && !n.isSink)
                out.push(n);
        }
        return out;
    }

    // Links from a non-stream audio source to a capture stream.
    readonly property var _micLinkTargets: {
        const out = [];
        for (let i = 0; i < _links.length; i++) {
            const l = _links[i];
            if (l && l.source && l.target && !l.source.isStream && !l.source.isSink && l.source.audio && l.target.isStream)
                out.push(l.target);
        }
        return out;
    }

    // Non-audio nodes (video). Tracked below so their `properties` load:
    // without binding, media.class is empty and the camera was never seen.
    readonly property var _nonAudioNodes: _nodes.filter(n => n && !n.audio)

    // Video/camera nodes or active video capture links.
    readonly property var _videoNodes: {
        const out = [];
        for (let i = 0; i < _nonAudioNodes.length; i++) {
            const n = _nonAudioNodes[i];
            const props = n.properties ?? {};
            const mc = String(props["media.class"] ?? "");
            if (mc.indexOf("Video/Source") !== -1 || mc.indexOf("Stream/Input/Video") !== -1)
                out.push(n);
        }
        return out;
    }

    readonly property var _activeMicNodes: {
        const candidates = _micLinkTargets.length > 0 ? _micLinkTargets : _micStreamNodes;
        const out = [];
        for (let i = 0; i < candidates.length; i++) {
            const n = candidates[i];
            if (!n)
                continue;
            const props = n.properties ?? {};
            const app = String(props["application.name"] ?? "");
            const name = String(props["node.name"] ?? n.name ?? "");
            // Ignore shell-internal peak monitors if any.
            // Ignore the shell itself and its own voice-level reader.
            if (app === "Quickshell" || name.indexOf("quickshell") !== -1 || app === "Sunbird mic level" || name === "sunbird-mic-level")
                continue;
            out.push(n);
        }
        return out;
    }

    readonly property var _activeCamNodes: {
        const out = [];
        // Prefer active Stream/Input/Video nodes, or linked Video/Source nodes.
        for (let i = 0; i < _links.length; i++) {
            const l = _links[i];
            if (!l || !l.source || !l.target)
                continue;
            const sProps = l.source.properties ?? {};
            const mc = String(sProps["media.class"] ?? "");
            if (mc.indexOf("Video/Source") !== -1)
                out.push(l.target);
        }
        if (out.length > 0)
            return out;
        for (let i = 0; i < _videoNodes.length; i++) {
            const n = _videoNodes[i];
            const props = n.properties ?? {};
            const mc = String(props["media.class"] ?? "");
            if (mc.indexOf("Stream/Input/Video") !== -1)
                out.push(n);
        }
        return out;
    }

    readonly property var micApps: _collectApps(_activeMicNodes)
    readonly property bool micActive: _activeMicNodes.length > 0
    readonly property string micApp: micApps.length > 0 ? micApps[0] : ""

    readonly property var camApps: _collectApps(_activeCamNodes)
    readonly property bool camActive: _activeCamNodes.length > 0
    readonly property string camApp: camApps.length > 0 ? camApps[0] : ""

    function _firstNonEmpty(arr: var): string {
        for (let i = 0; i < arr.length; i++) {
            const v = arr[i];
            if (v !== undefined && v !== null) {
                const s = String(v).trim();
                if (s.length > 0)
                    return s;
            }
        }
        return "";
    }

    function _appName(node: var): string {
        if (!node)
            return "App";
        const props = node.properties ?? {};
        const name = _firstNonEmpty([
            props["application.name"],
            props["application.process.binary"],
            props["node.name"],
            node.description,
            node.nickname,
            node.name
        ]);
        return name.length > 0 ? name : "App";
    }

    function _collectApps(nodes: var): var {
        const seen = ({});
        const out = [];
        for (let i = 0; i < nodes.length; i++) {
            const name = _appName(nodes[i]);
            if (!seen[name]) {
                seen[name] = true;
                out.push(name);
            }
        }
        return out;
    }

    // Bind tracked nodes so `properties` and metadata stay valid.
    PwObjectTracker {
        objects: [...root._micStreamNodes, ...root._micLinkTargets, ...root._nonAudioNodes]
    }
}
