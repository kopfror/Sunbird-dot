//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.theme
import qs.services
import qs.modules.launcher
import qs.modules.bar
import qs.modules.settings
import qs.modules.power
import qs.modules.notifications
import qs.modules.wallpaper
import qs.modules.display
import qs.modules.dock
import qs.modules.recording
import qs.modules.clipboard
import qs.modules.session
import qs.modules.switcher
import qs.modules.overview
import qs.modules.dashboard
import qs.modules.assistant
import qs.modules.quickactions
import qs.modules.notes

// Sunbird entry point: starts the service layer and instantiates the visible
// modules under modules/.
ShellRoot {
    id: root

    // Singletons are created lazily on first use; touch them all so services
    // (notification server, tray watcher, ...) are live from startup.
    Component.onCompleted: {
        const started = [Config, Paths, Theme, Tokens, Audio, Network, Bluetooth, Battery, Brightness, Media, Notifications, Tray, Hypr, Time, Apps];
        // SystemStats is created on first use (Dashboard / Performance), not here.
        console.info(`Sunbird: ${started.length} singletons started from ${Quickshell.shellDir}`);
    }

    // App launcher (IPC target "launcher"); maps a window only while open.
    Launcher {}

    // L-shaped bar (top bar + left rail).
    Bar {}
    Dock {}

    // Settings app (IPC target "settings"); maps a window only while open.
    Settings {}

    // Low-battery notification (Settings > Power).
    LowBattery {}

    // Dashboard: user, weather, clock, calendar, usage, media (Super+D).
    Dashboard {}

    // Session menu: lock, log out, restart, shut down (Super+Escape).
    SessionMenu {}
    // Alt+Tab window switcher (task 36) and Super+Tab workspace overview (task 37).
    Switcher {}
    Overview {}

    // Clipboard history (Super+V).
    Clipboard {}

    // Built-in AI assistant panel (Super+Shift+A; IPC target "assistant").
    AssistantPanel {}
    Tasks {}
    // Blue Line on the screen: the character by the pointer (Roamies' front end).
    Companion {}
    QuickActions {}
    NotesPanel {}

    // Screen recording controls (shown while ryoshot records).
    RecordingControls {}

    // Notification popups (Settings > Notifications).
    Popups {}

    // Automatic wallpaper change (Settings > Wallpaper).
    Rotation {}

    // Night light (Settings > Display; needs hyprsunset).
    NightLight {}

    // qs -p <dir> ipc call sunbird <function> [args]
    IpcHandler {
        target: "sunbird"

        // JSON snapshot of every service.
        function status(): string {
            return JSON.stringify({
                shell: {
                    dir: Quickshell.shellDir,
                    pid: Quickshell.processId,
                    configFile: Config.path,
                    configFileExists: Config.fileExists,
                    themeFile: Theme.path,
                    themeSource: Theme.source
                },
                theme: {
                    isDark: Theme.isDark,
                    primary: Theme.primary.toString(),
                    surface: Theme.surface.toString(),
                    onSurface: Theme.onSurface.toString()
                },
                audio: Audio.snapshot(),
                network: Network.snapshot(),
                bluetooth: Bluetooth.snapshot(),
                battery: Battery.snapshot(),
                brightness: Brightness.snapshot(),
                media: Media.snapshot(),
                notifications: Notifications.snapshot(),
                tray: Tray.snapshot(),
                hypr: Hypr.snapshot(),
                time: Time.snapshot(),
                apps: Apps.snapshot(),
                stats: SystemStats.snapshot()
            });
        }

        // Full colour-role dump.
        function colors(): string {
            return JSON.stringify(Theme.snapshot());
        }

        function reloadTheme(): void {
            Theme.reload();
        }

        function reloadConfig(): void {
            Config.reload();
        }

        // Sets a config key and saves config.json. `value` is JSON
        // (e.g. setConfig bar.position '"bottom"'). Returns "ok" or an error.
        function setConfig(key: string, value: string): string {
            let v;
            try {
                v = JSON.parse(value);
            } catch (e) {
                return `error: value is not JSON (${e})`;
            }
            return Config.set(key, v) ? "ok" : `error: unknown key ${key}`;
        }

        // Bar styles registry snapshot (JSON array of { id, name, description }).
        function barStyles(): string {
            return JSON.stringify(BarStyles.styles);
        }

        // Sets the bar style. Returns "ok" or an error for unknown ids.
        function setBarStyle(id: string): string {
            if (!BarStyles.hasStyle(id))
                return `error: unknown bar style "${id}"`;
            return Config.set("bar.style", id) ? "ok" : "error: failed to set style";
        }

        // Debug aids for SystemStats' refcounted sampling.
        function holdStats(): void {
            SystemStats.acquire();
        }
        function releaseStats(): void {
            SystemStats.release();
        }

        // Launcher-style app search; returns JSON [{id, name}].
        function searchApps(query: string): string {
            return JSON.stringify(Apps.search(query, 10).map(a => ({
                            id: a.id,
                            name: a.name
                        })));
        }
    }
}
