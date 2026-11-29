import QtQuick

Item {
    id: entrance

    property int index: 0
    default property alias content: col.data

    implicitHeight: col.implicitHeight
    implicitWidth: col.implicitWidth

    Column {
        id: col
        anchors.left: parent ? parent.left : undefined
        anchors.right: parent ? parent.right : undefined
        spacing: 8
    }
}
