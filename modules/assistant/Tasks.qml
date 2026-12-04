pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.components
import qs.services

// Blue Line's scheduled tasks (Settings > Blue Line > Tasks, or by asking Blue
// Line): "every morning" (the first time the computer is used, 04:00-12:00),
// "every day at HH:MM" or "once at a date and time". On time, the task runs and
// its answer shows in a see-through box under the bar. If the computer was off,
// asleep or locked at that time, the box asks whether to do it now.
// Nothing runs while the screen is locked.
// IPC: qs -c sunbird ipc call tasks check | close | state
Scope {
    id: root

    readonly property var tasks: Config.assistant.tasks || []
    readonly property int onTimeMinutes: 10      // later than this = missed: ask first

    // The box: "" (hidden) | "run" (answer) | "ask" (missed: do it now?)
    property string mode: ""
    property var current: null                   // the task shown in the box
    property string dueText: ""

    function _pad(n: int): string {
        return String(n).padStart(2, "0");
    }

    function _today(): string {
        const d = new Date();
        return d.getFullYear() + "-" + root._pad(d.getMonth() + 1) + "-" + root._pad(d.getDate());
    }

    function _minutes(hhmm: string): int {
        const m = /^(\d{1,2}):(\d{2})$/.exec(String(hhmm || "").trim());
        return m ? Number(m[1]) * 60 + Number(m[2]) : -1;
    }

    function _update(id: string, fields: var): void {
        Config.set("assistant.tasks", root.tasks.map(t => t.id === id ? Object.assign({}, t, fields) : t));
    }

    // What a task needs right now: "run", "ask" or "".
    function _state(t: var): string {
        if (!t || t.enabled === false || !String(t.prompt || "").trim())
            return "";
        const now = new Date();
        const today = root._today();
        const nowMin = now.getHours() * 60 + now.getMinutes();
        if (t.when === "morning") {
            if (t.lastRun === today || t.lastAsked === today)
                return "";
            if (now.getHours() >= 4 && now.getHours() < 12)
                return "run";
            return now.getHours() >= 12 ? "ask" : "";    // first opened after noon
        }
        if (t.when === "daily") {
            const at = root._minutes(t.time);
            if (at < 0 || nowMin < at || t.lastRun === today || t.lastAsked === today)
                return "";
            return nowMin - at <= root.onTimeMinutes ? "run" : "ask";
        }
        if (t.when === "once") {
            const at = root._minutes(t.time);
            if (at < 0 || t.done || !t.date || t.lastAsked === today)
                return "";
            const due = new Date(t.date + "T" + root._pad(Math.floor(at / 60)) + ":" + root._pad(at % 60) + ":00");
            if (isNaN(due.getTime()) || now < due)
                return "";
            return (now - due) / 60000 <= root.onTimeMinutes ? "run" : "ask";
        }
        return "";
    }

    function _whenText(t: var): string {
        if (t.when === "morning")
            return "this morning";
        if (t.when === "once")
            return (t.date === root._today() ? "" : t.date + " ") + "at " + t.time;
        return "at " + t.time;
    }

    function check(): void {
        if (root.mode !== "" || Assistant.busy || lockCheck.running || !Config.assistant.enabled)
            return;
        if (!root.tasks.some(t => root._state(t) !== ""))
            return;
        lockCheck.running = true;                 // never while the lock screen is up
    }

    function _pick(): void {
        for (const t of root.tasks) {
            const st = root._state(t);
            if (st === "run") {
                root._start(t);
                return;
            }
            if (st === "ask") {
                if (t.when !== "once")
                    root._update(t.id, { lastAsked: root._today() });
                root.current = t;
                root.dueText = root._whenText(t);
                root.mode = "ask";
                return;
            }
        }
    }

    function _remove(id: string): void {
        Config.set("assistant.tasks", root.tasks.filter(t => t.id !== id));
    }

    function _start(t: var): void {
        // a one-time task is removed once it runs
        if (t.when === "once")
            root._remove(t.id);
        else
            root._update(t.id, { lastRun: root._today() });
        root.current = t;
        root.dueText = root._whenText(t);
        root.mode = "run";
        Assistant.runTask(t);
    }

    function runNow(): void {
        if (root.current)
            root._start(root.current);
    }

    function skip(): void {
        if (root.current) {
            if (root.current.when === "once")
                root._remove(root.current.id);
            else
                root._update(root.current.id, { lastRun: root._today() });
        }
        root.close();
    }

    function close(): void {
        root.mode = "";
        root.current = null;
        Qt.callLater(root.check);                 // another task may be waiting
    }

    // The character said the answer: free the box for the next task.
    Connections {
        target: Assistant

        function onBusyChanged(): void {
            if (!Assistant.busy && root.mode === "run" && Assistant.companionActive)
                root.close();
        }
    }

    // Moves the old "Good morning" setting into a morning task (once).
    function _migrate(): void {
        const a = Config.assistant;
        const p = String(a.morningPrompt || "").trim();
        if (!p || root.tasks.some(t => t.when === "morning"))
            return;
        const list = root.tasks.slice();
        list.push({ id: "t" + Date.now(), prompt: p, when: "morning", time: "", date: "",
                    enabled: Boolean(a.morningBrief), lastRun: a.morningDone || "", lastAsked: "" });
        Config.set("assistant.tasks", list);
        Config.set("assistant.morningPrompt", "");
    }

    Process {
        id: lockCheck
        // [q]ylock: the brackets keep this sh command itself from matching
        command: ["sh", "-c", "if pgrep -x hyprlock >/dev/null || pgrep -x swaylock >/dev/null || pgrep -f '[q]ylock' >/dev/null; then echo locked; else echo open; fi"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (this.text.trim() === "open" && root.mode === "" && !Assistant.busy)
                    root._pick();
            }
        }
    }

    // Every 30 s (so waking from sleep counts too), and 20 s after the shell starts.
    Timer {
        interval: 30000
        repeat: true
        running: root.tasks.length > 0
        onTriggered: root.check()
    }
    Timer {
        interval: 20000
        running: true
        onTriggered: {
            root._migrate();
            root.check();
        }
    }

    IpcHandler {
        target: "tasks"

        function check(): void {
            root.check();
        }
        function close(): void {
            root.close();
        }
        function state(): string {
            return JSON.stringify({ mode: root.mode, task: root.current, tasks: root.tasks.length });
        }
    }

    // ── The box ──────────────────────────────────────────────────────────────
    LazyLoader {
        // with Blue Line on the screen the character says a task's answer: the box only asks about missed ones
        active: root.mode === "ask" || (root.mode === "run" && !Assistant.companionActive)

        PanelWindow {
            id: win

            anchors.top: true
            margins.top: Tokens.bar.topReserve + 8
            exclusionMode: ExclusionMode.Ignore
            implicitWidth: 480
            implicitHeight: card.implicitHeight
            color: "transparent"
            WlrLayershell.namespace: "sunbird-taskbox"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Rectangle {
                id: card

                width: parent.width
                implicitHeight: col.implicitHeight + 28
                radius: Tokens.rounding.xl
                color: Theme.alpha(Theme.surfaceContainer, 0.62)
                border.width: 1
                border.color: Theme.alpha(Theme.outlineVariant, 0.45)

                ColumnLayout {
                    id: col

                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 10

                    // Header: what and when, close
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            implicitWidth: 26
                            implicitHeight: 26
                            radius: 13
                            color: Theme.alpha(Theme.primary, 0.18)

                            MaterialIcon {
                                anchors.centerIn: parent
                                icon: root.current && root.current.when === "morning" ? "wb_twilight" : "schedule"
                                size: 16
                                color: Theme.primary
                            }
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: (root.current && root.current.when === "morning" ? "Good morning" : "Scheduled task")
                                + "  ·  " + root.dueText
                            font.weight: Tokens.font.weight.bold
                            color: Theme.onSurface
                            elide: Text.ElideRight
                        }

                        MaterialIcon {
                            visible: root.mode === "run" && Assistant.busy
                            icon: "progress_activity"
                            size: 16
                            color: Theme.onSurfaceVariant
                            RotationAnimation on rotation {
                                running: root.mode === "run" && Assistant.busy
                                from: 0
                                to: 360
                                duration: 1000
                                loops: Animation.Infinite
                            }
                        }

                        Rectangle {
                            implicitWidth: 26
                            implicitHeight: 26
                            radius: 13
                            color: closeArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.1) : "transparent"

                            MaterialIcon {
                                anchors.centerIn: parent
                                icon: "close"
                                size: 16
                                color: Theme.onSurfaceVariant
                            }

                            MouseArea {
                                id: closeArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.mode === "ask" ? root.skip() : root.close()
                            }
                        }
                    }

                    // Missed: the task and the question
                    StyledText {
                        visible: root.mode === "ask"
                        Layout.fillWidth: true
                        text: "You missed this task " + root.dueText + " (the computer was off or locked):\n“"
                            + (root.current ? root.current.prompt : "") + "”\nDo you still want me to do it?"
                        wrapMode: Text.Wrap
                        color: Theme.onSurface
                    }

                    // Running / done: the answer as it is written
                    Flickable {
                        id: answerFlick
                        visible: root.mode === "run"
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(280, answer.implicitHeight)
                        contentHeight: answer.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        StyledText {
                            id: answer
                            width: answerFlick.width
                            text: Assistant.lastAnswer || "…"
                            textFormat: Text.MarkdownText
                            wrapMode: Text.Wrap
                            color: Theme.onSurface
                            onImplicitHeightChanged: answerFlick.contentY = Math.max(0, answer.implicitHeight - answerFlick.height)
                        }
                    }

                    // Buttons
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Item { Layout.fillWidth: true }

                        Repeater {
                            model: root.mode === "ask"
                                ? [{ label: "Skip", primary: false, act: "skip" }, { label: "Do it now", primary: true, act: "run" }]
                                : [{ label: "Close", primary: false, act: "close" }, { label: "Open in Blue Line", primary: true, act: "open" }]

                            Rectangle {
                                id: btn
                                required property var modelData
                                implicitWidth: btnText.implicitWidth + 24
                                implicitHeight: 30
                                radius: 15
                                color: btn.modelData.primary
                                    ? (btnArea.containsMouse ? Qt.lighter(Theme.primary, 1.1) : Theme.primary)
                                    : (btnArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.12) : Theme.alpha(Theme.onSurface, 0.06))

                                StyledText {
                                    id: btnText
                                    anchors.centerIn: parent
                                    text: btn.modelData.label
                                    font.weight: Tokens.font.weight.medium
                                    color: btn.modelData.primary ? Theme.onPrimary : Theme.onSurface
                                }

                                MouseArea {
                                    id: btnArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const a = btn.modelData.act;
                                        if (a === "skip")
                                            root.skip();
                                        else if (a === "run")
                                            root.runNow();
                                        else if (a === "open") {
                                            Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "assistant", "open"]);
                                            root.close();
                                        } else
                                            root.close();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
