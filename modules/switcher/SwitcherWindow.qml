import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.components

// Centred Alt+Tab window switcher overlay. Created lazily by Switcher while
// open or fading out.
PanelWindow {
    id: win

    required property var switcher
    readonly property bool shown: switcher.open && _ready

    property bool _ready: false
    Component.onCompleted: Qt.callLater(() => win._ready = true)

    property real reveal: shown ? 1 : 0
    Behavior on reveal {
        NumberAnimation {
            duration: 120
            easing.type: Easing.OutCubic
        }
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "sunbird-switcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    // Subtle dimming scrim; clicking outside cancels the switch.
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.22)
        opacity: win.reveal

        MouseArea {
            anchors.fill: parent
            onClicked: win.switcher.cancel()
        }
    }

    Item {
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                win.switcher.cancel();
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                win.switcher.confirm(-1);
            } else if (event.key === Qt.Key_Backtab
                    || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))
                    || event.key === Qt.Key_Left
                    || event.key === Qt.Key_Up) {
                win.switcher.step(-1);
            } else if (event.key === Qt.Key_Tab
                    || event.key === Qt.Key_Right
                    || event.key === Qt.Key_Down) {
                win.switcher.step(1);
            } else {
                return;
            }
            event.accepted = true;
        }

        Keys.onReleased: event => {
            if (event.key === Qt.Key_Alt || event.key === Qt.Key_AltGr) {
                win.switcher.confirm(-1);
                event.accepted = true;
            }
        }
    }

    readonly property int cardSize: 80
    readonly property int cardWidth: cardSize
    readonly property int cardHeight: cardSize
    readonly property int cardSpacing: Tokens.spacing.md
    readonly property int panelPad: Tokens.padding.lg
    readonly property int maxCols: Math.max(1, Math.floor((win.width - Tokens.spacing.xxl * 2 - panelPad * 2 + cardSpacing) / (cardWidth + cardSpacing)))
    readonly property int cols: Math.max(1, Math.min(switcher.windows.length, maxCols))
    readonly property int flowWidth: cols * cardWidth + (cols - 1) * cardSpacing

    Rectangle {
        id: panel
        anchors.centerIn: parent
        width: win.flowWidth + win.panelPad * 2
        height: flow.implicitHeight + win.panelPad * 2
        radius: Tokens.rounding.xl
        color: Theme.alpha(Theme.surface, 0.94)
        border.width: 1
        border.color: Theme.alpha(Theme.outlineVariant, 0.5)
        opacity: win.reveal
        scale: 0.96 + 0.04 * win.reveal

        MouseArea {
            anchors.fill: parent
        }

        Flow {
            id: flow
            anchors.centerIn: parent
            width: win.flowWidth
            spacing: win.cardSpacing

            Repeater {
                model: win.switcher.windows

                delegate: SwitcherCard {
                    required property var modelData
                    required property int index

                    width: win.cardWidth
                    height: win.cardHeight
                    windowData: modelData
                    selected: index === win.switcher.selectedIndex
                    onActivated: win.switcher.confirm(index)
                }
            }
        }
    }
}
