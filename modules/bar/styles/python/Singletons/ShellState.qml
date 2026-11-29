pragma Singleton

import QtQuick
import Quickshell
import qs.services as SunbirdServices

Singleton {
    id: root

    signal surfaceRequested(string id, string mon, var ctx)

    function requestSurface(id, mon, ctx) {
        if (id === "launcher") {
            Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "launcher", "toggle"]);
        } else if (id === "clipboard") {
            Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "launcher", "toggle"]);
        } else if (id === "python-settings") {
            root.surfaceRequested("python-settings", mon, ctx);
        }
    }

    function requestSurfaceActive(id, ctx) {
        requestSurface(id, "", ctx);
    }

    function forScreen(s) {
        return { launcherOpen: false, clipboardOpen: false, barRevealed: true };
    }

    function forActive() {
        return { launcherOpen: false, clipboardOpen: false, barRevealed: true };
    }

    function askSessionAction(id, mon) {}
    function restoreFocus() {}
}
