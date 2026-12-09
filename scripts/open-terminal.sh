#!/usr/bin/env bash
# Open the terminal chosen in Settings (config.json general.terminal). The choice is a command (kitty) or, from
# Settings > Default apps, an app's menu-entry name (org.gnome.Console): then its command is read from that entry.
t="$(python3 -c 'import json,os;print((json.load(open(os.path.expanduser("~/.config/sunbird/config.json"))).get("general") or {}).get("terminal") or "kitty")' 2>/dev/null)"
t="${t:-kitty}"
if ! command -v "$t" >/dev/null 2>&1; then
    t="$(python3 - "$t" <<'PY'
import os, shlex, sys
name = sys.argv[1].removesuffix(".desktop") + ".desktop"
dirs = [os.path.expanduser("~/.local/share")] + (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")
for d in dirs:
    p = os.path.join(d, "applications", name)
    if os.path.isfile(p):
        for line in open(p, encoding="utf-8", errors="ignore"):
            if line.startswith("Exec="):
                words = [w for w in shlex.split(line[5:].strip()) if not w.startswith("%")]
                print(words[0] if words else "")
                sys.exit()
PY
)"
    command -v "$t" >/dev/null 2>&1 || t=kitty
fi
exec "$t" "$@"
