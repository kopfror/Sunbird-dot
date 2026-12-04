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
    readonly property alias assistant: adapter.assistant
    readonly property alias notes: adapter.notes
    readonly property alias documents: adapter.documents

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

            // AI assistant panel. API keys are NOT stored here (scripts/assistant.py
            // keeps them in ~/.local/share/sunbird/keys, mode 600).
            property JsonObject assistant: JsonObject {
                property bool enabled: false
                // "ollama" (this computer) | "openai" (any OpenAI-compatible API) | "anthropic"
                property string provider: "ollama"
                property string ollamaUrl: "http://localhost:11434"
                property string ollamaModel: ""
                property string openaiUrl: "https://api.openai.com/v1"
                property string openaiModel: ""
                property string anthropicModel: "claude-opus-5-5"
                // provider "claude": the Claude app subscription (sonnet | opus | haiku)
                property string claudeModel: "sonnet"
                // let the assistant act on the computer (open apps, change settings,
                // run commands); changes always wait for the user's OK in the chat
                property bool tools: true
                // Ollama only: how much text the model reads at once (tokens). The
                // tools alone take ~3000; Ollama's own default (4096) cuts chats short.
                property int contextSize: 24576
                // Ollama only: minutes the model stays loaded on the GPU after an
                // answer (loading takes ~20 s); 0 = unload right away.
                property int keepLoadedMin: 30
                // "black box": a private record of every request (what was asked, each
                // step and tool, the result) in ~/.local/share/sunbird/assistant/blackbox,
                // for the assistant to learn from later. Secrets are masked.
                property bool blackbox: true
                property int blackboxDays: 30          // 0 = never delete
                // "/learn" reviews the black box with this model (the strongest you
                // have; e.g. provider "anthropic", model "claude-opus-5-5"); "" = chat model
                property string learnProvider: ""
                property string learnModel: ""
                // tools the user set to "always allow" (no question each time); commands,
                // file writes/edits/moves/trash never qualify (assistant_tools NEVER_ALWAYS)
                property var alwaysAllow: []
                // Team: other models Blue Line can hand a task to (Settings > Blue Line > Team):
                // [{provider, model, strengths}]
                property var team: []
                // Tool servers (MCP), Settings > Blue Line > Tool servers:
                // [{name, command | url, env {}, headers {}, enabled, trust "ask"|"auto"}]
                property var mcp: []
                // Backup models when the chosen one fails before answering: [{provider, model}]
                property var backup: []
                // Settings "How much it can read at once": Auto (find the biggest size that fits
                // the graphics card, saved in contextSize) or a size the user chose.
                property bool contextAuto: true
                // Light mode: a small model gets only the tools a request needs, a short
                // prompt and history (scripts/assistant_lite.py): "auto" | "on" | "off"
                property string lite: "auto"
                // Blue Line on the screen (modules/assistant/Companion.qml): "always" | "off";
                // its size "default" | "small" | "cursor"; its little sounds
                property string companion: "always"
                property string companionSize: "default"
                property bool companionSound: true
                // Blue Line's voice (scripts/blueline-voxtral.py, Voxtral-4B-TTS; needs blueline-voice-setup.sh):
                // speak answers out loud, and the voice for English and for Arabic
                property bool companionVoice: false
                property string voiceEn: "neutral_female"
                property string voiceAr: "ar_male"
                // "high": the voice's brain compressed only to int8 (~4.3 GB); "standard": int4 (~2.9 GB)
                property string voiceQuality: "high"
                // who speaks: "voicestudio" (the user's own VoiceStudio app, scripts/blueline-voicestudio.py) or "voxtral"
                property string voiceEngine: "voicestudio"
                property string voiceStudioVoice: ""   // a voice made in VoiceStudio ("" = the first one there)
                property string voiceStudioUrl: "http://127.0.0.1:3900"
                property string claudeAccount: ""      // which Claude subscription (assistant_claude.py ACCOUNTS); "" = the usual sign-in
                // the most the voice may use on the graphics card (GB, as nvidia-smi shows it); the user chose 4.9
                property real voiceMemory: 4.9
                // say "Blue Line" to make it listen (scripts/blueline-wake.py; needs blueline-hearing-setup.sh)
                // offer help (a notification) when an app crashes or a service fails
                property bool watch: true
                // say "Blue Line" to start talking (microphone listener; off by default)
                property bool wakeWord: false
                // speak Blue Line's answers out loud (English; Arabic stays text)
                property bool speakReplies: false
                // Good morning: the first time the computer is used each morning, Blue Line opens,
                // says good morning and does what morningPrompt asks (off until the user turns it on)
                property bool morningBrief: false
                property string morningPrompt: ""
                property string morningDone: ""        // the date it last ran (YYYY-MM-DD)
                // Scheduled tasks (Settings > Blue Line > Tasks, or by asking Blue Line):
                // [{id, prompt, when: "morning" | "daily" | "once", time: "HH:MM", date: "YYYY-MM-DD",
                //   enabled, lastRun, lastAsked, done}]. morningBrief/morningPrompt are moved here.
                property var tasks: []
                // extra instructions added to the built-in system prompt
                property string extraPrompt: ""
            }

            // Notes vault (Obsidian-compatible Markdown with [[links]]), used by the
            // assistant's notes tools and the graph view (Super+Shift+N).
            property JsonObject notes: JsonObject {
                property string vaultDir: "~/Notes"
            }

            // Folders the assistant can search to answer from your documents and
            // lectures (PDF, Word, PowerPoint, OpenDocument, text).
            property JsonObject documents: JsonObject {
                property var folders: ["~/Documents"]
            }

            property JsonObject services: JsonObject {
                property real audioMaxVolume: 1.0
                property real audioStep: 0.05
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
