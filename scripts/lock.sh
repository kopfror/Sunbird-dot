#!/usr/bin/env bash
# Sunbird Lock Screen launcher (qylock)
#
# Usage:
#   lock.sh                 Lock with configured theme (default: sunbird-dawn)
#   lock.sh --theme <id>    Lock with specified theme
#   lock.sh --primary <out> Set main screen output (default: $SUNBIRD_LOCK_PRIMARY, Settings > Display > Main screen, eDP-1)
#   lock.sh --list          List available themes
#   lock.sh --check         Dry-run check: verify QML & theme loading without locking
#   lock.sh --preview       Open lock screen in test window (no session lock)
#   lock.sh --help          Show this help message

set -euo pipefail

repo="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
lock_dir="$repo/lockscreen"
config_file="${XDG_CONFIG_HOME:-$HOME/.config}/qylock/theme"

# Timestamped logging helper
log_dir="${XDG_STATE_HOME:-$HOME/.local/state}/sunbird"
mkdir -p "$log_dir"
log_file="$log_dir/lock.log"

log() {
    local ts
    ts="$(date +'%Y-%m-%d %H:%M:%S.%3N' 2>/dev/null || date +'%Y-%m-%d %H:%M:%S')"
    printf '%s [%s:%d] %s\n' "$ts" "${0##*/}" "$$" "$*" | tee -a "$log_file" >&2
}

list_themes() {
    local themes_dir="$lock_dir/themes"
    local found=()
    if [[ -d "$themes_dir" ]]; then
        while IFS= read -r f; do
            local rel="${f#"$themes_dir"/}"
            found+=("${rel%/Main.qml}")
        done < <(find -L "$themes_dir" -mindepth 2 -maxdepth 3 -name "Main.qml" 2>/dev/null | sort)
    fi
    if [[ -d "$HOME/.local/share/qylock/themes" ]]; then
        while IFS= read -r f; do
            local rel="${f#"$HOME/.local/share/qylock/themes"/}"
            found+=("${rel%/Main.qml}")
        done < <(find -L "$HOME/.local/share/qylock/themes" -mindepth 2 -maxdepth 3 -name "Main.qml" 2>/dev/null | sort)
    fi
    # Sunbird's own theme first (it is the default), then the rest A-Z.
    printf '%s\n' "${found[@]}" | sort -u | awk '$0 == "sunbird-dawn" { print; next } { rest[++n] = $0 } END { for (i = 1; i <= n; i++) print rest[i] }'
}

theme=""
preview=0
check_mode=0
# the main screen: Settings > Display > Main screen, else the laptop's own
primary="${SUNBIRD_LOCK_PRIMARY:-$(jq -r '.display.primary // ""' "${XDG_CONFIG_HOME:-$HOME/.config}/sunbird/config.json" 2>/dev/null)}"
primary="${primary:-eDP-1}"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --list|-l)
            list_themes
            exit 0
            ;;
        --theme|-t)
            if [[ $# -lt 2 ]]; then
                echo "lock.sh: --theme requires a theme ID" >&2
                exit 1
            fi
            theme="$2"
            shift 2
            ;;
        --primary|-p)
            if [[ $# -lt 2 ]]; then
                echo "lock.sh: --primary requires an output name" >&2
                exit 1
            fi
            primary="$2"
            shift 2
            ;;
        --check|-c)
            check_mode=1
            shift
            ;;
        --preview|--test)
            preview=1
            shift
            ;;
        --help|-h)
            sed -n '2,12p' "$0" | sed 's/^# *//'
            exit 0
            ;;
        *)
            echo "lock.sh: unknown option: $1" >&2
            echo "Run 'lock.sh --help' for usage." >&2
            exit 1
            ;;
    esac
done

# Resolve theme preference:
# 1. CLI --theme
# 2. ~/.config/qylock/theme
# 3. Settings > Lock (lock.theme in ~/.config/sunbird/config.json)
# 4. Default: sunbird-dawn (Sunbird's own)
if [[ -z "$theme" ]]; then
    if [[ -r "$config_file" ]]; then
        theme="$(cat "$config_file" 2>/dev/null | tr -d '\r\n')"
    fi
fi
if [[ -z "$theme" ]]; then
    theme="$(jq -r '.lock.theme // empty' "${XDG_CONFIG_HOME:-$HOME/.config}/sunbird/config.json" 2>/dev/null || true)"
fi
if [[ -z "$theme" ]]; then
    theme="sunbird-dawn"
fi

# If theme is "clockwork", resolve to "clockwork/orbital"
if [[ "$theme" == "clockwork" ]]; then
    theme="clockwork/orbital"
fi

# Resolve theme path
theme_path=""
for candidate in \
    "$lock_dir/themes/$theme" \
    "$lock_dir/qylock-upstream/themes/$theme" \
    "$HOME/.local/share/qylock/themes/$theme"; do
    if [[ -f "$candidate/Main.qml" ]]; then
        theme_path="$candidate"
        break
    fi
done

if [[ -z "$theme_path" ]]; then
    echo "lock.sh: warning: theme '$theme' not found, falling back to 'sunbird-dawn'" >&2
    for candidate in "$lock_dir/themes/sunbird-dawn" "$lock_dir/qylock-upstream/themes/sunbird-dawn"; do
        if [[ -f "$candidate/Main.qml" ]]; then
            theme="sunbird-dawn"
            theme_path="$candidate"
            break
        fi
    done
fi

if [[ -z "$theme_path" ]]; then
    echo "lock.sh: error: could not resolve any theme path in $lock_dir/themes" >&2
    exit 1
fi

export QS_THEME="$theme"
export QS_THEME_PATH="$theme_path"
export SUNBIRD_LOCK_PRIMARY="$primary"
export QML2_IMPORT_PATH="$lock_dir/imports:${QML2_IMPORT_PATH:-}"
export QML_XHR_ALLOW_FILE_READ=1
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}"
export HOSTNAME="${HOSTNAME:-$(cat /etc/hostname 2>/dev/null || hostname 2>/dev/null || echo "localhost")}"
if command -v fprintd-list >/dev/null 2>&1; then
    export QYLOCK_HAS_FPRINTD=1
else
    export QYLOCK_HAS_FPRINTD=0
fi
export QS_SESSION_ACTIVE=1

# Session info
if [[ -z "${XDG_SESSION_TYPE:-}" ]]; then
    export XDG_SESSION_TYPE="wayland"
fi

session_id="${XDG_SESSION_ID:-}"
if [[ -z "$session_id" ]]; then
    session_id="$(loginctl list-sessions --no-legend 2>/dev/null | awk -v u="$(id -un)" '$3 == u {print $1; exit}')" || true
fi
export XDG_SESSION_ID="${session_id:-1}"

# Cursor themes
export XCURSOR_THEME="${XCURSOR_THEME:-Bibata-Modern-Ice}"
export XCURSOR_SIZE="${XCURSOR_SIZE:-24}"
export HYPRCURSOR_THEME="${HYPRCURSOR_THEME:-$XCURSOR_THEME}"
export HYPRCURSOR_SIZE="${HYPRCURSOR_SIZE:-$XCURSOR_SIZE}"

if [[ "$check_mode" -eq 1 ]]; then
    export QS_TESTING=1
    export QS_CHECK_MODE=1
    export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-wayland;offscreen}"
    log "Starting dry-run check: theme='$theme' ($theme_path), primary='$primary'"
    check_started=$(date +%s%N 2>/dev/null || date +%s)

    set +e
    (
        exec 7>&- 9>&-
        quickshell --log-times -p "$lock_dir/lock_shell.qml" 2>&1 | tee -a "$log_file"
        exit "${PIPESTATUS[0]}"
    )
    rc=$?
    set -e

    check_duration_ms=0
    now=$(date +%s%N 2>/dev/null || date +%s)
    if [[ "$check_started" =~ ^[0-9]+$ ]] && [[ "$now" =~ ^[0-9]+$ ]]; then
        diff_val=$(( now - check_started ))
        if (( ${#check_started} > 10 )); then
            check_duration_ms=$(( diff_val / 1000000 ))
        else
            check_duration_ms=$(( diff_val * 1000 ))
        fi
    fi

    if [[ "$rc" -eq 0 ]]; then
        log "Dry-run check PASSED for theme '$theme' (${check_duration_ms}ms)"
        exit 0
    else
        log "Dry-run check FAILED for theme '$theme' with exit code $rc (${check_duration_ms}ms)"
        exit "$rc"
    fi
fi

if [[ "$preview" -eq 1 ]] || [[ "${QS_TESTING:-0}" == "1" ]]; then
    export QS_TESTING=1
    export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-wayland;offscreen}"
    log "Opening Sunbird lock screen preview with theme: $QS_THEME (primary: $SUNBIRD_LOCK_PRIMARY)"
    exec quickshell --log-times -p "$lock_dir/lock_shell.qml"
fi

log "Lock request initiated: theme='$QS_THEME' primary='$SUNBIRD_LOCK_PRIMARY' session='$session_id'"
log "Theme path: $QS_THEME_PATH"

# Process-global lock guard to prevent racing multiple locker clients
runtime_dir="${XDG_RUNTIME_DIR:-/tmp}"
guard_file="$runtime_dir/sunbird-lock-${UID:-$(id -u)}.${session_id:-1}.lock"
if ! exec 9>"$guard_file"; then
    log "error: cannot open launch guard $guard_file"
    exit 1
fi
if ! flock -n 9; then
    log "notice: another lock screen client is already active (guard $guard_file busy)"
    exit 0
fi
log "Launch guard acquired on $guard_file"

proof_helper="$lock_dir/proof.sh"
proof_token=""
cleanup_proof() {
    if [[ -n "$proof_token" && -x "$proof_helper" ]]; then
        log "Cleaning up proof token for session $session_id"
        "$proof_helper" retire "$proof_token" "$session_id" >/dev/null 2>&1 || true
    fi
}
trap cleanup_proof EXIT

session_alive() {
    local state
    state="$(loginctl show-session "$session_id" -p State --value 2>/dev/null)" || return 1
    [[ $state == active || $state == online ]]
}

# Kill other lockers
killall -9 hyprlock swaylock wlogout 2>/dev/null || true

# Execution loop with backoff
short_failures=0
backoff=1
if ! session_alive; then
    log "Session $session_id is not alive; aborting lock"
    exit 0
fi

while :; do
    if [[ -r /proc/sys/kernel/random/uuid ]]; then
        proof_token="$(< /proc/sys/kernel/random/uuid)"
    else
        proof_token="$(head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')"
    fi
    export QYLOCK_PROOF_TOKEN="$proof_token"

    if [[ -x "$proof_helper" ]]; then
        "$proof_helper" begin "$proof_token" "$session_id" || true
    fi

    log "Starting quickshell lock surface: theme=$QS_THEME"
    attempt_started=$(date +%s%N 2>/dev/null || date +%s)

    set +e
    (
        exec 7>&- 9>&-
        quickshell --log-times -p "$lock_dir/lock_shell.qml" 2>&1 | tee -a "$log_file"
        exit "${PIPESTATUS[0]}"
    )
    rc=$?
    set -e

    now=$(date +%s%N 2>/dev/null || date +%s)
    lifetime_ms=0
    if [[ "$attempt_started" =~ ^[0-9]+$ ]] && [[ "$now" =~ ^[0-9]+$ ]]; then
        diff_val=$(( now - attempt_started ))
        if (( ${#attempt_started} > 10 )); then
            lifetime_ms=$(( diff_val / 1000000 ))
        else
            lifetime_ms=$(( diff_val * 1000 ))
        fi
    fi

    log "Quickshell exited with code $rc (lifetime: ${lifetime_ms}ms)"

    if [[ -x "$proof_helper" ]]; then
        "$proof_helper" retire "$proof_token" "$session_id" >/dev/null 2>&1 || true
    fi
    proof_token=""

    if ! session_alive; then
        log "Session $session_id is no longer active; exiting lock loop"
        exit 0
    fi

    if (( rc == 0 )); then
        log "Lock screen unlocked cleanly (rc=0)"
        exit 0
    fi

    log "WARNING: Lock screen app died or exited with error (rc=$rc)"

    # Fall back to default sunbird-dawn theme if custom theme repeatedly failed
    if (( short_failures >= 1 )) && [[ "$QS_THEME" != "sunbird-dawn" ]]; then
        log "Falling back to default 'sunbird-dawn' theme on retry for stability"
        export QS_THEME="sunbird-dawn"
        export QS_THEME_PATH="$lock_dir/themes/sunbird-dawn"
    fi

    if (( lifetime_ms >= 2000 )); then
        short_failures=0
        backoff=1
        sleep 0.1
        continue
    fi

    short_failures=$((short_failures + 1))
    if (( short_failures < 3 )); then
        sleep 0.1
        continue
    fi

    log "Lock client failed repeatedly (failures=$short_failures); retrying in ${backoff}s"
    sleep "$backoff"
    (( backoff < 10 )) && backoff=$((backoff * 2))
    (( backoff > 10 )) && backoff=10
done
