import QtQuick 2.15

Text {
    id: root
    property string name: ""
    property int size: 18
    color: Palette.text

    text: name
    font.family: "Material Symbols Rounded"
    font.pixelSize: size
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
}
