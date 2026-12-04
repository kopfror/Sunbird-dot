pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.components

// Full-screen overlay panel hosting the Obsidian-like notes graph view.
// Follows AssistantWindow / LauncherWindow patterns: ExclusionMode.Normal,
// Overlay layer, Exclusive keyboard focus, Escape or scrim click to close.
PanelWindow {
    id: win

    required property var panel
    readonly property bool shown: panel.open && _ready

    property bool _ready: false
    Component.onCompleted: Qt.callLater(() => win._ready = true)

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.namespace: "sunbird-notes"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    Rectangle {
        id: scrim
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.34)
        opacity: win.shown ? 1 : 0

        Behavior on opacity {
            Anim {
                easing.bezierCurve: Tokens.anim.curve.standardDecel
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: win.panel.hide()
        }
    }

    Rectangle {
        id: card
        width: Math.min(1320, Math.max(560, parent.width - 40))
        height: Math.min(820, Math.max(420, parent.height - 36))
        anchors.centerIn: parent

        radius: Tokens.rounding.xl
        color: Theme.alpha(Theme.surfaceContainer, Math.max(0.98, Config.appearance.panelOpacity))
        border.width: 1
        border.color: Theme.alpha(Theme.outlineVariant, 0.55)
        clip: true

        opacity: win.shown ? 1 : 0
        scale: win.shown ? 1.0 : 0.96

        Behavior on opacity {
            Anim {
                easing.bezierCurve: Tokens.anim.curve.standardDecel
            }
        }
        Behavior on scale {
            Anim {
                easing.bezierCurve: Tokens.anim.curve.emphasizedDecel
            }
        }

        // Swallow clicks inside the card so they do not close via the scrim.
        MouseArea {
            anchors.fill: parent
        }

        NotesGraphView {
            id: graphView
            anchors.fill: parent
            active: win.shown
            onCloseRequested: win.panel.hide()
            onStatsChanged: (n, e, fps) => win.panel.updateStats(n, e, fps)
        }
    }
}
