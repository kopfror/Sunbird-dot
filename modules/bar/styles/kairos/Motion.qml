pragma Singleton

import QtQuick
import Quickshell
import qs.config
import qs.theme

// Motion tokens matching Ryoku's animation curves and durations,
// respecting Sunbird's Config.appearance.animationScale.
Singleton {
    id: root

    readonly property bool reduce: Config.appearance.animationScale === 0
    readonly property real _scale: Config.appearance.animationScale

    readonly property int fast: Math.max(1, Math.round(150 * _scale))
    readonly property int normal: Math.max(1, Math.round(250 * _scale))
    readonly property int morph: Math.max(1, Math.round(350 * _scale))
    readonly property int spatial: Math.max(1, Math.round(250 * _scale))
    readonly property int effects: Math.max(1, Math.round(200 * _scale))

    readonly property int easeStandard: Easing.OutCubic
    readonly property var spatialCurve: Tokens.anim.curve.standard
    readonly property var effectsCurve: Tokens.anim.curve.standard
}
