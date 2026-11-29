#!/usr/bin/env bash

# Python's widget-stage router. The ported shell lives inside Ryoku's own
# quickshell instance (`qs -c shell`), so stage commands ride that instance's
# IPC instead of a private quickshell process. Workspace focus belongs to the
# neutral window-manager seam, and Ryoku still owns wallpaper and capture.

source "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/caching.sh" 2>/dev/null || true
source "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/config.sh" 2>/dev/null || true
source "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/i18n.sh" 2>/dev/null || true

ACTION="$1"
TARGET="$2"
SUBTARGET="$3"

send_qs_ipc() {
    qs -c sunbird ipc call main handleCommand "$@" >/dev/null 2>&1
}


QS_NETWORK_CACHE="$QS_CACHE_NETWORK"
NETWORK_MODE_FILE="$QS_NETWORK_CACHE/mode"


if [[ "$ACTION" == "close" ]]; then
    send_qs_ipc "close" "" ""
    exit 0
fi

if [[ "$ACTION" == "guide" || "$ACTION" == "settings" ]]; then
    [[ "$ACTION" == "guide" ]] && echo "qs_manager: 'guide' is deprecated, use 'settings' instead" >&2
    SUBTARGET="$TARGET"
    TARGET="settings"
    ACTION="open"
fi

if [[ ( "$ACTION" == "open" || "$ACTION" == "toggle" ) && ( "$TARGET" == "settings" || "$TARGET" == "guide" ) ]]; then
    # Sunbird: the Settings app replaces Python's own guide window.
    case "$SUBTARGET" in
        display|monitors) page=Display ;;
        wallpaper|theme) page=Wallpaper ;;
        dock) page=Dock ;;
        about|updates) page=About ;;
        network|wifi) page=Network ;;
        bluetooth|bt) page=Bluetooth ;;
        audio|sound|osd) page=Audio ;;
        *) page=Bars ;;
    esac
    qs -c sunbird ipc call settings openPage "$page" >/dev/null 2>&1
    exit 0
fi

if [[ "$ACTION" == "open" || "$ACTION" == "toggle" ]]; then
    case "$TARGET" in
        network)
            [[ -d "$QS_NETWORK_CACHE" ]] || mkdir -p "$QS_NETWORK_CACHE"
            [[ -n "$SUBTARGET" ]] && echo "$SUBTARGET" > "$NETWORK_MODE_FILE"
            ;;
        wallpaper)
            "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/../../../../../scripts/wallpaper.sh" ui
            exit 0
            ;;
        applauncher|launcher)
            qs -c sunbird ipc call launcher toggle >/dev/null 2>&1
            exit 0
            ;;
        clipboard|clip)
            send_qs_ipc "$ACTION" "clipboard" "$SUBTARGET"
            exit 0
            ;;
    esac
    send_qs_ipc "$ACTION" "$TARGET" "$SUBTARGET"
    exit 0
fi
