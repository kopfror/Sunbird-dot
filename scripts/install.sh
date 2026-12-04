#!/usr/bin/env bash
# Sunbird installer for Arch Linux. Safe to run more than once.
#
#   scripts/install.sh            ask before each big step
#   scripts/install.sh --yes      do everything without asking
#   scripts/install.sh --dry-run  only print what would happen
#   scripts/install.sh --first-login
#                                 used by the Sunbird ISO during install (or as
#                                 a fallback at first login): packages and
#                                 system files are already there; runs only the
#                                 quick per-user steps (links, look, defaults).
#                                 Slow extras (Hatter icons, hyprglass) run in
#                                 the background at first login.
#
# Steps:
#   1. packages Sunbird needs (pacman) + a few from the AUR (installs yay if
#      there is no AUR helper)
#   2. everyday apps (Nautilus, text editor, images, video, archives)
#   3. ArtCraft office apps (scripts/install-artcraft.sh)
#   4. links: ~/.config/quickshell/sunbird -> this repo, default config files
#   5. Hyprland config (hyprland.lua from hypr/snapshot, old one backed up;
#      NVIDIA lines removed when there is no NVIDIA GPU)
#   6. look: GTK dark + icons + fonts, Nautilus extras, file-manager icons
#      (Hatter), default apps
#   7. services: clipboard wipe at logout, short shutdown timeout, SDDM
#   8. optional: hyprglass (glass effect plugin), SDDM login theme (qylock)
set -euo pipefail

repo="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
state_home="${XDG_STATE_HOME:-$HOME/.local/state}"
data_home="${XDG_DATA_HOME:-$HOME/.local/share}"

YES=0; DRY=0; FIRST=0
for a in "$@"; do
    case "$a" in
        --yes|-y) YES=1 ;;
        --dry-run|-n) DRY=1 ;;
        --first-login) FIRST=1 ;;
        -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
        *) echo "unknown option: $a" >&2; exit 2 ;;
    esac
done

# --- packages -----------------------------------------------------------------
CORE=(
    hyprland hyprlock hypridle hyprsunset hyprpolkitagent uwsm
    xdg-desktop-portal-hyprland xdg-desktop-portal-gtk xdg-utils
    quickshell qt6-5compat qt6-wayland qt6-imageformats qt6-multimedia qt6-multimedia-ffmpeg qt6ct qt5-wayland
    matugen awww cliphist wl-clipboard grim slurp wf-recorder
    tesseract tesseract-data-eng tesseract-data-ara imagemagick ffmpeg
    pipewire pipewire-pulse pipewire-alsa pipewire-jack wireplumber gst-plugin-pipewire
    networkmanager bluez bluez-utils upower power-profiles-daemon
    brightnessctl ddcutil playerctl libnotify inotify-tools jq curl git python python-gobject zenity inetutils
    sddm kitty nano udiskie gtk-update-icon-cache
    papirus-icon-theme breeze
    ttf-material-symbols-variable ttf-jetbrains-mono-nerd noto-fonts noto-fonts-emoji   # English + Arabic (noto-fonts); other scripts (CJK...) come later with a language picker
    ttf-dejavu ttf-liberation
    base-devel cmake meson ninja cpio go qt6-shadertools vulkan-headers wayland-protocols   # hyprpm / hyprglass / ryogami build deps
)
APPS=(nautilus nautilus-python gnome-text-editor loupe file-roller 7zip unrar clapper gst-libav mpv)   # gst-libav: Clapper's AAC/H.264/H.265 decoders (via FFmpeg)
AUR=(ttf-rubik-vf mpvpaper brave-bin)

# --- helpers --------------------------------------------------------------------
say()  { printf '\e[1;34m::\e[0m %s\n' "$*"; }
info() { printf '   %s\n' "$*"; }
run()  { if ((DRY)); then printf '   [dry-run] %s\n' "$*"; else "$@"; fi; }
ask()  { # ask "question" -> 0 for yes
    ((YES)) && return 0
    local r; read -r -p "   $1 [Y/n] " r
    [[ -z "$r" || "$r" =~ ^[Yy] ]]
}
link() { # link <target> <link-path>
    local target="$1" path="$2"
    if [[ -L "$path" && "$(readlink -f "$path")" == "$(readlink -f "$target")" ]]; then
        info "ok      $path"; return
    fi
    if [[ -e "$path" || -L "$path" ]]; then
        info "skip    $path (already exists; move it away to link it)"; return
    fi
    run mkdir -p "$(dirname "$path")"
    run ln -s "$target" "$path"
    info "linked  $path"
}

[[ -f /etc/arch-release ]] || { echo "Sunbird's installer is for Arch Linux." >&2; exit 1; }
((EUID != 0)) || { echo "Run as your normal user (it uses sudo when needed)." >&2; exit 1; }

echo
say "Sunbird installer (from $repo)"
((DRY)) && info "dry run: nothing will be changed"

# 1. core packages
if ((FIRST)); then say "1-2/8 Packages: already installed by the Sunbird ISO"; else
say "1/8 Packages Sunbird needs (${#CORE[@]})"
if ask "Install them with pacman (also updates the system: -Syu)?"; then
    run sudo pacman -Syu --needed "${CORE[@]}"
fi

aur_helper="$(command -v yay || command -v paru || true)"
if [[ -z "$aur_helper" ]] && ask "No AUR helper found. Install yay (needed for ${AUR[*]})?"; then
    tmp="$(mktemp -d)"
    run env GIT_TERMINAL_PROMPT=0 timeout --kill-after=15 120 \
        git -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=30 \
        clone --depth 1 https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin"
    ((DRY)) || (cd "$tmp/yay-bin" && makepkg -si --noconfirm)
    aur_helper="$(command -v yay || true)"
fi
if [[ -n "$aur_helper" ]] && ask "Install from the AUR: ${AUR[*]}?"; then
    run "$aur_helper" -S --needed "${AUR[@]}"
fi

# 2. everyday apps
say "2/8 Everyday apps: ${APPS[*]}"
ask "Install them?" && run sudo pacman -S --needed "${APPS[@]}"
fi

# 3. ArtCraft
say "3/8 Office apps (ArtCraft: WordCraft, GridCraft, DeckCraft, PDFCraft)"
if ((FIRST)); then info "ok      installed by the Sunbird ISO"
else ask "Add the ArtCraft repository and install them?" && run "$repo/scripts/install-artcraft.sh"; fi
run "$repo/scripts/craft-wayland.sh"      # sharp text: open them as native Wayland windows

# 4. links and default config
say "4/8 Linking Sunbird"
run mkdir -p "$config_home/sunbird" "$state_home/sunbird"
link "$repo" "$config_home/quickshell/sunbird"
link "$repo/hypr/hypridle.conf" "$config_home/hypr/hypridle.conf"
link "$repo/hypr/hyprlock.conf" "$config_home/hypr/hyprlock.conf"
link "$repo/extras/kitty/sunbird-glass.conf" "$config_home/kitty/sunbird-glass.conf"
kitty_conf="$config_home/kitty/kitty.conf"
if [[ -f "$kitty_conf" ]] && grep -qE '^[[:space:]]*(glob)?include[[:space:]]+.*sunbird-glass\.conf' "$kitty_conf"; then
    info "ok      $kitty_conf already includes sunbird-glass.conf"
elif ((DRY)); then
    info "[dry-run] add 'include sunbird-glass.conf' to $kitty_conf"
else
    mkdir -p "$config_home/kitty"
    if [[ -f "$kitty_conf" ]] && grep -qE '^[[:space:]]*(glob)?include[[:space:]]+user\.conf([[:space:]]|$)' "$kitty_conf"; then
        # Insert before user.conf so the user's personal overrides still win.
        python3 - "$kitty_conf" <<'PY'
import re, sys
p = sys.argv[1]
text = open(p, encoding="utf-8").read()
block = "# Sunbird: translucent background for blur / hyprglass liquid glass\ninclude sunbird-glass.conf\n\n"
new = re.sub(r'(?m)^([ \t]*(?:glob)?include[ \t]+user\.conf(?:[ \t]|$))', block + r'\1', text, count=1)
open(p, "w", encoding="utf-8").write(new)
PY
        info "updated $kitty_conf (added sunbird-glass.conf before user.conf)"
    else
        {
            [[ -s "$kitty_conf" ]] && printf '\n'
            printf '# Sunbird: translucent background for blur / hyprglass liquid glass\n'
            printf 'include sunbird-glass.conf\n'
        } >> "$kitty_conf"
        info "updated $kitty_conf (added sunbird-glass.conf)"
    fi
fi
for f in "$repo"/hypr/snapshot/sunbird-config/*; do
    dst="$config_home/sunbird/$(basename "$f")"
    if [[ -e "$dst" ]]; then info "keep    $dst"; continue; fi
    run cp "$f" "$dst"
    info "added   $dst"
done
[[ -w "$repo/scripts" ]] && run chmod +x "$repo"/scripts/*.sh "$repo"/scripts/*.py
if ((!FIRST)) && [[ ! -x "$repo/tools/ryogami/bin/ryogami" || ! -f "$repo/tools/ryogami/qml/Ryoku/Ryogami/libryogami-picker.so" ]]; then
    say "Building wallpaper picker (ryogami) from pinned Ryoku source"
    run "$repo/tools/ryogami/build.sh" || info "ryogami build failed — run tools/ryogami/build.sh manually later"
fi

# 5. Hyprland config
say "5/8 Hyprland config"
hl="$config_home/hypr/hyprland.lua"
if ((FIRST)); then
    info "ok      set up by the Sunbird ISO"
elif [[ -f "$hl" ]] && grep -q "quickshell/sunbird/hypr/sunbird.lua" "$hl"; then
    info "ok      $hl already loads Sunbird"
elif ask "Install Sunbird's hyprland.lua (your current one is backed up)?"; then
    if [[ -e "$hl" ]]; then
        bak="$hl.bak-$(date +%Y%m%d-%H%M%S)"; run cp "$hl" "$bak"; info "backup  $bak"
    fi
    run mkdir -p "$config_home/hypr"
    run cp "$repo/hypr/snapshot/hyprland.lua" "$hl"
    if ! lspci 2>/dev/null | grep -qi nvidia; then
        run sed -i '/LIBVA_DRIVER_NAME", "nvidia"/d; /__GLX_VENDOR_LIBRARY_NAME", "nvidia"/d; /NVD_BACKEND", "direct"/d' "$hl"
        info "no NVIDIA GPU: removed the NVIDIA lines"
    fi
fi

# 6. look
say "6/8 Look: GTK dark, icons, fonts, Nautilus, default apps"
run gsettings set org.gnome.desktop.interface color-scheme prefer-dark
run gsettings set org.gnome.desktop.interface icon-theme Papirus-Dark
run gsettings set org.gnome.desktop.interface font-name "Rubik 11"
run gsettings set org.gtk.gtk4.Settings.FileChooser sort-directories-first true
run mkdir -p "$data_home/nautilus-python/extensions"
link "$repo/extras/nautilus/sunbird-actions.py" "$data_home/nautilus-python/extensions/sunbird-actions.py"
run mkdir -p "$data_home/applications"
link "$repo/extras/assistant/sunbird-assistant.desktop" "$data_home/applications/sunbird-assistant.desktop"   # AI assistant app (off until enabled in Settings)
if ((FIRST)); then
    info "Hatter icons: will download in the background at first login (using Papirus for now)"
elif [[ ! -d "$data_home/sunbird/Hatter" ]] && ask "Download the Hatter file-manager icons (about 430 MB, GPL-3)?"; then
    run mkdir -p "$data_home/sunbird"
    if ! run env GIT_TERMINAL_PROMPT=0 timeout --kill-after=15 600 \
        git -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=60 \
        clone --depth 1 https://github.com/Mibea/Hatter.git "$data_home/sunbird/Hatter"; then
        ((DRY)) || rm -rf "$data_home/sunbird/Hatter"
        info "Hatter icons could not be downloaded (no internet or timed out?); Papirus icons are used"
    fi
fi
run python3 "$repo/scripts/folder-color.py" --hex '#62a0ea' || true
mime() { local app="$1"; shift; for m in "$@"; do run xdg-mime default "$app" "$m"; done; }
mime org.gnome.Nautilus.desktop inode/directory
mime org.gnome.TextEditor.desktop text/plain text/markdown text/x-python text/x-shellscript application/json application/x-yaml text/x-log
mime org.gnome.Loupe.desktop image/png image/jpeg image/webp image/gif image/bmp image/svg+xml image/avif
mime com.github.rafostar.Clapper.desktop video/mp4 video/x-matroska video/webm video/quicktime video/x-msvideo
mime mpv.desktop audio/mpeg audio/flac audio/ogg audio/x-wav
mime org.gnome.FileRoller.desktop application/zip application/x-tar application/gzip application/x-7z-compressed application/vnd.rar
[[ -f /usr/share/applications/ai.storyteller.pdfcraft.desktop ]] && mime ai.storyteller.pdfcraft.desktop application/pdf
[[ -f /usr/share/applications/ai.storyteller.wordcraft.desktop ]] && mime ai.storyteller.wordcraft.desktop \
    application/vnd.openxmlformats-officedocument.wordprocessingml.document application/msword application/vnd.oasis.opendocument.text
[[ -f /usr/share/applications/ai.storyteller.gridcraft.desktop ]] && mime ai.storyteller.gridcraft.desktop \
    application/vnd.openxmlformats-officedocument.spreadsheetml.sheet application/vnd.ms-excel text/csv application/vnd.oasis.opendocument.spreadsheet
[[ -f /usr/share/applications/ai.storyteller.deckcraft.desktop ]] && mime ai.storyteller.deckcraft.desktop \
    application/vnd.openxmlformats-officedocument.presentationml.presentation application/vnd.ms-powerpoint application/vnd.oasis.opendocument.presentation
if [[ -f /usr/share/applications/brave-browser.desktop ]]; then
    mime brave-browser.desktop x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml
    run xdg-settings set default-web-browser brave-browser.desktop || true
fi

# 7. services
say "7/8 Services"
run mkdir -p "$config_home/systemd/user"
link "$repo/hypr/snapshot/sunbird-clipboard-wipe.service" "$config_home/systemd/user/sunbird-clipboard-wipe.service"
run systemctl --user daemon-reload || true      # (no user session while the ISO installs)
run systemctl --user enable sunbird-clipboard-wipe.service || true
link "$repo/extras/assistant/sunbird-assistant-watch.service" "$config_home/systemd/user/sunbird-assistant-watch.service"
run systemctl --user enable sunbird-assistant-watch.service || true   # offers help when an app crashes (only if the assistant is on)
if ((FIRST)); then
    info "system services: set up by the Sunbird ISO"
elif ask "Shorter shutdown wait for stuck apps (10 s, needs sudo)?"; then
    run sudo mkdir -p /etc/systemd/user.conf.d
    run sudo cp "$repo/hypr/snapshot/10-sunbird-stop-timeout.conf" /etc/systemd/user.conf.d/
fi
if ((!FIRST)) && [[ ! -e /usr/lib/udev/rules.d/90-sunbird-battery.rules && ! -e /etc/udev/rules.d/90-sunbird-battery.rules ]] \
   && ls /sys/class/power_supply/BAT*/charge_{types,control_end_threshold} >/dev/null 2>&1 \
   && ask "Battery protection switch in Settings > Power without a password (needs sudo)?"; then
    run sudo install -Dm644 "$repo/extras/udev/90-sunbird-battery.rules" /etc/udev/rules.d/90-sunbird-battery.rules
    run sudo udevadm trigger --subsystem-match=power_supply || true
fi
if ((!FIRST)) && [[ ! -e /usr/lib/systemd/system/NetworkManager-wait-online.service.d/sunbird-online-any.conf \
                    && ! -e /etc/systemd/system/NetworkManager-wait-online.service.d/sunbird-online-any.conf ]] \
   && ask "Faster start-up: count the network as ready as soon as one connection works (needs sudo)?"; then
    run sudo install -Dm644 "$repo/extras/systemd/sunbird-online-any.conf" \
        /etc/systemd/system/NetworkManager-wait-online.service.d/sunbird-online-any.conf
    run sudo systemctl daemon-reload
fi
if ((!FIRST)); then
    run sudo systemctl enable NetworkManager bluetooth || true
    # NVIDIA: save the card's memory before sleep and bring it back after, or waking up can leave a black screen.
    # On by itself (no question) when there is an NVIDIA GPU and its driver ships the services.
    if lspci 2>/dev/null | grep -qi nvidia && [[ -e /usr/lib/systemd/system/nvidia-suspend.service ]]; then
        run sudo systemctl enable nvidia-suspend.service nvidia-resume.service nvidia-hibernate.service || true
        info "NVIDIA: sleep and wake services on"
    fi
    if ask "Use SDDM as the login screen?"; then
        run sudo systemctl enable sddm || true
        run sudo pacman -S --needed xorg-xrandr xdotool
        run sudo install -Dm755 "$repo/extras/sddm/sunbird-xsetup.sh" /usr/share/sunbird/sddm-xsetup.sh
        run sudo install -Dm644 "$repo/extras/sddm/20-sunbird-screens.conf" /etc/sddm.conf.d/20-sunbird-screens.conf
    fi
fi

# 8. optional extras
say "8/8 Extras"
if ((FIRST)); then
    info "glass effect (hyprglass): will build in the background at first login"
elif ask "Glass effect for windows (hyprglass; built now, rebuilt by itself after Hyprland updates)?"; then
    run "$repo/scripts/hyprglass.sh" build || info "build failed - it is retried at the next login"
fi
if ((FIRST)); then
    info "AI assistant: chosen in the Sunbird installer (model downloads at first login)"
else
    ai_pkg="$("$repo/scripts/assistant-setup.sh" package)"
    ai_model="$("$repo/scripts/assistant-setup.sh" model)"
    if command -v ollama >/dev/null; then
        info "ok      AI assistant engine (ollama) already installed"
        if ! cmp -s "$repo/extras/systemd/ollama.service" /etc/systemd/system/ollama.service \
           && ask "Let the computer start without waiting for the internet (the AI engine waits for it now; needs sudo)?"; then
            run sudo install -Dm644 "$repo/extras/systemd/ollama.service" /etc/systemd/system/ollama.service
            run sudo systemctl daemon-reload
        fi
    elif ask "AI assistant that runs on this computer (Super+Shift+A; installs $ai_pkg, then downloads $ai_model, several GB, in the background)?"; then
        run sudo pacman -S --needed "$ai_pkg"
        # Sunbird's copy: same service, but it never holds the boot waiting for the internet
        run sudo install -Dm644 "$repo/extras/systemd/ollama.service" /etc/systemd/system/ollama.service
        run sudo systemctl daemon-reload
        run sudo systemctl enable --now ollama.service
        run "$repo/scripts/assistant-setup.sh" enable
        if ((DRY)); then info "[dry-run] assistant-setup.sh pull (background)"
        else setsid -f "$repo/scripts/assistant-setup.sh" pull >/dev/null 2>&1; info "model $ai_model: downloading in the background (a notification says when it is ready)"; fi
    fi
fi
if ((FIRST)); then info "login screen: sunbird-dawn, set up by the Sunbird ISO"
elif ask "Login screen theme (qylock, pick one from a list)?"; then
    run bash "$repo/lockscreen/qylock-upstream/sddm.sh" || true
fi

echo
say "Done."
info "Log out and choose Hyprland (or reboot)."
info "Set a wallpaper with Super+W - the colours of the whole desktop follow it."
