import QtQuick
import "../Singletons"

Flow {
    id: chips

    property var options: []
    property var current: []
    // Optional display text per option (same order as options).
    property var labels: []
    signal toggled(string key)
    // Single-choice callers listen to this one.
    signal chose(string key)

    spacing: 6

    Repeater {
        model: chips.options

        Rectangle {
            id: chipRect
            required property var modelData
            required property int index
            readonly property bool active: Array.isArray(chips.current) ? chips.current.indexOf(modelData) >= 0 : chips.current === modelData
            implicitWidth: chipText.implicitWidth + 14
            implicitHeight: 22
            radius: 11
            color: active ? Tokens.sun : Tokens.tint10
            border.width: 1
            border.color: active ? Tokens.sun : Tokens.lineSoft

            Text {
                id: chipText
                anchors.centerIn: parent
                text: (chips.labels && chips.labels.length > chipRect.index) ? String(chips.labels[chipRect.index]) : String(chipRect.modelData)
                color: chipRect.active ? Tokens.paper : Tokens.ink
                font.family: Tokens.mono
                font.pixelSize: Tokens.fMicro
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: { chips.toggled(String(chipRect.modelData)); chips.chose(String(chipRect.modelData)) }
            }
        }
    }
}
