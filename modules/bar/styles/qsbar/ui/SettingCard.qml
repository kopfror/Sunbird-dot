import QtQuick
import "../Singletons"

Rectangle {
    id: card

    property string title: ""
    property string kana: ""
    default property alias content: col.data

    color: Tokens.paperLift
    radius: Tokens.radius
    border.width: 1
    border.color: Tokens.lineSoft
    implicitHeight: col.implicitHeight + 24
    width: parent ? parent.width : 400

    Column {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        spacing: 12
    }
}
