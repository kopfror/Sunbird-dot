// SPDX-License-Identifier: GPL-3.0-or-later
// Sizes for the rail items, taken from Caelestia's bar tokens.
// Values ported from: plugin/src/Caelestia/Config/tokens.hpp (spacing, padding,
// bar innerWidth) and appearanceconfig.hpp (icon and body font sizes).
// Copyright (C) Caelestia contributors
// Modified for Sunbird, 2026-11: scales dynamically from Tokens.bar.railWidth
// (40..64 px, default 48 = 0.8x Caelestia's 60 px) using Sunbird's qs.theme.

import QtQuick
import qs.theme

QtObject {
    id: tokens

    // 1 = Caelestia's 60 px rail; 0.8 = 48 px (default).
    readonly property real itemScale: Tokens.bar.railWidth / 60.0

    function scaled(v: real): int {
        return Math.max(1, Math.round(v * tokens.itemScale));
    }

    // Tokens.sizes.bar.innerWidth: width of capsules and items.
    readonly property int innerWidth: scaled(40)
    // BarWrapper padding (10) on each side, and the resulting rail width.
    readonly property int sidePadding: scaled(10)
    readonly property int railWidth: Tokens.bar.railWidth

    // Capsule fill (workspaces and status).
    readonly property color capsuleColour: Theme.surfaceContainerHigh

    // Tokens.padding.* / Tokens.spacing.*.
    readonly property int paddingExtraSmall: scaled(4)
    readonly property int paddingSmall: scaled(8)
    readonly property int paddingMedium: scaled(12)
    readonly property int paddingLarge: scaled(16)
    readonly property int spacingExtraSmall: scaled(4)
    readonly property int spacingSmall: scaled(8)
    readonly property int spacingMedium: scaled(12)

    // Material Symbols sizes.
    readonly property int iconSmall: Math.max(14, scaled(20))
    readonly property int iconMedium: Math.max(16, scaled(24))

    // Workspace slot: innerWidth - padding.small.
    readonly property int workspaceSlot: scaled(40 - 8)
}
