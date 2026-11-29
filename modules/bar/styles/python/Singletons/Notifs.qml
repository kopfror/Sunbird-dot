pragma Singleton

import QtQuick
import Quickshell
import qs.services

Singleton {
    id: root

    readonly property var tracked: (Notifications.active && Notifications.active.values)
        ? Notifications.active.values : []
    readonly property var history: []
    readonly property var popups: []
    property bool dnd: Notifications.doNotDisturb
    readonly property bool hasUnread: Notifications.count > 0
    readonly property var arrivalMs: ({})

    function markSeen() {}
    function dismiss(n) {
        if (n && n.id !== undefined)
            Notifications.dismiss(n.id);
    }
    function clearAll() {
        Notifications.clearHistory();
    }
    function timeLabel(n) {
        return "";
    }
}
