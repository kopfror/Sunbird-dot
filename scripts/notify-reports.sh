#!/usr/bin/env bash
# Desktop notification each time a Gemini task writes its REPORT file.
cd ~/Sunbird-dot/docs/tasks || exit 1
seen=" $(ls *.REPORT.md 2>/dev/null | tr '\n' ' ') "
while true; do
  for f in *.REPORT.md; do
    [ -f "$f" ] || continue
    case "$seen" in *" $f "*) continue ;; esac
    seen="$seen$f "
    notify-send -a Sunbird "Gemini finished" "${f%.REPORT.md}"
  done
  sleep 15
done
