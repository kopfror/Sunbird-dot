pragma Singleton

import QtQuick
import Quickshell
import qs.services as SunbirdServices

Singleton {
    id: root

    readonly property list<var> items: {
        var raw = SunbirdServices.Tray.list || [];
        var out = [];
        for (var i = 0; i < raw.length; i++) {
            var it = raw[i];
            if (!it) continue;
            var ic = String(it.icon || "");
            var isPath = ic.startsWith("/") || ic.startsWith("file://");
            out.push({
                raw: it,
                id: it.id || "",
                service: it.id || "",
                title: it.title || "",
                iconPath: isPath ? ic.replace(/^file:\/\//, "") : "",
                iconName: !isPath ? ic : "",
                icon: ic,
                hasMenu: it.hasMenu || false,
                menu: it.menu || null
            });
        }
        return out;
    }

    readonly property list<var> list: items
    readonly property int count: items.length

    function findItem(service) {
        var raw = SunbirdServices.Tray.list || [];
        for (var i = 0; i < raw.length; i++) {
            if (raw[i] && (raw[i].id === service || raw[i].title === service))
                return raw[i];
        }
        return null;
    }

    function activate(service) {
        var it = findItem(service);
        if (it && it.activate) it.activate();
    }

    function secondaryActivate(service) {
        var it = findItem(service);
        if (it && it.secondaryActivate) it.secondaryActivate();
    }

    function aboutToShow(service) {}
    function menuEvent(service, id) {}
}
