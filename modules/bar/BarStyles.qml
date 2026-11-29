pragma Singleton

import QtQuick
import Quickshell
import "styles/styles.js" as StylesRegistry

// QML singleton exposing the bar styles registry.
Singleton {
    id: root

    readonly property var styles: StylesRegistry.styles

    function getStyles(): var {
        return StylesRegistry.getStyles();
    }

    function hasStyle(id: string): bool {
        return StylesRegistry.hasStyle(id);
    }

    function getStyle(id: string): var {
        return StylesRegistry.getStyle(id);
    }
}
