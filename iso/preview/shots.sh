#!/bin/bash
# Screenshot the installer after some keys:  shots.sh NAME KEYS  -> OUT/s-NAME.png
here="$(cd "$(dirname "$0")" && pwd)"; out="${OUT:-/tmp}"
n=$1; keys=$2
setsid -f kitty --title "sbshot-$n" -o font_size=11 python "$here/real.py" "$keys" >/dev/null 2>&1
sleep ${WAIT:-3.5}
read pid x y w h < <(hyprctl clients -j | python -c "import json,sys
for c in json.load(sys.stdin):
    if c['title']=='sbshot-$n': print(c['pid'],*c['at'],*c['size'])")
grim -g "$x,$y ${w}x$h" "$out/s-$n.png" && magick "$out/s-$n.png" -resize 1200x "$out/s-$n.png"
kill $pid
