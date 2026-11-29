# License & Porting Notice

This tool (`ryoshot`) is ported from Ryoku (github.com/ryoku-dev/ryoku).

Original work Copyright (C) Ryoku developers.
Licensed under the GNU General Public License v3.0 (GPL-3).

---

## Porting Changes for Sunbird

This standalone Quickshell config has been adapted to run independently within Sunbird without requiring the Ryoku desktop environment or shell daemons.

### 1. Singletons and Theming (`tools/ryoshot/Singletons/`)
- Removed `import Ryoku.Ui.Singletons` across all QML files.
- Added local `Tokens.qml` singleton that dynamically reads Material-3 colour roles from Sunbird's theme file (`~/.local/state/sunbird/colors.json` via `FileView`) and falls back to a dark palette when absent. Configures `JetBrainsMono Nerd Font` for monospace typography and the system sans-serif font otherwise.
- Updated `Theme.qml` to bind directly to the local `Tokens` singleton.
- Added local `I18n.qml` singleton providing string passthrough (`I18n.tr()`).
- Added local `UiPreferences.qml` singleton providing `brandMark()`.
- Added local `Wm.qml` singleton reporting WM capabilities and window geometries.
- Added local `Spawn.qml` singleton mapping external process execution to `Quickshell.execDetached()`.
- Updated `Config.qml` to store configuration in `~/.config/sunbird/ryoshot.json` and enabled `copyOnSave` by default to match Sunbird clipboard conventions.
- Updated `qmldir` to export all local singletons.

### 2. Helper Commands & Subprocess Integration
- **Launcher**: Created `scripts/ryoshot.sh` to freeze the display with `grim` to a runtime temp file, export `RYOSHOT_IMAGE` (or `RYOSHOT_OPEN` if given an existing image), and start `qs -p tools/ryoshot`.
- **Grim**: Replaced `ryoku-cmd-grim` with `grim` directly in `Overlay.qml` and `shell.qml`.
- **OCR**: Replaced `ryoku-cmd-ocr` with an inline pipeline using `tesseract <image> - -l eng` piped into `wl-copy`. At runtime, checks `command -v tesseract` and sends a `notify-send` toast ("Install tesseract and tesseract-data-eng for OCR") if missing.
- **Recording**: Replaced `ryoku-shell record` with `wf-recorder -g "<geometry>"`. At runtime, checks `command -v wf-recorder` and sends a `notify-send` toast ("Install wf-recorder for screen recording") if missing.
- **Clipboard**: Replaced `ryoku-shell clip-copy` with `wl-copy --type <mime> < <file>`.
- **Sound**: Replaced `ryoku-shell sound shutter` with `canberra-gtk-play -i camera-shutter`.
- **Google Lens & Hub**: Removed the Search action button and `ryoku-cmd-google-lens` process (`searchProc`, `searchTempProc`), and removed the `HotkeyRow` / hub shortcut manager and recording launcher from `SettingsPanel.qml`.
- **Color Picker**: Added runtime `command -v magick` check in `Overlay.qml` with notification toast if ImageMagick is missing.
- **Save Location**: Screenshots default to `~/Pictures/Screenshots` and are copied to the clipboard.
