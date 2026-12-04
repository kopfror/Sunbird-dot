pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.components

// The Quick Actions card on a transparent full-screen layer whose input
// region is ONLY the card (mask): clicks anywhere else go to the apps below,
// so you can keep selecting text while it is open, and it does not close.
// The card moves inside the layer when you drag its header (moving the layer
// itself lags behind the mouse and shakes). It opens where you left it last
// time (default: top right, under the bar) and hides while you pick a part
// of the screen.
PanelWindow {
    id: win

    required property var panel
    readonly property bool shown: panel.open && _ready && !panel.picking

    property bool _ready: false
    Component.onCompleted: Qt.callLater(() => win._ready = true)

    readonly property real safeTop: Math.max(20, Tokens.bar.topReserve + 10)
    readonly property real gap: 20
    readonly property real screenW: width > 0 ? width : (screen ? screen.width : 1920)
    readonly property real screenH: height > 0 ? height : (screen ? screen.height : 1080)

    // Default place: top right, under the bar.
    readonly property real defaultX: screenW - card.width - gap
    readonly property real defaultY: safeTop

    // Kept on screen even if the screen or the card size changed.
    readonly property real cardX: Math.max(gap / 2, Math.min(screenW - card.width - gap / 2,
                                                             panel.posX < 0 ? defaultX : panel.posX))
    readonly property real cardY: Math.max(gap / 2, Math.min(screenH - Math.min(card.height, 200) - gap / 2,
                                                             panel.posY < 0 ? defaultY : panel.posY))

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    // Only the card takes the mouse; everything else passes through.
    mask: Region {
        item: card
    }
    visible: !panel.picking          // out of the way while slurp runs
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "sunbird-quickactions"
    WlrLayershell.layer: WlrLayer.Overlay
    // OnDemand: the card takes the keyboard when you click it, other apps keep
    // working (selecting text with the mouse, typing elsewhere).
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    QuickActionsCard {
        id: card

        panel: win.panel
        shown: win.shown
        maxWidth: Math.max(320, win.screenW - 2 * win.gap)
        maxHeight: Math.max(260, win.screenH - win.safeTop - win.gap)
        x: Math.round(win.cardX)
        y: Math.round(win.cardY)

        // Dragging the header moves the card inside the layer (instant, no lag).
        onDragBy: (dx, dy) => {
            if (win.panel.posX < 0 || win.panel.posY < 0) {
                win.panel.posX = win.cardX;
                win.panel.posY = win.cardY;
            }
            win.panel.moveBy(dx, dy);
        }
        onDragFinished: win.panel.savePosition()
    }
}
