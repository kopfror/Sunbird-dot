// SPDX-License-Identifier: GPL-3.0-or-later
// Sunbird rail: live data for the rail items, read from Sunbird's qs.services.
// Ported from caelestia-shell rail data helpers.
// Copyright (C) Caelestia contributors
// Modified for Sunbird, 2026-11: sources are Sunbird's Hypr, Tray, Audio,
// Network, Bluetooth and Battery singletons (qs.services) and Config.bar
// (qs.config).

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.config
import qs.services

QtObject {
    id: root

    // Minimum number of workspace slots from Config.bar.workspaces; more appear
    // when a higher-numbered workspace is occupied or active.
    readonly property int minWorkspaceSlots: Math.max(1, Math.min(30, Config.bar.workspaces || 10))

    // The .desktop index loads asynchronously; reading its list makes every
    // binding that looks an entry up re-evaluate once it has (re)loaded.
    function desktopEntry(appId: string): var {
        void DesktopEntries.applications.values;
        return appId ? DesktopEntries.heuristicLookup(appId) : null;
    }

    // Caelestia utils/Icons.qml `categoryIcons`: freedesktop category ->
    // Material Symbols glyph, first match in this order wins.
    readonly property var categoryIcons: ({
            WebBrowser: "web",
            Printing: "print",
            Security: "security",
            Network: "chat",
            Archiving: "archive",
            Compression: "archive",
            Development: "code",
            IDE: "code",
            TextEditor: "edit_note",
            Audio: "music_note",
            Music: "music_note",
            Player: "music_note",
            Recorder: "mic",
            Game: "sports_esports",
            FileTools: "files",
            FileManager: "files",
            Filesystem: "files",
            FileTransfer: "files",
            Settings: "settings",
            DesktopSettings: "settings",
            HardwareSettings: "settings",
            TerminalEmulator: "terminal",
            ConsoleOnly: "terminal",
            Utility: "build",
            Monitor: "monitor_heart",
            Midi: "graphic_eq",
            Mixer: "graphic_eq",
            AudioVideoEditing: "video_settings",
            AudioVideo: "music_video",
            Video: "videocam",
            Building: "construction",
            Graphics: "photo_library",
            "2DGraphics": "photo_library",
            RasterGraphics: "photo_library",
            TV: "tv",
            System: "host",
            Office: "content_paste"
        })

    // Icon theme name for an app id: its .desktop entry's Icon=, else the id.
    function appIcon(appId: string): string {
        if (!appId)
            return "";
        const entry = root.desktopEntry(appId);
        return entry && entry.icon ? entry.icon : appId;
    }

    // Caelestia Icons.getAppCategoryIcon without the config icon rules.
    function categoryGlyph(appId: string, fallback: string): string {
        const entry = root.desktopEntry(appId);
        const categories = entry ? entry.categories : null;
        if (categories)
            for (const [key, value] of Object.entries(root.categoryIcons))
                if (categories.includes(key))
                    return value;
        return fallback;
    }

    readonly property string windowTitle: Hypr.activeWindowTitle
    readonly property string windowIcon: root.categoryGlyph(Hypr.activeWindowClass, "desktop_windows")
    // Tray icons, minus the ones hidden in Settings > Bars (matched by the
    // item id with trailing digits removed, e.g. "Claude_status_icon_1").
    readonly property var trayHidden: Config.bar.trayHidden || []
    function trayKey(i: var): string { return String(i.id || i.title || "").replace(/_?\d+$/, ""); }
    readonly property var trayItems: Tray.list.filter(i => i && i.status !== Status.Passive && trayHidden.indexOf(trayKey(i)) === -1)

    // Workspace slots for the rail: { slots: [{ id, occupied, icon }], activeIndex }.
    readonly property var workspaceView: {
        const activeId = Hypr.focusedWorkspaceId;
        let count = root.minWorkspaceSlots;
        if (activeId > count)
            count = activeId;

        const byId = ({});
        const list = Hypr.workspaces;
        for (let i = 0; i < list.length; i++) {
            const ws = list[i];
            if (!ws || ws.id <= 0)
                continue;
            byId[ws.id] = ws;
            if (ws.toplevels.values.length > 0)
                count = Math.max(count, ws.id);
        }

        const activeWin = Hypr.activeWindow;
        const activeWinWs = activeWin?.workspace?.id ?? -1;
        const slots = [];
        for (let n = 1; n <= count; n++) {
            const ws = byId[n];
            const toplevels = ws ? ws.toplevels.values : [];
            const occupied = toplevels.length > 0;
            let icon = "";
            if (occupied) {
                const pick = (activeWinWs === n && activeWin) ? activeWin : toplevels[0];
                const appId = pick?.lastIpcObject?.class ?? "";
                icon = root.appIcon(appId);
            }
            slots.push({
                id: n,
                occupied: occupied,
                icon: icon
            });
        }
        return {
            slots: slots,
            activeIndex: activeId >= 1 && activeId <= count ? activeId - 1 : -1
        };
    }

    function focusWorkspace(id: int): void {
        Hypr.focusWorkspace(id);
    }

    function cycleWorkspace(dir: int): void {
        const count = root.workspaceView.slots.length;
        const cur = Hypr.focusedWorkspaceId;
        let n = (cur < 1 || cur > count) ? 1 : cur + dir;
        if (n > count)
            n = 1;
        if (n < 1)
            n = count;
        Hypr.focusWorkspace(n);
    }

    // Status capsule inputs (Audio, Network, Bluetooth, Battery).
    readonly property var status: ({
            audioVolume: Audio.volume,
            audioMuted: Audio.muted,
            ethernet: Network.type === "ethernet",
            wifiConnected: Network.type === "wifi",
            wifiStrength: Math.round(Network.wifiStrength * 100),
            wifiEnabled: Network.wifiEnabled,
            wiredDevice: Network.wiredDevice !== null,
            networkConnected: Network.connected,
            networkTooltip: Network.connected
                ? (Network.connectionName || (Network.type === "ethernet" ? "Ethernet" : "Wi-Fi"))
                  + (Network.type === "wifi" ? ` · ${Math.round(Network.wifiStrength * 100)}%` : "")
                : "Disconnected",
            bluetoothPowered: Bluetooth.powered,
            bluetoothConnected: Bluetooth.connectedDevices.length > 0,
            bluetoothTooltip: Bluetooth.connectedDevices.length > 0
                ? Bluetooth.connectedDevices.map(d => d.name).join(", ")
                : "Bluetooth on",
            batteryPresent: Battery.present,
            batteryLevel: Battery.percent / 100,
            batteryCharging: Battery.charging || Battery.full,
            batteryLow: Battery.low,
            batteryTooltip: `${Math.round(Battery.percent)}%`
                + (Battery.charging ? " · charging" : "")
                + (Battery.timeRemainingText ? ` · ${Battery.timeRemainingText}` : "")
        })
}
