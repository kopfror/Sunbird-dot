pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property var env: ({})

    function run(args) {
        Quickshell.execDetached(args);
    }

    function runApp(args, opts) {
        Quickshell.execDetached(args);
    }
}
