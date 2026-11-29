pragma Singleton

import QtQuick
import Quickshell

// Sunbird stand-in for Ryoku's UI preferences (Japanese gloss, brand mark).
Singleton {
    id: root

    readonly property bool showJapaneseGloss: false   // Sunbird: no Ryoku Japanese decoration
    // Sunbird has no 力 mark: use a plain "S".
    function brandMark(fallback) { return "S"; }
    function shippedText(text, jp, en) { return (text && String(text).length > 0) ? text : en; }
    function text(jp, fallback) { return showJapaneseGloss ? jp : fallback; }
}
