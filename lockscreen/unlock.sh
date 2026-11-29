#!/usr/bin/env bash
# Sunbird in-session lock — unlock transaction helper
set -euo pipefail

session_id="${XDG_SESSION_ID:-}"
if [[ -z "$session_id" ]]; then
    session_id="$(loginctl list-sessions --no-legend 2>/dev/null | awk -v u="$(id -un)" '$3 == u {print $1; exit}')" || true
fi
session_id="${session_id:-1}"

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
proof_helper="$DIR/proof.sh"
token="${QYLOCK_PROOF_TOKEN:-}"

if [[ -x "$proof_helper" && -n "$token" && -n "$session_id" ]]; then
    "$proof_helper" clear "$token" "$session_id" >/dev/null 2>&1 || true
fi

if [[ -n "$session_id" ]]; then
    loginctl unlock-session "$session_id" 2>/dev/null || true
else
    loginctl unlock-session 2>/dev/null || true
fi

if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || [[ "${XDG_CURRENT_DESKTOP:-}" =~ [Hh]yprland ]]; then
    if command -v hyprctl >/dev/null 2>&1; then
        hyprctl keyword misc:allow_session_lock_restore 1 >/dev/null 2>&1 || true
    fi
fi

exit 0
