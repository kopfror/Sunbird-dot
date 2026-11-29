pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property var entries: []

    function copy(id) {}
    function star(id, starred) {}
    function del(id) {}
    function clear() {}
}
