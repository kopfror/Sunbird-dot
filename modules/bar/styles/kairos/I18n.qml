pragma Singleton

import QtQuick
import Quickshell

// Local translation singleton providing string passthrough.
Singleton {
    id: root

    function tr(text) {
        return text;
    }
}
