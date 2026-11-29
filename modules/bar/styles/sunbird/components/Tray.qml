// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from caelestia-shell modules/bar/components/Tray.qml and TrayItem.qml
// (no background, not compact).
// Copyright (C) Caelestia contributors
// Modified for Sunbird, 2026-11: takes SystemTrayItem list from RailData.trayItems
// (qs.services Tray); left click activates, right click opens Sunbird's own
// TrayMenu (or secondaryActivate when no menu); hover tooltip via RailTooltip;
// hidden when empty.

pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.theme
import qs.components
import "." as Local

Item {
    id: root

    required property Local.RailTokens tokens
    // List of SystemTrayItem objects from RailData.trayItems.
    property var model: []

    // Caelestia without background: padding = spacing = padding.extraSmall.
    readonly property int padding: root.tokens.paddingExtraSmall
    readonly property int iconSize: root.tokens.iconSmall
    readonly property int slotSize: root.tokens.iconSmall + 4

    visible: root.model.length > 0
    implicitWidth: root.tokens.innerWidth
    implicitHeight: root.model.length > 0 ? layout.implicitHeight + root.padding * 2 : 0

    // One menu for all tray icons; it moves to the icon that was clicked.
    function openMenu(slot: Item): void {
        const it = slot.modelData;
        if (menu.visible && menu.handle === it.menu) {
            menu.hide();
            return;
        }
        menu.hide();
        menu.handle = it.menu;
        menu.title = it.tooltipTitle || it.title || "";
        menu.anchorItem = slot;
        // Open past the rail's edge, not over the bar.
        const right = slot.mapToItem(null, slot.width, 0).x;
        menu.gap = Math.max(8, Tokens.bar.railWidth - right + 8);   // same as the quick settings popup
        menu.show();
    }

    Local.TrayMenu {
        id: menu
    }

    Column {
        id: layout

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: root.padding
        spacing: root.tokens.spacingSmall

        Repeater {
            model: root.model

            Item {
                id: item

                required property SystemTrayItem modelData

                width: root.slotSize
                height: root.slotSize
                anchors.horizontalCenter: parent.horizontalCenter

                Image {
                    id: iconImg

                    anchors.centerIn: parent
                    width: root.iconSize
                    height: root.iconSize
                    source: item.modelData?.icon ?? ""
                    sourceSize.width: root.iconSize
                    sourceSize.height: root.iconSize
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    asynchronous: true
                }

                MaterialIcon {
                    anchors.centerIn: parent
                    visible: iconImg.status !== Image.Ready
                    icon: "apps"
                    size: root.iconSize
                    fill: 1
                    color: Theme.secondary
                }

                MouseArea {
                    id: mouseArea

                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        if (!item.modelData)
                            return;
                        if (mouse.button === Qt.RightButton) {
                            if (item.modelData.hasMenu && item.modelData.menu)
                                root.openMenu(item);
                            else
                                item.modelData.secondaryActivate();
                        } else {
                            if (item.modelData.onlyMenu && item.modelData.hasMenu && item.modelData.menu)
                                root.openMenu(item);
                            else
                                item.modelData.activate();
                        }
                    }
                }

                Local.RailTooltip {
                    target: item
                    shown: mouseArea.containsMouse
                    text: item.modelData?.tooltipTitle || item.modelData?.title || item.modelData?.id || ""
                }
            }
        }
    }
}
