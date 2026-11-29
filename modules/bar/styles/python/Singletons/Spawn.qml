pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    function run(args) {
        if (!args || args.length === 0) return;
        Quickshell.execDetached(args);
    }

    function runApp(args, opts) {
        run(args);
    }
}
