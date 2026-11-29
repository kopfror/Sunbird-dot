pragma Singleton

import QtQuick
import Quickshell
import qs.config

// Design tokens: spacing, padding, rounding, typography and motion.
// Values scale with Config.appearance.{spacingScale, roundingScale,
// fontScale, animationScale}.
//
// Usage: anchors.margins: Tokens.padding.md
//        radius: Tokens.rounding.lg
//        font.pixelSize: Tokens.font.size.body
//        duration: Tokens.anim.duration.normal
//        easing.bezierCurve: Tokens.anim.curve.standard
Singleton {
    id: root

    readonly property real _sp: Config.appearance.spacingScale
    readonly property real _rd: Config.appearance.roundingScale
    readonly property real _fs: Config.appearance.fontScale
    readonly property real _an: Config.appearance.animationScale

    // Gaps between sibling items.
    readonly property QtObject spacing: QtObject {
        readonly property int xs: Math.round(2 * root._sp)
        readonly property int sm: Math.round(4 * root._sp)
        readonly property int md: Math.round(8 * root._sp)
        readonly property int lg: Math.round(12 * root._sp)
        readonly property int xl: Math.round(16 * root._sp)
        readonly property int xxl: Math.round(24 * root._sp)
    }

    // Inner padding of containers.
    readonly property QtObject padding: QtObject {
        readonly property int xs: Math.round(4 * root._sp)
        readonly property int sm: Math.round(6 * root._sp)
        readonly property int md: Math.round(10 * root._sp)
        readonly property int lg: Math.round(14 * root._sp)
        readonly property int xl: Math.round(20 * root._sp)
    }

    // Corner radii. `full` is large enough to make any pill/circle.
    readonly property QtObject rounding: QtObject {
        readonly property int none: 0
        readonly property int xs: Math.round(4 * root._rd)
        readonly property int sm: Math.round(8 * root._rd)
        readonly property int md: Math.round(12 * root._rd)
        readonly property int lg: Math.round(16 * root._rd)
        readonly property int xl: Math.round(24 * root._rd)
        readonly property int full: 1000
    }

    // Bar geometry (approved values).
    readonly property QtObject bar: QtObject {
        readonly property int height: 33
        readonly property int barHeight: 33
        readonly property int topReserve: 36
        // Follows Config.bar.railWidth (Settings > Bars > Rail width), 40..64.
        readonly property int railWidth: Math.max(40, Math.min(64, Config.bar.railWidth || 48))
        readonly property int railReserve: Math.max(40, Math.min(64, Config.bar.railWidth || 48))
        readonly property int filletRadius: 8
        readonly property int flareRadius: 18
    }

    readonly property QtObject font: QtObject {
        readonly property QtObject family: QtObject {
            readonly property string sans: Config.appearance.fontSans
            readonly property string mono: Config.appearance.fontMono
            readonly property string icon: Config.appearance.fontIcon
        }
        // Pixel sizes.
        readonly property QtObject size: QtObject {
            readonly property int tiny: Math.round(10 * root._fs)
            readonly property int small: Math.round(12 * root._fs)
            readonly property int body: Math.round(14 * root._fs)
            readonly property int large: Math.round(16 * root._fs)
            readonly property int title: Math.round(20 * root._fs)
            readonly property int headline: Math.round(28 * root._fs)
            readonly property int display: Math.round(44 * root._fs)
            readonly property int icon: Math.round(20 * root._fs)
        }
        readonly property QtObject weight: QtObject {
            readonly property int regular: Font.Normal
            readonly property int medium: Font.Medium
            readonly property int bold: Font.DemiBold
        }
    }

    readonly property QtObject anim: QtObject {
        // Milliseconds, already multiplied by Config.appearance.animationScale.
        readonly property QtObject duration: QtObject {
            readonly property int fast: Math.round(150 * root._an)
            readonly property int normal: Math.round(250 * root._an)
            readonly property int slow: Math.round(400 * root._an)
            readonly property int extraSlow: Math.round(600 * root._an)
        }
        // Cubic bezier control points for Easing.BezierSpline (M3 motion).
        readonly property QtObject curve: QtObject {
            readonly property list<real> standard: [0.2, 0, 0, 1, 1, 1]
            readonly property list<real> standardAccel: [0.3, 0, 1, 1, 1, 1]
            readonly property list<real> standardDecel: [0, 0, 0, 1, 1, 1]
            readonly property list<real> emphasized: [0.05, 0, 2 / 15, 0.06, 1 / 6, 0.4, 5 / 24, 0.82, 0.25, 1, 1, 1]
            readonly property list<real> emphasizedAccel: [0.3, 0, 0.8, 0.15, 1, 1]
            readonly property list<real> emphasizedDecel: [0.05, 0.7, 0.1, 1, 1, 1]
            readonly property list<real> expressiveSpatial: [0.38, 1.21, 0.22, 1, 1, 1]
        }
    }
}
