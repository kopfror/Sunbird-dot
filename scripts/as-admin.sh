#!/usr/bin/env bash
# Runs one command as the administrator, asking for the password in Sunbird's own password window (polkit), and
# says first, in plain words, what it is for (the window shows it).
#   as-admin.sh "Title" "What it does, in a sentence" -- command args...
# Exit codes are pkexec's: 126 = the password window was cancelled, 127 = not allowed / no password window.
title="${1:-}"; detail="${2:-}"
shift 2 || exit 2
[[ "${1:-}" == "--" ]] && shift
[[ $# -gt 0 ]] || { echo "usage: as-admin.sh TITLE DETAIL -- command..." >&2; exit 2; }
f="${XDG_RUNTIME_DIR:-/tmp}/sunbird-auth-reason.json"
python3 -c 'import json,sys,time; json.dump({"title": sys.argv[1], "detail": sys.argv[2], "time": time.time()}, open(sys.argv[3], "w"))' \
    "$title" "$detail" "$f" 2>/dev/null
exec pkexec "$@"
