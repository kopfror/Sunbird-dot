//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark

import QtQuick
import Quickshell
import qs.modules.settings

// Sunbird Settings as its own app, so reloading the shell (Super+R) leaves it open.
// Run as: qs -p ~/.config/quickshell/sunbird/settings.qml   (scripts/settings.sh starts it or calls it)
// SUNBIRD_SETTINGS_PAGE=Network opens it on that page. IPC: qs -p <this file> ipc call settings ...
// Changes reach the shell through config.json (both watch it).
ShellRoot {
    id: appRoot

    property bool shown: false

    // A file change while the window is open must not reload it (unsaved changes would be lost);
    // the new code is used the next time Settings opens.
    Component.onCompleted: {
        Quickshell.watchFiles = false;
        settings.openPage(Quickshell.env("SUNBIRD_SETTINGS_PAGE") || "");
    }

    Settings {
        id: settings
        onOpenChanged: {
            if (open)
                appRoot.shown = true;
            else if (appRoot.shown)
                Qt.quit();     // the window was closed: the app ends with it
        }
    }
}
