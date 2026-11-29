-- Written by Sunbird Settings. Loaded at the end of ~/.config/hypr/hyprland.lua.
-- Edits here are overwritten the next time Save is pressed in Settings.
hl.config({ general = { layout = "dwindle", gaps_in = 5, gaps_out = 5, border_size = 1 }, decoration = { rounding = 17, blur = { size = 20, enabled = true, passes = 1 }, inactive_opacity = 1, shadow = { enabled = true } }, animations = { enabled = true } })
hl.window_rule({ name = "sunbird-render-unfocused", match = { class = ".*" }, render_unfocused = true })
