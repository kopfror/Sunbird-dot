# Sunbird Promo Video — Shot List & Recording Guide

Target finished cut: **60–90 seconds**, **1920×1080**, **30 fps**, MP4 (H.264).
The promo opens with the animated Sunbird intro card (`3.5 s`), cuts through up to 12 real desktop clips with short crossfades and animated lower-third captions, and closes with the Sunbird outro card (`4.0 s`).

You do not have to record every shot — `promo/make.sh` automatically skips any missing shot numbers and stitches whatever is present in `~/Videos/sunbird-promo/`.

---

## Where to put your clips

Create the folder once and place each clip inside as `shotNN.mp4` (`shot01.mp4` through `shot12.mp4`):

```bash
mkdir -p ~/Videos/sunbird-promo
```

`promo/make.sh` also accepts `.mkv`, `.mov`, `.webm` video clips, or still images (`.png`, `.jpg`, `.webp`) for shots that are easier to photograph or screenshot (such as the boot menu or installer).

---

## How to record

### Option A: Sunbird's built-in screen recorder (`ryoshot`)
1. Press **`Super + Shift + S`** (`hypr/sunbird.lua` → `scripts/ryoshot.sh`).
2. Select the full monitor (or drag a 16:9 region) and click **Record**.
3. Perform the action for the shot (give yourself 1 s of buffer at the start and end).
4. Press **`Super + Shift + S`** again to stop recording (sends `SIGINT` to `wf-recorder`).
5. Recordings are saved to `~/Pictures/Screenshots/recording_YYYY-MM-DD_HH-MM-SS.mp4`. Move and rename the clip into `~/Videos/sunbird-promo/shotNN.mp4`:
   ```bash
   mv "$(ls -t ~/Pictures/Screenshots/recording_*.mp4 | head -n1)" ~/Videos/sunbird-promo/shot03.mp4
   ```

### Option B: Direct terminal recording with `wf-recorder`
If you want the file written straight to the promo folder with no overlay:

```bash
# Optional 2-second countdown so you can switch away from the terminal first
sleep 2 && wf-recorder -f ~/Videos/sunbird-promo/shot03.mp4
```

Press **`Ctrl + C`** in that terminal (or run `pkill -INT -x wf-recorder`) to stop cleanly. On multi-monitor setups, pass `-o <OUTPUT>` (check names with `hyprctl monitors`).

> **Tip:** Hide extra clutter, close sensitive windows/notifications, and record at 1920×1080 (or any 16:9 resolution — `promo/make.sh` scales and normalizes every clip to 1920×1080 @ 30 fps).

---

## Shot list (12 shots, ~72 s total with intro & outro)

| # | File | Duration | Caption overlay | What to show on screen & exact keys |
|---|---|---:|---|---|
| 01 | `shot01.mp4` *(or `.png`)* | 5 s | — | **Boot menu (rEFInd):** Record the custom Sunbird horizon boot menu on a real boot (steady landscape phone video is fine) or in a VM. Pause on the `SUNBIRD` entry, then press **`Enter`**. |
| 02 | `shot02.mp4` | 5 s | — | **Login screen (`sunbird-dawn` SDDM):** Phone video or VM capture of the `sunbird-dawn` login screen. Type password and press **`Enter`** to enter Hyprland. |
| 03 | `shot03.mp4` | 6 s | — | **Desktop & night constellation wallpaper:** Start on an empty workspace with `sunbird-night` animated wallpaper and the default **Sunbird L** bar. Hold steady so the constellation lines, stars, and bar layout read cleanly. |
| 04 | `shot04.mp4` | 6 s | — | **Bar quote flight animation:** Stay on the clean desktop with **Sunbird L** and capture one full quote delivery (plays automatically every 15 s): the sunbird flies out of the top-left corner logo across the bar, reveals the quote and author, and lights the clock with a sunrise glow. |
| 05 | `shot05.mp4` | 5 s | — | **App launcher:** Press **`Super + Space`**, type a short query (e.g. `kitty` or `brave`), step down one or two rows with **`Down`** / **`Tab`**, then close with **`Esc`** or press **`Enter`**. |
| 06 | `shot06.mp4` | 7 s | **Caption 1:** *Your colours follow your wallpaper* | **Wallpaper center & live matugen colours:** Press **`Super + W`** to open `ryogami` (or **`Super + Shift + W`** for a random wallpaper). Pick a contrasting wallpaper (e.g. `sunbird-grove` or `sunbird-keffiyeh`) and pause 2–3 s so viewers see the bar, panels, and window borders re-colour live. |
| 07 | `shot07.mp4` | 6 s | — | **Settings — Themes & Appearance:** Press **`Super + I`** to open **Sunbird Settings**, click **Appearance**, and cycle through 2–3 built-in colour themes (e.g. **Sunbird**, **Sunbird Dawn**, **Sunbird Light**, or **Catppuccin Mocha**), then switch back to **Wallpaper**. |
| 08 | `shot08.mp4` | 8 s | **Caption 2:** *Six bar styles* | **Bar styles switcher:** In **Settings** (**`Super + I`**) → **Bars**, click each of the six styles in turn — **Sunbird L**, **Kairos**, **Shima**, **QS Bar**, **Python**, **Sumi** — pausing ~1 s on each so the bar visibly transforms. |
| 09 | `shot09.mp4` | 6 s | — | **Dashboard & Workspace Overview:** Press **`Super + D`** to slide open the frosted dashboard (clock, media, stats, toggles), hold 2–3 s, press **`Super + D`** to close, then press **`Super + Tab`** to reveal the workspace overview. |
| 10 | `shot10.mp4` | 6 s | **Caption 3:** *Liquid glass & smooth motion* | **Liquid glass terminal & window groups:** Press **`Super + Return`** *(note: `Super + Q` on uncustomized stock `hyprland.lua`)* twice to tile two translucent `kitty` (`hyprglass`) terminals; run `fastfetch` in one and `ls` or `htop` in the other. Optionally press **`Super + G`** to group them into tabs and **`Super + Alt + Tab`** to switch tabs. Close with **`Super + Q`** *(or `Super + C` on stock `hyprland.lua`)*. |
| 11 | `shot11.mp4` | 5 s | — | **Lock screen (`sunbird-dawn`):** Press **`Super + L`** to lock the session, let the `sunbird-dawn` lock screen sit for 3 s, then unlock (or stop recording after 5 s). *(You can also flash the frosted session menu with **`Super + Escape`** right before locking.)* |
| 12 | `shot12.mp4` *(or `.png`)* | 6 s | **Caption 4:** *Install in a few clicks* | **Sunbird installer (`sunbird-install`):** Boot the Sunbird Live ISO in a VM (QEMU/KVM or VirtualBox) and record clicking through two or three pages of the graphical installer — or drop a crisp 1920×1080 screenshot as `shot12.png`. |

### Keybind quick reference (verified against `hypr/sunbird.lua` & `hypr/snapshot/sunbird-config/keybinds.lua`)
- **`Super + Space`** — App launcher
- **`Super + W`** / **`Super + Shift + W`** — Wallpaper center / random wallpaper
- **`Super + I`** — Sunbird Settings
- **`Super + D`** — Dashboard
- **`Super + Tab`** / **`Alt + Tab`** — Workspace overview / Window switcher
- **`Super + Return`** — Glass terminal (`kitty`; `Super + Q` if Sunbird keybind overrides are not active)
- **`Super + G`** / **`Super + Alt + Tab`** — Group workspace windows / next group tab
- **`Super + V`** — Clipboard history
- **`Super + L`** — Lock screen (`sunbird-dawn`)
- **`Super + Escape`** — Session menu (Lock / Log out / Restart / Shut down)
- **`Super + Shift + S`** — Screenshot & screen recorder (`ryoshot` — press again to stop recording)

---

## Optional background music (licence-free only)

**No copyrighted music is included in this repository.**
If you want background music in the final cut, download a **licence-free / royalty-free** track (for example CC0 or CC-BY ambient/electronic instrumental from Pixabay, Free Music Archive, or Uppbeat — check the attribution terms if using CC-BY) and save it as:

```text
promo/music.mp3
```

(`promo/make.sh` automatically detects `promo/music.mp3`, `.wav`, `.ogg`, `.flac`, `.m4a`, `.opus`, or `.aac`, trims or loops it to the exact length of the video, and applies a smooth fade-in at the start and fade-out at the end.)

---

## Build the promo video

Once your clips are in `~/Videos/sunbird-promo/`:

```bash
./promo/make.sh
```

The finished video is written to:

```text
~/Videos/sunbird-promo/sunbird-promo.mp4
```

To re-render the animated title cards after editing `promo/cards.qml`, run:

```bash
./promo/make.sh --render-cards
```
