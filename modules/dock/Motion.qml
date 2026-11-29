pragma Singleton

import QtQuick
import Quickshell
import qs.config
import qs.theme

Singleton {
    id: root

    readonly property bool reduce: Config.appearance.animationScale === 0
    readonly property real _scale: Config.appearance.animationScale

    readonly property int fast: Math.max(1, Math.round(100 * _scale))
    readonly property int hover: Math.max(1, Math.round(150 * _scale))
    readonly property int thumbHover: Math.max(1, Math.round(150 * _scale))
    readonly property int standard: Math.max(1, Math.round(200 * _scale))
    readonly property int rowFade: Math.max(1, Math.round(200 * _scale))
    readonly property int normal: Math.max(1, Math.round(250 * _scale))
    readonly property int rowReveal: Math.max(1, Math.round(250 * _scale))
    readonly property int menuSlide: Math.max(1, Math.round(250 * _scale))

    readonly property int easeStandard: Easing.OutCubic
    readonly property int rowRevealCurve: Easing.OutCubic
    readonly property int menuSlideCurve: Easing.OutCubic
}
