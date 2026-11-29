import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.components

// Single square icon-only window card inside the Alt+Tab switcher.
Rectangle {
    id: card

    required property var windowData
    property bool selected: false
    signal activated()

    readonly property bool hovered: hoverArea.containsMouse
    readonly property string resolvedIcon: {
        const appClass = windowData?.appClass ?? "";
        if (!appClass)
            return "";
        void DesktopEntries.applications.values;
        const entry = DesktopEntries.heuristicLookup(appClass);
        const name = (entry && entry.icon) ? entry.icon : appClass;
        if (name.startsWith("/"))
            return "file://" + name;
        if (name.startsWith("file://"))
            return name;
        return Quickshell.iconPath(name, true);
    }

    radius: Tokens.rounding.lg
    color: selected
        ? Theme.alpha(Theme.primary, 0.18)
        : (hovered ? Theme.alpha(Theme.onSurface, 0.08) : "transparent")
    border.width: 1
    border.color: selected ? Theme.alpha(Theme.primary, 0.45) : "transparent"

    Behavior on color {
        ColorAnim {
            duration: 100
        }
    }

    Behavior on border.color {
        ColorAnim {
            duration: 100
        }
    }

    IconImage {
        anchors.centerIn: parent
        width: 48
        height: 48
        visible: card.resolvedIcon.length > 0
        source: card.resolvedIcon
        implicitSize: 48
        asynchronous: true
    }

    MaterialIcon {
        anchors.centerIn: parent
        visible: card.resolvedIcon.length === 0
        icon: "desktop_windows"
        size: 44
        fill: 1
        color: card.selected ? Theme.primary : Theme.onSurfaceVariant
    }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: card.activated()
    }
}
