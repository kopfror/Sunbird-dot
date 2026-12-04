#!/usr/bin/env bash
# Sets up Blue Line's voice (no sudo): Mistral's Voxtral-4B-TTS, run in int4 on an NVIDIA card
# (about 3.8 GB of graphics memory while it is loaded). Into ${XDG_DATA_HOME:-~/.local/share}/sunbird/voxtral/:
#   venv/            PyTorch, torchao and friends (~5 GB download, from pip)
#   voxtral-int4/    the model code of github.com/TheMHD1/voxtral-int4 (pinned), not part of Sunbird
#   model/           mistralai/Voxtral-4B-TTS-2603 from Hugging Face (~8 GB)
# The model's licence is CC BY-NC 4.0: for personal use, not for selling or business use.
# Usage: blueline-voice-setup.sh [--check]
set -euo pipefail

VOX="${XDG_DATA_HOME:-$HOME/.local/share}/sunbird/voxtral"
VENV="$VOX/venv"
REPO="$VOX/voxtral-int4"
MODEL="$VOX/model"
PIN="93d3e21bb7c5ccd812600adf9c7bbd8bb69c2ad5"

if [[ "${1:-}" == "--check" ]]; then
    if [[ -x "$VENV/bin/python" && -s "$MODEL/consolidated.safetensors" && -d "$REPO/src" ]]; then
        echo "The voice is set up."; exit 0
    fi
    echo "The voice is not set up yet."; exit 1
fi

if ! command -v nvidia-smi >/dev/null 2>&1; then
    echo "Voxtral needs an NVIDIA graphics card (with its driver)." >&2
    exit 1
fi
missing=()
command -v python3 >/dev/null || missing+=(python)
command -v git >/dev/null || missing+=(git)
if ((${#missing[@]})); then
    echo "Install these first:  sudo pacman -S ${missing[*]}" >&2
    exit 1
fi
free_gb=$(df -BG --output=avail "$HOME" | tail -1 | tr -dc 0-9)
if ((free_gb < 20)); then
    echo "Needs about 15 GB of free disk space (you have ${free_gb} GB)." >&2
    exit 1
fi

mkdir -p "$VOX"
if [[ ! -x "$VENV/bin/python" ]]; then
    echo "==> Making the voice environment ($VENV)"
    python3 -m venv "$VENV"
fi
echo "==> Installing PyTorch and the rest (~5 GB, takes a while)"
"$VENV/bin/pip" install --quiet --upgrade pip
"$VENV/bin/pip" install --quiet --upgrade torch torchao hqq safetensors soundfile numpy scipy tiktoken huggingface_hub

if [[ ! -d "$REPO/.git" ]]; then
    echo "==> Getting the Voxtral int4 model code"
    git clone --quiet https://github.com/TheMHD1/voxtral-int4.git "$REPO"
fi
git -C "$REPO" fetch --quiet origin
git -C "$REPO" checkout --quiet "$PIN"

if [[ -s "$MODEL/consolidated.safetensors" ]]; then
    echo "==> Voxtral model already here"
else
    echo "==> Downloading Voxtral-4B-TTS (~8 GB)"
    "$VENV/bin/python" - "$MODEL" <<'PY'
import sys
from huggingface_hub import snapshot_download
snapshot_download("mistralai/Voxtral-4B-TTS-2603", local_dir=sys.argv[1])
PY
fi

echo "==> The voice is ready. Turn on 'Speak answers' in Settings > Blue Line > On the screen."
