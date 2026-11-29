# License Note — Python Bar Style

## Origin
Ported from Serpantinum (created by ilyamiro and contributors: https://github.com/ilyamiro/serpantinum), as adapted for Ryoku (`shell/modules/bar/barstyles/python/`).

## License
GNU Affero General Public License version 3 or later (GNU AGPL-3.0-or-later).
See `LICENSE` in this folder for the full license text.

## Changes for Sunbird
- Created `Style.qml` conforming to the Sunbird Bar Style Contract (`Scope` root with `required property ShellScreen screen`).
- Replaced external `Ryoku.Ui.Singletons` and `shell.services` imports with local singletons adapting Sunbird's `qs.theme` and `qs.services` (`Audio`, `Network`, `Bluetooth`, `Notifications`, `Hypr`, `Time`, `Config`).
- Implemented local `StageFramedLayer.qml` and `screens.js` helper.
- Removed dead imports referencing Ryoku shell internals (`visualizer/Singletons`, `stage`).
- Replaced Ryoku IPC and CLI commands with Sunbird equivalents (`qs -c sunbird ipc call ...`).
