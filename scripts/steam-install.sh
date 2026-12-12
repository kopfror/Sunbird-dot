#!/usr/bin/env bash
# Installs Steam for big screen mode, in a terminal (the warning in modules/bigscreen/BigScreenWarning.qml and
# Settings > Big screen mode open it). The user types their own password and agrees to pacman's own summary.
#   1. Steam needs the multilib repository (32-bit libraries): turned on in /etc/pacman.conf if it is off
#      (a copy is kept as /etc/pacman.conf.sunbird-bak)
#   2. pacman -S steam: pacman shows the download size and waits for yes
#   3. Steam's text made sharp on scaled screens (it runs through XWayland): XWayland stops stretching it
#      (hypr/sunbird.lua turns that on once Steam is installed) and Steam scales its own text instead, from its
#      menu entry (~/.local/share/applications/steam.desktop, which also opens Steam through steam-open.sh)
#   4. Offers to start big screen mode
# SUNBIRD_TEST_DRY=1: prints the commands that need root instead of running them.

dir="$(cd "$(dirname "$0")/.." && pwd)"
bold=$'\e[1m'; dim=$'\e[2m'; red=$'\e[31m'; green=$'\e[32m'; off=$'\e[0m'

run_root() {
    if [ -n "$SUNBIRD_TEST_DRY" ]; then echo "${dim}(test) sudo $*${off}"; return 0; fi
    sudo "$@"
}
finish() {
    echo
    read -rp "Press Enter to close this window." _
    exit "${1:-0}"
}

echo "${bold}Install Steam for big screen mode${off}"
echo "Steam Big Picture is what big screen mode shows. This installs Steam from Arch's own repositories."
echo

if [ -z "$SUNBIRD_TEST_DRY" ] && command -v steam >/dev/null 2>&1; then
    echo "${green}Steam is already installed.${off}"
    finish 0
fi
if ! command -v pacman >/dev/null 2>&1; then
    echo "${red}This system has no pacman: install Steam with your system's own package manager.${off}"
    finish 1
fi

# 1. multilib
if ! grep -qE '^\[multilib\]' /etc/pacman.conf; then
    echo "${bold}Step 1 of 3:${off} Steam needs Arch's 32-bit repository (multilib), which is off. Turning it on."
    if grep -qE '^#\[multilib\]' /etc/pacman.conf; then
        run_root cp /etc/pacman.conf /etc/pacman.conf.sunbird-bak || finish 1
        # uncomment "[multilib]" and the Include line right after it (not multilib-testing)
        run_root sed -i '/^#\[multilib\]$/{s/^#//;n;s/^#Include/Include/}' /etc/pacman.conf || finish 1
    else
        run_root sh -c 'printf "\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n" >> /etc/pacman.conf' || finish 1
    fi
    run_root pacman -Sy || { echo "${red}Could not read the package lists. Check the internet connection.${off}"; finish 1; }
else
    echo "${bold}Step 1 of 3:${off} the 32-bit repository (multilib) is already on."
fi
echo

# 2. Steam
echo "${bold}Step 2 of 3:${off} installing Steam. pacman shows how much it downloads and asks before it starts."
echo "${dim}If it asks which provider to use for a 32-bit driver, pick the one for your graphics card (Enter takes the first).${off}"
if ! run_root pacman -S --needed steam; then
    echo
    echo "${red}Steam was not installed.${off} Nothing else was changed after step 1."
    finish 1
fi
echo

# 3. sharp text
echo "${bold}Step 3 of 3:${off} making Steam's text sharp on this screen."
scale="$(hyprctl monitors -j 2>/dev/null | jq -r '[.[].scale] | max // 1')"
opts=""
awk -v s="$scale" 'BEGIN { exit !(s > 1) }' && opts="-forcedesktopscaling 1.5 "
src=/usr/share/applications/steam.desktop dst="$HOME/.local/share/applications/steam.desktop"
[ -n "$SUNBIRD_TEST_DRY" ] && dst="${XDG_RUNTIME_DIR:-/tmp}/sunbird-test/steam.desktop"   # never the real one
if [ -f "$src" ] || [ -n "$SUNBIRD_TEST_DRY" ]; then
    mkdir -p "${dst%/*}"
    if [ -f "$src" ]; then cp "$src" "$dst"; else printf '[Desktop Entry]\nName=Steam\nExec=/usr/bin/steam %%U\n' > "$dst"; fi
    sed -i "s#^Exec=/usr/bin/steam %U#Exec=$dir/scripts/steam-open.sh ${opts}%U#" "$dst"
    update-desktop-database -q "${dst%/*}" 2>/dev/null
fi
[ -z "$SUNBIRD_TEST_DRY" ] && hyprctl reload >/dev/null 2>&1   # hypr/sunbird.lua: XWayland stops stretching Steam once it is installed
echo "${green}Done: Steam is installed.${off}"
echo

# 4. start
read -rp "Start big screen mode now? [Y/n] " ans
case "$ans" in
    [nN]*) echo "You can start it any time with its key (Settings > Big screen mode)." ; finish 0 ;;
esac
[ -n "$SUNBIRD_TEST_DRY" ] && { echo "${dim}(test) would start big screen mode${off}"; finish 0; }
setsid -f "$dir/scripts/big-picture.sh" >/dev/null 2>&1 < /dev/null
exit 0
