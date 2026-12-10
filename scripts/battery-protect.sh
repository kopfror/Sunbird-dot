#!/usr/bin/env bash
# Battery protection (stop charging at about 80 %), where the laptop supports it.
#
#   battery-protect.sh get        -> "unsupported" | "on" | "off"
#   battery-protect.sh set on|off
#
# Lenovo IdeaPad / Yoga:  charge_types   Long_Life <-> Standard
# ThinkPad, ASUS, Dell, Huawei, ...:  charge_control_end_threshold  80 <-> 100
# Sunbird's udev rule (90-sunbird-battery.rules) lets the wheel group write
# these files; without it the system asks for the password (pkexec).
set -u
bat=""
for b in /sys/class/power_supply/BAT*; do [[ -d $b ]] && { bat=$b; break; }; done

kind=""
if [[ -n $bat && -f $bat/charge_types ]] && grep -q "Long_Life" "$bat/charge_types"; then
    kind=types; file=$bat/charge_types
elif [[ -n $bat && -f $bat/charge_control_end_threshold ]]; then
    kind=threshold; file=$bat/charge_control_end_threshold
fi

case "${1:-get}" in
get)
    [[ -z $kind ]] && { echo unsupported; exit 0; }
    if [[ $kind == types ]]; then
        grep -q "\[Long_Life\]" "$file" && echo on || echo off
    else
        (( $(cat "$file") < 100 )) && echo on || echo off
    fi ;;
set)
    [[ -z $kind ]] && { echo "error: not supported on this computer"; exit 1; }
    case "${2:-}" in
        on)  v=$([[ $kind == types ]] && echo Long_Life || echo 80) ;;
        off) v=$([[ $kind == types ]] && echo Standard || echo 100) ;;
        *)   echo "usage: $0 set on|off"; exit 2 ;;
    esac
    if [[ -w $file ]]; then
        echo "$v" > "$file"
    else
        "$(dirname "$0")/as-admin.sh" "Battery protection $2" \
            "$([[ $2 == on ]] && echo "Stops charging near 80% so the battery lasts longer." || echo "Lets the battery charge to 100% again.")" \
            -- sh -c "echo '$v' > '$file'"
    fi && echo ok || echo "error: could not change it" ;;
*)
    echo "usage: $0 get | set on|off"; exit 2 ;;
esac
