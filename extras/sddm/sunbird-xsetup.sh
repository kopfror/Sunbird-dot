#!/bin/sh
# SDDM Xsetup (runs as root before the login screen, X11): with several monitors,
# make the laptop's own panel (eDP/LVDS/DSI) the primary screen and put the mouse
# pointer in its middle, where the password box is (sunbird-dawn shows it there).
# Installed as /usr/share/sunbird/sddm-xsetup.sh, used by sddm.conf.d/20-sunbird-screens.conf.
command -v xrandr >/dev/null || exit 0
out=$(xrandr --query | awk '/ connected/ && $1 ~ /^(eDP|LVDS|DSI)/ {print $1; exit}')
[ -n "$out" ] || exit 0
xrandr --output "$out" --primary
geo=$(xrandr --query | awk -v o="$out" '$1 == o { for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+x[0-9]+\+[0-9]+\+[0-9]+$/) { print $i; exit } }')
[ -n "$geo" ] || exit 0
w=${geo%%x*}; rest=${geo#*x}; h=${rest%%+*}; xy=${rest#*+}; x=${xy%%+*}; y=${xy#*+}
command -v xdotool >/dev/null && xdotool mousemove $((x + w / 2)) $((y + h / 2))
exit 0
