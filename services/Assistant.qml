pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// AI assistant: the chat state and the talking to the AI provider.
// The HTTP work lives in scripts/assistant.py; this file runs it and reads
// its JSON lines. The UI is modules/assistant/ and Settings > Assistant.
//
// Providers: "ollama" (local, nothing leaves the computer), "openai" (any
// OpenAI-compatible API), "anthropic" (Claude). Keys are kept by the script
// in ~/.local/share/sunbird/keys, never in config.json.
Singleton {
    id: root

    readonly property bool enabled: Config.assistant.enabled
    readonly property string provider: Config.assistant.provider
    readonly property string model: provider === "ollama" ? Config.assistant.ollamaModel
        : provider === "openai" ? Config.assistant.openaiModel
        : provider === "anthropic" ? Config.assistant.anthropicModel
        : provider === "claude" ? Config.assistant.claudeModel : ""
    readonly property string baseUrl: provider === "ollama" ? Config.assistant.ollamaUrl
        : provider === "openai" ? Config.assistant.openaiUrl : "https://api.anthropic.com"

    // [{ role: "user"|"assistant", content: string, error: bool, images: [path] }]
    // plus tool steps while the agent works:
    // { role: "tool", id, title, detail, state, output, images }
    //   state: "pending" | "confirm" (waiting for approve/deny) | "running"
    //          | "done" | "error" | "denied"
    property var messages: []
    // Pictures waiting to go with the next message (file paths).
    property var attachments: []
    // The current model can read pictures (Ollama tells; online: assumed yes).
    property bool vision: false
    property bool busy: false
    property string error: ""

    property var models: []
    property bool modelsLoading: false
    readonly property bool needsKey: provider === "openai" || provider === "anthropic"
    property bool hasKey: false
    property bool ollamaRunning: false
    // The agent may use tools (Config.assistant.tools).
    readonly property bool toolsEnabled: Config.assistant.tools
    // id of the tool step waiting for approve()/deny(), "" when none
    property string pendingConfirm: ""
    // short info line from the backend, e.g. "This model cannot use tools"
    property string notice: ""

    // Persistent data root ($XDG_DATA_HOME/sunbird/assistant/)
    readonly property string dataDir: (Quickshell.env("XDG_DATA_HOME") || (Paths.home + "/.local/share")) + "/sunbird/assistant"
    readonly property string blackboxDir: dataDir + "/blackbox"
    readonly property string userMemoryPath: dataDir + "/memory/USER.md"
    readonly property string notesMemoryPath: dataDir + "/memory/NOTES.md"
    readonly property int userMemoryLimit: 1200
    readonly property int notesMemoryLimit: 1500

    // Tools that must always ask for approval on every call (matches scripts/assistant_tools/__init__.py NEVER_ALWAYS).
    readonly property var neverAlwaysTools: [
        "run_command", "write_file", "edit_file", "move_path",
        "trash_path", "make_folder", "write_note", "append_to_note"
    ]

    // Friendly names for tools in scripts/assistant_tools/*.py (used in Settings > Permissions
    // and as a fallback title -> tool-name map if an event omits "tool").
    readonly property var _toolLabels: ({
        "append_to_note": "Append to a note",
        "bluetooth": "Bluetooth",
        "brightness": "Screen brightness",
        "cancel_reminder": "Cancel a reminder",
        "do_not_disturb": "Do Not Disturb",
        "edit_file": "Edit a file",
        "link_notes": "Link notes",
        "list_files": "Look in a folder",
        "list_notes": "List notes",
        "list_reminders": "Check reminders",
        "look_at_screen": "Look at the screen",
        "make_folder": "Create a folder",
        "media": "Media playback",
        "memory": "Memory",
        "mic": "Microphone",
        "move_path": "Move or rename",
        "night_light": "Night light",
        "open_app": "Open an app",
        "power_profile": "Power profile",
        "read_file": "Read a file",
        "read_note": "Read a note",
        "read_web_page": "Read a web page",
        "run_command": "Run a command",
        "screen_off": "Turn screen off",
        "search_chats": "Search past chats",
        "search_notes": "Search notes",
        "set_bar_style": "Change the bar style",
        "set_reminder": "Set a reminder",
        "set_setting": "Change a Sunbird setting",
        "set_wallpaper": "Change the wallpaper",
        "shell_panel": "Open a Sunbird panel",
        "system_status": "Check the system",
        "trash_path": "Move to Trash",
        "volume": "Audio volume",
        "web_search": "Search the web",
        "wifi": "Wi-Fi",
        "write_file": "Write a file",
        "write_note": "Write a note"
    })

    // Sanitized list of always-allowed tool names from Config.assistant.alwaysAllow.
    // Maintained as an explicit property (not just a binding) because JsonObject's
    // `property var` array mutations do not always notify bindings synchronously.
    property var alwaysAllowedTools: []

    function _sanitizeAlwaysAllow(raw: var): var {
        if (!raw || typeof raw.length !== "number")
            return [];
        const out = [];
        for (let i = 0; i < raw.length; i++) {
            const name = typeof raw[i] === "string" ? raw[i].trim() : "";
            if (name && root.neverAlwaysTools.indexOf(name) < 0 && out.indexOf(name) < 0)
                out.push(name);
        }
        return out;
    }

    function _syncAlwaysAllowed(): void {
        if (root._alwaysAllowSaving)
            return;
        const next = root._sanitizeAlwaysAllow(Config.assistant.alwaysAllow);
        const cur = root.alwaysAllowedTools || [];
        if (next.length === cur.length && next.every((v, idx) => cur[idx] === v))
            return;
        root.alwaysAllowedTools = next;
    }

    function _commitAlwaysAllow(next: var): void {
        root.alwaysAllowedTools = next;
        root._alwaysAllowSaving = true;
        alwaysAllowGuard.restart();
        if (!alwaysAllowCommit.running) {
            Config.set("assistant.alwaysAllow", next);
            alwaysAllowCommit.start();
        } else {
            root._alwaysAllowQueued = true;
        }
    }

    // Saved chats metadata: [{ id, title, created, updated }], newest first
    property var chats: []
    property string currentChatId: ""
    // Stored in $XDG_DATA_HOME/sunbird/assistant/settings.json
    property bool saveChats: true

    // Parsed lines and char counts from memory/USER.md and memory/NOTES.md
    property var userMemoryLines: []
    property var notesMemoryLines: []
    property int userMemoryChars: 0
    property int notesMemoryChars: 0

    readonly property string _script: Paths.scriptsDir + "/assistant.py"
    readonly property string _memScript: Paths.scriptsDir + "/assistant_tools/memory.py"
    // Screenshots / pasted pictures for the chat live here (cleared on clear()).
    readonly property string _picDir: Paths.cacheDir + "/assistant"
    property string _pending: ""      // request line waiting for the process to start
    property bool _stopping: false
    property bool _finished: false
    property bool _alwaysAllowSaving: false
    property bool _alwaysAllowQueued: false
    property string _answer: ""
    property string _currentChatCreated: ""
    property string _currentChatTitle: ""
    property string _queuedSavePayload: ""
    property bool _cleanAfterSave: false
    property var _opQueue: []
    property var _memOpQueue: []

    readonly property string systemPrompt: [
        "Your name is Blue Line (in Arabic: بلو لاين). You are a helpful general assistant built into Sunbird, the desktop of this computer (Arch Linux with the Hyprland window manager). When asked who you are, say you are Blue Line.",
        "Help with anything the user asks: everyday questions, writing, translation, study, maths, code, explaining pictures, as well as questions about this computer.",
        "Always answer in the language the user writes in (Arabic in Arabic, English in English). Be clear and friendly and match the length to the question; the user may not be a Linux expert, so explain computer things plainly and put exact commands in code blocks.",
        "Sunbird facts: Super+Space opens the app launcher, Super+D the dashboard, Super+I Settings, Super+W the wallpaper picker, Super+R restarts the shell. Colours follow the wallpaper. Settings are in ~/.config/sunbird/config.json. Packages come from pacman (official) or an AUR helper.",
        "Before suggesting a command that deletes data or changes the system, say what it does. Never invent Sunbird features, facts or sources; if you are not sure, say so."
    ].join(" ") + (Config.assistant.extraPrompt ? "\n\n" + Config.assistant.extraPrompt : "")

    // --- Blue Line on the screen (modules/assistant/Companion.qml) ---------------
    // Requests that start there (the ask box by the pointer, a scheduled task while it
    // is on) also send their events to it, so the character shows the turn.
    signal companionEvent(var ev)
    signal stopped()                    // the user stopped an answer (Blue Line takes its drawing away)
    property bool companionActive: false      // the overlay is up (set by Companion.qml)
    property bool viaCompanion: false         // the running request shows on the character
    property bool _companionNext: false
    property string companionChatId: ""
    property real _companionAt: 0
    readonly property string companionNote: "You are shown on the user's screen as a small character beside the mouse "
        + "pointer, and you talk through small speech bubbles. Keep replies short: one to three short sentences in plain "
        + "words, no headings or tables. When the answer is a list or steps, write one short sentence, then 3 to 6 short "
        + "lines that start with '- ' (they show on a card beside you). Use tools when they are needed, one step at a "
        + "time, and never say something is done unless a tool result shows it. "
        + "Marking and teaching are different. Mark (in Arabic: علم لي على، علملي، وين، ورجيني، دلني): find the thing "
        + "on the screen and draw a ring or a target right on it with the draw tool (look_at_screen first); the mark "
        + "itself must show where it is, not only a caption. Teach (in Arabic: علمني، اشرح، فهمني): explain with "
        + "the draw tool's cards beside the window (card, flow, table, timeline, mindmap, math, photo, quiz; deep: "
        + "true for teach me or walk me through). Everything you say, in bubbles, "
        + "in the lines of each drawing beat and on the cards, is in the user's language: Arabic when they write or "
        + "speak Arabic."

    function companionAsk(text: string): void {
        const t = (text || "").trim();
        if (!t)
            return;
        if (root.busy)
            root.stop();
        // a new chat after 15 minutes away, or when the panel moved to another chat
        if (!root.currentChatId || root.currentChatId !== root.companionChatId || Date.now() - root._companionAt > 15 * 60000)
            root.newChat();
        root._companionNext = true;
        root.send(t);
    }

    // --- public API ------------------------------------------------------------

    function send(text: string): void {
        const viaC = root._companionNext;           // read once: an early return must not leave it set
        root._companionNext = false;
        const pics = root.attachments.slice();
        const t = (text || "").trim() || (pics.length ? "What is in this picture?" : "");
        if (!t || root.busy)
            return;
        if (!root.model) {
            root.error = root.provider === "ollama"
                ? "No model chosen. Get one with: ollama pull <name>, then pick it in Settings > Assistant."
                : "No model chosen. Pick one in Settings > Assistant.";
            return;
        }
        root.error = "";
        if (pics.length && !root.vision) {
            root.error = "This model cannot read pictures. Pick one that can (for example gemma4) or remove the picture.";
            return;
        }
        if (!root.currentChatId) {
            root.currentChatId = root._newChatId();
            root._currentChatCreated = new Date().toISOString();
            root._currentChatTitle = root._makeTitle(t);
        } else if (!root._currentChatTitle) {
            root._currentChatTitle = root._makeTitle(t);
        }
        const history = root.messages.filter(m => (m.role === "user" || m.role === "assistant") && !m.error && m.content)
            .map(m => ({ role: m.role, content: m.content, images: m.images || [] }));
        history.push({ role: "user", content: t + root._hiddenForModel, images: pics });
        root._hiddenForModel = "";
        root.viaCompanion = viaC && root.companionActive;
        if (root.viaCompanion) {
            root.companionChatId = root.currentChatId;
            root._companionAt = Date.now();
        }
        const req = {
            provider: root.provider,
            baseUrl: root.baseUrl,
            model: root.model,
            system: root.systemPrompt + (root.viaCompanion ? "\n\n" + root.companionNote : ""),
            tools: root.toolsEnabled,
            companion: root.viaCompanion,       // drawing on the screen (the draw tool) while the character is on
            messages: history.slice(-400)       // assistant.py folds the older ones into a summary
        };
        root.messages = root.messages.concat([
            { role: "user", content: t, error: false, images: pics },
            { role: "assistant", content: "", error: false, images: [] }
        ]);
        root.attachments = [];
        root._answer = "";
        root.notice = "";
        root.pendingConfirm = "";
        root._stopping = false;
        root._finished = false;
        root._pending = JSON.stringify(req) + "\n";
        root.busy = true;
        if (root.viaCompanion)
            root.companionEvent({ t: "start" });
        chatProc.running = true;
    }

    // Answers a tool step in state "confirm".
    function approve(id: string): void { root._answerConfirm(id, true) }
    function deny(id: string): void { root._answerConfirm(id, false) }

    function toolNameForTitle(title: string): string {
        const clean = (title || "").trim();
        if (!clean)
            return "";
        const labels = root._toolLabels;
        const keys = Object.keys(labels);
        for (let i = 0; i < keys.length; i++) {
            if (labels[keys[i]] === clean)
                return keys[i];
        }
        return "";
    }

    function toolNameForStep(id: string, fallbackTitle: string): string {
        if (id) {
            const m = root.messages.find(x => x && x.role === "tool" && String(x.id || "") === id);
            if (m && m.tool)
                return String(m.tool);
            if (m && m.title) {
                const byMsgTitle = root.toolNameForTitle(String(m.title));
                if (byMsgTitle)
                    return byMsgTitle;
            }
        }
        return root.toolNameForTitle(fallbackTitle || "");
    }

    function toolLabel(name: string): string {
        const n = (name || "").trim();
        if (!n)
            return "";
        if (root._toolLabels[n])
            return root._toolLabels[n];
        const spaced = n.replace(/_/g, " ");
        return spaced.charAt(0).toUpperCase() + spaced.slice(1);
    }

    function canAlwaysAllow(toolName: string): bool {
        const n = (toolName || "").trim();
        return n.length > 0 && root.neverAlwaysTools.indexOf(n) < 0;
    }

    function addAlwaysAllow(toolName: string): bool {
        const n = (toolName || "").trim();
        if (!root.canAlwaysAllow(n))
            return false;
        const base = root.alwaysAllowedTools.length > 0 || root._alwaysAllowSaving
            ? root.alwaysAllowedTools
            : root._sanitizeAlwaysAllow(Config.assistant.alwaysAllow);
        const next = base.slice();
        if (next.indexOf(n) < 0)
            next.push(n);
        root._commitAlwaysAllow(next);
        return true;
    }

    function removeAlwaysAllow(toolName: string): void {
        const n = (toolName || "").trim();
        if (!n)
            return;
        const base = root.alwaysAllowedTools.length > 0 || root._alwaysAllowSaving
            ? root.alwaysAllowedTools
            : root._sanitizeAlwaysAllow(Config.assistant.alwaysAllow);
        const next = base.filter(x => x !== n);
        root._commitAlwaysAllow(next);
    }

    // Approves this call AND adds its tool to Config.assistant.alwaysAllow.
    function approveAlways(id: string, fallbackTitle: string): void {
        const resolved = root._toolLabels[fallbackTitle || ""]
            ? (fallbackTitle || "")
            : root.toolNameForStep(id, fallbackTitle || "");
        if (root.canAlwaysAllow(resolved)) {
            root.addAlwaysAllow(resolved);
            if (id)
                root._setTool(id, { tool: resolved, alwaysAllowed: true });
        }
        root._answerConfirm(id, true);
    }

    function openBlackboxFolder(): void {
        Quickshell.execDetached(["sh", "-c", "mkdir -p \"$1\" && xdg-open \"$1\"", "sh", root.blackboxDir]);
    }

    function openNotesFolder(): void {
        const raw = (Config.notes.vaultDir || "~/Notes").trim() || "~/Notes";
        const expanded = raw.startsWith("~/")
            ? (Paths.home + raw.slice(1))
            : (raw === "~" ? Paths.home : raw);
        Quickshell.execDetached(["sh", "-c", "mkdir -p \"$1\" && xdg-open \"$1\"", "sh", expanded]);
    }

    function openNotesGraph(): void {
        Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "notes", "open"]);
    }

    function _answerConfirm(id: string, ok: bool): void {
        if (!root.busy || !id)
            return;
        chatProc.write(JSON.stringify({ id: id, ok: ok }) + "\n");
        root._setTool(id, { state: ok ? "running" : "denied" });
        if (root.pendingConfirm === id)
            root.pendingConfirm = "";
    }

    function stop(): void {
        if (!root.busy)
            return;
        root._stopping = true;
        root.stopped();
        chatProc.running = false;
        if (root.viaCompanion)
            root.companionEvent({ t: "done" });
        root._finish();
    }

    function newChat(): void {
        if (root.busy)
            root.stop();
        root.currentChatId = "";
        root._currentChatCreated = "";
        root._currentChatTitle = "";
        root.messages = [];
        root.attachments = [];
        root.error = "";
        root.notice = "";
        root.pendingConfirm = "";
        if (saveChatProc.running)
            root._cleanAfterSave = true;
        else
            cleanProc.running = true;
    }

    function clear(): void { root.newChat() }

    // Text waiting to be put into the chat's input box (IPC prefill); the chat
    // view takes it and clears it.
    property string draft: ""

    // Starts a NEW chat and sends `text` as the user's message (IPC ask: used
    // by scripts/assistant-watch.py when the user clicks "Ask the assistant").
    // Words added for the model only (not shown in the chat), for the next send().
    property string _hiddenForModel: ""

    // Good morning (Settings > Blue Line > Good morning): a new chat that says good
    // morning and does what the user wrote in morningPrompt.
    function askMorning(prompt: string): void {
        const p = String(prompt || "").trim();
        if (!p || root.busy)
            return;
        const arabic = /[\u0600-\u06FF]/.test(p);
        root.newChat();
        root._hiddenForModel = "\n\n[This is the user's first time on the computer this morning. Greet them "
            + "warmly in " + (arabic ? "Arabic" : "English") + ", then do this for them: " + p + "]";
        root.send(arabic ? "صباح الخير ☀️" : "Good morning ☀️");
    }

    // Scheduled task: a new chat that shows the task and does it (the task box
    // in the bar shows the answer; "Open in Blue Line" opens this chat).
    function runTask(task: var): void {
        const p = String(task && task.prompt || "").trim();
        if (!p || root.busy)
            return;
        const arabic = /[\u0600-\u06FF]/.test(p);
        root.newChat();
        root._companionNext = root.companionActive;
        if (task.when === "morning") {
            root._hiddenForModel = "\n\n[This is the user's first time on the computer this morning. Greet them "
                + "warmly in " + (arabic ? "Arabic" : "English") + ", then do this for them: " + p + "]";
            root.send(arabic ? "صباح الخير ☀️" : "Good morning ☀️");
        } else {
            root._hiddenForModel = "\n\n[This is a task the user scheduled earlier" + (task.time ? " for " + task.time : "")
                + ". Do it now and give the result; keep it short.]";
            root.send(p);
        }
    }

    // The newest answer, for the task box.
    readonly property string lastAnswer: {
        for (let i = root.messages.length - 1; i >= 0; i--) {
            const m = root.messages[i];
            if (m.role === "assistant" && m.content)
                return m.content;
        }
        return "";
    }

    function askNew(text: string): void {
        const t = (text || "").trim();
        if (!t)
            return;
        root.newChat();
        root.send(t);
    }

    function refreshChats(): void {
        root._enqueueChatOp(["list-chats"]);
    }

    function openChat(id: string): void {
        const cid = (id || "").trim();
        if (!cid)
            return;
        if (root.busy)
            root.stop();
        root.attachments = [];
        root.error = "";
        root.notice = "";
        root.pendingConfirm = "";
        loadChatProc.targetId = cid;
        loadChatProc.command = ["python3", root._memScript, "load-chat", cid];
        if (loadChatProc.running)
            loadChatProc.running = false;
        loadChatProc.running = true;
    }

    function deleteChat(id: string): void {
        const cid = (id || "").trim();
        if (!cid)
            return;
        if (root.currentChatId === cid) {
            root.currentChatId = "";
            root._currentChatCreated = "";
            root._currentChatTitle = "";
            root._queuedSavePayload = "";
            if (root.busy)
                root.stop();
            root.messages = [];
            root.attachments = [];
            root.error = "";
            root.notice = "";
            root.pendingConfirm = "";
        }
        root._enqueueChatOp(["delete-chat", cid]);
    }

    function deleteAllChats(): void {
        root.currentChatId = "";
        root._currentChatCreated = "";
        root._currentChatTitle = "";
        root._queuedSavePayload = "";
        if (root.busy)
            root.stop();
        root.messages = [];
        root.attachments = [];
        root.error = "";
        root.notice = "";
        root.pendingConfirm = "";
        root._enqueueChatOp(["delete-all-chats"]);
    }

    function setSaveChats(on: bool): void {
        root.saveChats = on;
        settingsSaveProc.command = ["python3", root._memScript, "settings-save", on ? "true" : "false"];
        if (settingsSaveProc.running)
            settingsSaveProc.running = false;
        settingsSaveProc.running = true;
    }

    function refreshMemory(): void {
        userMemFile.reload();
        notesMemFile.reload();
    }

    function removeMemoryLine(file: string, index: int): void {
        if (index < 0)
            return;
        root._enqueueMemOp(["memory-remove-line", file, String(index)]);
    }

    function editMemoryFile(file: string): void {
        const target = file === "notes" ? "notes" : "user";
        editMemProc.targetFile = target;
        editMemProc.command = ["python3", root._memScript, "memory-ensure", target];
        if (editMemProc.running)
            editMemProc.running = false;
        editMemProc.running = true;
    }

    function forgetEverything(): void {
        root._enqueueMemOp(["memory-clear"]);
    }

    // --- pictures ----------------------------------------------------------------

    // Adds a picture file (path or file:// URL), e.g. from a file dialog or drop.
    function attach(path: string): void {
        const p = Paths.toLocal(path || "");
        if (p && root.attachments.indexOf(p) < 0)
            root.attachments = root.attachments.concat([p]);
    }

    function removeAttachment(index: int): void {
        const list = root.attachments.slice();
        list.splice(index, 1);
        root.attachments = list;
    }

    function clearAttachments(): void { root.attachments = [] }

    // what: "screen" (the focused screen), "region" (drag a box with slurp),
    // "clipboard" (a copied picture). The UI should hide itself first for
    // "screen" and "region" so the panel is not in the shot.
    function capture(what: string): void {
        const file = root._picDir + "/" + what + "-" + Date.now() + ".png";
        const q = s => "'" + s.replace(/'/g, "'\\''") + "'";
        let cmd;
        if (what === "region")
            cmd = `g=$(slurp </dev/null) || exit 1; grim -g "$g" ${q(file)}`;   // </dev/null: else slurp waits on stdin
        else if (what === "screen")
            cmd = `o=$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .name'); grim \${o:+-o "$o"} ${q(file)}`;
        else if (what === "clipboard")
            cmd = `wl-paste --list-types | grep -q '^image/' || exit 1; wl-paste --type image/png > ${q(file)} || wl-paste > ${q(file)}`;
        else
            return;
        captureProc.target = file;
        captureProc.what = what;
        captureProc.command = ["sh", "-c", `mkdir -p ${q(root._picDir)} && ${cmd}`];
        captureProc.running = true;
    }

    // --- Team: other models Blue Line can hand a task to (Settings > Team) ----
    property var teamModels: []          // [{provider, model, label, strengths}] you already have
    readonly property var team: Config.assistant.team || []

    function refreshTeamModels(): void {
        teamModelsProc.running = true;
    }

    function addTeammate(item: var): void {
        if (!item || !item.model)
            return;
        const list = root.team.filter(m => !(m.model === item.model && m.provider === item.provider));
        list.push({ provider: item.provider, model: item.model, strengths: item.strengths || "" });
        Config.set("assistant.team", list);
    }

    function removeTeammate(index: int): void {
        const list = root.team.slice();
        list.splice(index, 1);
        Config.set("assistant.team", list);
    }

    function setTeammateStrengths(index: int, text: string): void {
        const list = root.team.map(m => Object.assign({}, m));
        if (index < 0 || index >= list.length)
            return;
        list[index].strengths = String(text || "").trim();
        Config.set("assistant.team", list);
    }

    // Backup: tried when the chat model fails before answering (assistant.py answer/Fallback)
    readonly property var backup: Config.assistant.backup || []
    function setBackup(item: var): void {
        Config.set("assistant.backup", item && item.model ? [{ provider: item.provider, model: item.model }] : []);
    }

    // "Use for": requests of this kind go straight to this teammate (assistant_route.py)
    function setTeammateUse(index: int, kind: string): void {
        const list = root.team.map(m => Object.assign({}, m));
        if (index < 0 || index >= list.length)
            return;
        list[index].use = kind ? [kind] : [];
        Config.set("assistant.team", list);
    }

    // --- Tool servers (MCP), Settings > Blue Line > Tool servers --------------
    readonly property var mcpServers: Config.assistant.mcp || []
    property var mcpState: ({})          // name -> {ok, tools: [..], error}
    property string mcpBusy: ""          // name being checked ("*" = all)

    // "KEY=value" lines -> env (for a command), "Header: value" lines -> headers (for a link)
    function _mcpPairs(text: string, sep: string): var {
        const out = {};
        String(text || "").split("\n").forEach(l => {
            const i = l.indexOf(sep);
            if (i > 0)
                out[l.slice(0, i).trim()] = l.slice(i + 1).trim();
        });
        return out;
    }

    function addMcpServer(name: string, target: string, extra: string): string {
        name = String(name || "").trim();
        target = String(target || "").trim();
        if (!name || !target)
            return "Give it a name and a command or a link.";
        if (root.mcpServers.some(s => s.name.toLowerCase() === name.toLowerCase()))
            return "There is already a server with that name.";
        const isUrl = /^https?:\/\//.test(target);
        const srv = { name: name, enabled: true, trust: "ask" };
        if (isUrl) {
            srv.url = target;
            srv.headers = root._mcpPairs(extra, ":");
        } else {
            srv.command = target;
            srv.env = root._mcpPairs(extra, "=");
        }
        Config.set("assistant.mcp", root.mcpServers.concat([srv]));
        root.refreshMcp(name);
        return "";
    }

    function removeMcpServer(index: int): void {
        const list = root.mcpServers.slice();
        list.splice(index, 1);
        Config.set("assistant.mcp", list);
    }

    function setMcpServer(index: int, key: string, value: var): void {
        const list = root.mcpServers.map(s => Object.assign({}, s));
        if (index < 0 || index >= list.length)
            return;
        list[index][key] = value;
        Config.set("assistant.mcp", list);
    }

    function refreshMcp(name: string): void {
        if (mcpProc.running)
            return;
        root.mcpBusy = name || "*";
        // Config.set saves the file a moment later: wait so the script reads the new list
        mcpDelay.cmd = ["python3", root._script, "mcp-refresh"].concat(name ? [name] : []);
        mcpDelay.restart();
    }

    function mcpStatus(): void {
        if (mcpProc.running)
            return;
        mcpProc.command = ["python3", root._script, "mcp-status"];
        mcpProc.running = true;
    }

    Timer {
        id: mcpDelay
        property var cmd: []
        interval: 800
        onTriggered: {
            mcpProc.command = cmd;
            mcpProc.running = true;
        }
    }

    Process {
        id: mcpProc

        stdout: SplitParser {
            onRead: data => {
                try {
                    const ev = JSON.parse(data);
                    if (ev.t === "mcp") {
                        const s = Object.assign({}, root.mcpState);
                        s[ev.name] = { ok: ev.ok, tools: ev.tools || [], error: ev.error || "", unchecked: !!ev.unchecked };
                        root.mcpState = s;
                    }
                } catch (e) {}
            }
        }
        onExited: root.mcpBusy = ""
    }

    // --- Claude subscription (provider "claude"): signed in through the Claude app's program
    property var claudeState: ({ installed: true, loggedIn: false, account: "" })
    function claudeStatus(): void {
        if (!claudeProc.running) {
            claudeProc.command = ["python3", root._script, "claude-status"];
            claudeProc.running = true;
        }
    }
    function claudeLogin(account): void {      // account: an id, "new" for another subscription, or nothing
        Quickshell.execDetached(["python3", root._script, "claude-login"].concat(account === undefined ? [] : [account]));
        claudeRecheck.count = 0;
        claudeRecheck.start();
    }
    // Every Claude subscription signed in here (Settings: pick one, add one, remove one)
    property var claudeAccounts: []
    function claudeAccountsRefresh(): void {
        if (!claudeAccountsProc.running) {
            claudeAccountsProc.command = ["python3", root._script, "claude-accounts"];
            claudeAccountsProc.running = true;
        }
    }
    function claudeUse(id): void {
        Config.set("assistant.claudeAccount", id);
        root.claudeStatus();
    }
    function claudeRemove(id): void {
        if (!id)
            return;
        if (Config.assistant.claudeAccount === id)
            Config.set("assistant.claudeAccount", "");
        claudeRemoveProc.command = ["python3", root._script, "claude-remove", id];
        claudeRemoveProc.running = true;
    }
    Process {
        id: claudeRemoveProc
        onExited: root.claudeAccountsRefresh()
    }
    Process {
        id: claudeAccountsProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const ev = JSON.parse(this.text.trim().split("\n").pop());
                    if (ev.t === "claudeAccounts")
                        root.claudeAccounts = ev.list;
                } catch (e) {}
            }
        }
    }
    Timer {       // after Sign in: look again every 5 s for 3 minutes
        id: claudeRecheck
        property int count: 0
        interval: 5000
        repeat: true
        onTriggered: {
            root.claudeStatus();
            root.claudeAccountsRefresh();
            if (++count >= 36 || root.claudeState.loggedIn)
                stop();
        }
    }
    Process {
        id: claudeProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const ev = JSON.parse(this.text.trim().split("\n").pop());
                    if (ev.t === "claude")
                        root.claudeState = ev;
                } catch (e) {}
            }
        }
    }

    function refreshModels(): void {
        root.modelsLoading = true;
        modelsProc.command = ["python3", root._script, "models", root.provider, root.baseUrl];
        modelsProc.running = true;
    }

    function setEnabled(on: bool): void { Config.set("assistant.enabled", on) }

    function setProvider(p: string): void {
        if (["ollama", "openai", "anthropic", "claude"].indexOf(p) < 0 || p === root.provider)
            return;
        Config.set("assistant.provider", p);
        root.models = [];
        root.error = "";
    }

    function setModel(m: string): void {
        const key = root.provider === "ollama" ? "ollamaModel"
            : root.provider === "openai" ? "openaiModel"
            : root.provider === "claude" ? "claudeModel" : "anthropicModel";
        const changed = (m || "").trim() !== root.model;
        Config.set("assistant." + key, (m || "").trim());
        if (changed && root.provider === "ollama" && m && Config.assistant.contextAuto)
            calibrateTimer.restart();      // a new model: find how much it can read at once
    }

    // Biggest context that keeps the Ollama model fully on the graphics card with
    // 300 MB spare: at most 5.7 GB used on a 6 GB card (assistant.py calibrate; the user's limit).
    property bool calibrating: calibrateProc.running
    function calibrate(): void {
        if (root.provider !== "ollama" || !root.model || calibrateProc.running)
            return;
        if (root.busy) {                   // never reload the model in the middle of an answer
            calibrateTimer.restart();
            return;
        }
        calibrateProc.command = ["python3", root._script, "calibrate", root.model, "300"];
        calibrateProc.running = true;
    }

    // Switches to the next model in the list (wraps around).
    function nextModel(): void {
        if (root.models.length === 0)
            return;
        const i = root.models.indexOf(root.model);
        root.setModel(root.models[(i + 1) % root.models.length]);
    }

    function setBaseUrl(url: string): void {
        const u = (url || "").trim().replace(/\/+$/, "");
        if (root.provider === "ollama")
            Config.set("assistant.ollamaUrl", u || "http://localhost:11434");
        else if (root.provider === "openai")
            Config.set("assistant.openaiUrl", u || "https://api.openai.com/v1");
    }

    function saveKey(key: string): void {
        const k = (key || "").trim();
        if (!root.needsKey || !k)
            return;
        keyProc.input = k + "\n";
        keyProc.command = ["python3", root._script, "set-key", root.provider];
        keyProc.running = true;
    }

    function removeKey(): void {
        if (!root.needsKey)
            return;
        keyProc.input = "";
        keyProc.command = ["python3", root._script, "del-key", root.provider];
        keyProc.running = true;
    }

    // --- internals -------------------------------------------------------------

    function _newChatId(): string {
        return Date.now().toString(36) + "-" + Math.random().toString(36).slice(2, 8);
    }

    function _makeTitle(text: string): string {
        const clean = (text || "").replace(/\s+/g, " ").trim();
        if (!clean)
            return "New chat";
        if (clean.length <= 50)
            return clean;
        const cut = clean.slice(0, 49);
        const sp = cut.lastIndexOf(" ");
        return (sp > 28 ? cut.slice(0, sp) : cut).trim() + "…";
    }

    function _parseMemoryText(raw: string): var {
        const lines = (raw || "").split(/\r?\n/).map(s => s.trim()).filter(s => s.length > 0);
        return { lines: lines, chars: lines.length > 0 ? lines.join("\n").length : 0 };
    }

    function _applyMemoryState(mem: var): void {
        if (!mem)
            return;
        if (mem.user) {
            root.userMemoryLines = mem.user.lines || [];
            root.userMemoryChars = mem.user.chars || 0;
        }
        if (mem.notes) {
            root.notesMemoryLines = mem.notes.lines || [];
            root.notesMemoryChars = mem.notes.chars || 0;
        }
    }

    function _saveCurrentChat(): void {
        if (!root.saveChats || !root.currentChatId || root.messages.length === 0)
            return;
        const now = new Date().toISOString();
        if (!root._currentChatCreated)
            root._currentChatCreated = now;
        if (!root._currentChatTitle) {
            const firstUser = root.messages.find(m => m && m.role === "user" && m.content);
            root._currentChatTitle = root._makeTitle(firstUser ? firstUser.content : "New chat");
        }
        const payload = JSON.stringify({
            id: root.currentChatId,
            title: root._currentChatTitle,
            created: root._currentChatCreated,
            updated: now,
            provider: root.provider,
            model: root.model,
            messages: root.messages
        }) + "\n";
        if (saveChatProc.running) {
            root._queuedSavePayload = payload;
            return;
        }
        saveChatProc.input = payload;
        saveChatProc.savingId = root.currentChatId;
        saveChatProc.running = true;
    }

    function _enqueueChatOp(args: var): void {
        root._opQueue = root._opQueue.concat([args]);
        root._pumpChatOp();
    }

    function _pumpChatOp(): void {
        if (chatOpProc.running || saveChatProc.running || root._opQueue.length === 0)
            return;
        const next = root._opQueue[0];
        root._opQueue = root._opQueue.slice(1);
        chatOpProc.command = ["python3", root._memScript].concat(next);
        chatOpProc.running = true;
    }

    function _enqueueMemOp(args: var): void {
        root._memOpQueue = root._memOpQueue.concat([args]);
        root._pumpMemOp();
    }

    function _pumpMemOp(): void {
        if (memOpProc.running || root._memOpQueue.length === 0)
            return;
        const next = root._memOpQueue[0];
        root._memOpQueue = root._memOpQueue.slice(1);
        memOpProc.command = ["python3", root._memScript].concat(next);
        memOpProc.running = true;
    }

    function _setLast(content: string, isError: bool): void {
        const list = root.messages.slice();
        if (list.length === 0 || list[list.length - 1].role !== "assistant")
            list.push({ role: "assistant", content: "", error: false, images: [] });
        list[list.length - 1] = { role: "assistant", content: content, error: isError, images: [] };
        root.messages = list;
    }

    function _finish(): void {
        root.busy = false;
        root._finished = true;
        root.pendingConfirm = "";
        if (root.messages.some(m => m.role === "tool" && ["pending", "confirm", "running"].indexOf(m.state) >= 0))
            root.messages = root.messages.map(m => m.role === "tool" && ["pending", "confirm", "running"].indexOf(m.state) >= 0
                ? Object.assign({}, m, { state: m.state === "running" ? "error" : "denied" }) : m);
        // An answer that was stopped before any text came in leaves no empty bubble.
        const last = root.messages[root.messages.length - 1];
        if (last && last.role === "assistant" && !last.content && !last.error)
            root.messages = root.messages.slice(0, -1);
        root._saveCurrentChat();
        root.refreshMemory();
    }

    // Adds or updates the tool step with this id.
    function _setTool(id: string, fields: var): void {
        let list = root.messages.slice();
        const i = list.findIndex(m => m.role === "tool" && m.id === id);
        if (i >= 0) {
            list[i] = Object.assign({}, list[i], fields);
        } else {
            // an empty assistant bubble before the first tool step goes away
            const last = list[list.length - 1];
            if (last && last.role === "assistant" && !last.content && !last.error)
                list.pop();
            list.push(Object.assign({ role: "tool", id: id, tool: "", title: "", detail: "", state: "pending",
                output: "", content: "", error: false, images: [], alwaysAllowed: false }, fields));
        }
        root.messages = list;
    }

    function _onEvent(line: string): void {
        let ev;
        try {
            ev = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (root._finished)
            return;
        if (root.viaCompanion)
            root.companionEvent(ev);
        if (ev.t === "delta") {
            root._answer += ev.text;
            root._setLast(root._answer, false);
        } else if (ev.t === "tool") {
            const title = ev.title || "";
            const tool = ev.tool || root.toolNameForTitle(title);
            const f = { title: title, detail: ev.detail || "", state: ev.state || "pending" };
            if (tool)
                f.tool = tool;
            if (ev.output !== undefined)
                f.output = ev.output;
            if (ev.images)
                f.images = ev.images;     // pictures a tool returned (e.g. a screenshot)
            root._setTool(String(ev.id), f);
            // e.g. the approval timed out (5 min): the Allow buttons go away
            if (root.pendingConfirm === String(ev.id) && f.state !== "confirm")
                root.pendingConfirm = "";
        } else if (ev.t === "confirm") {
            const title = ev.title || "";
            const tool = ev.tool || root.toolNameForTitle(title);
            const f = { title: title, detail: ev.detail || "", state: "confirm" };
            if (tool)
                f.tool = tool;
            root._setTool(String(ev.id), f);
            root.pendingConfirm = String(ev.id);
        } else if (ev.t === "step") {
            root._answer = "";      // the next text goes into a new bubble
        } else if (ev.t === "notice") {
            root.notice = ev.msg || "";
        } else if (ev.t === "done") {
            root._finish();
        } else if (ev.t === "error") {
            root.error = ev.msg || "Something went wrong.";
            if (root._answer)
                root._setLast(root._answer, false);
            else
                root._setLast(root.error, true);
            if (root.provider === "ollama" && /not running|cannot reach/.test(root.error))
                root.ollamaRunning = false;
            root._finish();
        }
    }

    function _checkKey(): void {
        if (!root.needsKey) {
            root.hasKey = false;
            return;
        }
        keyProc.input = "";
        keyProc.command = ["python3", root._script, "has-key", root.provider];
        keyProc.running = true;
    }

    function _checkVision(): void {
        if (!root.model) {
            root.vision = false;
            return;
        }
        if (root.provider !== "ollama") {
            root.vision = true;
            return;
        }
        infoProc.command = ["python3", root._script, "info", root.provider, root.baseUrl, root.model];
        infoProc.running = true;
    }

    onModelChanged: root._checkVision()
    onProviderChanged: {
        root._checkKey();
        if (root.enabled)
            root.refreshModels();
    }
    onEnabledChanged: if (root.enabled) {
        root._checkKey();
        root._checkVision();
        root.refreshModels();
    }
    Component.onCompleted: {
        root._syncAlwaysAllowed();
        root._checkKey();      // Settings shows "Key saved" even while the assistant is off
        root.refreshChats();
        root.refreshMemory();
        if (!root.enabled)
            return;
        root._checkVision();
        root.refreshModels();
    }

    Connections {
        target: Config
        function onReloaded(): void { root._syncAlwaysAllowed() }
    }

    Connections {
        target: Config.assistant
        function onAlwaysAllowChanged(): void { root._syncAlwaysAllowed() }
    }

    Timer {
        id: alwaysAllowCommit
        interval: 80
        repeat: false
        onTriggered: {
            if (root._alwaysAllowQueued) {
                root._alwaysAllowQueued = false;
                Config.set("assistant.alwaysAllow", root.alwaysAllowedTools);
                alwaysAllowGuard.restart();
            }
        }
    }

    Timer {
        id: alwaysAllowGuard
        interval: 300
        repeat: false
        onTriggered: {
            if (!alwaysAllowCommit.running && !root._alwaysAllowQueued) {
                root._alwaysAllowSaving = false;
                root._syncAlwaysAllowed();
            }
        }
    }

    FileView {
        id: settingsFile

        path: root.dataDir + "/settings.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(text());
                root.saveChats = parsed.saveChats !== false;
            } catch (e) {
                root.saveChats = true;
            }
        }
        onLoadFailed: root.saveChats = true
    }

    FileView {
        id: userMemFile

        path: root.userMemoryPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const parsed = root._parseMemoryText(text());
            root.userMemoryLines = parsed.lines;
            root.userMemoryChars = parsed.chars;
        }
        onLoadFailed: {
            root.userMemoryLines = [];
            root.userMemoryChars = 0;
        }
    }

    FileView {
        id: notesMemFile

        path: root.notesMemoryPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const parsed = root._parseMemoryText(text());
            root.notesMemoryLines = parsed.lines;
            root.notesMemoryChars = parsed.chars;
        }
        onLoadFailed: {
            root.notesMemoryLines = [];
            root.notesMemoryChars = 0;
        }
    }

    Process {
        id: chatProc

        command: ["python3", root._script, "chat"]
        stdinEnabled: true
        onStarted: {
            chatProc.write(root._pending);
            root._pending = "";
        }
        stdout: SplitParser {
            onRead: data => root._onEvent(data)
        }
        onExited: (code, status) => {
            if (root.busy && !root._finished && !root._stopping) {
                root.error = "The assistant stopped unexpectedly (exit " + code + ").";
                root._setLast(root._answer || root.error, !root._answer);
                root._finish();
            }
        }
    }

    Process {
        id: teamModelsProc

        command: ["python3", root._script, "team-models"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const ev = JSON.parse(this.text.trim().split("\n").pop());
                    if (ev.t === "team_models")
                        root.teamModels = ev.items || [];
                } catch (e) {}
            }
        }
    }

    Process {
        id: modelsProc

        stdout: StdioCollector {
            onStreamFinished: {
                root.modelsLoading = false;
                let ev = null;
                try {
                    ev = JSON.parse(this.text.trim().split("\n").pop());
                } catch (e) {}
                if (ev && ev.t === "models") {
                    root.models = ev.list;
                    if (root.provider === "ollama") {
                        root.ollamaRunning = true;
                        // No model yet, or the chosen one was removed (ollama rm):
                        // use the first one that is there.
                        if (ev.list.length > 0 && ev.list.indexOf(root.model) < 0)
                            root.setModel(ev.list[0]);
                    }
                } else {
                    root.models = [];
                    if (root.provider === "ollama")
                        root.ollamaRunning = false;
                }
            }
        }
    }

    Process {
        id: infoProc

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const ev = JSON.parse(this.text.trim().split("\n").pop());
                    root.vision = ev.t === "info" && ev.vision === true;
                } catch (e) {
                    root.vision = false;
                }
            }
        }
    }

    Process {
        id: captureProc

        property string target: ""
        property string what: ""

        onExited: code => {
            if (code === 0)
                root.attach(captureProc.target);
            else if (captureProc.what === "clipboard")
                root.error = "There is no picture in the clipboard.";
        }
    }

    Process {
        id: cleanProc

        command: ["sh", "-c", "rm -f \"$1\"/*.png", "sh", root._picDir]
    }

    Process {
        id: keyProc

        property string input: ""

        stdinEnabled: true
        onStarted: if (keyProc.input) {
            keyProc.write(keyProc.input);
            keyProc.input = "";
        }
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const ev = JSON.parse(this.text.trim().split("\n").pop());
                    if (ev.t === "key") {
                        const had = root.hasKey;
                        root.hasKey = ev.has;
                        if (ev.has && !had && root.enabled)
                            root.refreshModels();
                    } else if (ev.t === "error") {
                        root.error = ev.msg;
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: saveChatProc

        property string input: ""
        property string savingId: ""

        command: ["python3", root._memScript, "save-chat"]
        stdinEnabled: true
        onStarted: if (saveChatProc.input) {
            saveChatProc.write(saveChatProc.input);
            saveChatProc.input = "";
        }
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const ev = JSON.parse(this.text.trim().split("\n").pop());
                    if (ev && ev.ok) {
                        if (Array.isArray(ev.chats))
                            root.chats = ev.chats;
                        // Keep in-memory message image paths pointing at chats/<id>/
                        // so subsequent turns & cache cleanup never break them.
                        if (ev.chat && ev.chat.id === root.currentChatId
                            && !root.busy
                            && Array.isArray(ev.chat.messages)
                            && ev.chat.messages.length === root.messages.length) {
                            root.messages = ev.chat.messages;
                        }
                    }
                } catch (e) {}
            }
        }
        onExited: {
            if (root._queuedSavePayload) {
                const next = root._queuedSavePayload;
                root._queuedSavePayload = "";
                saveChatProc.input = next;
                saveChatProc.savingId = root.currentChatId;
                saveChatProc.running = true;
                return;
            }
            if (root._cleanAfterSave) {
                root._cleanAfterSave = false;
                cleanProc.running = true;
            }
            Qt.callLater(root._pumpChatOp);
        }
    }

    Process {
        id: loadChatProc

        property string targetId: ""

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const ev = JSON.parse(this.text.trim().split("\n").pop());
                    if (ev && ev.ok && ev.chat) {
                        root.currentChatId = ev.chat.id || loadChatProc.targetId;
                        root._currentChatCreated = ev.chat.created || "";
                        root._currentChatTitle = ev.chat.title || "";
                        root.messages = Array.isArray(ev.chat.messages) ? ev.chat.messages : [];
                    } else if (ev && ev.error) {
                        root.error = "Could not open chat: " + ev.error;
                        root.refreshChats();
                    }
                } catch (e) {
                    root.error = "Could not open chat.";
                    root.refreshChats();
                }
            }
        }
    }

    Process {
        id: chatOpProc

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const ev = JSON.parse(this.text.trim().split("\n").pop());
                    if (ev && ev.ok && Array.isArray(ev.chats))
                        root.chats = ev.chats;
                } catch (e) {}
            }
        }
        onExited: Qt.callLater(root._pumpChatOp)
    }

    Process {
        id: memOpProc

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const ev = JSON.parse(this.text.trim().split("\n").pop());
                    if (ev && ev.ok && ev.memory)
                        root._applyMemoryState(ev.memory);
                } catch (e) {}
                root.refreshMemory();
            }
        }
        onExited: Qt.callLater(root._pumpMemOp)
    }

    Process {
        id: editMemProc

        property string targetFile: "user"

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const ev = JSON.parse(this.text.trim().split("\n").pop());
                    if (ev && ev.ok && ev.path) {
                        Quickshell.execDetached(["xdg-open", ev.path]);
                        root.refreshMemory();
                    }
                } catch (e) {}
            }
        }
    }

    Process {
        id: settingsSaveProc

        onExited: settingsFile.reload()
    }

    // Keeps the Ollama model list current: a model pulled with `ollama pull`
    // shows up (and a removed one goes away) within a few seconds, and Ollama
    // started after the shell is noticed. One small local request.
    Timer {
        interval: root.ollamaRunning ? 10000 : 30000
        repeat: true
        running: root.enabled && root.provider === "ollama" && !root.busy
        onTriggered: if (!modelsProc.running) root.refreshModels()
    }

    Process {
        id: calibrateProc
    }

    Timer {
        id: calibrateTimer
        interval: 1500
        onTriggered: root.calibrate()
    }
}
