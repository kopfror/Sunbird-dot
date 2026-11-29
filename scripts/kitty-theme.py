#!/usr/bin/env python3
"""Sync kitty terminal colours with Sunbird's current palette.

  kitty-theme.py                write ~/.config/kitty/current-theme.conf from
                                ~/.local/state/sunbird/colors.json, ensure
                                kitty.conf includes it, and reload running kitty
  kitty-theme.py --reload-only  ensure include and send SIGUSR1 to running kitty

Only touches colours (current-theme.conf) and adds `include current-theme.conf`
if absent from kitty.conf; all other kitty.conf settings stay untouched.
"""
import json
import os
import re
import signal
import sys


def xdg_config():
    return os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")


def xdg_state():
    return os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local/state")


def render_theme(colors):
    def c(key, fallback):
        val = colors.get(key, "")
        return val if isinstance(val, str) and re.fullmatch(r"#[0-9a-fA-F]{6}", val) else fallback

    bg = c("surface", c("background", "#141725"))
    fg = c("on_surface", c("on_background", "#e6e8f2"))
    pri = c("primary", "#9cb8ff")
    on_pri = c("on_primary", "#0d0f18")
    sec = c("secondary", "#7fd1c7")
    ter = c("tertiary", "#f5b46e")
    err = c("error", "#ff7a85")
    sel_bg = c("primary_container", "#262b40")
    sel_fg = c("on_primary_container", fg)
    sub = c("on_surface_variant", "#b9bed4")
    outline = c("outline", "#7d84a3")
    outline_v = c("outline_variant", "#353b55")
    surf_lowest = c("surface_container_lowest", "#0d0f18")
    surf_low = c("surface_container_low", "#11131e")
    surf_cont = c("surface_container", "#1c2031")
    inv_surf = c("inverse_surface", fg)

    pri_fix = c("primary_fixed", pri)
    pri_dim = c("primary_fixed_dim", pri)
    sec_fix = c("secondary_fixed", sec)
    sec_dim = c("secondary_fixed_dim", sec)
    ter_fix = c("tertiary_fixed", ter)
    ter_dim = c("tertiary_fixed_dim", ter)

    lines = [
        "# Written by Sunbird (scripts/kitty-theme.py). Included by kitty.conf.",
        f"background {bg}",
        f"foreground {fg}",
        f"cursor {pri}",
        f"cursor_text_color {on_pri}",
        f"selection_background {sel_bg}",
        f"selection_foreground {sel_fg}",
        f"url_color {pri}",
        "",
        f"active_border_color {pri}",
        f"inactive_border_color {outline_v}",
        "",
        f"active_tab_foreground {on_pri}",
        f"active_tab_background {pri}",
        f"inactive_tab_foreground {sub}",
        f"inactive_tab_background {surf_cont}",
        f"tab_bar_background {surf_lowest}",
        "",
        f"color0 {surf_low}",
        f"color1 {err}",
        f"color2 {ter}",
        f"color3 {sec}",
        f"color4 {pri}",
        f"color5 {ter_dim}",
        f"color6 {sec_dim}",
        f"color7 {fg}",
        f"color8 {outline}",
        f"color9 {err}",
        f"color10 {ter_fix}",
        f"color11 {sec_fix}",
        f"color12 {pri_fix}",
        f"color13 {ter_fix}",
        f"color14 {pri_dim}",
        f"color15 {inv_surf}",
        "",
    ]
    return "\n".join(lines)


def ensure_include(kitty_dir):
    conf = os.path.join(kitty_dir, "kitty.conf")
    os.makedirs(kitty_dir, exist_ok=True)
    if os.path.isfile(conf):
        try:
            text = open(conf, encoding="utf-8", errors="replace").read()
        except OSError:
            return
        if re.search(r"^\s*(?:glob)?include\s+current-theme\.conf\b", text, re.M):
            return
        sep = "" if (not text or text.endswith("\n")) else "\n"
        with open(conf, "a", encoding="utf-8") as f:
            f.write(f"{sep}\n# Sunbird theme colours (reloaded on SIGUSR1).\ninclude current-theme.conf\n")
    else:
        with open(conf, "w", encoding="utf-8") as f:
            f.write("# Sunbird theme colours (reloaded on SIGUSR1).\ninclude current-theme.conf\n")


def reload_kitty():
    uid = os.getuid()
    reloaded = 0
    try:
        entries = os.listdir("/proc")
    except OSError:
        return 0
    for name in entries:
        if not name.isdigit():
            continue
        pid = int(name)
        try:
            if os.stat(f"/proc/{pid}").st_uid != uid:
                continue
            comm = open(f"/proc/{pid}/comm", encoding="utf-8", errors="replace").read().strip()
            if comm == "kitty":
                os.kill(pid, signal.SIGUSR1)
                reloaded += 1
        except (OSError, ValueError):
            continue
    return reloaded


def main():
    reload_only = "--reload-only" in sys.argv[1:]
    kitty_dir = os.path.join(xdg_config(), "kitty")
    theme_path = os.path.join(kitty_dir, "current-theme.conf")
    colors_path = os.path.join(xdg_state(), "sunbird", "colors.json")

    if not reload_only:
        try:
            raw = json.load(open(colors_path, encoding="utf-8"))
        except (OSError, ValueError) as exc:
            print(f"kitty-theme: cannot read {colors_path}: {exc}", file=sys.stderr)
            return 1
        if isinstance(raw.get("colors"), dict):
            raw = raw["colors"]
        os.makedirs(kitty_dir, exist_ok=True)
        tmp = theme_path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            f.write(render_theme(raw))
        os.replace(tmp, theme_path)

    ensure_include(kitty_dir)
    if "--no-reload" not in sys.argv[1:]:
        reload_kitty()
    return 0


if __name__ == "__main__":
    sys.exit(main())
