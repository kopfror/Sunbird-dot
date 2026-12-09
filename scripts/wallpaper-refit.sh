#!/usr/bin/env bash
# Settings > Wallpaper > Fit mode changed (or put back by Reset): show the current wallpaper again with the new fit
# (apply-wallpaper.sh reads wallpaper.fit from config.json). Images only: videos (mpvpaper) do not use the fit.
state="${XDG_STATE_HOME:-$HOME/.local/state}/sunbird"
aw="$(dirname "$(readlink -f "$0")")/apply-wallpaper.sh"
is_img() { [[ -f "$1" && ! "$1" =~ \.(mp4|webm|mkv|mov|avi)$ ]]; }
main="$(cat "$state/wallpaper" 2>/dev/null)"
per="$(jq -r '.wallpaper.perMonitor // false' ~/.config/sunbird/config.json 2>/dev/null)"
if [[ "$per" == true ]]; then
    for out in $(hyprctl monitors -j | jq -r '.[].name'); do
        f="$(jq -r --arg o "$out" '.[$o] // empty' "$state/wallpapers.json" 2>/dev/null)"
        f="${f:-$main}"
        is_img "$f" && "$aw" --no-colors --output "$out" "$f"
    done
else
    is_img "$main" && exec "$aw" --no-colors "$main"
fi
exit 0
