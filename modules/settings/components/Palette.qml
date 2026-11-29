pragma Singleton
import QtQuick 2.15

// Sunbird Settings colour palette — restored exactly from ~/sunbird-looks/settings/ and STYLE.md.
QtObject {
    // ── Base Canvas & Backgrounds ──────────────────────────────────────────────
    readonly property color page: "#000000"
    readonly property color window: "#050505"
    readonly property color sidebar: "#0a0a0a"
    readonly property color titlebar: "#0a0a0a"
    readonly property color card: "#111111"
    readonly property color cardHover: "#171717"
    readonly property color cardSelected: "#141414"
    readonly property color surfaceLowest: "#000000"
    readonly property color surfaceLow: "#0d0d0d"
    readonly property color surfaceElevated: "#1c1c1c"
    readonly property color badgeBg: "#1c1c1c"

    // ── Borders & Dividers ─────────────────────────────────────────────────────
    readonly property color border: "#1f1f1f"
    readonly property color borderStrong: "#2e2e2e"
    readonly property color borderHover: "#525252"
    readonly property color borderFocus: "#ffffff"

    // ── Typography & Glyph Roles ───────────────────────────────────────────────
    readonly property color text: "#f5f5f5"
    readonly property color muted: "#888888"
    readonly property color dim: "#525252"
    readonly property color subtext: "#666666"

    // ── Accents & Controls ─────────────────────────────────────────────────────
    readonly property color accent: "#ffffff"
    readonly property color accentText: "#000000"
    readonly property color buttonHover: "#d8d8d8"
    readonly property color sliderTrack: "#2e2e2e"
    readonly property color sliderTrackHover: "#383838"

    // ── Aliases & Utilities ────────────────────────────────────────────────────
    readonly property color onSurface: text
    readonly property color onSurfaceVariant: muted
    readonly property color outline: dim
    readonly property color outlineVariant: border
    readonly property color white: "#ffffff"
    readonly property color black: "#000000"
    readonly property color transparent: "transparent"
}
