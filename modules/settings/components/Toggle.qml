import QtQuick 2.15

Rectangle {
    id: root
    property bool checked: false
    signal clicked()
    signal toggled(bool checked)

    implicitWidth: 44
    implicitHeight: 24
    radius: 12
    color: checked ? Palette.accent : (mouseArea.containsMouse ? Palette.cardHover : Palette.page)
    border.width: checked ? 0 : 1
    border.color: checked ? Palette.transparent : (mouseArea.containsMouse ? Palette.dim : Palette.borderStrong)

    Behavior on color {
        ColorAnimation { duration: 150 }
    }
    Behavior on border.color {
        ColorAnimation { duration: 150 }
    }

    Rectangle {
        id: knob
        width: 16
        height: 16
        radius: 8
        anchors.verticalCenter: parent.verticalCenter
        x: root.checked ? root.width - width - 4 : 4
        color: root.checked ? Palette.accentText : Palette.dim

        Behavior on x {
            NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
        }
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
            // Report only: the owner changes the setting and `checked` follows
            // it, so Reset and outside changes always show correctly.
            root.clicked()
            root.toggled(!root.checked)
        }
    }
}
