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
    -- Several monitors: pointer and focus start on the laptop's own screen
    "python3 " .. os.getenv("HOME") .. "/.config/quickshell/sunbird/scripts/cursor-home.py",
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

hl.layer_rule({
    name  = "sunbird-assistant",
    match = { namespace = "^sunbird-assistant$" },

    blur         = true,
    ignore_alpha = 0.5,
    no_anim      = true,
})

hl.layer_rule({
    name  = "sunbird-taskbox",
    match = { namespace = "^sunbird-taskbox$" },

    blur         = true,
    ignore_alpha = 0.5,
    no_anim      = true,
})

hl.layer_rule({
    name  = "sunbird-quickactions",
    match = { namespace = "^sunbird-quickactions$" },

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

-- ---- AI assistant panel (modules/assistant) ----------------------------------
hl.bind("SUPER + SHIFT + A", hl.dsp.exec_cmd(M.shell_cmd .. " ipc call assistant toggle"))
-- Ask Blue Line in a small box beside the pointer (modules/assistant/Companion.qml)
hl.bind("SUPER + B",         hl.dsp.exec_cmd(M.shell_cmd .. " ipc call companion ask"))
-- Stop it, clear what it drew, or send it away (like Esc in Roamies)
hl.bind("SUPER + SHIFT + B", hl.dsp.exec_cmd(M.shell_cmd .. " ipc call companion hide"))
-- Talk to it: it listens until you stop talking (Arabic or English)
hl.bind("SUPER + ALT + B",   hl.dsp.exec_cmd(M.shell_cmd .. " ipc call companion talk"))
hl.bind("SUPER + SHIFT + T", hl.dsp.exec_cmd(M.shell_cmd .. " ipc call quickactions toggle"))
hl.bind("SUPER + SHIFT + N", hl.dsp.exec_cmd(M.shell_cmd .. " ipc call notes toggle"))

-- Settings opens floating at its implicit size (1100x720), centred, and can be resized by its edges.
hl.window_rule({
    name   = "sunbird-settings",
    match  = { title = "^Sunbird Settings$" },
    float  = true,
    center = true,
})

-- The assistant app Blue Line (assistant.qml) opens as a small floating window.
hl.window_rule({
    name   = "sunbird-assistant-app",
    match  = { title = "^Blue Line$" },
    float  = true,
    size   = "480 720",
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
-- Super+G        add the focused window to this workspace's group (makes the
--                group if there is none yet)
-- Super+Shift+G  put every window of the workspace in one group
-- Super+S        take the focused window out of its group
-- Super+A        break every group on the workspace up
-- New windows never join a group by themselves (group.auto_group = false).
local function ws_windows()
    local ws = hl.get_active_workspace()
    return ws and ws:get_windows() or {}
end

local function focus(w)
    hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))
end

-- A group needs tiled windows (new windows open floating, hyprland.lua rule).
local function tile(w)
    if w.floating then
        focus(w)
        hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    end
end

local function first_group(except)
    for _, w in ipairs(ws_windows()) do
        if w.group and w.address ~= except then return w.group end
    end
end

local function group_focused()
    local w = hl.get_active_window()
    if not w or w.group then return end
    tile(w)
    local g = first_group(w.address)
    if g then
        g:add(w)
        focus(w)
    else
        hl.dispatch(hl.dsp.group.toggle())
    end
end

local function group_all()
    local active = hl.get_active_window()
    for _, w in ipairs(ws_windows()) do tile(w) end
    local g = first_group()
    if not g then
        local anchor = active or ws_windows()[1]
        if not anchor then return end
        focus(anchor)
        hl.dispatch(hl.dsp.group.toggle())
        g = first_group()
        if not g then return end
    end
    for _, w in ipairs(ws_windows()) do
        if not w.group then g:add(w) end
    end
    if active then focus(active) end
end

local function ungroup_focused()
    local w = hl.get_active_window()
    if not w or not w.group then return end
    if w.group.size <= 2 then
        hl.dispatch(hl.dsp.group.toggle())   -- last two: dissolve the group
    else
        w.group:remove(w)
    end
    focus(w)
end

local function ungroup_all()
    local active = hl.get_active_window()
    for _ = 1, #ws_windows() do
        local g = first_group()
        if not g or not g.current then break end
        focus(g.current)
        hl.dispatch(hl.dsp.group.toggle())
    end
    if active then focus(active) end
end

hl.bind("SUPER + G",         group_focused)
hl.bind("SUPER + SHIFT + G", group_all)
hl.bind("SUPER + S",         ungroup_focused)
hl.bind("SUPER + A",         ungroup_all)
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
        auto_group               = false,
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
