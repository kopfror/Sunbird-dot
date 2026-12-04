pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.services

// Notes graph view panel (Obsidian-like).
// IPC: qs -c sunbird ipc call notes toggle | open | close | state
Scope {
    id: root

    property bool open: false
    property string monitor: ""
    property int nodeCount: 0
    property int edgeCount: 0
    property real lastFps: 0

    function show(): void {
        if (open)
            return;
        monitor = Hypr.focusedMonitor?.name ?? (Quickshell.screens[0]?.name ?? "");
        closing.stop();
        open = true;
    }

    function hide(): void {
        if (!open)
            return;
        open = false;
        closing.restart();
    }

    function toggle(): void {
        open ? hide() : show();
    }

    function updateStats(nodes: int, edges: int, fps: real): void {
        nodeCount = nodes;
        edgeCount = edges;
        lastFps = fps;
    }

    Timer {
        id: closing
        interval: Tokens.anim.duration.normal + 30
    }

    LazyLoader {
        active: root.open || closing.running

        NotesWindow {
            panel: root
            screen: Quickshell.screens.find(s => s.name === root.monitor) ?? Quickshell.screens[0]
        }
    }

    IpcHandler {
        target: "notes"

        function toggle(): void {
            root.toggle();
        }
        function open(): void {
            root.show();
        }
        function close(): void {
            root.hide();
        }
        function state(): string {
            return JSON.stringify({
                open: root.open,
                mapped: root.open || closing.running,
                monitor: root.open ? root.monitor : null,
                nodes: root.nodeCount,
                edges: root.edgeCount,
                fps: Math.round(root.lastFps * 10) / 10
            });
        }
    }
}
