#!/usr/bin/env bash
# Sunbird screenshot helper.  Usage: screenshot.sh region|screen
# Saves to ~/Pictures/Screenshots and copies the image to the clipboard.
set -euo pipefail
dir="$HOME/Pictures/Screenshots"
mkdir -p "$dir"
file="$dir/$(date +%Y-%m-%d_%H-%M-%S).png"
case "${1:-region}" in
    region) geom="$(slurp </dev/null)" || exit 0; grim -g "$geom" "$file" ;;
    screen) grim "$file" ;;
    *) echo "usage: $0 region|screen" >&2; exit 2 ;;
esac
wl-copy --type image/png < "$file"
command -v notify-send >/dev/null && notify-send "Screenshot saved" "$file" || true
