# License & Porting Notice

This tool (`ryogami`) is ported from Ryoku.

Original work Copyright (C) Ryoku developers.
Licensed under the GNU General Public License v3.0 or later (GPL-3.0-or-later).

---

## Porting Changes for Sunbird

This Quickshell configuration and QML module have been adapted to run independently within Sunbird without requiring the Ryoku desktop environment, Ryoku session daemon, or Ryoku-specific services.

### 1. Singletons and Theming (`tools/ryogami/Singletons/` and `tools/ryogami/qml/Ryoku/Ui/Singletons/`)
- Replaced external `Ryoku.Ui.Singletons` references with local singletons:
  - `Tokens.qml`: Dynamically reads Material-3 colour tokens from Sunbird's theme (`~/.local/state/sunbird/colors.json`) with a dark fallback.
  - `Theme.qml`: Full Material-3 palette bridge reading Sunbird colors.
  - `I18n.qml`: String translation passthrough (`I18n.tr()`).
  - `UiPreferences.qml`: Provides UI preferences and brand markings.
  - `Wm.qml`: Hyprland window manager integration and workspace/output helpers.
  - `Spawn.qml`: External process execution adapter using `Quickshell.execDetached()`.
  - `qmldir`: Exports all local singletons under the module name.

### 2. Standalone Picker Execution & Daemon Decoupling
- Decoupled `RyogamiShell.qml` and `Picker.qml` from requiring an active background `ryogami` daemon socket to show the interface.
- Screen latching defaults to the active Quickshell screen if the daemon is unreachable.
- Launcher script `scripts/wallpaper.sh` opens the picker UI directly using Quickshell.

### 3. Wallpaper Application (`scripts/apply-wallpaper.sh`)
- Wallpaper application routes through Sunbird's central `scripts/apply-wallpaper.sh`:
  - Static wallpapers applied via `awww` (`awww-daemon`).
  - Animated / video wallpapers run through `mpvpaper` / `skwd-paper`. If `skwd-paper` is missing, users are notified to install `skwd-paper-bin`.
  - Palette colours dynamically generated using Sunbird's `matugen` configuration into `~/.local/state/sunbird/colors.json`.

### 4. Removal of Ryoku-Only Services and External App Integrations
- Removed Ryoku-specific services:
  - `RiceShare` and `RiceWorkshop` (which rely on Ryoku community backends).
  - `IntegrationsTab` (which invoked `ryoku-hub`, `ryoku-palette-bridge`, and `ryoku-cmd-*` tools).
- Disabled / removed integrations in `tools/ryogami/config.json` that wrote theme files into external apps (such as kitty, ghostty, kde, vscode, vesktop, yazi, qt6ct, zen). App theming in Sunbird is managed centrally via `matugen`.
