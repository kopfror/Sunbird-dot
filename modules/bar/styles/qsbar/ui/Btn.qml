import QtQuick
import "../Singletons"

Rectangle {
    id: btn

    property string text: ""
    property bool primary: false
    property bool armed: true
    property bool danger: false
    property string icon: ""

    signal act()

    implicitWidth: Math.max(64, label.implicitWidth + 24)
    implicitHeight: Tokens.ctlH || 28
    radius: Tokens.radius || 6
    color: {
        if (!armed) return Tokens.tint5;
        if (danger) return Tokens.alert;
        if (primary) return ma.containsMouse ? Qt.lighter(Tokens.sun, 1.1) : Tokens.sun;
        return ma.containsMouse ? Tokens.tint16 : Tokens.tint10;
    }
    border.width: primary ? 0 : 1
    border.color: Tokens.lineSoft
    opacity: armed ? 1.0 : 0.4

    Behavior on color { ColorAnimation { duration: 120 } }

    Text {
        id: label
        anchors.centerIn: parent
        text: btn.text
        color: (btn.primary || btn.danger) ? Tokens.paper : Tokens.ink
        font.family: Tokens.mono
        font.pixelSize: Tokens.fSmall
        font.weight: Font.Medium
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: btn.armed
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: btn.act()
    }
}
