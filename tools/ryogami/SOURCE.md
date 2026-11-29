# Ryogami Upstream Source & Build Instructions

The compiled components used by `tools/ryogami/` (`bin/ryogami`, `bin/ryogami-live`,
`qml/Ryoku/Ryogami/libryogami-picker.so`, and `qml/Ryoku/Ryogami/libryogami-pickerplugin.so`)
are **GNU General Public License v3.0 or later (GPL-3.0-or-later)** software from
**Ryoku** (picker derived from **skwd-wall v2**).

No precompiled binaries are tracked in Sunbird's git repository. They are built
from the pinned upstream source by `tools/ryogami/build.sh` (and automatically
during `scripts/install.sh` and `iso/build.sh`).

## Corresponding Source (GPL-3.0)

- **Upstream repository**: https://github.com/Ryoku-dev/ryoku
- **Pinned commit**: `08ff3280c9c0b702250c82ac6a7047862c0d72a0` (tag `v1.0.9`, 2026-11-11)
- **Source paths inside upstream repo**:
  - `ryoku/shell/ryogami/daemon/` — Go wallpaper daemon (`ryogami`, built with `-mod=vendor`)
  - `ryoku/shell/livewall/` — C Wayland/FFmpeg video wallpaper daemon (`ryogami-live`)
  - `ryoku/shell/ryogami/picker/` — C++/Qt6 QML GPU card renderer plugin (`libryogami-picker.so`, `libryogami-pickerplugin.so`)
  - `ryoku/wm/` — vendored WM helper package used by the daemon
  - `release/packages/ryogami/payload.sh` — upstream build recipe reference

## Build Dependencies (Arch Linux)

```sh
sudo pacman -S --needed \
    go cmake ninja base-devel wayland wayland-protocols ffmpeg \
    qt6-base qt6-declarative qt6-multimedia qt6-shadertools vulkan-headers
```

## Build Steps

Automated (fetches the pinned commit, substitutes Sunbird's brand mark, builds
all components, and installs only the binaries into `tools/ryogami/` while
keeping Sunbird's customised QML files intact):

```sh
tools/ryogami/build.sh
```

To reuse an existing local clone of Ryoku (offline):

```sh
tools/ryogami/build.sh --src /path/to/ryoku
```
