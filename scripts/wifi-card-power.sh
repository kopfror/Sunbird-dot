#!/usr/bin/env bash
# Power saving inside the Wi-Fi card (its driver), for any card Sunbird knows: on Linux several drivers save power
# so eagerly that Wi-Fi pauses and lags (Windows' own drivers do not). Settings > Network > Wi-Fi card power saving.
#   wifi-card-power.sh status   -> {"driver": "rtw89_8852be", "supported": true, "off": false}
#   wifi-card-power.sh off      writes /etc/modprobe.d/70-sunbird-wifi-power.conf (asks for the password; restart)
#   wifi-card-power.sh on       removes that file (the driver's own default again, after a restart)
set -uo pipefail
FILE=/etc/modprobe.d/70-sunbird-wifi-power.conf

driver() {
    local d
    for d in /sys/class/net/*/wireless; do
        [[ -e "$d" ]] || continue
        basename "$(readlink -f "$(dirname "$d")/device/driver")"
        return
    done
}

# the module options that turn the driver's power saving off (empty: none known for it)
options() {
    case "$1" in
        rtw89_*)  printf 'options rtw89_core disable_ps_mode=y\noptions rtw89_pci disable_aspm_l1=y disable_aspm_l1ss=y\n' ;;
        rtw88_*)  printf 'options rtw88_core disable_lps_deep=y\noptions rtw88_pci disable_aspm=y\n' ;;
        iwlwifi)  printf 'options iwlwifi power_save=0\noptions iwlmvm power_scheme=1\n' ;;
        mt7921e)  printf 'options mt7921e disable_aspm=y\n' ;;
        mt7925e)  printf 'options mt7925e disable_aspm=y\n' ;;
        rtl8192ee|rtl8723be|rtl8821ae|rtl8188ee) printf 'options %s fwlps=0 ips=0 swlps=0\n' "$1" ;;
        ath9k)    printf 'options ath9k ps_enable=0\n' ;;
        *) ;;
    esac
}

drv="$(driver)"
case "${1:-status}" in
    status)
        sup=false; [[ -n "$(options "$drv")" ]] && sup=true
        off=false; [[ -f "$FILE" ]] && off=true
        printf '{"driver": "%s", "supported": %s, "off": %s}\n' "${drv:-none}" "$sup" "$off" ;;
    off)
        opts="$(options "$drv")"
        if [[ -z "$opts" ]]; then echo "No known power-saving option for the driver '$drv'."; exit 1; fi
        echo "Wi-Fi card: $drv. Turning its power saving off (needs your password):"
        printf '# Sunbird: Wi-Fi card power saving off (Settings > Network); driver %s\n%s' "$drv" "$opts" \
            | sudo tee "$FILE" >/dev/null && echo "Done. Restart the computer for it to take effect." ;;
    on)
        if [[ -f "$FILE" ]]; then
            echo "Giving the Wi-Fi card its own power saving back (needs your password):"
            sudo rm -f "$FILE" && echo "Done. Restart the computer for it to take effect."
        else
            echo "Already the driver's default."
        fi ;;
    *) echo "usage: wifi-card-power.sh status | off | on" >&2; exit 2 ;;
esac
