import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.theme
import qs.services

// App launcher: state, IPC and the lazily created overlay window.
//
// The window (LauncherWindow) only exists while the launcher is open or
// playing its close animation; while closed nothing is mapped.
//
//   qs -c sunbird ipc call launcher toggle | open | close
//   qs -c sunbird ipc call launcher setQuery firefox
//   qs -c sunbird ipc call launcher move 1        # same path as Down/Tab
//   qs -c sunbird ipc call launcher state         # JSON
Scope {
    id: root

    // Target state. `shown` drives the open/close animation; the window stays
    // loaded until the close animation has finished (see `closing`).
    property bool open: false
    property string query: ""
    property int selectedIndex: 0
    // Output name the launcher was opened on (focused monitor at open time).
    property string monitor: ""

    // Rows visible before the list scrolls.
    readonly property int visibleRows: Math.max(1, Config.launcher.maxResults)

    // Every match, best first (the list scrolls past `visibleRows`). With an
    // empty query this is all apps ordered by launch count. Only evaluated
    // while open, so a closed launcher costs nothing.
    readonly property var results: open ? Apps.search(query, 0) : []
    readonly property var selected: results[selectedIndex] ?? null
    readonly property bool resting: query.trim().length === 0

    function show(): void {
        if (open)
            return;
        monitor = Hypr.focusedMonitor?.name ?? (Quickshell.screens[0]?.name ?? "");
        query = "";
        selectedIndex = 0;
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

    // Moves the selection by `delta`, clamped to the result list.
    function move(delta: int): void {
        if (results.length === 0)
            return;
        selectedIndex = Math.max(0, Math.min(results.length - 1, selectedIndex + delta));
    }

    // Launches the entry at `index` (default: the selection) and closes.
    function activate(index: int): void {
        const app = results[index];
        if (!app)
            return;
        hide();
        Apps.launch(app);
    }

    onQueryChanged: selectedIndex = 0

    // Keeps the window alive while the close animation plays.
    Timer {
        id: closing
        interval: Tokens.anim.duration.normal + 30
    }

    LazyLoader {
        active: root.open || closing.running

        LauncherWindow {
            launcher: root
            screen: Quickshell.screens.find(s => s.name === root.monitor) ?? Quickshell.screens[0]
        }
    }

    IpcHandler {
        target: "launcher"

        function toggle(): void {
            root.toggle();
        }
        function open(): void {
            root.show();
        }
        function close(): void {
            root.hide();
        }
        // Debug: replaces the query (as if typed). Ignored while closed,
        // because opening resets the query.
        function setQuery(text: string): void {
            if (root.open)
                root.query = text;
        }
        // Debug: moves the selection like Up/Down (negative = up).
        function move(delta: int): void {
            root.move(delta);
        }
        function state(): string {
            return JSON.stringify({
                open: root.open,
                mapped: root.open || closing.running,
                monitor: root.open ? root.monitor : null,
                query: root.query,
                resultCount: root.results.length,
                selectedIndex: root.open ? root.selectedIndex : -1,
                selectedId: root.selected?.id ?? null,
                top: root.results.slice(0, 5).map(a => a.id)
            });
        }
    }
}
