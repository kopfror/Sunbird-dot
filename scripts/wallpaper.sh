#!/usr/bin/env bash
# Sunbird wallpaper launcher.
# Subcommands:
#   ui     - open the ryogami wallpaper picker (starts daemon if not running)
#   daemon - start the ryogami wallpaper daemon (for autostart)
#   random - pick and apply a random wallpaper from the wallpaper folder
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

# Folder from Settings > Wallpaper (wallpaper.folder), default ~/Wallpapers.
WALLPAPER_DIR="$(jq -r '.wallpaper.folder // "~/Wallpapers"' "$HOME/.config/sunbird/config.json" 2>/dev/null || echo "~/Wallpapers")"
WALLPAPER_DIR="${WALLPAPER_DIR/#\~/$HOME}"

# The picker's own settings live per user (the copy in tools/ is read-only on
# installed systems and holds template paths): ~/.config/sunbird/ryogami.
RYOGAMI_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/sunbird/ryogami"
if [[ ! -f "$RYOGAMI_CONFIG/ryoku/ryogami.json" ]]; then
    mkdir -p "$RYOGAMI_CONFIG/ryoku"
    for f in ryogami.json theme.json; do
        [[ -f "$ROOT_DIR/tools/ryogami/.config/ryoku/$f" ]] || continue
        sed -e "s|~/.config/quickshell/sunbird|$ROOT_DIR|g" -e "s|~/|$HOME/|g" \
            "$ROOT_DIR/tools/ryogami/.config/ryoku/$f" > "$RYOGAMI_CONFIG/ryoku/$f"
    done
    [[ -d "$ROOT_DIR/tools/ryogami/.config/ryoku/rices" ]] && cp -r "$ROOT_DIR/tools/ryogami/.config/ryoku/rices" "$RYOGAMI_CONFIG/ryoku/"
fi

get_sock_path() {
    if [[ -n "${XDG_RUNTIME_DIR:-}" ]]; then
        echo "$XDG_RUNTIME_DIR/ryogami.sock"
    else
        echo "/tmp/ryogami.sock"
    fi
}

is_daemon_running() {
    local sock
    sock="$(get_sock_path)"
    [[ -S "$sock" ]] || return 1
    python3 -c "import socket; s = socket.socket(socket.AF_UNIX); s.connect('$sock'); s.close()" 2>/dev/null
}

start_daemon_bg() {
    local sock
    sock="$(get_sock_path)"
    if is_daemon_running; then
        return 0
    fi
    rm -f "$sock"
    env XDG_CONFIG_HOME="$RYOGAMI_CONFIG" \
        PATH="$ROOT_DIR/tools/ryogami/bin:$PATH" \
        "$ROOT_DIR/tools/ryogami/bin/ryogami" daemon >/dev/null 2>&1 &
    local pid=$!
    for _ in {1..40}; do
        if is_daemon_running; then
            return 0
        fi
        if ! kill -0 "$pid" 2>/dev/null; then
            break
        fi
        sleep 0.05
    done
    return 1
}

cmd="${1:-ui}"

case "$cmd" in
    ui)
        if [[ ! -f "$ROOT_DIR/tools/ryogami/qml/Ryoku/Ryogami/libryogami-picker.so" ]]; then
            echo "wallpaper.sh: ryogami binaries are not built yet; run: $ROOT_DIR/tools/ryogami/build.sh" >&2
            exit 1
        fi
        # Reuse a picker that is already running (closed pickers stay alive for
        # a while): toggle it instead of starting another copy.
        if pgrep -f "qs -p $ROOT_DIR/tools/ryogami\$" >/dev/null 2>&1 \
            && qs -p "$ROOT_DIR/tools/ryogami" ipc call ryogami toggle >/dev/null 2>&1; then
            exit 0
        fi
        start_daemon_bg || echo "wallpaper.sh: warning: ryogami daemon failed to start" >&2
        export QML2_IMPORT_PATH="$ROOT_DIR/tools/ryogami/qml${QML2_IMPORT_PATH:+:$QML2_IMPORT_PATH}"
        export RYOGAMI_START_VISIBLE="1"
        export ROOT_DIR="$ROOT_DIR"
        # A closed picker stays alive hidden (to open fast) but kept using the CPU (~2-7%) and ~0.6 GB: once it
        # has been closed for a minute, it ends (the next open starts it again, a second or two slower).
        setsid bash -c '
            pat="qs -p $1/tools/ryogami\$"; hidden=0; sleep 5
            while pgrep -f "$pat" >/dev/null; do
                if hyprctl layers -j 2>/dev/null | grep -q "\"ryogami-picker\""; then hidden=0; else hidden=$((hidden + 1)); fi
                if (( hidden >= 6 )); then pkill -f "$pat"; break; fi
                sleep 10
            done' _ "$ROOT_DIR" >/dev/null 2>&1 < /dev/null &
        exec qs -p "$ROOT_DIR/tools/ryogami"
        ;;
    daemon)
        sock="$(get_sock_path)"
        if is_daemon_running; then
            echo "ryogami daemon is already running on $sock"
            exit 0
        fi
        rm -f "$sock"
        if [[ "${2:-}" == "-d" || "${2:-}" == "--detach" ]]; then
            start_daemon_bg
            echo "ryogami daemon started on $sock"
            exit 0
        fi
        exec env XDG_CONFIG_HOME="$RYOGAMI_CONFIG" \
            PATH="$ROOT_DIR/tools/ryogami/bin:$PATH" \
            "$ROOT_DIR/tools/ryogami/bin/ryogami" daemon
        ;;
    random)
        # Find images or videos in wallpaper dir.
        # Note: Setting a wallpaper goes through apply-wallpaper.sh.
        # Must not be called during tests.
        mapfile -t files < <(find "$WALLPAPER_DIR" -type f \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" -o -iname "*.mp4" -o -iname "*.webm" -o -iname "*.gif" \) 2>/dev/null || true)
        if [[ ${#files[@]} -eq 0 ]]; then
            echo "wallpaper.sh: no wallpapers found in $WALLPAPER_DIR" >&2
            echo "Add images or videos to $WALLPAPER_DIR (or change the folder in Settings > Wallpaper)." >&2
            exit 1
        fi
        chosen="${files[RANDOM % ${#files[@]}]}"
        exec "$ROOT_DIR/scripts/apply-wallpaper.sh" "$chosen"
        ;;
    -h|--help)
        echo "Usage: $(basename "$0") [ui|daemon|random]"
        echo "  ui     Open the wallpaper picker UI (starts daemon if needed)"
        echo "  daemon Start the ryogami wallpaper daemon (pass -d/--detach to fork)"
        echo "  random Pick a random wallpaper and apply it via apply-wallpaper.sh"
        exit 0
        ;;
    *)
        echo "wallpaper.sh: unknown command: $cmd" >&2
        echo "Usage: $(basename "$0") [ui|daemon|random]" >&2
        exit 1
        ;;
esac
