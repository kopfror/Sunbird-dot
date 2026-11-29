import QtQuick
import qs.theme

// ColorAnimation preset bound to Tokens.
//   Behavior on color { ColorAnim {} }
ColorAnimation {
    duration: Tokens.anim.duration.normal
    easing.type: Easing.BezierSpline
    easing.bezierCurve: Tokens.anim.curve.standard
}
