pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "."

PanelWindow {
    id: overlay

    required property ShellScreen screen

    readonly property string screenName: overlay.screen ? overlay.screen.name : ""
    readonly property bool horizontalEdge: DockService.menuEdge === "top" || DockService.menuEdge === "bottom"

    color: "transparent"
    visible: true
    WlrLayershell.namespace: "sunbird-dock-menu"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }

    MouseArea {
        id: dismiss
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: DockService.closeMenu()
    }

    DockMenu {
        id: ctxMenu
        readonly property real gap: 8
        readonly property point ic: dismiss.mapFromGlobal(DockService.menuGx, DockService.menuGy)
        readonly property real edgeOff: DockService.menuEdgeClear + gap
        x: overlay.horizontalEdge
            ? Math.max(gap, Math.min(overlay.width - width - gap, ic.x - width / 2))
            : (DockService.menuEdge === "left" ? edgeOff : (overlay.width - edgeOff - width))
        y: overlay.horizontalEdge
            ? (DockService.menuEdge === "top" ? edgeOff : (overlay.height - edgeOff - height))
            : Math.max(gap, Math.min(overlay.height - height - gap, ic.y - height / 2))
    }
}
