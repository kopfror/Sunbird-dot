import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.theme
import qs.services

// Windows-style Alt+Tab window switcher: state, MRU tracking, IPC and a
// lazily created overlay window.
//
// Nothing is mapped while closed.
//
//   qs -c sunbird ipc call switcher next
//   qs -c sunbird ipc call switcher prev
//   qs -c sunbird ipc call switcher close
Scope {
    id: root

    property bool open: false
    property int selectedIndex: 0
    property string monitor: ""
    property var windows: []
    property var _mru: []

    function _normAddr(addr: string): string {
        return addr ? addr.replace(/^0x/i, "").toLowerCase() : "";
    }

    function _touchMru(addr: string): void {
        const norm = _normAddr(addr);
        if (!norm)
            return;
        const next = [norm];
        for (let i = 0; i < _mru.length; i++) {
            if (_mru[i] !== norm)
                next.push(_mru[i]);
        }
        _mru = next;
    }

    function _collectWindows(): var {
        const values = Hypr.toplevelsModel.values;
        const activeNorm = _normAddr(Hypr.activeWindow?.address ?? "");
        const items = [];
        for (let i = 0; i < values.length; i++) {
            const t = values[i];
            if (!t || !t.address)
                continue;
            const norm = _normAddr(t.address);
            const ipc = t.lastIpcObject;
            const appClass = ipc?.class ?? "";
            const title = t.title || ipc?.title || appClass || "Window";
            // Windows-style order: most recently used first. Hyprland's focusHistoryID is that order and,
            // unlike our own list, it survives a reload of the shell; our list only fills in when it is missing.
            const histId = ipc?.focusHistoryID;
            const mruIdx = _mru.indexOf(norm);
            const rank = (norm === activeNorm)
                ? -1
                : (histId !== undefined && histId >= 0 ? histId : (mruIdx >= 0 ? 100000 + mruIdx : 200000));
            items.push({
                address: t.address,
                norm: norm,
                title: title,
                appClass: appClass,
                rank: rank
            });
        }
        items.sort((a, b) => a.rank - b.rank);
        return items;
    }

    function show(initialStep: int): void {
        const list = _collectWindows();
        if (list.length === 0)
            return;
        monitor = Hypr.focusedMonitor?.name ?? (Quickshell.screens[0]?.name ?? "");
        windows = list;
        if (list.length === 1)
            selectedIndex = 0;
        else
            selectedIndex = initialStep >= 0 ? 1 : list.length - 1;
        closing.stop();
        open = true;
    }

    function step(delta: int): void {
        if (!open) {
            show(delta);
            return;
        }
        const n = windows.length;
        if (n === 0) {
            cancel();
            return;
        }
        selectedIndex = ((selectedIndex + delta) % n + n) % n;
    }

    function confirm(index: int): void {
        const idx = (index >= 0 && index < windows.length) ? index : selectedIndex;
        const item = windows[idx];
        cancel();
        if (item && item.address) {
            const addr = item.address.startsWith("0x") ? item.address : ("0x" + item.address);
            Quickshell.execDetached(["python3", Quickshell.shellDir + "/scripts/focus-window.py", addr]);  // also picks a hidden group tab
        }
    }

    function cancel(): void {
        if (!open)
            return;
        open = false;
        closing.restart();
    }

    Connections {
        target: Hypr
        function onActiveWindowChanged(): void {
            if (Hypr.activeWindow?.address)
                root._touchMru(Hypr.activeWindow.address);
        }
    }

    Component.onCompleted: {
        if (Hypr.activeWindow?.address)
            _touchMru(Hypr.activeWindow.address);
    }

    // Keeps the window alive while the 120 ms close fade plays.
    Timer {
        id: closing
        interval: 140
    }

    LazyLoader {
        active: root.open || closing.running

        SwitcherWindow {
            switcher: root
            screen: Quickshell.screens.find(s => s.name === root.monitor) ?? Quickshell.screens[0]
        }
    }

    IpcHandler {
        target: "switcher"

        function next(): void {
            root.step(1);
        }
        function prev(): void {
            root.step(-1);
        }
        function close(): void {
            root.cancel();
        }
        function state(): string {
            return JSON.stringify({
                open: root.open,
                mapped: root.open || closing.running,
                monitor: root.open ? root.monitor : null,
                selectedIndex: root.open ? root.selectedIndex : -1,
                count: root.windows.length,
                titles: root.windows.map(w => w.title)
            });
        }
    }
}
