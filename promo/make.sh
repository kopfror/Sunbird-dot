#!/usr/bin/env bash
# Assemble the Sunbird promo video (1920x1080, 30 fps, H.264 MP4).
#
# Reads recorded clips from ~/Videos/sunbird-promo/shot01..shot12 (missing
# shots are skipped), renders Sunbird's animated title cards and lower-third
# captions from promo/cards.qml if needed, normalizes/scales each shot,
# overlays matching captions, joins everything with ffmpeg xfade crossfades,
# optionally mixes promo/music.* with fade in/out, and writes:
#   ~/Videos/sunbird-promo/sunbird-promo.mp4
#
# Options:
#   --render-cards     Force re-rendering intro, captions, and outro from cards.qml
#   --cards-only       Render title cards and stop without assembling the video
#   --shots-dir DIR    Override input shots directory (default: ~/Videos/sunbird-promo)
#   --out FILE         Override output MP4 path (default: <shots-dir>/sunbird-promo.mp4)
#   --music FILE       Override optional music track (default: promo/music.*)
#   --xfade SEC        Crossfade duration in seconds (default: 0.5)
#   -h, --help         Show this help
#
# Environment overrides:
#   CARDS_PLATFORM=offscreen|wayland   Default: offscreen (headless, never touches live shell)
#   QT_SCALE_FACTOR                    Default: 1 for offscreen, 0.8 for wayland (cancels 1.25x)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CARDS_QML="$SCRIPT_DIR/cards.qml"
CARDS_DIR="${CARDS_DIR:-$SCRIPT_DIR/rendered}"
PREVIEWS_DIR="$SCRIPT_DIR/previews"

SHOTS_DIR="${SHOTS_DIR:-$HOME/Videos/sunbird-promo}"
OUT_FILE="${OUT_FILE:-}"
MUSIC_FILE="${MUSIC_FILE:-}"
XFADE_DUR="${XFADE_DUR:-0.5}"
FORCE_RENDER=0
CARDS_ONLY=0
CARDS_PLATFORM="${CARDS_PLATFORM:-offscreen}"

usage() {
    sed -n '2,24p' "$0" | sed 's/^# \{0,1\}//'
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --render-cards) FORCE_RENDER=1; shift ;;
        --cards-only)   CARDS_ONLY=1; FORCE_RENDER=1; shift ;;
        --shots-dir)    SHOTS_DIR="$2"; shift 2 ;;
        --out)          OUT_FILE="$2"; shift 2 ;;
        --music)        MUSIC_FILE="$2"; shift 2 ;;
        --xfade)        XFADE_DUR="$2"; shift 2 ;;
        -h|--help)      usage; exit 0 ;;
        *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done

[[ -n "$OUT_FILE" ]] || OUT_FILE="$SHOTS_DIR/sunbird-promo.mp4"

for bin in qml6 ffmpeg ffprobe; do
    if ! command -v "$bin" >/dev/null 2>&1; then
        echo "Error: required tool '$bin' not found in PATH." >&2
        exit 1
    fi
done

log() { printf '[sunbird-promo] %s\n' "$*"; }

# ---- 1. Render animated title cards & alpha lower-thirds from cards.qml -----
render_card() {
    local scene="$1" frames="$2" kind="$3" preview_frame="$4"
    local out_path
    if [[ "$kind" == "alpha" ]]; then
        out_path="$CARDS_DIR/$scene.mov"
    else
        out_path="$CARDS_DIR/$scene.mp4"
    fi

    if (( ! FORCE_RENDER )) && [[ -s "$out_path" ]]; then
        return 0
    fi

    local tmp
    tmp="$(mktemp -d)"
    log "Rendering $scene ($frames frames via qml6 [$CARDS_PLATFORM])..."
    if [[ "$CARDS_PLATFORM" == "offscreen" ]]; then
        QT_QPA_PLATFORM=offscreen QT_SCALE_FACTOR="${QT_SCALE_FACTOR:-1}" \
            qml6 "$CARDS_QML" -- "$scene" "$tmp" "$frames"
    else
        QT_SCALE_FACTOR="${QT_SCALE_FACTOR:-0.8}" \
            qml6 "$CARDS_QML" -- "$scene" "$tmp" "$frames"
    fi

    mkdir -p "$CARDS_DIR" "$PREVIEWS_DIR"
    local prev_src="$tmp/$(printf '%04d' "$preview_frame").png"
    [[ -f "$prev_src" ]] && cp "$prev_src" "$PREVIEWS_DIR/card-$scene.png"

    if [[ "$kind" == "alpha" ]]; then
        # Lossless RGBA PNG-in-MOV keeps crisp straight alpha for lower-third overlays
        ffmpeg -y -loglevel error -framerate 30 -i "$tmp/%04d.png" \
            -c:v png -pix_fmt rgba "$out_path"
    else
        ffmpeg -y -loglevel error -framerate 30 -i "$tmp/%04d.png" \
            -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p \
            -movflags +faststart "$out_path"
    fi
    rm -rf "${tmp:?}"
}

render_all_cards() {
    render_card intro 105 opaque 85
    render_card cap1  105 alpha  45
    render_card cap2  105 alpha  45
    render_card cap3  105 alpha  45
    render_card cap4  105 alpha  45
    render_card outro 120 opaque 80
}

render_all_cards

if (( CARDS_ONLY )); then
    log "Cards rendered to $CARDS_DIR (previews in $PREVIEWS_DIR)."
    ls -lh "$CARDS_DIR"
    exit 0
fi

# ---- 2. Discover shots in SHOTS_DIR (missing ones are skipped) --------------
# Shot table matching promo/SHOTS.md: "NUM:MAX_DUR:CAPTION_NAME"
SHOT_SPEC=(
    "01:5.0:"
    "02:5.0:"
    "03:6.0:"
    "04:6.0:"
    "05:5.0:"
    "06:7.0:cap1"
    "07:6.0:"
    "08:8.0:cap2"
    "09:6.0:"
    "10:6.0:cap3"
    "11:5.0:"
    "12:6.0:cap4"
)

find_shot_file() {
    local num="$1" ext candidate
    for ext in mp4 mkv mov webm png jpg jpeg webp; do
        candidate="$SHOTS_DIR/shot${num}.${ext}"
        if [[ -f "$candidate" ]]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    return 1
}

is_image_file() {
    case "${1,,}" in
        *.png|*.jpg|*.jpeg|*.webp) return 0 ;;
        *) return 1 ;;
    esac
}

probe_duration() {
    ffprobe -v error -show_entries format=duration \
        -of default=noprint_wrappers=1:nokey=1 "$1"
}

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR:?}"' EXIT

SEGMENTS=("$CARDS_DIR/intro.mp4")
FOUND_SHOTS=0

# Normalize each present shot to 1920x1080 @ 30 fps yuv420p and burn its caption overlay
for entry in "${SHOT_SPEC[@]}"; do
    IFS=':' read -r num max_dur cap_name <<< "$entry"
    if ! src="$(find_shot_file "$num")"; then
        log "Skipping shot${num} (not found in $SHOTS_DIR)"
        continue
    fi
    FOUND_SHOTS=$((FOUND_SHOTS + 1))
    seg_out="$WORK_DIR/seg_shot${num}.mp4"
    scale_vf="scale=1920:1080:force_original_aspect_ratio=decrease,pad=1920:1080:(ow-iw)/2:(oh-ih)/2:color=#060812,fps=30,setsar=1,format=yuv420p"

    if is_image_file "$src"; then
        log "Preparing shot${num} from still image $(basename "$src") (${max_dur}s)..."
        if [[ -n "$cap_name" ]]; then
            cap_file="$CARDS_DIR/${cap_name}.mov"
            ffmpeg -y -loglevel error \
                -loop 1 -framerate 30 -t "$max_dur" -i "$src" \
                -i "$cap_file" \
                -filter_complex "[0:v]${scale_vf}[base];[1:v]setpts=PTS-STARTPTS+0.7/TB[cap];[base][cap]overlay=0:0:eof_action=pass:shortest=0,format=yuv420p[v]" \
                -map "[v]" -an -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p "$seg_out"
        else
            ffmpeg -y -loglevel error \
                -loop 1 -framerate 30 -t "$max_dur" -i "$src" \
                -vf "$scale_vf" -an -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p "$seg_out"
        fi
    else
        src_dur="$(probe_duration "$src")"
        clip_dur="$(awk -v s="$src_dur" -v m="$max_dur" 'BEGIN { if (s <= 0) s = m; printf "%.3f", (s < m ? s : m) }')"
        log "Preparing shot${num} from $(basename "$src") (${clip_dur}s${cap_name:+, caption: $cap_name})..."
        if [[ -n "$cap_name" ]]; then
            cap_file="$CARDS_DIR/${cap_name}.mov"
            cap_delay="$(awk -v d="$clip_dur" 'BEGIN { printf "%.2f", (d >= 4.5 ? 0.80 : 0.30) }')"
            ffmpeg -y -loglevel error \
                -i "$src" -i "$cap_file" \
                -t "$clip_dur" \
                -filter_complex "[0:v]trim=duration=${clip_dur},setpts=PTS-STARTPTS,${scale_vf}[base];[1:v]setpts=PTS-STARTPTS+${cap_delay}/TB[cap];[base][cap]overlay=0:0:eof_action=pass:shortest=0,format=yuv420p[v]" \
                -map "[v]" -an -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p "$seg_out"
        else
            ffmpeg -y -loglevel error \
                -i "$src" -t "$clip_dur" \
                -vf "trim=duration=${clip_dur},setpts=PTS-STARTPTS,${scale_vf}" \
                -an -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p "$seg_out"
        fi
    fi
    SEGMENTS+=("$seg_out")
done

SEGMENTS+=("$CARDS_DIR/outro.mp4")

if (( FOUND_SHOTS == 0 )); then
    log "Warning: no shotNN.* files found in $SHOTS_DIR — assembling intro + outro only."
fi

# ---- 3. Detect optional licence-free music track (promo/music.*) ------------
if [[ -z "$MUSIC_FILE" ]]; then
    for ext in mp3 wav ogg flac m4a opus aac; do
        if [[ -f "$SCRIPT_DIR/music.$ext" ]]; then
            MUSIC_FILE="$SCRIPT_DIR/music.$ext"
            break
        fi
    done
fi

# ---- 4. Build ffmpeg xfade filtergraph across all segments ------------------
INPUT_ARGS=()
DURS=()
for seg in "${SEGMENTS[@]}"; do
    INPUT_ARGS+=(-i "$seg")
    DURS+=("$(probe_duration "$seg")")
done

N="${#SEGMENTS[@]}"
FILTER=""
for (( i = 0; i < N; i++ )); do
    FILTER+="[${i}:v]fps=30,format=yuv420p,settb=AVTB,setpts=PTS-STARTPTS[v${i}];"
done

CUR_LABEL="v0"
TOTAL_DUR="${DURS[0]}"
for (( i = 1; i < N; i++ )); do
    NEXT_LABEL="v${i}"
    OUT_LABEL="xf${i}"
    OFFSET="$(awk -v tot="$TOTAL_DUR" -v xf="$XFADE_DUR" 'BEGIN { o = tot - xf; if (o < 0.1) o = 0.1; printf "%.3f", o }')"
    FILTER+="[${CUR_LABEL}][${NEXT_LABEL}]xfade=transition=fade:duration=${XFADE_DUR}:offset=${OFFSET}[${OUT_LABEL}];"
    TOTAL_DUR="$(awk -v o="$OFFSET" -v d="${DURS[i]}" 'BEGIN { printf "%.3f", o + d }')"
    CUR_LABEL="$OUT_LABEL"
done
# Strip trailing semicolon
FILTER="${FILTER%;}"

mkdir -p "$(dirname "$OUT_FILE")"

if [[ -n "$MUSIC_FILE" && -f "$MUSIC_FILE" ]]; then
    log "Mixing optional audio track: $(basename "$MUSIC_FILE") (fade in/out over ${TOTAL_DUR}s)..."
    FADE_IN="$(awk -v t="$TOTAL_DUR" 'BEGIN { printf "%.2f", (t < 4.0 ? t * 0.25 : 1.50) }')"
    FADE_OUT_DUR="$(awk -v t="$TOTAL_DUR" 'BEGIN { printf "%.2f", (t < 5.0 ? t * 0.30 : 2.00) }')"
    FADE_OUT_START="$(awk -v t="$TOTAL_DUR" -v f="$FADE_OUT_DUR" 'BEGIN { s = t - f; if (s < 0) s = 0; printf "%.3f", s }')"
    AUDIO_IDX="$N"
    FILTER+=";[${AUDIO_IDX}:a]atrim=duration=${TOTAL_DUR},asetpts=PTS-STARTPTS,afade=t=in:st=0:d=${FADE_IN},afade=t=out:st=${FADE_OUT_START}:d=${FADE_OUT_DUR}[aout]"
    ffmpeg -y -loglevel error \
        "${INPUT_ARGS[@]}" \
        -stream_loop -1 -i "$MUSIC_FILE" \
        -filter_complex "$FILTER" \
        -map "[${CUR_LABEL}]" -map "[aout]" \
        -c:v libx264 -preset medium -crf 19 -pix_fmt yuv420p -r 30 \
        -c:a aac -b:a 192k \
        -movflags +faststart \
        "$OUT_FILE"
else
    log "Assembling ${N} segments (${FOUND_SHOTS} shots + intro/outro, ~${TOTAL_DUR}s, no music)..."
    ffmpeg -y -loglevel error \
        "${INPUT_ARGS[@]}" \
        -filter_complex "$FILTER" \
        -map "[${CUR_LABEL}]" \
        -an \
        -c:v libx264 -preset medium -crf 19 -pix_fmt yuv420p -r 30 \
        -movflags +faststart \
        "$OUT_FILE"
fi

FINAL_DUR="$(probe_duration "$OUT_FILE")"
log "Done! Output written to: $OUT_FILE (${FINAL_DUR}s)"
