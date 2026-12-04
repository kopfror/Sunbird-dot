pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import qs.config
import qs.theme
import qs.services

// Floating AI assistant panel in the shell.
// IPC: qs -c sunbird ipc call assistant toggle | open | close | state
Scope {
    id: root

    property bool open: false
    property string monitor: ""

    property bool capturing: false
    property string pendingCaptureWhat: ""
    property bool pendingAutoSend: false
    property int preCaptureCount: 0

    function show(): void {
        if (open)
            return;
        monitor = Hypr.focusedMonitor?.name ?? (Quickshell.screens[0]?.name ?? "");
        closing.stop();
        open = true;
    }

    function hide(): void {
        if (!open)
            return;
        open = false;
        closing.restart();
    }

    function toggle(): void {
        open ? hide() : show();
    }

    // Hides the overlay panel first so it is not in the screenshot, runs
    // Assistant.capture(what), and reopens when attachments grow (or after 10 s).
    function startCapture(what: string, autoSend: bool): void {
        if (what !== "screen" && what !== "region") {
            Assistant.capture(what);
            return;
        }
        capturing = true;
        pendingCaptureWhat = what;
        pendingAutoSend = autoSend;
        preCaptureCount = Assistant.attachments.length;
        hide();
        captureDelay.restart();
    }

    function finishCapture(gotNewImage: bool): void {
        if (!capturing)
            return;
        const shouldSend = gotNewImage && pendingAutoSend;
        capturing = false;
        pendingCaptureWhat = "";
        pendingAutoSend = false;
        captureDelay.stop();
        captureFallback.stop();
        show();
        if (shouldSend)
            Qt.callLater(() => Assistant.send("What's on my screen?"));
    }

    function openPicturePicker(): void {
        hide();
        Qt.callLater(() => pictureDialog.open());
    }

    Connections {
        target: Assistant
        function onAttachmentsChanged(): void {
            if (root.capturing && Assistant.attachments.length > root.preCaptureCount)
                root.finishCapture(true);
        }
    }

    Timer {
        id: captureDelay
        interval: Tokens.anim.duration.normal + 70
        onTriggered: {
            if (!root.capturing)
                return;
            Assistant.capture(root.pendingCaptureWhat);
            captureFallback.restart();
        }
    }

    Timer {
        id: captureFallback
        interval: 10000
        onTriggered: root.finishCapture(false)
    }

    FileDialog {
        id: pictureDialog
        title: "Choose a picture"
        fileMode: FileDialog.OpenFiles
        nameFilters: ["Pictures (*.png *.jpg *.jpeg *.webp *.gif *.bmp *.avif)"]
        onAccepted: {
            const files = pictureDialog.selectedFiles;
            for (let i = 0; i < files.length; i++)
                Assistant.attach(String(files[i]));
            root.show();
        }
        onRejected: root.show()
    }

    Timer {
        id: closing
        interval: Tokens.anim.duration.normal + 30
    }

    LazyLoader {
        active: root.open || closing.running

        AssistantWindow {
            panel: root
            screen: Quickshell.screens.find(s => s.name === root.monitor) ?? Quickshell.screens[0]
        }
    }

    IpcHandler {
        target: "assistant"

        function toggle(): void {
            root.toggle();
        }
        function open(): void {
            root.show();
        }
        function close(): void {
            root.hide();
        }
        // Opens the panel, starts a new chat and sends `text` (the user sees the
        // question and the answer streams in). Used by assistant-watch.py.
        function ask(text: string): void {
            root.show();
            Assistant.askNew(text);
        }
        // Opens the panel with `text` in the input box, not sent.
        function prefill(text: string): void {
            root.show();
            Assistant.draft = text;
        }
        function state(): string {
            return JSON.stringify({
                open: root.open,
                mapped: root.open || closing.running,
                monitor: root.open ? root.monitor : null,
                enabled: Assistant.enabled,
                provider: Assistant.provider,
                model: Assistant.model,
                messageCount: Assistant.messages.length,
                busy: Assistant.busy
            });
        }
    }
}
