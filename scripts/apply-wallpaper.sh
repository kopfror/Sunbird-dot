#!/usr/bin/env bash
# Sets the wallpaper and regenerates Sunbird's colour palette.
#
#   apply-wallpaper.sh [--mode dark|light] [--scheme scheme-tonal-spot] [--no-colors]
#                      [--preview] [--restore] [--output NAME] [--resize crop|fit|no] <image-or-video>
#
# Images go to awww (awww-daemon must be running), videos to mpvpaper.
# Colours come from matugen using matugen/config.toml, which writes
# ~/.local/state/sunbird/colors.json; the running shell picks it up by itself.
# Defaults for --mode/--scheme are read from ~/.config/sunbird/config.json.
set -euo pipefail

repo="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/sunbird"
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/sunbird"
config_json="$config_dir/config.json"

die() { echo "apply-wallpaper: $*" >&2; exit 1; }

cfg() { # cfg <jq path> <default>
    if [[ -r "$config_json" ]] && command -v jq >/dev/null; then
        local v
        v="$(jq -r "$1 // empty" "$config_json" 2>/dev/null || true)"
        [[ -n "$v" ]] && { echo "$v"; return; }
    fi
    echo "$2"
}

mode="$(cfg .appearance.mode dark)"
scheme="$(cfg .wallpaper.scheme scheme-tonal-spot)"
scheme_forced=0
colors=1
file=""
output=""
resize="$(cfg .wallpaper.fit crop)"
preview=0
restore=0
# A chosen accent colour (Settings > Appearance) wins over wallpaper colours.
[[ "$(cfg .appearance.accent '')" =~ ^#[0-9a-fA-F]{6}$ ]] && colors=0
# A named colour theme (Settings > Appearance > Colour theme) wins too.
pal_cfg="$(cfg .appearance.palette '')"
[[ -n "$pal_cfg" && "$pal_cfg" != wallpaper ]] && colors=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --mode) mode="${2:?}"; shift 2 ;;
        --scheme) scheme="${2:?}"; scheme_forced=1; shift 2 ;;
        --no-colors) colors=0; shift ;;
        --output) output="${2:?}"; shift 2 ;;
        --resize) resize="${2:?}"; shift 2 ;;
        --preview) preview=1; colors=0; shift ;;
        --restore) restore=1; colors=0; shift ;;
        -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
        -*) die "unknown option $1" ;;
        *) file="$1"; shift ;;
    esac
done

if [[ "$restore" == 1 ]]; then
    if [[ -r "$state_dir/wallpaper" ]]; then
        file="$(cat "$state_dir/wallpaper")"
    else
        file=""
    fi
    if [[ -z "$file" || ! -f "$file" ]]; then
        # First login: Sunbird's own wallpaper, and its colours for the theme.
        file="$(cfg .wallpaper.startFile '~/Wallpapers/sunbird-glow.png')"
        file="${file/#\~/$HOME}"
        # Colours: the chosen theme (Settings > Appearance; Sunbird's own by
        # default), or the wallpaper's when no theme is chosen.
        pal="$(cfg .appearance.palette '')"
        if [[ -n "$pal" ]]; then
            [[ -f "$state_dir/colors.json" ]] || python3 "$repo/scripts/palette.py" apply "$pal" >/dev/null 2>&1 || true
        else
            colors=1
        fi
        [[ -f "$file" ]] || exit 0
    elif [[ "$file" != *.mp4 && "$file" != *.webm && "$file" != *.mkv && "$file" != *.gif ]]; then
        exit 0      # an image: awww-daemon already put it back
    fi
fi

[[ -n "$file" ]] || die "usage: apply-wallpaper.sh [--mode dark|light] [--scheme S] [--no-colors] [--preview] [--restore] <file>"
[[ -f "$file" ]] || die "no such file: $file"
file="$(readlink -f "$file")"

mime="$(file --brief --mime-type "$file" 2>/dev/null || echo unknown)"
case "$mime" in
    video/*) kind=video ;;
    image/gif) kind=image ;;   # awww animates gifs itself
    image/*) kind=image ;;
    *) case "${file,,}" in
           *.mp4|*.mkv|*.webm|*.mov|*.avi) kind=video ;;
           *) kind=image ;;
       esac ;;
esac

# mpvpaper catches the usual stop signal and keeps playing: every video chosen added one more, all
# playing at once (3 found on 2026-12-09). Ask, then force the ones still there.
stop_videos() {
    pkill -x mpvpaper 2>/dev/null || return 0
    for _ in 1 2 3 4 5; do pgrep -x mpvpaper >/dev/null || return 0; sleep 0.1; done
    pkill -KILL -x mpvpaper 2>/dev/null || true
}

mkdir -p "$state_dir"
source_img="$file"

if [[ "$kind" == video ]]; then
    command -v mpvpaper >/dev/null || die "mpvpaper not installed"
    stop_videos
    # Detach so the wallpaper outlives this script.
    setsid -f mpvpaper -o "no-audio loop panscan=1.0 hwdec=auto" '*' "$file" >/dev/null 2>&1
    if [[ "$preview" != 1 && "$restore" != 1 ]]; then
        # matugen needs a still frame.
        if command -v ffmpeg >/dev/null; then
            source_img="$state_dir/wallpaper-frame.png"
            ffmpeg -loglevel error -y -ss 1 -i "$file" -frames:v 1 "$source_img" \
                || ffmpeg -loglevel error -y -i "$file" -frames:v 1 "$source_img" \
                || { colors=0; echo "apply-wallpaper: could not extract a frame; skipping colours" >&2; }
        else
            colors=0
            echo "apply-wallpaper: ffmpeg not found; skipping colours for video" >&2
        fi
    fi
    # Hyprland's blur (new_optimizations) frosts the background layer, which is
    # still awww's old picture under the video: show the video's first frame
    # there so frosted panels (session menu, lock) match the wallpaper.
    frame="$state_dir/wallpaper-frame.png"
    if [[ "$preview" != 1 && -s "$frame" ]] && command -v awww >/dev/null; then
        awww img --transition-type none ${output:+--outputs "$output"} "$frame" >/dev/null 2>&1 || true
    fi
else
    command -v awww >/dev/null || die "awww not installed"
    stop_videos
    awww query >/dev/null 2>&1 || die "awww-daemon is not running"
    # A very short, plain fade: just enough to see that it changed (user).
    args=(--transition-type fade --transition-duration 0.4 --transition-fps 60 --resize "$resize")
    [[ -n "$output" ]] && args+=(--outputs "$output")
    awww img "${args[@]}" "$file"
fi

if [[ "$preview" != 1 && "$restore" != 1 ]]; then
    # Remember the current wallpaper for restore-on-login and for the shell.
    # When --output NAME is set, record that monitor's wallpaper in
    # wallpapers.json without clobbering the main fallback (unless none exists
    # yet). When setting all monitors, update the main file and clear overrides.
    if [[ -n "$output" ]]; then
        [[ -s "$state_dir/wallpaper" ]] || printf '%s\n' "$file" > "$state_dir/wallpaper"
        python3 - "$state_dir/wallpapers.json" "$output" "$file" <<'PY'
import json, os, sys
path, out, img = sys.argv[1], sys.argv[2], sys.argv[3]
data = {}
try:
    with open(path, encoding="utf-8") as f:
        loaded = json.load(f)
    if isinstance(loaded, dict):
        data = loaded
except (OSError, ValueError):
    pass
data[out] = img
tmp = path + ".tmp"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2, sort_keys=True)
    f.write("\n")
os.replace(tmp, path)
PY
    else
        printf '%s\n' "$file" > "$state_dir/wallpaper"
        rm -f "$state_dir/wallpapers.json"
    fi

    if [[ "$colors" == 1 ]]; then
        command -v matugen >/dev/null || die "matugen not installed"
        # Black-and-white (or nearly grey) pictures: matugen would invent a
        # colour from a faint tint (a cream background turned the theme yellow).
        # Use the grey scheme for them, unless a scheme was asked for (--scheme).
        if [[ "$scheme_forced" != 1 ]] && command -v magick >/dev/null; then
            chroma="$(magick "$source_img" -resize 200x -colorspace HCL -channel G -separate +channel \
                      -format '%[fx:mean]' info: 2>/dev/null || echo 1)"
            awk -v c="$chroma" 'BEGIN { exit !(c < 0.05) }' && scheme=scheme-monochrome
        fi
        matugen image "$source_img" -c "$repo/matugen/config.toml" -m "$mode" -t "$scheme" --prefer saturation -q
        # matugen's config writes to ~/.local/state; copy if XDG_STATE_HOME differs.
        default_out="$HOME/.local/state/sunbird/colors.json"
        if [[ "$state_dir/colors.json" != "$default_out" && -f "$default_out" ]]; then
            cp -f "$default_out" "$state_dir/colors.json"
        fi
        python3 "$repo/scripts/kitty-theme.py" >/dev/null 2>&1 || true
    fi
fi

echo "apply-wallpaper: $kind $file (mode=$mode scheme=$scheme colors=$colors)"
