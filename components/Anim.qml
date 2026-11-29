import QtQuick
import qs.theme

// NumberAnimation preset bound to Tokens. Override `duration` or
// `easing.bezierCurve` (e.g. Tokens.anim.curve.emphasized) per use.
//   Behavior on opacity { Anim {} }
NumberAnimation {
    duration: Tokens.anim.duration.normal
    easing.type: Easing.BezierSpline
    easing.bezierCurve: Tokens.anim.curve.standard
}
