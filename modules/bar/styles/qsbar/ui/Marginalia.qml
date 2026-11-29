import QtQuick
import "../Singletons"

Row {
    id: root

    property string kana: ""
    property string index: ""
    property string label: ""
    property bool chevrons: true

    spacing: 6

    Text {
        visible: false   // Sunbird: no Japanese gloss
        text: root.kana
        color: Tokens.inkDim
        font.family: Tokens.mono
        font.pixelSize: Tokens.fMicro
    }

    Text {
        visible: root.index !== ""
        text: root.index
        color: Tokens.inkDim
        font.family: Tokens.mono
        font.pixelSize: Tokens.fMicro
    }

    Text {
        visible: root.label !== ""
        text: root.label
        color: Tokens.inkDim
        font.family: Tokens.mono
        font.pixelSize: Tokens.fMicro
    }

    Text {
        visible: root.chevrons
        text: "»"
        color: Tokens.inkFaint
        font.family: Tokens.mono
        font.pixelSize: Tokens.fMicro
    }
}
