pragma Singleton

import QtQuick
import Quickshell
import qs.services as QsServices

Singleton {
    id: root

    readonly property var items: (QsServices.Tray.list || []).map(i => ({
        id: i.id || "",
        service: i.id || "",
        title: i.title || "",
        iconName: i.icon || "",
        tooltipTitle: i.tooltipTitle || "",
        status: i.status || "",
        hasMenu: i.hasMenu || false,
        raw: i
    }))

    function activate(service, x, y) {
        const item = (QsServices.Tray.list || []).find(i => (i.id || "") === service);
        if (item && item.activate) item.activate();
    }

    function send(cmd, args) {}
    function aboutToShow(service) {}
    function menuEvent(service, id) {}
}
