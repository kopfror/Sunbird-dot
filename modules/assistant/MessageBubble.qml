pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.config
import qs.theme
import qs.services
import qs.components
import "markdown.js" as Md

Item {
    id: root

    required property string role
    required property string content
    required property bool isError
    property var images: []
    property bool isStreaming: false

    signal openSettingsRequested()
    signal imageClicked(string path)

    readonly property bool isUser: role === "user"
    readonly property bool showTyping: !isUser && !isError && content === "" && isStreaming
    readonly property bool userRtl: isUser && Md.isRtl(content)
    readonly property var blocks: (!isUser && !isError && content !== "") ? Md.parseBlocks(content) : []

    property bool copied: false

    function copyText(txt: string): void {
        if (!txt)
            return;
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", txt]);
    }

    function hexColor(c: color): string {
        const ch = v => Math.max(0, Math.min(255, Math.round(v * 255))).toString(16).padStart(2, "0");
        return "#" + ch(c.r) + ch(c.g) + ch(c.b);
    }

    Timer {
        id: copiedReset
        interval: 1500
        onTriggered: root.copied = false
    }

    implicitHeight: isUser ? userBubble.implicitHeight
        : showTyping ? typingBubble.implicitHeight
        : isError ? errorBubble.implicitHeight
        : assistantBubble.implicitHeight

    // Off-screen unwrapped measurement so user bubbles shrink-wrap short lines
    // without a width <-> contentWidth binding loop.
    Text {
        id: userMeasure
        visible: false
        text: root.isUser ? root.content : ""
        textFormat: Text.PlainText
        font.family: Tokens.font.family.sans
        font.pixelSize: Tokens.font.size.body
    }

    // ── User bubble ──────────────────────────────────────────────────────────
    Rectangle {
        id: userBubble
        visible: root.isUser
        readonly property real maxW: Math.max(140, root.width * 0.84)
        readonly property int imgCount: (root.images && root.images.length) ? root.images.length : 0
        readonly property real imgsNaturalW: imgCount > 0 ? Math.min(maxW - 28, imgCount * 82 - 6) : 0
        width: Math.min(maxW, Math.max(48, Math.max(Math.ceil(userMeasure.implicitWidth), imgsNaturalW) + 28))
        implicitHeight: userCol.implicitHeight + 20
        anchors.right: parent.right
        radius: Tokens.rounding.lg
        color: Theme.primaryContainer
        border.width: 1
        border.color: Theme.alpha(Theme.primary, 0.25)

        Column {
            id: userCol
            x: 14
            y: 10
            width: parent.width - 28
            spacing: 8

            Flow {
                width: parent.width
                spacing: 6
                visible: userBubble.imgCount > 0
                layoutDirection: root.userRtl ? Qt.RightToLeft : Qt.LeftToRight

                Repeater {
                    model: root.isUser ? (root.images || []) : []

                    ClippingRectangle {
                        id: userImgTile
                        required property string modelData
                        width: 76
                        height: 76
                        radius: Tokens.rounding.sm
                        color: Theme.alpha(Theme.surface, 0.4)
                        border.width: 1
                        border.color: Theme.alpha(Theme.onPrimaryContainer, 0.2)

                        Image {
                            anchors.fill: parent
                            source: userImgTile.modelData.startsWith("file://")
                                ? userImgTile.modelData
                                : "file://" + userImgTile.modelData
                            fillMode: Image.PreserveAspectCrop
                            sourceSize.width: 160
                            sourceSize.height: 160
                            asynchronous: true
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.imageClicked(userImgTile.modelData)
                        }
                    }
                }
            }

            TextEdit {
                id: userEdit
                width: parent.width
                visible: root.content.length > 0
                readOnly: true
                selectByMouse: true
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.Wrap
                horizontalAlignment: root.userRtl ? TextEdit.AlignRight : TextEdit.AlignLeft
                text: root.isUser ? root.content : ""
                font.family: Tokens.font.family.sans
                font.pixelSize: Tokens.font.size.body
                color: Theme.onPrimaryContainer
                selectionColor: Theme.alpha(Theme.primary, 0.35)
                selectedTextColor: Theme.onPrimaryContainer
            }
        }
    }

    // ── Typing indicator (while waiting for first streamed token) ────────────
    Rectangle {
        id: typingBubble
        visible: root.showTyping
        anchors.left: parent.left
        width: 68
        implicitHeight: 38
        radius: Tokens.rounding.lg
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.alpha(Theme.outlineVariant, 0.45)

        property int phase: 0
        Timer {
            interval: 320
            repeat: true
            running: typingBubble.visible && Config.appearance.animationScale > 0
            onTriggered: typingBubble.phase = (typingBubble.phase + 1) % 3
        }

        Row {
            anchors.centerIn: parent
            spacing: 6
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    width: 7
                    height: 7
                    radius: 3.5
                    color: Theme.primary
                    opacity: Config.appearance.animationScale <= 0 ? 0.65
                        : (typingBubble.phase === index ? 1.0 : 0.32)
                    scale: Config.appearance.animationScale <= 0 ? 1.0
                        : (typingBubble.phase === index ? 1.18 : 0.92)
                    Behavior on opacity { NumberAnimation { duration: 220 } }
                    Behavior on scale { NumberAnimation { duration: 220 } }
                }
            }
        }
    }

    // ── Calm error card (message with error: true) ───────────────────────────
    Rectangle {
        id: errorBubble
        visible: !root.isUser && root.isError
        width: parent.width
        implicitHeight: errCol.implicitHeight + 24
        radius: Tokens.rounding.lg
        color: Theme.alpha(Theme.errorContainer, Theme.isDark ? 0.35 : 0.6)
        border.width: 1
        border.color: Theme.alpha(Theme.error, 0.4)

        ColumnLayout {
            id: errCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 12
            spacing: 8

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
                    horizontalAlignment: Md.isRtl(root.content) ? TextEdit.AlignRight : TextEdit.AlignLeft
                    text: root.isError ? root.content : ""
                    font.family: Tokens.font.family.sans
                    font.pixelSize: Tokens.font.size.small + 1
                    color: Theme.onSurface
                    selectionColor: Theme.alpha(Theme.error, 0.3)
                    selectedTextColor: Theme.onSurface
                }
            }

            Text {
                visible: Assistant.provider === "ollama" && !Assistant.ollamaRunning
                    && root.content.toLowerCase().indexOf("not running") < 0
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
                implicitWidth: errBtnRow.implicitWidth + 20
                implicitHeight: 28
                radius: 14
                color: errBtnArea.containsMouse ? Theme.alpha(Theme.primary, 0.24) : Theme.alpha(Theme.primary, 0.14)

                RowLayout {
                    id: errBtnRow
                    anchors.centerIn: parent
                    spacing: 6
                    MaterialIcon {
                        icon: "settings"
                        size: 15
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
                    id: errBtnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openSettingsRequested()
                }
            }
        }
    }

    // ── Assistant Markdown card ──────────────────────────────────────────────
    Rectangle {
        id: assistantBubble
        visible: !root.isUser && !root.isError && !root.showTyping
        width: parent.width
        implicitHeight: assistCol.implicitHeight + 22
        radius: Tokens.rounding.lg
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.alpha(Theme.outlineVariant, 0.45)

        ColumnLayout {
            id: assistCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 12
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            anchors.bottomMargin: 10
            spacing: 8

            Repeater {
                model: root.blocks

                Item {
                    id: blockSlot
                    required property var modelData
                    readonly property bool isCode: modelData.kind === "code"

                    Layout.fillWidth: true
                    implicitHeight: isCode
                        ? (codeLoader.item ? codeLoader.item.implicitHeight : 0)
                        : (proseLoader.item ? proseLoader.item.contentHeight : 0)

                    Loader {
                        id: proseLoader
                        active: !blockSlot.isCode
                        visible: active
                        width: parent.width

                        sourceComponent: TextEdit {
                            width: proseLoader.width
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

                    Loader {
                        id: codeLoader
                        active: blockSlot.isCode
                        visible: active
                        width: parent.width

                        sourceComponent: Rectangle {
                            id: codeCard
                            property bool snippetCopied: false

                            width: codeLoader.width
                            implicitHeight: codeHeader.height + codeEdit.contentHeight + 18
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
                                id: codeHeader
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                height: 26
                                color: Theme.alpha(Theme.onSurface, 0.05)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: 6

                                    Text {
                                        text: blockSlot.modelData.lang || "code"
                                        font.family: Tokens.font.family.mono
                                        font.pixelSize: Tokens.font.size.tiny + 1
                                        color: Theme.onSurfaceVariant
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Rectangle {
                                        implicitWidth: codeCopyRow.implicitWidth + 12
                                        implicitHeight: 20
                                        radius: 10
                                        color: codeCopyArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.1) : "transparent"

                                        RowLayout {
                                            id: codeCopyRow
                                            anchors.centerIn: parent
                                            spacing: 4

                                            MaterialIcon {
                                                icon: codeCard.snippetCopied ? "check" : "content_copy"
                                                size: 13
                                                color: codeCard.snippetCopied ? Theme.primary : Theme.onSurfaceVariant
                                            }

                                            StyledText {
                                                text: codeCard.snippetCopied ? "Copied" : "Copy"
                                                font.pixelSize: Tokens.font.size.tiny
                                                color: codeCard.snippetCopied ? Theme.primary : Theme.onSurfaceVariant
                                            }
                                        }

                                        MouseArea {
                                            id: codeCopyArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.copyText(blockSlot.modelData.code);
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
                                anchors.top: codeHeader.bottom
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                anchors.topMargin: 8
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

            // Footer row: streaming pulse + Copy message button
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                spacing: 6

                Rectangle {
                    visible: root.isStreaming
                    implicitWidth: 6
                    implicitHeight: 6
                    radius: 3
                    color: Theme.primary
                }

                StyledText {
                    visible: root.isStreaming
                    text: "Writing…"
                    font.pixelSize: Tokens.font.size.tiny + 1
                    color: Theme.onSurfaceVariant
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    visible: root.content.length > 0
                    implicitWidth: copyRow.implicitWidth + 14
                    implicitHeight: 24
                    radius: 12
                    color: copyArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.1) : "transparent"

                    RowLayout {
                        id: copyRow
                        anchors.centerIn: parent
                        spacing: 4

                        MaterialIcon {
                            icon: root.copied ? "check" : "content_copy"
                            size: 14
                            color: root.copied ? Theme.primary : Theme.onSurfaceVariant
                        }

                        StyledText {
                            text: root.copied ? "Copied" : "Copy"
                            font.pixelSize: Tokens.font.size.tiny + 1
                            color: root.copied ? Theme.primary : Theme.onSurfaceVariant
                        }
                    }

                    MouseArea {
                        id: copyArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.copyText(root.content);
                            root.copied = true;
                            copiedReset.restart();
                        }
                    }
                }
            }
        }
    }
}
