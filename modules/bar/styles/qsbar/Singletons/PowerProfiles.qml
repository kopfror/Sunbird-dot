pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    property string profile: "balanced"
    readonly property bool available: true
    readonly property list<var> profiles: [
        { key: "power-saver", label: "Power Saver" },
        { key: "balanced", label: "Balanced" },
        { key: "performance", label: "Performance" }
    ]

    function setProfile(p) {
        profile = p;
        Quickshell.execDetached(["powerprofilesctl", "set", p]);
    }
}
