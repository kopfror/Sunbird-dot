#!/usr/bin/env bash
# Sunbird's glass effect (hyprglass plugin) without hyprpm, like Ryoku did with
# its own plugin package: the plugin is built against the Hyprland that is
# installed (its headers ship with the hyprland package, so no sudo), and
# rebuilt by itself whenever Hyprland or its library ABI changes. Run at every
# Hyprland start.
#
#   hyprglass.sh          load it; build first if missing/outdated (in background, with retries)
#   hyprglass.sh build    build now (foreground) and load
#   hyprglass.sh status   print current build/load status (read-only)
set -uo pipefail

DATA="${XDG_DATA_HOME:-$HOME/.local/share}/sunbird"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/sunbird"
SRC="$DATA/hyprglass-src"
OUT="$DATA/plugins"
SO="$OUT/hyprglass.so"
STAMP="$OUT/hyprglass.stamp"          # Hyprland ABI/commit the .so was built for
LOG="$STATE/hyprglass.log"
LOCK="$STATE/hyprglass.lock"
REPO="https://github.com/hyprnux/hyprglass"
FOREGROUND=0

mkdir -p "$STATE"

log() {
    local line
    line="$(printf '[%s] %s' "$(date '+%F %T')" "$*")"
    printf '%s\n' "$line" >> "$LOG"
    if ((FOREGROUND)); then
        printf '%s\n' "$line" >&2
    fi
}

notify() {
    command -v notify-send >/dev/null 2>&1 || return 0
    notify-send -a Sunbird "$@" >/dev/null 2>&1 || true
}

# Print "commit<TAB>abiHash<TAB>version" for the running Hyprland, or empty if unavailable.
hypr_info() {
    local raw
    raw="$(hyprctl version -j 2>/dev/null)" || return 1
    [[ -n "$raw" ]] || return 1
    python3 -c '
import json, sys
try:
    d = json.loads(sys.stdin.read())
except Exception:
    sys.exit(1)
c = d.get("commit", "")
a = d.get("abiHash") or c
v = d.get("version", "")
if not c:
    sys.exit(1)
print(f"{c}\t{a}\t{v}")
' <<< "$raw" 2>/dev/null
}

plugin_block() {
    hyprctl plugin list 2>/dev/null | awk '/^Plugin hyprglass/{flag=1} /^$/{if(flag) exit} flag{print}'
}

is_loaded_active() {
    local blk
    blk="$(plugin_block)"
    [[ -n "$blk" ]] || return 1
    grep -q "Paused (" <<< "$blk" && return 1
    return 0
}

is_loaded_paused() {
    local blk
    blk="$(plugin_block)"
    [[ -n "$blk" ]] && grep -q "Paused (" <<< "$blk"
}

stamp_matches() {
    local want_commit="$1" want_abi="$2" have
    [[ -f "$SO" && -f "$STAMP" ]] || return 1
    have="$(tr -d '[:space:]' < "$STAMP" 2>/dev/null || true)"
    [[ -n "$have" && ( "$have" == "$want_abi" || "$have" == "$want_commit" ) ]]
}

load() {
    if is_loaded_active; then
        return 0
    fi
    if is_loaded_paused; then
        log "hyprglass is loaded in Paused state; unloading so it can be rebuilt"
        hyprctl plugin unload "$SO" >>"$LOG" 2>&1 || true
        return 1
    fi
    [[ -f "$SO" ]] || { log "cannot load: $SO does not exist"; return 1; }
    local out
    out="$(hyprctl plugin load "$SO" 2>&1)"
    local rc=$?
    [[ -n "$out" ]] && log "hyprctl plugin load: $out"
    if ((rc != 0)); then
        log "hyprctl plugin load failed (exit $rc)"
        return 1
    fi
    if is_loaded_paused; then
        log "hyprglass loaded in Paused state (ABI/version mismatch); unloading"
        hyprctl plugin unload "$SO" >>"$LOG" 2>&1 || true
        return 1
    fi
    is_loaded_active
}

run_logged() {
    if ((FOREGROUND)); then
        "$@" 2>&1 | tee -a "$LOG"
        return "${PIPESTATUS[0]}"
    else
        "$@" >>"$LOG" 2>&1
    fi
}

build() {
    local info want_commit want_abi want_ver major_minor pin
    if ! info="$(hypr_info)"; then
        log "Hyprland is not running (hyprctl version -j failed); cannot build hyprglass yet"
        return 1
    fi
    IFS=$'\t' read -r want_commit want_abi want_ver <<< "$info"
    log "Building hyprglass for Hyprland ${want_ver:-unknown} (commit $want_commit, abi $want_abi)"

    mkdir -p "$OUT"
    if [[ -d "$SRC" && ! -d "$SRC/.git" ]]; then
        log "Removing incomplete source directory $SRC"
        rm -rf "$SRC"
    fi
    if [[ -d "$SRC/.git" ]]; then
        run_logged git -C "$SRC" fetch --tags -f origin || { log "git fetch failed"; return 1; }
        run_logged git -C "$SRC" checkout -f origin/HEAD || { log "git checkout origin/HEAD failed"; return 1; }
    else
        run_logged git clone "$REPO" "$SRC" || { log "git clone failed"; return 1; }
    fi

    # hyprglass pins one of its commits to each Hyprland release (hyprpm.toml).
    pin="$(grep -oE "\[\"$want_commit\", *\"[0-9a-f]+\"\]" "$SRC/hyprpm.toml" 2>/dev/null \
        | grep -oE '"[0-9a-f]+"\]' | tr -d '"]' || true)"
    if [[ -n "$pin" ]]; then
        log "Using pinned hyprglass commit $pin for Hyprland $want_commit"
        run_logged git -C "$SRC" checkout -f "$pin" || { log "git checkout $pin failed"; return 1; }
    else
        # Fallback for new Hyprland patch releases before hyprpm.toml is updated:
        # prefer the release branch (e.g. origin/hyprland-0.57) if it exists.
        major_minor="$(sed -nE 's/^([0-9]+\.[0-9]+).*/\1/p' <<< "$want_ver")"
        if [[ -n "$major_minor" ]] && git -C "$SRC" rev-parse --verify "origin/hyprland-$major_minor" >/dev/null 2>&1; then
            log "No exact pin in hyprpm.toml; using branch origin/hyprland-$major_minor"
            run_logged git -C "$SRC" checkout -f "origin/hyprland-$major_minor" || return 1
        else
            log "No exact pin in hyprpm.toml; using origin/HEAD"
        fi
    fi

    run_logged make -C "$SRC" clean || true
    if ! run_logged nice make -C "$SRC" -j"$(nproc)"; then
        log "make failed; see $LOG"
        return 1
    fi
    cp -f "$SRC/hyprglass.so" "$SO.new" && mv -f "$SO.new" "$SO" || { log "install of $SO failed"; return 1; }
    printf '%s\n' "$want_abi" > "$STAMP"
    log "Built $SO successfully"
}

build_and_load_locked() {
    local lock_fd
    exec {lock_fd}>"$LOCK"
    if ! flock -n "$lock_fd"; then
        log "Another hyprglass build is already running; skipping duplicate run"
        return 0
    fi
    build && load
}

bg_build_with_retries() {
    local lock_fd
    exec {lock_fd}>"$LOCK"
    if ! flock -n "$lock_fd"; then
        log "Another hyprglass build is already running; skipping duplicate run"
        return 0
    fi

    # Rotate large logs so the log stays readable.
    if [[ -f "$LOG" ]] && (( $(stat -c%s "$LOG" 2>/dev/null || echo 0) > 524288 )); then
        mv -f "$LOG" "$LOG.old"
    fi

    local info want_commit want_abi want_ver
    info="$(hypr_info 2>/dev/null || true)"
    IFS=$'\t' read -r want_commit want_abi want_ver <<< "$info"

    # Brief wait so the shell's notification daemon is up at login.
    sleep 3
    notify "Glass effect" "Building liquid glass for Hyprland ${want_ver:-current}..."

    local delays=(0 15 45)
    local attempt=0 d
    for d in "${delays[@]}"; do
        attempt=$((attempt + 1))
        if ((d > 0)); then
            log "Retrying hyprglass build in ${d}s (attempt $attempt/${#delays[@]})"
            sleep "$d"
        fi
        log "Background build attempt $attempt/${#delays[@]}"
        if build && load; then
            log "hyprglass ready after attempt $attempt"
            notify "Glass effect" "Liquid glass is ready for Hyprland ${want_ver:-current}"
            return 0
        fi
    done

    log "hyprglass build failed after ${#delays[@]} attempts"
    notify -u critical "Glass effect failed" "Could not build hyprglass. Check $LOG or run hyprglass.sh build"
    return 1
}

print_status() {
    local info want_commit want_abi want_ver have_stamp
    if info="$(hypr_info)"; then
        IFS=$'\t' read -r want_commit want_abi want_ver <<< "$info"
        echo "Hyprland: ${want_ver:-unknown} (commit $want_commit)"
        echo "ABI:      $want_abi"
    else
        echo "Hyprland: not running / unreachable"
    fi
    if [[ -f "$SO" ]]; then
        echo "Plugin:   $SO ($(stat -c '%s bytes, %y' "$SO" 2>/dev/null | cut -d. -f1))"
    else
        echo "Plugin:   missing ($SO)"
    fi
    have_stamp="$(tr -d '[:space:]' < "$STAMP" 2>/dev/null || true)"
    echo "Stamp:    ${have_stamp:-missing}"
    if [[ -n "${want_commit:-}" ]] && stamp_matches "$want_commit" "$want_abi"; then
        echo "Match:    yes"
    else
        echo "Match:    no"
    fi
    echo "Loaded:"
    if [[ -n "$(plugin_block)" ]]; then
        plugin_block | sed 's/^/  /'
    else
        echo "  (not loaded)"
    fi
    if command -v hyprctl >/dev/null 2>&1; then
        local st
        st="$(hyprctl hyprglass status 2>&1 || true)"
        if [[ -n "$st" && "$st" != *"unknown request"* ]]; then
            echo "Status:"
            printf '%s\n' "$st" | sed 's/^/  /'
        fi
    fi
    echo "Log:      $LOG"
}

case "${1:-}" in
    build)
        FOREGROUND=1
        build_and_load_locked
        exit $?
        ;;
    status)
        print_status
        exit 0
        ;;
esac

info="$(hypr_info 2>/dev/null || true)"
if [[ -z "$info" ]]; then
    log "Hyprland not reachable at startup; skipping"
    exit 1
fi
IFS=$'\t' read -r want_commit want_abi want_ver <<< "$info"

if stamp_matches "$want_commit" "$want_abi" && load; then
    exit 0
fi

# Hyprland was updated, plugin is paused/missing, or first run: rebuild in background with retries.
bg_build_with_retries </dev/null >>"$LOG" 2>&1 &
