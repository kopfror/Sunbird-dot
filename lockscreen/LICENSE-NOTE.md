# License & Provenance Note: Sunbird Lock Screen (qylock)

## Upstream & Reference Sources

1. **qylock** (SDDM & Quickshell lockscreen)
   - Upstream repository: https://github.com/Darkkal44/qylock
   - Author: Darkkal44 and contributors
   - Vendored commit: `c2933f27b655a999911e6699e1b2c67e59cbd428`
   - License: GNU General Public License v3.0 (GPL-3.0-or-later)

2. **Ryoku quickshell-lockscreen shim**
   - Reference source: https://github.com/ryoku-dev/ryoku (`lockscreen/`)
   - Vendored at: `cde4d11e9e3d385620becdc877a0521e40a55e47`
   - License: GNU General Public License v3.0 (GPL-3.0-or-later)

## License

This software is distributed under the terms of the GNU General Public License version 3 (GPL-3.0-or-later). See the `LICENSE` file in this directory for the full license text.

## What Changed for Sunbird

1. **Trimmed Upstream Footprint**:
   - Upstream full repository contains ~40 themes with heavy third-party/game video backgrounds.
   - Only the lock runtime and open-licensed themes are kept:
     - `sunbird-dawn` (default, Sunbird's own theme; uses Rubik under SIL OFL)
     - `clockwork` (`orbital`, `tape`; procedural QML with Outfit under SIL OFL)
   - All game/third-party media themes and unused upstream README preview GIFs were removed.

2. **Decoupled from Ryoku modules and commands**:
   - Removed `Ryoku.Ui.Singletons` import:
     - `TextConstants.qml` now uses self-contained text constants.
     - Replaced `TimeFormat.is24h` with a local property that reads Sunbird's config (`~/.config/sunbird/config.json`) if present and defaults to 24h format.
     - Replaced `I18n.tr()` text strings in `lock_shell.qml` with self-contained strings.
     - Fingerprint overlay accent color now reads Sunbird's Material-3 color palette (`~/.local/state/sunbird/colors.json`) via `paletteFile`.
   - Replaced Ryoku power commands (`ryoku-host power`, `ryoku-shell suspend`) with standard `systemctl` / `loginctl` verbs.
   - Decoupled `unlock.sh` from `ryoku-qylock-unlock-prepare` and `ryoku-host`: clears proof token, triggers `loginctl unlock-session`, and sets `hyprctl keyword misc:allow_session_lock_restore 1`.
   - Decoupled security key verification from `ryoku security-key` CLI, reading config files directly under `~/.config/qylock/pam/`.

3. **PAM Integration**:
   - Shipped `sunbird-lock` (fingerprint, `pam_fprintd.so`) and `sunbird-lock-pw` (password, `pam_unix.so nullok`) in `assets/pam/`.
   - Backward compatibility symlinks retained for `ryoku-lock`, `ryoku-lock-pw`, and `qylock`.

4. **Sunbird Launcher (`scripts/lock.sh`)**:
   - Replaced `ryoku-qylock-lock` with `scripts/lock.sh`.
   - Supports `--theme <id>` to choose a theme, `--list` to enumerate available themes, and defaults to `sunbird-dawn`.
   - Supports `--preview` / `--test` mode (`QS_TESTING=1`) to launch a windowed preview without locking the Wayland compositor session.
