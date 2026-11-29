// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from caelestia-shell modules/bar/components/ActiveWindow.qml.
// Copyright (C) Caelestia contributors
// Modified for Sunbird, 2026-11: plain inputs (RailData: Hypr.activeWindowTitle
// / activeWindowClass), one title (no cross-fade), no popout, no hover/click
// handling; hidden when no window is focused; height capped at maxLength.

pragma ComponentBehavior: Bound

import QtQuick
import qs.theme
import qs.components
import "." as Local

Item {
    id: root

    required property Local.RailTokens tokens
    // Focused window title; "" = nothing focused (component is hidden).
    property string title: ""
    // Material Symbols glyph for the app's category (Caelestia:
    // Icons.getAppCategoryIcon(class, "desktop_windows")), from RailData.
    property string iconGlyph: "desktop_windows"
    // Longest the rotated title may get (Caelestia `maxHeight`), set by the parent.
    property real maxLength: 200
    // Caelestia: colour = m3primary.
    property color colour: Theme.primary

    readonly property bool hasWindow: root.title.length > 0

    visible: hasWindow
    // Full item width (even, like the rail) so centring in the rail lands on
    // whole pixels; Caelestia uses max(icon width, title line height).
    implicitWidth: root.tokens.innerWidth
    // Capped so a title that TextMetrics under-measures (letter spacing) can
    // never push the neighbours; `clip` cuts the rest.
    implicitHeight: hasWindow
        ? Math.max(0, Math.min(root.maxLength, label.implicitWidth))
        : 0
    clip: true

    MaterialIcon {
        id: icon

        visible: false
        // Whole-pixel centring: a half-pixel x shifts the glyph right on snapping.
        x: Math.round((root.width - implicitWidth) / 2)
        icon: root.iconGlyph
        size: root.tokens.iconSmall
        color: root.colour
    }

    TextMetrics {
        id: metrics

        text: root.title
        font.family: Tokens.font.family.sans
        font.pixelSize: Math.max(10, root.tokens.scaled(16))
        font.letterSpacing: 1.4 * root.tokens.itemScale
        elide: Qt.ElideRight
        elideWidth: Math.max(0, root.maxLength)
    }

    FontMetrics {
        id: fontMetrics

        font: metrics.font
    }

    Text {
        id: label

        // Centre the letters' ink, not the line box: rotated 90 degrees, the
        // line box's descent sits on the left and the space above the caps on
        // the right, which pushed the ink 1-2 px off centre. Rotated, a text
        // point (x, y) lands at (h - y, x), so the ink's x centre in the item is
        // h - ascent - inkTop - inkHeight / 2 (inkTop is relative to the baseline).
        x: Math.round(root.width / 2 - (label.implicitHeight - fontMetrics.ascent - metrics.tightBoundingRect.y - metrics.tightBoundingRect.height / 2))
        // Name only, no icon above it (user).
        anchors.top: parent.top

        text: metrics.elidedText
        font: metrics.font
        color: root.colour
        horizontalAlignment: Text.AlignLeft

        // Caelestia: rotate 90 degrees about the centre of the first glyph box,
        // then swap width and height so the column reserves the rotated size.
        transform: Rotation {
            angle: 90
            origin.x: label.implicitHeight / 2
            origin.y: label.implicitHeight / 2
        }
        width: implicitHeight
        height: implicitWidth
    }
}
