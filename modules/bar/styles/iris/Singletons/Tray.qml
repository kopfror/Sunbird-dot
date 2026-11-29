pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.services as SunbirdServices

Singleton {
    id: root

    readonly property var items: SunbirdServices.Tray?.list ?? []

    function activate(service, x, y) {
        const item = _find(service)
        if (item) item.activate()
    }
    function contextMenu(service, x, y) {
        const item = _find(service)
        if (item && item.hasMenu) item.menu?.open(x, y)
    }
    function scroll(service, delta, orientation) {
        const item = _find(service)
        if (item) item.scroll(delta, orientation === "horizontal")
    }
    function aboutToShow(service) {
        const item = _find(service)
        if (item) item.aboutToShow?.()
    }
    function menuEvent(service, id) {}

    function _find(service) {
        return (SunbirdServices.Tray?.list ?? []).find(i => String(i.id ?? i.service ?? "") === String(service))
    }
}
