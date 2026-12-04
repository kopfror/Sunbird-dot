pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.services

// Blue Line on the screen: the character that lives by the pointer and talks in
// bubbles. Its body, bubbles, tool tags, cards and the ask box are Roamies' own
// web front end (modules/assistant/companion/web, AGPL-3.0), run by
// scripts/blueline-overlay.py in a see-through layer; this file starts that
// overlay and plays the part of Roamies' brain for it, with Blue Line's events
// (services/Assistant.qml companionEvent) turned into the messages it expects.
//
// Super+B (qs -c sunbird ipc call companion ask): the ask box by the pointer.
// IPC: companion ask | show | hide | state
Scope {
    id: root

    readonly property bool wanted: Config.assistant.enabled && Config.assistant.companion !== "off"
    property bool ready: false
    property int fails: 0
    property bool alive: true       // false between a crash and the next try
    property int askSeq: 0
    property var toolSeen: ({})
    property string spoken: ""
    // Hearing (scripts/blueline-hear.py): Super+Alt+B or the wake word "Blue Line"
    property bool hearing: false            // listening or writing down what was said
    property bool hearReady: false

    // wait: seconds to wait for speech to start (0: the hearing's own 7 s). A follow-up (after a reply) that hears
    // nothing sends Blue Line away.
    property real _listenWait: 0
    property bool _followUp: false
    function listen(wait: real): void {
        if (!root.ready || root.hearing)
            return;
        root._listenWait = wait || 0;
        if (!hear.running) {
            root._listenWhenReady = true;
            hear.running = true;
            return;
        }
        root.hearing = true;
        root._send({ host: "here" });
        root._send({ kind: "summon", show: true });
        root._voiceStop();
        if (Assistant.busy)
            Assistant.stop();
        root._send({ kind: "voice", type: "state", state: "listening" });
        // Taking turns on the graphics card: the voice waits in main memory while hearing works
        if (voice.running && root.voiceOnCard) {
            root._hearAfterPark = true;
            voice.write(JSON.stringify({ cmd: "park" }) + "\n");
        } else {
            hear.write(JSON.stringify({ cmd: "listen", wait: root._listenWait }) + "\n");
        }
    }
    property bool _listenWhenReady: false
    property bool voiceOnCard: false         // the voice model is on the graphics card (not parked)
    property bool _hearAfterPark: false

    // ---- the voice (scripts/blueline-voxtral.py) -------------------------------
    readonly property bool voiceOn: root.wanted && Config.assistant.companionVoice === true
    property int replySeq: 0
    property string replyId: ""
    property string _toSay: ""          // written but not yet given to the voice (an unfinished sentence)
    property int _saidChars: 0
    property real speakingUntil: 0

    // Plain words for the voice: no markdown, no code, no list lines (those show on a card).
    function _speakable(t: string): string {
        return String(t || "").replace(/```[\s\S]*?```/g, " ").replace(/`([^`]*)`/g, "$1")
            .split("\n").filter(l => !/^\s*([-*•]|\d+[.)])\s+/.test(l)).join(" ")
            .replace(/\[([^\]]+)\]\([^)]*\)/g, "$1").replace(/[*_#>|]/g, "").replace(/\s+/g, " ").trim();
    }
    function _say(text: string): void {
        const t = root._speakable(text);
        if (!t || !voice.running)
            return;
        const lang = /[\u0600-\u06FF]/.test(t) && (t.match(/[\u0600-\u06FF]/g).length > t.replace(/[^A-Za-z]/g, "").length) ? "ar" : "en";
        root._saidChars += t.length;
        voice.write(JSON.stringify({ cmd: "say", id: root.replyId, text: t, lang: lang }) + "\n");
    }
    // Hands over every finished sentence as the answer streams in.
    function _feedVoice(delta: string): void {
        if (!root.voiceOn)
            return;
        root._toSay += delta;
        const m = root._toSay.match(/^[\s\S]*[.!?؟\n](?=\s|$)/);
        if (m) {
            root._say(m[0]);
            root._toSay = root._toSay.slice(m[0].length);
        }
    }
    function _voiceStart(): void {
        if (!root.voiceOn)
            return;
        root.replySeq++;
        root.replyId = "r" + root.replySeq;
        root._toSay = "";
        root._saidChars = 0;
        voice.write(JSON.stringify({ cmd: "stop" }) + "\n");
        voice.write(JSON.stringify({ cmd: "warm" }) + "\n");   // onto the card while the answer is written
    }
    function _voiceEnd(): void {
        if (!root.voiceOn || !root.replyId)
            return;
        root._say(root._toSay);
        root._toSay = "";
        voice.write(JSON.stringify({ cmd: "end", id: root.replyId, chars: root._saidChars }) + "\n");
    }
    function _voiceStop(): void {
        if (voice.running)
            voice.write(JSON.stringify({ cmd: "stop" }) + "\n");
        root._send({ kind: "speech", stop: true });
    }
    function _fromVoice(line: string): void {
        let m;
        try {
            m = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (m.t === "pcm") {
            root.speakingUntil = Date.now() + 1500;
            root._send({ kind: "speech", id: m.id, pcm: m.pcm, rate: m.rate });
        } else if (m.t === "end") {
            root._send({ kind: "speech", id: m.id, end: true, chars: m.chars });

        } else if (m.t === "loaded" || m.t === "unparked") {
            root.voiceOnCard = true;
        } else if (m.t === "parked") {
            root.voiceOnCard = false;
            if (root._hearAfterPark) {
                root._hearAfterPark = false;
                hear.write(JSON.stringify({ cmd: "listen", wait: root._listenWait }) + "\n");
            }
        } else if (m.t === "loading") {
            // Only while an answer waits for it: warming up on its own (at start) shows nothing
            if (Assistant.busy && Assistant.viaCompanion)
                root._agent({ type: "thinking", text: "Waking up my voice…" });
        } else if (m.t === "notice" && m.msg) {
            if (Assistant.busy && Assistant.viaCompanion)
                root._agent({ type: "thinking", text: m.msg });
        } else if (m.t === "error") {
            // Only in the log: a voice engine's raw error (JSON from VoiceStudio) in Blue Line's bubble covered the cards
            console.log("blueline-voice:", m.msg);
        }
    }

    function _fromEar(line: string): void {
        let m;
        try {
            m = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (m.t === "ready") {
            root.hearReady = true;
            if (root._listenWhenReady) {
                root._listenWhenReady = false;
                root.listen(0);
            }
        } else if (m.t === "level") {
            root._send({ kind: "voice", type: "level", v: m.v });
        } else if (m.t === "partial") {
            root._send({ kind: "voice", type: "partial", text: m.text });   // the words so far, in the voice box
        } else if (m.t === "processing") {
            root._send({ kind: "voice", type: "state", state: "processing" });
        } else if (m.t === "final") {
            // In the 5 s after a reply, a lone word that its own reply ended with is its voice's tail, not the user:
            // it goes. (A lone "yes" or "اه" to its question is an answer and goes through.)
            const heardWords = String(m.text || "").trim().toLowerCase().replace(/[.,!?؟،]/g, "").split(/\s+/).filter(w => w);
            if (root._followUp && heardWords.length < 2 && (!heardWords.length || root.spoken.toLowerCase().slice(-80).includes(heardWords[0]))) {
                root._followUp = false;
                root.hearing = false;
                hear.write(JSON.stringify({ cmd: "unload" }) + "\n");
                root._send({ kind: "voice", type: "state", state: "idle", cancelled: true });
                root._send({ kind: "summon" });
                return;
            }
            root._followUp = false;
            hear.write(JSON.stringify({ cmd: "unload" }) + "\n");    // the card goes back to the voice
            root._send({ kind: "voice", type: "final", text: m.text });
            if (root._dismissal(m.text)) {           // "I don't want anything": a kind line, and it goes
                root._goodbye(m.text);
                return;
            }
            Assistant.companionAsk(m.text);
        } else if (m.t === "idle") {
            root.hearing = false;
            if (root._followUp && m.cancelled && !Assistant.busy)
                root._send({ kind: "summon" });       // nothing said after its reply: it goes (the drawing stays)
            root._followUp = false;
            root._send({ kind: "voice", type: "state", state: "idle", cancelled: !!m.cancelled });
        } else if (m.t === "error") {
            root.hearing = false;
            root._send({ kind: "say", text: m.msg });
        }
    }

    // A short "no thanks / nothing / you can go" (Arabic or English): no question for the model, it just goes.
    function _dismissal(text: string): bool {
        const t = String(text || "").toLowerCase().replace(/[.,!?؟،"']/g, " ").replace(/\s+/g, " ").trim();
        if (!t || t.split(" ").length > 7)
            return false;
        return /^(لا )*(ما بدي|مش بدي|ما بدي اشي|ما بدي شي|ولا اشي|ولا شي|لا شكرا|لا يسلمو|خلص|بس هيك|مع السلامة|باي|ما في اشي|لا لا|لا مش لازم|لا ولا اشي)/.test(t)
            || /^(no )*(nothing|no thanks|no thank you|that's all|that's it|you can go|go away|bye|goodbye|never mind|i'm good|i'm fine|not now|no that's all|nope)\b/.test(t)
            || /(you can go|ما بدي اشي|ما بدي شي|بدي اشي لا)$/.test(t);
    }
    property int _byeSeq: 0
    function _goodbye(heard: string): void {
        const ar = /[\u0600-\u06FF]/.test(heard);
        const line = ar ? "تمام، إذا غيّرت رأيك أنا موجود." : "Alright, if you change your mind, I'm here.";
        root._send({ kind: "say", text: line });
        if (root.voiceOn && voice.running) {
            root._byeSeq++;
            voice.write(JSON.stringify({ cmd: "say", id: "bye" + root._byeSeq, text: line, lang: ar ? "ar" : "en" }) + "\n");
        }
        byeTimer.restart();
    }
    Timer {
        id: byeTimer
        interval: 4500
        onTriggered: if (!Assistant.busy && !root.hearing) root._send({ kind: "summon" })
    }

    function _send(m: var): void {
        if (overlay.running)
            overlay.write(JSON.stringify(m) + "\n");
    }
    function _agent(e: var): void { root._send({ kind: "agent", e: e }) }

    function ask(): void {
        if (!root.ready)
            return;
        root.askSeq++;
        root._send({ host: "here" });          // called: it comes to the screen you are on
        root._send({ kind: "summon", show: true });   // and out of hiding (it starts hidden)
        if (voice.running)                     // the voice gets onto the card while the question is typed
            voice.write(JSON.stringify({ cmd: "warm" }) + "\n");
        root._send({ kind: "ask", id: "ask-" + root.askSeq, bar: true, prompt: "Ask Blue Line…" });
    }

    function _setup(): void {
        root._send({ kind: "notch", on: false });
        root._send({ kind: "look", look: "jarvis" });             // the globe, called Blue Line
        root._send({ kind: "size", size: Config.assistant.companionSize || "default" });
        root._send({ kind: "sound", on: Config.assistant.companionSound !== false });
        if (voice.running)                     // ready before the first question (~5 s from its saved copy)
            voice.write(JSON.stringify({ cmd: "warm" }) + "\n");
        // No summon here: it stays hidden after Super+R (or a restart) until called (Super+B, talk, its name)
    }

    // What a Blue Line tool looks like on the character (Roamies' agent-tools.js
    // has look, screenshot, read, write, run and web; anything else shows its tag).
    function _anim(ev: var): var {
        const n = String(ev.tool || "");
        const d = String(ev.detail || "").split("\n")[0].slice(0, 60);
        if (n === "look_at_screen")
            return { tool: "look", variant: "screen" };
        if (n === "screenshot")
            return { tool: "screenshot", variant: /window/.test(d) ? "window" : "screen" };
        if (n === "web_search")
            return { tool: "web", variant: "search", detail: d };
        if (n === "read_web_page")
            return { tool: "web", variant: "fetch", detail: d };
        if (n === "run_command")
            return { tool: "run", variant: "progress", detail: d };
        if (/^(search_|find_)/.test(n))
            return { tool: "read", variant: "search", detail: d };
        if (/^list_/.test(n))
            return { tool: "read", variant: "many", detail: d };
        if (/^read_/.test(n))
            return { tool: "read", variant: "file", detail: d };
        if (n === "trash_path")
            return { tool: "write", variant: "delete", detail: d };
        if (/^(write_file|write_note|make_folder)$/.test(n))
            return { tool: "write", variant: "create", detail: d };
        if (/^(edit_file|append_to_note|link_notes|move_path)$/.test(n))
            return { tool: "write", variant: "edit", detail: d };
        return { tool: "look", label: String(ev.title || n || "working").toLowerCase(), detail: d };
    }

    function _fromPage(line: string): void {
        let m;
        try {
            m = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (m.type === "overlay_ready") {
            root.ready = true;
            root.fails = 0;
            Assistant.companionActive = true;
            root._setup();
        } else if (m.type === "answer") {
            const id = String(m.id || "");
            if (id.startsWith("ask-")) {
                if (m.text && root._dismissal(m.text))
                    root._goodbye(m.text);
                else if (m.text)
                    Assistant.companionAsk(m.text);
            } else if (id.startsWith("ok-")) {
                const tool = id.slice(3);
                if (m.text === "yes")
                    Assistant.approve(tool);
                else
                    Assistant.deny(tool);
            }
        } else if (m.type === "listen_now") {
            if (!Assistant.busy && !root.hearing) {
                root._followUp = true;
                root.listen(5);
            }
        } else if (m.type === "menu" && m.id === "stop") {
            root._voiceStop();
            Assistant.stop();
        } else if (m.type === "open_link" && m.url) {
            Qt.openUrlExternally(m.url);
        }
    }

    // A new request, or the user stopped it: what Blue Line drew on the screen goes (cards and all).
    function _clearInk(): void { root._agent({ type: "ink_clear", stop: true }) }

    Connections {
        target: Assistant

        function onBusyChanged(): void {
            if (Assistant.busy && root.ready)
                root._clearInk();
        }
        function onStopped(): void {
            if (root.ready)
                root._clearInk();
        }

        function onCompanionEvent(ev: var): void {
            if (!root.ready)
                return;
            if (ev.t === "start") {
                root.spoken = "";
                root.toolSeen = {};
                root._voiceStart();
                root._agent({ type: "start" });
            } else if (ev.t === "delta") {
                root.spoken += ev.text;
                root._agent({ type: "text", text: ev.text });
                root._feedVoice(ev.text);
            } else if (ev.t === "tool") {
                const id = String(ev.id);
                const st = ev.state || "";
                if ((st === "pending" || st === "running") && !root.toolSeen[id]) {
                    const seen = Object.assign({}, root.toolSeen);
                    seen[id] = true;
                    root.toolSeen = seen;
                    root._agent({ type: "tool", id: id, anim: root._anim(ev) });
                } else if (st === "done" || st === "error" || st === "denied") {
                    root._send({ kind: "cancel_ask", id: "ok-" + id });
                    if (root.toolSeen[id])
                        root._agent({ type: "tool_end", id: id, isError: st !== "done" });
                }
            } else if (ev.t === "confirm") {
                const q = String(ev.title || "Do this") + (ev.detail ? ": " + String(ev.detail).split("\n")[0].slice(0, 80) : "") + "?";
                root._send({ kind: "ask", id: "ok-" + ev.id, prompt: q, choices: ["Allow", "Decline"] });
            } else if (ev.t === "companion" && ev.e) {
                root._agent(ev.e);                  // a drawing (scripts/assistant_tools/draw.py)
                // Each step's line is said too, in order, while it is drawn (like Roamies), not only captioned
                if (root.voiceOn && ev.e.type === "draw") {
                    root._say(root._toSay);
                    root._toSay = "";
                    for (const b of ev.e.beats || [])
                        if (b.say)
                            root._say(b.say);
                }
            } else if (ev.t === "notice" && ev.msg) {
                root._agent({ type: "thinking", text: ev.msg });
            } else if (ev.t === "done") {
                root._voiceEnd();
                root._agent({ type: "done", speech: root.spoken });
                // After every reply it listens 5 s for more (a conversation, no calling it again); nothing said: it
                // goes. The overlay waits until its voice has finished playing and the drawing is done (listen_now).
                if (Assistant.viaCompanion)
                    root._send({ host: "listen_after", rid: root.voiceOn ? root.replyId : "" });
            } else if (ev.t === "error") {
                root._agent({ type: "error", message: ev.msg || "Something went wrong." });
            }
        }
    }

    // Settings changed while it runs
    Connections {
        target: Config.assistant

        function onCompanionSizeChanged(): void { root._send({ kind: "size", size: Config.assistant.companionSize || "default" }) }
        function onCompanionSoundChanged(): void { root._send({ kind: "sound", on: Config.assistant.companionSound !== false }) }
        function onVoiceEngineChanged(): void {     // another voice chosen: start that one instead
            if (!voice.running)
                return;
            voice.running = false;
            Qt.callLater(() => voice.running = Qt.binding(() => root.voiceOn));
        }
    }

    Process {
        id: overlay

        running: root.wanted && root.fails < 3 && root.alive
        command: ["python3", Quickshell.shellDir + "/scripts/blueline-overlay.py"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: data => root._fromPage(data)
        }
        stderr: SplitParser {
            onRead: data => console.log("blueline-overlay:", data)
        }
        onExited: (code, status) => {
            root.ready = false;
            Assistant.companionActive = false;
            if (root.wanted) {
                root.fails++;              // missing parts (exit 3) or a crash: a few tries, then it stays off
                root.alive = false;
                retry.restart();
            }
        }
    }

    Process {
        id: hear

        command: ["python3", Quickshell.shellDir + "/scripts/blueline-hear.py"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: data => root._fromEar(data)
        }
        stderr: SplitParser {
            onRead: data => console.log("blueline-hear:", data)
        }
        onExited: (code, status) => {
            root.hearReady = false;
            if (root.hearing) {
                root.hearing = false;
                root._send({ kind: "voice", type: "state", state: "idle", cancelled: true });
            }
            if (code === 3)
                root._send({ kind: "say", text: "Hearing isn't set up yet: run scripts/blueline-hearing-setup.sh once." });
        }
    }

    Process {
        id: voice

        running: root.voiceOn
        command: Config.assistant.voiceEngine === "voxtral"
            ? ["python3", Quickshell.shellDir + "/scripts/blueline-voxtral.py", "serve"]
            : ["python3", Quickshell.shellDir + "/scripts/blueline-voicestudio.py", "serve"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: data => root._fromVoice(data)
        }
        stderr: SplitParser {
            onRead: data => console.log("blueline-voxtral:", data)
        }
        onStarted: {                            // Speak answers turned on: get ready right away
            if (root.ready)
                voice.write(JSON.stringify({ cmd: "warm" }) + "\n");
        }
        onExited: {
            root.voiceOnCard = false;
            if (root._hearAfterPark) {
                root._hearAfterPark = false;
                hear.write(JSON.stringify({ cmd: "listen", wait: root._listenWait }) + "\n");
            }
        }
    }

    // The wake word "Blue Line" (scripts/blueline-wake.py, Vosk on the CPU), when turned on
    Process {
        running: root.wanted && Config.assistant.wakeWord === true
        command: ["python3", Quickshell.shellDir + "/scripts/blueline-wake.py", "--ignore-config"]
        stderr: SplitParser {
            onRead: data => console.log("blueline-wake:", data)
        }
    }

    Timer {
        id: retry
        interval: 4000
        onTriggered: root.alive = true
    }

    IpcHandler {
        target: "companion"

        function ask(): void { root.ask() }
        function show(): void { root._send({ kind: "summon", show: true }) }
        function hide(): void { root._send({ kind: "esc" }) }
        function state(): string { return root.ready ? "ready" : root.wanted ? "starting" : "off" }
        // Asks Blue Line `text` as if typed in its bar (it comes to the pointer's screen and answers there,
        // drawings and all). For trying it from a terminal: qs -c sunbird ipc call companion askText "..."
        function askText(text: string): void {
            if (!root.ready)
                return;
            root._send({ host: "here" });
            root._send({ kind: "summon", show: true });
            Assistant.companionAsk(text);
        }
        function talk(): void { root.listen(0) }      // not "listen": qs ipc call reads that word as its own (Signal required)
        function voiceState(): string { return JSON.stringify({ voiceActive: root.hearing || (Assistant.busy && Assistant.viaCompanion) || Date.now() < root.speakingUntil }) }
    }
}
