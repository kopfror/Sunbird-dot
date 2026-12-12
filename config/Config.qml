pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// User settings, backed by ~/.config/sunbird/config.json.
//
// Every key has a default below; the JSON file only needs the keys the user
// wants to change. The file is watched and re-read on change. If it does not
// exist yet it is polled every few seconds so creating it is picked up too.
//
// Reading:   Config.general.clock24h, Config.bar.position, ...
// Writing:   Config.set("bar.position", "bottom")   -> persists the whole tree
//
// Adding a section for a new module: add a `property JsonObject <name>` below
// with its defaults. Keep keys flat inside a section where possible.
Singleton {
    id: root

    readonly property alias general: adapter.general
    readonly property alias appearance: adapter.appearance
    readonly property alias bar: adapter.bar
    readonly property alias dock: adapter.dock
    readonly property alias dashboard: adapter.dashboard
    readonly property alias launcher: adapter.launcher
    readonly property alias notifications: adapter.notifications
    readonly property alias wallpaper: adapter.wallpaper
    readonly property alias services: adapter.services
    readonly property alias power: adapter.power
    readonly property alias lock: adapter.lock
    readonly property alias display: adapter.display
    readonly property alias bigScreen: adapter.bigScreen

    // True once config.json was read successfully at least once.
    readonly property bool fileExists: file.loaded && !root._missing
    readonly property string path: Paths.configFile
    // True once config.json was read (or found missing). Things that would
    // show defaults first (the bar style) wait for it.
    property bool ready: false

    // Emitted after the file was (re)loaded from disk.
    signal reloaded()

    property bool _missing: false

    // Sets a dotted key ("section.key") and writes the file.
    // Returns false if the key is unknown.
    function set(key: string, value: var): bool {
        const parts = key.split(".");
        let obj = adapter;
        for (let i = 0; i < parts.length - 1; i++) {
            obj = obj[parts[i]];
            if (obj === undefined || obj === null) {
                console.warn(`Config.set: unknown section in "${key}"`);
                return false;
            }
        }
        const leaf = parts[parts.length - 1];
        if (!(leaf in obj)) {
            console.warn(`Config.set: unknown key "${key}"`);
            return false;
        }
        obj[leaf] = value;
        save();
        return true;
    }

    // Reads a dotted key; returns `fallback` when missing.
    function get(key: string, fallback: var): var {
        let obj = adapter;
        for (const p of key.split(".")) {
            if (obj === undefined || obj === null || !(p in obj))
                return fallback;
            obj = obj[p];
        }
        return obj;
    }

    // Writes the full current tree (defaults included) to config.json.
    function save(): void {
        file.writeAdapter();
    }

    function reload(): void {
        file.reload();
    }

    FileView {
        id: file

        path: root.path
        watchChanges: true
        printErrors: false
        atomicWrites: true

        onFileChanged: reload()
        onLoaded: {
            root.ready = true;
            root._missing = false;
            root.reloaded();
        }
        onLoadFailed: err => {
            root.ready = true;
            root._missing = err === FileViewError.FileNotFound;
            if (!root._missing)
                console.warn(`Config: failed to read ${root.path}: ${FileViewError.toString(err)}`);
        }
        onSaved: root._missing = false

        JsonAdapter {
            id: adapter

            property JsonObject general: JsonObject {
                property bool welcomeAtLogin: true     // the welcome / shortcuts page opens once at each login
                property bool clock24h: true
                property bool clockSeconds: false
                property string dateFormat: "ddd d MMM"
                property string terminal: "kitty"
                property string fileManager: "nautilus"
                // 1 = Monday, 0 = Sunday, 6 = Saturday (for calendars)
                property int firstDayOfWeek: 1
            }

            property JsonObject appearance: JsonObject {
                // "dark" | "light"; passed to matugen by apply-wallpaper.sh
                property string mode: "dark"
                property real fontScale: 1.0
                property real roundingScale: 1.0
                property real spacingScale: 1.0
                // Multiplier for all animation durations; 0 disables animations.
                property real animationScale: 1.0
                property real panelOpacity: 0.95
                property string fontSans: "Rubik"
                property string fontMono: "JetBrainsMono Nerd Font"
                property string fontIcon: "Material Symbols Rounded"
                // "" = colours from the wallpaper; "#rrggbb" = colours from this accent
                property string accent: ""
                // "" = no named theme; else a theme id from scripts/palette.py
                // (catppuccin, tokyonight, gruvbox, ...). Wins over wallpaper and accent.
                property string palette: ""
                property string iconTheme: "Papirus"
                property string cursorTheme: "breeze_cursors"
                property int cursorSize: 24
            }

            property JsonObject bar: JsonObject {
                property bool enabled: true
                property string style: "sunbird"
                // "top" | "bottom" | "left" | "right"
                property string position: "top"
                property int height: 36
                property int workspaces: 4
                property bool showTray: true
                // Sunbird L: the date slides in when hovering the clock.
                property bool showDate: true
                // "all" | "primary" (the laptop screen, else the first one)
                property string monitors: "all"
                // Sunbird L style only: width of the left rail in px (40..64).
                property int railWidth: 48
                // Sunbird L rail, top to bottom: "workspaces", "window", "tray",
                // "audio", "network", "bluetooth", "battery"
                property var railWidgets: ["workspaces", "window", "tray", "audio", "network", "bluetooth", "battery"]
                // Sunbird L top bar: "windowTitle", "clock", "media"
                property var leftWidgets: ["media"]
                property var centreWidgets: ["clock"]
                // Sunbird L top bar, right side: "layout" (keyboard layout chip)
                property var rightWidgets: ["layout"]
                // Tray icons to hide (ids without trailing numbers).
                property var trayHidden: []
                // Sunbird L top bar: rotating quotes (quote left of the clock,
                // author right of it). quotesEvery = pause in minutes.
                property bool quotes: true
                property int quotesEvery: 5
                // Quotes language: "en", "ar" or "both"
                property string quotesLang: "en"
            }

            // Dashboard (Super+D).
            property JsonObject dashboard: JsonObject {
                // Which tabs show: dashboard, media, performance, weather
                property bool showMedia: true
                property bool showPerformance: true
                property bool showWeather: true
            }

            property JsonObject dock: JsonObject {
                property bool enabled: false
                // "bottom" | "left" | "right" | "top" (or "auto")
                property string position: "bottom"
                property bool autohide: false
                property int size: 44
                property var pinned: []
                property int edgeGap: 0
                property bool revealOnEmpty: true
                property bool magnify: true
                property string style: "islands"
                property bool frost: true
                property bool shadow: true
                property bool labels: true
                property bool media: false
            }

            property JsonObject launcher: JsonObject {
                property int maxResults: 8
                property bool sortByUsage: true
                property bool showGreeting: true
                property bool showClock: true
                property int cardWidth: 560
                // frosted backdrop behind the card (compositor blur)
                property bool backdropBlur: true
            }

            property JsonObject notifications: JsonObject {
                property bool doNotDisturb: false
                property int timeoutMs: 6000
                property int historyLimit: 100
                // "top-left" | "top-right" | "bottom-left" | "bottom-right"
                property string position: "top-right"
                property int maxVisible: 5
                // "off" | "22-07" | "23-08": no popups in these hours (critical still show)
                property string quietHours: "off"
                property bool sound: false
                // 0..1, volume of the notification sound
                property real soundVolume: 0.8
                // app names whose popups are hidden (still kept in history)
                property var mutedApps: []
            }

            property JsonObject wallpaper: JsonObject {
                property string path: ""
                // matugen scheme, e.g. scheme-tonal-spot, scheme-content
                property string scheme: "scheme-tonal-spot"
                property string folder: "~/Wallpapers"
                // First wallpaper on a new system (Sunbird's own; the installer
                // picks the still or the animated one)
                property string startFile: "~/Wallpapers/sunbird-glow.png"
                // awww --resize: "crop" (fill) | "fit" | "no" (centre)
                property string fit: "crop"
                // false: one picture on every screen; true: pick per screen
                property bool perMonitor: false
                property bool auto: false
                property int intervalMin: 15
            }

            property JsonObject display: JsonObject {
                property bool nightLight: false
                // colour temperature in kelvin (lower = warmer)
                property int nightTemp: 4000
                // "always" | "20-07" | "22-06"
                property string nightSchedule: "20-07"
                // the main screen (Settings > Display): its output name; "" = the laptop's own, else the first.
                // The bar on one screen, the dashboard, Big Picture, the lock screen and the pointer at login use it.
                property string primary: ""
            }

            property JsonObject lock: JsonObject {
                // seconds of no input; 0 = never
                property int dimAfter: 0
                property int lockAfter: 0
                property int screenOffAfter: 0
                property int sleepAfter: 0
                property bool lockOnSleep: false
                // qylock theme id (scripts/lock.sh --list)
                property string theme: "sunbird-dawn"
            }

            property JsonObject power: JsonObject {
                // "suspend" | "screen-off" | "nothing" | "hibernate"
                property string lidAction: "suspend"
                // "menu" | "suspend" | "poweroff" | "nothing"
                property string powerKeyAction: "menu"
                // percent; 0 turns the warning off
                property int lowBattery: 15
            }

            // Big screen mode (Steam Big Picture on the Copilot key; Settings > Big screen mode): the apps that keep
            // running while it is on. Each: {id, name, icon, wmclass, exec} from its desktop entry. Every other app
            // is closed by force when it starts (scripts/bigscreen.py).
            property JsonObject bigScreen: JsonObject {
                property bool enabled: true    // off: its key does nothing and its settings are grey
                // true once the user ticked "Don't show this again" on the warning before it closes apps
                property bool skipWarning: false
                property var allowed: []
            }

            property JsonObject services: JsonObject {
                property real audioMaxVolume: 1.0
                property real audioStep: 0.05
                // Microphone (Settings > Audio): the clean one is EasyEffects' "Sunbird-mic" (extras/easyeffects);
                // micName = the real microphone behind it (node name; "" = the one in use)
                property bool preferCable: true       // Wi-Fi disconnects while a cable is in (scripts/net-prefer-cable.py)
                property bool cleanMic: true
                property string micName: ""
                property real brightnessStep: 0.05
                property int statsIntervalMs: 2000
                // Bluetooth power remembered across restarts/logins (default off)
                property bool bluetoothOn: false
            }
        }
    }

    // FileView does not notice a file that appears after startup.
    Timer {
        interval: 3000
        repeat: true
        running: root._missing
        onTriggered: file.reload()
    }
}
