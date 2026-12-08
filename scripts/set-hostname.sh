#!/usr/bin/env bash
# Settings > About > Computer name: rename this computer (network and Bluetooth). hostnamectl asks for the password
# through the desktop's password window (polkit). Prints the new name, or an error line.
name="${1:-}"
if [[ ! "$name" =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$ ]]; then
    echo "error: letters, numbers and - only (up to 63, not starting or ending with -)"; exit 1
fi
hostnamectl set-hostname "$name" 2>/dev/null || { echo "error: not renamed (password not given?)"; exit 1; }
command -v bluetoothctl >/dev/null && bluetoothctl system-alias "$name" >/dev/null 2>&1
hostnamectl hostname
