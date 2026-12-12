#!/usr/bin/env bash
# Steam Big Picture on the Copilot key (it sends Shift+Super+F23; Settings > Shortcuts can move it).
# Opens Big Picture (starting Steam if it is not running) and turns game mode on with it; pressed again while
# Big Picture is open, closes it. When Big Picture closes (this key or Steam's own Exit), game mode goes off
# again, but only if it was this key that turned it on.
# Steam stays in the background, like Obsidian: started from here it starts silent, and when Big Picture closes
# its desktop window goes to the hidden workspace special:steam (Steam keeps running), unless that window was on
# screen before. Opening Steam from the menu brings it back (scripts/steam-open.sh, via the user's menu entry).
# It opens on the main screen (the laptop's own; the first screen when there is none), not where the pointer is.
# Big screen mode comes with it (scripts/bigscreen.py): the apps the user allowed (Settings > Big screen mode)
# move to a second workspace, every other app is closed by force (after the user agreed, once or every time),
# and Sunbird's helpers that do nothing for a game stop until Big Picture closes.
#   big-picture.sh            open / close
#   big-picture.sh --confirmed  open after the user agreed to the warning (modules/bigscreen/BigScreenWarning.qml)
#   big-picture.sh watch      (internal) wait for Big Picture to close, then game mode off

dir="$(cd "$(dirname "$0")/.." && pwd)"
run="${XDG_RUNTIME_DIR:-/tmp}"
flag="$run/sunbird-bigpicture-gamemode"   # exists: game mode was turned on by Big Picture
hide="$run/sunbird-bigpicture-hide"       # exists: Steam's desktop window was not on screen before Big Picture

steam_windows() {   # addresses of Steam's own desktop windows on screen (not Big Picture, not hidden)
    hyprctl clients -j 2>/dev/null | jq -r '.[] | select(.class == "steam" and (.title | test("Big Picture"; "i") | not)
        and (.workspace.name | startswith("special:") | not)) | .address'
}

hidden_steam() {    # Steam's desktop window already on the hidden workspace
    hyprctl clients -j 2>/dev/null | jq -r '.[] | select(.class == "steam" and .workspace.name == "special:steam") | .address'
}

# The menu entry for Steam runs steam-open.sh, so opening Steam from the menu brings its hidden window back
# (a user copy of Steam's entry, keeping any options already in it, e.g. -forcedesktopscaling)
menu_entry() {
    local src=/usr/share/applications/steam.desktop dst="$HOME/.local/share/applications/steam.desktop"
    grep -q steam-open.sh "$dst" 2>/dev/null && return
    [ -f "$dst" ] || { [ -f "$src" ] && mkdir -p "${dst%/*}" && cp "$src" "$dst"; } || return
    sed -i "s#^Exec=/usr/bin/steam#Exec=$dir/scripts/steam-open.sh#" "$dst"
    update-desktop-database -q "${dst%/*}" 2>/dev/null
}

bp_addr() {   # address and monitor id of the Big Picture window
    hyprctl clients -j 2>/dev/null | jq -r '[.[] | select(.class == "steam" and (.title | test("Big Picture"; "i")))][0] // empty | "\(.address) \(.monitor)"'
}

# name, id, active workspace and middle point of the main screen (Settings > Display > Main screen; by default
# the laptop's own, else the first)
main_screen() {
    local p
    p="$(jq -r '.display.primary // ""' "${XDG_CONFIG_HOME:-$HOME/.config}/sunbird/config.json" 2>/dev/null)"
    hyprctl monitors -j 2>/dev/null | jq -r --arg p "$p" '(map(select(.name == $p)) + map(select(.name | test("^(eDP|LVDS|DSI)"))) + sort_by(.id))[0]
        | "\(.name) \(.id) \(.activeWorkspace.id) \(.x + (.width / .scale / 2 | floor)) \(.y + (.height / .scale / 2 | floor))"'
}

# Focus the main screen and put the pointer in its middle (Steam opens Big Picture on the focused screen,
# and the pointer belongs with the game)
focus_main() {
    read -r name _ _ cx cy < <(main_screen)
    [ -n "$name" ] || return
    hyprctl dispatch "hl.dsp.focus({ monitor = \"$name\" })" >/dev/null
    hyprctl dispatch "hl.dsp.cursor.move({ x = $cx, y = $cy })" >/dev/null
}

bp_open() {
    hyprctl clients -j 2>/dev/null | jq -e '.[] | select(.class == "steam" and (.title | test("Big Picture"; "i")))' >/dev/null
}

if [ "$1" = watch ]; then
    exec 9>"$run/sunbird-bigpicture-watch.lock"
    flock -n 9 || exit 0                      # one watcher at a time
    for _ in $(seq 1 60); do bp_open && break; sleep 1; done    # Steam may still be starting
    # Steam can still put it on another screen (where its window was): move it to the main one
    read -r addr mon < <(bp_addr)
    read -r name mid ws _ < <(main_screen)
    if [ -n "$addr" ] && [ -n "$mid" ] && [ "$mon" != "$mid" ]; then
        hyprctl dispatch "hl.dsp.window.move({ workspace = \"$ws\", follow = true, window = \"address:$addr\" })" >/dev/null
        focus_main
    fi
    while bp_open; do sleep 2; done
    # Steam brings its desktop window back when Big Picture closes: the rule turned on below already opened it on
    # the hidden workspace; moved there here too in case it was not (an older Hyprland config)
    if [ -f "$hide" ]; then
        rm -f "$hide"
        # only the window Steam itself brings back (within ~8 s, once): one the user opens later stays
        for _ in $(seq 1 16); do
            wins="$(steam_windows)"
            if [ -n "$wins" ]; then
                for a in $wins; do
                    hyprctl dispatch "hl.dsp.window.move({ workspace = \"special:steam\", follow = false, window = \"address:$a\" })" >/dev/null
                done
                break
            fi
            [ -n "$(hidden_steam)" ] && break
            sleep 0.5
        done
        sleep 1
        hyprctl eval 'if SunbirdSteamHidden then SunbirdSteamHidden:set_enabled(false) end' >/dev/null
    fi
    python3 "$dir/scripts/bigscreen.py" leave
    if [ -f "$flag" ]; then
        rm -f "$flag"
        "$dir/scripts/game-mode.sh" off
    fi
    exit 0
fi

# Big screen mode switched off (Settings > Big screen mode): the key does nothing
if [ "$(jq -r 'if .bigScreen.enabled == false then "off" else "on" end' "${XDG_CONFIG_HOME:-$HOME/.config}/sunbird/config.json" 2>/dev/null)" = off ] \
   && [ "$(python3 "$dir/scripts/bigscreen.py" status)" = off ]; then
    exit 0
fi

# No Steam: ask to install it (modules/bigscreen/BigScreenWarning.qml opens scripts/steam-install.sh)
if [ -n "$SUNBIRD_TEST_NOSTEAM" ] || ! command -v steam >/dev/null 2>&1; then
    timeout 3 qs -c sunbird ipc call bigscreen needSteam >/dev/null 2>&1 \
        || notify-send -a Sunbird -i input-gaming "Big screen mode needs Steam" "Install Steam (Settings > Big screen mode) to use it." 2>/dev/null
    exit 0
fi

if bp_open; then
    exec steam steam://close/bigpicture >/dev/null 2>&1   # the watcher turns game mode off
fi

# Every app that is not allowed closes by force: the user agrees first (modules/bigscreen/BigScreenWarning.qml),
# which starts this again with --confirmed. Until then, and if the warning cannot be shown, nothing starts.
skip="$(jq -r '.bigScreen.skipWarning // false' "${XDG_CONFIG_HOME:-$HOME/.config}/sunbird/config.json" 2>/dev/null)"
if [ "$1" != --confirmed ] && [ "$skip" != true ]; then
    timeout 3 qs -c sunbird ipc call bigscreen confirm >/dev/null 2>&1 \
        || notify-send -a Sunbird -i input-gaming "Big screen mode did not start" "Sunbird could not show its warning first. Try again in a moment." 2>/dev/null
    exit 0
fi

# Game mode on (it says so itself when it cannot: on battery)
if [ "$("$dir/scripts/game-mode.sh" status)" = false ]; then
    "$dir/scripts/game-mode.sh" on
    [ "$("$dir/scripts/game-mode.sh" status)" = true ] && touch "$flag"
fi
menu_entry
if [ -z "$(steam_windows)" ]; then
    touch "$hide"
    # from now until it is back, Steam's desktop window opens on the hidden workspace (hypr/sunbird.lua)
    hyprctl eval 'if SunbirdSteamHidden then SunbirdSteamHidden:set_enabled(true) end' >/dev/null
else
    rm -f "$hide"
fi
python3 "$dir/scripts/bigscreen.py" enter
setsid -f "$0" watch >/dev/null 2>&1 < /dev/null
focus_main

# Steam started from here keeps the launch options of the user's own Steam launcher (e.g. its scaling)
if ! pgrep -x steam >/dev/null; then
    opts="$(sed -n 's#^Exec=[^ ]*steam\(-open\.sh\)\? \(.*\)%U$#\2#p' "$HOME/.local/share/applications/steam.desktop" 2>/dev/null | head -1)"
    # shellcheck disable=SC2086
    setsid -f steam -silent $opts steam://open/bigpicture >/dev/null 2>&1 < /dev/null
    exit 0
fi
exec steam steam://open/bigpicture >/dev/null 2>&1
