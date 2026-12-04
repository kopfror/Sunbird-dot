pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.components

// Floating right-side overlay panel for the built-in AI assistant.
// Uses ExclusionMode.Normal so Wayland's layer-shell automatically respects
// the reserved space of whichever bar/dock is active, and fits comfortably on
// 1920x1080 at scale 1.25 (1536x864 logical).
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
    WlrLayershell.namespace: "sunbird-assistant"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    Rectangle {
        id: scrim
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.26)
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
        width: Math.min(460, Math.max(320, parent.width - 28))
        height: Math.max(320, parent.height - 24)
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter

        radius: Tokens.rounding.xl
        color: Theme.alpha(Theme.surfaceContainer, Math.max(0.92, Config.appearance.panelOpacity))
        border.width: 1
        border.color: Theme.alpha(Theme.outlineVariant, 0.55)
        clip: true

        opacity: win.shown ? 1 : 0
        transform: Translate {
            x: win.shown ? 0 : 28
            Behavior on x {
                Anim {
                    easing.bezierCurve: Tokens.anim.curve.emphasizedDecel
                }
            }
        }
        Behavior on opacity {
            Anim {
                easing.bezierCurve: Tokens.anim.curve.standardDecel
            }
        }

        // Swallow clicks inside the card so they do not trigger the scrim.
        MouseArea {
            anchors.fill: parent
        }

        ChatView {
            anchors.fill: parent
            isPanel: true
            active: win.shown
            onCloseRequested: win.panel.hide()
            onCaptureRequested: (what, autoSend) => win.panel.startCapture(what, autoSend)
            onPickPictureRequested: win.panel.openPicturePicker()
        }
    }
}
