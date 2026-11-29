-- Written by Sunbird Settings > Keybinds. Loaded last from hypr/sunbird.lua.
-- Edits here are overwritten the next time a shortcut is changed in Settings.

pcall(hl.unbind, "SUPER + Q")
hl.bind("SUPER + Return", hl.dsp.exec_cmd(os.getenv("HOME") .. "/.config/quickshell/sunbird/scripts/open-terminal.sh"))
pcall(hl.unbind, "SUPER + V")
hl.bind("SUPER + SHIFT + V", hl.dsp.window.float({ action = "toggle" }))
pcall(hl.unbind, "SUPER + C")
hl.bind("SUPER + Q", hl.dsp.window.close())
hl.bind("SUPER + V", hl.dsp.exec_cmd("qs -c sunbird ipc call clipboard toggle"))
hl.bind("SUPER + SHIFT + Q", hl.dsp.exec_cmd(os.getenv("HOME") .. "/.config/quickshell/sunbird/scripts/end-task.sh"))
