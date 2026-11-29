pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// Material-3 colour roles.
//
// Source: ~/.local/state/sunbird/colors.json, written by matugen through
// scripts/apply-wallpaper.sh (template: matugen/templates/colors.json).
// Keys may be snake_case (matugen) or camelCase. Any role missing from the
// file, or the whole file when absent, falls back to the built-in dark palette.
// The file is watched; a newly created file is picked up by polling.
//
// Usage: color: Theme.surfaceContainer; Theme.alpha(Theme.primary, 0.12)
Singleton {
    id: root

    // "file" when colors.json was loaded, "fallback" otherwise.
    readonly property string source: _loaded ? "file" : "fallback"
    readonly property bool isDark: (_colors.mode ?? "dark") !== "light"
    readonly property string path: Paths.colorsFile

    // ---- colour roles -------------------------------------------------------
    readonly property color primary: _role("primary")
    readonly property alias onPrimary: _on.primary
    readonly property color primaryContainer: _role("primaryContainer")
    readonly property alias onPrimaryContainer: _on.primaryContainer
    readonly property color inversePrimary: _role("inversePrimary")
    readonly property color primaryFixed: _role("primaryFixed")
    readonly property color primaryFixedDim: _role("primaryFixedDim")
    readonly property alias onPrimaryFixed: _on.primaryFixed
    readonly property alias onPrimaryFixedVariant: _on.primaryFixedVariant

    readonly property color secondary: _role("secondary")
    readonly property alias onSecondary: _on.secondary
    readonly property color secondaryContainer: _role("secondaryContainer")
    readonly property alias onSecondaryContainer: _on.secondaryContainer
    readonly property color secondaryFixed: _role("secondaryFixed")
    readonly property color secondaryFixedDim: _role("secondaryFixedDim")
    readonly property alias onSecondaryFixed: _on.secondaryFixed
    readonly property alias onSecondaryFixedVariant: _on.secondaryFixedVariant

    readonly property color tertiary: _role("tertiary")
    readonly property alias onTertiary: _on.tertiary
    readonly property color tertiaryContainer: _role("tertiaryContainer")
    readonly property alias onTertiaryContainer: _on.tertiaryContainer
    readonly property color tertiaryFixed: _role("tertiaryFixed")
    readonly property color tertiaryFixedDim: _role("tertiaryFixedDim")
    readonly property alias onTertiaryFixed: _on.tertiaryFixed
    readonly property alias onTertiaryFixedVariant: _on.tertiaryFixedVariant

    readonly property color error: _role("error")
    readonly property alias onError: _on.error
    readonly property color errorContainer: _role("errorContainer")
    readonly property alias onErrorContainer: _on.errorContainer

    readonly property color background: _role("background")
    readonly property alias onBackground: _on.background
    readonly property color surface: _role("surface")
    readonly property alias onSurface: _on.surface
    readonly property color surfaceVariant: _role("surfaceVariant")
    readonly property alias onSurfaceVariant: _on.surfaceVariant
    readonly property color surfaceDim: _role("surfaceDim")
    readonly property color surfaceBright: _role("surfaceBright")
    readonly property color surfaceTint: _role("surfaceTint")
    readonly property color surfaceContainerLowest: _role("surfaceContainerLowest")
    readonly property color surfaceContainerLow: _role("surfaceContainerLow")
    readonly property color surfaceContainer: _role("surfaceContainer")
    readonly property color surfaceContainerHigh: _role("surfaceContainerHigh")
    readonly property color surfaceContainerHighest: _role("surfaceContainerHighest")
    readonly property color inverseSurface: _role("inverseSurface")
    readonly property color inverseOnSurface: _role("inverseOnSurface")

    readonly property color outline: _role("outline")
    readonly property color outlineVariant: _role("outlineVariant")
    readonly property color shadow: _role("shadow")
    readonly property color scrim: _role("scrim")
    readonly property color sourceColor: _role("sourceColor")

    // Not part of M3; fixed semantic accents that read well on dark surfaces.
    readonly property color success: isDark ? "#8fd694" : "#2e7d32"
    readonly property color warning: isDark ? "#f2c56b" : "#9a6700"

    // QML treats a declaration `onX: <expr>` as a handler for X when a
    // property X exists, so on* roles are stored here and exposed as aliases.
    QtObject {
        id: _on

        readonly property color primary: root._role("onPrimary")
        readonly property color primaryContainer: root._role("onPrimaryContainer")
        readonly property color primaryFixed: root._role("onPrimaryFixed")
        readonly property color primaryFixedVariant: root._role("onPrimaryFixedVariant")
        readonly property color secondary: root._role("onSecondary")
        readonly property color secondaryContainer: root._role("onSecondaryContainer")
        readonly property color secondaryFixed: root._role("onSecondaryFixed")
        readonly property color secondaryFixedVariant: root._role("onSecondaryFixedVariant")
        readonly property color tertiary: root._role("onTertiary")
        readonly property color tertiaryContainer: root._role("onTertiaryContainer")
        readonly property color tertiaryFixed: root._role("onTertiaryFixed")
        readonly property color tertiaryFixedVariant: root._role("onTertiaryFixedVariant")
        readonly property color error: root._role("onError")
        readonly property color errorContainer: root._role("onErrorContainer")
        readonly property color background: root._role("onBackground")
        readonly property color surface: root._role("onSurface")
        readonly property color surfaceVariant: root._role("onSurfaceVariant")
    }

    // ---- helpers ------------------------------------------------------------

    // Same colour with alpha `a` (0..1).
    function alpha(c: color, a: real): color {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    // M3 state layer: `overlay` blended over `base` at `opacity`.
    function layer(base: color, overlay: color, opacity: real): color {
        return Qt.tint(base, alpha(overlay, opacity));
    }

    // Re-reads colors.json (also exposed over IPC as `sunbird reloadTheme`).
    function reload(): void {
        file.reload();
    }

    // Plain object of every role (hex strings); handy for status dumps.
    function snapshot(): var {
        const out = {};
        for (const k of Object.keys(_fallback))
            out[k] = root[k].toString();
        return out;
    }

    // ---- internals ----------------------------------------------------------

    property bool _loaded: false
    property var _colors: ({})

    function _role(name: string): color {
        return _colors[name] ?? _fallback[name];
    }

    function _camel(key: string): string {
        return key.replace(/_([a-z])/g, (_, ch) => ch.toUpperCase());
    }

    function _parse(text: string): void {
        let raw;
        try {
            raw = JSON.parse(text);
        } catch (e) {
            console.warn(`Theme: ${root.path} is not valid JSON (${e}); keeping previous colours`);
            return;
        }
        // Accept both a flat map and matugen's {"colors": {...}} shape.
        if (raw.colors && typeof raw.colors === "object")
            raw = raw.colors;
        const parsed = {};
        for (const k of Object.keys(raw)) {
            const v = raw[k];
            if (k === "_mode" || k === "mode")
                parsed.mode = v;
            else if (typeof v === "string" && /^#[0-9a-fA-F]{6,8}$/.test(v))
                parsed[_camel(k)] = v;
        }
        _colors = parsed;
        _loaded = true;
    }

    readonly property var _fallback: ({
        background: "#111418",
        error: "#ffb4ab",
        errorContainer: "#93000a",
        inverseOnSurface: "#2e3135",
        inversePrimary: "#37618e",
        inverseSurface: "#e1e2e8",
        onBackground: "#e1e2e8",
        onError: "#690005",
        onErrorContainer: "#ffdad6",
        onPrimary: "#003259",
        onPrimaryContainer: "#d2e4ff",
        onPrimaryFixed: "#001c37",
        onPrimaryFixedVariant: "#1b4975",
        onSecondary: "#253140",
        onSecondaryContainer: "#d7e3f8",
        onSecondaryFixed: "#101c2b",
        onSecondaryFixedVariant: "#3c4858",
        onSurface: "#e1e2e8",
        onSurfaceVariant: "#c3c6cf",
        onTertiary: "#3b2947",
        onTertiaryContainer: "#f3daff",
        onTertiaryFixed: "#251431",
        onTertiaryFixedVariant: "#533f5f",
        outline: "#8d9199",
        outlineVariant: "#43474e",
        primary: "#a1c9fd",
        primaryContainer: "#1b4975",
        primaryFixed: "#d2e4ff",
        primaryFixedDim: "#a1c9fd",
        scrim: "#000000",
        secondary: "#bbc7db",
        secondaryContainer: "#3c4858",
        secondaryFixed: "#d7e3f8",
        secondaryFixedDim: "#bbc7db",
        shadow: "#000000",
        sourceColor: "#3a6ea5",
        surface: "#111418",
        surfaceBright: "#36393e",
        surfaceContainer: "#1d2024",
        surfaceContainerHigh: "#272a2f",
        surfaceContainerHighest: "#32353a",
        surfaceContainerLow: "#191c20",
        surfaceContainerLowest: "#0b0e13",
        surfaceDim: "#111418",
        surfaceTint: "#a1c9fd",
        surfaceVariant: "#43474e",
        tertiary: "#d7bee4",
        tertiaryContainer: "#533f5f",
        tertiaryFixed: "#f3daff",
        tertiaryFixedDim: "#d7bee4"
    })

    FileView {
        id: file

        path: root.path
        watchChanges: true
        printErrors: false

        onFileChanged: reload()
        onLoaded: root._parse(text())
        onLoadFailed: err => {
            if (err !== FileViewError.FileNotFound) {
                console.warn(`Theme: failed to read ${root.path}: ${FileViewError.toString(err)}`);
                return;
            }
            if (root._loaded) {
                root._loaded = false;
                root._colors = {};
            }
        }
    }

    // FileView does not notice a file that appears after startup.
    Timer {
        interval: 3000
        repeat: true
        running: !root._loaded
        onTriggered: file.reload()
    }
}
