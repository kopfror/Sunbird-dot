pragma Singleton

import QtQuick
import Quickshell
import qs.theme as QsTheme

Singleton {
    id: root

    readonly property string fontPrimary: QsTheme.Tokens.font?.family?.sans ?? "Sans"
    readonly property string fontJp: QsTheme.Tokens.font?.family?.sans ?? "Sans"
    readonly property string mark: "adjust"
    readonly property string markSource: ""

    readonly property color primary: QsTheme.Theme.primary
    // "on…" colours go through aliases: a plain property named on<Upper> read as black.
    readonly property color _onPrimary: QsTheme.Theme.onPrimary
    readonly property alias onPrimary: root._onPrimary
    readonly property color primaryContainer: QsTheme.Theme.primaryContainer
    readonly property color _onPrimaryContainer: QsTheme.Theme.onPrimaryContainer
    readonly property alias onPrimaryContainer: root._onPrimaryContainer

    readonly property color secondary: QsTheme.Theme.secondary
    readonly property color _onSecondary: QsTheme.Theme.onSecondary
    readonly property alias onSecondary: root._onSecondary
    readonly property color secondaryContainer: QsTheme.Theme.secondaryContainer
    readonly property color _onSecondaryContainer: QsTheme.Theme.onSecondaryContainer
    readonly property alias onSecondaryContainer: root._onSecondaryContainer

    readonly property color tertiary: QsTheme.Theme.tertiary
    readonly property color _onTertiary: QsTheme.Theme.onTertiary
    readonly property alias onTertiary: root._onTertiary
    readonly property color tertiaryContainer: QsTheme.Theme.tertiaryContainer
    readonly property color _onTertiaryContainer: QsTheme.Theme.onTertiaryContainer
    readonly property alias onTertiaryContainer: root._onTertiaryContainer

    readonly property color surface: QsTheme.Theme.surface
    readonly property color _onSurface: QsTheme.Theme.onSurface
    readonly property alias onSurface: root._onSurface
    readonly property color surfaceVariant: QsTheme.Theme.surfaceVariant
    readonly property color _onSurfaceVariant: QsTheme.Theme.onSurfaceVariant
    readonly property alias onSurfaceVariant: root._onSurfaceVariant

    readonly property color surfaceContainerLowest: QsTheme.Theme.surfaceContainerLowest
    readonly property color surfaceContainerLow: QsTheme.Theme.surfaceContainerLow
    readonly property color surfaceContainer: QsTheme.Theme.surfaceContainer
    readonly property color surfaceContainerHigh: QsTheme.Theme.surfaceContainerHigh
    readonly property color surfaceContainerHighest: QsTheme.Theme.surfaceContainerHighest

    readonly property color outline: QsTheme.Theme.outline
    readonly property color outlineVariant: QsTheme.Theme.outlineVariant
    readonly property color error: QsTheme.Theme.error

    function alpha(c, a) {
        return QsTheme.Theme.alpha(c, a);
    }

    function inkOn(bg, ink, contrast) {
        return ink !== undefined ? ink : onSurface;
    }

    function blend(c1, c2, ratio) {
        const r = (ratio !== undefined) ? ratio : (c1.a || 0.5);
        return Qt.rgba(
            c1.r * r + c2.r * (1 - r),
            c1.g * r + c2.g * (1 - r),
            c1.b * r + c2.b * (1 - r),
            1
        );
    }
}
