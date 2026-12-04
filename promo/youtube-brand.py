#!/usr/bin/env python3
"""Render Sunbird's YouTube channel art (sunrise style).

Writes into promo/youtube/:
  profile-sunrise-800.png        channel picture (800x800, YouTube shows it as a circle)
  banner-sunrise-2560x1440.png   channel banner (2560x1440, text inside the 1546x423 safe area)
  *-preview.png                  small previews (circle crop / safe-area box) for checking

Needs: python3, ImageMagick (magick), rsvg-convert, fonts Rubik + Noto Kufi Arabic.
The bird is cut out of assets/logo/sunbird-mono-512.png (the approved logo).
"""
import base64, random, subprocess, tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "promo" / "youtube"
LOGO = ROOT / "assets" / "logo" / "sunbird-mono-512.png"

NAVY_DEEP, NAVY, NAVY_MID = "#05091a", "#0c132f", "#1a2350"
AMBER, CORAL, ROSE, BLUE, TEXT = "#f5b46e", "#f08a6e", "#d9607d", "#9cb8ff", "#eef1ff"


def run(*cmd):
    subprocess.run(cmd, check=True)


def bird_png(tmp: Path, color: str = "white") -> str:
    """White bird (keffiyeh pattern as cut-outs) = logo disc minus logo alpha. Returns data URI."""
    a, disc, mask, bird = (tmp / n for n in ("a.png", "disc.png", "mask.png", f"bird-{color}.png"))
    run("magick", str(LOGO), "-alpha", "extract", str(a))
    run("magick", "-size", "512x512", "xc:black", "-fill", "white", "-draw", "circle 256,256 256,4", str(disc))
    run("magick", str(disc), str(a), "-compose", "minus_src", "-composite", "-morphology", "erode", "disk:1",
        # fill the eye dot (and a speck near the beak) so the head is one clean shape
        "-fill", "white", "-draw", "circle 175,236 175,241", "-draw", "circle 161,233 161,236", str(mask))
    run("magick", "-size", "512x512", f"xc:{color}", str(mask), "-alpha", "off", "-compose", "copy_opacity", "-composite", str(bird))
    return "data:image/png;base64," + base64.b64encode(bird.read_bytes()).decode()


def stars(rng, w, h, n, max_y, r=(0.6, 2.2)):
    out = []
    for _ in range(n):
        x, y = rng.uniform(0, w), rng.uniform(0, max_y) ** 1.0
        fade = 1 - y / max_y  # fewer/dimmer stars near the dawn horizon
        op = rng.uniform(0.25, 0.9) * fade
        out.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{rng.uniform(*r):.2f}" fill="#fff" opacity="{op:.2f}"/>')
    return "\n".join(out)


def profile_svg(bird):
    return f'''<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="800" height="800">
<defs>
  <radialGradient id="bg" cx="50%" cy="42%" r="70%">
    <stop offset="0" stop-color="{NAVY_MID}"/><stop offset="0.6" stop-color="{NAVY}"/><stop offset="1" stop-color="{NAVY_DEEP}"/>
  </radialGradient>
  <linearGradient id="sun" x1="0" y1="0" x2="0.35" y2="1">
    <stop offset="0" stop-color="#ffd98a"/><stop offset="0.45" stop-color="{AMBER}"/>
    <stop offset="0.8" stop-color="{CORAL}"/><stop offset="1" stop-color="{ROSE}"/>
  </linearGradient>
  <radialGradient id="glow"><stop offset="0.55" stop-color="{AMBER}" stop-opacity="0.35"/><stop offset="1" stop-color="{AMBER}" stop-opacity="0"/></radialGradient>
  <filter id="sh" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="10" stdDeviation="14" flood-color="#060a1d" flood-opacity="0.55"/></filter>
</defs>
<rect width="800" height="800" fill="url(#bg)"/>
<circle cx="430" cy="370" r="330" fill="url(#glow)"/>
<circle cx="430" cy="370" r="228" fill="url(#sun)"/>
<circle cx="400" cy="400" r="330" fill="none" stroke="{BLUE}" stroke-opacity="0.18" stroke-width="3"/>
<image x="95" y="90" width="610" height="610" xlink:href="{bird}" filter="url(#sh)"/>
</svg>'''


def banner_svg(bird, rng):
    W, H = 2560, 1440
    cx, cy = W / 2, H / 2
    return f'''<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="{W}" height="{H}">
<defs>
  <linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="{NAVY_DEEP}"/><stop offset="0.45" stop-color="{NAVY}"/>
    <stop offset="0.72" stop-color="#261f4d"/><stop offset="0.88" stop-color="#6b3a5e"/><stop offset="1" stop-color="#c7685f"/>
  </linearGradient>
  <radialGradient id="dawn" cx="50%" cy="100%" r="60%" fx="50%" fy="100%">
    <stop offset="0" stop-color="#ffcf86" stop-opacity="0.95"/><stop offset="0.25" stop-color="{AMBER}" stop-opacity="0.55"/>
    <stop offset="0.6" stop-color="{ROSE}" stop-opacity="0.15"/><stop offset="1" stop-color="{ROSE}" stop-opacity="0"/>
  </radialGradient>
  <radialGradient id="halo" cx="50%" cy="50%" r="50%">
    <stop offset="0" stop-color="{NAVY_MID}" stop-opacity="0.8"/><stop offset="1" stop-color="{NAVY_MID}" stop-opacity="0"/>
  </radialGradient>
  <linearGradient id="sun" x1="0" y1="0" x2="0.3" y2="1">
    <stop offset="0" stop-color="#ffd98a"/><stop offset="0.5" stop-color="{AMBER}"/><stop offset="1" stop-color="{ROSE}"/>
  </linearGradient>
  <linearGradient id="rule" x1="0" x2="1"><stop offset="0" stop-color="{AMBER}" stop-opacity="0"/><stop offset="0.5" stop-color="{AMBER}"/><stop offset="1" stop-color="{AMBER}" stop-opacity="0"/></linearGradient>
  <filter id="sh" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="8" stdDeviation="12" flood-color="#03050f" flood-opacity="0.6"/></filter>
</defs>
<rect width="{W}" height="{H}" fill="url(#sky)"/>
<rect width="{W}" height="{H}" fill="url(#dawn)"/>
{stars(rng, W, H, 420, H * 0.78)}
<ellipse cx="{cx}" cy="{cy}" rx="1000" ry="330" fill="url(#halo)"/>
<!-- emblem: sun disc + bird, left side of the safe area -->
<circle cx="{cx - 520}" cy="{cy - 8}" r="150" fill="url(#sun)"/>
<circle cx="{cx - 545}" cy="{cy}" r="188" fill="none" stroke="{BLUE}" stroke-opacity="0.2" stroke-width="2.5"/>
<image x="{cx - 545 - 200}" y="{cy - 200}" width="400" height="400" xlink:href="{bird}" filter="url(#sh)"/>
<!-- wordmark -->
<g font-family="Rubik" fill="{TEXT}">
  <text x="{cx - 290}" y="{cy - 14}" font-size="180" font-weight="300" letter-spacing="2">Sunbird</text>
  <text x="{cx - 286}" y="{cy + 62}" font-size="46" font-weight="300" fill="{AMBER}">A free, open-source desktop for Arch Linux</text>
</g>
<rect x="{cx - 286}" y="{cy + 92}" width="860" height="2" fill="url(#rule)"/>
<text x="{cx - 286}" y="{cy + 160}" font-family="Noto Kufi Arabic" font-size="44" fill="{TEXT}" fill-opacity="0.88">عصفور الشمس الفلسطيني</text>
</svg>'''


def distro_logo_png(tmp: Path) -> str:
    """The distro logo exactly as shipped (white disc, bird cut out), minus only the eye dot
    the user asked to remove. Returns data URI."""
    a, out = tmp / "da.png", tmp / "distro.png"
    run("magick", str(LOGO), "-alpha", "extract", "-fill", "black",
        "-draw", "circle 175,236 175,241", "-draw", "circle 161,233 161,236", str(a))
    run("magick", str(LOGO), str(a), "-alpha", "off", "-compose", "copy_opacity", "-composite", str(out))
    return "data:image/png;base64," + base64.b64encode(out.read_bytes()).decode()


def profile_neat_svg(logo):
    """Channel picture: the distro logo centred on the night-navy ground with a thin amber ring."""
    return f'''<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="800" height="800">
<defs>
  <radialGradient id="bg" cx="50%" cy="45%" r="70%">
    <stop offset="0" stop-color="#1e2a5e"/><stop offset="0.6" stop-color="{NAVY}"/><stop offset="1" stop-color="{NAVY_DEEP}"/>
  </radialGradient>
  <filter id="sh" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="8" stdDeviation="16" flood-color="#02040c" flood-opacity="0.6"/></filter>
</defs>
<rect width="800" height="800" fill="url(#bg)"/>
<circle cx="400" cy="400" r="344" fill="none" stroke="{AMBER}" stroke-opacity="0.75" stroke-width="4"/>
<image x="90" y="90" width="620" height="620" xlink:href="{logo}" filter="url(#sh)"/>
</svg>'''


def logo_options(bird_w, bird_n):
    """Three logo directions that do not repeat the banner's sun-disc emblem."""
    sh = '<filter id="sh" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="8" stdDeviation="12" flood-color="#03050f" flood-opacity="0.45"/></filter>'
    head = '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="800" height="800">'
    # A: the whole picture is the sunrise sky; navy bird flies across it
    a = f"""{head}<defs>
  <linearGradient id="g" x1="0" y1="0" x2="0.25" y2="1"><stop offset="0" stop-color="#ffd98a"/>
  <stop offset="0.5" stop-color="{AMBER}"/><stop offset="0.85" stop-color="{CORAL}"/><stop offset="1" stop-color="{ROSE}"/></linearGradient></defs>
<rect width="800" height="800" fill="url(#g)"/>
<image x="80" y="70" width="660" height="660" xlink:href="{bird_n}"/></svg>"""
    # B: night sky, white bird, a rising sun arc with rays behind it (horizon low)
    import math
    rays = "".join(
        f'<line x1="{400 + 205 * math.sin(math.radians(t)):.1f}" y1="{640 - 205 * math.cos(math.radians(t)):.1f}" '
        f'x2="{400 + 290 * math.sin(math.radians(t)):.1f}" y2="{640 - 290 * math.cos(math.radians(t)):.1f}" '
        f'stroke="{AMBER}" stroke-width="7" stroke-linecap="round" opacity="0.6"/>' for t in range(-75, 76, 25))
    b = f"""{head}<defs>{sh}
  <radialGradient id="bg" cx="50%" cy="85%" r="80%"><stop offset="0" stop-color="#3a2a55"/><stop offset="0.5" stop-color="{NAVY}"/><stop offset="1" stop-color="{NAVY_DEEP}"/></radialGradient>
  <linearGradient id="s" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffd98a"/><stop offset="1" stop-color="{ROSE}"/></linearGradient>
  <clipPath id="c"><rect width="800" height="640"/></clipPath></defs>
<rect width="800" height="800" fill="url(#bg)"/>
<g clip-path="url(#c)">{rays}<circle cx="400" cy="640" r="170" fill="url(#s)"/></g>
<rect x="150" y="638" width="500" height="4" rx="2" fill="{AMBER}" opacity="0.8"/>
<image x="140" y="30" width="520" height="520" xlink:href="{bird_w}" filter="url(#sh)"/></svg>"""
    # C: warm cream paper, navy bird, small amber sun ahead of the beak
    c = f"""{head}<rect width="800" height="800" fill="#f3ead8"/>
<circle cx="190" cy="250" r="62" fill="{AMBER}"/>
<image x="110" y="90" width="640" height="640" xlink:href="{bird_n}"/></svg>"""
    return {"logo-option-a.png": a, "logo-option-b.png": b, "logo-option-c.png": c}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    rng = random.Random(1405)
    with tempfile.TemporaryDirectory() as t:
        tmp = Path(t)
        bird = bird_png(tmp)
        for name, svg, size in (("profile-sunrise-800.png", profile_svg(bird), 800),
                                ("banner-sunrise-2560x1440.png", banner_svg(bird, rng), 2560)):
            src = tmp / (name + ".svg")
            src.write_text(svg)
            run("rsvg-convert", "-w", str(size), "-o", str(OUT / name), str(src))
        src = tmp / "neat.svg"
        src.write_text(profile_neat_svg(distro_logo_png(tmp)))
        run("rsvg-convert", "-w", "800", "-o", str(OUT / "profile-logo-800.png"), str(src))
        for name, svg in logo_options(bird, bird_png(tmp, NAVY)).items():
            src = tmp / (name + ".svg")
            src.write_text(svg)
            run("rsvg-convert", "-w", "800", "-o", str(OUT / name), str(src))
    # previews: circle crop for the picture, safe-area box (1546x423) for the banner
    run("magick", str(OUT / "profile-sunrise-800.png"), "(", "-size", "800x800", "xc:black", "-fill", "white",
        "-draw", "circle 400,400 400,0", ")", "-alpha", "off", "-compose", "copy_opacity", "-composite",
        "-compose", "over", "-background", "#f2f2f2", "-flatten", "-resize", "240x", str(OUT / "profile-sunrise-preview.png"))
    run("magick", str(OUT / "banner-sunrise-2560x1440.png"), "-fill", "none", "-stroke", "#ff4d4d", "-strokewidth", "4",
        "-draw", "rectangle 507,508 2053,931", "-resize", "1000x", str(OUT / "banner-sunrise-preview.png"))
    print("wrote", *sorted(p.name for p in OUT.glob("*sunrise*")))


if __name__ == "__main__":
    main()
