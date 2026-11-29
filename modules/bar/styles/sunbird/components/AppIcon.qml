// SPDX-License-Identifier: GPL-3.0-or-later
// Icon-theme app icon with a Material Symbols fallback glyph (based on caelestia-shell).
// Modified for Sunbird, 2026-11: uses qs.components MaterialIcon.

import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.components

Item {
    id: root

    // Icon theme name (e.g. a .desktop file's Icon= value), or an absolute file
    // path / file:// URL. Empty = fallback.
    property string iconName
    property int size: 12
    property string fallbackGlyph: "apps"
    property color fallbackColour

    // `check: true` returns "" when the theme has no such icon.
    readonly property string resolved: {
        const name = root.iconName;
        if (name.length === 0)
            return "";
        if (name.startsWith("/"))
            return "file://" + name;
        if (name.startsWith("file://"))
            return name;
        return Quickshell.iconPath(name, true);
    }

    implicitWidth: root.size
    implicitHeight: root.size

    IconImage {
        anchors.fill: parent
        visible: root.resolved.length > 0
        source: root.resolved
        implicitSize: root.size
        asynchronous: true
    }

    MaterialIcon {
        anchors.centerIn: parent
        visible: root.resolved.length === 0
        icon: root.fallbackGlyph
        size: root.size
        fill: 1
        color: root.fallbackColour
    }
}
