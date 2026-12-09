#!/usr/bin/env bash
# Sunbird Settings runs as its own app (settings.qml), so a shell reload (Super+R) does not close it.
#   settings.sh [open|toggle|close]     open, open/close, close
#   settings.sh openPage PAGE           open on a page (Network, Audio, ...)
# A running Settings gets the call over its own IPC and comes to the front; otherwise it is started.
# Everything that used `qs -c sunbird ipc call settings ...` still works: the shell forwards it here.
app="$HOME/.config/quickshell/sunbird/settings.qml"
cmd="${1:-open}"
page="${2:-}"
case "$cmd" in open|toggle|close|openPage) ;; *) echo "usage: settings.sh [open|toggle|close|openPage PAGE]" >&2; exit 2 ;; esac

# One caller at a time: two quick clicks must not start two apps
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/sunbird-settings.lock"
flock -w 5 9

ipc() { timeout 3 qs -p "$app" ipc call settings "$@" >/dev/null 2>&1; }

focus() {   # bring the window to the front (it may be on another workspace)
    local addr
    for _ in $(seq 1 20); do
        addr="$(hyprctl clients -j 2>/dev/null | jq -r '.[] | select(.title == "Sunbird Settings") | .address' | head -n1)"
        [[ -n "$addr" ]] && break
        sleep 0.1
    done
    [[ -n "$addr" ]] && hyprctl dispatch "hl.dsp.focus({ window = \"address:$addr\" })" >/dev/null 2>&1
}

if qs -p "$app" ipc show >/dev/null 2>&1; then
    case "$cmd" in
        close)    ipc close ;;
        toggle)   ipc toggle ;;
        open)     ipc open && focus ;;
        openPage) ipc openPage "$page" && focus ;;
    esac
    exit 0
fi

[[ "$cmd" == close ]] && exit 0
# 9>&-: the app must not keep the lock open (it would hold it for as long as it runs)
SUNBIRD_SETTINGS_PAGE="$page" setsid qs -p "$app" >/dev/null 2>&1 < /dev/null 9>&- &
# hold the lock until the new app answers, so a second call reaches it instead of starting another
for _ in $(seq 1 50); do
    qs -p "$app" ipc show >/dev/null 2>&1 && break
    sleep 0.1
done
