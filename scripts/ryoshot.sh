#!/usr/bin/env bash
# Sunbird ryoshot launcher.
# Freezes the screen with grim, then opens the quickshell ryoshot overlay.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
RYOSHOT_DIR="$ROOT_DIR/tools/ryoshot"

# Check dependencies
if ! command -v grim >/dev/null 2>&1; then
    command -v notify-send >/dev/null 2>&1 && notify-send -a Screenshot "Error" "grim is required but not installed"
    echo "ryoshot: grim is required but not installed" >&2
    exit 1
fi

# A screen recording is running: this key press stops it (wf-recorder saves
# the file on SIGINT and ryoshot's recorder shell reports where).
if pgrep -x wf-recorder >/dev/null 2>&1; then
    pkill -INT -x wf-recorder
    exit 0
fi

# If opening an existing image file directly into beautify/editor
if [[ -n "${1:-}" && -f "$1" ]]; then
    export RYOSHOT_OPEN="$(realpath "$1")"
    shift
    exec qs -p "$RYOSHOT_DIR" "$@"
fi

# Parse any CLI options
while [[ $# -gt 0 ]]; do
    case "$1" in
        --monitor|-m)
            export RYOSHOT_MODE="monitor"
            shift
            ;;
        --action|-a)
            export RYOSHOT_ACTION="${2:-}"
            shift 2
            ;;
        --audio)
            export RYOSHOT_AUDIO="1"
            shift
            ;;
        *)
            break
            ;;
    esac
done

# Freeze the screen before opening the overlay
TMP_DIR="${XDG_RUNTIME_DIR:-/tmp}/ryoshot"
mkdir -p "$TMP_DIR"
# Clean up any freeze images older than 5 minutes
find "$TMP_DIR" -name "freeze-*.png" -mmin +5 -delete 2>/dev/null || true

FREEZE_IMG="$TMP_DIR/freeze-$(date +%s%N).png"
if ! grim -l 0 "$FREEZE_IMG" 2>/dev/null; then
    # Fallback without freeze if grim failed (e.g. screencopy will capture)
    rm -f "$FREEZE_IMG"
else
    export RYOSHOT_IMAGE="$FREEZE_IMG"
fi

exec qs -p "$RYOSHOT_DIR" "$@"
