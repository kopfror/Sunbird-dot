#!/usr/bin/env python3
"""Named colour themes for Sunbird (Settings > Appearance > Colour theme).

  palette.py list            JSON [{id, name, swatch:[...]}] for the Settings page
  palette.py apply <id>      write ~/.local/state/sunbird/colors.json (+ window
                             borders) from that theme
  palette.py apply wallpaper go back to wallpaper colours (runs apply-colors.sh)

Each theme is its well-known palette mapped onto the Material colour roles the
shell reads (Theme.qml), so the bar, settings, launcher, notifications and the
window borders all follow it.
"""
import json
import os
import subprocess
import sys

HOME = os.path.expanduser("~")
OUT = os.path.join(HOME, ".local/state/sunbird/colors.json")
BORDERS = os.path.join(HOME, ".config/sunbird/hypr-colors.lua")
REPO = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))

# crust/mantle/base = darkest backgrounds, s0..s2 = raised surfaces,
# text/sub = foregrounds, ov = outlines, a1/a2/a3 = accents, red = errors.
THEMES = {
    # Sunbird's own themes (first in the list; "sunbird" is the default)
    "sunbird": dict(name="Sunbird", crust="#0d0f18", mantle="#11131e", base="#141725",
        s0="#1c2031", s1="#262b40", s2="#353b55", text="#e6e8f2", sub="#b9bed4", ov="#7d84a3",
        a1="#9cb8ff", a2="#7fd1c7", a3="#f5b46e", red="#ff7a85"),
    "sunbird-dawn": dict(name="Sunbird Dawn", crust="#110e12", mantle="#161217", base="#1b161c",
        s0="#231e23", s1="#2e282e", s2="#3d353d", text="#eae0e7", sub="#d0c3cd", ov="#988e97",
        a1="#e7b6f0", a2="#d6c0d6", a3="#f5b7b1", red="#ffb4ab"),
    "sunbird-night": dict(name="Sunbird Night", crust="#05060c", mantle="#080a12", base="#0b0e18",
        s0="#121626", s1="#1a1f33", s2="#262c45", text="#dfe4f5", sub="#a9b0cc", ov="#66708f",
        a1="#7f9cff", a2="#9b8cff", a3="#ffc074", red="#ff6b7a"),
    "sunbird-light": dict(name="Sunbird Light", light=True, crust="#ffffff", mantle="#f7f8fc", base="#f1f3f9",
        s0="#e6e9f3", s1="#dde1ee", s2="#cdd3e4", text="#1a1d2b", sub="#454b63", ov="#7a819c",
        a1="#3456c8", a2="#2f8a80", a3="#b8640f", red="#c62f3d"),
    "catppuccin": dict(name="Catppuccin Mocha", crust="#11111b", mantle="#181825", base="#1e1e2e",
        s0="#313244", s1="#45475a", s2="#585b70", text="#cdd6f4", sub="#bac2de", ov="#7f849c",
        a1="#cba6f7", a2="#89b4fa", a3="#f5c2e7", red="#f38ba8"),
    "tokyonight": dict(name="Tokyo Night", crust="#15161e", mantle="#16161e", base="#1a1b26",
        s0="#24283b", s1="#292e42", s2="#414868", text="#c0caf5", sub="#a9b1d6", ov="#565f89",
        a1="#7aa2f7", a2="#bb9af7", a3="#7dcfff", red="#f7768e"),
    "gruvbox": dict(name="Gruvbox", crust="#1d2021", mantle="#1d2021", base="#282828",
        s0="#32302f", s1="#3c3836", s2="#504945", text="#ebdbb2", sub="#d5c4a1", ov="#928374",
        a1="#fabd2f", a2="#83a598", a3="#fe8019", red="#fb4934"),
    "nord": dict(name="Nord", crust="#242933", mantle="#2a303c", base="#2e3440",
        s0="#3b4252", s1="#434c5e", s2="#4c566a", text="#eceff4", sub="#d8dee9", ov="#7b88a1",
        a1="#88c0d0", a2="#81a1c1", a3="#b48ead", red="#bf616a"),
    "dracula": dict(name="Dracula", crust="#191a21", mantle="#21222c", base="#282a36",
        s0="#343746", s1="#44475a", s2="#565869", text="#f8f8f2", sub="#e2e2dc", ov="#6272a4",
        a1="#bd93f9", a2="#ff79c6", a3="#8be9fd", red="#ff5555"),
    "rosepine": dict(name="Rosé Pine", crust="#13111e", mantle="#16141f", base="#191724",
        s0="#1f1d2e", s1="#26233a", s2="#403d52", text="#e0def4", sub="#908caa", ov="#6e6a86",
        a1="#c4a7e7", a2="#ebbcba", a3="#9ccfd8", red="#eb6f92"),
    "everforest": dict(name="Everforest", crust="#1e2326", mantle="#232a2e", base="#2d353b",
        s0="#343f44", s1="#3d484d", s2="#475258", text="#d3c6aa", sub="#c5b89a", ov="#859289",
        a1="#a7c080", a2="#7fbbb3", a3="#dbbc7f", red="#e67e80"),
    "kanagawa": dict(name="Kanagawa", crust="#16161d", mantle="#181820", base="#1f1f28",
        s0="#2a2a37", s1="#363646", s2="#54546d", text="#dcd7ba", sub="#c8c093", ov="#727169",
        a1="#7e9cd8", a2="#957fb8", a3="#ffa066", red="#e82424"),
    "onedark": dict(name="One Dark", crust="#1b1f27", mantle="#21252b", base="#282c34",
        s0="#2c313a", s1="#3e4451", s2="#4b5263", text="#dcdfe4", sub="#abb2bf", ov="#5c6370",
        a1="#61afef", a2="#c678dd", a3="#98c379", red="#e06c75"),
    "solarized": dict(name="Solarized Dark", crust="#001e26", mantle="#00252f", base="#002b36",
        s0="#073642", s1="#0a4250", s2="#2c5763", text="#eee8d5", sub="#93a1a1", ov="#586e75",
        a1="#268bd2", a2="#2aa198", a3="#b58900", red="#dc322f"),
}


def mix(a, b, t):
    a = [int(a[i:i + 2], 16) for i in (1, 3, 5)]
    b = [int(b[i:i + 2], 16) for i in (1, 3, 5)]
    return "#%02x%02x%02x" % tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def roles(p):
    r = {
        "background": p["base"], "on_background": p["text"],
        "surface": p["base"], "on_surface": p["text"],
        "surface_dim": p["crust"], "surface_bright": p["s1"],
        "surface_container_lowest": p["crust"], "surface_container_low": p["mantle"],
        "surface_container": p["s0"], "surface_container_high": p["s1"],
        "surface_container_highest": p["s2"],
        "surface_variant": p["s1"], "on_surface_variant": p["sub"],
        "outline": p["ov"], "outline_variant": p["s2"],
        "inverse_surface": p["text"], "inverse_on_surface": p["base"],
        "inverse_primary": mix(p["a1"], p["base"], 0.4),
        "surface_tint": p["a1"], "shadow": "#000000", "scrim": "#000000",
        "source_color": p["a1"],
        "error": p["red"], "on_error": p["crust"],
        "error_container": mix(p["red"], p["base"], 0.7), "on_error_container": mix(p["red"], p["text"], 0.5),
    }
    for role, key in (("primary", "a1"), ("secondary", "a2"), ("tertiary", "a3")):
        c = p[key]
        r[role] = c
        r["on_" + role] = p["crust"]
        r[role + "_container"] = mix(c, p["base"], 0.7)
        r["on_" + role + "_container"] = mix(c, p["text"], 0.5)
        r[role + "_fixed"] = mix(c, p["text"], 0.3)
        r[role + "_fixed_dim"] = c
        r["on_" + role + "_fixed"] = p["crust"]
        r["on_" + role + "_fixed_variant"] = mix(c, p["base"], 0.6)
    r["_mode"] = "light" if p.get("light") else "dark"
    if p.get("light"):           # on a light theme the "on" colours are white, shadows soft
        for role in ("primary", "secondary", "tertiary", "error"):
            r["on_" + role] = "#ffffff"
        r["shadow"] = r["scrim"] = "#1a1d2b"
    return r


def write_borders(r):
    lua = ('hl.config({ general = { col = {\n'
           '    active_border = { colors = { "rgba(%see)", "rgba(%see)" }, angle = 45 },\n'
           '    inactive_border = "rgba(%s99)",\n} } })\n') % (
        r["primary"][1:], r["tertiary"][1:], r["outline_variant"][1:])
    os.makedirs(os.path.dirname(BORDERS), exist_ok=True)
    open(BORDERS, "w").write("-- Written by Sunbird (scripts/palette.py).\n" + lua)
    subprocess.run(["hyprctl", "eval", lua], capture_output=True)


def config_mode():
    """Colour mode from Settings (appearance.mode), "dark" when unset."""
    try:
        a = json.load(open(os.path.join(HOME, ".config/sunbird/config.json"))).get("appearance") or {}
        return "light" if a.get("mode") == "light" else "dark"
    except (OSError, ValueError, AttributeError):
        return "dark"


def apply(tid):
    if tid in ("", "wallpaper"):
        subprocess.run([os.path.join(REPO, "scripts/apply-colors.sh"), config_mode()])
        return "ok"
    p = THEMES.get(tid)
    if not p:
        return "error: unknown theme " + tid
    r = roles(p)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    tmp = OUT + ".tmp"
    json.dump(r, open(tmp, "w"), indent=1)
    os.replace(tmp, OUT)
    write_borders(r)
    subprocess.run(["python3", os.path.join(REPO, "scripts/kitty-theme.py")], capture_output=True)
    # Apps outside the shell: dark mode for GTK/Qt (same as apply-colors.sh).
    light = bool(p.get("light"))
    subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "color-scheme",
                    "prefer-light" if light else "prefer-dark"], capture_output=True)
    subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "gtk-theme",
                    "Adwaita" if light else "Adwaita-dark"], capture_output=True)
    return "ok"


if __name__ == "__main__":
    if len(sys.argv) == 2 and sys.argv[1] == "list":
        json.dump([{"id": k, "name": v["name"], "swatch": [v["base"], v["a1"], v["a2"], v["a3"], v["text"]]}
                   for k, v in THEMES.items()], sys.stdout)
    elif len(sys.argv) == 3 and sys.argv[1] == "apply":
        print(apply(sys.argv[2]))
    else:
        print(__doc__)
        sys.exit(2)
