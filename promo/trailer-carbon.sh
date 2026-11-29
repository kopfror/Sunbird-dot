#!/usr/bin/env bash
# Build the 56-second Sunbird release trailer — Carbon edition
# (1920x1080, 30 fps, H.264 CRF 18 + original synthesized AAC 192k soundtrack).
#
# Renders promo/trailer-carbon.qml using ONLY real Sunbird screenshots,
# real live wallpaper videos (Night & Grove), real installer captures, and
# official Sunbird logos/wallpapers, then synthesizes an original ambient-plucked
# soundtrack in F Lydian / D Dorian with ffmpeg aevalsrc and muxes:
#   promo/rendered/sunbird-trailer-carbon.mp4
#
# Options:
#   --previews-only   Render only the 12 key preview stills into promo/previews/carbon-*.png
#   --jobs N          Parallel qml6 render workers (default: 4)
#   --platform MODE   offscreen (default, headless) or wayland (QT_SCALE_FACTOR=0.8)
#   --out FILE        Override output MP4 path (default: promo/rendered/sunbird-trailer-carbon.mp4)
#   -h, --help        Show this help
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
QML_FILE="$SCRIPT_DIR/trailer-carbon.qml"
FOOTAGE_DIR="$SCRIPT_DIR/footage"
RENDERED_DIR="$SCRIPT_DIR/rendered"
PREVIEWS_DIR="$SCRIPT_DIR/previews"

OUT_FILE="$RENDERED_DIR/sunbird-trailer-carbon.mp4"
PLATFORM="${TRAILER_PLATFORM:-offscreen}"
JOBS="${TRAILER_JOBS:-4}"
PREVIEWS_ONLY=0
TOTAL_FRAMES=1680

usage() {
    sed -n '2,17p' "$0" | sed 's/^# \{0,1\}//'
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --previews-only) PREVIEWS_ONLY=1; shift ;;
        --jobs)          JOBS="$2"; shift 2 ;;
        --platform)      PLATFORM="$2"; shift 2 ;;
        --out)           OUT_FILE="$2"; shift 2 ;;
        -h|--help)       usage; exit 0 ;;
        *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done

for bin in qml6 ffmpeg ffprobe python3; do
    if ! command -v "$bin" >/dev/null 2>&1; then
        echo "Error: required tool '$bin' not found in PATH." >&2
        exit 1
    fi
done

log() { printf '[trailer-carbon] %s\n' "$*"; }

WORK_DIR="$(mktemp -d /tmp/sunbird-trailer-carbon.XXXXXX)"
WORKER_PIDS=()
cleanup() {
    for pid in "${WORKER_PIDS[@]:-}"; do
        if [[ -n "$pid" ]]; then
            kill "$pid" 2>/dev/null || true
        fi
    done
    rm -rf "${WORK_DIR:?}"
}
trap cleanup EXIT

FRAMES_DIR="$WORK_DIR/frames"
LIVE_DIR="$WORK_DIR/live"
mkdir -p "$FRAMES_DIR" "$LIVE_DIR/night" "$LIVE_DIR/grove" "$RENDERED_DIR" "$PREVIEWS_DIR"

# ---- 1. Extract real live wallpaper frames (Night & Grove) for Scene 7 -------
log "Extracting real live wallpaper frames (Night & Grove)..."
ffmpeg -y -loglevel error -ss 4.2 -i "$FOOTAGE_DIR/sunbird-night.mp4" \
    -vf "scale=1280:720,fps=30" -frames:v 270 -start_number 0 -q:v 2 "$LIVE_DIR/night/%04d.jpg"
ffmpeg -y -loglevel error -ss 1.5 -i "$FOOTAGE_DIR/sunbird-grove.mp4" \
    -vf "scale=1280:720,fps=30" -frames:v 270 -start_number 0 -q:v 2 "$LIVE_DIR/grove/%04d.jpg"

run_qml() {
    if [[ "$PLATFORM" == "offscreen" ]]; then
        QT_QPA_PLATFORM=offscreen QT_SCALE_FACTOR="${QT_SCALE_FACTOR:-1}" \
            qml6 "$QML_FILE" -- "$@"
    else
        QT_SCALE_FACTOR="${QT_SCALE_FACTOR:-0.8}" \
            qml6 "$QML_FILE" -- "$@"
    fi
}

# 12 representative keyframes across every storyboard scene & beat
PREVIEW_SPECS=(
    "01-intro-origin:48"
    "02-intro-meet:123"
    "03-desktop:240"
    "04-launcher:405"
    "05-dashboard:525"
    "06-workspaces:618"
    "07-colours:715"
    "08-settings:975"
    "09-wallpapers-live:1194"
    "10-wallpapers-grid:1269"
    "11-installer:1455"
    "12-endcard:1590"
)

copy_previews_from_frames() {
    for spec in "${PREVIEW_SPECS[@]}"; do
        IFS=':' read -r label fidx <<< "$spec"
        src="$FRAMES_DIR/$(printf '%04d' "$fidx").png"
        if [[ -f "$src" ]]; then
            cp "$src" "$PREVIEWS_DIR/carbon-${label}.png"
        fi
    done
}

extract_previews_from_video() {
    for spec in "${PREVIEW_SPECS[@]}"; do
        IFS=':' read -r label fidx <<< "$spec"
        ts="$(python3 -c "print(f'{int($fidx)/30.0:.4f}')")"
        ffmpeg -y -loglevel error -ss "$ts" -i "$OUT_FILE" -frames:v 1 "$PREVIEWS_DIR/carbon-${label}.png"
    done
}

if (( PREVIEWS_ONLY )); then
    frame_csv=""
    for spec in "${PREVIEW_SPECS[@]}"; do
        IFS=':' read -r _ fidx <<< "$spec"
        frame_csv+="${frame_csv:+,}${fidx}"
    done
    log "Rendering 12 preview keyframes (${frame_csv}) via qml6 [$PLATFORM]..."
    run_qml "$FRAMES_DIR" "$LIVE_DIR" "@${frame_csv}"
    copy_previews_from_frames
    log "Preview stills written to $PREVIEWS_DIR/carbon-*.png"
    ls -lh "$PREVIEWS_DIR"/carbon-*.png
    exit 0
fi

# ---- 2. Render all 1680 frames in parallel chunks ---------------------------
if (( JOBS < 1 )); then JOBS=1; fi
if [[ "$PLATFORM" != "offscreen" ]]; then JOBS=1; fi

log "Rendering ${TOTAL_FRAMES} frames (56.0 s @ 30 fps) with ${JOBS} qml6 worker(s) [$PLATFORM]..."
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

# ---- 3. Synthesize original 56.0 s soundtrack via ffmpeg aevalsrc -----------
MUSIC_FILE="$WORK_DIR/sunbird-trailer-carbon-music.m4a"
RAW_WAV="$WORK_DIR/sunbird-trailer-carbon-raw.wav"
log "Synthesizing original 56.0 s F-Lydian / D-Dorian soundtrack (ffmpeg aevalsrc -> AAC 192k)..."
python3 - "$RAW_WAV" "$MUSIC_FILE" <<'PYEOF'
import re, subprocess, sys

raw_wav, out_m4a = sys.argv[1], sys.argv[2]

# 11-chord progression in D Dorian / F Lydian / F Major9 synced to 56.0 s storyboard
chords = [
    (0.0,  5.5,  [73.42,  146.83, 174.61, 261.63, 329.63]), # Dm9       Intro
    (5.5,  10.5, [58.27,  116.54, 174.61, 220.00, 261.63]), # Bbmaj9    Desktop
    (10.5, 15.5, [87.31,  130.81, 174.61, 220.00, 329.63]), # Fmaj9     Launcher
    (15.5, 19.1, [98.00,  146.83, 174.61, 233.08, 261.63]), # Gm11      Dashboard
    (19.1, 22.0, [65.41,  130.81, 196.00, 233.08, 293.66]), # C13sus4   Workspaces
    (22.0, 25.8, [58.27,  116.54, 220.00, 293.66, 329.63]), # Bbmaj7#11 Colours A (wipe)
    (25.8, 29.5, [73.42,  146.83, 220.00, 261.63, 349.23]), # Dm11      Colours B
    (29.5, 35.5, [55.00,  110.00, 196.00, 261.63, 293.66]), # Am11      Settings & Bars
    (35.5, 43.5, [58.27,  130.81, 174.61, 261.63, 349.23]), # Bbmaj9    Live Wallpapers
    (43.5, 50.0, [65.41,  130.81, 196.00, 293.66, 329.63]), # Cadd9     Guided Installer
    (50.0, 56.0, [87.31,  130.81, 196.00, 220.00, 329.63]), # Fmaj9     End Card Sunrise
]

xf = 1.25
filters = []
for i, (s, e, freqs) in enumerate(chords):
    dur = (e - s) + (xf if i < len(chords) - 1 else 0.0)
    b, f1, f2, f3, f4 = freqs
    # Gentle 96-BPM plucked arpeggio woven into each chord (step = 0.625 s)
    arp_env = "exp(-6.2*mod(t,0.625))*(1-exp(-95*mod(t,0.625)))"
    arp_seq = (
        f"(eq(floor(mod(t,2.5)/0.625),0)*(0.75*sin(4*PI*{f1}*t)+0.25*sin(6*PI*{f1}*t))"
        f"+eq(floor(mod(t,2.5)/0.625),1)*(0.75*sin(4*PI*{f2}*t)+0.25*sin(6*PI*{f2}*t))"
        f"+eq(floor(mod(t,2.5)/0.625),2)*(0.75*sin(2*PI*{f4}*t)+0.25*sin(4*PI*{f4}*t))"
        f"+eq(floor(mod(t,2.5)/0.625),3)*(0.75*sin(2*PI*{f3}*t)+0.25*sin(4*PI*{f3}*t)))"
    )
    arp_amp_l = 0.055 if i == 0 or i == len(chords) - 1 else 0.095
    arp_amp_r = 0.045 if i == 0 or i == len(chords) - 1 else 0.085

    l_expr = (
        f"0.24*sin(2*PI*{b}*t)+0.06*sin(4*PI*{b}*t)"
        f"+0.15*sin(2*PI*{f1}*t)*(0.90+0.10*sin(2*PI*0.21*t))"
        f"+0.13*sin(2*PI*{f2+0.32}*t)*(0.88+0.12*sin(2*PI*0.26*t+0.9))"
        f"+0.11*sin(2*PI*{f3-0.28}*t)*(0.86+0.14*sin(2*PI*0.17*t+2.1))"
        f"+0.09*sin(2*PI*{f4+0.40}*t)*(0.85+0.15*sin(2*PI*0.29*t+0.4))"
        f"+{arp_amp_l:.3f}*{arp_env}*{arp_seq}"
    )
    r_expr = (
        f"0.24*sin(2*PI*{b}*t)+0.06*sin(4*PI*{b}*t)"
        f"+0.15*sin(2*PI*{f1+0.26}*t)*(0.90+0.10*sin(2*PI*0.22*t+0.5))"
        f"+0.13*sin(2*PI*{f2-0.32}*t)*(0.88+0.12*sin(2*PI*0.24*t+1.6))"
        f"+0.11*sin(2*PI*{f3+0.28}*t)*(0.86+0.14*sin(2*PI*0.18*t+2.7))"
        f"+0.09*sin(2*PI*{f4-0.40}*t)*(0.85+0.15*sin(2*PI*0.27*t+1.1))"
        f"+{arp_amp_r:.3f}*{arp_env}*{arp_seq}"
    )
    filters.append(f"aevalsrc='{l_expr}|{r_expr}':s=48000:d={dur:.3f}[c{i}]")

cur = "c0"
for i in range(1, len(chords)):
    nxt = f"p{i}"
    filters.append(f"[{cur}][c{i}]acrossfade=d={xf}:c1=qsin:c2=qsin[{nxt}]")
    cur = nxt

# Harmonic transition bells synced to scene cuts & colour/wallpaper wipes + warm 96-BPM bass pulse
bells = [
    (0.35, 587.33, 880.00, 0.34),
    (5.50, 587.33, 880.00, 0.48),
    (10.50, 659.25, 880.00, 0.48),
    (15.50, 587.33, 783.99, 0.46),
    (19.10, 659.25, 987.77, 0.42),
    (22.85, 698.46, 1046.50, 0.52),
    (26.45, 587.33, 880.00, 0.44),
    (29.50, 659.25, 880.00, 0.46),
    (35.50, 698.46, 880.00, 0.50),
    (38.15, 783.99, 1046.50, 0.48),
    (43.50, 659.25, 783.99, 0.46),
    (50.00, 698.46, 1046.50, 0.56),
    (51.25, 880.00, 1318.51, 0.36),
]
bell_l, bell_r = [], []
for idx, (t0, f1, f2, amp) in enumerate(bells):
    pl = 0.62 if idx % 2 == 0 else 0.38
    pr = 1.0 - pl
    env = f"gte(t,{t0})*exp(-2.3*max(0,t-{t0}))*(1-exp(-45*max(0,t-{t0})))"
    tone = f"(0.72*sin(2*PI*{f1}*t)+0.28*sin(2*PI*{f2}*t))"
    bell_l.append(f"{amp*pl:.3f}*{env}*{tone}")
    bell_r.append(f"{amp*pr:.3f}*{env}*{tone}")

pulse = "0.15*between(t,5.5,50.0)*exp(-7.5*mod(t,1.25))*(1-exp(-65*mod(t,1.25)))*sin(2*PI*58.27*t)"
acc_l = "+".join(bell_l) + "+" + pulse
acc_r = "+".join(bell_r) + "+" + pulse
filters.append(f"aevalsrc='{acc_l}|{acc_r}':s=48000:d=56.0[acc]")

filters.append(
    f"[{cur}][acc]amix=inputs=2:duration=shortest:normalize=0,"
    f"highpass=f=34,lowpass=f=4600,"
    f"aecho=0.82:0.86:78|156|234:0.28|0.19|0.12,"
    f"atrim=0:56.0,asetpts=PTS-STARTPTS,"
    f"afade=t=in:st=0:d=1.6,afade=t=out:st=53.2:d=2.8[raw]"
)

subprocess.check_call([
    "ffmpeg", "-y", "-loglevel", "error",
    "-filter_complex", ";".join(filters),
    "-map", "[raw]",
    "-c:a", "pcm_f32le",
    raw_wav,
])

# Measure raw mean_volume so final mastered AAC lands right around -16.0 dB with max < -1.0 dB
probe = subprocess.check_output(
    ["ffmpeg", "-nostats", "-loglevel", "info", "-i", raw_wav, "-af", "volumedetect", "-f", "null", "-"],
    stderr=subprocess.STDOUT,
    text=True,
)
m = re.search(r"mean_volume:\s*([-\d.]+)\s*dB", probe)
mean_db = float(m.group(1)) if m else -16.0
gain_db = -15.8 - mean_db

subprocess.check_call([
    "ffmpeg", "-y", "-loglevel", "error",
    "-i", raw_wav,
    "-af", f"volume={gain_db:.2f}dB,alimiter=limit=0.78:level=disabled",
    "-c:a", "aac", "-b:a", "192k",
    out_m4a,
])
PYEOF

# ---- 4. Encode H.264 MP4 (CRF 18, yuv420p, 30 fps) + mux AAC 192k -----------
log "Encoding $OUT_FILE (H.264 CRF 18, yuv420p, 30 fps + AAC 192k)..."
mkdir -p "$(dirname "$OUT_FILE")"
ffmpeg -y -loglevel error \
    -framerate 30 -i "$FRAMES_DIR/%04d.png" \
    -i "$MUSIC_FILE" \
    -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p -r 30 \
    -c:a copy \
    -shortest -movflags +faststart \
    "$OUT_FILE"

extract_previews_from_video
log "Saved 12 preview stills from encoded MP4 to $PREVIEWS_DIR/carbon-*.png"

DUR="$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$OUT_FILE")"
SIZE="$(du -h "$OUT_FILE" | cut -f1)"
log "Done! Output written to: $OUT_FILE (${DUR}s, ${SIZE})"
