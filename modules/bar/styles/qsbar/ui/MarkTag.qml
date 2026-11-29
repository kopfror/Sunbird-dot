import QtQuick
import "../Singletons"

Rectangle {
    id: markTag
    property string text: ""

    implicitWidth: txt.implicitWidth + 8
    implicitHeight: 18
    radius: 3
    color: Tokens.tint10

    Text {
        id: txt
        anchors.centerIn: parent
        text: markTag.text
        color: Tokens.ink
        font.family: Tokens.mono
        font.pixelSize: Tokens.fMicro
    }
}
