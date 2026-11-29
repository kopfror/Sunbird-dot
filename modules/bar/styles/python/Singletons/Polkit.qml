pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    property bool active: false
    property bool busy: false
    property bool echo: false
    property string message: ""
    property string info: ""
    property string error: ""
    property string prompt: "Password: "

    function submit(text) {}
    function cancel() { root.active = false; }
}
