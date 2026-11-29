pragma Singleton
import QtQuick
import Quickshell
import qs.theme as SunbirdTheme

QtObject {
    id: root

    readonly property int radius: SunbirdTheme.Tokens.rounding.sm
    readonly property int s1: SunbirdTheme.Tokens.spacing.xs
    readonly property int s2: SunbirdTheme.Tokens.spacing.sm
    readonly property int s3: SunbirdTheme.Tokens.spacing.md
    readonly property int s4: SunbirdTheme.Tokens.spacing.lg
    readonly property int s5: 20
    readonly property int s6: SunbirdTheme.Tokens.spacing.xxl
    readonly property int s7: 32

    readonly property color sun: SunbirdTheme.Theme.primary
    readonly property color paper: SunbirdTheme.Theme.surface
    readonly property color paperLift: SunbirdTheme.Theme.surfaceContainerHigh
    readonly property color lineSoft: SunbirdTheme.Theme.outlineVariant
    readonly property color ink: SunbirdTheme.Theme.onSurface
    readonly property color inkDim: SunbirdTheme.Theme.onSurfaceVariant
    readonly property color inkFaint: SunbirdTheme.Theme.outline
    readonly property color alert: SunbirdTheme.Theme.error

    readonly property string mono: "JetBrainsMono Nerd Font"
    readonly property string ui: ""
    readonly property bool reduceMotion: false
}
