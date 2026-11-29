import QtQuick
import Quickshell
import qs.config

// Settings > Wallpaper > Change automatically: every interval, a random
// picture from the wallpaper folder (not the current one).
Scope {
    Timer {
        running: Config.wallpaper.auto
        repeat: true
        interval: Math.max(1, Config.wallpaper.intervalMin) * 60 * 1000
        onTriggered: Quickshell.execDetached(["sh", "-c",
            'dir="$1"; dir="${dir/#\\~/$HOME}"; cur="$(cat "$HOME/.local/state/sunbird/wallpaper" 2>/dev/null)"; '
            + 'f="$(find "$dir" -maxdepth 1 -type f \\( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" \\) ! -path "$cur" | shuf -n 1)"; '
            + '[ -n "$f" ] && "$HOME/.config/quickshell/sunbird/scripts/apply-wallpaper.sh" "$f"',
            "rotate", Config.wallpaper.folder])
    }
}
