pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.theme
import qs.services
import "markdown.js" as Md

// Quick actions popup on selected text (Super+Shift+T).
// A small, see-through, movable card (it remembers where you leave it) that
// does not close when you click elsewhere. Text you select anywhere while it is
// open shows up in it; "Pick" freezes the screen so you can draw a circle around
// anything (text in pictures, buttons, video…); that part comes back with the
// circle drawn on it for the model, and its text read by tesseract. Fast, tool-free prompts via
// scripts/assistant.py; pictures go to the model too.
// IPC: qs -c sunbird ipc call quickactions toggle | open | close | pick | state
Scope {
    id: root

    property bool open: false
    property string monitor: ""
    property bool hasPointer: false
    property real pointerX: 0
    property real pointerY: 0

    // Text being acted on and where it came from
    // ("primary" | "clipboard" | "manual" | "picture").
    property string sourceText: ""
    property string sourceOrigin: "manual"
    property bool manualMode: false
    // A part of the screen the user picked (Pick button): its picture; the
    // text read from it (OCR) goes into sourceText.
    property string sourceImage: ""
    // true while the card is hidden so the user can draw around something or
    // while the picked picture is being read.
    property bool picking: false
    property bool reading: false
    property bool pickOverlayOpen: false
    property string pickMode: "box"     // "box" (Pick: drag a box) | "circle" (Mark: draw around it)
    property string pickShot: ""

    // Where the card sits on its screen (top-left corner, logical px). -1 =
    // the default place (top right, under the bar). Remembered across uses.
    property real posX: -1
    property real posY: -1
    readonly property string _posFile: Paths.stateDir + "/quickactions.json"

    // UI + request state.
    property int selectedIndex: 0
    property string activeAction: ""
    property bool askOpen: false
    property string customQuestion: ""
    property bool busy: false
    property string answer: ""
    property string error: ""
    property string statusNote: ""
    property bool copied: false
    property bool hasWtype: false

    readonly property bool assistantEnabled: Config.assistant.enabled
    readonly property string provider: Config.assistant.provider
    readonly property string model: provider === "ollama" ? Config.assistant.ollamaModel
        : provider === "openai" ? Config.assistant.openaiModel
        : provider === "anthropic" ? Config.assistant.anthropicModel : ""
    readonly property string baseUrl: provider === "ollama" ? Config.assistant.ollamaUrl
        : provider === "openai" ? Config.assistant.openaiUrl : "https://api.anthropic.com"
    readonly property string _script: Paths.scriptsDir + "/assistant.py"

    readonly property bool sourceIsArabic: Md.isMostlyArabic(sourceText)
    readonly property bool canReplace: (activeAction === "translate" || activeAction === "fix")
        && !busy && answer.length > 0

    readonly property var actions: [
        { id: "translate", num: "1", label: "Translate", icon: "translate" },
        { id: "explain",   num: "2", label: "Explain",   icon: "lightbulb" },
        { id: "summarise", num: "3", label: "Summarise", icon: "format_list_bulleted" },
        { id: "fix",       num: "4", label: "Fix grammar", icon: "spellcheck" },
        { id: "reply",     num: "5", label: "Reply",     icon: "reply" },
        { id: "ask",       num: "6", label: "Ask…",      icon: "help" }
    ]

    property string _pendingReq: ""
    property bool _stopping: false
    property bool _finished: false
    property bool _waitingCapture: false
    property string _lastUserPrompt: ""

    Component.onCompleted: wtypeCheckProc.running = true

    function labelFor(actionId: string): string {
        if (actionId === "translate") {
            if (!sourceText.trim())
                return "Translate";
            return sourceIsArabic ? "Translate → EN" : "Translate → AR";
        }
        for (let i = 0; i < actions.length; i++) {
            if (actions[i].id === actionId)
                return actions[i].label;
        }
        return actionId;
    }

    function _resetState(): void {
        stop();
        selectedIndex = 0;
        activeAction = "";
        askOpen = false;
        customQuestion = "";
        answer = "";
        error = "";
        statusNote = "";
        copied = false;
        _lastUserPrompt = "";
        sourceImage = "";
        picking = false;
        reading = false;
    }

    function show(): void {
        if (open)
            return;
        closing.stop();
        _resetState();
        monitor = Hypr.focusedMonitor?.name ?? (Quickshell.screens[0]?.name ?? "");
        hasPointer = false;
        _waitingCapture = true;

        if (cursorProc.running)
            cursorProc.running = false;
        cursorProc.running = true;

        if (captureProc.running)
            captureProc.running = false;
        captureProc.running = true;
        captureFallback.restart();
    }

    function showWithText(text: string, origin: string): void {
        closing.stop();
        _resetState();
        monitor = Hypr.focusedMonitor?.name ?? (Quickshell.screens[0]?.name ?? "");
        hasPointer = false;
        _waitingCapture = false;
        captureFallback.stop();
        const t = text || "";
        sourceText = t;
        sourceOrigin = t.trim().length > 0 ? (origin || "primary") : "manual";
        manualMode = t.trim().length === 0;
        open = true;
    }

    function hide(): void {
        if (pickProc.running)
            pickProc.running = false;
        pickOverlayOpen = false;
        picking = false;
        _waitingCapture = false;
        captureFallback.stop();
        if (captureProc.running)
            captureProc.running = false;
        stop();
        if (!open)
            return;
        open = false;
        closing.restart();
    }

    function toggle(): void {
        if (open || _waitingCapture)
            hide();
        else
            show();
    }

    function stop(): void {
        if (!busy && !chatProc.running)
            return;
        _stopping = true;
        _finished = true;
        busy = false;
        chatProc.running = false;
    }

    function _buildPrompt(actionId: string, text: string, question: string): var {
        if (actionId === "translate") {
            const toEn = Md.isMostlyArabic(text);
            return {
                system: toEn
                    ? "You are a precise translator. Translate the user's text into natural, clear English. Preserve formatting and line breaks. Output ONLY the translation, with no preamble, notes, or quotes."
                    : "You are a precise translator. Translate the user's text into natural, clear Modern Standard Arabic. Preserve formatting and line breaks. Output ONLY the translation, with no preamble, notes, or quotes.",
                user: text,
                chatLabel: toEn ? "Translate to English" : "Translate to Arabic"
            };
        }
        if (actionId === "explain") {
            return {
                system: "Explain the user's text simply and clearly in the same language as the text (Arabic if the text is in Arabic, English if in English). Keep it concise and easy for a student to understand.",
                user: text,
                chatLabel: "Explain"
            };
        }
        if (actionId === "summarise") {
            return {
                system: "Summarise the user's text into short, clear bullet points in the same language as the text (Arabic if the text is in Arabic, English if in English). Output ONLY the bullet points, with no introductory sentence.",
                user: text,
                chatLabel: "Summarise"
            };
        }
        if (actionId === "fix") {
            return {
                system: "Fix spelling, grammar, and punctuation errors in the user's text while keeping its original meaning, tone, and language (Arabic stays Arabic, English stays English). Preserve line breaks. Output ONLY the corrected text, with no explanations, preamble, or quotes.",
                user: text,
                chatLabel: "Fix spelling and grammar"
            };
        }
        if (actionId === "reply") {
            return {
                system: "Draft a natural, polite, concise reply to the user's message in the same language as the message (Arabic if Arabic, English if English). Output ONLY the reply text, ready to send, with no preamble or quotes.",
                user: text,
                chatLabel: "Draft a reply"
            };
        }
        const q = (question || "").trim();
        return {
            system: "Answer the user's question about the provided text concisely and clearly, in the language of the question (or the language of the text if unclear).",
            user: "Text:\n\"\"\"\n" + text + "\n\"\"\"\n\nQuestion: " + q,
            chatLabel: q
        };
    }

    // Prompts when the user picked a part of the screen: the picture goes to the
    // model too (it reads pictures), with the OCR text as a helper.
    function _buildPicturePrompt(actionId: string, text: string, question: string): var {
        const ocr = text ? "\n\nText read from the picture (may contain mistakes):\n\"\"\"\n" + text + "\n\"\"\"" : "";
        const lang = "Answer in Arabic if the text in the picture is Arabic, otherwise in English.";
        const intro = "The user picked this part of their own screen.";
        if (actionId === "translate")
            return { system: "You are a precise translator. " + intro + " Read the text in the picture and translate it: Arabic text into English, any other language into Arabic. Output ONLY the translation.", user: "Translate the text in this picture." + ocr, chatLabel: "Translate this picture's text" };
        if (actionId === "explain")
            return { system: intro + " Explain what it shows simply and clearly: name the thing, word or object, and what it means or does. " + lang, user: "What is this? Explain it." + ocr, chatLabel: "What is this?" };
        if (actionId === "summarise")
            return { system: intro + " Summarise its text into short bullet points. " + lang, user: "Summarise this." + ocr, chatLabel: "Summarise this picture" };
        if (actionId === "fix")
            return { system: intro + " Read the text in the picture and return it with spelling and grammar fixed, same language. Output ONLY the corrected text.", user: "Fix the text in this picture." + ocr, chatLabel: "Fix this picture's text" };
        if (actionId === "reply")
            return { system: intro + " It is a message. Draft a short, polite reply in the same language. Output ONLY the reply.", user: "Reply to this message." + ocr, chatLabel: "Reply to this" };
        const q = (question || "").trim();
        return { system: intro + " Answer the user's question about it, concisely, in the language of the question.", user: q + ocr, chatLabel: q };
    }

    // "Circle to search": hides the card, freezes the screen, lets the user draw
    // around anything, then comes back with that part (circle drawn on it for
    // the model) and the text read from it (tesseract, Arabic + English).
    function pickFromScreen(): void { _pick("box") }      // Pick: drag a box (slurp)
    function markFromScreen(): void { _pick("circle") }   // Mark: freeze, draw around it

    function _pick(mode: string): void {
        if (picking)
            return;
        stop();
        pickMode = mode;
        picking = true;                 // the window hides itself while picking
        pickDelay.restart();            // wait for the card to fade out before the screenshot
    }

    // Step 1: freeze the screen (a screenshot of the card's monitor, taken
    // after the card has faded out), then show the drawing overlay.
    function _startPick(): void {
        if (pickMode === "box")
            _startBox();
        else
            _startCircle();
    }

    // Pick: drag a box with slurp; that part is read and comes back.
    function _startBox(): void {
        const file = Paths.cacheDir + "/assistant/pick-" + Date.now() + ".png";
        pickProc.target = file;
        pickProc.command = ["sh", "-c",
            // a clear hint, a clearly darker screen and a coloured box; gives up
            // after 30 s so the card never stays hidden (Esc cancels at once).
            // </dev/null: when stdin is not a terminal slurp reads predefined
            // boxes from it, and our Process keeps stdin open, so slurp waited
            // there for minutes before showing anything.
            "notify-send -a 'Blue Line' -t 4000 -i screenshot_region 'Pick a part of the screen' 'Drag a box over what you want. Esc cancels.' 2>/dev/null; " +
            "mkdir -p \"$(dirname \"$1\")\" && g=$(timeout 30 slurp -d -b '#000000aa' -c '#f2b866ff' -s '#f2b86633' -w 3 </dev/null) || exit 3; " +
            "grim -g \"$g\" \"$1\" || exit 4; " +
            "magick \"$1\" -resize 200% -colorspace Gray -normalize \"$1.ocr.png\" 2>/dev/null || cp \"$1\" \"$1.ocr.png\"; " +
            "tesseract \"$1.ocr.png\" - -l ara+eng --psm 6 2>/dev/null; rm -f \"$1.ocr.png\"",
            "sh", file];
        pickProc.running = true;
    }

    // Mark: freeze the screen, then the drawing overlay.
    function _startCircle(): void {
        pickShot = Paths.cacheDir + "/assistant/screen-pick-" + Date.now() + ".png";
        shotProc.command = ["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && grim -o \"$2\" \"$1\"",
                            "sh", pickShot, monitor];
        shotProc.running = true;
    }

    function cancelPick(): void {
        pickOverlayOpen = false;
        picking = false;
        reading = false;
    }

    // Step 2: the user drew around something (points in the overlay's logical
    // coordinates). Crop around the drawing, draw it on the crop so the model
    // sees what was meant, and read the text of the clean crop.
    function finishPick(points: var, w: real, h: real, imgW: real, imgH: real): void {
        pickOverlayOpen = false;
        let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
        for (const p of points) {
            x0 = Math.min(x0, p.x); y0 = Math.min(y0, p.y);
            x1 = Math.max(x1, p.x); y1 = Math.max(y1, p.y);
        }
        const pad = 18;
        x0 = Math.max(0, x0 - pad); y0 = Math.max(0, y0 - pad);
        x1 = Math.min(w, x1 + pad); y1 = Math.min(h, y1 + pad);
        const sx = imgW > 0 ? imgW / w : 1, sy = imgH > 0 ? imgH / h : 1;
        const cx = Math.round(x0 * sx), cy = Math.round(y0 * sy);
        const cw = Math.max(8, Math.round((x1 - x0) * sx)), ch = Math.max(8, Math.round((y1 - y0) * sy));
        const poly = points.map(p => Math.round(p.x * sx - cx) + "," + Math.round(p.y * sy - cy)).join(" ");
        const base = pickShot.replace(/\.png$/, "");
        const clean = base + "-crop.png", marked = base + "-marked.png";
        const stroke = Math.max(3, Math.round(4 * sx));
        reading = true;
        picking = false;               // the card comes back, showing "Reading…"
        cropProc.marked = marked;
        cropProc.command = ["sh", "-c",
            "magick \"$1\" -crop \"$3x$4+$5+$6\" +repage \"$2\" && " +
            "magick \"$2\" -fill none -stroke '#f2b866' -strokewidth \"$9\" -draw \"polyline $8\" \"$7\" && " +
            // small picks: enlarge before reading, it helps tesseract a lot
            "magick \"$2\" -resize 200% -colorspace Gray -normalize \"$2.ocr.png\" && " +
            "tesseract \"$2.ocr.png\" - -l ara+eng --psm 6 2>/dev/null; rm -f \"$2.ocr.png\" \"$1\"",
            "sh", pickShot, clean, String(cw), String(ch), String(cx), String(cy), marked, poly, String(stroke)];
        cropProc.running = true;
    }

    // Cleans OCR output: joins broken lines, drops junk-only lines.
    function _cleanOcr(t: string): string {
        const lines = (t || "").split("\n").map(l => l.replace(/[|_~^`]+/g, " ").replace(/\s+/g, " ").trim())
            .filter(l => l.length > 1 && /[A-Za-z0-9\u0600-\u06FF]/.test(l));
        return lines.join("\n").trim();
    }

    function moveBy(dx: real, dy: real): void {
        posX = Math.round(posX + dx);
        posY = Math.round(posY + dy);
    }

    function savePosition(): void {
        Quickshell.execDetached(["sh", "-c", "mkdir -p \"$(dirname \"$1\")\" && printf '{\"x\":%s,\"y\":%s}' \"$2\" \"$3\" > \"$1\"",
            "sh", _posFile, String(posX), String(posY)]);
    }

    function triggerAction(actionId: string): void {
        if (!assistantEnabled)
            return;
        for (let i = 0; i < actions.length; i++) {
            if (actions[i].id === actionId) {
                selectedIndex = i;
                break;
            }
        }
        if (actionId === "ask") {
            askOpen = true;
            statusNote = "";
            error = "";
            return;
        }
        askOpen = false;
        runAction(actionId, "");
    }

    function runAction(actionId: string, question: string): void {
        if (!assistantEnabled)
            return;
        const text = (sourceText || "").trim();
        if (!text && !sourceImage) {
            manualMode = true;
            statusNote = "Select some text, pick a part of the screen, or type here.";
            return;
        }
        if (actionId === "ask") {
            const q = (question || customQuestion || "").trim();
            if (!q) {
                askOpen = true;
                return;
            }
            customQuestion = q;
        }
        if (!model) {
            activeAction = actionId;
            answer = "";
            error = provider === "ollama"
                ? "No model chosen. Pull one with ollama pull <name> and pick it in Settings › Assistant."
                : "No model chosen. Pick one in Settings › Assistant.";
            return;
        }

        stop();
        activeAction = actionId;
        answer = "";
        error = "";
        statusNote = "";
        copied = false;

        const built = sourceImage ? _buildPicturePrompt(actionId, text, customQuestion)
                                  : _buildPrompt(actionId, text, customQuestion);
        _lastUserPrompt = actionId === "ask"
            ? customQuestion + "\n\n" + text
            : built.chatLabel + ":\n\n" + text;

        const req = {
            provider: provider,
            baseUrl: baseUrl,
            model: model,
            system: built.system,
            tools: false,
            messages: [{ role: "user", content: built.user, images: sourceImage ? [sourceImage] : [] }]
        };

        _stopping = false;
        _finished = false;
        _pendingReq = JSON.stringify(req) + "\n";
        busy = true;
        chatProc.running = true;
    }

    function copyText(txt: string): void {
        if (!txt)
            return;
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", txt]);
    }

    function copyAnswer(): void {
        if (!answer)
            return;
        copyText(answer);
        copied = true;
        statusNote = "";
        copiedReset.restart();
    }

    function replaceSelection(): void {
        if (!canReplace)
            return;
        copyText(answer);
        if (hasWtype) {
            hide();
            pasteDelay.restart();
        } else {
            copied = true;
            statusNote = "Copied — press Ctrl+V";
            copiedReset.restart();
        }
    }

    function openInChat(): void {
        if (!answer)
            return;
        const userMsg = _lastUserPrompt || sourceText;
        const ans = answer;
        // Load into the shell's Assistant singleton as a new conversation.
        Assistant.newChat();
        const now = new Date().toISOString();
        Assistant.currentChatId = Assistant._newChatId();
        Assistant._currentChatCreated = now;
        Assistant._currentChatTitle = Assistant._makeTitle(userMsg);
        Assistant.messages = [
            { role: "user", content: userMsg, error: false, images: [] },
            { role: "assistant", content: ans, error: false, images: [] }
        ];
        Assistant._saveCurrentChat();
        hide();
        Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "assistant", "open"]);
    }

    function openAssistantSettings(): void {
        Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "settings", "openPage", "Assistant"]);
        hide();
    }

    function _onEvent(line: string): void {
        let ev;
        try {
            ev = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (_finished)
            return;
        if (ev.t === "delta") {
            answer += ev.text || "";
        } else if (ev.t === "done") {
            busy = false;
            _finished = true;
        } else if (ev.t === "error") {
            error = ev.msg || "Something went wrong.";
            busy = false;
            _finished = true;
        }
    }

    Timer {
        id: closing
        interval: Tokens.anim.duration.normal + 30
    }

    Timer {
        id: copiedReset
        interval: 1800
        onTriggered: root.copied = false
    }

    Timer {
        id: pasteDelay
        interval: Tokens.anim.duration.normal + 70
        onTriggered: Quickshell.execDetached(["wtype", "-M", "ctrl", "v", "-m", "ctrl"])
    }

    Timer {
        id: captureFallback
        interval: 350
        onTriggered: {
            if (!root._waitingCapture)
                return;
            root._waitingCapture = false;
            root.sourceText = "";
            root.sourceOrigin = "manual";
            root.manualMode = true;
            root.open = true;
        }
    }

    Timer {
        id: pickDelay
        interval: Tokens.anim.duration.normal + 60
        onTriggered: root._startPick()
    }

    Process {
        id: pickProc

        property string target: ""

        stdout: StdioCollector {
            id: pickOut
        }
        onExited: code => {
            root.picking = false;
            if (code === 3 || code === 4)          // Escape in slurp, or the shot failed
                return;
            root.sourceImage = pickProc.target;
            root.sourceText = root._cleanOcr(pickOut.text);
            root.sourceOrigin = "picture";
            root.manualMode = false;
            root.answer = "";
            root.error = "";
            root.activeAction = "";
            root.statusNote = root.sourceText ? "" : "No text found in this part — you can still ask about the picture.";
        }
    }

    Process {
        id: shotProc
        onExited: code => {
            if (code !== 0) {
                root.cancelPick();
                root.statusNote = "Could not take a picture of the screen.";
                return;
            }
            root.pickOverlayOpen = true;
        }
    }

    Process {
        id: cropProc

        property string marked: ""

        stdout: StdioCollector {
            id: cropOut
        }
        onExited: code => {
            root.reading = false;
            if (code !== 0 && !cropOut.text) {
                root.statusNote = "Could not read that part of the screen.";
                return;
            }
            root.sourceImage = cropProc.marked;       // the model sees the drawn circle
            root.sourceText = root._cleanOcr(cropOut.text);
            root.sourceOrigin = "picture";
            root.manualMode = false;
            root.answer = "";
            root.error = "";
            root.activeAction = "";
            root.statusNote = root.sourceText ? "" : "No text found there — ask about what it shows.";
        }
    }

    LazyLoader {
        active: root.pickOverlayOpen

        PickOverlay {
            panel: root
            shot: root.pickShot
            screen: Quickshell.screens.find(s => s.name === root.monitor) ?? Quickshell.screens[0]
        }
    }

    // While the card is open, any text the user selects anywhere shows up in it.
    Process {
        id: selectionWatch
        running: root.open && root.assistantEnabled
        command: ["wl-paste", "--primary", "--type", "text", "--watch", "sh", "-c", "cat; printf '\\036'"]
        stdout: SplitParser {
            splitMarker: "\u001e"
            onRead: data => {
                const t = (data || "").trim();
                if (!t || root.busy || root.picking || t === root.sourceText.trim())
                    return;
                if (root.manualMode && root.sourceOrigin === "manual" && root.sourceText.length > 0)
                    return;                          // the user is typing their own text
                root.sourceText = t;
                root.sourceOrigin = "primary";
                root.sourceImage = "";
                root.manualMode = false;
                root.statusNote = "";
            }
        }
    }

    FileView {
        id: posFile
        path: root._posFile
        printErrors: false
        onLoaded: {
            try {
                const p = JSON.parse(text());
                if (typeof p.x === "number" && typeof p.y === "number") {
                    root.posX = p.x;
                    root.posY = p.y;
                }
            } catch (e) {}
        }
    }

    Process {
        id: wtypeCheckProc
        command: ["sh", "-c", "command -v wtype >/dev/null 2>&1"]
        onExited: code => root.hasWtype = (code === 0)
    }

    // Reads primary selection first; falls back to clipboard; else empty.
    // Checks offered MIME types so binary images in clipboard are skipped.
    Process {
        id: captureProc
        command: ["sh", "-c",
            "read_sel() { " +
            "  types=$(timeout 0.25 wl-paste \"$@\" --list-types 2>/dev/null) || return 1; " +
            "  printf '%s\\n' \"$types\" | grep -qiE '^(text/|UTF8_STRING|STRING|TEXT)' || return 1; " +
            "  timeout 0.25 wl-paste \"$@\" --no-newline 2>/dev/null; " +
            "}; " +
            "txt=$(read_sel --primary); " +
            "if [ -n \"$(printf '%s' \"$txt\" | tr -d '[:space:]')\" ]; then printf 'PRIMARY\\n%s' \"$txt\"; exit 0; fi; " +
            "txt=$(read_sel); " +
            "if [ -n \"$(printf '%s' \"$txt\" | tr -d '[:space:]')\" ]; then printf 'CLIPBOARD\\n%s' \"$txt\"; exit 0; fi; " +
            "printf 'EMPTY\\n'"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root._waitingCapture)
                    return;
                root._waitingCapture = false;
                captureFallback.stop();
                const raw = this.text || "";
                const nl = raw.indexOf("\n");
                const tag = nl >= 0 ? raw.slice(0, nl).trim() : raw.trim();
                const body = nl >= 0 ? raw.slice(nl + 1) : "";
                if (tag === "PRIMARY" && body.trim().length > 0) {
                    root.sourceText = body;
                    root.sourceOrigin = "primary";
                    root.manualMode = false;
                } else if (tag === "CLIPBOARD" && body.trim().length > 0) {
                    root.sourceText = body;
                    root.sourceOrigin = "clipboard";
                    root.manualMode = false;
                } else {
                    root.sourceText = "";
                    root.sourceOrigin = "manual";
                    root.manualMode = true;
                }
                root.open = true;
            }
        }
    }

    // Reads global cursor position + monitors so the popup opens near the mouse
    // pointer on the monitor that contains it.
    Process {
        id: cursorProc
        command: ["sh", "-c",
            "c=$(hyprctl cursorpos -j 2>/dev/null) || exit 1; " +
            "m=$(hyprctl monitors -j 2>/dev/null) || exit 1; " +
            "printf '{\"cursor\":%s,\"monitors\":%s}' \"$c\" \"$m\""]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(this.text);
                    const c = data.cursor;
                    const mons = data.monitors || [];
                    if (!c || typeof c.x !== "number" || typeof c.y !== "number")
                        return;
                    let mon = null;
                    for (let i = 0; i < mons.length; i++) {
                        const m = mons[i];
                        const sc = m.scale || 1;
                        const rotated = (m.transform || 0) % 2 === 1;
                        const w = (rotated ? m.height : m.width) / sc;
                        const h = (rotated ? m.width : m.height) / sc;
                        if (c.x >= m.x && c.x < m.x + w && c.y >= m.y && c.y < m.y + h) {
                            mon = m;
                            break;
                        }
                    }
                    if (!mon)
                        mon = mons.find(m => m.focused) || mons[0];
                    if (mon) {
                        root.monitor = mon.name;
                        root.pointerX = c.x - mon.x;
                        root.pointerY = c.y - mon.y;
                        root.hasPointer = true;
                    }
                } catch (e) {
                    // Fall back to centred on the focused screen.
                }
            }
        }
    }

    Process {
        id: chatProc
        command: ["python3", root._script, "chat"]
        stdinEnabled: true
        onStarted: {
            chatProc.write(root._pendingReq);
            root._pendingReq = "";
        }
        stdout: SplitParser {
            onRead: data => root._onEvent(data)
        }
        onExited: code => {
            if (root.busy && !root._finished && !root._stopping) {
                root.error = "The assistant stopped unexpectedly (exit " + code + ").";
                root.busy = false;
                root._finished = true;
            }
        }
    }

    LazyLoader {
        active: root.open || closing.running

        QuickActionsWindow {
            panel: root
            screen: Quickshell.screens.find(s => s.name === root.monitor) ?? Quickshell.screens[0]
        }
    }

    IpcHandler {
        target: "quickactions"

        function toggle(): void { root.toggle() }
        function open(): void { root.show() }
        function close(): void { root.hide() }
        function openWithText(text: string): void { root.showWithText(text, text.trim() ? "primary" : "manual") }
        function cancelPick(): void { root.cancelPick() }
        function mark(): void {
            if (!root.open)
                root.showWithText("", "manual");
            root.markFromScreen();
        }
        function pick(): void {
            if (!root.open)
                root.showWithText("", "manual");
            root.pickFromScreen();
        }
        function state(): string {
            return JSON.stringify({
                open: root.open,
                mapped: root.open || closing.running,
                monitor: root.open ? root.monitor : null,
                origin: root.sourceOrigin,
                manualMode: root.manualMode,
                textLength: root.sourceText.length,
                picture: root.sourceImage,
                picking: root.picking,
                pos: [root.posX, root.posY],
                activeAction: root.activeAction,
                busy: root.busy,
                answerLength: root.answer.length,
                error: root.error,
                hasWtype: root.hasWtype
            });
        }
    }
}
