#!/usr/bin/env bash
# Game mode: everything for the game, nothing in the background that does not help it.
#   game-mode.sh on | off | toggle | status | login | unplugged      (status prints true/false)
# On: the bar's quotes off, Do not disturb, the "performance" power profile, no animations (Hyprland's and
#     Sunbird's), no blur, shadows or window glass.
# Off: everything back exactly as it was (the values from before are kept in the state file).
# Charger only: on battery the graphics card and the screen are held back, so game mode cannot help there.
# It does not start on battery, and unplugging turns it off (refresh-on-power.sh calls
# "game-mode.sh unplugged" on every power change).
# login: run at login; game mode does not outlive a restart (its Hyprland part is gone after one anyway).
dir="$(cd "$(dirname "$0")/.." && pwd)"
state="${XDG_CACHE_HOME:-$HOME/.cache}/sunbird/game-mode.json"
q() { timeout 3 qs -c sunbird ipc call "$@" 2>/dev/null; }
cfg() { python3 -c 'import json,sys
c=json.load(open(sys.argv[1]))
for k in sys.argv[2].split("."): c=(c or {}).get(k)
print(json.dumps(c))' "${XDG_CONFIG_HOME:-$HOME/.config}/sunbird/config.json" "$1" 2>/dev/null; }
saved() { python3 -c 'import json,sys; print(json.dumps(json.load(open(sys.argv[1])).get(sys.argv[2])))' "$state" "$1" 2>/dev/null; }

ac_online() {
    local f
    for f in /sys/class/power_supply/*/online; do
        [[ "$(cat "$(dirname "$f")/type" 2>/dev/null)" == Mains ]] || continue
        [[ "$(cat "$f")" == 1 ]] && return 0
    done
    return 1
}

on() {
    [[ -f "$state" ]] && return 0
    if ! ac_online; then
        notify-send -a Sunbird -i battery-caution "Game mode needs the charger" \
            "On battery the graphics card is held back. Plug in the charger, then turn it on." 2>/dev/null
        return 1
    fi
    mkdir -p "$(dirname "$state")"
    local dnd prof scale quotes
    dnd="$(cfg notifications.doNotDisturb)"; [[ "$dnd" == true ]] || dnd=false
    prof="$(powerprofilesctl get 2>/dev/null || echo balanced)"
    scale="$(cfg appearance.animationScale)"; [[ "$scale" =~ ^[0-9.]+$ ]] || scale=1
    quotes="$(cfg bar.quotes)"; [[ "$quotes" == false ]] || quotes=true
    printf '{"doNotDisturb":%s,"profile":"%s","animationScale":%s,"quotes":%s}\n' "$dnd" "$prof" "$scale" "$quotes" >"$state"
    notify-send -a Sunbird -i input-gaming "Game mode on" "Notifications and effects are off." 2>/dev/null

    q sunbird setConfig notifications.doNotDisturb true >/dev/null
    q sunbird setConfig appearance.animationScale 0 >/dev/null      # Sunbird's own (bar, panels, popups)
    q sunbird setConfig bar.quotes false >/dev/null                 # the bar's quotes and their moving motes
    powerprofilesctl set performance 2>/dev/null
    hyprctl eval 'hl.config({ animations = { enabled = false }, decoration = { blur = { enabled = false }, shadow = { enabled = false } } })' >/dev/null
    # the glass on every window (hyprglass plugin): Hyprland used up to 55% of the graphics card on it in a
    # browser game. Its own call: when the plugin is not loaded the line fails alone.
    hyprctl eval 'hl.config({ plugin = { hyprglass = { enabled = 0 } } })' >/dev/null 2>&1
}

off() {
    [[ -f "$state" ]] || return 0
    local dnd prof scale quotes
    dnd="$(saved doNotDisturb)"; [[ "$dnd" == true ]] || dnd=false
    prof="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("profile", "balanced"))' "$state" 2>/dev/null)"
    scale="$(saved animationScale)"; [[ "$scale" =~ ^[0-9.]+$ ]] || scale=1
    quotes="$(saved quotes)"; [[ "$quotes" == false ]] || quotes=true
    q sunbird setConfig notifications.doNotDisturb "$dnd" >/dev/null
    q sunbird setConfig appearance.animationScale "$scale" >/dev/null
    q sunbird setConfig bar.quotes "$quotes" >/dev/null
    powerprofilesctl set "${prof:-balanced}" 2>/dev/null
    hyprctl reload >/dev/null        # the saved Hyprland settings (animations, blur, shadows) as they were
    "$dir/scripts/refresh-on-power.sh" apply     # reload set the saved refresh rate: 60 Hz again on battery
    rm -f "$state"
    notify-send -a Sunbird -i input-gaming "Game mode off" "${off_why:-Everything is back as it was.}" 2>/dev/null
}

case "${1:-status}" in
    on) on ;;
    off) off ;;
    toggle) if [[ -f "$state" ]]; then off; else on; fi ;;
    # From refresh-on-power.sh on every plug/unplug: off when the charger is gone
    unplugged)
        [[ -f "$state" ]] && ! ac_online || exit 0
        off_why="The charger was unplugged; everything is back as it was." off ;;
    status) [[ -f "$state" ]] && echo true || echo false ;;
    login)
        [[ -f "$state" ]] || exit 0
        for _ in $(seq 1 40); do q sunbird generation >/dev/null && break; sleep 0.5; done
        off ;;
    *) echo "usage: game-mode.sh on|off|toggle|status|login|unplugged" >&2; exit 2 ;;
esac
