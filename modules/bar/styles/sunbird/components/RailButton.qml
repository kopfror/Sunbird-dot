import QtQuick
import qs.theme
import qs.components
import "." as Local

// One square cell of the Sunbird bar: hover plate, Material icon (or custom
// children), tooltip, click (any button) and wheel steps.
//   RailButton { icon: "wifi"; tooltip: "Home"; onClicked: b => ... }
Item {
    id: root

    property string icon: ""
    property color iconColor: (hovered || active) ? Theme.onSurface : Theme.onSurfaceVariant
    property real iconFill: 0
    property int cell: 32
    property int iconSize: 18
    property string tooltip: ""
    property bool tooltipBelow: false
    // Highlighted plate (e.g. an open/active state).
    property bool active: false
    // Custom content drawn over the plate (centred on it).
    default property alias content: overlay.data
    readonly property bool hovered: mouse.containsMouse

    // Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    signal clicked(int button)
    // +1 per wheel notch up, -1 per notch down.
    signal scrolled(int steps)

    implicitWidth: cell
    implicitHeight: cell

    Rectangle {
        id: plate

        anchors.centerIn: parent
        width: root.cell
        height: root.cell
        radius: Tokens.rounding.sm
        color: root.active ? Theme.alpha(Theme.primary, 0.18) : root.hovered ? Theme.alpha(Theme.onSurface, 0.08) : "transparent"

        Behavior on color {
            ColorAnim {}
        }
    }

    MaterialIcon {
        anchors.centerIn: plate
        visible: root.icon !== ""
        icon: root.icon
        size: root.iconSize
        fill: root.iconFill
        color: root.iconColor
    }

    Item {
        id: overlay

        anchors.fill: plate
    }

    MouseArea {
        id: mouse

        property real wheelAcc: 0
        property bool tipReady: false

        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor

        onClicked: m => root.clicked(m.button)
        onWheel: w => {
            wheelAcc += w.angleDelta.y;
            while (wheelAcc >= 120) {
                wheelAcc -= 120;
                root.scrolled(1);
            }
            while (wheelAcc <= -120) {
                wheelAcc += 120;
                root.scrolled(-1);
            }
        }
        onContainsMouseChanged: {
            if (!containsMouse) {
                tipReady = false;
                wheelAcc = 0;
            }
        }
    }

    Timer {
        interval: 450
        running: mouse.containsMouse && !mouse.tipReady && root.tooltip !== ""
        onTriggered: mouse.tipReady = true
    }

    Local.RailTooltip {
        target: root
        text: root.tooltip
        below: root.tooltipBelow
        shown: mouse.containsMouse && mouse.tipReady
    }
}
