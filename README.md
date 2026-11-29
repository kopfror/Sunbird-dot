# Sunbird

A Quickshell desktop environment for **Arch Linux + Hyprland** (Lua config), styled around the Palestine sunbird (*Cinnyris osea*).

Sunbird includes an L-shaped bar (plus switchable bar styles), dynamic Material 3 theming from your wallpaper (`matugen`), an app launcher, dashboard, quick settings, notification centre, wallpaper picker (`ryogami`), screenshot/OCR/recording overlay (`ryoshot`), lock/login screen (`sunbird-dawn` + `clockwork`), and a standalone Settings app.

## Screenshots

*(Add screenshots before tagging the first public release:)*

- `docs/screenshots/desktop.png` — Desktop with Sunbird L-bar, top clock island, and dynamic wallpaper theme
- `docs/screenshots/launcher.png` — App launcher (`Super + Space`)
- `docs/screenshots/dashboard.png` — Dashboard & notification centre (`Super + D`)
- `docs/screenshots/wallpapers.png` — Wallpaper picker (`Super + W`)
- `docs/screenshots/settings.png` — Sunbird Settings (`Super + I`)
- `docs/screenshots/lockscreen.png` — Lock / SDDM login screen (`sunbird-dawn`)

## Install

### Option 1: From the Sunbird ISO

1. Download the latest `sunbird-*.iso` release (or build it on Arch with `iso/build.sh`, which requires `archiso` and ~10 GB free disk space).
2. Write the ISO to a USB drive in DD / image mode (`dd`, Rufus DD mode, or BalenaEtcher) and boot it.
3. Run `sunbird-install` in the live environment to pick your disk, language, username, and password.
4. Reboot into SDDM (`sunbird-dawn`) and log in to Hyprland. File-manager icons (Hatter) and the optional liquid-glass plugin (`hyprglass`) finish setting up automatically in the background at first login.

### Option 2: On an existing Arch Linux system

```sh
git clone https://github.com/kopfror/Sunbird-dot.git ~/Sunbird-dot
cd ~/Sunbird-dot
scripts/install.sh
```

Flags:
- `scripts/install.sh --yes` — run every step without prompting
- `scripts/install.sh --dry-run` — print what would be done without making changes

The installer installs required pacman & AUR packages, builds the `ryogami` wallpaper picker binaries from pinned Ryoku source (`tools/ryogami/build.sh`), links `~/.config/quickshell/sunbird`, installs default Hyprland and Sunbird configs (backing up your existing `hyprland.lua`), configures GTK/icons/default apps, and optionally builds `hyprglass` and installs an SDDM login theme.

Log out and choose **Hyprland** (or run `qs -c sunbird` inside Hyprland).

## Key Shortcuts

Defaults from `hypr/sunbird.lua`, `hypr/snapshot/hyprland.lua`, and `hypr/snapshot/sunbird-config/keybinds.lua` (customisable in **Settings > Keybinds**):

| Shortcut | Action |
|---|---|
| `Super + Space` | App launcher |
| `Super + Return` | Terminal (`kitty`) |
| `Super + E` | File manager (`Nautilus`) |
| `Super + W` | Wallpaper picker |
| `Super + Shift + W` | Random wallpaper |
| `Super + I` | Sunbird Settings |
| `Super + D` | Dashboard & notifications |
| `Super + V` | Clipboard history |
| `Super + L` | Lock screen |
| `Super + Escape` | Session menu (Lock / Log out / Restart / Shut down) |
| `Super + Shift + S` | Screenshot, annotate, OCR & screen recorder (`ryoshot`) |
| `Super + Alt + S` | Quick region screenshot |
| `Super + Q` | Close window |
| `Super + Shift + Q` | Force-quit app (End task) |
| `Super + Shift + V` | Toggle floating window |
| `Super + G` | Add the focused window to the tabbed group (makes one if none) |
| `Super + Shift + G` | Group every window on the workspace |
| `Super + S` | Take the focused window out of its group |
| `Super + A` | Break all groups on the workspace up |
| `Super + Alt + Tab` / `Shift + Tab` | Next / previous window in group |
| `Alt + Tab` / `Shift + Tab` | Window switcher |
| `Super + Tab` / `Shift + Tab` | Workspace overview |
| `Super + 1..0` | Switch workspace (`+ Shift` to move window) |
| `Super + R` | Reload Sunbird shell |
| `Alt + Shift` | Switch keyboard layout (`us` / `ara`) |

## Credits

Sunbird builds on several open-source desktop projects — including **Ryoku**, **Caelestia Shell**, **qylock**, **Serpantinum**, **Omarchy**, and **Quickshell Rise**. The Iris bar style is **Based on iNiR by snowarch (https://github.com/snowarch/inir)**.

See [`CREDITS.md`](CREDITS.md) for the full list of upstream projects, icons, fonts, and license notices, and [`tools/ryogami/SOURCE.md`](tools/ryogami/SOURCE.md) for the corresponding source and build recipe for `ryogami`.

## License

Sunbird as a whole is licensed under the **GNU General Public License v3.0** (see [`LICENSE`](LICENSE)).

Ported components retain their compatible upstream licenses where required — notably `modules/bar/styles/python/` (ported from Serpantinum) remains under **GNU AGPL-3.0-or-later**, combined with GPL-3.0 under AGPL-3.0 Section 13. Full details are in [`CREDITS.md`](CREDITS.md).
