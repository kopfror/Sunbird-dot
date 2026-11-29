pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    function brandMark(text) {
        return (text && text.length > 0) ? text : "";
    }

    function text(val, fallback) {
        return (val !== undefined && val !== null && String(val).length > 0) ? String(val) : (fallback || "");
    }
}
