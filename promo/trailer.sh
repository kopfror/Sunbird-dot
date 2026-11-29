#!/usr/bin/env bash
# Build the 60-second Sunbird release trailer (1920x1080, 30 fps, H.264 CRF 18 + original AAC 192k music).
#
# Renders promo/trailer.qml frame-by-frame using only real Sunbird screenshots,
# real live wallpaper video frames (Night & Grove), and real curses installer captures,
# then synthesizes an original ambient soundtrack with ffmpeg and muxes:
#   promo/rendered/sunbird-trailer.mp4
#
# Options:
#   --previews-only        Render only the 10 key preview stills into promo/previews/
#   --jobs N               Parallel qml6 render workers (default: 4)
#   --platform MODE        offscreen (default, headless) or wayland (QT_SCALE_FACTOR=0.8)
#   --out FILE             Override output MP4 path (default: promo/rendered/sunbird-trailer.mp4)
#   --recapture-installer  Re-capture installer-{welcome,disks,drivers}.png via kitty + iso/preview/real.py
#   -h, --help             Show this help
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
QML_FILE="$SCRIPT_DIR/trailer.qml"
FOOTAGE_DIR="$SCRIPT_DIR/footage"
RENDERED_DIR="$SCRIPT_DIR/rendered"
PREVIEWS_DIR="$SCRIPT_DIR/previews"

OUT_FILE="$RENDERED_DIR/sunbird-trailer.mp4"
PLATFORM="${TRAILER_PLATFORM:-offscreen}"
JOBS="${TRAILER_JOBS:-4}"
PREVIEWS_ONLY=0
RECAPTURE_INSTALLER=0
TOTAL_FRAMES=1800

usage() {
    sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --previews-only)       PREVIEWS_ONLY=1; shift ;;
        --jobs)                JOBS="$2"; shift 2 ;;
        --platform)            PLATFORM="$2"; shift 2 ;;
        --out)                 OUT_FILE="$2"; shift 2 ;;
        --recapture-installer) RECAPTURE_INSTALLER=1; shift ;;
        -h|--help)             usage; exit 0 ;;
        *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done

for bin in qml6 ffmpeg ffprobe python3; do
    if ! command -v "$bin" >/dev/null 2>&1; then
        echo "Error: required tool '$bin' not found in PATH." >&2
        exit 1
    fi
done

log() { printf '[sunbird-trailer] %s\n' "$*"; }

# Optional: re-capture real installer screens (requires running Hyprland/Wayland session)
if (( RECAPTURE_INSTALLER )) || [[ ! -f "$FOOTAGE_DIR/installer-welcome.png" || ! -f "$FOOTAGE_DIR/installer-disks.png" || ! -f "$FOOTAGE_DIR/installer-drivers.png" ]]; then
    log "Capturing real curses installer screens via iso/preview/real.py..."
    python3 - "$REPO_DIR" "$FOOTAGE_DIR" <<'PYEOF'
import json, os, subprocess, sys, time
repo_dir, out_dir = sys.argv[1], sys.argv[2]
real_py = os.path.join(repo_dir, "iso/preview/real.py")
shots = [("welcome", ""), ("disks", "\n\n\n\n"), ("drivers", "\n\n\n\n\n\n")]
for name, keys in shots:
    title = f"sbshot-{name}"
    p = subprocess.Popen(
        ["kitty", "--title", title, "-o", "font_size=6.8", "-o", "background_opacity=1",
         "-o", "background=#0b1024", "-o", "foreground=#eef1ff", "-o", "window_padding_width=14",
         "python3", real_py, keys],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True,
    )
    time.sleep(2.2)
    try:
        clients = json.loads(subprocess.check_output(["hyprctl", "clients", "-j"], text=True))
        c = next((x for x in clients if x["title"] == title), None)
        if not c:
            raise RuntimeError(f"Could not find kitty window {title}")
        x, y = c["at"]
        w, h = c["size"]
        out = os.path.join(out_dir, f"installer-{name}.png")
        subprocess.check_call(["grim", "-g", f"{x},{y} {w}x{h}", out])
    finally:
        p.terminate()
        try:
            p.wait(timeout=2)
        except Exception:
            p.kill()
PYEOF
fi

WORK_DIR="$(mktemp -d /tmp/sunbird-trailer.XXXXXX)"
WORKER_PIDS=()
cleanup() {
    for pid in "${WORKER_PIDS[@]:-}"; do
        kill "$pid" 2>/dev/null || true
    done
    rm -rf "${WORK_DIR:?}"
}
trap cleanup EXIT

FRAMES_DIR="$WORK_DIR/frames"
LIVE_DIR="$WORK_DIR/live"
mkdir -p "$FRAMES_DIR" "$LIVE_DIR/night" "$LIVE_DIR/grove" "$RENDERED_DIR" "$PREVIEWS_DIR"

# ---- 1. Extract live wallpaper frames (Night & Grove) for Section 06 --------
log "Extracting live wallpaper frames (Night & Grove)..."
ffmpeg -y -loglevel error -ss 2.0 -i "$FOOTAGE_DIR/sunbird-night.mp4" \
    -vf "scale=1280:720,fps=30" -frames:v 270 -start_number 0 -q:v 2 "$LIVE_DIR/night/%04d.jpg"
ffmpeg -y -loglevel error -ss 0.0 -i "$FOOTAGE_DIR/sunbird-grove.mp4" \
    -vf "scale=1280:720,fps=30" -frames:v 270 -start_number 0 -q:v 2 "$LIVE_DIR/grove/%04d.jpg"

# Helper to invoke qml6 with the right platform & scale
run_qml() {
    if [[ "$PLATFORM" == "offscreen" ]]; then
        QT_QPA_PLATFORM=offscreen QT_SCALE_FACTOR="${QT_SCALE_FACTOR:-1}" \
            qml6 "$QML_FILE" -- "$@"
    else
        QT_SCALE_FACTOR="${QT_SCALE_FACTOR:-0.8}" \
            qml6 "$QML_FILE" -- "$@"
    fi
}

# 10 representative preview keyframes (one per storyboard beat, plus both Colour beats)
PREVIEW_SPECS=(
    "01-intro:132"
    "02-desktop:270"
    "03-launcher:475"
    "04-colour-desktop:605"
    "05-colour-settings:730"
    "06-dashboard:910"
    "07-workspaces:1080"
    "08-wallpapers-grove:1320"
    "09-install:1515"
    "10-endcard:1710"
)

copy_previews() {
    for spec in "${PREVIEW_SPECS[@]}"; do
        IFS=':' read -r label fidx <<< "$spec"
        src="$FRAMES_DIR/$(printf '%04d' "$fidx").png"
        if [[ -f "$src" ]]; then
            cp "$src" "$PREVIEWS_DIR/trailer-${label}.png"
        fi
    done
}

if (( PREVIEWS_ONLY )); then
    frame_csv=""
    for spec in "${PREVIEW_SPECS[@]}"; do
        IFS=':' read -r _ fidx <<< "$spec"
        frame_csv+="${frame_csv:+,}${fidx}"
    done
    log "Rendering 10 preview keyframes (${frame_csv}) via qml6 [$PLATFORM]..."
    run_qml "$FRAMES_DIR" "$LIVE_DIR" "@${frame_csv}"
    copy_previews
    log "Preview stills written to $PREVIEWS_DIR/trailer-*.png"
    ls -lh "$PREVIEWS_DIR"/trailer-*.png
    exit 0
fi

# ---- 2. Render all 1800 frames in parallel chunks ---------------------------
if (( JOBS < 1 )); then JOBS=1; fi
if [[ "$PLATFORM" != "offscreen" ]]; then JOBS=1; fi

log "Rendering ${TOTAL_FRAMES} frames (60.0 s @ 30 fps) with ${JOBS} qml6 worker(s) [$PLATFORM]..."
chunk=$(( (TOTAL_FRAMES + JOBS - 1) / JOBS ))
for (( w = 0; w < JOBS; w++ )); do
    s=$(( w * chunk ))
    e=$(( s + chunk ))
    if (( s >= TOTAL_FRAMES )); then break; fi
    if (( e > TOTAL_FRAMES )); then e=$TOTAL_FRAMES; fi
    run_qml "$FRAMES_DIR" "$LIVE_DIR" "$s" "$e" &
    WORKER_PIDS+=("$!")
done

for pid in "${WORKER_PIDS[@]}"; do
    wait "$pid"
done
WORKER_PIDS=()

rendered_count="$(find "$FRAMES_DIR" -maxdepth 1 -name '*.png' | wc -l)"
if (( rendered_count != TOTAL_FRAMES )); then
    echo "Error: expected ${TOTAL_FRAMES} frames, found ${rendered_count}." >&2
    exit 1
fi
copy_previews
log "Saved 10 preview stills to $PREVIEWS_DIR/trailer-*.png"

# ---- 3. Synthesize original 60 s ambient music track via ffmpeg -------------
MUSIC_FILE="$WORK_DIR/sunbird-trailer-music.m4a"
log "Synthesizing original 60 s ambient soundtrack (ffmpeg aevalsrc -> AAC 192k)..."
python3 - "$MUSIC_FILE" <<'PYEOF'
import subprocess, sys

out_path = sys.argv[1]

# D major / B minor chord progression synced to the 60 s storyboard cuts
chords = [
    (0.0,  6.0,  [123.47, 185.00, 220.00, 277.18, 293.66]), # Bm9      Intro
    (6.0,  12.0, [98.00,  146.83, 185.00, 220.00, 246.94]), # Gmaj9    01 Desktop
    (12.0, 18.0, [73.42,  146.83, 185.00, 220.00, 277.18]), # Dmaj9    02 Launcher
    (18.0, 22.0, [82.41,  123.47, 146.83, 185.00, 196.00]), # Em9      03 Colour A
    (22.0, 26.5, [110.00, 164.81, 196.00, 246.94, 293.66]), # A13sus4  03 Colour B
    (26.5, 32.5, [123.47, 185.00, 220.00, 293.66, 329.63]), # Bm11     04 Dashboard
    (32.5, 38.5, [98.00,  146.83, 185.00, 246.94, 277.18]), # Gmaj7#11 05 Workspaces
    (38.5, 43.0, [73.42,  146.83, 185.00, 220.00, 329.63]), # Dmaj9    06 Wallpapers A
    (43.0, 47.0, [92.50,  138.59, 164.81, 220.00, 246.94]), # F#m11    06 Wallpapers B
    (47.0, 50.5, [98.00,  146.83, 220.00, 246.94, 369.99]), # Gmaj9    07 Install A
    (50.5, 54.0, [110.00, 164.81, 220.00, 293.66, 329.63]), # Asus4    07 Install B
    (54.0, 60.0, [73.42,  146.83, 185.00, 220.00, 329.63]), # Dmaj9    End Card
]

xf = 1.4
filters = []
for i, (s, e, freqs) in enumerate(chords):
    dur = (e - s) + (xf if i < len(chords) - 1 else 0.0)
    b, f1, f2, f3, f4 = freqs
    l_expr = (
        f"0.22*sin(2*PI*{b}*t)"
        f"+0.14*sin(2*PI*{f1}*t)*(0.9+0.1*sin(2*PI*0.18*t))"
        f"+0.13*sin(2*PI*{f2+0.35}*t)*(0.88+0.12*sin(2*PI*0.23*t+1.1))"
        f"+0.11*sin(2*PI*{f3-0.30}*t)*(0.86+0.14*sin(2*PI*0.15*t+2.2))"
        f"+0.09*sin(2*PI*{f4+0.45}*t)*(0.85+0.15*sin(2*PI*0.27*t+0.5))"
        f"+0.02*sin(2*PI*{f2*2}*t)"
    )
    r_expr = (
        f"0.22*sin(2*PI*{b}*t)"
        f"+0.14*sin(2*PI*{f1+0.28}*t)*(0.9+0.1*sin(2*PI*0.19*t+0.4))"
        f"+0.13*sin(2*PI*{f2-0.35}*t)*(0.88+0.12*sin(2*PI*0.21*t+1.7))"
        f"+0.11*sin(2*PI*{f3+0.30}*t)*(0.86+0.14*sin(2*PI*0.16*t+2.8))"
        f"+0.09*sin(2*PI*{f4-0.45}*t)*(0.85+0.15*sin(2*PI*0.25*t+1.2))"
        f"+0.02*sin(2*PI*{f3*2}*t)"
    )
    filters.append(f"aevalsrc='{l_expr}|{r_expr}':s=48000:d={dur:.3f}[c{i}]")

cur = "c0"
for i in range(1, len(chords)):
    nxt = f"p{i}"
    filters.append(f"[{cur}][c{i}]acrossfade=d={xf}:c1=qsin:c2=qsin[{nxt}]")
    cur = nxt

# Soft crystalline chimes at section changes + delicate 60-BPM ambient pulse
chimes = [
    (0.8,  587.33, 880.00, 0.35),
    (6.0,  587.33, 739.99, 0.55),
    (12.0, 659.25, 880.00, 0.55),
    (18.0, 587.33, 739.99, 0.55),
    (22.0, 659.25, 987.77, 0.50),
    (26.5, 587.33, 880.00, 0.55),
    (32.5, 739.99, 987.77, 0.55),
    (38.5, 587.33, 880.00, 0.65),
    (43.0, 659.25, 739.99, 0.50),
    (47.0, 587.33, 880.00, 0.55),
    (54.0, 587.33, 739.99, 0.65),
    (55.2, 880.00, 1174.66, 0.40),
]
ch_l_parts, ch_r_parts = [], []
for idx, (t0, f1, f2, amp) in enumerate(chimes):
    pan_l = 0.65 if idx % 2 == 0 else 0.35
    pan_r = 1.0 - pan_l
    env = f"gte(t,{t0})*exp(-2.4*max(0,t-{t0}))*(1-exp(-40*max(0,t-{t0})))"
    ch_l_parts.append(f"{amp*pan_l:.3f}*{env}*(0.75*sin(2*PI*{f1}*t)+0.25*sin(2*PI*{f2}*t))")
    ch_r_parts.append(f"{amp*pan_r:.3f}*{env}*(0.75*sin(2*PI*{f1}*t)+0.25*sin(2*PI*{f2}*t))")

pulse = "0.14*between(t,6,54)*exp(-7*mod(t,2.0))*(1-exp(-60*mod(t,2.0)))*sin(2*PI*73.42*t)"
ch_l = "+".join(ch_l_parts) + "+" + pulse
ch_r = "+".join(ch_r_parts) + "+" + pulse
filters.append(f"aevalsrc='{ch_l}|{ch_r}':s=48000:d=60.0[chimes]")

filters.append(
    f"[{cur}][chimes]amix=inputs=2:duration=shortest:normalize=0,"
    f"highpass=f=32,lowpass=f=4200,"
    f"aecho=0.82:0.86:65|135|220:0.32|0.22|0.14,"
    f"volume=0.85,alimiter=limit=0.92,"
    f"atrim=0:60.0,asetpts=PTS-STARTPTS,"
    f"afade=t=in:st=0:d=2.0,afade=t=out:st=57.0:d=3.0[aout]"
)

subprocess.check_call([
    "ffmpeg", "-y", "-loglevel", "error",
    "-filter_complex", ";".join(filters),
    "-map", "[aout]",
    "-c:a", "aac", "-b:a", "192k",
    out_path,
])
PYEOF

# ---- 4. Encode H.264 MP4 (CRF 18, yuv420p) + mux audio ----------------------
log "Encoding $OUT_FILE (H.264 CRF 18, yuv420p, 30 fps + AAC 192k)..."
mkdir -p "$(dirname "$OUT_FILE")"
ffmpeg -y -loglevel error \
    -framerate 30 -i "$FRAMES_DIR/%04d.png" \
    -i "$MUSIC_FILE" \
    -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p -r 30 \
    -c:a copy \
    -shortest -movflags +faststart \
    "$OUT_FILE"

DUR="$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$OUT_FILE")"
SIZE="$(du -h "$OUT_FILE" | cut -f1)"
log "Done! Output written to: $OUT_FILE (${DUR}s, ${SIZE})"
