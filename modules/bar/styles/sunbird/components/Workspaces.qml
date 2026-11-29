// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from caelestia-shell modules/bar/components/workspaces/Workspaces.qml,
// Workspace.qml and ActiveIndicator.qml.
// Copyright (C) Caelestia contributors
// Modified for Sunbird, 2026-11: uses Sunbird's Theme (qs.theme), adds wheel
// scroll cycling (slotScrolled), click emits slotClicked.

pragma ComponentBehavior: Bound

import QtQuick
import qs.theme
import "." as Local

Rectangle {
    id: root

    required property Local.RailTokens tokens
    // One entry per slot: { id: <workspace number>, occupied: bool,
    // icon: "<icon theme name>" } (RailData.workspaceView).
    property var model: []
    // Index into `model` of the active workspace.
    property int activeIndex: -1

    signal slotClicked(int id)
    signal slotScrolled(int dir)

    readonly property int slotHeight: root.tokens.workspaceSlot

    implicitWidth: root.tokens.innerWidth
    implicitHeight: column.implicitHeight + root.tokens.paddingExtraSmall * 2

    color: root.tokens.capsuleColour
    radius: width / 2

    // ActiveIndicator: a full-width pill over the active slot, m3primary.
    Rectangle {
        visible: root.activeIndex >= 0 && root.activeIndex < root.model.length
        x: column.x
        y: column.y + root.activeIndex * (root.slotHeight + column.spacing)
        width: column.width
        height: root.slotHeight
        radius: Math.min(width, height) / 2
        color: Theme.primary
    }

    Column {
        id: column

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.tokens.paddingExtraSmall
        spacing: root.tokens.spacingExtraSmall

        Repeater {
            model: root.model

            Item {
                id: slot

                required property var modelData
                required property int index

                readonly property bool focused: slot.index === root.activeIndex
                readonly property bool occupied: slot.modelData?.occupied === true

                width: column.width
                height: root.slotHeight

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.slotClicked(slot.modelData.id)
                }

                // Occupied: the app's icon.
                Local.AppIcon {
                    anchors.centerIn: parent
                    visible: slot.occupied
                    iconName: slot.modelData?.icon ?? ""
                    size: root.tokens.iconSmall
                    fallbackGlyph: "terminal"
                    fallbackColour: slot.focused ? Theme.onPrimary : Theme.onSurfaceVariant
                }

                // Not occupied: Caelestia's shape display, a circle scaled
                // 2/3 (focused) or 1/4 (empty) of the slot.
                Rectangle {
                    anchors.centerIn: parent
                    visible: !slot.occupied
                    readonly property int d: Math.round(root.slotHeight * (slot.focused ? 2 / 3 : 1 / 4))
                    width: d
                    height: d
                    radius: d / 2
                    color: slot.focused ? Theme.onPrimary : Theme.outlineVariant
                }
            }
        }
    }

    WheelHandler {
        property real acc: 0

        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            acc += event.angleDelta.y;
            if (acc >= 120) {
                acc = 0;
                root.slotScrolled(-1);
            } else if (acc <= -120) {
                acc = 0;
                root.slotScrolled(1);
            }
        }
    }
}
