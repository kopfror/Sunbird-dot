#!/usr/bin/env bash
# ArtCraft office apps (WordCraft, DeckCraft, GridCraft, PDFCraft) pick X11
# (XWayland) when both X11 and Wayland are there, and XWayland windows look
# blurry at a fractional screen scale (e.g. 125 %). Give each one a menu entry
# in ~/.local/share/applications that starts it without DISPLAY, so it opens
# as a sharp native Wayland window. Safe to run again (refreshes the copies).
set -eu
# --system (as root): /usr/local/share/applications, which wins over
# /usr/share for every user and is never touched by package updates.
dst="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
[[ "${1:-}" == --system ]] && dst=/usr/local/share/applications
mkdir -p "$dst"
for app in wordcraft deckcraft gridcraft pdfcraft; do
    src="/usr/share/applications/ai.storyteller.$app.desktop"
    [[ -f $src ]] || continue
    # every Exec line (main entry and actions), whatever its path/arguments
    sed -E 's|^Exec=(env -u DISPLAY )?|Exec=env -u DISPLAY |' "$src" > "$dst/ai.storyteller.$app.desktop"
    echo "sharp (Wayland): $app"
done
command -v update-desktop-database >/dev/null && update-desktop-database "$dst" 2>/dev/null || true
