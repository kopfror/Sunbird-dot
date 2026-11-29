pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    function forDate(key) { return []; }
    function hasEvents(key) { return false; }
    function remove(id) {}
}
