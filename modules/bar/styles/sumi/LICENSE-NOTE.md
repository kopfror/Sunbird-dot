# License Note — Sumi Bar Style

## Origin

This bar style is ported from Ryoku's built-in left rail (`shell/modules/bar/Frame.qml`, `framebars/widgets/`, `manifest.json`).
Original authors: Ryoku desktop contributors.

## Licence

Licensed under the MIT License / GPL-3.0 License consistent with Ryoku and Sunbird.

## Changes for Sunbird

1. **Bar Style Contract**:
   - Implemented `Style.qml` conforming to the Sunbird bar style contract (`Scope` with `required property ShellScreen screen`).
   - Manages its own per-screen `leftReserveZone` (48 px exclusive zone on left edge).
   - Manages its own per-screen `barWindow` (48 px wide, anchored full height along the left screen edge).
   - Sets layer shell namespace `sunbird-bar`.
2. **Paper & Ink Aesthetic**:
   - Sumi paper background (`#131312`), ink white text (`#eeeeee`), sumi grey indicators (`#a6a69c`), sumi muted labels (`#6e6e66`), and vermilion seal accent (`#c83737`).
   - 1px vertical spine border separating the rail from the workspace.
3. **Widgets**:
   - Launcher trigger button.
   - Dynamic vertical workspace pill strip (compact pills with expanded active pill, switching via click or vertical wheel scroll).
   - Media playback indicator and control button.
   - StatusNotifierItem system tray icons via `SunbirdServices.Tray`.
   - Audio volume status with scroll-wheel volume adjustment and click-to-mute.
   - Network status (Wi-Fi / Ethernet connectivity).
   - Battery level and charging indicator.
   - Vertical stacked monospace clock (hour on top, minute below, day of week abbreviation).
   - Session / power action button.
