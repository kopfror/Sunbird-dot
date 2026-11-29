#!/usr/bin/env bash
# Render Sunbird's own wallpapers from src/walls.qml into this folder:
#   sunbird-night.png + .mp4   sunbird-grove.png + .mp4   (20 s, loop without a jump)
#   sunbird-glow.png           sunbird-keffiyeh.png
# Needs a running Wayland session (the scenes use GPU effects) and ffmpeg.
#   render.sh            all of them
#   render.sh night      one scene
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
export QT_SCALE_FACTOR="${QT_SCALE_FACTOR:-0.8}"   # cancels a 1.25 screen scale: frames come out 1920x1080
render() { # scene frames still-frame
    local tmp; tmp="$(mktemp -d)"
    qml6 "$here/src/walls.qml" -- "$1" "$tmp" "$2"
    cp "$tmp/$(printf %04d "$3").png" "$here/sunbird-$1.png"
    if (( $2 > 1 )); then
        ffmpeg -y -loglevel error -framerate 30 -i "$tmp/%04d.png" -c:v libx264 -preset slow -crf 20 \
            -pix_fmt yuv420p -movflags +faststart "$here/sunbird-$1.mp4"
    fi
    rm -rf "${tmp:?}"
}
want="${1:-all}"
[[ $want == all || $want == night ]]    && render night 600 360
[[ $want == all || $want == grove ]]    && render grove 600 0
[[ $want == all || $want == glow ]]     && render glow 1 0
[[ $want == all || $want == keffiyeh ]] && render keffiyeh 1 0
ls -lh "$here"/sunbird-*
