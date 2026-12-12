#!/usr/bin/env bash
# Opening Steam the normal way (the menu, a steam:// link) when it runs in the background: after Big Picture its
# desktop window sits on the hidden workspace special:steam (scripts/big-picture.sh), like Obsidian's. This brings
# it to the workspace in use, then hands the arguments to Steam as the menu always did.
#   steam-open.sh [steam options and links]      (the user's copy of Steam's menu entry runs this)

read -r addr ws active <<<"$(
    { hyprctl clients -j; hyprctl activeworkspace -j; } 2>/dev/null | jq -rs '
        (.[0] | map(select(.class == "steam" and (.title | test("Big Picture"; "i") | not)))[0]) as $c
        | if $c then "\($c.address) \($c.workspace.name) \(.[1].id)" else empty end'
)"

if [[ -n "$addr" && "$ws" == special:* && -n "$active" ]]; then
    hyprctl dispatch "hl.dsp.window.move({ workspace = \"$active\", follow = false, window = \"address:$addr\" })" >/dev/null
    hyprctl dispatch "hl.dsp.focus({ window = \"address:$addr\" })" >/dev/null
fi
exec /usr/bin/steam "$@"
