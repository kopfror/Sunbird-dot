pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.config
import qs.theme
import qs.components
import "markdown.js" as Md

// Compact popup card for Quick Actions on selected text.
// Supports keyboard shortcuts (1-6, arrows + Enter, Esc), Markdown + RTL/LTR
// streaming answers, Copy, Replace (Translate & Fix), and Open in chat.
FocusScope {
    id: root

    required property var panel
    required property bool shown
    property real maxWidth: 492
    property real maxHeight: 620

    readonly property real cardWidth: Math.min(492, Math.max(340, maxWidth))
    readonly property bool hasResponseArea: panel.busy || panel.answer.length > 0 || panel.error.length > 0
    readonly property bool sourceRtl: Md.isRtl(panel.sourceText)
    readonly property var answerBlocks: panel.answer.length > 0 ? Md.parseBlocks(panel.answer) : []

    property bool stickToBottom: true

    // The window moves when the header is dragged.
    signal dragBy(real dx, real dy)
    signal dragFinished()

    width: cardWidth
    height: Math.min(maxHeight, Math.ceil(cardRect.implicitHeight))

    function hexColor(c: color): string {
        const ch = v => Math.max(0, Math.min(255, Math.round(v * 255))).toString(16).padStart(2, "0");
        return "#" + ch(c.r) + ch(c.g) + ch(c.b);
    }

    function focusInitial(): void {
        if (!panel.assistantEnabled) {
            keyCatcher.forceActiveFocus();
        } else if (panel.manualMode) {
            manualEdit.forceActiveFocus();
        } else if (panel.askOpen) {
            askInput.forceActiveFocus();
        } else {
            keyCatcher.forceActiveFocus();
        }
    }

    function scrollAnswerToBottom(): void {
        if (!stickToBottom)
            return;
        const maxY = Math.max(0, answerFlick.contentHeight - answerFlick.height);
        answerFlick.contentY = maxY;
    }

    onShownChanged: if (shown) Qt.callLater(root.focusInitial)
    Component.onCompleted: if (shown) Qt.callLater(root.focusInitial)

    Connections {
        target: root.panel

        function onAskOpenChanged(): void {
            if (root.panel.askOpen)
                Qt.callLater(() => askInput.forceActiveFocus());
            else if (root.shown)
                Qt.callLater(root.focusInitial);
        }

        function onManualModeChanged(): void {
            if (root.panel.manualMode && root.shown)
                Qt.callLater(() => manualEdit.forceActiveFocus());
        }

        function onAnswerChanged(): void {
            if (root.panel.answer.length === 0)
                root.stickToBottom = true;
            else
                Qt.callLater(root.scrollAnswerToBottom);
        }
    }

    // Main keyboard handler when not typing inside manualEdit / askInput.
    Item {
        id: keyCatcher
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                root.panel.hide();
                event.accepted = true;
                return;
            }
            if (!root.panel.assistantEnabled)
                return;

            // Number keys 1..6 trigger actions directly.
            const digit = event.key - Qt.Key_1;
            if (digit >= 0 && digit < root.panel.actions.length && event.modifiers === Qt.NoModifier) {
                root.panel.triggerAction(root.panel.actions[digit].id);
                event.accepted = true;
                return;
            }

            // 3x2 grid arrow navigation.
            const count = root.panel.actions.length;
            const cols = 3;
            if (event.key === Qt.Key_Right) {
                root.panel.selectedIndex = (root.panel.selectedIndex + 1) % count;
                event.accepted = true;
            } else if (event.key === Qt.Key_Left) {
                root.panel.selectedIndex = (root.panel.selectedIndex - 1 + count) % count;
                event.accepted = true;
            } else if (event.key === Qt.Key_Down) {
                root.panel.selectedIndex = (root.panel.selectedIndex + cols) % count;
                event.accepted = true;
            } else if (event.key === Qt.Key_Up) {
                root.panel.selectedIndex = (root.panel.selectedIndex - cols + count) % count;
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                const act = root.panel.actions[root.panel.selectedIndex];
                if (act)
                    root.panel.triggerAction(act.id);
                event.accepted = true;
            } else if (event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier) && root.panel.answer.length > 0) {
                root.panel.copyAnswer();
                event.accepted = true;
            }
        }
    }

    Rectangle {
        id: cardRect

        width: root.width
        height: root.height
        implicitHeight: mainCol.implicitHeight + 28
        radius: Tokens.rounding.xl
        // see-through (the compositor blurs what is behind it)
        color: Theme.alpha(Theme.surfaceContainer, 0.8)
        border.width: 1
        border.color: Theme.alpha(Theme.outlineVariant, 0.55)
        clip: true

        opacity: root.shown ? 1 : 0
        scale: root.shown ? 1.0 : 0.96
        transform: Translate {
            y: root.shown ? 0 : -8
            Behavior on y {
                Anim {
                    duration: Tokens.anim.duration.fast
                    easing.bezierCurve: Tokens.anim.curve.emphasizedDecel
                }
            }
        }
        Behavior on opacity {
            Anim {
                duration: Tokens.anim.duration.fast
                easing.bezierCurve: Tokens.anim.curve.standardDecel
            }
        }
        Behavior on scale {
            Anim {
                duration: Tokens.anim.duration.fast
                easing.bezierCurve: Tokens.anim.curve.emphasizedDecel
            }
        }

        // Swallow clicks inside the card.
        MouseArea {
            anchors.fill: parent
        }

        // Drag the card by its header (empty parts of it).
        MouseArea {
            id: dragArea
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 14 + 26 + 8
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property real px: 0
            property real py: 0
            onPressed: mouse => { px = mouse.x; py = mouse.y; }
            onPositionChanged: mouse => {
                if (pressed)
                    root.dragBy(mouse.x - px, mouse.y - py);
            }
            onReleased: root.dragFinished()
        }

        ColumnLayout {
            id: mainCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 10

            // ── Header ───────────────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    implicitWidth: 26
                    implicitHeight: 26
                    radius: 13
                    color: Theme.alpha(Theme.primary, 0.16)

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: "auto_awesome"
                        size: 15
                        color: Theme.primary
                    }
                }

                StyledText {
                    text: "Quick Actions"
                    font.pixelSize: Tokens.font.size.body
                    font.weight: Tokens.font.weight.bold
                    color: Theme.onSurface
                }

                Rectangle {
                    visible: root.panel.assistantEnabled
                    implicitWidth: originText.implicitWidth + 12
                    implicitHeight: 20
                    radius: 10
                    color: Theme.alpha(Theme.onSurface, 0.08)

                    StyledText {
                        id: originText
                        anchors.centerIn: parent
                        text: root.panel.reading ? "Reading…"
                            : root.panel.sourceOrigin === "picture" ? "Picture"
                            : root.panel.sourceOrigin === "primary" ? "Selection"
                            : root.panel.sourceOrigin === "clipboard" ? "Clipboard"
                            : "Typed"
                        font.pixelSize: Tokens.font.size.tiny + 1
                        color: Theme.onSurfaceVariant
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    visible: root.panel.assistantEnabled && root.panel.model.length > 0
                    implicitWidth: Math.min(130, modelChipText.implicitWidth + 14)
                    implicitHeight: 22
                    radius: 11
                    color: Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: Theme.alpha(Theme.outlineVariant, 0.4)

                    StyledText {
                        id: modelChipText
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, parent.width - 12)
                        text: root.panel.model
                        font.pixelSize: Tokens.font.size.tiny + 1
                        color: Theme.onSurfaceVariant
                        elide: Text.ElideRight
                    }
                }

                // Pick: hide, drag a box over any part of the screen, come back with it.
                Rectangle {
                    visible: root.panel.assistantEnabled
                    implicitWidth: pickRow.implicitWidth + 16
                    implicitHeight: 26
                    radius: 13
                    color: pickArea.containsMouse ? Theme.alpha(Theme.primary, 0.9) : Theme.alpha(Theme.primary, 0.18)

                    Row {
                        id: pickRow
                        anchors.centerIn: parent
                        spacing: 4

                        MaterialIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "screenshot_region"
                            size: 15
                            color: pickArea.containsMouse ? Theme.onPrimary : Theme.primary
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Pick"
                            font.pixelSize: Tokens.font.size.tiny + 1
                            font.weight: Tokens.font.weight.medium
                            color: pickArea.containsMouse ? Theme.onPrimary : Theme.primary
                        }
                    }

                    MouseArea {
                        id: pickArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.panel.pickFromScreen()
                    }
                }

                // Mark: freeze the screen and draw a circle around what you mean.
                Rectangle {
                    visible: root.panel.assistantEnabled
                    implicitWidth: markRow.implicitWidth + 16
                    implicitHeight: 26
                    radius: 13
                    color: markArea.containsMouse ? Theme.alpha(Theme.primary, 0.9) : Theme.alpha(Theme.primary, 0.18)

                    Row {
                        id: markRow
                        anchors.centerIn: parent
                        spacing: 4

                        MaterialIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "gesture"
                            size: 15
                            color: markArea.containsMouse ? Theme.onPrimary : Theme.primary
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Mark"
                            font.pixelSize: Tokens.font.size.tiny + 1
                            font.weight: Tokens.font.weight.medium
                            color: markArea.containsMouse ? Theme.onPrimary : Theme.primary
                        }
                    }

                    MouseArea {
                        id: markArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.panel.markFromScreen()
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
                        onClicked: root.panel.hide()
                    }
                }
            }

            // ── Disabled state (Assistant off in Settings) ───────────────────
            Rectangle {
                visible: !root.panel.assistantEnabled
                Layout.fillWidth: true
                implicitHeight: offCol.implicitHeight + 28
                radius: Tokens.rounding.lg
                color: Theme.surfaceContainerLow
                border.width: 1
                border.color: Theme.alpha(Theme.outlineVariant, 0.4)

                ColumnLayout {
                    id: offCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 14
                    spacing: 8

                    StyledText {
                        Layout.fillWidth: true
                        text: "Blue Line is turned off"
                        font.pixelSize: Tokens.font.size.body
                        font.weight: Tokens.font.weight.bold
                        color: Theme.onSurface
                        horizontalAlignment: Text.AlignHCenter
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Enable the built-in assistant in Settings to translate, explain, summarise, or fix selected text."
                        wrapMode: Text.Wrap
                        horizontalAlignment: Text.AlignHCenter
                        font.family: Tokens.font.family.sans
                        font.pixelSize: Tokens.font.size.small
                        color: Theme.onSurfaceVariant
                    }

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 4
                        implicitWidth: openSetRow.implicitWidth + 24
                        implicitHeight: 32
                        radius: 16
                        color: openSetArea.containsMouse ? Theme.alpha(Theme.primary, 0.9) : Theme.primary

                        RowLayout {
                            id: openSetRow
                            anchors.centerIn: parent
                            spacing: 6

                            MaterialIcon {
                                icon: "settings"
                                size: 16
                                color: Theme.onPrimary
                            }
                            StyledText {
                                text: "Settings › Assistant"
                                font.pixelSize: Tokens.font.size.small
                                font.weight: Tokens.font.weight.medium
                                color: Theme.onPrimary
                            }
                        }

                        MouseArea {
                            id: openSetArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.panel.openAssistantSettings()
                        }
                    }
                }
            }

            // ── Source text preview (~3 lines) ───────────────────────────────
            Rectangle {
                visible: root.panel.assistantEnabled && !root.panel.manualMode
                Layout.fillWidth: true
                implicitHeight: Math.max(pickThumb.visible ? 64 : 38, previewText.implicitHeight + 16)
                radius: Tokens.rounding.md
                color: Theme.surfaceContainerLow
                border.width: 1
                border.color: Theme.alpha(Theme.outlineVariant, 0.45)

                Image {
                    id: pickThumb
                    visible: root.panel.sourceImage.length > 0
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.margins: 6
                    width: visible ? 72 : 0
                    height: visible ? 52 : 0
                    source: root.panel.sourceImage ? "file://" + root.panel.sourceImage : ""
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: false

                    // Click: see the picked part (with the drawn circle) full size.
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Quickshell.execDetached(["xdg-open", root.panel.sourceImage])
                    }
                }

                Text {
                    id: previewText
                    anchors.left: pickThumb.visible ? pickThumb.right : parent.left
                    anchors.right: editBtn.left
                    anchors.top: parent.top
                    anchors.leftMargin: 12
                    anchors.rightMargin: 6
                    anchors.topMargin: 8
                    text: root.panel.sourceText.length > 0 ? root.panel.sourceText
                        : (root.panel.sourceImage ? "No text in this picture — ask about what it shows." : "")
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    horizontalAlignment: root.sourceRtl ? Text.AlignRight : Text.AlignLeft
                    font.family: Tokens.font.family.sans
                    font.pixelSize: Tokens.font.size.small + 1
                    lineHeight: 1.3
                    color: Theme.onSurfaceVariant
                }

                Rectangle {
                    id: editBtn
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 6
                    width: 24
                    height: 24
                    radius: 12
                    color: editBtnArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.1) : "transparent"

                    MaterialIcon {
                        anchors.centerIn: parent
                        icon: "edit"
                        size: 14
                        color: Theme.onSurfaceVariant
                    }

                    MouseArea {
                        id: editBtnArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.panel.manualMode = true
                    }
                }
            }

            // ── Manual input (when both selection and clipboard are empty) ───
            Rectangle {
                visible: root.panel.assistantEnabled && root.panel.manualMode
                Layout.fillWidth: true
                implicitHeight: Math.min(112, Math.max(66, manualEdit.contentHeight + 18))
                radius: Tokens.rounding.md
                color: Theme.surfaceContainerLow
                border.width: 1
                border.color: manualEdit.activeFocus
                    ? Theme.primary
                    : Theme.alpha(Theme.outlineVariant, 0.5)
                clip: true

                Flickable {
                    id: manualFlick
                    anchors.fill: parent
                    anchors.margins: 9
                    contentWidth: width
                    contentHeight: manualEdit.contentHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    TextEdit {
                        id: manualEdit
                        width: manualFlick.width
                        height: Math.max(manualFlick.height, contentHeight)
                        text: root.panel.sourceText
                        wrapMode: TextEdit.Wrap
                        selectByMouse: true
                        horizontalAlignment: Md.isRtl(text) ? TextEdit.AlignRight : TextEdit.AlignLeft
                        font.family: Tokens.font.family.sans
                        font.pixelSize: Tokens.font.size.small + 1
                        color: Theme.onSurface
                        selectionColor: Theme.alpha(Theme.primary, 0.35)
                        selectedTextColor: Theme.onSurface
                        onTextChanged: {
                            if (root.panel.sourceText !== text)
                                root.panel.sourceText = text;
                        }
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Escape) {
                                root.panel.hide();
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Tab) {
                                keyCatcher.forceActiveFocus();
                                event.accepted = true;
                            }
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            visible: manualEdit.text.length === 0
                            text: "Select text in any app, press Pick to choose any part of the screen, or type here…"
                            wrapMode: Text.Wrap
                            font.family: Tokens.font.family.sans
                            font.pixelSize: Tokens.font.size.small + 1
                            color: Theme.alpha(Theme.onSurfaceVariant, 0.65)
                        }
                    }
                }
            }

            // ── Action grid (1-6, arrows + Enter) ────────────────────────────
            GridLayout {
                visible: root.panel.assistantEnabled
                Layout.fillWidth: true
                columns: 3
                rowSpacing: 6
                columnSpacing: 6

                Repeater {
                    model: root.panel.actions

                    Rectangle {
                        id: actBtn
                        required property var modelData
                        required property int index

                        readonly property bool isActive: root.panel.activeAction === modelData.id
                            || (modelData.id === "ask" && root.panel.askOpen)
                        readonly property bool isFocused: !manualEdit.activeFocus && !askInput.activeFocus
                            && root.panel.selectedIndex === index

                        Layout.fillWidth: true
                        implicitHeight: 36
                        radius: Tokens.rounding.md
                        color: isActive ? Theme.primaryContainer
                            : isFocused ? Theme.alpha(Theme.primary, 0.16)
                            : actArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.08)
                            : Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: isActive ? Theme.alpha(Theme.primary, 0.55)
                            : isFocused ? Theme.primary
                            : Theme.alpha(Theme.outlineVariant, 0.35)

                        Behavior on color { ColorAnim { duration: Tokens.anim.duration.fast } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 5

                            Rectangle {
                                implicitWidth: 16
                                implicitHeight: 16
                                radius: 4
                                color: actBtn.isActive
                                    ? Theme.alpha(Theme.onPrimaryContainer, 0.14)
                                    : Theme.alpha(Theme.onSurface, 0.09)

                                Text {
                                    anchors.centerIn: parent
                                    text: actBtn.modelData.num
                                    font.family: Tokens.font.family.mono
                                    font.pixelSize: Tokens.font.size.tiny
                                    font.weight: Tokens.font.weight.bold
                                    color: actBtn.isActive ? Theme.onPrimaryContainer : Theme.onSurfaceVariant
                                }
                            }

                            MaterialIcon {
                                icon: actBtn.modelData.icon
                                size: 15
                                color: actBtn.isActive ? Theme.onPrimaryContainer
                                    : actBtn.isFocused ? Theme.primary : Theme.onSurfaceVariant
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: root.panel.labelFor(actBtn.modelData.id)
                                font.pixelSize: Tokens.font.size.small
                                font.weight: (actBtn.isActive || actBtn.isFocused)
                                    ? Tokens.font.weight.medium : Tokens.font.weight.regular
                                color: actBtn.isActive ? Theme.onPrimaryContainer : Theme.onSurface
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: actArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.panel.selectedIndex = actBtn.index
                            onClicked: root.panel.triggerAction(actBtn.modelData.id)
                        }
                    }
                }
            }

            // ── Inline Ask… field ────────────────────────────────────────────
            Rectangle {
                visible: root.panel.assistantEnabled && root.panel.askOpen
                Layout.fillWidth: true
                implicitHeight: 38
                radius: Tokens.rounding.md
                color: Theme.surfaceContainerLow
                border.width: 1
                border.color: askInput.activeFocus ? Theme.primary : Theme.alpha(Theme.outlineVariant, 0.5)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 6
                    spacing: 6

                    TextInput {
                        id: askInput
                        Layout.fillWidth: true
                        text: root.panel.customQuestion
                        color: Theme.onSurface
                        font.family: Tokens.font.family.sans
                        font.pixelSize: Tokens.font.size.small + 1
                        horizontalAlignment: Md.isRtl(text) ? TextInput.AlignRight : TextInput.AlignLeft
                        clip: true
                        selectByMouse: true
                        selectionColor: Theme.alpha(Theme.primary, 0.35)
                        selectedTextColor: Theme.onSurface
                        onTextChanged: root.panel.customQuestion = text
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Escape) {
                                root.panel.hide();
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                root.panel.runAction("ask", askInput.text);
                                event.accepted = true;
                            }
                        }

                        Text {
                            anchors.fill: parent
                            visible: askInput.text.length === 0
                            text: "Ask anything about this text…"
                            verticalAlignment: Text.AlignVCenter
                            font: askInput.font
                            color: Theme.alpha(Theme.onSurfaceVariant, 0.65)
                        }
                    }

                    Rectangle {
                        implicitWidth: 28
                        implicitHeight: 26
                        radius: 13
                        color: askInput.text.trim().length > 0
                            ? (askSendArea.containsMouse ? Theme.alpha(Theme.primary, 0.88) : Theme.primary)
                            : Theme.alpha(Theme.onSurface, 0.08)

                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: "arrow_upward"
                            size: 16
                            color: askInput.text.trim().length > 0 ? Theme.onPrimary : Theme.onSurfaceVariant
                        }

                        MouseArea {
                            id: askSendArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: askInput.text.trim().length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.panel.runAction("ask", askInput.text)
                        }
                    }
                }
            }

            // ── Status hint when no response yet (e.g. empty manual submit) ──
            StyledText {
                visible: root.panel.assistantEnabled && !root.hasResponseArea && root.panel.statusNote.length > 0
                Layout.fillWidth: true
                text: root.panel.statusNote
                font.pixelSize: Tokens.font.size.small
                color: Theme.primary
            }

            // ── Divider before streaming response ────────────────────────────
            Rectangle {
                visible: root.panel.assistantEnabled && root.hasResponseArea
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Theme.alpha(Theme.outlineVariant, 0.45)
            }

            // ── Typing indicator (waiting for first token) ───────────────────
            Rectangle {
                id: typingPill
                visible: root.panel.assistantEnabled && root.panel.busy && root.panel.answer.length === 0
                implicitWidth: typingRow.implicitWidth + 24
                implicitHeight: 34
                radius: Tokens.rounding.lg
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.alpha(Theme.outlineVariant, 0.4)

                property int phase: 0
                Timer {
                    interval: 300
                    repeat: true
                    running: typingPill.visible && Config.appearance.animationScale > 0
                    onTriggered: typingPill.phase = (typingPill.phase + 1) % 3
                }

                RowLayout {
                    id: typingRow
                    anchors.centerIn: parent
                    spacing: 8

                    Row {
                        spacing: 5
                        Repeater {
                            model: 3
                            Rectangle {
                                required property int index
                                width: 6
                                height: 6
                                radius: 3
                                color: Theme.primary
                                opacity: Config.appearance.animationScale <= 0 ? 0.65
                                    : (typingPill.phase === index ? 1.0 : 0.3)
                                Behavior on opacity { NumberAnimation { duration: 200 } }
                            }
                        }
                    }

                    StyledText {
                        text: "Thinking…"
                        font.pixelSize: Tokens.font.size.small
                        color: Theme.onSurfaceVariant
                    }
                }
            }

            // ── Calm error box ───────────────────────────────────────────────
            Rectangle {
                visible: root.panel.assistantEnabled && root.panel.error.length > 0 && root.panel.answer.length === 0
                Layout.fillWidth: true
                implicitHeight: errCol.implicitHeight + 20
                radius: Tokens.rounding.md
                color: Theme.alpha(Theme.errorContainer, Theme.isDark ? 0.35 : 0.6)
                border.width: 1
                border.color: Theme.alpha(Theme.error, 0.4)

                ColumnLayout {
                    id: errCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        MaterialIcon {
                            icon: "error"
                            size: 16
                            color: Theme.error
                            Layout.alignment: Qt.AlignTop
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.panel.error
                            wrapMode: Text.Wrap
                            font.family: Tokens.font.family.sans
                            font.pixelSize: Tokens.font.size.small
                            color: Theme.onSurface
                        }
                    }

                    Rectangle {
                        Layout.leftMargin: 24
                        implicitWidth: errSetRow.implicitWidth + 18
                        implicitHeight: 26
                        radius: 13
                        color: errSetArea.containsMouse ? Theme.alpha(Theme.primary, 0.24) : Theme.alpha(Theme.primary, 0.14)

                        RowLayout {
                            id: errSetRow
                            anchors.centerIn: parent
                            spacing: 5
                            MaterialIcon {
                                icon: "settings"
                                size: 14
                                color: Theme.primary
                            }
                            StyledText {
                                text: "Settings › Assistant"
                                font.pixelSize: Tokens.font.size.tiny + 1
                                font.weight: Tokens.font.weight.medium
                                color: Theme.primary
                            }
                        }

                        MouseArea {
                            id: errSetArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.panel.openAssistantSettings()
                        }
                    }
                }
            }

            // ── Streamed Markdown + RTL/LTR answer ───────────────────────────
            Rectangle {
                visible: root.panel.assistantEnabled && root.panel.answer.length > 0
                Layout.fillWidth: true
                readonly property real maxAnsH: Math.max(120, Math.min(340, root.maxHeight - 250))
                implicitHeight: Math.min(maxAnsH, Math.max(44, blocksCol.implicitHeight + 22))
                radius: Tokens.rounding.lg
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.alpha(Theme.outlineVariant, 0.45)
                clip: true

                Flickable {
                    id: answerFlick
                    anchors.fill: parent
                    anchors.margins: 11
                    contentWidth: width
                    contentHeight: blocksCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    onMovementStarted: root.stickToBottom = false
                    onContentYChanged: {
                        const maxY = Math.max(0, contentHeight - height);
                        if (contentY >= maxY - 12)
                            root.stickToBottom = true;
                    }

                    ScrollBar.vertical: ScrollBar {
                        policy: answerFlick.contentHeight > answerFlick.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                    }

                    ColumnLayout {
                        id: blocksCol
                        width: answerFlick.width
                        spacing: 8

                        Repeater {
                            model: root.answerBlocks

                            Item {
                                id: blockSlot
                                required property var modelData
                                readonly property bool isCode: modelData.kind === "code"

                                Layout.fillWidth: true
                                implicitHeight: isCode
                                    ? codeLoader.implicitHeight
                                    : proseLoader.implicitHeight

                                Loader {
                                    id: proseLoader
                                    active: !blockSlot.isCode
                                    visible: active
                                    width: parent.width

                                    sourceComponent: Item {
                                        width: proseLoader.width
                                        implicitHeight: proseEdit.contentHeight

                                        TextEdit {
                                            id: proseEdit
                                            width: parent.width
                                            readOnly: true
                                            selectByMouse: true
                                            textFormat: TextEdit.RichText
                                            wrapMode: TextEdit.Wrap
                                            horizontalAlignment: blockSlot.modelData.rtl ? TextEdit.AlignRight : TextEdit.AlignLeft
                                            font.family: Tokens.font.family.sans
                                            font.pixelSize: Tokens.font.size.body
                                            color: Theme.onSurface
                                            selectionColor: Theme.alpha(Theme.primary, 0.35)
                                            selectedTextColor: Theme.onSurface
                                            text: Md.renderProseHtml(blockSlot.modelData.text, blockSlot.modelData.rtl, {
                                                codeFont: Tokens.font.family.mono,
                                                codeBg: root.hexColor(Theme.layer(Theme.surfaceContainerHigh, Theme.onSurface, 0.12)),
                                                codeFg: root.hexColor(Theme.primary),
                                                linkColor: root.hexColor(Theme.primary),
                                                quoteColor: root.hexColor(Theme.onSurfaceVariant),
                                                bodySize: Tokens.font.size.body
                                            })
                                            onLinkActivated: link => Qt.openUrlExternally(link)
                                        }
                                    }
                                }

                                Loader {
                                    id: codeLoader
                                    active: blockSlot.isCode
                                    visible: active
                                    width: parent.width

                                    sourceComponent: Rectangle {
                                        id: codeCard
                                        property bool snippetCopied: false

                                        width: codeLoader.width
                                        implicitHeight: codeHdr.height + codeEdit.contentHeight + 16
                                        radius: Tokens.rounding.sm
                                        color: Theme.surfaceContainerLowest
                                        border.width: 1
                                        border.color: Theme.alpha(Theme.outlineVariant, 0.5)
                                        clip: true

                                        Timer {
                                            id: snippetReset
                                            interval: 1500
                                            onTriggered: codeCard.snippetCopied = false
                                        }

                                        Rectangle {
                                            id: codeHdr
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.top: parent.top
                                            height: 24
                                            color: Theme.alpha(Theme.onSurface, 0.05)

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 6
                                                spacing: 6

                                                Text {
                                                    text: blockSlot.modelData.lang || "code"
                                                    font.family: Tokens.font.family.mono
                                                    font.pixelSize: Tokens.font.size.tiny + 1
                                                    color: Theme.onSurfaceVariant
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                }

                                                Rectangle {
                                                    implicitWidth: cCopyRow.implicitWidth + 10
                                                    implicitHeight: 18
                                                    radius: 9
                                                    color: cCopyArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.1) : "transparent"

                                                    RowLayout {
                                                        id: cCopyRow
                                                        anchors.centerIn: parent
                                                        spacing: 3
                                                        MaterialIcon {
                                                            icon: codeCard.snippetCopied ? "check" : "content_copy"
                                                            size: 12
                                                            color: codeCard.snippetCopied ? Theme.primary : Theme.onSurfaceVariant
                                                        }
                                                        StyledText {
                                                            text: codeCard.snippetCopied ? "Copied" : "Copy"
                                                            font.pixelSize: Tokens.font.size.tiny
                                                            color: codeCard.snippetCopied ? Theme.primary : Theme.onSurfaceVariant
                                                        }
                                                    }

                                                    MouseArea {
                                                        id: cCopyArea
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            root.panel.copyText(blockSlot.modelData.code);
                                                            codeCard.snippetCopied = true;
                                                            snippetReset.restart();
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        TextEdit {
                                            id: codeEdit
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.top: codeHdr.bottom
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            anchors.topMargin: 6
                                            readOnly: true
                                            selectByMouse: true
                                            textFormat: TextEdit.PlainText
                                            wrapMode: TextEdit.Wrap
                                            horizontalAlignment: TextEdit.AlignLeft
                                            text: blockSlot.modelData.code
                                            font.family: Tokens.font.family.mono
                                            font.pixelSize: Math.max(11, Tokens.font.size.small)
                                            color: Theme.onSurface
                                            selectionColor: Theme.alpha(Theme.primary, 0.35)
                                            selectedTextColor: Theme.onSurface
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── Answer footer: Stop / status note / Copy / Replace / Open in chat ─
            RowLayout {
                visible: root.panel.assistantEnabled && (root.panel.busy || root.panel.answer.length > 0)
                Layout.fillWidth: true
                spacing: 6

                // Stop button while streaming
                Rectangle {
                    visible: root.panel.busy
                    implicitWidth: stopRow.implicitWidth + 16
                    implicitHeight: 28
                    radius: 14
                    color: stopArea.containsMouse ? Theme.alpha(Theme.error, 0.24) : Theme.alpha(Theme.error, 0.14)

                    RowLayout {
                        id: stopRow
                        anchors.centerIn: parent
                        spacing: 4
                        MaterialIcon {
                            icon: "stop_circle"
                            size: 15
                            color: Theme.error
                        }
                        StyledText {
                            text: "Stop"
                            font.pixelSize: Tokens.font.size.small
                            font.weight: Tokens.font.weight.medium
                            color: Theme.error
                        }
                    }

                    MouseArea {
                        id: stopArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.panel.stop()
                    }
                }

                // Inline status note (e.g. "Copied — press Ctrl+V")
                Rectangle {
                    visible: !root.panel.busy && root.panel.statusNote.length > 0
                    implicitWidth: noteRow.implicitWidth + 14
                    implicitHeight: 26
                    radius: 13
                    color: Theme.alpha(Theme.primary, 0.14)

                    RowLayout {
                        id: noteRow
                        anchors.centerIn: parent
                        spacing: 4
                        MaterialIcon {
                            icon: "check_circle"
                            size: 14
                            color: Theme.primary
                        }
                        StyledText {
                            text: root.panel.statusNote
                            font.pixelSize: Tokens.font.size.tiny + 1
                            font.weight: Tokens.font.weight.medium
                            color: Theme.primary
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                // Copy
                Rectangle {
                    visible: root.panel.answer.length > 0
                    implicitWidth: copyBtnRow.implicitWidth + 16
                    implicitHeight: 28
                    radius: 14
                    color: copyBtnArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.12) : Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: Theme.alpha(Theme.outlineVariant, 0.45)

                    RowLayout {
                        id: copyBtnRow
                        anchors.centerIn: parent
                        spacing: 4
                        MaterialIcon {
                            icon: root.panel.copied ? "check" : "content_copy"
                            size: 14
                            color: root.panel.copied ? Theme.primary : Theme.onSurfaceVariant
                        }
                        StyledText {
                            text: root.panel.copied ? "Copied" : "Copy"
                            font.pixelSize: Tokens.font.size.small
                            color: root.panel.copied ? Theme.primary : Theme.onSurface
                        }
                    }

                    MouseArea {
                        id: copyBtnArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.panel.copyAnswer()
                    }
                }

                // Replace (Translate & Fix only)
                Rectangle {
                    visible: root.panel.canReplace
                    implicitWidth: replaceRow.implicitWidth + 16
                    implicitHeight: 28
                    radius: 14
                    color: replaceArea.containsMouse ? Theme.alpha(Theme.primary, 0.9) : Theme.primary

                    RowLayout {
                        id: replaceRow
                        anchors.centerIn: parent
                        spacing: 4
                        MaterialIcon {
                            icon: "content_paste_go"
                            size: 14
                            color: Theme.onPrimary
                        }
                        StyledText {
                            text: "Replace"
                            font.pixelSize: Tokens.font.size.small
                            font.weight: Tokens.font.weight.medium
                            color: Theme.onPrimary
                        }
                    }

                    MouseArea {
                        id: replaceArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.panel.replaceSelection()
                    }
                }

                // Open in chat
                Rectangle {
                    visible: !root.panel.busy && root.panel.answer.length > 0
                    implicitWidth: chatBtnRow.implicitWidth + 16
                    implicitHeight: 28
                    radius: 14
                    color: chatBtnArea.containsMouse ? Theme.alpha(Theme.primary, 0.22) : Theme.alpha(Theme.primary, 0.12)

                    RowLayout {
                        id: chatBtnRow
                        anchors.centerIn: parent
                        spacing: 4
                        MaterialIcon {
                            icon: "open_in_new"
                            size: 14
                            color: Theme.primary
                        }
                        StyledText {
                            text: "Open in chat"
                            font.pixelSize: Tokens.font.size.small
                            font.weight: Tokens.font.weight.medium
                            color: Theme.primary
                        }
                    }

                    MouseArea {
                        id: chatBtnArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.panel.openInChat()
                    }
                }
            }
        }
    }
}
