#!/usr/bin/env bash
# At login: tells the user when Hyprland or Quickshell is newer than the versions Sunbird was last tested
# with, so a part that stops working after a big system update does not break without a word.
# Compares major.minor only (0.57.1 -> 0.57.3 is not a warning, 0.57 -> 0.58 is). Warns once per version.
# Update TESTED_* when Sunbird has been checked on a newer release.

TESTED_HYPRLAND="0.57"
TESTED_QUICKSHELL="0.3"

state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/sunbird"
state_file="$state_dir/version-warned"

# Versions in use (the env vars are only for testing)
hypr="${SUNBIRD_TEST_HYPRLAND:-$(hyprctl version -j 2>/dev/null | jq -r '.version // empty' 2>/dev/null)}"
[ -n "$hypr" ] || hypr="$(pacman -Q hyprland 2>/dev/null | awk '{print $2}' | cut -d- -f1)"
qs_ver="${SUNBIRD_TEST_QUICKSHELL:-$(qs --version 2>/dev/null | awk 'NR==1{print $2}')}"

# true when $1's major.minor is above $2
newer() {
    local mm
    mm="$(printf '%s' "$1" | cut -d. -f1-2)"
    [ -n "$mm" ] && [ "$mm" != "$2" ] && [ "$(printf '%s\n%s\n' "$mm" "$2" | sort -V | tail -1)" = "$mm" ]
}

names=()
newer "$hypr" "$TESTED_HYPRLAND" && names+=("Hyprland $hypr")
newer "$qs_ver" "$TESTED_QUICKSHELL" && names+=("Quickshell $qs_ver")
[ ${#names[@]} -gt 0 ] || exit 0

key="${names[*]}"
[ "$(cat "$state_file" 2>/dev/null)" = "$key" ] && exit 0

if [ ${#names[@]} -eq 2 ]; then what="${names[0]} and ${names[1]}"; else what="${names[0]}"; fi

# Wait for the shell's notification server (the autostart runs before the shell is up)
[ -n "$SUNBIRD_TEST_HYPRLAND$SUNBIRD_TEST_QUICKSHELL" ] || sleep 15

notify-send -a Sunbird -i system-software-update "Sunbird update coming" \
    "Sunbird has not been tested with $what yet. If something looks wrong, a Sunbird update will fix it soon." \
    2>/dev/null || exit 0

mkdir -p "$state_dir"
printf '%s' "$key" > "$state_file"
