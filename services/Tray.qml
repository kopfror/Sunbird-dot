pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray

// StatusNotifierItem tray icons (native module).
// Items expose: id, title, icon (image source), tooltipTitle, status,
// hasMenu, menu (for QsMenuAnchor / QsMenuOpener), activate(),
// secondaryActivate(), scroll(delta, horizontal), display(window, x, y).
Singleton {
    id: root

    // ObjectModel, suitable for Repeater { model: Tray.items }
    readonly property ObjectModel items: SystemTray.items
    readonly property list<SystemTrayItem> list: SystemTray.items.values
    readonly property int count: list.length

    function snapshot(): var {
        return {
            count: count,
            items: list.map(i => i.id || i.title)
        };
    }
}
