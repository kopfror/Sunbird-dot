pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import qs.theme
import qs.components
import "."

Item {
    id: menu

    readonly property bool pinned: DockService.menuPinned
    readonly property int count: DockService.menuCount

    readonly property var rows: {
        const r = [];
        r.push({ key: "open", icon: "launch", label: menu.count > 0 ? I18n.tr("New window") : I18n.tr("Open") });
        r.push({ key: "pin", icon: menu.pinned ? "keep_off" : "keep", label: menu.pinned ? I18n.tr("Unpin") : I18n.tr("Pin") });
        if (menu.count > 0)
            r.push({ key: "close", icon: "close", label: I18n.tr("Close") });
        return r;
    }

    function close() { DockService.closeMenu(); }
    function act(key) {
        if (key === "open")
            DockService.menuActOpen();
        else if (key === "pin")
            DockService.menuActPin();
        else
            DockService.menuActClose();
    }

    implicitWidth: 196
    implicitHeight: card.height

    RectangularShadow {
        anchors.fill: card
        radius: card.radius
        blur: 16
        spread: 0
        offset: Qt.vector2d(0, 4)
        color: Qt.rgba(Theme.shadow.r, Theme.shadow.g, Theme.shadow.b, 0.5)
        visible: !Perf.shadowsDisabled
        z: -1
    }

    Rectangle {
        id: card
        width: parent.width
        height: col.implicitHeight + 16
        radius: Tokens.rounding.md
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.outlineVariant

        MouseArea { anchors.fill: parent }

        Column {
            id: col
            x: 8
            y: 8
            width: parent.width - 16
            spacing: 4

            Repeater {
                model: menu.rows
                delegate: Rectangle {
                    id: rowBtn
                    required property var modelData
                    width: col.width
                    height: 32
                    radius: Tokens.rounding.sm
                    color: rowHover.hovered ? Theme.surfaceContainerHighest : "transparent"

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        MaterialIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: rowBtn.modelData.icon
                            size: 16
                            color: rowBtn.modelData.key === "close" ? Theme.error : Theme.onSurface
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: rowBtn.modelData.label
                            color: rowBtn.modelData.key === "close" ? Theme.error : Theme.onSurface
                            font.family: Tokens.font.family.sans
                            font.pixelSize: 12
                        }
                    }

                    HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onSingleTapped: menu.act(rowBtn.modelData.key) }
                }
            }
        }
    }
}
