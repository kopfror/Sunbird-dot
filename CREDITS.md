# Credits & Third-Party Licenses

Sunbird is Copyright (C) 2026 kopfror and the Sunbird contributors. Sunbird as a whole is licensed under the **GNU General Public License v3.0** (see [`LICENSE`](LICENSE)), with the credit terms in [`NOTICE`](NOTICE) for Sunbird's own work, except where noted below for components that retain their own compatible licenses (such as **GNU AGPL-3.0-or-later**, **MIT**, **Apache-2.0**, and **LGPL-3.0**).

## Upstream Code & Shell Components

| Project | URL | License | What Was Taken / Adapted | Location in Repo |
|---|---|---|---|---|
| **Ryoku** | https://github.com/Ryoku-dev/ryoku | GPL-3.0-or-later (with MIT-licensed bar style ports noted per folder) | Wallpaper picker & daemon (`ryogami`, built from pinned commit `08ff3280c9c0b702250c82ac6a7047862c0d72a0` / `v1.0.9`), screenshot/OCR/recorder tool (`ryoshot`), lockscreen Quickshell shim, and bar style ports (`iris`, `kairos`, `nomarchy`, `python`, `qsbar`, `sumi`) | `tools/ryogami/`, `tools/ryoshot/`, `lockscreen/`, `modules/bar/styles/{iris,kairos,nomarchy,python,qsbar,sumi}/` |
| **skwd-wall** (v2) | https://github.com/Ryoku-dev/ryoku (ported via Ryoku) | GPL-3.0-or-later | Base of the Ryogami Qt Quick GPU card picker (`ryogami-picker`) | `tools/ryogami/` (built via `tools/ryogami/build.sh`) |
| **Caelestia Shell** | https://github.com/caelestia-dots/shell | GPL-3.0 | Dashboard (`Dash` / `Weather` tabs, `CircularProgress`), Sunbird L-bar rail & 3-window per-screen layout pattern, and service/icon snippets in iNiR | `modules/dashboard/`, `modules/bar/styles/sunbird/`, `modules/bar/styles/iris/inir/` |
| **iNiR** (and **iRiS**) | https://github.com/snowarch/inir | GPL-3.0 with Section 7 additional terms (see `NOTICE`) | iNiR v2.33.0 runtime modules (`modules/common`, `modules/iris`, `services`, `defaults/`) bundled for the Iris bar style | `modules/bar/styles/iris/inir/` |
| **illogical-impulse** (end-4) | https://github.com/end-4/dots-hyprland | GPL-3.0 | Upstream ancestor of iNiR code and utilities | `modules/bar/styles/iris/inir/` |
| **Serpantinum** | https://github.com/ilyamiro/serpantinum | **AGPL-3.0-or-later** (kept under AGPL-3.0) | Python bar style (`bars`, `faces`, `media`, `launcher`, `clipboard`, `quickactions`, `wellbeing`, `guide`, `settings`, and empty/reserved state graphics `pushy.gif` / `pushy2.gif`), ported via Ryoku at commit `3619689` (v2.3.1) + `b4e470a` | `modules/bar/styles/python/` |
| **Omarchy** (quattro shell) | https://github.com/basecamp/omarchy | MIT | Nomarchy bar style (`Commons`, `Ui`, bar, panels, widgets, menus, plugin host, notifications, OSD), ported via Ryoku at commit `d9b970dd` | `modules/bar/styles/nomarchy/` |
| **Quickshell Rise** (HANCORE-linux) | — (local `LICENSE` preserved) | MIT | QS Bar style (`BarSlot`, widgets, Control Center settings UI), ported via Ryoku | `modules/bar/styles/qsbar/` |
| **qylock** | https://github.com/Darkkal44/qylock | GPL-3.0-or-later | SDDM & Quickshell lockscreen runtime and kept `clockwork` (`orbital`, `tape`) themes, vendored at commit `c2933f27b655a999911e6699e1b2c67e59cbd428` (all third-party game/video themes removed; default is Sunbird's `sunbird-dawn`) | `lockscreen/qylock-upstream/` |
| **Material Shapes** (Android / Jetpack Compose / iNiR) | — (`LICENSE` preserved) | Apache-2.0 | Material 3 rounded/morphing shape geometry and `ShapeCanvas.qml` | `modules/bar/styles/iris/inir/modules/common/widgets/shapes/` |
| **QtGraphicalEffects** (Jolla Ltd / Gunnar Sletta) | — (copyright header preserved) | LGPL-3.0 / GPL-3.0 | Qt6 compatibility `Glow.qml` / `MaskedBlur.qml` used by the lockscreen runtime | `lockscreen/imports/QtGraphicalEffects/`, `lockscreen/qylock-upstream/quickshell-lockscreen/imports/QtGraphicalEffects/` |

## Installed Tools, Plugins, Icons & Third-Party Apps (Not Bundled in Git)

These projects are installed from Arch repos, the AUR, or their own upstream repositories by `scripts/install.sh`, `iso/build.sh`, or runtime helper scripts:

| Project | URL | License | Role in Sunbird |
|---|---|---|---|
| **Quickshell** | https://quickshell.org | LGPL-3.0-only | Wayland desktop shell runtime |
| **Hyprland** | https://github.com/hyprwm/Hyprland | BSD-3-Clause | Wayland compositor |
| **hyprglass** | https://github.com/hyprnux/hyprglass | BSD-3-Clause | Optional liquid-glass window effect plugin, built from source by `scripts/hyprglass.sh` |
| **matugen** | https://github.com/InioX/matugen | GPL-2.0 | Material 3 colour palette generator from wallpapers |
| **awww** | https://codeberg.org/LGFae/awww | GPL-3.0 | Static Wayland wallpaper daemon |
| **mpvpaper** | https://github.com/GhostNaN/mpvpaper | GPL-3.0 | Animated/video wallpaper backend (AUR) |
| **Hatter Icon Theme** | https://github.com/Mibea/Hatter | GPL-3.0 | File-manager folder and MIME icons, downloaded at install / first login and tinted by `scripts/folder-color.py` |
| **Papirus Icon Theme** | https://github.com/PapirusDevelopmentTeam/papirus-icon-theme | GPL-3.0 | Application and desktop icon theme (`papirus-icon-theme`) |
| **ArtCraft** (WordCraft, GridCraft, DeckCraft, PDFCraft) | https://getartcraft.com/linux | Proprietary (freeware) | Optional office suite installed from ArtCraft's signed Arch repository via `scripts/install-artcraft.sh` |
| **Brave Browser** | https://github.com/brave/brave-browser | MPL-2.0 | Default web browser installed via AUR (`brave-bin`) |

## Fonts

### Bundled Fonts
- **Rubik** (`lockscreen/qylock-upstream/themes/sunbird-dawn/font/Rubik.ttf`, `modules/bar/styles/iris/inir/assets/fonts/rubik/`): SIL Open Font License 1.1 (OFL).
- **Inter**, **Montserrat** (`modules/bar/styles/iris/inir/assets/fonts/`): SIL Open Font License 1.1 (OFL).
- **Outfit** (`lockscreen/qylock-upstream/themes/clockwork/*/font/Outfit-Black.ttf`): SIL Open Font License 1.1 (OFL).
- **Roboto Condensed** (`tools/ryogami/qml/Ryoku/Ryogami/fonts/`): Apache-2.0 / SIL OFL.
- **Symbols Nerd Font** (`tools/ryogami/qml/Ryoku/Ryogami/fonts/`): MIT (contains `Copyright (c) 2016, Ryan McIntyre` / Seti-UI MIT).

### System Fonts (Installed by `scripts/install.sh` / ISO)
- **Rubik Variable** (`ttf-rubik-vf`, AUR): SIL Open Font License 1.1 (OFL).
- **JetBrains Mono Nerd Font** (`ttf-jetbrains-mono-nerd`, https://www.jetbrains.com/lp/mono/): SIL Open Font License 1.1 (OFL).
- **Material Symbols** (`ttf-material-symbols-variable`, https://github.com/google/material-design-icons): Apache-2.0.
- **Noto Fonts** & **Noto Emoji** (`noto-fonts`, `noto-fonts-emoji`): SIL Open Font License 1.1 (OFL).

## License Notes & Attribution Requirements

### AGPL-3.0 Compatibility (`modules/bar/styles/python/`)
- `modules/bar/styles/python/` is derived from **Serpantinum** by ilyamiro and contributors (`https://github.com/ilyamiro/serpantinum`) and **remains under GNU AGPL-3.0-or-later** (see `modules/bar/styles/python/LICENSE` and `modules/bar/styles/python/NOTICE`).
- Sunbird as a whole is licensed under **GPL-3.0**. Under **AGPL-3.0 Section 13**, AGPL-3.0 code may be combined with GPL-3.0 code into a single combined work, with AGPL-3.0 continuing to apply to `modules/bar/styles/python/` and GPL-3.0 governing the rest of the work.
- Attribution kept per `modules/bar/styles/python/NOTICE`: *"based on Serpantinum by ilyamiro"*. The names *"Serpantinum"* and its logo belong to ilyamiro. The empty-state and placeholder graphics `modules/bar/styles/python/assets/pushy.gif` and `pushy2.gif` come from Serpantinum and are used at runtime by the Python bar style's notification panel.

### iNiR GPL-3.0 Section 7 Additional Terms (`modules/bar/styles/iris/inir/`)
Per `modules/bar/styles/iris/inir/NOTICE` (Copyright (C) 2025-2026 snowarch):
1. **Keep the credit (Section 7(b))**: Modified versions must retain `NOTICE` and copyright lines and display `"Based on iNiR by snowarch (https://github.com/snowarch/inir)"` in the README and any about/credits/welcome screen.
2. **Don't pass it off as yours (Section 7(c))**: Modified versions must be clearly marked as modified and must not claim to be iNiR or iRiS.
3. **Names and identity not licensed (Section 7(e))**: No rights are granted to the names `"iNiR"` or `"iRiS"`, their logos, or the Kira mascot.

### Omarchy MIT Notice (`modules/bar/styles/nomarchy/`)
- Copyright (c) 37signals LLC and Omarchy contributors (`https://github.com/basecamp/omarchy`, commit `d9b970dd`). Distributed under the MIT License (`modules/bar/styles/nomarchy/LICENSE`, `modules/bar/styles/nomarchy/NOTICE`). No Omarchy trademark, logo, or endorsement is claimed.

### Ryogami Corresponding Source (`tools/ryogami/`)
- No precompiled Ryogami binaries are committed to this repository. `tools/ryogami/build.sh` builds `ryogami`, `ryogami-live`, `libryogami-picker.so`, and `libryogami-pickerplugin.so` from pinned Ryoku commit `08ff3280c9c0b702250c82ac6a7047862c0d72a0` (`v1.0.9`). See [`tools/ryogami/SOURCE.md`](tools/ryogami/SOURCE.md).

### Roamies front end (AGPL-3.0) (`modules/assistant/companion/web/`)
- Blue Line's on-screen character runs the web front end of **Roamies** by Ken Kai (`https://github.com/KenKaiii/Roamies`, commit `5974ebb`) as it is: `desktop.html`, `roamies/*.js` and the fonts (SIL OFL), shown by `scripts/blueline-overlay.py` and driven by `modules/assistant/Companion.qml`. That folder **remains under GNU AGPL-3.0** (`modules/assistant/companion/web/LICENSE`); its `README.md` lists Sunbird's changes (a bridge shim, the globe named Blue Line, and the film/game tribute looks and the portrait of a real person removed). Blue Line's `draw` tool (`scripts/assistant_tools/draw.py`, also AGPL-3.0) runs Roamies' draw code (`modules/assistant/companion/brain/`) with Node.

### Roamies (AGPL-3.0) (`scripts/assistant_claude.py`, `scripts/assistant_route.py`, `scripts/assistant_tools/jobs.py`)
- Using the Claude subscription through Claude Code (our system prompt, none of Claude Code's own tools, Blue Line's tools over MCP, the earlier chat as one transcript block) follows **Roamies** by Ken Kai (`https://github.com/KenKaiii/Roamies`, `showcase/tauri/sidecar/claudecode.mjs`); `transcript()` is ported from its `renderTranscript`. That file **remains under GNU AGPL-3.0**, combined with the GPL-3.0 rest of Sunbird under AGPL-3.0 Section 13. `scripts/assistant_route.py` ports the job kinds and English word lists of Roamies' `route.mjs`, and `scripts/assistant_tools/jobs.py` the background crew roles of its `subagents.mjs`; both files also remain under AGPL-3.0. Blue Line's light mode takes ideas (not code) from Roamies' `lite.mjs`. `modules/assistant/BlueLineOrb.qml` ports Roamies' LED globe (`showcase/roamies/jarvis.js`) and LED matrix (`10-dither.js`, `12-sidekick.js`), renamed Blue Line and recoloured, without the original's film references; it also remains under AGPL-3.0.

### Voxtral-4B-TTS (Blue Line's voice, not shipped)
- `scripts/blueline-voice-setup.sh` downloads, on the user's own computer, Mistral's **Voxtral-4B-TTS-2603** (CC BY-NC 4.0: personal, non-commercial use) and the model code of `github.com/TheMHD1/voxtral-int4` (pinned commit; no licence stated, so it is fetched, never copied into Sunbird). `scripts/blueline-voxtral.py` is Sunbird's own loader and server around them.
