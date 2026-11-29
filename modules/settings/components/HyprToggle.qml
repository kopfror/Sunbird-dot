import QtQuick 2.15

// A Toggle bound to a boolean Hyprland option through Settings.
Toggle {
    id: t
    property var settings: null
    property string path: ""
    property bool fallback: false
    Binding on checked {
        value: t.settings ? !!t.settings.hypr(t.path, t.fallback) : t.fallback
    }
    onToggled: function(c) {
        if (settings) settings.change("hypr:" + path, c);
    }
}
