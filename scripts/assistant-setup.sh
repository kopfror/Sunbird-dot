#!/usr/bin/env bash
# Sets up the AI assistant's local engine (Ollama) for this computer.
#
#   assistant-setup.sh package   prints the Ollama package that fits the graphics card
#                                (ollama-cuda for NVIDIA, ollama-vulkan for AMD/Intel, ollama)
#   assistant-setup.sh model     prints the model that fits this computer
#   assistant-setup.sh enable    turns the assistant on in config.json with that model
#   assistant-setup.sh calibrate MODEL  biggest context that fits the graphics card
#   assistant-setup.sh pull      downloads the chosen model if it is missing (waits for
#                                Ollama and the internet; desktop notifications). Used at
#                                the first login and by install.sh. Safe to run again.
#
# Needs no root except for installing the package (done by the caller).
set -uo pipefail

config="${XDG_CONFIG_HOME:-$HOME/.config}/sunbird/config.json"

gpus() { lspci 2>/dev/null | grep -Ei 'vga compatible|3d controller|display controller' || true; }

package() {
    local g; g="$(gpus)"
    if grep -qi nvidia <<<"$g" && { grep -q '^nvidia ' /proc/modules || pacman -Q nvidia-open nvidia nvidia-dkms nvidia-open-dkms &>/dev/null; }; then
        echo ollama-cuda
    elif grep -Eqi 'amd|ati |radeon|intel' <<<"$g"; then
        echo ollama-vulkan
    else
        echo ollama
    fi
}

model() {
    # gemma4: reads pictures, uses tools, good Arabic. e4b (~6.6 GB) needs a real graphics
    # card or plenty of memory; e2b is the light one.
    local mem_gb g
    mem_gb=$(( $(awk '/MemTotal/ {print $2}' /proc/meminfo) / 1024 / 1024 ))
    g="$(gpus)"
    if grep -Eqi 'nvidia|radeon|amd' <<<"$g" && ((mem_gb >= 12)); then
        echo gemma4:e4b
    else
        echo gemma4:e2b
    fi
}

enable() {
    local m; m="$(model)"
    mkdir -p "$(dirname "$config")"
    [[ -s "$config" ]] || echo '{}' >"$config"
    local tmp; tmp="$(mktemp "$config.XXXX")"
    if jq --arg m "$m" '.assistant = ((.assistant // {}) + {enabled: true, provider: "ollama", ollamaModel: $m})' \
        "$config" >"$tmp"; then
        mv "$tmp" "$config"
        echo "assistant enabled with $m"
    else
        rm -f "$tmp"
        return 1
    fi
}

notify() { command -v notify-send >/dev/null && notify-send -a "Blue Line" "$@" 2>/dev/null || true; }

# Biggest context that keeps the model fully on the graphics card, 300 MB spare (5.7 GB of 6).
calibrate() {
    python3 "$(dirname "$(readlink -f "$0")")/assistant.py" calibrate "$1" 300 || true
}

pull() {
    command -v ollama >/dev/null || { echo "ollama is not installed"; return 0; }
    [[ -r "$config" ]] || return 0
    [[ "$(jq -r '.assistant.enabled // false' "$config")" == true ]] || return 0
    [[ "$(jq -r '.assistant.provider // "ollama"' "$config")" == ollama ]] || return 0
    local m; m="$(jq -r '.assistant.ollamaModel // empty' "$config")"
    [[ -n "$m" ]] || m="$(model)"
    local i
    for ((i = 0; i < 30; i++)); do                       # Ollama starting up
        curl -fs --max-time 2 http://localhost:11434/api/version >/dev/null && break
        sleep 2
    done
    if ollama list 2>/dev/null | awk 'NR>1 {print $1}' | grep -qx -- "$m"; then
        echo "model $m already there"
        [[ "$(jq -r '.assistant.contextSize // empty' "$config")" == "" ]] && calibrate "$m"
        return 0
    fi
    for ((i = 0; i < 60; i++)); do                       # internet (up to 5 minutes)
        curl -fsI --max-time 5 https://ollama.com >/dev/null && break
        sleep 5
    done
    notify "Downloading the assistant's model" "$m (several GB) is downloading in the background. The assistant (Super+Shift+A) works when it is done."
    if ollama pull "$m"; then
        calibrate "$m"
        notify "Blue Line is ready" "Press Super+Shift+A to ask anything, in Arabic or English."
    else
        notify "Model download did not finish" "It will try again at the next login. Or run: ollama pull $m"
        return 1
    fi
}

case "${1:-}" in
    package) package ;;
    model) model ;;
    enable) enable ;;
    pull) pull ;;
    calibrate) calibrate "${2:?model}" ;;
    *) echo "usage: $0 package|model|enable|pull|calibrate MODEL" >&2; exit 2 ;;
esac
