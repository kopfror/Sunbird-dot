pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Sunbird: which picker layout is shown, "slices" or "fan". Kept in its own
// file because ryogami's settings store drops keys it does not know.
Singleton {
    id: root

    readonly property string layout: adapter.layout === "fan" ? "fan" : "slices"

    function set(value) {
        adapter.layout = value === "fan" ? "fan" : "slices";
        file.writeAdapter();
    }
    function toggle() { root.set(root.layout === "fan" ? "slices" : "fan"); }

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.config/sunbird/wallpaper-picker.json"
        blockLoading: true
        printErrors: false
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) file.writeAdapter(); }
        JsonAdapter {
            id: adapter
            property string layout: "slices"
        }
    }
}
