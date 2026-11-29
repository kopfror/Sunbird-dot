#!/usr/bin/env bash
# Build the Sunbird ISO.
#
#   iso/build.sh          -> iso/out/sunbird-YYYY.MM.DD-x86_64.iso
#
# 1. packs this repository as the sunbird-shell package
# 2. builds the AUR packages Sunbird uses (ttf-rubik-vf, mpvpaper, brave-bin)
# 3. puts them in a small repo inside the ISO (/opt/sunbird-repo)
# 4. runs mkarchiso on iso/profile (needs sudo; uses about 10 GB in iso/work)
set -euo pipefail

here="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
repo="$(dirname "$here")"
profile="$here/profile"
pkgs="$here/pkgs"                       # build area (not in git)
localrepo="$profile/airootfs/opt/sunbird-repo"
AUR=(ttf-rubik-vf mpvpaper brave-bin)

command -v mkarchiso >/dev/null || { echo "Install archiso first: sudo pacman -S archiso" >&2; exit 1; }
((EUID != 0)) || { echo "Run as your user (makepkg refuses root); it uses sudo for mkarchiso." >&2; exit 1; }

rm -rf "$pkgs" "$localrepo"
mkdir -p "$pkgs" "$localrepo"

echo ":: 1/4 sunbird-shell (from $(git -C "$repo" rev-parse --short HEAD))"
cp -r "$repo/packaging/sunbird-shell" "$pkgs/sunbird-shell"
# Committed files only; leave out development-only bits.
git -C "$repo" archive --format=tar --prefix=sunbird/ HEAD \
    | tar -x -C "$pkgs/sunbird-shell"
rm -rf "$pkgs/sunbird-shell/sunbird/"{iso,packaging,docs/tasks,scripts/agent.sh}
# Build ryogami binaries from pinned Ryoku source into the packaged tree.
"$repo/tools/ryogami/build.sh" --dest "$pkgs/sunbird-shell/sunbird/tools/ryogami"
tar -czf "$pkgs/sunbird-shell/sunbird-src.tar.gz" -C "$pkgs/sunbird-shell" sunbird
rm -rf "$pkgs/sunbird-shell/sunbird"
(cd "$pkgs/sunbird-shell" && makepkg -f --noconfirm)
cp "$pkgs"/sunbird-shell/*.pkg.tar.zst "$localrepo/"

echo ":: 2/4 AUR packages: ${AUR[*]}"
for p in "${AUR[@]}"; do
    git clone -q --depth 1 "https://aur.archlinux.org/$p.git" "$pkgs/$p"
    (cd "$pkgs/$p" && makepkg -s -f --noconfirm --needed)
    cp "$pkgs/$p"/*.pkg.tar.zst "$localrepo/"
done
rm -f "$localrepo"/*-debug-*.pkg.tar.zst

echo ":: 3/4 Local repo"
repo-add -q "$localrepo/sunbird.db.tar.gz" "$localrepo"/*.pkg.tar*
ls -1 "$localrepo"

echo ":: 4/4 mkarchiso (sudo)"
sudo rm -rf "$here/work"
sudo mkarchiso -v -w "$here/work" -o "$here/out" "$profile"
sudo rm -rf "$here/work"
ls -lh "$here/out"
