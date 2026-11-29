import QtQuick
import QtQuick.Shapes
import qs.theme

// A ring that fills clockwise from the top, 0..1 (Caelestia's CircularProgress).
Item {
    id: root

    property real value: 0
    property real strokeWidth: 6
    property color fgColour: Theme.primary
    property color bgColour: Theme.alpha(Theme.onSurface, 0.1)
    property int implicitSize: 56

    readonly property real clamped: Math.max(0, Math.min(1, value))
    property real shown: clamped
    Behavior on shown { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }

    implicitWidth: implicitSize
    implicitHeight: implicitSize

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: root.bgColour
            strokeWidth: root.strokeWidth
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: (Math.min(root.width, root.height) - root.strokeWidth) / 2
                radiusY: radiusX
                startAngle: -90
                sweepAngle: 360
            }
        }
        ShapePath {
            strokeColor: root.fgColour
            strokeWidth: root.strokeWidth
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: (Math.min(root.width, root.height) - root.strokeWidth) / 2
                radiusY: radiusX
                startAngle: -90
                sweepAngle: 360 * root.shown
            }
        }
    }
}
