pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    function forDate(key) { return []; }
    function hasDate(key) { return false; }
    function configure(region, years) {}
}
