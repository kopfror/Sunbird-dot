pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.services as SunbirdServices

QtObject {
    id: root
    readonly property string provider: "hyprland"
    readonly property bool ready: true
    readonly property bool overviewOpen: false
    readonly property string keyboardLayout: SunbirdServices.Hypr?.keyboardLayout ?? "us"
    readonly property var keyboardLayouts: ["us"]
    readonly property QtObject caps: QtObject {
        readonly property bool nativeOverview: false
        readonly property bool focusHistory: false
        readonly property bool tiledLayout: true
        readonly property bool keyboardLayoutSwitch: true
        readonly property bool windowGeometry: false
    }
    readonly property list<var> outputs: {
        var list = Quickshell.screens;
        var res = [];
        for (var i = 0; i < list.length; i++) {
            var s = list[i];
            res.push({
                name: s.name,
                x: s.x || 0,
                y: s.y || 0,
                width: s.width || 0,
                height: s.height || 0,
                scale: 1.0
            });
        }
        return res;
    }
    readonly property list<var> workspaces: {
        var list = SunbirdServices.Hypr?.workspaces || [];
        var focusedId = SunbirdServices.Hypr?.focusedWorkspaceId ?? 1;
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
    readonly property var windows: Hyprland.toplevels ? Hyprland.toplevels.values : []
    readonly property var activeWindow: SunbirdServices.Hypr?.activeWindow
    readonly property string focusedOutput: SunbirdServices.Hypr?.focusedMonitor?.name ?? ""
    function focusWorkspace(id) { SunbirdServices.Hypr?.focusWorkspace(id); }
    function outputHasFullscreen(mon) { return false; }
    function workspaceById(id) {
        var list = SunbirdServices.Hypr?.workspaces || [];
        for (var i = 0; i < list.length; i++) {
            if (list[i].id === id) return list[i];
        }
        return null;
    }
}
