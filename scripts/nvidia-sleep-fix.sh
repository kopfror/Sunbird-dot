#!/usr/bin/env bash
# Safer sleep for laptops with an NVIDIA card: some (e.g. Lenovo LOQ 15IAX9, RTX 3050, nvidia-open 620) froze when
# waking from deep sleep (S3): the log stopped right after "Restarting tasks", NVIDIA's resume never ran, the screen
# stayed black. This uses the modern sleep (s2idle) with NVIDIA's S0ix power management instead.
#   nvidia-sleep-fix.sh status   -> {"applied": bool, "mode": "s2idle [deep]"}
#   nvidia-sleep-fix.sh apply    asks for the password; works after a restart
#   nvidia-sleep-fix.sh undo     back to the defaults (after a restart)
set -uo pipefail
SLEEP=/etc/systemd/sleep.conf.d/70-sunbird-s2idle.conf
NV=/etc/modprobe.d/70-sunbird-nvidia-sleep.conf

case "${1:-status}" in
    status)
        a=false; [[ -f "$SLEEP" && -f "$NV" ]] && a=true
        printf '{"applied": %s, "mode": "%s"}\n' "$a" "$(cat /sys/power/mem_sleep 2>/dev/null)" ;;
    apply)
        echo "Safer sleep for the NVIDIA card (needs your password):"
        sudo sh -c "mkdir -p /etc/systemd/sleep.conf.d \
            && printf '# Sunbird: modern sleep (s2idle) instead of deep (S3), which froze on wake with NVIDIA\n[Sleep]\nMemorySleepMode=s2idle\n' > '$SLEEP' \
            && printf '# Sunbird: NVIDIA keeps its memory and sleeps with s2idle (S0ix)\noptions nvidia NVreg_EnableS0ixPowerManagement=1 NVreg_PreserveVideoMemoryAllocations=1 NVreg_TemporaryFilePath=/var/tmp\n' > '$NV' \
            && mkinitcpio -P" \
            && echo && echo "Done. Restart the computer for it to take effect." ;;
    undo)
        echo "Back to the default sleep (needs your password):"
        sudo sh -c "rm -f '$SLEEP' '$NV' && mkinitcpio -P" && echo "Done. Restart the computer." ;;
    *) echo "usage: nvidia-sleep-fix.sh status | apply | undo" >&2; exit 2 ;;
esac
