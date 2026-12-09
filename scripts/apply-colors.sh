#!/usr/bin/env bash
# Regenerate Sunbird's colours from the wallpaper currently shown, in dark or light.
#   apply-colors.sh dark|light
set -euo pipefail
mode="${1:-dark}"
[[ "$mode" == dark || "$mode" == light ]] || { echo "usage: apply-colors.sh dark|light" >&2; exit 2; }
repo="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
cfg() { python3 -c "import json,os,sys;d=json.load(open(os.path.expanduser('~/.config/sunbird/config.json')));print((d.get('appearance') or {}).get(sys.argv[1]) or '')" "$1" 2>/dev/null; }
accent="$(cfg accent)"
palette="$(cfg palette)"
if [[ -n "$palette" && "$palette" != wallpaper ]]; then
    # A named colour theme wins over the wallpaper and the accent.
    exec python3 "$repo/scripts/palette.py" apply "$palette"
fi
if [[ "$accent" =~ ^#[0-9a-fA-F]{6}$ ]]; then
    # A chosen accent colour wins over the wallpaper.
    matugen color hex "$accent" -c "$repo/matugen/config.toml" -m "$mode" -t scheme-tonal-spot -q
else
    img="$(awww query 2>/dev/null | sed -n 's/.*currently displaying: image: //p' | head -1)"
    [[ -n "$img" && -f "$img" ]] || { echo "apply-colors: no wallpaper image found (awww query)" >&2; exit 1; }
    matugen image "$img" -c "$repo/matugen/config.toml" -m "$mode" -t scheme-tonal-spot --prefer saturation -q
fi
python3 "$repo/scripts/kitty-theme.py" >/dev/null 2>&1 || true

# Tell apps that follow the system (browsers, GTK/libadwaita, Electron) via the
# desktop portal's color-scheme setting, and GTK3 apps via the theme name.
if command -v gsettings >/dev/null 2>&1; then
    if [[ "$mode" == dark ]]; then
        gsettings set org.gnome.desktop.interface color-scheme prefer-dark
        gsettings set org.gnome.desktop.interface gtk-theme Adwaita-dark
    else
        gsettings set org.gnome.desktop.interface color-scheme prefer-light
        gsettings set org.gnome.desktop.interface gtk-theme Adwaita
    fi
fi
# Qt apps (qt6ct, QT_QPA_PLATFORMTHEME=qt6ct) and KDE apps (kdeglobals).
# Icon theme from Settings > Appearance; use its -Dark / -Light variant when it has one.
base="$(cfg iconTheme)"; base="${base:-Papirus}"
if [[ "$mode" == dark ]]; then scheme=BreezeDark; v=Dark; else scheme=BreezeLight; v=Light; fi
icons="$base"
for d in /usr/share/icons "$HOME/.local/share/icons"; do [[ -d "$d/$base-$v" ]] && icons="$base-$v"; done
colors="/usr/share/color-schemes/$scheme.colors"
qtconf="$HOME/.config/qt6ct/qt6ct.conf"
if [[ -f "$qtconf" && -f "$colors" ]]; then
    sed -i "s|^color_scheme_path=.*|color_scheme_path=$colors|; s|^icon_theme=.*|icon_theme=$icons|" "$qtconf"
fi
if [[ -f "$colors" ]]; then
    # kdeglobals = the scheme's colour sections + which scheme/icons are active.
    # Sunbird owns this file (it did not exist before Sunbird wrote it).
    kg="$HOME/.config/kdeglobals"
    { printf '[General]\nColorScheme=%s\n\n[Icons]\nTheme=%s\n\n' "$scheme" "$icons"
      grep -v '^\[General\]' "$colors" | awk '/^\[/{keep = ($0 ~ /^\[Colors:|^\[WM\]|^\[ColorEffects:/)} keep'
    } > "$kg.tmp" && mv "$kg.tmp" "$kg"
fi
echo "ok"
