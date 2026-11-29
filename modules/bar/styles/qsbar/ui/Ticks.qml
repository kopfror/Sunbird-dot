import QtQuick
import "../Singletons"

Item {
    id: root

    property color color: Tokens.line
    property real arm: 10
    property real thickness: 1

    Rectangle { x: 0; y: 0; width: root.arm; height: root.thickness; color: root.color }
    Rectangle { x: 0; y: 0; width: root.thickness; height: root.arm; color: root.color }
    Rectangle { x: parent.width - root.arm; y: 0; width: root.arm; height: root.thickness; color: root.color }
    Rectangle { x: parent.width - root.thickness; y: 0; width: root.thickness; height: root.arm; color: root.color }
    Rectangle { x: 0; y: parent.height - root.thickness; width: root.arm; height: root.thickness; color: root.color }
    Rectangle { x: 0; y: parent.height - root.arm; width: root.thickness; height: root.arm; color: root.color }
    Rectangle { x: parent.width - root.arm; y: parent.height - root.thickness; width: root.arm; height: root.thickness; color: root.color }
    Rectangle { x: parent.width - root.thickness; y: parent.height - root.arm; width: root.thickness; height: root.arm; color: root.color }
}
