pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME") ?? ""
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || `${home}/.local/state`) + "/sunbird"
    readonly property string colorsFile: `${stateDir}/colors.json`

    property bool _loaded: false
    property var _colors: ({})

    function _role(name, fallbackVal) {
        return _colors[name] ?? fallbackVal;
    }

    function _camel(key) {
        return key.replace(/_([a-z])/g, (_, ch) => ch.toUpperCase());
    }

    function _parse(text) {
        let raw;
        try {
            raw = JSON.parse(text);
        } catch (e) {
            return;
        }
        if (raw.colors && typeof raw.colors === "object")
            raw = raw.colors;
        const parsed = {};
        for (const k of Object.keys(raw)) {
            const v = raw[k];
            if (typeof v === "string" && /^#[0-9a-fA-F]{6,8}$/.test(v))
                parsed[_camel(k)] = v;
        }
        _colors = parsed;
        _loaded = true;
    }

    FileView {
        id: file
        path: root.colorsFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root._parse(text())
        onLoadFailed: (err) => {
            if (root._loaded) {
                root._loaded = false;
                root._colors = {};
            }
        }
    }

    // Colours mapped to Sunbird / Material 3 palette
    readonly property color sun: _role("primary", "#a1c9fd")
    readonly property color paper: _role("surface", "#111418")
    readonly property color paperLift: _role("surfaceContainerHigh", "#272a2f")
    readonly property color lineSoft: _role("outlineVariant", "#43474e")

    readonly property color ink: _role("onSurface", "#e1e2e8")
    readonly property color inkDim: _role("onSurfaceVariant", "#c3c6cf")
    readonly property color inkFaint: _role("outline", "#8d9199")

    readonly property color alert: _role("error", "#ffb4ab")

    readonly property color tint5: Qt.rgba(ink.r, ink.g, ink.b, 0.05)
    readonly property color tint10: Qt.rgba(ink.r, ink.g, ink.b, 0.10)
    readonly property color tint16: Qt.rgba(ink.r, ink.g, ink.b, 0.16)

    // Fonts
    readonly property string ui: ""
    readonly property string mono: "JetBrainsMono Nerd Font"
    readonly property string jp: ""

    // Geometry / layout
    readonly property int radius: 6
    readonly property int snap: 8
    readonly property int move: 4
}
