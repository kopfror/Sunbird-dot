import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.components
import qs.services
import qs.theme

// Full-screen overlay showing every existing Hyprland workspace side by side.
// Created by Overview only while open or playing its close animation.
PanelWindow {
    id: win

    required property var overview

    readonly property bool shown: overview.open && _ready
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
    WlrLayershell.namespace: "sunbird-overview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    // Light background dim; clicking outside any card closes the overview.
    Rectangle {
        id: scrim
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.25)
        opacity: win.shown ? 1 : 0

        Behavior on opacity {
            Anim {
                duration: Tokens.anim.duration.fast
                easing.bezierCurve: Tokens.anim.curve.standardDecel
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: win.overview.hide()
        }
    }

    // Keyboard navigation: Tab/Arrows move between workspaces, Enter/Super
    // release switches to the selected workspace, Escape cancels.
    Item {
        id: keys
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                win.overview.hide();
            } else if (event.key === Qt.Key_Backtab
                    || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))
                    || event.key === Qt.Key_Left
                    || event.key === Qt.Key_Up) {
                win.overview.moveSelection(-1);
            } else if (event.key === Qt.Key_Tab
                    || event.key === Qt.Key_Right
                    || event.key === Qt.Key_Down) {
                win.overview.moveSelection(1);
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                win.overview.confirmSelection();
            } else {
                return;
            }
            event.accepted = true;
        }

        Keys.onReleased: event => {
            if (event.key === Qt.Key_Super_L || event.key === Qt.Key_Super_R || event.key === Qt.Key_Meta) {
                win.overview.confirmSelection();
                event.accepted = true;
            }
        }
    }

    // Centered, horizontally scrollable strip of workspace cards.
    Item {
        id: stage
        anchors.fill: parent
        anchors.margins: Tokens.spacing.xxl

        opacity: win.shown ? 1 : 0
        scale: win.shown ? 1.0 : 0.96

        Behavior on opacity {
            Anim {
                duration: Tokens.anim.duration.fast
                easing.bezierCurve: Tokens.anim.curve.standardDecel
            }
        }
        Behavior on scale {
            Anim {
                duration: Tokens.anim.duration.fast
                easing.bezierCurve: Tokens.anim.curve.standardDecel
            }
        }

        readonly property int wsCount: Math.max(1, win.overview.workspaces.length)
        readonly property real aspect: win.width > 0 && win.height > 0 ? win.width / win.height : 16 / 9
        readonly property real maxPreviewH: Math.max(100, Math.round(stage.height * 0.5))
        readonly property real fitPreviewW: Math.floor((stage.width - (wsCount - 1) * Tokens.spacing.lg) / wsCount) - Tokens.padding.md * 2
        readonly property real cardPreviewW: Math.min(280, Math.round(maxPreviewH * aspect), Math.max(160, fitPreviewW))
        readonly property real cardPreviewH: Math.round(cardPreviewW / aspect)

        function ensureSelectedVisible(): void {
            // Everything fits: no scroll offset (a stale one cut the cards
            // when the first press selected a card before the strip had its
            // final width).
            if (scroller.contentWidth <= scroller.width) {
                scroller.contentX = 0;
                return;
            }
            const item = cardsRepeater.itemAt(win.overview.selectedIndex);
            if (!item)
                return;
            const left = item.x;
            const right = item.x + item.width;
            if (left < scroller.contentX)
                scroller.contentX = left;
            else if (right > scroller.contentX + scroller.width)
                scroller.contentX = right - scroller.width;
        }

        Connections {
            target: win.overview
            function onSelectedIndexChanged(): void {
                Qt.callLater(stage.ensureSelectedVisible);
            }
        }

        Flickable {
            id: scroller
            anchors.centerIn: parent
            width: Math.min(parent.width, cardsRow.implicitWidth)
            height: cardsRow.implicitHeight
            contentWidth: cardsRow.implicitWidth
            contentHeight: cardsRow.implicitHeight
            interactive: contentWidth > width
            clip: true
            onWidthChanged: Qt.callLater(stage.ensureSelectedVisible)
            onContentWidthChanged: Qt.callLater(stage.ensureSelectedVisible)

            Behavior on contentX {
                Anim {
                    duration: Tokens.anim.duration.fast
                    easing.bezierCurve: Tokens.anim.curve.standardDecel
                }
            }

            Row {
                id: cardsRow
                spacing: Tokens.spacing.lg

                Repeater {
                    id: cardsRepeater
                    model: win.overview.workspaces

                    delegate: WorkspaceCard {
                        required property var modelData
                        required property int index

                        workspace: modelData
                        windows: win.overview.windowsForWorkspace(modelData.id)
                        isCurrent: modelData.id === Hypr.focusedWorkspaceId
                        isSelected: index === win.overview.selectedIndex
                        previewWidth: stage.cardPreviewW
                        previewHeight: stage.cardPreviewH

                        onActivateWorkspace: id => win.overview.focusWorkspace(id)
                        onActivateWindow: addr => win.overview.focusWindow(addr)
                    }
                }
            }
        }

        // Empty-state fallback (unlikely, Hyprland always has >= 1 workspace).
        StyledText {
            anchors.centerIn: parent
            visible: win.overview.workspaces.length === 0
            text: "No active workspaces"
            font.pixelSize: Tokens.font.size.large
            color: Theme.onSurfaceVariant
        }
    }
}
