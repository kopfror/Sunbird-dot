//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark

import QtQuick
import QtQuick.Dialogs
import Quickshell
import qs.theme
import qs.services
import qs.modules.assistant

// Standalone Sunbird Assistant window (opened from the launcher like any app).
// Run as: qs -p ~/.config/quickshell/sunbird/assistant.qml
ShellRoot {
    id: appRoot

    property bool capturing: false
    property string pendingCaptureWhat: ""
    property bool pendingAutoSend: false
    property int preCaptureCount: 0

    function startCapture(what: string, autoSend: bool): void {
        if (what !== "screen" && what !== "region") {
            Assistant.capture(what);
            return;
        }
        capturing = true;
        pendingCaptureWhat = what;
        pendingAutoSend = autoSend;
        preCaptureCount = Assistant.attachments.length;
        win.visible = false;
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
        win.visible = true;
        if (shouldSend)
            Qt.callLater(() => Assistant.send("What's on my screen?"));
    }

    Connections {
        target: Assistant
        function onAttachmentsChanged(): void {
            if (appRoot.capturing && Assistant.attachments.length > appRoot.preCaptureCount)
                appRoot.finishCapture(true);
        }
    }

    Timer {
        id: captureDelay
        interval: 220
        onTriggered: {
            if (!appRoot.capturing)
                return;
            Assistant.capture(appRoot.pendingCaptureWhat);
            captureFallback.restart();
        }
    }

    Timer {
        id: captureFallback
        interval: 10000
        onTriggered: appRoot.finishCapture(false)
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
        }
    }

    FloatingWindow {
        id: win

        title: "Blue Line"
        implicitWidth: 480
        implicitHeight: 720
        minimumSize: Qt.size(380, 480)
        color: Theme.surfaceContainer

        property bool hasBeenShown: false

        onClosed: {
            if (appRoot.capturing)
                return;
            if (Assistant.busy)
                Assistant.stop();
            Qt.quit();
        }

        onVisibleChanged: {
            if (visible) {
                hasBeenShown = true;
            } else if (hasBeenShown && !appRoot.capturing) {
                Qt.callLater(() => {
                    if (!win.visible && !appRoot.capturing) {
                        if (Assistant.busy)
                            Assistant.stop();
                        Qt.quit();
                    }
                });
            }
        }

        ChatView {
            anchors.fill: parent
            isPanel: false
            active: win.visible
            onCaptureRequested: (what, autoSend) => appRoot.startCapture(what, autoSend)
            onPickPictureRequested: pictureDialog.open()
        }
    }
}
