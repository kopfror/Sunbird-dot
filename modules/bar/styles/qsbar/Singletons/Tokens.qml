pragma Singleton

import QtQuick
import Quickshell
import qs.theme as QsTheme

Singleton {
    id: root

    // Colours mapped to Sunbird / Material 3 palette
    readonly property color sun: QsTheme.Theme.primary
    readonly property color paper: QsTheme.Theme.surface
    readonly property color paperLift: QsTheme.Theme.surfaceContainerHigh ?? QsTheme.Theme.surface
    readonly property color line: QsTheme.Theme.outlineVariant ?? QsTheme.Theme.outline
    readonly property color lineSoft: QsTheme.Theme.outlineVariant ?? QsTheme.Theme.outline
    readonly property color lineStrong: QsTheme.Theme.outline

    readonly property color ink: QsTheme.Theme.onSurface
    readonly property color inkDim: QsTheme.Theme.onSurfaceVariant
    readonly property color inkMuted: QsTheme.Theme.outline
    readonly property color inkFaint: QsTheme.Theme.outline

    // bone: a neutral mid-tone (used by control-panel rail background)
    readonly property color bone: QsTheme.Theme.surfaceContainer ?? QsTheme.Theme.surface
    readonly property color inkOnBone: QsTheme.Theme.onSurface
    readonly property color inkOnBoneDim: QsTheme.Theme.onSurfaceVariant

    readonly property color alert: QsTheme.Theme.error

    readonly property color tint5: Qt.rgba(ink.r, ink.g, ink.b, 0.05)
    readonly property color tint10: Qt.rgba(ink.r, ink.g, ink.b, 0.10)
    readonly property color tint16: Qt.rgba(ink.r, ink.g, ink.b, 0.16)

    // Fonts
    readonly property string ui: QsTheme.Tokens.font.family.sans ?? ""
    readonly property string mono: QsTheme.Tokens.font.family.mono ?? "JetBrainsMono Nerd Font"
    readonly property string jp: ""
    readonly property string display: QsTheme.Tokens.font.family.sans ?? ""

    // Typography pixel sizes
    readonly property int fMicro: 9
    readonly property int fTiny: 10
    readonly property int fSmall: 11
    readonly property int fRow: 13
    readonly property int fBody: 14
    readonly property int fHero: 22

    // Geometry / layout
    property real uiScale: 1
    function px(n) { return Math.round(n * uiScale); }

    readonly property int radius: 6
    readonly property int border: 1
    readonly property int snap: dur(90)
    readonly property int move: dur(170)
    readonly property int swap: dur(210)
    readonly property int flap: dur(110)
    readonly property real trackMark: 1
    readonly property real trackLabel: 10
    readonly property int ctlH: 28

    // Spacing
    readonly property int s1: px(4)
    readonly property int s2: px(8)
    readonly property int s3: px(12)
    readonly property int s4: px(16)
    readonly property int s5: px(24)
    readonly property int s6: px(32)
    readonly property int s7: px(48)

    // Motion
    property real motionScale: 1.0
    property bool reduceMotion: false
    function dur(ms) { return reduceMotion ? 0 : Math.round(ms * motionScale); }

    readonly property int durFastSpatial: dur(350)
    readonly property int durDefaultSpatial: dur(500)
    readonly property int durSlowSpatial: dur(650)
    readonly property int durFastEffects: dur(150)
    readonly property int durDefaultEffects: dur(200)
    readonly property int durSlowEffects: dur(300)
    readonly property list<real> curveDefaultSpatial: [0.2, 0, 0, 1, 1, 1]
    readonly property int ease: Easing.OutCubic
    readonly property int easeSnap: Easing.OutQuad

    // Control Center tokens
    readonly property int cc: 320       // control center panel width
    readonly property int gap: 12
    readonly property int pad: 20

    function barEnabledFor(name) {
        return true;
    }
}
