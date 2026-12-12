<div align="center">

<img src="docs/images/banner.jpg" alt="Sunbird: a Quickshell desktop for Arch Linux + Hyprland" width="100%" />

**English** &middot; [العربية](README.ar.md)

**عصفور الشمس الفلسطيني** &middot; *the Palestinian sunbird*

A complete desktop for Arch Linux, built on Hyprland and Quickshell.
One installer ISO, one shell, colours that follow your wallpaper.

[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-f2b866?labelColor=0C132F&style=for-the-badge)](LICENSE)
[![Last commit](https://img.shields.io/github/last-commit/kopfror/Sunbird-dot?labelColor=0C132F&style=for-the-badge&color=91cef5)](https://github.com/kopfror/Sunbird-dot/commits/main)
[![Stars](https://img.shields.io/github/stars/kopfror/Sunbird-dot?labelColor=0C132F&style=for-the-badge&color=b9c3e8)](https://github.com/kopfror/Sunbird-dot/stargazers)

[![Arch Linux](https://img.shields.io/badge/Arch_Linux-0C132F?style=for-the-badge&logo=archlinux&logoColor=91cef5)](https://archlinux.org)
[![Hyprland](https://img.shields.io/badge/Hyprland-0C132F?style=for-the-badge&logo=hyprland&logoColor=91cef5)](https://hypr.land)
[![Quickshell](https://img.shields.io/badge/Quickshell-0C132F?style=for-the-badge&logo=qt&logoColor=91cef5)](https://quickshell.outfoxxed.me)

[![Download the ISO (1.7 GB)](https://img.shields.io/badge/Download_ISO-1.7_GB-f2b866?style=for-the-badge&logo=archlinux&logoColor=0C132F&labelColor=91cef5)](https://github.com/kopfror/Sunbird-dot/releases/download/v0.1.1/sunbird-0.1.1-x86_64.iso)

<kbd>[Install](#install)</kbd> &middot; <kbd>[Features](#features)</kbd> &middot; <kbd>[Shortcuts](#shortcuts)</kbd> &middot; <kbd>[Hardware](#hardware)</kbd> &middot; <kbd>[Credits](#credits-and-license)</kbd>

</div>

<img src="docs/images/shots/desktop-night.jpg" alt="A Sunbird desktop with the Night live wallpaper: the sunbird drawn as a constellation, the L-shaped bar in matching blue" width="100%" />

<table>
  <tr>
    <td width="33%"><img src="docs/images/shots/launcher.jpg" alt="The app launcher with the clock and most-used apps" width="100%" /><br /><sub><b>Launcher</b> &middot; <kbd>Super</kbd> + <kbd>Space</kbd></sub></td>
    <td width="33%"><img src="docs/images/shots/dashboard.jpg" alt="The dashboard hanging from the bar: weather, calendar, system usage and media" width="100%" /><br /><sub><b>Dashboard</b> &middot; <kbd>Super</kbd> + <kbd>D</kbd></sub></td>
    <td width="33%"><img src="docs/images/shots/settings.jpg" alt="The Settings app on the Appearance page with the colour themes" width="100%" /><br /><sub><b>Settings</b> &middot; <kbd>Super</kbd> + <kbd>I</kbd></sub></td>
  </tr>
  <tr>
    <td width="33%"><img src="docs/images/shots/overview.jpg" alt="The workspace overview" width="100%" /><br /><sub><b>Overview</b> &middot; <kbd>Super</kbd> + <kbd>Tab</kbd></sub></td>
    <td width="33%"><img src="docs/images/shots/desktop-keffiyeh.jpg" alt="The same desktop with the Keffiyeh wallpaper: the bar turns grey and gold" width="100%" /><br /><sub><b>Keffiyeh</b> &middot; the colours follow the wallpaper</sub></td>
    <td width="33%"><img src="docs/images/shots/settings-keffiyeh.jpg" alt="Settings in the Keffiyeh colours" width="100%" /><br /><sub><b>Same settings</b>, new colours</sub></td>
  </tr>
</table>

<div align="center"><sub>Real screenshots. Change the wallpaper and the whole desktop takes its colours.</sub></div>

## What it is

Sunbird is a desktop for people who want Hyprland to look good and just work,
without spending a weekend on config files. The bar, launcher, dashboard,
notifications, lock screen and settings are one Quickshell shell that shares a
single look, and that look comes from your wallpaper: change the wallpaper and
the whole desktop, the terminal and your apps follow.

It is named after and styled around the Palestinian sunbird (*Cinnyris osea*),
a small bird that lives across Palestine. Its wallpapers, colours, boot menu and
lock screen are made for Sunbird.

Sunbird comes as its own installer ISO, or as a script for an Arch system you
already have.

## Coming soon: Blue Line

Sunbird's own AI assistant is on its way. Not in this release yet; here is what it brings:

- **A small helper by your pointer.** Ask it by voice (say "Blue Line") or by typing, in Arabic or English, and it
  answers in your language, out loud if you like.
- **It knows Sunbird.** Shortcuts, settings, logs: it can look at what is wrong and fix it with you, and it always asks
  before changing anything.
- **It shows you how.** It draws on the screen to explain, points at the button you need, and opens what you ask for.
- **Your choice of AI.** On your own computer (Ollama), a Claude subscription, or your own API key: OpenAI, Gemini,
  OpenRouter, DeepSeek, Groq, Mistral or xAI. Its hearing runs on your computer, or online for lighter machines.
- **It learns.** It remembers what matters to you and writes down how it solved things, as notes you can read and edit
  in Obsidian.
- **Every day.** A morning brief (weather, prayers, your tasks) and a spoken reminder before each prayer.
- **Optional.** Installed with one button in Settings, and removed the same way.

## Features

- **Colours from your wallpaper.** Material 3 colours are made from the wallpaper and applied everywhere: bar, menus, terminal and GTK apps. Or pick one of four Sunbird themes.
- **Six bar styles.** Sunbird's own L-shaped bar, plus Kairos, QS Bar, Python, Shima and Sumi. Switch any time in Settings, without restarting.
- **One shell for everything.** App launcher, dashboard, quick settings, notification centre, clipboard history, window switcher and workspace overview.
- **Settings app.** Display and monitors, bars, colours, keybinds, power and battery protection, night light and more. No config files to edit.
- **Live wallpapers.** A wallpaper picker with still and animated wallpapers, a different one on each monitor if you like.
- **Screenshots, OCR, recording.** One overlay (`ryoshot`) to capture, annotate, copy text from the screen, or record it.
- **Lock and login screen.** `sunbird-dawn` on both the lock screen and the SDDM login, matching the desktop.
- **Its own installer.** A guided installer: Wi-Fi, keyboard, disk, drivers (NVIDIA, AMD, Intel), time zone and account. Dual boot through a themed rEFInd menu.

## Wallpapers

<table>
  <tr>
    <td width="50%"><img src="docs/images/wall-night.jpg" alt="Night: the sunbird drawn as a constellation in a starry sky" width="100%" /><br /><sub><b>Night</b> &middot; live</sub></td>
    <td width="50%"><img src="docs/images/wall-grove.jpg" alt="Grove: olive trees at sunset with birds flying" width="100%" /><br /><sub><b>Grove</b> &middot; live</sub></td>
  </tr>
  <tr>
    <td><img src="docs/images/wall-glow.jpg" alt="Glow: a glowing sunbird on a dark blue background" width="100%" /><br /><sub><b>Glow</b> &middot; still (the default)</sub></td>
    <td><img src="docs/images/wall-keffiyeh.jpg" alt="Keffiyeh: the keffiyeh pattern with the sunbird" width="100%" /><br /><sub><b>Keffiyeh</b> &middot; still</sub></td>
  </tr>
</table>

<div align="center"><sub>Four original wallpapers ship with Sunbird.</sub></div>

## Install

### From the Sunbird ISO

1. [Download the ISO](https://github.com/kopfror/Sunbird-dot/releases/download/v0.1.1/sunbird-0.1.1-x86_64.iso) (1.7 GB; all versions and checksums are on the [Releases](https://github.com/kopfror/Sunbird-dot/releases) page)
   (or build it yourself on Arch with `iso/build.sh`, which needs `archiso` and about 10 GB free).
2. Write it to a USB stick in image (DD) mode with `dd`, Rufus (DD mode) or balenaEtcher, and boot from it.
3. The installer opens by itself. Choose your network, keyboard, disk, drivers, time zone and account,
   then wait until it says it is done.
4. Remove the USB stick and restart. Everything is already set up when you log in.

> [!NOTE]
> The ISO needs **UEFI** with **Secure Boot turned off**, at least **25 GB** of free space and an internet connection.
> It can install next to Windows or another Linux on the same disk.

### On an Arch system you already have

```bash
git clone https://github.com/kopfror/Sunbird-dot.git ~/Sunbird-dot
cd ~/Sunbird-dot
scripts/install.sh
```

Add `--dry-run` to see what it would do without changing anything, or `--yes` to run every step without asking.

It installs the packages Sunbird needs (pacman and AUR), builds the `ryogami` wallpaper picker from source,
links the shell into `~/.config/quickshell/sunbird`, writes the default Hyprland and Sunbird configs,
and sets up icons, GTK, default apps and the login screen. Then log out and choose **Hyprland**.

> [!WARNING]
> The script replaces your Hyprland configuration (your old `hyprland.lua` is backed up first).
> Run it with `--dry-run` first if you already have a setup you care about.

### Updating

Open **Settings > About**. The update button next to *Sunbird Desktop* turns white with a red dot when a
newer Sunbird is on GitHub; click it to install the update. Sunbird reloads by itself.

To update by hand from a terminal (this also works on copies installed before the button existed):

```bash
curl -fsSL https://raw.githubusercontent.com/kopfror/Sunbird-dot/main/scripts/sunbird-update.sh | bash -s apply
```

Leave out `-s apply` to only check. Files you changed in the Sunbird folder are never overwritten: the update
stops and tells you instead.

## Shortcuts

<details>
<summary>Show all keyboard shortcuts</summary>

<br />

Every shortcut can be changed in **Settings &rsaquo; Keybinds**.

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

</details>

The ones to remember: <kbd>Super</kbd> + <kbd>Space</kbd> launcher &middot;
<kbd>Super</kbd> + <kbd>W</kbd> wallpapers &middot; <kbd>Super</kbd> + <kbd>I</kbd> settings &middot;
<kbd>Super</kbd> + <kbd>D</kbd> dashboard &middot; <kbd>Super</kbd> + <kbd>Return</kbd> terminal.

## Hardware

The ISO is for 64-bit **x86_64** PCs. The installer checks for these and explains what to do if one is missing:

- the PC started in **UEFI** mode (not Legacy/CSM);
- **Secure Boot turned off** (the rEFInd boot menu is not signed);
- at least **25 GB** of free disk space;
- an **internet connection**, by cable or Wi-Fi (the installer downloads the system).

Also needed:

- **A graphics card with a working driver.** The desktop is drawn on the GPU. The installer finds your
  card and offers the right driver: NVIDIA (open or proprietary), AMD or Intel.
- **RAM:** a resting Sunbird desktop uses about 1 GB, so 4 GB is the practical minimum and
  8 GB or more is comfortable with a browser open. The "copy to RAM" boot option of the USB stick
  needs about 4 GB on its own.

> [!NOTE]
> Sunbird is young and has been tested on one machine so far: a laptop with an Intel Core i5-12450HX,
> 16 GB of RAM and an NVIDIA GeForce RTX 3050 (proprietary driver). If it works, or does not work,
> on your hardware, please [open an issue](https://github.com/kopfror/Sunbird-dot/issues) and say what you have.

### NVIDIA laptops: freezes when waking from sleep

Some NVIDIA laptops freeze or stay on a black screen when they wake from sleep (closing the lid, for example). The
old "deep" sleep (S3) is the cause. `scripts/nvidia-sleep-fix.sh` switches to the modern sleep (s2idle, the one
Windows uses on these laptops) and turns on NVIDIA's support for it (S0ix, and keeping video memory while asleep).
It is not applied by itself: run it only if your laptop has this problem.

```bash
scripts/nvidia-sleep-fix.sh status   # is it applied? which sleep is in use?
scripts/nvidia-sleep-fix.sh apply    # asks for your password, then restart
```

**Used and working on:** the Sunbird test laptop (Lenovo LOQ, Intel Core i5-12450HX, RTX 3050, NVIDIA open driver
620). Before, it froze every time it woke; after, it wakes fine. A few seconds of a still screen right after waking
is normal: the card is putting its video memory back.

**Go back to the old sleep if:**

- the battery drains fast while the laptop sleeps (more than about 3% an hour; check overnight, unplugged);
- it does not wake, wakes by itself, or gets hot in the bag;
- it is an older laptop (from before about 2019): many do not support the modern sleep well;
- it has no NVIDIA card, or its sleep already worked before (then there is nothing to fix).

**How to go back:**

```bash
scripts/nvidia-sleep-fix.sh undo     # asks for your password, then restart
```

By hand, it is the same as deleting the two files the fix made and rebuilding the boot image, then restarting:

```bash
sudo rm /etc/systemd/sleep.conf.d/70-sunbird-s2idle.conf /etc/modprobe.d/70-sunbird-nvidia-sleep.conf && sudo mkinitcpio -P
```

After the restart, `cat /sys/power/mem_sleep` shows `s2idle [deep]` again on a laptop that used deep before (the one in brackets is in use).

## Credits and license

Sunbird stands on the work of many open-source projects. The shell's ideas and parts of its code come from
[Ryoku](https://github.com/ryoku-dev/ryoku) and the [Caelestia shell](https://github.com/caelestia-dots/shell).
The bar styles keep their upstreams: QS Bar from Quickshell Rise, Shima from
[iNiR](https://github.com/snowarch/inir) by snowarch, Python from Serpantinum, and the lock screen from qylock.
Full attribution, fonts and icons are in [`CREDITS.md`](CREDITS.md), and the source and build recipe for
`ryogami` is in [`tools/ryogami/SOURCE.md`](tools/ryogami/SOURCE.md).

Sunbird is free and open source, released under the [GNU GPL v3](LICENSE): you can use it, share it,
study it and change it. Copyright (C) 2026 kopfror and the Sunbird contributors.

If you share Sunbird or build something on it, please keep the credit: under the extra terms in
[`NOTICE`](NOTICE) (GPL v3 section 7), copies and projects based on Sunbird must keep the `NOTICE` file and
show **"Based on Sunbird by kopfror (https://github.com/kopfror/Sunbird-dot)"** in their README and in any
About or credits screen.

The Python bar style (`modules/bar/styles/python/`, from Serpantinum) stays under the GNU AGPL v3, and other
ported parts keep their own licences, as listed in [`CREDITS.md`](CREDITS.md).
