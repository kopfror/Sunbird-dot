#!/usr/bin/env bash
# Sets up Blue Line's hearing (no sudo), into ${XDG_DATA_HOME:-~/.local/share}/sunbird/voice/:
#   - faster-whisper with Whisper large-v3-turbo: writes down what you say (Arabic, dialect included,
#     and English), on the graphics card when it has room, else the CPU (~1.6 GB)
#   - the CUDA libraries it needs on an NVIDIA card (~1 GB, from pip)
#   - Vosk with a small English model for the wake word "Blue Line" (~40 MB, CPU only)
# Usage: blueline-hearing-setup.sh [--no-gpu] [--check]
set -euo pipefail

VOICE_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/sunbird/voice"
VENV="$VOICE_DIR/venv"
GPU=1
CHECK=0
for a in "$@"; do
    case "$a" in
        --no-gpu) GPU=0 ;;
        --check)  CHECK=1 ;;
        *) echo "Unknown option: $a" >&2; exit 2 ;;
    esac
done
command -v nvidia-smi >/dev/null 2>&1 || GPU=0

if ((CHECK)); then
    ok=1
    [[ -x "$VENV/bin/python" ]] && "$VENV/bin/python" -c "import faster_whisper, vosk" 2>/dev/null || ok=0
    [[ -s "$VOICE_DIR/whisper/turbo/model.bin" ]] || ok=0
    [[ -d "$VOICE_DIR/vosk/vosk-model-small-en-us-0.15" ]] || ok=0
    ((ok)) && echo "Hearing is set up." || echo "Hearing is not set up yet."
    exit $((1 - ok))
fi

missing=()
command -v python3 >/dev/null || missing+=(python)
command -v pw-record >/dev/null || missing+=(pipewire)
command -v curl >/dev/null || missing+=(curl)
command -v unzip >/dev/null || missing+=(unzip)
if ((${#missing[@]})); then
    echo "Install these first:  sudo pacman -S ${missing[*]}" >&2
    exit 1
fi

mkdir -p "$VOICE_DIR/whisper" "$VOICE_DIR/vosk"
if [[ ! -x "$VENV/bin/python" ]]; then
    echo "==> Making the voice environment ($VENV)"
    python3 -m venv "$VENV"
fi
PY="$VENV/bin/python"
echo "==> Installing faster-whisper and vosk"
"$VENV/bin/pip" install --quiet --upgrade pip
"$VENV/bin/pip" install --quiet --upgrade faster-whisper vosk numpy
if ((GPU)); then
    echo "==> Installing the CUDA libraries for the graphics card (~1 GB)"
    "$VENV/bin/pip" install --quiet --upgrade nvidia-cublas-cu12 "nvidia-cudnn-cu12==9.*"
fi

if [[ -s "$VOICE_DIR/whisper/turbo/model.bin" ]]; then
    echo "==> Whisper large-v3-turbo already here"
else
    echo "==> Downloading Whisper large-v3-turbo (~1.6 GB)"
    "$PY" - "$VOICE_DIR/whisper/turbo" <<'PY'
import sys
from faster_whisper import download_model
download_model("large-v3-turbo", output_dir=sys.argv[1])
PY
fi

V="vosk-model-small-en-us-0.15"
if [[ -d "$VOICE_DIR/vosk/$V" ]]; then
    echo "==> Wake-word model already here"
else
    echo "==> Downloading the wake-word model (~40 MB)"
    tmp="$(mktemp -d)"
    curl -fL --retry 3 -o "$tmp/$V.zip" "https://alphacephei.com/vosk/models/$V.zip"
    unzip -q "$tmp/$V.zip" -d "$VOICE_DIR/vosk"
    rm -rf "$tmp"
fi

echo "==> Hearing is ready. Turn on 'Wake word' in Settings > Blue Line > On the screen to call it by name."
