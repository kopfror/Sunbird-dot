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

    readonly property bool btOn: Bluetooth.powered
    readonly property bool scanning: Bluetooth.discovering

    function devIcon(d) {
        if (!d) return "bluetooth";
        const n = String(d.name || "").toLowerCase();
        if (n.includes("head") || n.includes("wh-") || n.includes("ear") || n.includes("airpod")) return "headphones";
        if (n.includes("mouse") || n.includes("trackball")) return "mouse";
        if (n.includes("key") || n.includes("board")) return "keyboard";
        return "bluetooth";
    }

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
            text: Kairos.I18n.tr("Bluetooth")
            color: page.ink
            font.family: Tokens.font.family.sans
            font.pixelSize: 18
            font.weight: Font.DemiBold
        }
    }

    Rectangle {
        width: parent.width
        height: 60
        radius: 18
        color: page.dim(0.06)

        Row {
            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
            spacing: 12
            Pill.MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                text: "bluetooth"
                color: page.btOn ? page.accent : page.dim(0.6)
                font.pixelSize: 22
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: Kairos.I18n.tr("Bluetooth")
                color: page.ink
                font.family: Tokens.font.family.sans
                font.pixelSize: 14
                font.weight: Font.DemiBold
            }
        }

        K.QsSwitch {
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            value: page.btOn
            onToggled: Bluetooth.togglePowered()
        }
    }

    // Connected devices section
    Text {
        visible: page.btOn && Bluetooth.connectedDevices.length > 0
        text: Kairos.I18n.tr("Connected")
        color: page.dim(0.55)
        font.family: Tokens.font.family.sans
        font.pixelSize: 12
    }

    Column {
        width: parent.width
        spacing: 8
        visible: page.btOn && Bluetooth.connectedDevices.length > 0

        Repeater {
            model: Bluetooth.connectedDevices
            delegate: Rectangle {
                id: connRow
                required property var modelData
                width: parent.width
                height: 52
                radius: 16
                color: Qt.rgba(page.accent.r, page.accent.g, page.accent.b, 0.12)

                Rectangle {
                    id: connDisc
                    anchors { left: parent.left; leftMargin: 9; verticalCenter: parent.verticalCenter }
                    width: 34
                    height: 34
                    radius: 17
                    color: page.dim(0.10)
                    Pill.MaterialIcon {
                        anchors.centerIn: parent
                        text: page.devIcon(connRow.modelData)
                        color: page.dim(0.85)
                        font.pixelSize: 18
                    }
                }
                Text {
                    anchors {
                        left: connDisc.right; leftMargin: 10
                        right: connActions.left; rightMargin: 8
                        verticalCenter: parent.verticalCenter
                    }
                    text: connRow.modelData.name || connRow.modelData.address || Kairos.I18n.tr("Device")
                    color: page.ink
                    font.family: Tokens.font.family.sans
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }
                Row {
                    id: connActions
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 8
                    K.QsAction {
                        text: Kairos.I18n.tr("Disconnect")
                        onClicked: Bluetooth.disconnectDevice(connRow.modelData)
                    }
                }
            }
        }
    }

    // Paired devices section
    Text {
        visible: page.btOn && Bluetooth.pairedDevices.filter(d => !d.connected).length > 0
        text: Kairos.I18n.tr("Saved")
        color: page.dim(0.55)
        font.family: Tokens.font.family.sans
        font.pixelSize: 12
    }

    Column {
        width: parent.width
        spacing: 8
        visible: page.btOn

        Repeater {
            model: Bluetooth.pairedDevices.filter(d => !d.connected)
            delegate: Rectangle {
                id: pairRow
                required property var modelData
                width: parent.width
                height: 52
                radius: 16
                color: page.dim(0.05)

                Rectangle {
                    id: pairDisc
                    anchors { left: parent.left; leftMargin: 9; verticalCenter: parent.verticalCenter }
                    width: 34
                    height: 34
                    radius: 17
                    color: page.dim(0.10)
                    Pill.MaterialIcon {
                        anchors.centerIn: parent
                        text: page.devIcon(pairRow.modelData)
                        color: page.dim(0.85)
                        font.pixelSize: 18
                    }
                }
                Text {
                    anchors {
                        left: pairDisc.right; leftMargin: 10
                        right: pairActions.left; rightMargin: 8
                        verticalCenter: parent.verticalCenter
                    }
                    text: pairRow.modelData.name || pairRow.modelData.address || Kairos.I18n.tr("Device")
                    color: page.ink
                    font.family: Tokens.font.family.sans
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }
                Row {
                    id: pairActions
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 8
                    K.QsAction {
                        text: Kairos.I18n.tr("Connect")
                        onClicked: Bluetooth.connectDevice(pairRow.modelData)
                    }
                    K.QsAction {
                        text: Kairos.I18n.tr("Forget")
                        destructive: true
                        onClicked: Bluetooth.forget(pairRow.modelData)
                    }
                }
            }
        }
    }
}
