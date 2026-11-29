pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    function path(name, fallback) {
        if (!name) return "";
        if (name.startsWith("/") || name.startsWith("file://") || name.startsWith("image://"))
            return name;
        const resolved = Quickshell.iconPath(name);
        return resolved || "";
    }
}
