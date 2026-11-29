<p align="center">
  <img src="docs/images/banner.jpg" alt="Sunbird" width="100%">
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Arch_Linux-1793D1?style=for-the-badge&logo=archlinux&logoColor=white" alt="Arch Linux">
  <img src="https://img.shields.io/badge/Hyprland-58E1FF?style=for-the-badge&logo=hyprland&logoColor=black" alt="Hyprland">
  <img src="https://img.shields.io/badge/Quickshell-QML-5b6ee1?style=for-the-badge" alt="Quickshell">
  <img src="https://img.shields.io/badge/License-GPL--3.0-f2b866?style=for-the-badge" alt="GPL-3.0">
</p>

<p align="center">
  <b>Sunbird</b> is a complete desktop for Arch Linux, built on Hyprland and Quickshell,<br>
  styled around the Palestine sunbird (<i>Cinnyris osea</i>). Install it from its own ISO in a few clicks,<br>
  or on top of an Arch system you already have.
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#features">Features</a> ·
  <a href="#key-shortcuts">Shortcuts</a> ·
  <a href="#credits">Credits</a>
</p>

---

## Features

- **Colours that follow your wallpaper.** Pick a wallpaper and the whole desktop (bar, menus, terminal, apps) takes its colours, or choose one of four Sunbird themes.
- **Six bar styles.** Sunbird's own L-shaped bar, plus Kairos, QS Bar, Python, Shima and Sumi. Switch any time from Settings.
- **Everything in one shell.** App launcher, dashboard, quick settings, notification centre, clipboard history, window switcher and workspace overview.
- **Wallpaper picker** with still and live (animated) wallpapers, per monitor.
- **Screenshots, OCR and screen recording** in one overlay (`ryoshot`).
- **Lock and login screen** (`sunbird-dawn`) that match the desktop.
- **Settings app** for display, bars, colours, keybinds, power, night light and more, with no config files to edit.
- **Own installer ISO** with a guided setup: disk, Wi-Fi, keyboard, drivers (NVIDIA, AMD, Intel), time zone and account; dual boot with rEFInd.

## Screenshots

> Desktop screenshots are coming soon.

### Wallpapers

Sunbird ships with four original wallpapers. *Night* and *Grove* are also live (animated).

<table>
  <tr>
    <td><img src="docs/images/wall-night.jpg" alt="Night"><p align="center">Night (live)</p></td>
    <td><img src="docs/images/wall-grove.jpg" alt="Grove"><p align="center">Grove (live)</p></td>
  </tr>
  <tr>
    <td><img src="docs/images/wall-glow.jpg" alt="Glow"><p align="center">Glow</p></td>
    <td><img src="docs/images/wall-keffiyeh.jpg" alt="Keffiyeh"><p align="center">Keffiyeh</p></td>
  </tr>
</table>

## Install

### Option 1: From the Sunbird ISO

1. Download the latest `sunbird-*.iso` release (or build it on Arch with `iso/build.sh`, which requires `archiso` and ~10 GB free disk space).
2. Write the ISO to a USB drive in DD / image mode (`dd`, Rufus DD mode, or BalenaEtcher) and boot it.
3. The installer opens by itself. Pick your network, keyboard, disk, drivers, time zone and account, then wait for it to finish.
4. Reboot into SDDM (`sunbird-dawn`) and log in to Hyprland. File-manager icons (Hatter) and the optional liquid-glass plugin (`hyprglass`) finish setting up automatically in the background at first login.

### Option 2: On an existing Arch Linux system

```bash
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
