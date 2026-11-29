#!/usr/bin/env python3
"""Colour Papirus folder icons to match Sunbird's theme colour (no sudo).

Builds a small user icon theme, ~/.local/share/icons/Papirus-Sunbird, that
inherits Papirus-Dark and only overrides the folder icons: each one points to
the Papirus folder colour closest to the theme's primary colour
(~/.local/state/sunbird/colors.json). Then makes it the GTK icon theme.
Run after the colours change (matugen post_hook), or by hand:

    folder-color.py            # pick from the theme
    folder-color.py teal       # force a Papirus colour
"""
import colorsys
import json
import os
import re
import shutil
import subprocess
import sys
import time

SRC = "/usr/share/icons/Papirus"
HOME = os.path.expanduser("~")
DST = os.path.join(HOME, ".local/share/icons/Papirus-Sunbird")
COLORS = os.path.join(HOME, ".local/state/sunbird/colors.json")
# Hatter (github.com/Mibea/Hatter, GPL-3): when it is present, the file
# manager icons (folders + file types) come from it, folders recoloured to the
# theme colour; app icons stay Papirus.
HATTER = next((p for p in (
    os.path.join(os.environ.get("XDG_DATA_HOME", os.path.join(HOME, ".local/share")), "sunbird/Hatter/Hatter/scalable"),
    os.path.join(HOME, "sources/Hatter/Hatter/scalable"),
) if os.path.isdir(p)), "")

# Approximate look of each Papirus folder colour.
PAPIRUS = {
    "blue": "#5294e2", "cyan": "#00bcd4", "darkcyan": "#45abb7", "teal": "#16a085",
    "green": "#66bb6a", "yellow": "#ffc107", "orange": "#ff9800",
    "deeporange": "#ff5722", "red": "#e53935", "carmine": "#a30002",
    "pink": "#f06292", "magenta": "#ca71df", "violet": "#7e57c2",
    "indigo": "#5c6bc0", "brown": "#8d6e63", "paleorange": "#eeca8f",
    "palebrown": "#d1bfae", "grey": "#8e8e8e", "bluegrey": "#607d8b",
    "nordic": "#81a1c1",
}


def hls(hexc):
    h = hexc.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return colorsys.rgb_to_hls(r, g, b)


def nearest(hexc):
    h, l, s = hls(hexc)
    best, score = "blue", 9.0
    for name, ph in PAPIRUS.items():
        h2, l2, s2 = hls(ph)
        dh = min(abs(h - h2), 1 - abs(h - h2))
        d = dh * 3 + abs(s - s2) * 0.8 + abs(l - l2) * 0.6
        if d < score:
            best, score = name, d
    return best


def build(color):
    os.makedirs(DST, exist_ok=True)
    with open(os.path.join(SRC, "index.theme")) as f:
        idx = f.read()
    idx = idx.replace("Name=Papirus", "Name=Papirus-Sunbird", 1)
    lines = [("Inherits=Papirus-Dark,breeze-dark,hicolor" if l.startswith("Inherits=") else l)
             for l in idx.splitlines()]
    with open(os.path.join(DST, "index.theme"), "w") as f:
        f.write("\n".join(lines) + "\n")
    for size in os.listdir(SRC):
        places = os.path.join(SRC, size, "places")
        if not os.path.isdir(places):
            continue
        out = os.path.join(DST, size, "places")
        os.makedirs(out, exist_ok=True)
        for old in os.listdir(out):
            os.remove(os.path.join(out, old))
        for name in os.listdir(places):
            path = os.path.join(places, name)
            if not os.path.islink(path):
                continue
            target = os.readlink(path)
            if "-blue" not in target:
                continue
            new = target.replace("-blue", "-" + color, 1)
            if os.path.exists(os.path.join(places, new)):
                os.symlink(os.path.join(places, new), os.path.join(out, name))
    subprocess.run(["gtk-update-icon-cache", "-q", "-f", "-t", DST],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    apply_theme()


# libadwaita's named accent colours (org.gnome.desktop.interface accent-color),
# applied live by GTK apps.
ACCENTS = {"blue": "#3584e4", "teal": "#2190a4", "green": "#3a944a", "yellow": "#c88800",
           "orange": "#ed5b00", "red": "#e62d42", "pink": "#d56199", "purple": "#9141ac",
           "slate": "#6f8396"}


def set_accent(theme_hex):
    h, l, s = hls(theme_hex)
    if s < 0.15:
        best = "slate"
    else:
        best = min(ACCENTS, key=lambda n: min(abs(h - hls(ACCENTS[n])[0]), 1 - abs(h - hls(ACCENTS[n])[0]))
                   if n != "slate" else 9)
    subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "accent-color", best],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return best


def apply_theme():
    """Select the theme; flip it off and on so open apps (Nautilus) reload the
    icons right away instead of on their next start."""
    def gs(v):
        subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "icon-theme", v],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    gs("Papirus-Dark")
    time.sleep(0.3)
    gs("Papirus-Sunbird")


def recolor_svg(text, theme_hex):
    """Move every blue in the SVG to the theme hue, keeping its light/dark."""
    th, tl, ts = hls(theme_hex)

    def swap(m):
        h, l, sat = hls(m.group(0))
        if sat < 0.25 or not (0.53 < h < 0.70):     # not one of the blues
            return m.group(0)
        r, g, b = colorsys.hls_to_rgb(th, l, max(0.35, min(0.9, ts * 0.9 + sat * 0.2)))
        return "#%02x%02x%02x" % (round(r * 255), round(g * 255), round(b * 255))

    return re.sub(r"#[0-9a-fA-F]{6}\b", swap, text)


def build_hatter(theme_hex):
    if os.path.isdir(DST):
        shutil.rmtree(DST)
    os.makedirs(DST)
    with open(os.path.join(DST, "index.theme"), "w") as f:
        f.write("[Icon Theme]\nName=Papirus-Sunbird\nComment=Papirus apps + Hatter files and folders (Sunbird)\n"
                "Inherits=Papirus-Dark,breeze-dark,hicolor\n"
                "Directories=scalable/places,scalable/mimetypes\n\n"
                "[scalable/places]\nContext=Places\nSize=64\nMinSize=8\nMaxSize=512\nType=Scalable\n\n"
                "[scalable/mimetypes]\nContext=MimeTypes\nSize=64\nMinSize=8\nMaxSize=512\nType=Scalable\n")
    for sub in ("places", "mimetypes"):
        src = os.path.join(HATTER, sub)
        out = os.path.join(DST, "scalable", sub)
        os.makedirs(out)
        for name in os.listdir(src):
            path = os.path.join(src, name)
            # Folders (places) and the folder mime icons Nautilus actually uses
            # (inode-directory) get the theme colour; other file types keep theirs.
            tint = ("folder" in name or "directory" in name or
                    (sub == "places" and (name.startswith("user-") or name.startswith("default-"))))
            if tint:
                real = os.path.realpath(path)
                if os.path.isfile(real):
                    with open(real) as f:
                        data = recolor_svg(f.read(), theme_hex)
                    with open(os.path.join(out, name), "w") as f:
                        f.write(data)
                    continue
            os.symlink(os.path.realpath(path), os.path.join(out, name))
    subprocess.run(["gtk-update-icon-cache", "-q", "-f", "-t", DST],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    apply_theme()


def main():
    # --hex COLOUR: Hatter folders in one fixed colour (not the theme's).
    if len(sys.argv) == 3 and sys.argv[1] == "--hex":
        if HATTER and os.path.isdir(HATTER):
            build_hatter(sys.argv[2])
            print("hatter fixed", sys.argv[2])
        else:                               # no Hatter icons: Papirus folders, nearest colour
            build(nearest(sys.argv[2]))
            print("papirus", nearest(sys.argv[2]))
        return
    if len(sys.argv) == 1 and HATTER and os.path.isdir(HATTER):
        try:
            with open(COLORS) as f:
                primary = json.load(f)["primary"]
            build_hatter(primary)
            print("hatter, accent", set_accent(primary))
            return
        except Exception as e:
            print("hatter failed:", e, file=sys.stderr)
    if len(sys.argv) > 1:
        color = sys.argv[1]
    else:
        try:
            with open(COLORS) as f:
                color = nearest(json.load(f)["primary"])
        except Exception:
            color = "blue"
    if color not in PAPIRUS:
        sys.exit(f"unknown colour {color}; one of: {', '.join(PAPIRUS)}")
    build(color)
    print(color)


if __name__ == "__main__":
    main()
