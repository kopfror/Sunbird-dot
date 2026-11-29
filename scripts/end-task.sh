#!/usr/bin/env bash
# End task: force-quit the focused app and everything it started (helpers,
# background services), like "End task" in a task manager. Bound to Super+Q.
#
# Safety: never kills Sunbird itself, Hyprland or the login session. Apps that
# run in their own systemd scope (app-*.scope) are ended as a whole scope;
# otherwise the window's process and all its children are killed.
set -u

win="$(hyprctl activewindow -j 2>/dev/null)" || exit 0
pid="$(printf '%s' "$win" | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("pid") or "")
except Exception: print("")')"
[[ "$pid" =~ ^[0-9]+$ ]] && (( pid > 1 )) || exit 0

comm="$(cat /proc/$pid/comm 2>/dev/null)"
# Sunbird's own windows (Settings, pickers) live in quickshell: just close
# the window, never kill the shell.
case "$comm" in
    qs|quickshell|Hyprland|hyprland)
        [[ -n "${1:-}" ]] && exit 0   # test mode: never touch real windows
        exec hyprctl dispatch 'hl.dsp.window.close()' ;;
esac

# The app's own systemd scope, if it has one (launched apps usually do).
unit="$(sed -n 's|^0::.*/\(app-[^/]*\.scope\)$|\1|p' /proc/$pid/cgroup 2>/dev/null)"
if [[ -n "$unit" ]]; then
    systemctl --user kill --signal=SIGKILL "$unit" 2>/dev/null && exit 0
fi

# Fallback: the process and all its descendants.
kill_tree() {
    local p="$1" c
    for c in $(pgrep -P "$p" 2>/dev/null); do kill_tree "$c"; done
    kill -KILL "$p" 2>/dev/null
}
kill_tree "$pid"
