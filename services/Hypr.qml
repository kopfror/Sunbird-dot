pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Hyprland state via the native Quickshell.Hyprland IPC module.
// Keyboard layout uses one `hyprctl devices -j` at startup, then IPC events.
//
// Dispatch: with a Lua config (Hyprland >= 0.55, `usingLua`), dispatchers are
// Lua expressions, e.g. Hypr.dispatch('hl.dsp.focus({ workspace = 3 })').
// With a legacy hyprlang config they are "dispatcher args" strings. The
// focusWorkspace()/moveToWorkspace() helpers pick the right form.
Singleton {
    id: root

    readonly property bool usingLua: Hyprland.usingLua

    // ObjectModels straight from Quickshell (live objects).
    readonly property ObjectModel workspacesModel: Hyprland.workspaces
    readonly property ObjectModel monitorsModel: Hyprland.monitors
    readonly property ObjectModel toplevelsModel: Hyprland.toplevels

    // Normal (non-special) workspaces sorted by id.
    readonly property list<HyprlandWorkspace> workspaces: Hyprland.workspaces.values.filter(w => w.id > 0).sort((a, b) => a.id - b.id)
    readonly property list<HyprlandWorkspace> specialWorkspaces: Hyprland.workspaces.values.filter(w => w.id < 0)
    readonly property list<HyprlandMonitor> monitors: Hyprland.monitors.values

    readonly property HyprlandMonitor focusedMonitor: Hyprland.focusedMonitor
    readonly property HyprlandWorkspace focusedWorkspace: Hyprland.focusedWorkspace
    readonly property int focusedWorkspaceId: focusedWorkspace?.id ?? -1
    // Hyprland.activeToplevel is only set after the first focus event, so
    // fall back to the window `hyprctl activewindow` reported at startup.
    readonly property HyprlandToplevel activeWindow: Hyprland.activeToplevel ?? Hyprland.toplevels.values.find(t => root._sameAddr(t.address, root._initialActive)) ?? null
    readonly property string activeWindowTitle: activeWindow?.title ?? ""
    readonly property string activeWindowClass: activeWindow?.lastIpcObject?.class ?? ""

    // Active layout name of the main keyboard, e.g. "English (US)".
    readonly property string keyboardLayout: _layout

    // Emitted for every raw Hyprland event (name, data).
    signal event(string name, string data)

    // Raw dispatch; syntax depends on usingLua (see header).
    function dispatch(request: string): void {
        Hyprland.dispatch(request);
    }
    function focusWorkspace(id: var): void {
        dispatch(usingLua ? `hl.dsp.focus({ workspace = ${_luaArg(id)} })` : `workspace ${id}`);
    }
    function moveToWorkspace(id: var): void {
        dispatch(usingLua ? `hl.dsp.window.move({ workspace = ${_luaArg(id)} })` : `movetoworkspace ${id}`);
    }
    function toggleSpecial(name: string): void {
        dispatch(usingLua ? `hl.dsp.workspace.toggle_special(${JSON.stringify(name)})` : `togglespecialworkspace ${name}`);
    }
    function monitorFor(screen: ShellScreen): HyprlandMonitor {
        return Hyprland.monitorFor(screen);
    }

    function snapshot(): var {
        return {
            usingLua: usingLua,
            focusedMonitor: focusedMonitor?.name ?? null,
            focusedWorkspace: focusedWorkspaceId,
            workspaces: workspaces.map(w => ({
                        id: w.id,
                        name: w.name,
                        windows: w.toplevels.values.length,
                        monitor: w.monitor?.name ?? null
                    })),
            monitors: monitors.map(m => m.name),
            activeWindow: {
                title: activeWindowTitle,
                class: activeWindowClass
            },
            keyboardLayout: keyboardLayout
        };
    }

    property string _layout: ""
    property string _initialActive: ""

    function _sameAddr(a: string, b: string): bool {
        return !!a && !!b && a.replace(/^0x/, "") === b.replace(/^0x/, "");
    }

    function _luaArg(v: var): string {
        return typeof v === "number" ? `${v}` : JSON.stringify(String(v));
    }

    Connections {
        target: Hyprland

        function onRawEvent(e: HyprlandEvent): void {
            root.event(e.name, e.data);
            switch (e.name) {
            case "activelayout":
                // data: "<keyboard>,<layout>"
                root._layout = e.data.slice(e.data.indexOf(",") + 1);
                break;
            case "openwindow":
            case "closewindow":
            case "movewindow":
            case "windowtitle":
            case "windowtitlev2":
            case "activewindowv2":  // keeps each window's focusHistoryID (Hyprland's own most-recently-used order) current
                Hyprland.refreshToplevels();
                break;
            case "createworkspace":
            case "destroyworkspace":
            case "renameworkspace":
            case "moveworkspace":
                Hyprland.refreshWorkspaces();
                break;
            }
        }
    }

    Component.onCompleted: Hyprland.refreshToplevels()

    Process {
        running: true
        command: ["hyprctl", "activewindow", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root._initialActive = JSON.parse(text).address ?? "";
                } catch (e) {
                    // no focused window -> "{}" or empty output
                }
            }
        }
    }

    Process {
        running: true
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const kbs = JSON.parse(text).keyboards ?? [];
                    const kb = kbs.find(k => k.main) ?? kbs[0];
                    if (kb && !root._layout)
                        root._layout = kb.active_keymap;
                } catch (e) {
                    console.warn(`Hypr: could not parse hyprctl devices: ${e}`);
                }
            }
        }
    }
}
