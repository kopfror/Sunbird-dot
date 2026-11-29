pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.services

Singleton {
    id: root

    readonly property var workspaces: (Hypr.workspaces || []).map(w => ({
        id: w.id,
        name: w.name || String(w.id),
        active: w.id === Hypr.focusedWorkspaceId,
        output: w.monitor ? (w.monitor.name || "") : "",
        occupied: (w.toplevels && w.toplevels.values ? w.toplevels.values.length : 0) > 0,
        windows: w.toplevels && w.toplevels.values ? w.toplevels.values.length : 0,
        urgent: false
    }))
    readonly property var focusedWorkspace: Hypr.focusedWorkspace ? ({
        id: Hypr.focusedWorkspace.id,
        name: Hypr.focusedWorkspace.name || String(Hypr.focusedWorkspace.id),
        active: true,
        output: Hypr.focusedWorkspace.monitor ? (Hypr.focusedWorkspace.monitor.name || "") : "",
        occupied: (Hypr.focusedWorkspace.toplevels && Hypr.focusedWorkspace.toplevels.values ? Hypr.focusedWorkspace.toplevels.values.length : 0) > 0,
        windows: Hypr.focusedWorkspace.toplevels && Hypr.focusedWorkspace.toplevels.values ? Hypr.focusedWorkspace.toplevels.values.length : 0,
        urgent: false
    }) : null
    readonly property string focusedOutput: Hypr.focusedMonitor ? (Hypr.focusedMonitor.name || "") : ""
    readonly property var focusedWindow: Hypr.activeWindow ? ({
        title: Hypr.activeWindowTitle || "",
        appId: Hypr.activeWindowClass || "",
        output: focusedOutput
    }) : null
    readonly property var windows: (Hypr.toplevelsModel && Hypr.toplevelsModel.values ? Hypr.toplevelsModel.values : []).map(t => ({
        title: t.title || "",
        appId: (t.lastIpcObject && t.lastIpcObject.class) ? t.lastIpcObject.class : "",
        output: t.monitor ? (t.monitor.name || "") : ""
    }))

    function windowsOnWorkspace(key) {
        const ws = (Hypr.workspaces || []).find(w => w.id === key || w.name === key);
        return (ws && ws.toplevels && ws.toplevels.values) ? ws.toplevels.values : [];
    }

    function focusWorkspace(key) {
        Hypr.focusWorkspace(key);
    }

    function cycleWorkspace(step) {
        Hypr.dispatch("workspace " + (step > 0 ? "+1" : "-1"));
    }

    function toggleOverview() {
        // No-op or hyprctl dispatch
    }

    readonly property string keyboardLayout: Hypr.keyboardLayout || "en"
    readonly property var keyboardLayouts: [keyboardLayout]
    function cycleKeyboardLayout() {
        Quickshell.execDetached(["hyprctl", "switchxkblayout", "current", "next"]);
    }
    readonly property string workspaceModel: "dynamic"

    function outputHasFullscreen(monName) {
        return false;
    }

    function setOutputPower(monName, enabled) {
        Hypr.dispatch("dpms " + (enabled ? "on " : "off ") + monName);
    }

    function focusWindow(id) {
        Hypr.dispatch("focuswindow address:" + id);
    }

    function closeWindow(id) {
        Hypr.dispatch("closewindow address:" + id);
    }
}
