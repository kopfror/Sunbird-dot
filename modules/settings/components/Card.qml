import QtQuick 2.15
import QtQuick.Layouts

Rectangle {
    id: root
    default property alias content: col.data

    Layout.fillWidth: true
    implicitHeight: col.implicitHeight
    color: Palette.card
    border.width: 1
    border.color: Palette.border
    radius: 16
    clip: true

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0
    }
}
