#!/usr/bin/env bash
# Open the terminal chosen in Settings > Apps (config.json general.terminal).
t="$(python3 -c 'import json,os;print((json.load(open(os.path.expanduser("~/.config/sunbird/config.json"))).get("general") or {}).get("terminal") or "kitty")' 2>/dev/null)"
command -v "${t:-kitty}" >/dev/null 2>&1 || t=kitty
exec "${t:-kitty}" "$@"
