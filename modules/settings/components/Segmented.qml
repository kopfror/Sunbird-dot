import QtQuick 2.15
import QtQuick.Layouts

Rectangle {
    id: root
    property var options: ["1×", "1.5×", "2×"]
    property int currentIndex: 0
    signal selected(int index, string option)

    implicitWidth: row.implicitWidth + 8
    implicitHeight: 32
    color: Palette.page
    radius: 12

    // Sliding active pill
    Rectangle {
        id: activePill
        property Item activeItem: repeater.count > root.currentIndex && root.currentIndex >= 0
                                  ? repeater.itemAt(root.currentIndex)
                                  : null
        visible: activeItem !== null
        x: activeItem ? activeItem.x + row.x : 4
        y: 4
        width: activeItem ? activeItem.width : 0
        height: 24
        radius: 8
        color: Palette.accent

        Behavior on x {
            NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
        }
        Behavior on width {
            NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
        }
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 2

        Repeater {
            id: repeater
            model: root.options

            Rectangle {
                id: segBtn
                required property var modelData
                required property int index

                implicitWidth: segText.implicitWidth + 24
                implicitHeight: 24
                radius: 8
                color: root.currentIndex === segBtn.index ? Palette.transparent : (segMouseArea.containsMouse ? Palette.cardHover : Palette.transparent)

                Behavior on color {
                    ColorAnimation { duration: 150 }
                }

                Text {
                    id: segText
                    anchors.centerIn: parent
                    text: segBtn.modelData
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12
                    font.weight: root.currentIndex === segBtn.index ? Font.Medium : Font.Normal
                    color: root.currentIndex === segBtn.index ? Palette.accentText : (segMouseArea.containsMouse ? Palette.text : Palette.muted)

                    Behavior on color {
                        ColorAnimation { duration: 150 }
                    }
                }

                MouseArea {
                    id: segMouseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.selected(segBtn.index, segBtn.modelData)
                    }
                }
            }
        }
    }
}
