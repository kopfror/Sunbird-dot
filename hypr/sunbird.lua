-- Sunbird session autostart for Hyprland (Lua config).
--
-- Not loaded automatically. Hook it into ~/.config/hypr/hyprland.lua with one of:
--   dofile(os.getenv("HOME") .. "/.config/quickshell/sunbird/hypr/sunbird.lua")
-- or
--   package.path = os.getenv("HOME") .. "/.config/quickshell/sunbird/hypr/?.lua;" .. package.path
--   require("sunbird")
-- (~/.config/quickshell/sunbird is the symlink created by scripts/install.sh.)
--
-- The autostart list runs once, on "hyprland.start", so config reloads do not
-- spawn duplicates. Binds and layer rules below are at top level so that
-- `hyprctl reload` re-applies them.

local M = {}

-- Shell launch command. `qs -c sunbird` resolves ~/.config/quickshell/sunbird.
M.shell_cmd = "qs -c sunbird"

M.autostart = {
    -- Polkit authentication agent
    "/usr/lib/hyprpolkitagent/hyprpolkitagent",
    -- Clipboard history (text and images). It is wiped when the session ends
    -- (shutdown/reboot/logout) by ~/.config/systemd/user/sunbird-clipboard-wipe.service,
    -- and again at login as a backup for a sudden power-off (no time to wipe).
    "sh -c 'cliphist wipe; exec wl-paste --type text --watch cliphist store'",
    "wl-paste --type image --watch cliphist store",
    -- Idle timers from Settings > Lock (all "Never" by default); starts hypridle
    -- with ~/.config/sunbird/hypridle.conf only when a timer is on.
    "python3 " .. os.getenv("HOME") .. "/.config/quickshell/sunbird/scripts/idle.py",
    -- Smart float (alone = floating big) turned off at the user's request
    -- (2026-11-26): windows always tile. scripts/smart-float.py is kept.
    -- Floating windows never touch the bar: kept 10 px inside the work area
    "python3 " .. os.getenv("HOME") .. "/.config/quickshell/sunbird/scripts/float-clamp.py",
    -- Wallpaper daemon; restores the last image by itself
    "awww-daemon",
    -- Videos are not restored by awww, and a new system has no wallpaper yet:
    -- apply the last one, or Sunbird's own (config: wallpaper.startFile).
    "sh -c 'sleep 1; exec " .. os.getenv("HOME") .. "/.config/quickshell/sunbird/scripts/apply-wallpaper.sh --restore'",
    -- The shell
    M.shell_cmd,
    -- Lid and power button follow Settings > Power
    os.getenv("HOME") .. "/.config/quickshell/sunbird/scripts/power-action.sh inhibit",
    -- Cursor, icon theme and colours chosen in Settings > Appearance
    "python3 " .. os.getenv("HOME") .. "/.config/quickshell/sunbird/scripts/look.py apply",
}

-- ---- launcher ---------------------------------------------------------------
-- QML (modules/launcher) owns the open/close animation; the compositor only
-- frosts the card. ignore_alpha drops the dim scrim (alpha 0.3) from the blur
-- while the card (alpha ~0.8) stays above the threshold.
hl.bind("SUPER + Space", hl.dsp.exec_cmd(M.shell_cmd .. " ipc call launcher toggle"))

hl.layer_rule({
    name  = "sunbird-launcher",
    match = { namespace = "^sunbird-launcher$" },

    blur         = true,
    ignore_alpha = 0.5,
    no_anim      = true,
})

hl.layer_rule({
    name  = "sunbird-bar",
    match = { namespace = "^sunbird-bar$" },

    blur         = true,
    ignore_alpha = 0.5,
    no_anim      = true,
})

-- ---- notification popups (modules/notifications) ----------------------------
hl.layer_rule({
    name  = "sunbird-notifications",
    match = { namespace = "^sunbird-notifications$" },

    blur         = true,
    ignore_alpha = 0.5,
    no_anim      = true,
})

-- ---- window borders in the theme colours (matugen writes this file) ----------
pcall(dofile, os.getenv("HOME") .. "/.config/sunbird/hypr-colors.lua")

-- ---- dashboard (modules/dashboard) -------------------------------------------
hl.bind("SUPER + D", hl.dsp.exec_cmd(M.shell_cmd .. " ipc call dashboard toggle"))

hl.layer_rule({
    name  = "sunbird-dashboard",
    match = { namespace = "^sunbird-dashboard$" },

    blur         = true,
    ignore_alpha = 0.5,
    no_anim      = true,
})

-- ---- session menu (modules/session) -----------------------------------------
-- Lock / Log out / Restart / Shut down. The whole screen behind is frosted.
hl.bind("SUPER + Escape", hl.dsp.exec_cmd(M.shell_cmd .. " ipc call session toggle"))

hl.layer_rule({
    name  = "sunbird-session",
    match = { namespace = "^sunbird-session$" },

    -- The dim scrim (alpha 0.45) is blurred too: everything behind is frosted.
    blur         = true,
    ignore_alpha = 0.2,
    no_anim      = true,
})

-- ---- screenshots -------------------------------------------------------------
-- Super+Shift+S: ryoshot.  Super+Alt+S: quick area shot.
-- Saved to ~/Pictures/Screenshots and copied to the clipboard.
local shot = os.getenv("HOME") .. "/.config/quickshell/sunbird/scripts/screenshot.sh"
-- Super+Shift+S: ryoshot (select, annotate, blur, beautify, OCR, record). Old simple region shot: Super+Alt+S.
hl.bind("SUPER + SHIFT + S", hl.dsp.exec_cmd(os.getenv("HOME") .. "/.config/quickshell/sunbird/scripts/ryoshot.sh"))
hl.bind("SUPER + ALT + S",   hl.dsp.exec_cmd(shot .. " region"))
-- Print (whole-screen shot) removed at the user's request, 2026-11-17.

-- ---- reload the shell -------------------------------------------------------
-- Super+R restarts Sunbird (qs) so code/config changes show up.
hl.bind("SUPER + R", hl.dsp.exec_cmd(os.getenv("HOME") .. "/.config/quickshell/sunbird/scripts/reload-shell.sh"))

-- ---- lid and power button (Settings > Power) ---------------------------------
-- power-action.sh inhibit (autostart) makes logind leave these to Sunbird.
local power = os.getenv("HOME") .. "/.config/quickshell/sunbird/scripts/power-action.sh"
hl.bind("switch:on:Lid Switch",  hl.dsp.exec_cmd(power .. " lid"),      { locked = true })
hl.bind("switch:off:Lid Switch", hl.dsp.exec_cmd("hyprctl dispatch 'hl.dsp.dpms({ action = \"on\" })'"), { locked = true })
hl.bind("XF86PowerOff",          hl.dsp.exec_cmd(power .. " powerkey"), { locked = true })

-- ---- wallpaper center (tools/ryogami, ported from Ryoku) ----------------------
local wall = os.getenv("HOME") .. "/.config/quickshell/sunbird/scripts/wallpaper.sh"
hl.bind("SUPER + W",         hl.dsp.exec_cmd(wall .. " ui"))
hl.bind("SUPER + SHIFT + W", hl.dsp.exec_cmd(wall .. " random"))

-- ---- settings app (modules/settings) -----------------------------------------
hl.bind("SUPER + I", hl.dsp.exec_cmd(M.shell_cmd .. " ipc call settings toggle"))

-- Settings opens floating at its implicit size (1100x720), centred, and can be resized by its edges.
hl.window_rule({
    name   = "sunbird-settings",
    match  = { title = "^Sunbird Settings$" },
    float  = true,
    center = true,
})

-- ---- window resize (grabbing edges/corners) ---------------------------------
-- Settings > Windows can override resize_on_border and extend_border_grab_area.
hl.config({
    general = {
        resize_on_border        = true,
        extend_border_grab_area = 15,
        hover_icon_on_border    = true,
    },
})

-- ---- lock screen (qylock, lockscreen/) ---------------------------------------
-- Super+L locks. If the lock app ever dies, the screen stays locked and a new
-- lock client may take over (allow_session_lock_restore), so nobody is let in.
local lock = os.getenv("HOME") .. "/.config/quickshell/sunbird/scripts/lock.sh"
hl.bind("SUPER + L", hl.dsp.exec_cmd(lock))   -- back on 2026-11-18 after task 16 fixes
pcall(function() hl.config({ misc = { allow_session_lock_restore = true } }) end)

-- ---- window groups (tabbed workspace windows) -------------------------------
local group_toggle_ws = [[python3 -c '
import json, subprocess
A = "address"

def hypr_json(cmd):
    return json.loads(subprocess.check_output(["hyprctl", cmd, "-j"], text=True))

def dsp(expr):
    subprocess.run(["hyprctl", "dispatch", expr], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

ws_id = hypr_json("activeworkspace")["id"]
active_addr = hypr_json("activewindow").get("address", "")

def ws_clients():
    return [c for c in hypr_json("clients")
            if c.get("workspace", {}).get("id") == ws_id and c.get("mapped") and not c.get("floating")]

# New windows open floating (hyprland.lua rule); a group needs tiled
# windows, so tile the floating ones of this workspace first.
floating = [c for c in hypr_json("clients")
            if c.get("workspace", {}).get("id") == ws_id and c.get("mapped") and c.get("floating")]
if not any(c.get("grouped") for c in ws_clients()):
    for c in floating:
        dsp(f"hl.dsp.focus({{ window = \"address:{c[A]}\" }})")
        dsp("hl.dsp.window.float({ action = \"toggle\" })")

clients = ws_clients()
if not clients:
    raise SystemExit(0)

if any(c.get("grouped") for c in clients):
    for _ in range(len(clients) + 1):
        grouped = [c for c in ws_clients() if c.get("grouped")]
        if not grouped:
            break
        dsp(f"hl.dsp.focus({{ window = \"address:{grouped[0][A]}\" }})")
        dsp("hl.dsp.group.toggle()")
    if active_addr:
        dsp(f"hl.dsp.focus({{ window = \"address:{active_addr}\" }})")
    raise SystemExit(0)

addrs = [c["address"] for c in clients]
anchor = active_addr if active_addr in addrs else addrs[0]
dsp(f"hl.dsp.focus({{ window = \"address:{anchor}\" }})")
dsp("hl.dsp.group.toggle()")

for _ in range(len(clients)):
    ungrouped = [c for c in ws_clients() if not c.get("grouped")]
    if not ungrouped:
        break
    progressed = False
    for c in ungrouped:
        addr = c["address"]
        dsp(f"hl.dsp.focus({{ window = \"address:{addr}\" }})")
        for d in ("l", "r", "u", "d"):
            dsp(f"hl.dsp.window.move({{ into_group = \"{d}\" }})")
            now = {x["address"]: x for x in ws_clients()}
            if now.get(addr, {}).get("grouped"):
                progressed = True
                break
    if not progressed:
        break

dsp(f"hl.dsp.focus({{ window = \"address:{anchor}\" }})")
']]

hl.bind("SUPER + G",           hl.dsp.exec_cmd(group_toggle_ws))
-- Group tabs moved to Super+Alt+Tab: Super+Tab is the workspace overview.
hl.bind("SUPER + ALT + Tab",         hl.dsp.group.next())
hl.bind("SUPER + ALT + SHIFT + Tab", hl.dsp.group.prev())

-- Alt+Tab window switcher (modules/switcher) and Super+Tab workspace overview
-- (modules/overview). Releasing Alt is caught by the switcher window itself.
hl.bind("ALT + Tab",         hl.dsp.exec_cmd("qs -c sunbird ipc call switcher next"))
hl.bind("ALT + SHIFT + Tab", hl.dsp.exec_cmd("qs -c sunbird ipc call switcher prev"))
hl.bind("SUPER + Tab",         hl.dsp.exec_cmd("qs -c sunbird ipc call overview next"))
hl.bind("SUPER + SHIFT + Tab", hl.dsp.exec_cmd("qs -c sunbird ipc call overview prev"))

hl.config({
    group = {
        insert_after_current     = true,
        focus_removed_window     = true,
        merge_groups_on_drag     = true,
        merge_groups_on_groupbar = true,
        col = {
            border_active          = { colors = { "rgba(91cef5ee)", "rgba(ccc1e9ee)" }, angle = 45 },
            border_inactive        = "rgba(41484d99)",
            border_locked_active   = "rgba(ccc1e9ee)",
            border_locked_inactive = "rgba(41484d99)",
        },
        groupbar = {
            enabled                   = true,
            font_family               = "Rubik",
            font_size                 = 11,
            font_weight_active        = 500,
            font_weight_inactive      = 400,
            height                    = 22,
            gradients                 = true,
            indicator_gap             = 0,
            indicator_height          = 0,
            render_titles             = true,
            scrolling                 = true,
            middle_click_close        = true,
            rounding                  = 8,
            rounding_power            = 2,
            gradient_rounding         = 8,
            gradient_rounding_power   = 2,
            round_only_edges          = false,
            gradient_round_only_edges = false,
            gaps_in                   = 4,
            gaps_out                  = 4,
            keep_upper_gap            = false,  -- sits closer to the top bar (user)
            text_offset               = 0,
            text_padding              = 8,
            blur                      = true,
            text_color                = "rgba(0e1418ff)",
            text_color_inactive       = "rgba(c2c7ceee)",
            text_color_locked_active  = "rgba(0e1418ff)",
            text_color_locked_inactive = "rgba(c2c7ceee)",
            col = {
                active          = "rgba(91cef5ee)",
                inactive        = "rgba(1d252bcc)",
                locked_active   = "rgba(ccc1e9ee)",
                locked_inactive = "rgba(1d252bcc)",
            },
        },
    },
})

hl.on("hyprland.start", function()
    for _, cmd in ipairs(M.autostart) do
        hl.exec_cmd(cmd)
    end
end)

-- Shortcuts the user changed in Settings > Keybinds (written by scripts/keybinds.py).
-- Theme colours again, last: the group section above sets fixed colours,
-- the theme (matugen, follows the wallpaper) must win (user).
pcall(dofile, os.getenv("HOME") .. "/.config/sunbird/hypr-colors.lua")
pcall(dofile, os.getenv("HOME") .. "/.config/sunbird/keybinds.lua")

return M
