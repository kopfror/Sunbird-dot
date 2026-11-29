pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.services as SunbirdServices

QtObject {
    id: root

    readonly property QtObject caps: QtObject {
        readonly property bool keyboardLayoutSwitch: true
        readonly property bool windowGeometry: false
    }

    readonly property list<var> workspaces: {
        var list = SunbirdServices.Hypr.workspaces;
        var focusedId = SunbirdServices.Hypr.focusedWorkspaceId;
        var res = [];
        for (var i = 0; i < list.length; i++) {
            var w = list[i];
            res.push({
                id: w.id,
                name: w.name,
                special: w.id < 0,
                active: w.id === focusedId,
                output: w.monitor ? w.monitor.name : "",
                occupied: w.toplevels ? w.toplevels.length > 0 : false,
                canActivate: true
            });
        }
        return res;
    }

    readonly property var focusedWorkspace: {
        var fw = SunbirdServices.Hypr.focusedWorkspace;
        var mon = SunbirdServices.Hypr.focusedMonitor;
        return {
            id: fw ? fw.id : 1,
            name: fw ? fw.name : "1",
            special: fw ? fw.id < 0 : false,
            active: true,
            output: mon ? mon.name : ""
        };
    }

    readonly property string focusedOutput: SunbirdServices.Hypr.focusedMonitor?.name ?? ""
    readonly property string workspaceModel: "dynamic"

    readonly property var windows: Hyprland.toplevels ? Hyprland.toplevels.values : []
    readonly property var focusedWindow: SunbirdServices.Hypr.activeWindow
    readonly property string keyboardLayout: SunbirdServices.Hypr.keyboardLayout

    function focusWorkspace(id) {
        SunbirdServices.Hypr.focusWorkspace(id);
    }

    function cycleKeyboardLayout() {
        SunbirdServices.Hypr.dispatch("exec hyprctl switchxkblayout all next");
    }

    function focusWindow(id) {
        SunbirdServices.Hypr.dispatch("focuswindow address:" + id);
    }

    function closeWindow(id) {
        SunbirdServices.Hypr.dispatch("closewindow address:" + id);
    }

    function workspaceByName(name) {
        var ws = workspaces;
        for (var i = 0; i < ws.length; i++) {
            if (ws[i].name === String(name)) return ws[i];
        }
        return null;
    }

    function windowsOnWorkspace(wsName) {
        return [];
    }
}
