pragma Singleton

import QtQuick
import Quickshell
import qs.services as SunbirdServices

Singleton {
    id: root

    readonly property var locale: Qt.locale()
    property bool is24h: SunbirdServices.Time.use24h

    function set24h(val) {
        root.is24h = val;
    }

    function format(date, withSeconds) {
        if (!date) return "";
        const pattern = (is24h ? "HH:mm" : "h:mm") + (withSeconds ? ":ss" : "") + (is24h ? "" : " AP");
        return Qt.formatDateTime(date, pattern);
    }
}
