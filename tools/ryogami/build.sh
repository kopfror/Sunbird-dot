#!/usr/bin/env bash
# Build the ryogami binaries and Qt Quick picker plugin from pinned Ryoku source.
#
# Ryogami is GPL-3.0-or-later software from https://github.com/Ryoku-dev/ryoku.
# Sunbird does not commit precompiled binaries to git; run this script to build:
#   - tools/ryogami/bin/ryogami
#   - tools/ryogami/bin/ryogami-live
#   - tools/ryogami/qml/Ryoku/Ryogami/libryogami-picker.so
#   - tools/ryogami/qml/Ryoku/Ryogami/libryogami-pickerplugin.so
#   - tools/ryogami/qml/Ryoku/Ryogami/ryogami-picker.qmltypes
#
# Usage:
#   tools/ryogami/build.sh [--dest <dir>] [--src <ryoku-checkout>] [--skip-daemon] [--force]
#
# Build dependencies (Arch Linux):
#   go cmake ninja gcc pkgconf wayland wayland-protocols ffmpeg
#   qt6-base qt6-declarative qt6-multimedia qt6-shadertools vulkan-headers
set -euo pipefail

RYOKU_REPO="https://github.com/Ryoku-dev/ryoku.git"
RYOKU_COMMIT="08ff3280c9c0b702250c82ac6a7047862c0d72a0"   # tag v1.0.9

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"

DEST="$SCRIPT_DIR"
SRC_DIR=""
SKIP_DAEMON=0
FORCE=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dest)
            DEST="${2:?--dest requires a directory}"
            shift 2
            ;;
        --src)
            SRC_DIR="${2:?--src requires a directory}"
            shift 2
            ;;
        --skip-daemon)
            SKIP_DAEMON=1
            shift
            ;;
        --force|-f)
            FORCE=1
            shift
            ;;
        -h|--help)
            sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *)
            echo "ryogami/build.sh: unknown option: $1" >&2
            exit 2
            ;;
    esac
done

QML_DEST="$DEST/qml/Ryoku/Ryogami"
BIN_DEST="$DEST/bin"

if (( ! FORCE )) \
    && [[ -x "$BIN_DEST/ryogami-live" ]] \
    && [[ -f "$QML_DEST/libryogami-picker.so" ]] \
    && [[ -f "$QML_DEST/libryogami-pickerplugin.so" ]] \
    && { (( SKIP_DAEMON )) || [[ -x "$BIN_DEST/ryogami" ]]; }; then
    echo "ryogami/build.sh: binaries already present in $DEST (use --force to rebuild)"
    exit 0
fi

missing=()
for cmd in cmake ninja pkg-config wayland-scanner cc c++; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
done
if (( ! SKIP_DAEMON )); then
    command -v go >/dev/null 2>&1 || missing+=("go")
fi
if [[ ! -f /usr/include/vulkan/vulkan.h ]]; then
    missing+=("vulkan-headers")
fi
if (( ${#missing[@]} > 0 )); then
    echo "ryogami/build.sh: missing build dependencies: ${missing[*]}" >&2
    echo "Install on Arch: sudo pacman -S --needed go cmake ninja base-devel wayland wayland-protocols ffmpeg qt6-base qt6-declarative qt6-multimedia qt6-shadertools vulkan-headers" >&2
    exit 1
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ryogami-build.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

WORK_SRC="$TMP_DIR/ryoku"
mkdir -p "$WORK_SRC"

if [[ -n "$SRC_DIR" ]]; then
    if [[ ! -d "$SRC_DIR/.git" ]]; then
        echo "ryogami/build.sh: --src '$SRC_DIR' is not a git repository" >&2
        exit 1
    fi
    if ! git -C "$SRC_DIR" cat-file -e "${RYOKU_COMMIT}^{commit}" 2>/dev/null; then
        echo "ryogami/build.sh: commit $RYOKU_COMMIT not found in $SRC_DIR" >&2
        exit 1
    fi
    echo ":: Extracting Ryoku @ ${RYOKU_COMMIT:0:12} from $SRC_DIR"
    git -C "$SRC_DIR" archive --format=tar "$RYOKU_COMMIT" \
        ryoku/shell/ryogami ryoku/shell/livewall ryoku/wm ryoku/assets/brand \
        | tar -x -C "$WORK_SRC"
else
    echo ":: Fetching Ryoku @ ${RYOKU_COMMIT:0:12} from $RYOKU_REPO"
    git -C "$WORK_SRC" init -q
    git -C "$WORK_SRC" remote add origin "$RYOKU_REPO"
    # Only the folders the build uses: no other blobs are downloaded
    # (the full Ryoku tree is large and slow on a weak connection).
    git -C "$WORK_SRC" config core.sparseCheckout true
    git -C "$WORK_SRC" sparse-checkout set --no-cone \
        /ryoku/shell/ryogami/ /ryoku/shell/livewall/ /ryoku/assets/brand/ /LICENSE /ryoku/LICENSE
    git -C "$WORK_SRC" fetch --depth 1 --filter=blob:none origin "$RYOKU_COMMIT"
    git -C "$WORK_SRC" checkout -q FETCH_HEAD
fi

mkdir -p "$BIN_DEST" "$QML_DEST"

# Replace Ryoku's brand mark with Sunbird's logo before compiling the picker QRC resources.
SUNBIRD_LOGO="$ROOT_DIR/assets/logo/sunbird-bird-256.png"
if [[ -f "$SUNBIRD_LOGO" && -d "$WORK_SRC/ryoku/assets/brand" ]]; then
    cp "$SUNBIRD_LOGO" "$WORK_SRC/ryoku/assets/brand/logo-mark-v2.png"
fi

if (( ! SKIP_DAEMON )); then
    echo ":: Building ryogami daemon (Go)"
    (
        cd "$WORK_SRC/ryoku/shell/ryogami/daemon"
        CGO_ENABLED=0 go build -trimpath -mod=vendor -o "$BIN_DEST/ryogami" .
    )
fi

echo ":: Building ryogami-live (C / Wayland / FFmpeg)"
bash "$WORK_SRC/ryoku/shell/livewall/build.sh" "$BIN_DEST/ryogami-live"

echo ":: Building Ryoku.Ryogami picker plugin (C++ / Qt6)"
PICKER_BUILD="$TMP_DIR/picker-build"
PICKER_STAGE="$TMP_DIR/picker-qml"
RYOGAMI_PICKER_BUILD="$PICKER_BUILD" \
    bash "$WORK_SRC/ryoku/shell/ryogami/picker/build.sh" "$PICKER_STAGE"

# Install only the compiled C++ plugin libraries and typeinfo so Sunbird's
# customised QML files and qmldir in $QML_DEST are preserved.
for artifact in libryogami-picker.so libryogami-pickerplugin.so ryogami-picker.qmltypes; do
    if [[ -f "$PICKER_STAGE/Ryoku/Ryogami/$artifact" ]]; then
        install -m755 "$PICKER_STAGE/Ryoku/Ryogami/$artifact" "$QML_DEST/$artifact"
    fi
done
chmod 644 "$QML_DEST/ryogami-picker.qmltypes" 2>/dev/null || true

echo ":: ryogami build complete -> $DEST"
