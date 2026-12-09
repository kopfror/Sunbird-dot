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
        # Only for a lid that is closed now, and not just after waking up: after a resume the lid event came again
        # and put it back to sleep 9 s later, and that second, quick sleep never woke up (the screen stayed black).
        state=$(awk '{print $2}' /proc/acpi/button/lid/*/state 2>/dev/null | head -1)
        [ "$state" = open ] && exit 0
        woke=$(journalctl -k -b -g 'PM: suspend exit' -n 1 -o short-unix --no-pager -q 2>/dev/null | tail -1 | cut -d. -f1)
        [ -n "$woke" ] && [ $(( $(date +%s) - woke )) -lt 20 ] && exit 0
        case "$(cfg lidAction suspend)" in
            suspend)    systemctl suspend ;;
            hibernate)  # only if this computer can hibernate (disk swap + resume); otherwise sleep
                        if [ "$(busctl call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager CanHibernate 2>/dev/null)" = 's "yes"' ]; then
                            systemctl hibernate
                        else
                            systemctl suspend
                        fi ;;
            screen-off) hyprctl dispatch 'hl.dsp.dpms({ action = "off" })' ;;
            nothing)    : ;;
        esac ;;
    powerkey)
        case "$(cfg powerKeyAction menu)" in
            menu)     qs -c sunbird ipc call session toggle ;;   # Sunbird's session menu, as Super+Escape
            suspend)  systemctl suspend ;;
            poweroff) systemctl poweroff ;;
            nothing)  : ;;
        esac ;;
    *) echo "usage: power-action.sh lid|powerkey|inhibit" >&2; exit 2 ;;
esac
