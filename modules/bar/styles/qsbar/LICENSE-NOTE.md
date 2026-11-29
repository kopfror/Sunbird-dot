# License Note — QS Bar Style

## Origin

This bar style is ported from Ryoku (`shell/modules/bar/barstyles/qsbar/`), originally based on Quickshell Rise by HANCORE-linux.
Original authors: HANCORE-linux and the Ryoku desktop contributors.

## Licence

Licensed under the MIT License consistent with the original upstream `LICENSE` preserved in this directory.

## Changes for Sunbird

1. **Bar Style Contract**:
   - Implemented `Style.qml` conforming to Sunbird's bar style contract:
     - Root is a `Scope` (`import Quickshell`).
     - Declares `required property ShellScreen screen`.
     - Instantiates per-screen `BarSlot` panel surface and popup dismiss layer.
     - Centralizes desktop popups/panels on the primary monitor with per-screen anchor targeting via `QsBarTheme`.
     - Provides layershell namespace `sunbird-bar`.

2. **Singletons and Services**:
   - Replaced Ryoku-only imports (`Ryoku.Ui.Singletons`, `shell.services`, `Ryoku.Ui`, `Ryoku.PluginKit`, `shell.modules.stage.frame`):
     - Added local `Singletons/` module providing `Tokens`, `I18n`, `Wm`, `Spawn`, `UiPreferences`, `Icons`, `Weather`, `Updates`, `PowerProfiles`, `Audio`, `Network`, `Media`, `Tray`, and `Config`.
     - Integrated `Tokens` with Sunbird's `qs.theme` (`Theme`, `Tokens`).
     - Bound window manager operations to Sunbird's `qs.services.Hypr`.
     - Adapted PipeWire audio, NetworkManager networking, and system tray to Sunbird's service interfaces.
   - Added local `ui/` components (`Btn`, `SettingCard`, `SettingRow`, `Seg`, `Sw`, `Field`, `Step`, `Ticks`, etc.) for Control Center settings dialogs.
   - Replaced Ryoku commands (`ryoku-*`) with Sunbird IPC (`qs -c sunbird ipc call launcher toggle`, `qs -c sunbird ipc call settings open`, standard system commands).
   - Converted `Theme.qml` into `QsBarTheme` singleton managing bar layout, widgets, and popup coordination.
