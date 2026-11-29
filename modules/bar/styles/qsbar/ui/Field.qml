import QtQuick
import "../Singletons"

Rectangle {
    id: root

    property alias text: input.text
    property string placeholder: ""
    property bool focusOnShow: false
    // Monospace digits (accepted for compatibility; the field is already mono).
    property bool tabular: false
    signal accepted()
    // Fired with the text on Enter and when focus leaves.
    signal committed(string value)

    implicitWidth: 200
    implicitHeight: Tokens.ctlH || 28
    radius: Tokens.radius
    color: Tokens.paper
    border.width: 1
    border.color: input.activeFocus ? Tokens.sun : Tokens.lineSoft

    TextInput {
        id: input
        anchors.fill: parent
        anchors.margins: 6
        color: Tokens.ink
        font.family: Tokens.mono
        font.pixelSize: Tokens.fSmall
        selectByMouse: true
        clip: true
        verticalAlignment: TextInput.AlignVCenter
        onAccepted: { root.accepted(); root.committed(input.text) }
        onEditingFinished: root.committed(input.text)

        Text {
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            text: root.placeholder
            color: Tokens.inkFaint
            font: input.font
            visible: !input.text && !input.activeFocus
        }
    }
}
