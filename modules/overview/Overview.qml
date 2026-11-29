import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.theme

// Super+Tab workspace overview (Windows Task View style): state, IPC, and the
// lazily created full-screen overlay window. Nothing is mapped while closed.
//
//   qs -c sunbird ipc call overview toggle | open | close | next | prev
Scope {
    id: root

    property bool open: false
    property int selectedIndex: 0
    property string monitor: ""

    readonly property var workspaces: Hypr.workspaces

    function windowsForWorkspace(wsId: int): var {
        const all = Hypr.toplevelsModel?.values ?? [];
        const out = [];
        for (let i = 0; i < all.length; i++) {
            const t = all[i];
            if (t?.lastIpcObject?.workspace?.id === wsId)
                out.push(t);
        }
        return out;
    }

    function show(): void {
        if (open)
            return;
        monitor = Hypr.focusedMonitor?.name ?? (Quickshell.screens[0]?.name ?? "");
        const curId = Hypr.focusedWorkspaceId;
        const idx = workspaces.findIndex(w => w.id === curId);
        selectedIndex = idx >= 0 ? idx : 0;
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

    // Like Alt+Tab: the first press already selects the next workspace.
    function next(): void {
        if (!open)
            show();
        moveSelection(1);
    }

    function prev(): void {
        if (!open)
            show();
        moveSelection(-1);
    }

    function moveSelection(delta: int): void {
        const n = workspaces.length;
        if (n === 0)
            return;
        selectedIndex = (selectedIndex + delta + n) % n;
    }

    function confirmSelection(): void {
        const ws = workspaces[selectedIndex];
        if (ws)
            focusWorkspace(ws.id);
        else
            hide();
    }

    function focusWorkspace(id: int): void {
        hide();
        Hypr.focusWorkspace(id);
    }

    function focusWindow(address: string): void {
        hide();
        if (!address)
            return;
        const addr = address.startsWith("0x") ? address : "0x" + address;
        Quickshell.execDetached(["python3", Quickshell.shellDir + "/scripts/focus-window.py", addr]);  // also picks a hidden group tab
    }

    Timer {
        id: closing
        interval: Tokens.anim.duration.fast + 30
    }

    LazyLoader {
        active: root.open || closing.running

        OverviewWindow {
            overview: root
            screen: Quickshell.screens.find(s => s.name === root.monitor) ?? Quickshell.screens[0]
        }
    }

    IpcHandler {
        target: "overview"

        function toggle(): void {
            root.toggle();
        }
        function open(): void {
            root.show();
        }
        function close(): void {
            root.hide();
        }
        function next(): void {
            root.next();
        }
        function prev(): void {
            root.prev();
        }
        function state(): string {
            return JSON.stringify({
                open: root.open,
                mapped: root.open || closing.running,
                monitor: root.open ? root.monitor : null,
                selectedIndex: root.open ? root.selectedIndex : -1,
                workspaceCount: root.workspaces.length
            });
        }
    }
}
