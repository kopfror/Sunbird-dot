pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    function cfg(key, fallback) { return fallback; }
    function pinnedOrStarter() { return []; }
    function entryFor(id) { return null; }
    function resolvedEdge() { return "bottom"; }
    function canonicalId(id) { return String(id || ""); }
    function sameApp(a, b) { return a === b; }
    function setPinned(pins) {}
    function activate(id) {}
    function togglePin(id) {}
}
