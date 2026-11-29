import QtQuick
import qs.theme

// Travelling dot overlay in topBar coordinates: glides from the centre clock
// island's right edge to the docked PrivacyIndicator in the right row.
Item {
    id: root

    anchors.fill: parent
    visible: glideAnim.running
    z: 20

    property color dotColor: Theme.warning
    property real startX: 0
    property real endX: 0

    function trigger(fromX: real, toX: real, accent: color): void {
        startX = fromX;
        endX = toX;
        dotColor = accent;
        dot.x = fromX - dot.width / 2;
        dot.opacity = 1;
        dot.scale = 1;
        glideAnim.restart();
    }

    Rectangle {
        id: dot

        y: (root.height - height) / 2
        width: 8
        height: 8
        radius: 4
        color: root.dotColor

        Rectangle {
            anchors.centerIn: parent
            width: 14
            height: 14
            radius: 7
            color: Theme.alpha(root.dotColor, 0.28)
        }
    }

    ParallelAnimation {
        id: glideAnim

        NumberAnimation {
            target: dot
            property: "x"
            from: root.startX - dot.width / 2
            to: root.endX - dot.width / 2
            duration: 380
            easing.type: Easing.OutCubic
        }
        SequentialAnimation {
            PauseAnimation { duration: 240 }
            NumberAnimation {
                target: dot
                property: "opacity"
                from: 1
                to: 0
                duration: 140
                easing.type: Easing.OutCubic
            }
        }
        SequentialAnimation {
            NumberAnimation {
                target: dot
                property: "scale"
                from: 0.8
                to: 1.2
                duration: 140
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: dot
                property: "scale"
                from: 1.2
                to: 0.9
                duration: 240
                easing.type: Easing.OutCubic
            }
        }
    }
}
