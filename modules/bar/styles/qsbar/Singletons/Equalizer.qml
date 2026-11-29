pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property bool on: false
    readonly property bool running: false
    readonly property string preset: "Flat"
    readonly property int bandCount: 0
    readonly property int range: 12
    readonly property var bandLabels: []
    readonly property var presets: ["Flat"]

    function presetLabel(p) { return p ?? "Flat" }
    function setOn(val) {}
    function gainAt(idx) { return 0 }
    function setBand(idx, db) {}
    function applyPreset(name) {}
}
