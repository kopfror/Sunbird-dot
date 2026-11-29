import QtQuick 2.15

// A SliderControl bound to a Hyprland option through Settings (live preview,
// Save / Reset). `scale` maps the option to the shown number (e.g. 100 for %).
SliderControl {
    id: s
    property var settings: null
    property string path: ""
    property real fallback: 0
    property int decimals: 0
    readonly property real current: settings ? Number(settings.hypr(path, fallback)) : fallback

    Binding on value {
        value: (s.current - s.minimumValue) / Math.max(0.0001, s.maximumValue - s.minimumValue)
        when: !s.pressed
    }
    onMoved: function(v) {
        if (!settings) return;
        const f = Math.pow(10, decimals);
        const x = Math.round((minimumValue + v * (maximumValue - minimumValue)) * f) / f;
        settings.change("hypr:" + path, x);
    }
}
