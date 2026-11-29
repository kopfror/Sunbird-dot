# License Note — Iris (Shima) Bar Style

## Origin

This bar style is ported from Ryoku (`shell/modules/bar/barstyles/iris/Scene.qml`) and iNiR v2.33.0 (`inir/`, `shima-overlay/`).
Original authors: snowarch (iNiR) and the Ryoku desktop contributors.

## Licence

Licensed under the GNU General Public License v3.0 (GPL-3.0) consistent with iNiR and Ryoku.

## Changes for Sunbird

1. **Bar Style Contract**:
   - Implemented `Style.qml` conforming to the Sunbird bar style contract:
     - Root is a `Scope`.
     - Declares `required property ShellScreen screen`.
     - Hosts `ShellIrisCriticalPanels` on primary display with multi-output fanning via Quickshell variants.
     - Preserves `IrisReservations` and `IrisBar` (dynamic island).
2. **Import Resolution & Bundling**:
   - Embedded the required iNiR runtime modules (`inir/modules/common`, `inir/modules/iris`, `inir/services`, `defaults/`) self-contained under `modules/bar/styles/iris/`.
   - Converted all `import inir.*` and `import Ryoku.*` statements to relative paths within the style directory.
   - Stripped synthetic module headers from local `qmldir` files so Quickshell treats them as local directory modules and singletons.
3. **Bridge Singletons**:
   - Created `Singletons/` adapter layer:
     - `Tokens.qml`: bridges Sunbird theme tokens (paper, ink, sun, bone, alert, line) to IrisStyle.
     - `Wm.qml`: bridges Sunbird Hypr service (`SunbirdServices.Hypr`, `Quickshell.Hyprland`).
     - `Network.qml`: bridges Sunbird Network service (`SunbirdServices.Network`).
     - `I18n.qml`, `TimeFormat.qml`, `OsdFeed.qml`, `Dock.qml`, `Equalizer.qml`, `Session.qml`, `Polkit.qml`, `Notifs.qml`, `Tray.qml`.
     - `StageFramedLayer.qml`: provides container and mask mapping without requiring Ryoku Stage Editor.
     - `Ui/FileDialogHost.qml`: lightweight stub for avatar picker.
4. **Boot Seeding**:
   - Updated `Config.qml` to self-seed on completion from `IrisDefaults.config()` so `Config.ready` becomes active immediately without waiting for Ryoku daemon socket.
