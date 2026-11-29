import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.components

// Full-screen overlay on one monitor: a dimming scrim that closes on click
// and the launcher card, placed a bit above centre. Created by Launcher only
// while open (or closing).
//
// Blur comes from the compositor (layer rule on namespace "sunbird-launcher"
// with ignore_alpha): the scrim stays below the alpha threshold, the card is
// above it, so only the card is frosted.
PanelWindow {
    id: win

    required property var launcher
    // Mirrors launcher.open; false plays the close animation before unload.
    readonly property bool shown: launcher.open && _ready

    // Starts false and flips on the next frame so the open animation runs
    // from its initial values instead of popping in.
    property bool _ready: false
    Component.onCompleted: Qt.callLater(() => win._ready = true)

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: Config.launcher.backdropBlur ? "sunbird-launcher" : "sunbird-launcher-plain"
    WlrLayershell.layer: WlrLayer.Overlay
    // Exclusive for the window's whole lifetime; unmapping the surface hands
    // the keyboard back to the previously focused client.
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    Rectangle {
        id: scrim
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.3)
        opacity: win.shown ? 1 : 0
        Behavior on opacity {
            Anim {
                easing.bezierCurve: Tokens.anim.curve.standardDecel
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: win.launcher.hide()
        }
    }

    LauncherCard {
        id: card
        launcher: win.launcher
        shown: win.shown
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        // Anchored off the resting height so typing grows the card downward
        // while the search field stays where it was.
        anchors.topMargin: Math.max(Tokens.spacing.xxl, Math.round((parent.height - card.restingHeight) * 0.32))
        // Independent of topMargin (which depends on the card's height).
        maxHeight: parent.height - 2 * Tokens.spacing.xxl
    }
}
