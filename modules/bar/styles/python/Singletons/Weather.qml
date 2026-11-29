pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property bool available: false
    readonly property var current: null
    readonly property bool isDay: true
    readonly property string temp: "--°"
    readonly property string city: ""
    readonly property string location: ""
    readonly property string condition: "No data"
    readonly property var hourly: []
    readonly property var daily: []
    readonly property var moon: null
    readonly property var air: null
    readonly property string updatedAt: ""
    readonly property string status: "idle"
    readonly property string errorText: ""

    function setUnit(unit) {}
    function retry() {}
}
