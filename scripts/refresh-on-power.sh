#!/usr/bin/env bash
# The laptop's own screen runs at 60 Hz on battery and at its usual rate (Settings > Display) on the charger:
# fewer frames to draw for the graphics card, longer battery (user, 2026-12-09). Started from hypr/sunbird.lua;
# waits for power events (udev), no polling. Other screens are left alone.
#   refresh-on-power.sh          run (applies once now, then on every plug/unplug)
#   refresh-on-power.sh apply    apply once and exit
BATTERY_HZ=60

ac_online() {
    local f
    for f in /sys/class/power_supply/*/online; do
        [[ "$(cat "$(dirname "$f")/type" 2>/dev/null)" == Mains ]] || continue
        [[ "$(cat "$f")" == 1 ]] && return 0
    done
    return 1
}

# The saved line for the panel (Settings > Display's file first, then hyprland.lua): its mode, position and scale
saved_mode() {
    local out="$1" f line
    for f in "$HOME/.config/sunbird/monitors.lua" "$HOME/.config/hypr/hyprland.lua"; do
        line="$(grep -E "output *= *\"$out\"" "$f" 2>/dev/null | grep -v '^ *--' | tail -1)"
        [[ -n "$line" ]] && { sed -E 's/.*mode *= *"([^"]+)".*/\1/' <<<"$line"; return; }
    done
}

apply() {
    local mon out w h x y scale want cur
    mon="$(hyprctl monitors -j 2>/dev/null | jq -c '[.[] | select(.name | test("^eDP"))][0] // empty')"
    [[ -n "$mon" ]] || return 0
    out="$(jq -r .name <<<"$mon")"; w="$(jq -r .width <<<"$mon")"; h="$(jq -r .height <<<"$mon")"
    x="$(jq -r .x <<<"$mon")"; y="$(jq -r .y <<<"$mon")"; scale="$(jq -r .scale <<<"$mon")"
    cur="$(jq -r '.refreshRate | round' <<<"$mon")"
    if ac_online; then
        want="$(saved_mode "$out")"
        [[ -n "$want" && "$want" != preferred ]] || want="${w}x${h}@$(jq -r '[.availableModes[] | select(startswith("'"${w}x${h}"'@")) | sub(".*@"; "") | sub("Hz"; "") | tonumber] | max | round' <<<"$mon")"
    else
        want="${w}x${h}@${BATTERY_HZ}"
    fi
    [[ "${want##*@}" == "$cur" ]] && return 0
    hyprctl eval "hl.monitor({ output = \"$out\", mode = \"$want\", position = \"${x}x${y}\", scale = $scale })" >/dev/null
}

[[ "${1:-}" == apply ]] && { apply; exit 0; }
pgrep -f "refresh-on-power.sh$" | grep -qv "^$$\$" && exit 0     # one copy only (Super+R / a second login run)
sleep 2
apply
udevadm monitor --udev --subsystem-match=power_supply 2>/dev/null | while read -r line; do
    [[ "$line" == UDEV* ]] || continue
    sleep 1        # a plug sends several events: let them settle
    apply
    "$(dirname "$0")/game-mode.sh" unplugged    # game mode is for the charger only: off when it is pulled
done
