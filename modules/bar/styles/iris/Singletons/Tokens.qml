pragma Singleton
import QtQuick
import qs.theme as SunbirdTheme

QtObject {
    id: root

    readonly property string ui: SunbirdTheme.Tokens.font?.family?.sans ?? "Sans"
    readonly property string display: SunbirdTheme.Tokens.font?.family?.sans ?? "Sans"
    readonly property string mono: SunbirdTheme.Tokens.font?.family?.mono ?? "Monospace"
    readonly property string jp: "Noto Sans CJK JP"

    readonly property bool light: !SunbirdTheme.Theme.isDark
    readonly property bool reduceMotion: false

    readonly property color bg: SunbirdTheme.Theme.surfaceContainer
    readonly property color fg: SunbirdTheme.Theme.onSurface
    readonly property color sun: SunbirdTheme.Theme.primary

    readonly property color paper: bg
    readonly property color paperLift: SunbirdTheme.Theme.surfaceContainerHigh
    readonly property color ink: fg
    readonly property color inkDim: SunbirdTheme.Theme.onSurfaceVariant
    readonly property color inkMuted: SunbirdTheme.Theme.alpha(SunbirdTheme.Theme.onSurface, 0.6)

    readonly property color _onPrimary: SunbirdTheme.Theme.onPrimary
    readonly property alias onPrimary: root._onPrimary
    readonly property color _onSurface: SunbirdTheme.Theme.onSurface
    readonly property alias onSurface: root._onSurface
    readonly property color _onPrimaryContainer: SunbirdTheme.Theme.onPrimaryContainer
    readonly property alias onPrimaryContainer: root._onPrimaryContainer
    readonly property color _onSecondary: SunbirdTheme.Theme.onSecondary
    readonly property alias onSecondary: root._onSecondary
    readonly property color _onSecondaryContainer: SunbirdTheme.Theme.onSecondaryContainer
    readonly property alias onSecondaryContainer: root._onSecondaryContainer

    // Ryoku's "bone" is the pale paper that ink sits on: the inverse surface
    // (light in dark mode), with the inverse ink on it (dark), so a pale
    // accent always gets dark text.
    readonly property color inkOnBone: SunbirdTheme.Theme.inverseOnSurface
    readonly property color bone: SunbirdTheme.Theme.inverseSurface
    readonly property color alert: SunbirdTheme.Theme.error
    readonly property color line: SunbirdTheme.Theme.outlineVariant
    readonly property color lineStrong: SunbirdTheme.Theme.outline
    readonly property color tint16: SunbirdTheme.Theme.alpha(SunbirdTheme.Theme.primary, 0.16)
}
