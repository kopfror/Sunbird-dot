import QtQuick
import "../Singletons"

Row {
    id: seg

    property var options: []
    property var labels: ({})
    property string current: ""
    signal chose(string key)

    spacing: 2

    Repeater {
        model: seg.options

        Rectangle {
            id: optRect
            required property var modelData
            readonly property bool selected: seg.current === String(modelData)
            implicitWidth: optLabel.implicitWidth + 16
            implicitHeight: Tokens.ctlH || 24
            radius: Tokens.radius
            color: selected ? Tokens.sun : (ma.containsMouse ? Tokens.tint16 : Tokens.tint5)
            border.width: 1
            border.color: selected ? Tokens.sun : Tokens.lineSoft

            Text {
                id: optLabel
                anchors.centerIn: parent
                text: seg.labels[optRect.modelData] || String(optRect.modelData)
                color: optRect.selected ? Tokens.paper : Tokens.ink
                font.family: Tokens.mono
                font.pixelSize: Tokens.fSmall
            }

            MouseArea {
                id: ma
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: seg.chose(String(optRect.modelData))
            }
        }
    }
}
