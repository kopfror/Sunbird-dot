// SPDX-License-Identifier: GPL-3.0-or-later
// Sunbird tray menu: the right-click menu of a tray app (ArtCraft, Steam, ...)
// drawn in Sunbird's style instead of the plain Qt menu. Reads the app's menu
// with QsMenuOpener; submenus open in place with a back row; check boxes and
// radio items show their state; clicking outside or Escape closes it.

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.theme
import qs.components

PopupWindow {
    id: root

    // The tray item's menu handle and the item the menu sits next to.
    property var handle: null
    property Item anchorItem: null
    property string title: ""
    property int gap: 10            // space between the icon's right edge and the menu
    property var trail: []
    readonly property var current: trail.length > 0 ? trail[trail.length - 1] : handle

    readonly property int rowHeight: 34
    readonly property int pad: 6

    function show(): void {
        trail = [];
        visible = true;
    }
    function hide(): void {
        visible = false;
    }
    // "_Open" (mnemonic marks) -> "Open"; "__" stays a real underscore.
    function label(text: string): string {
        return String(text ?? "").replace(/__/g, "\u0000").replace(/_/g, "").replace(/\u0000/g, "_");
    }

    anchor.item: anchorItem
    anchor.edges: Edges.Right
    anchor.gravity: Edges.Right
    // The anchor rect reaches past the icon by `gap`, so the menu starts there
    // (margins only shrink the rect and would not move it).
    anchor.rect.width: anchorItem ? anchorItem.width + gap : 0
    anchor.rect.height: anchorItem ? anchorItem.height : 0
    grabFocus: true
    color: "transparent"
    implicitWidth: card.width
    implicitHeight: card.height

    QsMenuOpener {
        id: opener
        menu: root.current
    }

    StyledRect {
        id: card

        width: Math.max(220, Math.min(380, col.implicitWidth + root.pad * 2))
        height: col.implicitHeight + root.pad * 2
        color: Theme.alpha(Theme.surface, 0.96)
        radius: Tokens.rounding.lg
        border.width: 1
        border.color: Theme.alpha(Theme.outlineVariant, 0.5)
        focus: true
        Keys.onEscapePressed: root.trail.length > 0 ? root.trail = root.trail.slice(0, -1) : root.hide()

        opacity: root.visible ? 1 : 0
        transform: Translate {
            x: root.visible ? 0 : -6
            Behavior on x { Anim { duration: Tokens.anim.duration.fast } }
        }
        Behavior on opacity { Anim { duration: Tokens.anim.duration.fast } }

        ColumnLayout {
            id: col

            x: root.pad
            y: root.pad
            width: card.width - root.pad * 2
            spacing: 0

            // Title (top level) or back row (inside a submenu).
            Item {
                Layout.fillWidth: true
                implicitHeight: root.rowHeight
                implicitWidth: titleRow.implicitWidth + 24
                visible: root.trail.length > 0 || root.title !== ""

                RowLayout {
                    id: titleRow
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    MaterialIcon {
                        visible: root.trail.length > 0
                        icon: "chevron_left"
                        size: 18
                        color: Theme.primary
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: root.trail.length > 0 ? root.label(root.trail[root.trail.length - 1].text) : root.title
                        color: root.trail.length > 0 ? Theme.primary : Theme.onSurfaceVariant
                        font.pixelSize: Tokens.font.size.body - 1
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: root.trail.length > 0
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.trail = root.trail.slice(0, -1)
                }
            }
            Rectangle {
                visible: root.trail.length > 0 || root.title !== ""
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 4
                implicitHeight: 1
                color: Theme.alpha(Theme.outlineVariant, 0.5)
            }

            Repeater {
                model: opener.children

                Item {
                    id: row

                    required property var modelData
                    readonly property bool sep: modelData?.isSeparator ?? false
                    readonly property bool toggles: !sep && modelData.buttonType !== QsMenuButtonType.None
                    readonly property bool radio: !sep && modelData.buttonType === QsMenuButtonType.RadioButton
                    readonly property bool on: toggles && modelData.checkState === Qt.Checked
                    readonly property bool usable: !sep && modelData.enabled

                    Layout.fillWidth: true
                    implicitHeight: sep ? 9 : root.rowHeight
                    implicitWidth: sep ? 0 : rowContent.implicitWidth + 24

                    Rectangle {
                        visible: row.sep
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        height: 1
                        color: Theme.alpha(Theme.outlineVariant, 0.5)
                    }

                    StyledRect {
                        visible: !row.sep
                        anchors.fill: parent
                        radius: Tokens.rounding.md
                        color: hover.containsMouse && row.usable
                               ? Theme.alpha(Theme.primary, hover.pressed ? 0.22 : 0.14) : "transparent"
                        Behavior on color { ColorAnim { duration: Tokens.anim.duration.fast } }
                    }

                    RowLayout {
                        id: rowContent
                        visible: !row.sep
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10
                        opacity: row.usable ? 1 : 0.4

                        // check box / radio, or the app's own icon
                        Item {
                            implicitWidth: 18
                            implicitHeight: 18
                            visible: row.toggles || icon.status === Image.Ready

                            MaterialIcon {
                                anchors.centerIn: parent
                                visible: row.toggles
                                icon: row.radio ? (row.on ? "radio_button_checked" : "radio_button_unchecked")
                                                : (row.on ? "check_box" : "check_box_outline_blank")
                                size: 18
                                fill: row.on ? 1 : 0
                                color: row.on ? Theme.primary : Theme.onSurfaceVariant
                            }
                            Image {
                                id: icon
                                anchors.fill: parent
                                visible: !row.toggles
                                source: !row.sep && !row.toggles ? String(row.modelData.icon ?? "") : ""
                                sourceSize.width: 18
                                sourceSize.height: 18
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                            }
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: row.sep ? "" : root.label(row.modelData.text)
                            color: Theme.onSurface
                            elide: Text.ElideRight
                        }
                        MaterialIcon {
                            visible: !row.sep && row.modelData.hasChildren
                            icon: "chevron_right"
                            size: 18
                            color: Theme.onSurfaceVariant
                        }
                    }

                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        enabled: row.usable
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (row.modelData.hasChildren) {
                                root.trail = root.trail.concat([row.modelData]);
                            } else {
                                row.modelData.triggered();
                                root.hide();
                            }
                        }
                    }
                }
            }
        }
    }
}
