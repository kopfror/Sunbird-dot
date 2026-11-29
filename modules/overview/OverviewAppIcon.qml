import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.components
import qs.theme

// Resolves a Hyprland window class to a themed application icon via
// DesktopEntries, falling back to a Material Symbols glyph when unavailable.
Item {
    id: root

    property string appClass: ""
    property int size: 24
    property color fallbackColor: Theme.onSurfaceVariant

    readonly property string resolvedIcon: {
        void DesktopEntries.applications.values;
        const cls = root.appClass;
        if (!cls)
            return "";
        const entry = DesktopEntries.heuristicLookup(cls);
        const name = (entry && entry.icon) ? entry.icon : cls;
        if (name.startsWith("/"))
            return "file://" + name;
        if (name.startsWith("file://"))
            return name;
        return Quickshell.iconPath(name, true) || Quickshell.iconPath(cls.toLowerCase(), true);
    }

    implicitWidth: root.size
    implicitHeight: root.size

    IconImage {
        anchors.fill: parent
        visible: root.resolvedIcon.length > 0
        source: root.resolvedIcon
        implicitSize: root.size
        asynchronous: true
    }

    MaterialIcon {
        anchors.centerIn: parent
        visible: root.resolvedIcon.length === 0
        icon: "desktop_windows"
        size: Math.max(12, Math.round(root.size * 0.85))
        color: root.fallbackColor
    }
}
