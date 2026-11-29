#!/usr/bin/env bash
# Sunbird trailer, Claude edition: 97.5 s, 1920x1080, 30 fps, H.264 + AAC.
#
# A day in four acts: night (the constellation draws the bird), sunrise (the
# boot menu, the dawn login screen, the bird flies off), the desktop, and
# "get it" (installer, end card). Only real pictures: promo/footage
# screenshots, the real wallpapers, the rEFInd theme, and the real
# sunbird-dawn lock theme filmed frame by frame (promo/trailer-claude-lock.qml).
# Original music synthesised by promo/trailer-claude-music.py.
#
#   promo/trailer-claude.sh               full render -> promo/rendered/sunbird-trailer-claude.mp4
#   promo/trailer-claude.sh --previews    key stills  -> promo/previews/claude-*.png
#   promo/trailer-claude.sh --music-only  soundtrack  -> promo/rendered/sunbird-trailer-claude-music.m4a
#   promo/trailer-claude.sh --remux       new soundtrack onto the existing video (no re-render)
#
# Options: --jobs N (parallel qml6 renderers, default 5), --keep-work, --out FILE
# Needs qml6 (Qt 6: QtQuick.Shapes, Qt5Compat.GraphicalEffects, SddmComponents),
# ffmpeg and python3. Renders headless (offscreen); nothing opens on screen.
# Work files: ~/.cache/sunbird-trailer-claude (about 1 GB of PNG frames while rendering).
set -euo pipefail

PROMO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$PROMO/.." && pwd)"
FOOTAGE="$PROMO/footage"
WORK="${SUNBIRD_TRAILER_WORK:-${XDG_CACHE_HOME:-$HOME/.cache}/sunbird-trailer-claude}"
OUT="$PROMO/rendered/sunbird-trailer-claude.mp4"
JOBS=5
MODE=full
KEEP=0
TOTAL=2925
LOCK_FRAMES=255

while [[ $# -gt 0 ]]; do
    case "$1" in
        --previews)   MODE=previews; shift ;;
        --music-only) MODE=music; shift ;;
        --remux)      MODE=remux; shift ;;
        --jobs)       JOBS="$2"; shift 2 ;;
        --keep-work)  KEEP=1; shift ;;
        --out)        OUT="$2"; shift 2 ;;
        -h|--help)    sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
done

log() { printf '[trailer-claude] %s\n' "$*"; }
for bin in qml6 ffmpeg ffprobe python3; do
    command -v "$bin" >/dev/null || { echo "Missing tool: $bin" >&2; exit 1; }
done
# promo/footage/live/: screenshots of the running system (eDP-1, 1920x1080 at scale 1.25),
# taken for this trailer with grim on 2026-11-29: Night wallpaper for the desktop, launcher
# (searching "fi"), dashboard (Clapper playing the trailer theme), overview (Files, kitty, Text
# Editor, Clapper on workspaces 1, 3, 4) and Settings (Appearance; Bars cropped to the card grid
# with Sunbird L selected), Keffiyeh for the desktop and Settings. The panels were shot at the
# same point of the Night video loop as the desktop, so their crops line up with it.
for f in live/desktop-night.png live/desktop-keffiyeh.png live/launcher.png live/dashboard.png \
         live/overview.png live/settings.png live/settings-keffiyeh.png live/settings-bars.png \
         installer-welcome.png installer-disks.png installer-drivers.png rubik.ttf; do
    [[ -f "$FOOTAGE/$f" ]] || { echo "Missing footage: promo/footage/$f" >&2; exit 1; }
done

mkdir -p "$WORK" "$PROMO/rendered" "$PROMO/previews"
PIDS=()
cleanup() {
    for p in "${PIDS[@]:-}"; do [[ -n "$p" ]] && kill "$p" 2>/dev/null || true; done
}
trap cleanup EXIT

# ---------------------------------------------------------------- soundtrack
make_music() {
    local m="$WORK/music"
    rm -rf "$m"; mkdir -p "$m"
    log "Composing the soundtrack (maqam Bayati, oud, maqsum)..."
    python3 "$PROMO/trailer-claude-music.py" "$m"
    log "Mixing..."
    ffmpeg -y -loglevel error \
        -i "$m/pad.wav" -i "$m/oud.wav" -i "$m/kanun.wav" -i "$m/perc.wav" -i "$m/fx.wav" -i "$m/ir.wav" \
        -filter_complex "\
[0:a]aresample=48000,highpass=f=50,volume=-6dB,asplit=2[padD][padS];\
[1:a]aresample=48000,equalizer=f=240:t=q:w=1.0:g=2.5,equalizer=f=2800:t=q:w=1.2:g=-1.5,asplit=2[oudD][oudS];\
[2:a]aresample=48000,volume=3dB,asplit=2[kanD][kanS];\
[3:a]aresample=48000,volume=-3.5dB,asplit=2[percD][percS];\
[4:a]aresample=48000,asplit=2[fxD][fxS];\
[padS][oudS][kanS][percS][fxS]amix=inputs=5:normalize=0:weights=0.35 0.55 0.7 0.12 0.6[send];\
[5:a]aresample=48000[ir];\
[send][ir]afir,volume=32dB[wet];\
[padD][oudD][kanD][percD][fxD][wet]amix=inputs=6:normalize=0,\
highpass=f=30,bass=g=-2:f=110,acompressor=threshold=0.125:ratio=2:attack=25:release=300[out]" \
        -map "[out]" -c:a pcm_f32le "$m/premaster.wav"
    # One linear gain to -15 LUFS (so the quiet night intro stays quiet), then a peak limiter.
    local i gain
    i="$(ffmpeg -nostats -i "$m/premaster.wav" -af ebur128 -f null - 2>&1 \
        | awk '/Integrated loudness/ {f = 1} f && $1 == "I:" {print $2; exit}')"
    gain="$(python3 -c "print(round(-15 - ($i), 2))")"
    ffmpeg -y -loglevel error -i "$m/premaster.wav" \
        -af "volume=${gain}dB,alimiter=limit=0.84:level=false:attack=5:release=60,atrim=0:97.5,afade=t=in:st=0:d=0.2,afade=t=out:st=96.2:d=1.3" \
        -ar 48000 -c:a aac -b:a 192k "$WORK/music.m4a"
}

if [[ "$MODE" == music ]]; then
    make_music
    cp "$WORK/music.m4a" "$PROMO/rendered/sunbird-trailer-claude-music.m4a"
    log "Wrote promo/rendered/sunbird-trailer-claude-music.m4a"
    exit 0
fi
if [[ "$MODE" == remux ]]; then
    [[ -f "$OUT" ]] || { echo "No video to remux: $OUT" >&2; exit 1; }
    make_music
    ffmpeg -y -loglevel error -i "$OUT" -i "$WORK/music.m4a" -map 0:v -map 1:a -c copy \
        -shortest -movflags +faststart "$OUT.tmp.mp4"
    mv "$OUT.tmp.mp4" "$OUT"
    log "New soundtrack on $OUT"
    exit 0
fi

# ---------------------------------------------------------------- assets
if [[ "$(find "$WORK/night" -name '*.jpg' 2>/dev/null | wc -l)" != 600 ]]; then
    log "Extracting the Night live wallpaper..."
    rm -rf "$WORK/night"; mkdir -p "$WORK/night"
    ffmpeg -y -loglevel error -i "$REPO/assets/wallpapers/sunbird-night.mp4" \
        -vf "fps=30,scale=1920:1080" -frames:v 600 -start_number 0 -q:v 2 "$WORK/night/%04d.jpg"
fi
if [[ "$(find "$WORK/grove" -name '*.jpg' 2>/dev/null | wc -l)" != 300 ]]; then
    log "Extracting the Grove live wallpaper..."
    rm -rf "$WORK/grove"; mkdir -p "$WORK/grove"
    ffmpeg -y -loglevel error -i "$REPO/assets/wallpapers/sunbird-grove.mp4" \
        -vf "fps=30,scale=1920:1080" -frames:v 300 -start_number 0 -q:v 2 "$WORK/grove/%04d.jpg"
fi
# The bird from the Glow wallpaper, cut out by its own light, in blue and in gold
for c in "blue:146:168:249" "gold:242:184:102"; do
    IFS=: read -r name r g b <<< "$c"
    [[ -f "$WORK/bird-$name.png" ]] || ffmpeg -y -loglevel error -i "$REPO/assets/wallpapers/sunbird-glow.png" \
        -vf "crop=760:800:980:80,format=rgba,geq=r=$r:g=$g:b=$b:a='clip((0.3*r(X,Y)+0.59*g(X,Y)+0.11*b(X,Y)-34)*2.4,0,255)*clip((1-pow((X-380)/380,4)-pow((Y-400)/400,4))*2.5,0,1)'" \
        "$WORK/bird-$name.png"
done

# The Bars page with its six cards painted out (the panel shows empty first, then
# the cards fade in one by one in trailer-claude.qml)
ffmpeg -y -loglevel error -i "$FOOTAGE/live/settings-bars.png" -vf "\
drawbox=x=20:y=18:w=312:h=188:color=0x111111@1:t=fill,drawbox=x=345:y=18:w=314:h=188:color=0x111111@1:t=fill,\
drawbox=x=672:y=18:w=314:h=188:color=0x111111@1:t=fill,drawbox=x=20:y=220:w=312:h=188:color=0x111111@1:t=fill,\
drawbox=x=345:y=220:w=314:h=188:color=0x111111@1:t=fill,drawbox=x=672:y=220:w=314:h=188:color=0x111111@1:t=fill" \
    "$WORK/bars-empty.png"

# ---------------------------------------------------------------- the real lock theme, filmed
if [[ "$(find "$WORK/lock" -name '*.png' 2>/dev/null | wc -l)" != "$LOCK_FRAMES" ]]; then
    log "Filming the sunbird-dawn lock theme ($LOCK_FRAMES frames)..."
    rm -rf "$WORK/lock" "$WORK/lock-theme"; mkdir -p "$WORK/lock"
    cp -r "$REPO/lockscreen/qylock-upstream/themes/sunbird-dawn" "$WORK/lock-theme"
    # Patch the COPY: step its clocks by hand, expose the bird and the password
    # field, and swap the three Qt5Compat shader effects (which do not draw in
    # a headless render) for identical non-shader versions.
    python3 - "$WORK/lock-theme/Main.qml" <<'PYEOF'
import re, sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()

def sub(pattern, repl, n_expected, flags=0):
    global s
    s, n = re.subn(pattern, repl, s, flags=flags)
    if n != n_expected:
        sys.exit(f"lock patch: expected {n_expected} match(es) for {pattern!r}, got {n}")

sub(r"import QtQuick\.Shapes\n", "import QtQuick.Shapes\nimport QtQuick.Shapes as QS\n", 1)
sub(r"readonly property real s: Screen\.height / 768", "readonly property real s: height / 768", 1)
sub(r"width: Screen\.width", "width: 1920", 1)
sub(r"height: Screen\.height", "height: 1080", 1)
sub(r"dawnAnim\.start\(\);", "", 1)
sub(r"uiAnim\.start\(\);", "", 1)
sub(r"NumberAnimation on t \{[^}]*\}", "", 1)
sub(r"Timer \{ interval: 300; running: true; onTriggered: pwd\.forceActiveFocus\(\) \}", "", 1)
sub(r'(passwordCharacter: "•"\s*\n\s*)focus: true', r"\1focus: false", 1)
sub(r'Qt\.formatTime\(new Date\(\), "hh:mm"\)', '"06:30"', 2)
sub(r"Behavior on opacity \{ NumberAnimation \{ duration: 200 \} \}", "", 1)
sub(r"\n    id: root\n", "\n    id: root\n    property alias promoBird: bird\n    property alias promoPwd: pwd\n", 1)
sub(r"ColorOverlay \{\s*anchors\.fill: birdImg\s*source: birdImg\s*(//[^\n]*\n\s*)*color: root\.mix\(\"#2a3f9a\", \"#3b5bdb\", root\.dawn\)\s*\}",
    'Image { anchors.fill: birdImg; source: "assets/bird-promo-a.png"; smooth: true; sourceSize.width: bird.size * 2; sourceSize.height: bird.size * 2 }\n'
    '        Image { anchors.fill: birdImg; source: "assets/bird-promo-b.png"; smooth: true; opacity: root.dawn; sourceSize.width: bird.size * 2; sourceSize.height: bird.size * 2 }', 1)

lines = s.split("\n")
out, i, k = [], 0, 0
while i < len(lines):
    ln = lines[i]
    if ln.strip() == "RadialGradient {":
        depth, j = 0, i
        while True:
            depth += lines[j].count("{") - lines[j].count("}")
            if depth == 0:
                break
            j += 1
        stops = [b.strip() for b in lines[i:j + 1] if b.strip().startswith("GradientStop")]
        ind = ln[: len(ln) - len(ln.lstrip())]
        k += 1
        sid = f"promoRg{k}"
        out += [
            f"{ind}QS.Shape {{",
            f"{ind}    id: {sid}",
            f"{ind}    anchors.fill: parent",
            f"{ind}    QS.ShapePath {{",
            f"{ind}        strokeWidth: -1",
            f"{ind}        strokeColor: \"transparent\"",
            f"{ind}        fillGradient: QS.RadialGradient {{",
            f"{ind}            centerX: {sid}.width / 2; centerY: {sid}.height / 2",
            f"{ind}            focalX: {sid}.width / 2; focalY: {sid}.height / 2",
            f"{ind}            centerRadius: Math.min({sid}.width, {sid}.height) / 2",
        ] + [f"{ind}            {st}" for st in stops] + [
            f"{ind}        }}",
            f"{ind}        startX: 0; startY: 0",
            f"{ind}        PathLine {{ x: {sid}.width; y: 0 }}",
            f"{ind}        PathLine {{ x: {sid}.width; y: {sid}.height }}",
            f"{ind}        PathLine {{ x: 0; y: {sid}.height }}",
            f"{ind}        PathLine {{ x: 0; y: 0 }}",
            f"{ind}    }}",
            f"{ind}}}",
        ]
        i = j + 1
        continue
    out.append(ln)
    i += 1
if k != 2:
    sys.exit(f"lock patch: expected 2 RadialGradient blocks, got {k}")
open(p, "w", encoding="utf-8").write("\n".join(out))
PYEOF
    ffmpeg -y -loglevel error -i "$WORK/lock-theme/assets/bird.png" \
        -vf "format=rgba,geq=r=42:g=63:b=154:a='alpha(X,Y)'" "$WORK/lock-theme/assets/bird-promo-a.png"
    ffmpeg -y -loglevel error -i "$WORK/lock-theme/assets/bird.png" \
        -vf "format=rgba,geq=r=59:g=91:b=219:a='alpha(X,Y)'" "$WORK/lock-theme/assets/bird-promo-b.png"
    QT_QPA_PLATFORM=offscreen qml6 "$PROMO/trailer-claude-lock.qml" -- \
        "$WORK/lock-theme/Main.qml" "$WORK/lock" 0 "$LOCK_FRAMES" >/dev/null 2>&1
    n="$(find "$WORK/lock" -name '*.png' | wc -l)"
    [[ "$n" == "$LOCK_FRAMES" ]] || { echo "Lock theme filming failed ($n frames)" >&2; exit 1; }
fi

render() {   # render <first> <end>  or  render @f1,f2,...
    QT_QPA_PLATFORM=offscreen qml6 "$PROMO/trailer-claude.qml" -- "$WORK" "$REPO" "$WORK/frames" "$@" >/dev/null 2>&1
}

# ---------------------------------------------------------------- stills
PREVIEWS=(
    "01-night:105" "02-palestine:200" "03-title:372" "04-boot:510" "05-dawn:660"
    "06-takeoff:793" "07-desktop:885" "08-launcher:1050" "09-dashboard:1200" "10-overview:1340"
    "11-settings:1530" "12-themes:1625" "13-wipe:1745" "14-keffiyeh:1800" "15-iris:1895"
    "16-bars:2050" "17-walls-hero:2215" "18-walls:2340" "19-install:2460" "20-windows:2560"
    "21-drivers:2655" "22-end:2805"
)
if [[ "$MODE" == previews ]]; then
    rm -rf "$WORK/frames"; mkdir -p "$WORK/frames"
    list=""
    for p in "${PREVIEWS[@]}"; do list+="${list:+,}${p#*:}"; done
    log "Rendering ${#PREVIEWS[@]} stills..."
    render "@$list"
    for p in "${PREVIEWS[@]}"; do
        cp "$WORK/frames/$(printf %04d "${p#*:}").png" "$PROMO/previews/claude-${p%%:*}.png"
    done
    log "Stills in promo/previews/claude-*.png"
    exit 0
fi

# ---------------------------------------------------------------- full render
rm -rf "$WORK/frames"; mkdir -p "$WORK/frames"
(( JOBS < 1 )) && JOBS=1
log "Rendering $TOTAL frames with $JOBS renderers (headless)..."
chunk=$(( (TOTAL + JOBS - 1) / JOBS ))
for (( w = 0; w < JOBS; w++ )); do
    s=$(( w * chunk )); e=$(( s + chunk )); (( e > TOTAL )) && e=$TOTAL
    (( s >= TOTAL )) && break
    render "$s" "$e" &
    PIDS+=("$!")
done
for p in "${PIDS[@]}"; do wait "$p"; done
PIDS=()
n="$(find "$WORK/frames" -name '*.png' | wc -l)"
[[ "$n" == "$TOTAL" ]] || { echo "Expected $TOTAL frames, got $n" >&2; exit 1; }

make_music

log "Encoding $OUT ..."
ffmpeg -y -loglevel error -framerate 30 -i "$WORK/frames/%04d.png" -i "$WORK/music.m4a" \
    -c:v libx264 -preset slow -crf 17 -pix_fmt yuv420p -r 30 \
    -c:a copy -shortest -movflags +faststart "$OUT"

for p in "${PREVIEWS[@]}"; do
    ffmpeg -y -loglevel error -ss "$(python3 -c "print(${p#*:}/30)")" -i "$OUT" -frames:v 1 \
        "$PROMO/previews/claude-${p%%:*}.png"
done

if (( ! KEEP )); then rm -rf "$WORK"; fi
log "Done: $OUT ($(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT") s, $(du -h "$OUT" | cut -f1))"
