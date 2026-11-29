import QtQuick
import "../Singletons"

Rectangle {
    id: sw

    property bool on: false
    signal act()
    signal toggled(bool value)

    width: 36
    height: 20
    radius: 10
    color: on ? Tokens.sun : Tokens.lineSoft
    Behavior on color { ColorAnimation { duration: 150 } }

    Rectangle {
        width: 16
        height: 16
        radius: 8
        y: 2
        x: sw.on ? parent.width - 18 : 2
        color: sw.on ? Tokens.paper : Tokens.ink
        Behavior on x { NumberAnimation { duration: 150 } }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            sw.on = !sw.on;
            sw.toggled(sw.on);
            sw.act();
        }
    }
}
