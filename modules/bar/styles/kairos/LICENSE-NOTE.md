# License Note — Kairos Bar Style

## Origin

This bar style is ported from Ryoku (`shell/modules/bar/barstyles/kairos/`).
Original authors: the Ryoku desktop contributors.

## Licence

Licensed under the MIT License / GPL-3.0 License consistent with Ryoku and Sunbird.

## Changes for Sunbird

1. **Bar Style Contract**:
   - Replaced Ryoku's `Scene.qml` with `Style.qml` conforming to the Sunbird bar style contract:
     - Root is a `Scope`.
     - Declares `required property ShellScreen screen`.
     - Manages its own per-screen `PanelWindow` instances for the island surface, settings window, and dismiss overlay.
     - Sets layer shell namespace `sunbird-bar` (compatible with Hyprland blur rules).

2. **Singletons and Services**:
   - Replaced `Ryoku.Ui.Singletons` with Sunbird's `qs.theme` (`Theme`, `Tokens`), `qs.services` (`Audio`, `Network`, `Bluetooth`, `Battery`, `Brightness`, `Media`, `Notifications`, `Tray`, `Hypr`, `Time`), and `qs.config` (`Config`).
   - Added local singletons `Motion.qml`, `I18n.qml`, and `Weather.qml` for animation curves, string passthrough, and graceful weather fallback.
   - Replaced custom `Devices` and `Wm` with `Brightness`, `Hypr`, and native PipeWire/Bluetooth/NetworkManager services.
   - Replaced custom Ryoku `Tray` and `Music` services with native `Quickshell.Services.SystemTray` and `Media` (`MprisPlayer`).
   - Replaced Ryoku IPC/socket writes with responsive in-memory settings in `IslandSettings.qml`.

3. **Icons & Components**:
   - Replaced `shell.barkit` with local `barkit/` containing `MaterialIcon.qml` and `GlyphIcon.qml` mapping to system Material Symbols fonts.
   - Preserved exact metrics, layout, paddings, animations, and geometry defined in `IslandMetrics.js`.
