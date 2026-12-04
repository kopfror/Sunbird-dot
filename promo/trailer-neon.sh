#!/usr/bin/env bash
# Build the 60-second Sunbird release trailer — Neon Edition
# Output: promo/rendered/sunbird-trailer-neon.mp4 (1920x1080, 30 fps, H.264 CRF 18 + AAC 192k)
# Stills: promo/previews/neon-*.png
#
# Uses ONLY real Sunbird screenshots, real live wallpaper frames (Night & Grove),
# real curses installer captures, and 100% original ffmpeg aevalsrc synthesized music.
#
# Options:
#   --previews-only    Render only the 12 key preview stills into promo/previews/neon-*.png
#   --music-only       Synthesize and verify the audio track only
#   --jobs N           Parallel qml6 offscreen workers (default: 4)
#   --out FILE         Override output MP4 path (default: promo/rendered/sunbird-trailer-neon.mp4)
#   -h, --help         Show this help
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
QML_FILE="$SCRIPT_DIR/trailer-neon.qml"
FOOTAGE_DIR="$SCRIPT_DIR/footage"
RENDERED_DIR="$SCRIPT_DIR/rendered"
PREVIEWS_DIR="$SCRIPT_DIR/previews"

OUT_FILE="$RENDERED_DIR/sunbird-trailer-neon.mp4"
JOBS="${TRAILER_JOBS:-4}"
PREVIEWS_ONLY=0
MUSIC_ONLY=0
TOTAL_FRAMES=1800

usage() {
    sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --previews-only) PREVIEWS_ONLY=1; shift ;;
        --music-only)    MUSIC_ONLY=1; shift ;;
        --jobs)          JOBS="$2"; shift 2 ;;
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

log() { printf '[trailer-neon] %s\n' "$*"; }

WORK_DIR="$(mktemp -d /tmp/sunbird-trailer-neon.XXXXXX)"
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

# 13 representative preview frames covering every scene and beat
PREVIEW_SPECS=(
    "01-intro-arch:48"
    "02-intro-sunbird:138"
    "03-desktop:240"
    "04-launcher:405"
    "05-dashboard:585"
    "06-colour-desktop:720"
    "07-colour-settings:865"
    "08-settings-bars:995"
    "09-workspaces:1145"
    "10-wallpapers-grove:1325"
    "11-wallpapers-duo:1404"
    "12-installer:1530"
    "13-endcard:1710"
)

synthesize_music() {
    local raw_wav="$WORK_DIR/music-raw.wav"
    local out_m4a="$1"
    log "Synthesizing original 60 s soundtrack ('Dawn Pulse', 120 BPM, F major / D minor) via ffmpeg aevalsrc..."
    python3 - "$raw_wav" "$out_m4a" <<'PYEOF'
import re, subprocess, sys

raw_wav, out_m4a = sys.argv[1], sys.argv[2]

# 120 BPM (2.0 s per bar), F major / D minor chord progression synced to scene cuts
chords = [
    (0.0,  6.0,  [73.42, 146.83, 174.61, 220.00, 329.63]), # Dm9       01 Intro
    (6.0,  10.0, [58.27, 116.54, 174.61, 220.00, 261.63]), # Bbmaj9    02 Desktop
    (10.0, 16.0, [87.31, 174.61, 220.00, 261.63, 329.63]), # Fmaj9     03 Launcher
    (16.0, 22.0, [65.41, 130.81, 174.61, 196.00, 293.66]), # C9sus4    04 Dashboard
    (22.0, 26.0, [98.00, 146.83, 196.00, 233.08, 293.66]), # Gm9       05 Colour A
    (26.0, 30.0, [58.27, 146.83, 174.61, 220.00, 261.63]), # Bbmaj9    05 Colour B
    (30.0, 36.0, [73.42, 146.83, 174.61, 261.63, 329.63]), # Dm11      06 Settings
    (36.0, 40.0, [65.41, 130.81, 196.00, 220.00, 293.66]), # C6/9      07 Workspaces
    (40.0, 44.0, [58.27, 116.54, 174.61, 220.00, 261.63]), # Bbmaj9    08 Wallpapers Night
    (44.0, 48.0, [65.41, 130.81, 174.61, 220.00, 293.66]), # C13sus4   08 Wallpapers Grove/Duo
    (48.0, 54.0, [73.42, 146.83, 174.61, 220.00, 329.63]), # Dm9       09 Installer
    (54.0, 60.0, [87.31, 174.61, 220.00, 261.63, 329.63]), # Fmaj9     10 End Card
]

xf = 1.2
filters = []

# Layer 1: Warm stereo detuned analog pad
for i, (s, e, freqs) in enumerate(chords):
    dur = (e - s) + (xf if i < len(chords) - 1 else 0.0)
    b, f1, f2, f3, f4 = freqs
    l_expr = (
        f"0.24*sin(2*PI*{b}*t)"
        f"+0.15*sin(2*PI*{f1}*t)*(0.90+0.10*sin(2*PI*0.20*t))"
        f"+0.13*sin(2*PI*{f2+0.40}*t)*(0.88+0.12*sin(2*PI*0.25*t+1.0))"
        f"+0.11*sin(2*PI*{f3-0.35}*t)*(0.86+0.14*sin(2*PI*0.17*t+2.1))"
        f"+0.09*sin(2*PI*{f4+0.45}*t)*(0.85+0.15*sin(2*PI*0.29*t+0.5))"
        f"+0.025*sin(2*PI*{f2*2}*t)"
    )
    r_expr = (
        f"0.24*sin(2*PI*{b}*t)"
        f"+0.15*sin(2*PI*{f1+0.32}*t)*(0.90+0.10*sin(2*PI*0.21*t+0.4))"
        f"+0.13*sin(2*PI*{f2-0.40}*t)*(0.88+0.12*sin(2*PI*0.23*t+1.8))"
        f"+0.11*sin(2*PI*{f3+0.35}*t)*(0.86+0.14*sin(2*PI*0.16*t+2.9))"
        f"+0.09*sin(2*PI*{f4-0.45}*t)*(0.85+0.15*sin(2*PI*0.27*t+1.3))"
        f"+0.025*sin(2*PI*{f3*2}*t)"
    )
    filters.append(f"aevalsrc='{l_expr}|{r_expr}':s=48000:d={dur:.3f}[c{i}]")

cur = "c0"
for i in range(1, len(chords)):
    nxt = f"p{i}"
    filters.append(f"[{cur}][c{i}]acrossfade=d={xf}:c1=qsin:c2=qsin[{nxt}]")
    cur = nxt

# Layer 2: 120 BPM plucked pentatonic arpeggio (0.25 s eighth-note steps, active 6..54 s)
arp_notes = [349.23, 440.00, 523.25, 587.33, 698.46, 587.33, 523.25, 440.00]
arp_l_terms, arp_r_terms = [], []
for idx, freq in enumerate(arp_notes):
    st = idx * 0.25
    en = st + 0.25
    pan_l = 0.62 if idx % 2 == 0 else 0.38
    pan_r = 1.0 - pan_l
    dt = f"max(0,mod(t,2.0)-{st:.2f})"
    gate = f"between(mod(t,2.0),{st:.2f},{en:.2f})"
    pluck = f"{gate}*exp(-11*{dt})*(1-exp(-180*{dt}))*(0.82*sin(2*PI*{freq}*t)+0.18*sin(2*PI*{freq*2}*t))"
    arp_l_terms.append(f"{pan_l:.2f}*{pluck}")
    arp_r_terms.append(f"{pan_r:.2f}*{pluck}")

# Smooth dynamic arc for arpeggio: rises in 6..8, lifts during Colour & Wallpapers, fades at 53.5
arp_env = "(0.11*between(t,6,54)*(0.75+0.35*between(t,22,30)+0.35*between(t,40,48))*min(1,max(0,(t-6)/2))*min(1,max(0,(54-t)/1.5)))"
arp_l = f"{arp_env}*(" + "+".join(arp_l_terms) + ")"
arp_r = f"{arp_env}*(" + "+".join(arp_r_terms) + ")"

# Soft velvety pulse kick on every half-bar (1.0 s = 60 pulses/min at 120 BPM) between 6..54 s
kick = "0.18*between(t,6,54)*exp(-10*mod(t,1.0))*(1-exp(-140*mod(t,1.0)))*sin(2*PI*(52+38*exp(-22*mod(t,1.0)))*mod(t,1.0))"

filters.append(f"aevalsrc='{arp_l}+{kick}|{arp_r}+{kick}':s=48000:d=60.0[rhythm]")

# Layer 3: Section-change luminous chimes (F major pentatonic harmonies)
chimes = [
    (0.4,  523.25, 698.46, 0.24),
    (3.0,  587.33, 880.00, 0.34),
    (6.0,  698.46, 880.00, 0.38),
    (10.0, 523.25, 783.99, 0.34),
    (16.0, 587.33, 880.00, 0.34),
    (22.0, 698.46, 1046.50, 0.38),
    (26.0, 587.33, 880.00, 0.32),
    (30.0, 523.25, 698.46, 0.34),
    (36.0, 587.33, 880.00, 0.34),
    (40.0, 698.46, 1046.50, 0.40),
    (48.0, 587.33, 880.00, 0.34),
    (54.0, 698.46, 1046.50, 0.42),
    (55.0, 880.00, 1396.91, 0.28),
]
ch_l_parts, ch_r_parts = [], []
for idx, (t0, f1, f2, amp) in enumerate(chimes):
    pan_l = 0.66 if idx % 2 == 0 else 0.34
    pan_r = 1.0 - pan_l
    env = f"gte(t,{t0})*exp(-2.2*max(0,t-{t0}))*(1-exp(-45*max(0,t-{t0})))"
    ch_l_parts.append(f"{amp*pan_l:.3f}*{env}*(0.74*sin(2*PI*{f1}*t)+0.26*sin(2*PI*{f2}*t))")
    ch_r_parts.append(f"{amp*pan_r:.3f}*{env}*(0.74*sin(2*PI*{f1}*t)+0.26*sin(2*PI*{f2}*t))")

filters.append(f"aevalsrc='{'+'.join(ch_l_parts)}|{'+'.join(ch_r_parts)}':s=48000:d=60.0[chimes]")

# Mix all 3 layers + gentle warmth filtering + spatial echo + fade-in/out
filters.append(
    f"[{cur}][rhythm][chimes]amix=inputs=3:duration=shortest:normalize=0,"
    f"highpass=f=34,lowpass=f=6800,"
    f"aecho=0.84:0.86:62|125|250:0.28|0.18|0.11,"
    f"atrim=0:60.0,asetpts=PTS-STARTPTS,"
    f"afade=t=in:st=0:d=1.2,afade=t=out:st=57.0:d=3.0[raw]"
)

subprocess.check_call([
    "ffmpeg", "-y", "-loglevel", "error",
    "-filter_complex", ";".join(filters),
    "-map", "[raw]",
    "-c:a", "pcm_s16le",
    raw_wav,
])

# Measure raw loudness and calibrate cleanly to mean ~ -16.0 dB, max < -1.5 dB
proc = subprocess.run(
    ["ffmpeg", "-hide_banner", "-i", raw_wav, "-af", "volumedetect", "-f", "null", "-"],
    capture_output=True, text=True, check=True,
)
m_mean = re.search(r"mean_volume:\s*([-\d.]+)\s*dB", proc.stderr)
mean_db = float(m_mean.group(1)) if m_mean else -18.0
gain_db = -17.5 - mean_db

subprocess.check_call([
    "ffmpeg", "-y", "-loglevel", "error",
    "-i", raw_wav,
    "-af", f"volume={gain_db:.2f}dB,alimiter=limit=0.82:attack=5:release=60",
    "-c:a", "aac", "-b:a", "192k",
    out_m4a,
])
PYEOF
}

if (( MUSIC_ONLY )); then
    MUSIC_OUT="$WORK_DIR/test-music.m4a"
    synthesize_music "$MUSIC_OUT"
    ffmpeg -hide_banner -i "$MUSIC_OUT" -af volumedetect -f null - 2>&1 | grep -E "mean_volume|max_volume"
    exit 0
fi

# ---- 1. Extract real live wallpaper frames (Night & Grove) ------------------
log "Extracting real live wallpaper frames (Night & Grove)..."
ffmpeg -y -loglevel error -ss 1.0 -i "$FOOTAGE_DIR/sunbird-night.mp4" \
    -vf "scale=1280:720,fps=30" -frames:v 240 -start_number 0 -q:v 2 "$LIVE_DIR/night/%04d.jpg"
ffmpeg -y -loglevel error -ss 0.0 -i "$FOOTAGE_DIR/sunbird-grove.mp4" \
    -vf "scale=1280:720,fps=30" -frames:v 240 -start_number 0 -q:v 2 "$LIVE_DIR/grove/%04d.jpg"

run_qml() {
    QT_QPA_PLATFORM=offscreen QT_SCALE_FACTOR=1 \
        qml6 "$QML_FILE" -- "$@"
}

copy_previews() {
    for spec in "${PREVIEW_SPECS[@]}"; do
        IFS=':' read -r label fidx <<< "$spec"
        src="$FRAMES_DIR/$(printf '%04d' "$fidx").png"
        if [[ -f "$src" ]]; then
            cp "$src" "$PREVIEWS_DIR/neon-${label}.png"
        fi
    done
}

if (( PREVIEWS_ONLY )); then
    frame_csv=""
    for spec in "${PREVIEW_SPECS[@]}"; do
        IFS=':' read -r _ fidx <<< "$spec"
        frame_csv+="${frame_csv:+,}${fidx}"
    done
    log "Rendering 12 preview frames (${frame_csv}) via qml6 [offscreen]..."
    run_qml "$FRAMES_DIR" "$LIVE_DIR" "@${frame_csv}"
    copy_previews
    log "Preview stills written to $PREVIEWS_DIR/neon-*.png"
    ls -lh "$PREVIEWS_DIR"/neon-*.png
    exit 0
fi

# ---- 2. Render all 1800 frames in parallel offscreen workers ----------------
if (( JOBS < 1 )); then JOBS=1; fi
log "Rendering ${TOTAL_FRAMES} frames (60.0 s @ 30 fps) with ${JOBS} parallel qml6 workers..."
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
log "Saved 12 preview stills to $PREVIEWS_DIR/neon-*.png"

# ---- 3. Synthesize calibrated original soundtrack ---------------------------
MUSIC_FILE="$WORK_DIR/sunbird-neon-music.m4a"
synthesize_music "$MUSIC_FILE"

# ---- 4. Encode H.264 CRF 18 + mux AAC 192k ----------------------------------
log "Encoding $OUT_FILE (1920x1080, 30 fps, H.264 CRF 18, yuv420p + AAC 192k)..."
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
