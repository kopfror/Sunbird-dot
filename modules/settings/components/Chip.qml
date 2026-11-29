import QtQuick 2.15

Rectangle {
    id: root
    property string text: ""
    property bool checked: false
    property alias active: root.checked
    signal clicked()
    signal toggled(bool checked)

    implicitWidth: chipText.implicitWidth + 24
    implicitHeight: 26
    radius: 8
    color: checked ? Palette.accent : (mouseArea.containsMouse ? Palette.cardHover : Palette.page)
    border.width: checked ? 0 : 1
    border.color: checked ? Palette.transparent : (mouseArea.containsMouse ? Palette.dim : Palette.border)

    Behavior on color {
        ColorAnimation { duration: 150 }
    }
    Behavior on border.color {
        ColorAnimation { duration: 150 }
    }

    Text {
        id: chipText
        anchors.centerIn: parent
        text: root.text
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 12
        font.weight: root.checked ? Font.Medium : Font.Normal
        color: root.checked ? Palette.accentText : (mouseArea.containsMouse ? Palette.text : Palette.muted)

        Behavior on color {
            ColorAnimation { duration: 150 }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.clicked()
            root.toggled(!root.checked)
        }
    }
}
