pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    function brandMark(text) {
        return (text && text.length > 0) ? text : "";
    }
}
