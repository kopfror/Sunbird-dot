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

    readonly property bool assistantEnabled: Config.assistant.enabled
    readonly property string trimmedQuery: query.trim()
    readonly property bool askMode: assistantEnabled && (trimmedQuery.startsWith("?") || trimmedQuery.startsWith("\u061f"))
    readonly property string askQuestion: askMode ? trimmedQuery.slice(1).trim() : trimmedQuery
    readonly property bool queryRtl: isRtl(askQuestion.length > 0 ? askQuestion : trimmedQuery)

    // Every match, best first (the list scrolls past `visibleRows`). With an
    // empty query this is all apps ordered by launch count. Only evaluated
    // while open (and outside ?-ask mode), so a closed launcher costs nothing.
    readonly property var results: (open && !askMode) ? Apps.search(query, 0) : []
    readonly property bool noMatchAsk: open && assistantEnabled && !askMode && results.length === 0 && trimmedQuery.length >= 3
    readonly property bool showAskRow: askMode || noMatchAsk
    readonly property var selected: results[selectedIndex] ?? null
    readonly property bool resting: trimmedQuery.length === 0

    // Unicode BiDi first-strong heuristic (matches assistant markdown.js).
    function isRtl(text: string): bool {
        if (!text)
            return false;
        for (let i = 0; i < text.length; i++) {
            const c = text.charCodeAt(i);
            if ((c >= 0x0590 && c <= 0x08FF)
                    || (c >= 0xFB1D && c <= 0xFDFF)
                    || (c >= 0xFE70 && c <= 0xFEFF)
                    || c === 0x200F || c === 0x2067)
                return true;
            if ((c >= 0x0041 && c <= 0x005A)
                    || (c >= 0x0061 && c <= 0x007A)
                    || (c >= 0x00C0 && c <= 0x00D6)
                    || (c >= 0x00D8 && c <= 0x00F6)
                    || (c >= 0x00F8 && c <= 0x02B8)
                    || (c >= 0x0370 && c <= 0x058F)
                    || c === 0x200E || c === 0x2066)
                return false;
        }
        return false;
    }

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

    // Closes the launcher and sends the current question to Blue Line.
    function askBlueLine(): void {
        if (!showAskRow)
            return;
        const q = askQuestion;
        hide();
        Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "assistant", "ask", q]);
    }

    // Launches the entry at `index` (default: the selection) and closes.
    function activate(index: int): void {
        if (showAskRow) {
            askBlueLine();
            return;
        }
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
                askMode: root.askMode,
                showAskRow: root.showAskRow,
                askQuestion: root.showAskRow ? root.askQuestion : "",
                selectedIndex: root.open ? root.selectedIndex : -1,
                selectedId: root.selected?.id ?? null,
                top: root.results.slice(0, 5).map(a => a.id)
            });
        }
    }
}
