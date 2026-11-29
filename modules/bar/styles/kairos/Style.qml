pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.components
import "components" as C
import "settings" as S
import "." as Kairos

// Kairos bar style entry point: dynamic island centered at the top edge.
//
// The window holds the open island whole, masks input to the island, and
// reserves only the resting band, so tiled windows clear the pill without the
// surface ever resizing during the morph.
Scope {
    id: root

    required property ShellScreen screen

    // Warm the lazy Kairos.Weather singleton on style activation so the
    // weather card is already populated when QuickSettings opens.
    Component.onCompleted: {
        void Kairos.Weather.available;
    }

    // The gear and the quick-settings button each own one window/panel; only one opens.
    property bool settingsOpen: false
    property bool quickOpen: false

    function toggleSettings() {
        root.settingsOpen = !root.settingsOpen;
        if (root.settingsOpen) root.quickOpen = false;
    }

    function toggleQuickSettings() {
        root.quickOpen = !root.quickOpen;
        if (root.quickOpen) root.settingsOpen = false;
    }

    // Main island surface
    PanelWindow {
        id: win

        screen: root.screen

        color: "transparent"
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: island.band

        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: root.quickOpen
            ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "sunbird-bar"

        anchors {
            top: true
            left: true
            right: true
        }
        implicitHeight: island.reach

        // Mask input strictly to the visible/expanded island pill and music bubble
        mask: Region {
            x: Math.round(island.x)
            y: Math.round(island.y)
            width: Math.round(island.width)
            height: Math.round(island.height)
        }

        Item {
            anchors.fill: parent

            C.Island {
                id: island
                y: island.topGap
                x: Math.round(parent.width / 2 - island.clockRestCentre)
                suspended: false
                quickOpen: root.quickOpen
                onSettingsToggled: root.toggleSettings()
                onQuickSettingsToggled: root.toggleQuickSettings()
                onQuickCloseRequested: root.quickOpen = false
            }
        }
    }

    // Settings overlay
    S.SettingsWindow {
        targetScreen: root.screen
        open: root.settingsOpen
        onCloseRequested: root.settingsOpen = false
    }

    // Full-screen transparent dismiss surface under the bar while quick-settings is open
    PanelWindow {
        id: dismiss
        screen: root.screen
        visible: root.quickOpen
        color: "transparent"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "sunbird-bar-dismiss"

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onPressed: root.quickOpen = false
        }
    }
}
