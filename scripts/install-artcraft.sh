#!/usr/bin/env bash
# Install ArtCraft's office apps (WordCraft = Word, GridCraft = Excel, PDFCraft = PDF,
# DeckCraft = PowerPoint) and the ArtCraft Launcher from ArtCraft's signed
# Arch repository (https://getartcraft.com/linux). Part of the Sunbird setup.
# Asks for your password (sudo). Safe to run more than once.
set -euo pipefail

FPR=2B76741B414AAD6CD33E631213A005C0B9D7C3ED
APPS=(ai.storyteller.artcraft-launcher ai.storyteller.wordcraft ai.storyteller.gridcraft ai.storyteller.deckcraft ai.storyteller.pdfcraft)

if ! grep -Fxq 'Include = /etc/pacman.d/artcraft.conf' /etc/pacman.conf; then
    echo ":: Adding the ArtCraft repository (signing key $FPR)"
    tmp="$(mktemp)"
    curl -fsSL https://getartcraft.com/keys/artcraft.asc -o "$tmp"
    # Refuse a key whose fingerprint is not the published one.
    gpg --show-keys --with-colons "$tmp" | grep -q "^fpr:::::::::$FPR:" \
        || { echo "ArtCraft key fingerprint does not match $FPR - stopping." >&2; exit 1; }
    sudo pacman-key --init
    sudo pacman-key --add "$tmp"
    sudo pacman-key --lsign-key "$FPR"
    rm -f "$tmp"
    sudo curl -fsSL https://getartcraft.com/arch/artcraft.conf -o /etc/pacman.d/artcraft.conf
    echo 'Include = /etc/pacman.d/artcraft.conf' | sudo tee -a /etc/pacman.conf >/dev/null
fi

echo ":: Installing ${APPS[*]}"
# -Syu, not -Sy: Arch does not support partial upgrades.
sudo pacman -Syu --needed ${ARTCRAFT_NOCONFIRM:+--noconfirm} "${APPS[@]}"
