pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "screens.js" as Screens

Scope {
    id: root

    required property ShellScreen screen

    readonly property bool isPrimary: {
        const screens = Screens.uniqueByName(Quickshell.screens);
        return screens.length > 0 && !!root.screen && screens[0].name === root.screen.name;
    }

    Loader {
        active: root.isPrimary
        source: active ? Qt.resolvedUrl("Host.qml") : ""
    }
}
