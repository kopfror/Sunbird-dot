pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property bool showJapaneseGloss: false

    function brandMark(fallback) {
        return "◆";
    }

    // Sunbird: Ryoku's Japanese glosses are decoration we do not show.
    function text(val, fallback) {
        return root.showJapaneseGloss ? (val || fallback || "") : (fallback || "");
    }
}
