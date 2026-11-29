pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property bool showJapaneseGloss: false
    function brandMark(fallback) { return fallback || ""; }
    function text(jp, fallback) { return showJapaneseGloss ? jp : fallback; }
}
