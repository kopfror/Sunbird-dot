#!/usr/bin/env python3
"""Sunbird channel logo: a sunbird whose raised wing is a rising sun.

Original vector drawing (no traced artwork):
- wing = fan of feathers radiating like sun rays (amber -> coral -> rose)
- body = the iridescent teal/blue/violet of the real Palestinian sunbird, long curved beak
- orange chest tuft (the male's real orange-yellow tufts)
- ring of olive leaves, after the keffiyeh's olive-leaf band

Writes promo/youtube/logo-sunwing-800.png (+ .svg and a preview sheet).
"""
import math, subprocess, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "promo" / "youtube"

BG0, BG1, BG2 = "#1b2556", "#0c132f", "#060a1d"


def P(x, y):
    return f"{x:.1f} {y:.1f}"


def feather(bx, by, ang, length, width):
    """Rounded wing feather from base (bx,by) pointing at angle ang (deg, SVG coords)."""
    a = math.radians(ang)
    dx, dy = math.cos(a), math.sin(a)
    nx, ny = -dy, dx
    def pt(t, s):
        return P(bx + dx * length * t + nx * width * s, by + dy * length * t + ny * width * s)
    return (f"M {P(bx, by)} C {pt(0.25, 0.9)} {pt(0.65, 1.0)} {pt(0.86, 1.0)} "
            f"C {pt(0.98, 1.0)} {pt(1.0, 0.55)} {pt(1.0, 0)} "
            f"C {pt(1.0, -0.55)} {pt(0.98, -1.0)} {pt(0.86, -1.0)} "
            f"C {pt(0.65, -1.0)} {pt(0.25, -0.9)} {P(bx, by)} Z")


def olive_ring(cx, cy, r, n, size):
    out = []
    for i in range(n):
        t = 360 * i / n
        a = math.radians(t)
        x, y = cx + r * math.cos(a), cy + r * math.sin(a)
        tilt = t + 90 + (28 if i % 2 else -28)  # leaves lean alternately, like a woven band
        out.append(f'<ellipse cx="{x:.1f}" cy="{y:.1f}" rx="{size:.1f}" ry="{size * 0.42:.1f}" '
                   f'transform="rotate({tilt:.1f} {x:.1f} {y:.1f})"/>')
    return "\n    ".join(out)


def svg():
    # wing fan: base at the shoulder; equal-length rounded feathers -> outline is a sun disc
    bx, by = 372, 402
    fan = [(-122, 236), (-104, 252), (-86, 260), (-68, 262), (-50, 258), (-32, 248), (-14, 232)]
    feathers = "\n    ".join(f'<path d="{feather(bx, by, a, l, 38)}"/>' for a, l in fan)

    body = ("M 250 313 "
            "C 280 312 302 330 306 356 "        # back of head
            "C 310 376 330 392 360 404 "        # nape into back
            "C 420 430 460 500 478 556 "        # back down to tail base
            "L 524 664 L 501 634 L 478 676 "    # forked tail
            "L 444 592 "
            "C 400 590 340 560 300 510 "        # belly
            "C 270 472 250 440 236 410 "        # chest to throat
            "C 212 396 204 370 210 352 "        # chin and face
            "C 216 328 230 314 250 313 Z")      # forehead
    beak = "M 214 346 C 170 352 128 384 92 452 C 134 398 172 370 214 366 Z"
    lattice = "".join(f'<line x1="{bx - 120 + k * 26}" y1="{by - 120}" x2="{bx + 120 + k * 26}" y2="{by + 120}"/>'
                      f'<line x1="{bx + 120 - k * 26}" y1="{by - 120}" x2="{bx - 120 - k * 26}" y2="{by + 120}"/>'
                      for k in range(-9, 10))
    tuft = "M 316 486 C 306 466 314 444 340 428 C 336 446 342 460 356 470 C 342 472 328 478 316 486 Z"

    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="800" height="800" viewBox="0 0 800 800">
<defs>
  <radialGradient id="bg" cx="50%" cy="45%" r="65%">
    <stop offset="0" stop-color="{BG0}"/><stop offset="0.6" stop-color="{BG1}"/><stop offset="1" stop-color="{BG2}"/>
  </radialGradient>
  <radialGradient id="sun" gradientUnits="userSpaceOnUse" cx="{bx}" cy="{by}" r="300">
    <stop offset="0.15" stop-color="#ffe7a0"/><stop offset="0.45" stop-color="#f7b25e"/>
    <stop offset="0.75" stop-color="#ef8065"/><stop offset="1" stop-color="#d45a7e"/>
  </radialGradient>
  <radialGradient id="glow" gradientUnits="userSpaceOnUse" cx="{bx}" cy="{by - 60}" r="330">
    <stop offset="0" stop-color="#f7b25e" stop-opacity="0.18"/><stop offset="1" stop-color="#f7b25e" stop-opacity="0"/>
  </radialGradient>
  <linearGradient id="iri" gradientUnits="userSpaceOnUse" x1="230" y1="400" x2="640" y2="620">
    <stop offset="0" stop-color="#3fe0c0"/><stop offset="0.38" stop-color="#3a8ee8"/>
    <stop offset="0.75" stop-color="#6a4fe0"/><stop offset="1" stop-color="#9b5ad8"/>
  </linearGradient>
  <linearGradient id="beak" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0" stop-color="#1d2a5c"/><stop offset="1" stop-color="#2b3d7a"/>
  </linearGradient>
  <linearGradient id="tuft" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#ffd166"/><stop offset="1" stop-color="#ff7a3d"/>
  </linearGradient>
  <clipPath id="core"><circle cx="{bx}" cy="{by}" r="92"/></clipPath>
  <filter id="sh" x="-20%" y="-20%" width="140%" height="140%">
    <feDropShadow dx="0" dy="10" stdDeviation="14" flood-color="#03050f" flood-opacity="0.55"/>
  </filter>
</defs>
<rect width="800" height="800" fill="url(#bg)"/>
<circle cx="{bx + 42}" cy="{by - 52}" r="330" fill="url(#glow)"/>
<g fill="#f7b25e" opacity="0.7">
    {olive_ring(400, 400, 352, 48, 12)}
</g>
<circle cx="400" cy="400" r="331" fill="none" stroke="#f7b25e" stroke-opacity="0.35" stroke-width="2.5"/>
<circle cx="400" cy="400" r="373" fill="none" stroke="#f7b25e" stroke-opacity="0.35" stroke-width="2.5"/>
<g filter="url(#sh)" transform="translate(402 430) scale(1.07) translate(-360 -428)">
  <g fill="url(#sun)" stroke="{BG1}" stroke-width="7" stroke-linejoin="round">
    {feathers}
  </g>
  <circle cx="{bx}" cy="{by}" r="96" fill="#ffe9a8"/>
  <g clip-path="url(#core)" stroke="#e8a85a" stroke-width="2.6" stroke-opacity="0.42">{lattice}</g>
  <circle cx="{bx}" cy="{by}" r="96" fill="none" stroke="{BG1}" stroke-width="7"/>
  <path d="{beak}" fill="#dfe4ff"/>
  <path d="{body}" fill="url(#iri)" stroke="{BG1}" stroke-width="7" stroke-linejoin="round"/>
</g>
</svg>'''


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    src = OUT / "logo-sunwing.svg"
    png = OUT / "logo-sunwing-800.png"
    src.write_text(svg())
    subprocess.run(["rsvg-convert", "-w", "800", "-o", str(png), str(src)], check=True)
    # preview: circle crop at 300 px, 88 px and 40 px (sizes YouTube really shows)
    sheet = Path(sys.argv[1]) if len(sys.argv) > 1 else OUT / "logo-sunwing-preview.png"
    circ = ["(", str(png), "(", "-size", "800x800", "xc:black", "-fill", "white", "-draw", "circle 400,400 400,0", ")",
            "-alpha", "off", "-compose", "copy_opacity", "-composite", "-compose", "over",
            "-background", "#ffffff", "-flatten", "+write", "mpr:c", "+delete", ")"]
    subprocess.run(["magick", *circ,
                    "(", "mpr:c", "-resize", "300x", ")",
                    "(", "mpr:c", "-resize", "88x", "-background", "#ffffff", "-gravity", "center", "-extent", "120x300", ")",
                    "(", "mpr:c", "-resize", "40x", "-background", "#ffffff", "-gravity", "center", "-extent", "80x300", ")",
                    "-background", "#ffffff", "+append", str(sheet)], check=True)
    print("wrote", png, sheet)


if __name__ == "__main__":
    main()
