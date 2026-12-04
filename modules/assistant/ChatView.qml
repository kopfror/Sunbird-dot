pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components
import "markdown.js" as Md

// Reusable chat surface used by both the shell overlay panel (AssistantWindow)
// and the standalone desktop app (assistant.qml).
Item {
    id: root

    property bool isPanel: false
    property bool active: true
    property bool modelMenuOpen: false
    property bool attachMenuOpen: false
    property bool historyOpen: false
    property bool stickToBottom: true
    property string previewImagePath: ""

    signal closeRequested()
    signal captureRequested(string what, bool autoSend)
    signal pickPictureRequested()

    readonly property bool inputIsRtl: Md.isRtl(inputEdit.text)
    readonly property int attachmentCount: Assistant.attachments ? Assistant.attachments.length : 0
    readonly property bool visionBlocked: attachmentCount > 0 && !Assistant.vision
    readonly property bool canSend: !Assistant.busy
        && !visionBlocked
        && (inputEdit.text.trim().length > 0 || attachmentCount > 0)

    // Show trailing typing indicator after a finished tool step while waiting
    // for the assistant's next streamed text bubble.
    readonly property bool showPostToolTyping: {
        if (!Assistant.busy || Assistant.messages.length === 0)
            return false;
        const last = Assistant.messages[Assistant.messages.length - 1];
        return Boolean(last && last.role === "tool"
            && ["done", "error", "denied"].indexOf(last.state || "") >= 0);
    }

    // Show standalone error banner only when Assistant.error is not already the
    // content of the trailing error:true assistant bubble (avoids duplicates).
    readonly property bool showStandaloneError: {
        if (!Assistant.error)
            return false;
        const msgs = Assistant.messages;
        if (!msgs || msgs.length === 0)
            return true;
        const last = msgs[msgs.length - 1];
        return !(last && last.error && last.content === Assistant.error);
    }

    readonly property var examplePrompts: [
        { label: "Explain quantum computing simply", icon: "", screen: false },
        { label: "How do I change the wallpaper?", icon: "", screen: false },
        { label: "What's on my screen?", icon: "screenshot_monitor", screen: true },
        { label: "اشرح لي فكرة أو ترجم نصاً للعربية", icon: "", screen: false }
    ]

    function isImagePath(p: string): bool {
        return /\.(png|jpe?g|webp|gif|bmp|avif)(\?.*)?$/i.test(p || "");
    }

    function openAssistantSettings(): void {
        Quickshell.execDetached(["qs", "-c", "sunbird", "ipc", "call", "settings", "openPage", "Assistant"]);
        if (root.isPanel)
            root.closeRequested();
    }

    function focusInput(): void {
        if (Assistant.enabled)
            inputEdit.forceActiveFocus();
        else
            offState.forceActiveFocus();
    }

    function scrollToBottom(): void {
        const maxY = Math.max(0, messageFlick.contentHeight - messageFlick.height);
        messageFlick.contentY = maxY;
    }

    function sendPrompt(text: string): void {
        const t = (text || "").trim();
        if (!t || Assistant.busy)
            return;
        root.stickToBottom = true;
        Assistant.send(t);
        Qt.callLater(root.scrollToBottom);
    }

    function sendCurrentInput(): void {
        if (!root.canSend)
            return;
        const t = inputEdit.text.trim();
        const prevCount = Assistant.messages.length;
        root.stickToBottom = true;
        Assistant.send(t);
        if (Assistant.messages.length > prevCount || Assistant.busy) {
            inputEdit.text = "";
            Qt.callLater(root.scrollToBottom);
        }
    }

    onActiveChanged: if (active) {
        Qt.callLater(root.focusInput);
    }
    Component.onCompleted: if (active) {
        Qt.callLater(root.focusInput);
    }

    // Checks whether the Wayland clipboard currently holds an image on Ctrl+V;
    // attaches the image if so, otherwise pastes plain text normally.
    Process {
        id: pasteCheckProc
        property bool handled: false
        command: ["wl-paste", "--list-types"]
        onStarted: handled = false
        stdout: StdioCollector {
            onStreamFinished: {
                pasteCheckProc.handled = true;
                if (/^image\//m.test(this.text))
                    Assistant.capture("clipboard");
                else
                    inputEdit.paste();
            }
        }
        onExited: code => {
            if (!pasteCheckProc.handled && code !== 0)
                inputEdit.paste();
        }
    }

    Connections {
        target: Assistant
        function onEnabledChanged(): void {
            if (root.active)
                Qt.callLater(root.focusInput);
        }
        function onMessagesChanged(): void {
            if (root.stickToBottom)
                Qt.callLater(root.scrollToBottom);
        }
    }

    // Drag-and-drop image files onto the chat
    DropArea {
        id: imageDropArea
        anchors.fill: parent
        enabled: Assistant.enabled

        onDropped: drop => {
            let added = false;
            if (drop.hasUrls) {
                for (let i = 0; i < drop.urls.length; i++) {
                    const u = String(drop.urls[i]);
                    if (root.isImagePath(u)) {
                        Assistant.attach(u);
                        added = true;
                    }
                }
            }
            if (!added && drop.hasText) {
                const lines = String(drop.text).split(/\r?\n/);
                for (let i = 0; i < lines.length; i++) {
                    const line = lines[i].trim();
                    if (line && root.isImagePath(line)) {
                        Assistant.attach(line);
                        added = true;
                    }
                }
            }
            if (added)
                drop.acceptProposedAction();
        }
    }

    // ── Disabled card ("The assistant is off") ───────────────────────────────
    Item {
        id: offState
        anchors.fill: parent
        visible: !Assistant.enabled
        focus: !Assistant.enabled

        Keys.onEscapePressed: event => {
            root.closeRequested();
            event.accepted = true;
        }

        Rectangle {
            visible: root.isPanel
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 12
            width: 30
            height: 30
            radius: 15
            color: offCloseArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.1) : "transparent"

            MaterialIcon {
                anchors.centerIn: parent
                icon: "close"
                size: 18
                color: Theme.onSurfaceVariant
            }

            MouseArea {
                id: offCloseArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closeRequested()
            }
        }

        Rectangle {
            width: Math.min(340, parent.width - 32)
            implicitHeight: offCol.implicitHeight + 36
            anchors.centerIn: parent
            radius: Tokens.rounding.xl
            color: Theme.surfaceContainerHigh
            border.width: 1
            border.color: Theme.alpha(Theme.outlineVariant, 0.5)

            ColumnLayout {
                id: offCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: 20
                spacing: 12

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 52
                    implicitHeight: 52
                    radius: 26
                    color: Theme.alpha(Theme.primary, 0.15)

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: "auto_awesome"
                        size: 26
                        color: Theme.primary
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: "The assistant is off"
                    font.pixelSize: Tokens.font.size.large + 1
                    font.weight: Tokens.font.weight.bold
                    color: Theme.onSurface
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: "Turn it on in Settings to chat with an AI on this computer or online."
                    font.family: Tokens.font.family.sans
                    font.pixelSize: Tokens.font.size.small + 1
                    color: Theme.onSurfaceVariant
                }

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 4
                    implicitWidth: offBtnRow.implicitWidth + 28
                    implicitHeight: 36
                    radius: 18
                    color: offBtnArea.containsMouse ? Theme.layer(Theme.primary, Theme.onPrimary, 0.12) : Theme.primary

                    RowLayout {
                        id: offBtnRow
                        anchors.centerIn: parent
                        spacing: 8

                        MaterialIcon {
                            icon: "settings"
                            size: 17
                            color: Theme.onPrimary
                        }

                        StyledText {
                            text: "Settings › Assistant"
                            font.pixelSize: Tokens.font.size.small + 1
                            font.weight: Tokens.font.weight.bold
                            color: Theme.onPrimary
                        }
                    }

                    MouseArea {
                        id: offBtnArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openAssistantSettings()
                    }
                }
            }
        }
    }

    // ── Enabled chat view ────────────────────────────────────────────────────
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10
        visible: Assistant.enabled

        // ── Header ───────────────────────────────────────────────────────────
        RowLayout {
            id: headerRow
            Layout.fillWidth: true
            spacing: 8

            MaterialIcon {
                icon: "auto_awesome"
                size: 20
                color: Theme.primary
            }

            StyledText {
                text: "Blue Line"
                font.pixelSize: Tokens.font.size.large
                font.weight: Tokens.font.weight.bold
                color: Theme.onSurface
            }

            // Model selector chip
            Rectangle {
                id: modelChip
                Layout.fillWidth: true
                Layout.maximumWidth: Math.min(200, Math.max(96, headerRow.width - 230))
                implicitWidth: Math.min(Layout.maximumWidth, modelChipRow.implicitWidth + 20)
                implicitHeight: 28
                radius: 14
                color: root.modelMenuOpen || modelChipArea.containsMouse
                    ? Theme.surfaceContainerHighest
                    : Theme.alpha(Theme.onSurface, 0.07)
                border.width: 1
                border.color: root.modelMenuOpen
                    ? Theme.primary
                    : Theme.alpha(Theme.outlineVariant, 0.5)

                RowLayout {
                    id: modelChipRow
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 4

                    StyledText {
                        Layout.fillWidth: true
                        text: Assistant.model || "Choose model"
                        font.family: Assistant.model ? Tokens.font.family.mono : Tokens.font.family.sans
                        font.pixelSize: Tokens.font.size.small - 1
                        color: Assistant.model ? Theme.onSurface : Theme.onSurfaceVariant
                        elide: Text.ElideRight
                    }

                    MaterialIcon {
                        icon: root.modelMenuOpen ? "expand_less" : "expand_more"
                        size: 16
                        color: Theme.onSurfaceVariant
                    }
                }

                MouseArea {
                    id: modelChipArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.attachMenuOpen = false;
                        root.historyOpen = false;
                        root.modelMenuOpen = !root.modelMenuOpen;
                        if (root.modelMenuOpen && Assistant.models.length === 0 && !Assistant.modelsLoading)
                            Assistant.refreshModels();
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // History button
            Rectangle {
                id: historyBtn
                implicitWidth: 28
                implicitHeight: 28
                radius: 14
                color: root.historyOpen
                    ? Theme.alpha(Theme.primary, 0.18)
                    : (historyBtnArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.1) : "transparent")
                border.width: 1
                border.color: root.historyOpen
                    ? Theme.primary
                    : Theme.alpha(Theme.outlineVariant, 0.45)

                MaterialIcon {
                    anchors.centerIn: parent
                    icon: "history"
                    size: 16
                    color: root.historyOpen ? Theme.primary : Theme.onSurface
                }

                MouseArea {
                    id: historyBtnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.modelMenuOpen = false;
                        root.attachMenuOpen = false;
                        root.historyOpen = !root.historyOpen;
                    }
                }
            }

            // New chat button
            Rectangle {
                readonly property bool hasChat: Assistant.messages.length > 0
                    || root.attachmentCount > 0
                    || Assistant.busy
                    || Assistant.error !== ""
                    || Assistant.currentChatId !== ""
                implicitWidth: newChatRow.implicitWidth + 16
                implicitHeight: 28
                radius: 14
                opacity: hasChat ? 1.0 : 0.45
                color: newChatArea.containsMouse && hasChat
                    ? Theme.alpha(Theme.onSurface, 0.1)
                    : "transparent"
                border.width: 1
                border.color: Theme.alpha(Theme.outlineVariant, 0.45)

                RowLayout {
                    id: newChatRow
                    anchors.centerIn: parent
                    spacing: 5

                    MaterialIcon {
                        icon: "add_comment"
                        size: 15
                        color: Theme.onSurface
                    }

                    StyledText {
                        text: "New chat"
                        font.pixelSize: Tokens.font.size.small
                        color: Theme.onSurface
                    }
                }

                MouseArea {
                    id: newChatArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: parent.hasChat
                    cursorShape: parent.hasChat ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        root.modelMenuOpen = false;
                        root.attachMenuOpen = false;
                        root.historyOpen = false;
                        Assistant.newChat();
                        root.stickToBottom = true;
                        inputEdit.forceActiveFocus();
                    }
                }
            }

            // Close button (panel mode)
            Rectangle {
                visible: root.isPanel
                implicitWidth: 28
                implicitHeight: 28
                radius: 14
                color: closePanelArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.1) : "transparent"

                MaterialIcon {
                    anchors.centerIn: parent
                    icon: "close"
                    size: 18
                    color: Theme.onSurfaceVariant
                }

                MouseArea {
                    id: closePanelArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.closeRequested()
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Theme.alpha(Theme.outlineVariant, 0.45)
        }

        // ── Body: empty state OR message list ────────────────────────────────
        Item {
            id: bodyArea
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Empty state (welcome + 4 example prompts: general, system, picture, Arabic)
            ColumnLayout {
                id: emptyStateCol
                readonly property real maxChipW: Math.max(180, Math.min(bodyArea.width - 24, 370))
                anchors.centerIn: parent
                width: maxChipW
                spacing: 14
                visible: Assistant.messages.length === 0

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 48
                    implicitHeight: 48
                    radius: 24
                    color: Theme.alpha(Theme.primary, 0.14)

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: "auto_awesome"
                        size: 24
                        color: Theme.primary
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    StyledText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: "How can I help?"
                        font.pixelSize: Tokens.font.size.title
                        font.weight: Tokens.font.weight.bold
                        color: Theme.onSurface
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: "Ask any question, get help with this computer, share a picture, or write in English or Arabic."
                        font.family: Tokens.font.family.sans
                        font.pixelSize: Tokens.font.size.small + 1
                        color: Theme.onSurfaceVariant
                    }
                }

                ColumnLayout {
                    id: emptyPromptsCol
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 2
                    spacing: 8

                    Repeater {
                        model: root.examplePrompts

                        Rectangle {
                            id: promptChip
                            required property var modelData
                            readonly property bool rtl: Md.isRtl(modelData.label)
                            readonly property bool hasIcon: Boolean(modelData.icon)

                            Layout.alignment: Qt.AlignHCenter
                            implicitWidth: Math.min(
                                emptyStateCol.maxChipW,
                                Math.ceil(promptMeasure.implicitWidth) + (hasIcon ? 56 : 34)
                            )
                            implicitHeight: Math.max(36, promptLabel.implicitHeight + 16)
                            radius: 18
                            color: promptArea.containsMouse
                                ? Theme.alpha(Theme.primary, 0.18)
                                : Theme.surfaceContainerHigh
                            border.width: 1
                            border.color: promptArea.containsMouse
                                ? Theme.alpha(Theme.primary, 0.5)
                                : Theme.alpha(Theme.outlineVariant, 0.5)

                            Text {
                                id: promptMeasure
                                visible: false
                                text: promptChip.modelData.label
                                textFormat: Text.PlainText
                                font.family: Tokens.font.family.sans
                                font.pixelSize: Tokens.font.size.small + 1
                            }

                            MaterialIcon {
                                id: promptIcon
                                visible: promptChip.hasIcon
                                x: 14
                                anchors.verticalCenter: parent.verticalCenter
                                icon: promptChip.modelData.icon || ""
                                size: 16
                                color: Theme.primary
                            }

                            Text {
                                id: promptLabel
                                x: promptChip.hasIcon ? 36 : 17
                                width: parent.width - (promptChip.hasIcon ? 52 : 34)
                                anchors.verticalCenter: parent.verticalCenter
                                text: promptChip.modelData.label
                                textFormat: Text.PlainText
                                wrapMode: Text.Wrap
                                horizontalAlignment: promptChip.rtl ? Text.AlignRight : Text.AlignLeft
                                font.family: Tokens.font.family.sans
                                font.pixelSize: Tokens.font.size.small + 1
                                color: Theme.onSurface
                            }

                            MouseArea {
                                id: promptArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (promptChip.modelData.screen)
                                        root.captureRequested("screen", true);
                                    else
                                        root.sendPrompt(promptChip.modelData.label);
                                }
                            }
                        }
                    }
                }
            }

            // Message list (user/assistant bubbles + compact tool step rows)
            Flickable {
                id: messageFlick
                anchors.fill: parent
                visible: Assistant.messages.length > 0
                clip: true
                contentWidth: width
                contentHeight: messagesCol.implicitHeight + 8
                boundsBehavior: Flickable.StopAtBounds

                onContentHeightChanged: {
                    if (root.stickToBottom)
                        root.scrollToBottom();
                }

                onHeightChanged: {
                    if (root.stickToBottom)
                        root.scrollToBottom();
                }

                onMovementEnded: {
                    root.stickToBottom = (contentY >= contentHeight - height - 36);
                }

                onFlickEnded: {
                    root.stickToBottom = (contentY >= contentHeight - height - 36);
                }

                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => {
                        const f = messageFlick;
                        const maxY = Math.max(0, f.contentHeight - f.height);
                        const step = event.pixelDelta.y !== 0
                            ? event.pixelDelta.y * 1.4
                            : event.angleDelta.y / 120 * 140;
                        f.contentY = Math.max(0, Math.min(maxY, f.contentY - step));
                        root.stickToBottom = (f.contentY >= maxY - 36);
                    }
                }

                ColumnLayout {
                    id: messagesCol
                    width: messageFlick.width - (scrollThumb.visible ? 10 : 2)
                    spacing: 10

                    Repeater {
                        model: Assistant.messages.length

                        Item {
                            id: msgSlot
                            required property int index
                            readonly property var msg: Assistant.messages[index]
                                ?? ({ role: "assistant", content: "", error: false, images: [] })
                            readonly property bool isTool: msg.role === "tool"

                            Layout.fillWidth: true
                            implicitHeight: isTool
                                ? (toolLoader.item ? toolLoader.item.implicitHeight : 0)
                                : (bubbleLoader.item ? bubbleLoader.item.implicitHeight : 0)

                            Loader {
                                id: bubbleLoader
                                active: !msgSlot.isTool
                                visible: active
                                width: parent.width

                                sourceComponent: MessageBubble {
                                    width: bubbleLoader.width
                                    role: msgSlot.msg.role || "assistant"
                                    content: msgSlot.msg.content || ""
                                    isError: Boolean(msgSlot.msg.error)
                                    images: msgSlot.msg.images || []
                                    isStreaming: Assistant.busy && msgSlot.index === Assistant.messages.length - 1
                                    onOpenSettingsRequested: root.openAssistantSettings()
                                    onImageClicked: path => root.previewImagePath = path
                                }
                            }

                            Loader {
                                id: toolLoader
                                active: msgSlot.isTool
                                visible: active
                                width: parent.width

                                sourceComponent: ToolStepRow {
                                    width: toolLoader.width
                                    stepId: String(msgSlot.msg.id || "")
                                    title: msgSlot.msg.title || ""
                                    detail: msgSlot.msg.detail || ""
                                    stepState: msgSlot.msg.state || "pending"
                                    output: msgSlot.msg.output || ""
                                    images: msgSlot.msg.images || []
                                    onImageClicked: path => root.previewImagePath = path
                                }
                            }
                        }
                    }

                    // Typing indicator while waiting for answer continuation after a tool step
                    MessageBubble {
                        visible: root.showPostToolTyping
                        Layout.fillWidth: true
                        role: "assistant"
                        content: ""
                        isError: false
                        isStreaming: root.showPostToolTyping
                    }
                }
            }

            // Thin scrollbar
            Rectangle {
                id: scrollThumb
                anchors.right: parent.right
                width: 3
                radius: 1.5
                color: Theme.alpha(Theme.onSurfaceVariant, 0.4)
                visible: Assistant.messages.length > 0 && messageFlick.contentHeight > messageFlick.height + 4
                height: visible
                    ? Math.max(24, messageFlick.height * (messageFlick.height / messageFlick.contentHeight))
                    : 0
                y: visible && messageFlick.contentHeight > messageFlick.height
                    ? (messageFlick.contentY / (messageFlick.contentHeight - messageFlick.height))
                      * (messageFlick.height - height)
                    : 0
            }

            // Jump-to-bottom pill when user scrolled up during a chat
            Rectangle {
                visible: Assistant.messages.length > 0
                    && !root.stickToBottom
                    && messageFlick.contentHeight > messageFlick.height + 48
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                implicitWidth: jumpRow.implicitWidth + 18
                implicitHeight: 28
                radius: 14
                color: Theme.surfaceContainerHighest
                border.width: 1
                border.color: Theme.alpha(Theme.outlineVariant, 0.6)

                RowLayout {
                    id: jumpRow
                    anchors.centerIn: parent
                    spacing: 4
                    MaterialIcon {
                        icon: "arrow_downward"
                        size: 15
                        color: Theme.primary
                    }
                    StyledText {
                        text: "Latest"
                        font.pixelSize: Tokens.font.size.tiny + 1
                        font.weight: Tokens.font.weight.medium
                        color: Theme.onSurface
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.stickToBottom = true;
                        root.scrollToBottom();
                    }
                }
            }
        }

        // ── Backend notice (muted line under chat when non-empty) ────────────
        StyledText {
            visible: Assistant.notice !== ""
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            elide: Text.ElideNone
            text: Assistant.notice
            font.pixelSize: Tokens.font.size.tiny + 1
            color: Theme.onSurfaceVariant
        }

        // ── Calm standalone error banner ─────────────────────────────────────
        Rectangle {
            visible: root.showStandaloneError
            Layout.fillWidth: true
            implicitHeight: bannerCol.implicitHeight + 20
            radius: Tokens.rounding.md
            color: Theme.alpha(Theme.errorContainer, Theme.isDark ? 0.35 : 0.6)
            border.width: 1
            border.color: Theme.alpha(Theme.error, 0.4)

            ColumnLayout {
                id: bannerCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    MaterialIcon {
                        icon: "error"
                        size: 18
                        color: Theme.error
                        Layout.alignment: Qt.AlignTop
                    }

                    TextEdit {
                        Layout.fillWidth: true
                        readOnly: true
                        selectByMouse: true
                        textFormat: TextEdit.PlainText
                        wrapMode: TextEdit.Wrap
                        text: Assistant.error
                        font.family: Tokens.font.family.sans
                        font.pixelSize: Tokens.font.size.small
                        color: Theme.onSurface
                    }
                }

                Text {
                    visible: Assistant.provider === "ollama" && !Assistant.ollamaRunning
                        && Assistant.error.toLowerCase().indexOf("not running") < 0
                    Layout.fillWidth: true
                    Layout.leftMargin: 26
                    wrapMode: Text.Wrap
                    text: "Ollama is not running. Start it with: systemctl enable --now ollama"
                    font.family: Tokens.font.family.sans
                    font.pixelSize: Tokens.font.size.small
                    color: Theme.onSurfaceVariant
                }

                Rectangle {
                    visible: (Assistant.needsKey && !Assistant.hasKey) || !Assistant.model
                    Layout.leftMargin: 26
                    implicitWidth: bannerBtnRow.implicitWidth + 18
                    implicitHeight: 26
                    radius: 13
                    color: bannerBtnArea.containsMouse ? Theme.alpha(Theme.primary, 0.24) : Theme.alpha(Theme.primary, 0.14)

                    RowLayout {
                        id: bannerBtnRow
                        anchors.centerIn: parent
                        spacing: 5
                        MaterialIcon {
                            icon: "settings"
                            size: 14
                            color: Theme.primary
                        }
                        StyledText {
                            text: "Settings › Assistant"
                            font.pixelSize: Tokens.font.size.small
                            font.weight: Tokens.font.weight.medium
                            color: Theme.primary
                        }
                    }

                    MouseArea {
                        id: bannerBtnArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openAssistantSettings()
                    }
                }
            }
        }

        // ── Pending picture attachments + vision warning ─────────────────────
        ColumnLayout {
            visible: root.attachmentCount > 0
            Layout.fillWidth: true
            spacing: 6

            Flickable {
                id: attachFlick
                Layout.fillWidth: true
                implicitHeight: 64
                contentWidth: attachRow.implicitWidth
                contentHeight: height
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    id: attachRow
                    spacing: 8
                    y: 4

                    Repeater {
                        model: Assistant.attachments

                        Item {
                            id: thumbSlot
                            required property string modelData
                            required property int index
                            width: 58
                            height: 58

                            ClippingRectangle {
                                anchors.left: parent.left
                                anchors.bottom: parent.bottom
                                width: 54
                                height: 54
                                radius: Tokens.rounding.sm
                                color: Theme.surfaceContainerHighest
                                border.width: 1
                                border.color: Theme.alpha(Theme.outlineVariant, 0.6)

                                Image {
                                    anchors.fill: parent
                                    source: thumbSlot.modelData.startsWith("file://")
                                        ? thumbSlot.modelData
                                        : "file://" + thumbSlot.modelData
                                    fillMode: Image.PreserveAspectCrop
                                    sourceSize.width: 120
                                    sourceSize.height: 120
                                    asynchronous: true
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.previewImagePath = thumbSlot.modelData
                                }
                            }

                            // Remove (×) button
                            Rectangle {
                                anchors.right: parent.right
                                anchors.top: parent.top
                                width: 20
                                height: 20
                                radius: 10
                                color: removeThumbArea.containsMouse ? Theme.error : Theme.surfaceContainerHighest
                                border.width: 1
                                border.color: Theme.alpha(Theme.outlineVariant, 0.7)

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    icon: "close"
                                    size: 13
                                    color: removeThumbArea.containsMouse ? Theme.onError : Theme.onSurface
                                }

                                MouseArea {
                                    id: removeThumbArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Assistant.removeAttachment(thumbSlot.index)
                                }
                            }
                        }
                    }
                }
            }

            RowLayout {
                visible: root.visionBlocked
                Layout.fillWidth: true
                spacing: 6

                MaterialIcon {
                    icon: "visibility_off"
                    size: 15
                    color: Theme.warning
                }

                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: "This model cannot read pictures. Pick a vision model or remove the picture."
                    font.family: Tokens.font.family.sans
                    font.pixelSize: Tokens.font.size.tiny + 1
                    color: Theme.warning
                }
            }
        }

        // ── Input box ────────────────────────────────────────────────────────
        Rectangle {
            id: inputCard
            Layout.fillWidth: true
            readonly property real editH: Math.min(124, Math.max(24, inputEdit.contentHeight))
            // At least room for the 32 px buttons (plus the 8 px margins), so the
            // picture and send buttons sit on the same line.
            implicitHeight: Math.max(48, editH + 18)
            radius: Tokens.rounding.lg
            color: Theme.surfaceContainerHigh
            border.width: 1
            border.color: inputEdit.activeFocus
                ? Theme.alpha(Theme.primary, 0.75)
                : Theme.alpha(Theme.outlineVariant, 0.55)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                anchors.topMargin: 8
                anchors.bottomMargin: 8
                spacing: 8

                // Attach picture button
                Rectangle {
                    id: attachBtn
                    Layout.alignment: Qt.AlignBottom
                    implicitWidth: 32
                    implicitHeight: 32
                    radius: 16
                    color: root.attachMenuOpen || attachBtnArea.containsMouse
                        ? Theme.alpha(Theme.onSurface, 0.1)
                        : "transparent"

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: "add_photo_alternate"
                        size: 19
                        color: root.attachMenuOpen ? Theme.primary : Theme.onSurfaceVariant
                    }

                    MouseArea {
                        id: attachBtnArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.modelMenuOpen = false;
                            root.historyOpen = false;
                            root.attachMenuOpen = !root.attachMenuOpen;
                        }
                    }
                }

                Flickable {
                    id: inputFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: inputEdit.contentHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    function ensureCursorVisible(rect: rect): void {
                        if (contentY >= rect.y)
                            contentY = rect.y;
                        else if (contentY + height <= rect.y + rect.height)
                            contentY = rect.y + rect.height - height;
                    }

                    TextEdit {
                        id: inputEdit
                        width: inputFlick.width
                        // one line: in the middle, beside the buttons
                        y: Math.max(0, (inputFlick.height - contentHeight) / 2)
                        wrapMode: TextEdit.Wrap
                        selectByMouse: true
                        textFormat: TextEdit.PlainText
                        horizontalAlignment: inputEdit.text.length > 0
                            ? (root.inputIsRtl ? TextEdit.AlignRight : TextEdit.AlignLeft)
                            : TextEdit.AlignLeft
                        font.family: Tokens.font.family.sans
                        font.pixelSize: Tokens.font.size.body
                        color: Theme.onSurface
                        selectionColor: Theme.alpha(Theme.primary, 0.35)
                        selectedTextColor: Theme.onSurface

                        onCursorRectangleChanged: inputFlick.ensureCursorVisible(cursorRectangle)

                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Escape) {
                                if (root.previewImagePath !== "")
                                    root.previewImagePath = "";
                                else if (root.historyOpen)
                                    root.historyOpen = false;
                                else if (root.attachMenuOpen)
                                    root.attachMenuOpen = false;
                                else if (root.modelMenuOpen)
                                    root.modelMenuOpen = false;
                                else
                                    root.closeRequested();
                                event.accepted = true;
                                return;
                            }
                            if (event.matches(StandardKey.Paste)) {
                                event.accepted = true;
                                if (!pasteCheckProc.running)
                                    pasteCheckProc.running = true;
                                return;
                            }
                            if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                                && !(event.modifiers & Qt.ShiftModifier)) {
                                event.accepted = true;
                                root.sendCurrentInput();
                            }
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            visible: inputEdit.text.length === 0
                            text: root.attachmentCount > 0 ? "Ask about this picture…" : "Message Blue Line…"
                            font.family: Tokens.font.family.sans
                            font.pixelSize: Tokens.font.size.body
                            color: Theme.alpha(Theme.onSurface, 0.45)
                        }
                    }
                }

                // Send button (turns into Stop button while Assistant.busy)
                Rectangle {
                    id: sendStopBtn
                    Layout.alignment: Qt.AlignBottom
                    implicitWidth: 32
                    implicitHeight: 32
                    radius: 16
                    color: Assistant.busy
                        ? (sendStopArea.containsMouse ? Theme.error : Theme.alpha(Theme.error, 0.85))
                        : root.canSend
                            ? (sendStopArea.containsMouse ? Theme.layer(Theme.primary, Theme.onPrimary, 0.14) : Theme.primary)
                            : Theme.alpha(Theme.onSurface, 0.08)

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: Assistant.busy ? "stop" : "arrow_upward"
                        fill: Assistant.busy ? 1 : 0
                        size: 18
                        color: Assistant.busy
                            ? Theme.onError
                            : root.canSend
                                ? Theme.onPrimary
                                : Theme.alpha(Theme.onSurface, 0.38)
                    }

                    MouseArea {
                        id: sendStopArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: Assistant.busy || root.canSend
                        cursorShape: (Assistant.busy || root.canSend) ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (Assistant.busy)
                                Assistant.stop();
                            else
                                root.sendCurrentInput();
                        }
                    }
                }
            }
        }
    }

    // ── Attach picture menu popover ──────────────────────────────────────────
    Item {
        id: attachPopoverLayer
        anchors.fill: parent
        visible: Assistant.enabled && root.attachMenuOpen
        z: 48

        MouseArea {
            anchors.fill: parent
            onClicked: root.attachMenuOpen = false
        }

        Rectangle {
            id: attachMenu
            readonly property point btnPos: root.attachMenuOpen
                ? attachBtn.mapToItem(root, 0, 0)
                : Qt.point(14, root.height - 60)
            x: Math.max(12, Math.min(btnPos.x, root.width - width - 12))
            y: Math.max(12, btnPos.y - implicitHeight - 8)
            width: 204
            implicitHeight: attachMenuCol.implicitHeight + 12
            radius: Tokens.rounding.md
            color: Theme.surfaceContainerHighest
            border.width: 1
            border.color: Theme.alpha(Theme.outlineVariant, 0.65)
            clip: true

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: attachMenuCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 6
                spacing: 2

                Repeater {
                    model: [
                        { id: "file", icon: "image", label: "Picture file…" },
                        { id: "screen", icon: "screenshot_monitor", label: "Screenshot" },
                        { id: "region", icon: "crop", label: "Select an area" },
                        { id: "clipboard", icon: "content_paste", label: "Paste picture" }
                    ]

                    Rectangle {
                        id: attachOpt
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 32
                        radius: Tokens.rounding.sm
                        color: attachOptArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.08) : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            MaterialIcon {
                                icon: attachOpt.modelData.icon
                                size: 17
                                color: Theme.primary
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: attachOpt.modelData.label
                                font.pixelSize: Tokens.font.size.small
                                color: Theme.onSurface
                            }
                        }

                        MouseArea {
                            id: attachOptArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.attachMenuOpen = false;
                                const action = attachOpt.modelData.id;
                                if (action === "file")
                                    root.pickPictureRequested();
                                else if (action === "clipboard")
                                    Assistant.capture("clipboard");
                                else
                                    root.captureRequested(action, false);
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Model picker popover menu ────────────────────────────────────────────
    Item {
        id: modelPopoverLayer
        anchors.fill: parent
        visible: Assistant.enabled && root.modelMenuOpen
        z: 50

        MouseArea {
            anchors.fill: parent
            onClicked: root.modelMenuOpen = false
        }

        Rectangle {
            id: modelMenu
            readonly property point chipPos: root.modelMenuOpen
                ? modelChip.mapToItem(root, 0, modelChip.height + 6)
                : Qt.point(14, 48)
            x: Math.max(12, Math.min(chipPos.x, root.width - width - 12))
            y: Math.max(44, chipPos.y)
            width: Math.min(280, root.width - 24)
            implicitHeight: menuCol.implicitHeight + 12
            radius: Tokens.rounding.md
            color: Theme.surfaceContainerHighest
            border.width: 1
            border.color: Theme.alpha(Theme.outlineVariant, 0.65)
            clip: true

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                id: menuCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 6
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 8
                    Layout.rightMargin: 4
                    spacing: 6

                    StyledText {
                        Layout.fillWidth: true
                        text: Assistant.provider === "ollama" ? "Ollama models"
                            : Assistant.provider === "anthropic" ? "Claude models"
                            : "Available models"
                        font.pixelSize: Tokens.font.size.tiny + 1
                        font.weight: Tokens.font.weight.bold
                        color: Theme.onSurfaceVariant
                    }

                    Rectangle {
                        implicitWidth: 24
                        implicitHeight: 24
                        radius: 12
                        color: refreshArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.1) : "transparent"

                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: "refresh"
                            size: 15
                            color: Assistant.modelsLoading ? Theme.primary : Theme.onSurfaceVariant
                        }

                        MouseArea {
                            id: refreshArea
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !Assistant.modelsLoading
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Assistant.refreshModels()
                        }
                    }
                }

                StyledText {
                    visible: Assistant.modelsLoading && Assistant.models.length === 0
                    Layout.fillWidth: true
                    Layout.margins: 8
                    horizontalAlignment: Text.AlignHCenter
                    text: "Loading models…"
                    font.pixelSize: Tokens.font.size.small
                    color: Theme.onSurfaceVariant
                }

                StyledText {
                    visible: !Assistant.modelsLoading && Assistant.models.length === 0
                    Layout.fillWidth: true
                    Layout.margins: 8
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: Assistant.provider === "ollama" && !Assistant.ollamaRunning
                        ? "Ollama is not running"
                        : "No models listed yet"
                    font.pixelSize: Tokens.font.size.small
                    color: Theme.onSurfaceVariant
                }

                Flickable {
                    id: modelsListFlick
                    visible: Assistant.models.length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(220, modelsListCol.implicitHeight)
                    contentWidth: width
                    contentHeight: modelsListCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: modelsListCol
                        width: modelsListFlick.width
                        spacing: 2

                        Repeater {
                            model: Assistant.models

                            Rectangle {
                                id: modelItem
                                required property string modelData
                                readonly property bool selected: Assistant.model === modelData

                                Layout.fillWidth: true
                                implicitHeight: 30
                                radius: Tokens.rounding.sm
                                color: selected
                                    ? Theme.alpha(Theme.primary, 0.18)
                                    : (modelItemArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.08) : "transparent")

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 6

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: modelItem.modelData
                                        font.family: Tokens.font.family.mono
                                        font.pixelSize: Tokens.font.size.small - 1
                                        color: modelItem.selected ? Theme.primary : Theme.onSurface
                                        elide: Text.ElideRight
                                    }

                                    MaterialIcon {
                                        visible: modelItem.selected
                                        icon: "check"
                                        size: 15
                                        color: Theme.primary
                                    }
                                }

                                MouseArea {
                                    id: modelItemArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Assistant.setModel(modelItem.modelData);
                                        root.modelMenuOpen = false;
                                        inputEdit.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: Theme.alpha(Theme.outlineVariant, 0.45)
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: Tokens.rounding.sm
                    color: menuSettingsArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.08) : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 6

                        MaterialIcon {
                            icon: "settings"
                            size: 15
                            color: Theme.onSurfaceVariant
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: "Settings › Assistant"
                            font.pixelSize: Tokens.font.size.small
                            color: Theme.onSurface
                        }
                    }

                    MouseArea {
                        id: menuSettingsArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.modelMenuOpen = false;
                            root.openAssistantSettings();
                        }
                    }
                }
            }
        }
    }

    // ── Saved chats history drawer ───────────────────────────────────────────
    ChatHistory {
        anchors.fill: parent
        open: Assistant.enabled && root.historyOpen
        z: 52
        onCloseRequested: {
            root.historyOpen = false;
            inputEdit.forceActiveFocus();
        }
        onChatOpened: {
            root.stickToBottom = true;
            Qt.callLater(root.scrollToBottom);
        }
    }

    // ── Drag-over visual cue ─────────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        anchors.margins: 6
        visible: Assistant.enabled && imageDropArea.containsDrag
        radius: Tokens.rounding.lg
        color: Theme.alpha(Theme.primary, 0.12)
        border.width: 2
        border.color: Theme.primary
        z: 60

        ColumnLayout {
            anchors.centerIn: parent
            spacing: 6

            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                icon: "add_photo_alternate"
                size: 32
                color: Theme.primary
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: "Drop picture to attach"
                font.weight: Tokens.font.weight.bold
                color: Theme.onSurface
            }
        }
    }

    // ── Big image lightbox overlay ───────────────────────────────────────────
    Rectangle {
        id: previewOverlay
        anchors.fill: parent
        visible: root.previewImagePath !== ""
        color: Qt.rgba(0, 0, 0, 0.82)
        focus: visible
        z: 70

        Keys.onEscapePressed: event => {
            root.previewImagePath = "";
            inputEdit.forceActiveFocus();
            event.accepted = true;
        }

        MouseArea {
            anchors.fill: parent
            onClicked: {
                root.previewImagePath = "";
                inputEdit.forceActiveFocus();
            }
        }

        Image {
            anchors.fill: parent
            anchors.margins: 24
            source: root.previewImagePath
                ? (root.previewImagePath.startsWith("file://")
                    ? root.previewImagePath
                    : "file://" + root.previewImagePath)
                : ""
            fillMode: Image.PreserveAspectFit
            asynchronous: true
        }

        Rectangle {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 12
            width: 32
            height: 32
            radius: 16
            color: previewCloseArea.containsMouse
                ? Theme.surfaceContainerHighest
                : Theme.alpha(Theme.surfaceContainerHigh, 0.9)

            MaterialIcon {
                anchors.centerIn: parent
                icon: "close"
                size: 18
                color: Theme.onSurface
            }

            MouseArea {
                id: previewCloseArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.previewImagePath = "";
                    inputEdit.forceActiveFocus();
                }
            }
        }
    }

    // IPC prefill: put the waiting text into the input box.
    Connections {
        target: Assistant
        function onDraftChanged() {
            if (!Assistant.draft)
                return;
            inputEdit.text = Assistant.draft;
            Assistant.draft = "";
            inputEdit.forceActiveFocus();
        }
    }
}
