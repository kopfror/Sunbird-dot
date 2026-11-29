#!/usr/bin/env python3
"""System date/time and language for Settings > Date & Time.

  system-settings.py get                JSON {ntp, timezone, timezones, locales, lang, region}
  system-settings.py set ntp on|off
  system-settings.py set timezone Area/City
  system-settings.py set lang  xx_YY.UTF-8      (interface language, LANG)
  system-settings.py set region xx_YY.UTF-8     (dates, numbers, money, units)

Changes go through timedatectl / localectl, so the system asks for the user's
password in its own dialog (polkit). Language changes apply at the next login.
"""
import json
import subprocess
import sys

REGION_VARS = ["LC_TIME", "LC_NUMERIC", "LC_MONETARY", "LC_MEASUREMENT", "LC_PAPER"]


def out(*cmd):
    return subprocess.run(cmd, capture_output=True, text=True).stdout


def locale_assignments():
    vals = {}
    for line in out("localectl", "status").splitlines():
        line = line.strip()
        if line.startswith("System Locale:"):
            line = line.split(":", 1)[1].strip()
        if "=" in line and line.split("=", 1)[0].isupper():
            k, v = line.split("=", 1)
            vals[k] = v
    return vals


def installed_locales():
    names = []
    for l in out("locale", "-a").split():
        if l.lower().endswith((".utf8", ".utf-8")):
            names.append(l.split(".")[0] + ".UTF-8")
    return sorted(set(names))


def get():
    props = dict(l.split("=", 1) for l in out("timedatectl", "show").splitlines() if "=" in l)
    loc = locale_assignments()
    return {
        "ntp": props.get("NTP") == "yes",
        "timezone": props.get("Timezone", ""),
        "timezones": out("timedatectl", "list-timezones").split(),
        "locales": installed_locales(),
        "lang": loc.get("LANG", ""),
        "region": loc.get("LC_TIME", loc.get("LANG", "")),
    }


def run(*cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    return "ok" if r.returncode == 0 else "error: " + (r.stderr or r.stdout).strip()


def set_(what, value):
    if what == "ntp":
        return run("timedatectl", "set-ntp", "true" if value == "on" else "false")
    if what == "timezone":
        return run("timedatectl", "set-timezone", value)
    if what in ("lang", "region"):
        loc = locale_assignments()
        if what == "lang":
            loc["LANG"] = value
        else:
            for k in REGION_VARS:
                loc[k] = value
        return run("localectl", "set-locale", *["%s=%s" % kv for kv in loc.items()])
    return "error: unknown setting " + what


if __name__ == "__main__":
    if len(sys.argv) == 2 and sys.argv[1] == "get":
        json.dump(get(), sys.stdout)
    elif len(sys.argv) == 4 and sys.argv[1] == "set":
        print(set_(sys.argv[2], sys.argv[3]))
    else:
        print(__doc__)
        sys.exit(2)
