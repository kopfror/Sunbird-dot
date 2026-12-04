#!/usr/bin/env bash
# What the lid and the power button do, as chosen in Settings > Power.
#   power-action.sh lid | powerkey | inhibit
# "inhibit" runs at login: it tells logind that Sunbird handles the lid and the
# power button (a systemd inhibitor, no sudo), so these binds decide instead.
cfg() { python3 -c "import json,os,sys;d=json.load(open(os.path.expanduser('~/.config/sunbird/config.json')));print((d.get('power') or {}).get(sys.argv[1]) or sys.argv[2])" "$1" "$2" 2>/dev/null || echo "$2"; }
case "${1:-}" in
    inhibit)
        exec systemd-inhibit --what=handle-lid-switch:handle-power-key --who=Sunbird \
            --why="Sunbird handles the lid and power button (Settings > Power)" --mode=block sleep infinity ;;
    lid)
        case "$(cfg lidAction suspend)" in
            suspend)    systemctl suspend ;;
            hibernate)  systemctl hibernate ;;
            screen-off) hyprctl dispatch 'hl.dsp.dpms({ action = "off" })' ;;
            nothing)    : ;;
        esac ;;
    powerkey)
        case "$(cfg powerKeyAction menu)" in
            menu)     if command -v hyprshutdown >/dev/null 2>&1; then hyprshutdown; else notify-send -a Sunbird "Power" "No power menu yet: use Super+M to log out"; fi ;;
            suspend)  systemctl suspend ;;
            poweroff) systemctl poweroff ;;
            nothing)  : ;;
        esac ;;
    *) echo "usage: power-action.sh lid|powerkey|inhibit" >&2; exit 2 ;;
esac
