pragma Singleton

import QtQuick
import Quickshell
import qs.theme as QsTheme
import qs.config as Sb
import "../screens.js" as Screens

Singleton {
    id: root

    readonly property string sans: QsTheme.Tokens.font.family.sans
    readonly property string mono: QsTheme.Tokens.font.family.mono
    readonly property string jp: QsTheme.Tokens.font.family.sans
    readonly property string display: QsTheme.Tokens.font.family.sans

    readonly property color ink: QsTheme.Theme.onSurface
    readonly property color inkDim: QsTheme.Theme.onSurfaceVariant
    readonly property color inkMuted: QsTheme.Theme.alpha(QsTheme.Theme.onSurfaceVariant, 0.88)
    readonly property color inkFaint: QsTheme.Theme.alpha(QsTheme.Theme.onSurfaceVariant, 0.68)
    readonly property color bone: QsTheme.Theme.primary
    readonly property color inkOnBone: QsTheme.Theme.onPrimary
    readonly property color line: QsTheme.Theme.alpha(QsTheme.Theme.onSurface, 0.26)
    readonly property color lineSoft: QsTheme.Theme.alpha(QsTheme.Theme.onSurface, 0.13)
    readonly property color lineStrong: QsTheme.Theme.alpha(QsTheme.Theme.onSurface, 0.42)
    readonly property color tint5: QsTheme.Theme.alpha(QsTheme.Theme.onSurface, 0.05)
    readonly property color tint10: QsTheme.Theme.alpha(QsTheme.Theme.onSurface, 0.10)
    readonly property color tint16: QsTheme.Theme.alpha(QsTheme.Theme.onSurface, 0.16)
    readonly property color alert: QsTheme.Theme.error
    readonly property color sun: QsTheme.Theme.primary
    readonly property color paper: QsTheme.Theme.surface
    readonly property color paperLift: QsTheme.Theme.surfaceContainerHigh

    readonly property int radius: QsTheme.Tokens.rounding.sm
    readonly property real trackLabel: 0
    readonly property int snap: 150
    readonly property int move: 250
    readonly property int swap: 200

    // Settings > Bars > Show on monitors: "primary" = only the laptop screen.
    function barEnabledFor(name) {
        if (Sb.Config.bar.monitors !== "primary") return true;
        return name === Screens.primaryName(Quickshell.screens);
    }
}
