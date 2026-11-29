pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    function path(name, fallback) {
        if (!name) return "";
        var p = Quickshell.iconPath(name);
        if (p) return p;
        if (typeof fallback === "string" && fallback) {
            return Quickshell.iconPath(fallback) || "";
        }
        return "";
    }
}
