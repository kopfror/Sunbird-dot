pragma ComponentBehavior: Bound

import QtQuick
import qs.theme
import qs.services
import "../../barkit" as Pill
import "../kit" as K
import "../../.." as Kairos

Column {
    id: page

    property var host

    spacing: 12

    readonly property color fill: Theme.shadow
    readonly property color ink: Theme.isDark ? "#ffffff" : Theme.onSurface
    readonly property color accent: Theme.primary
    function dim(a) { return Qt.rgba(page.ink.r, page.ink.g, page.ink.b, a) }

    Item {
        width: parent.width
        height: 36

        K.QsBack {
            id: back
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            onClicked: page.host.back()
        }
        Text {
            anchors { left: back.right; leftMargin: 12; verticalCenter: parent.verticalCenter }
            text: Kairos.I18n.tr("Display")
            color: page.ink
            font.family: Tokens.font.family.sans
            font.pixelSize: 18
            font.weight: Font.DemiBold
        }
    }

    Text {
        text: Kairos.I18n.tr("Brightness")
        color: page.dim(0.55)
        font.family: Tokens.font.family.sans
        font.pixelSize: 12
    }

    Rectangle {
        width: parent.width
        height: 72
        radius: 18
        color: page.dim(0.06)

        K.QsFader {
            anchors {
                left: parent.left; leftMargin: 14
                right: parent.right; rightMargin: 14
                verticalCenter: parent.verticalCenter
            }
            icon: "light_mode"
            value: Brightness.available ? Brightness.value : 0.5
            onMoved: (v) => Brightness.set(v)
        }
    }

    Text {
        text: Kairos.I18n.tr("Monitors")
        color: page.dim(0.55)
        font.family: Tokens.font.family.sans
        font.pixelSize: 12
    }

    Column {
        width: parent.width
        spacing: 8

        Repeater {
            model: Hypr.monitors
            delegate: Rectangle {
                id: monRow
                required property var modelData
                readonly property bool focused: monRow.modelData === Hypr.focusedMonitor
                width: parent.width
                height: 58
                radius: 16
                color: monRow.focused
                    ? Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.12)
                    : page.dim(0.05)

                Rectangle {
                    id: monDisc
                    anchors { left: parent.left; leftMargin: 9; verticalCenter: parent.verticalCenter }
                    width: 36
                    height: 36
                    radius: 18
                    color: page.dim(0.10)
                    Pill.MaterialIcon {
                        anchors.centerIn: parent
                        text: "monitor"
                        color: page.dim(0.85)
                        font.pixelSize: 20
                    }
                }

                Column {
                    anchors {
                        left: monDisc.right; leftMargin: 10
                        right: parent.right; rightMargin: 14
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 2

                    Row {
                        spacing: 8
                        Text {
                            text: monRow.modelData.name || Kairos.I18n.tr("Monitor")
                            color: page.ink
                            font.family: Tokens.font.family.sans
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                        Text {
                            visible: monRow.focused
                            text: Kairos.I18n.tr("Primary")
                            color: page.accent
                            font.family: Tokens.font.family.sans
                            font.pixelSize: 11
                        }
                    }

                    Text {
                        text: (monRow.modelData.width || 0) + " × " + (monRow.modelData.height || 0)
                            + (monRow.modelData.refreshRate ? "  @  " + Math.round(monRow.modelData.refreshRate) + " Hz" : "")
                            + (monRow.modelData.scale ? "  (" + monRow.modelData.scale.toFixed(2) + "×)" : "")
                        color: page.dim(0.6)
                        font.family: Tokens.font.family.mono
                        font.pixelSize: 11
                    }
                }
            }
        }
    }
}
