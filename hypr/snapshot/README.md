# Snapshot of the live Hyprland config

`hyprland.lua` here is a copy of `~/.config/hypr/hyprland.lua` taken on 2026-11-16,
kept so the working setup can be restored. It is not loaded from this folder.

Sunbird-specific parts of it:
- the Super+R bind is commented out; the launcher is on Super+Space only
- the "Sunbird: liquid glass" block: loads the hyprglass plugin built by hyprpm
  (`hyprpm add https://github.com/hyprnux/hyprglass`) with preset `glass`, rounding 15
- the "Sunbird: session autostart" block: loads `hypr/sunbird.lua` from this repo

Restore with: `cp hypr/snapshot/hyprland.lua ~/.config/hypr/hyprland.lua && hyprctl reload`
