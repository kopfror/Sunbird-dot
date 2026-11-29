pragma Singleton

import QtQuick
import Quickshell
import qs.services

Singleton {
    id: root

    readonly property var locale: Qt.locale()
    property bool is24h: Time.use24h

    function set24h(val) {
        root.is24h = val;
    }

    function format(date, withSeconds) {
        if (!date) return "";
        const pat = pattern(withSeconds);
        return Qt.formatDateTime(date, pat);
    }

    function pattern(withSeconds) {
        return (is24h ? "HH:mm" : "h:mm") + (withSeconds ? ":ss" : "") + (is24h ? "" : " AP");
    }

    function withHourCycle(fmt) {
        if (!fmt) return pattern(false);
        return is24h ? fmt.replace(/h/g, "H").replace(/\s*AP/g, "") : fmt;
    }
}
