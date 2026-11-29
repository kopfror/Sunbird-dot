import QtQuick
import "../Singletons"

Item {
    id: row

    property string title: ""
    property string label: ""
    property string desc: ""
    property string source: ""
    property string unit: ""
    property string value: ""
    property bool divider: false
    property bool block: false
    property real controlWidth: 0
    default property alias control: ctrl.data

    implicitHeight: Math.max(36, Math.max(textCol.implicitHeight, ctrl.implicitHeight))
    width: parent ? parent.width : 300

    Column {
        id: textCol
        anchors.left: parent.left
        anchors.right: ctrl.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Text {
            text: row.title || row.label
            color: Tokens.ink
            font.family: Tokens.ui
            font.pixelSize: Tokens.fSmall
        }

        Text {
            text: row.desc
            color: Tokens.inkDim
            font.family: Tokens.ui
            font.pixelSize: Tokens.fMicro
            visible: row.desc !== ""
        }
    }

    Item {
        id: ctrl
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: row.controlWidth > 0 ? row.controlWidth : childrenRect.width
        height: Math.max(28, childrenRect.height)
    }
}
