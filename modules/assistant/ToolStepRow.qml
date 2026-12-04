pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC
import Quickshell.Widgets
import qs.config
import qs.theme
import qs.services
import qs.components

// Compact row for agent tool steps (`role: "tool"` in Assistant.messages).
// States: "pending" | "confirm" | "running" | "done" | "error" | "denied".
Rectangle {
    id: root

    required property string stepId
    required property string title
    required property string detail
    required property string stepState
    required property string output
    property var images: []
    property string toolName: ""

    signal imageClicked(string path)

    property bool detailExpanded: false
    property bool outputExpanded: false
    property bool markedAlwaysAllowed: false

    readonly property bool isSpinning: stepState === "pending" || stepState === "running"
    readonly property bool isConfirm: stepState === "confirm"
    readonly property bool hasOutput: (stepState === "done" || stepState === "error") && output.trim().length > 0
    readonly property var stepRecord: {
        if (!stepId)
            return null;
        return Assistant.messages.find(x => x && x.role === "tool" && String(x.id || "") === stepId) || null;
    }
    readonly property string resolvedToolName: {
        if (toolName)
            return toolName;
        if (stepRecord && stepRecord.tool)
            return String(stepRecord.tool);
        return Assistant.toolNameForTitle(title);
    }
    readonly property bool allowAlwaysChoice: Assistant.canAlwaysAllow(resolvedToolName)
    readonly property bool showAlwaysAllowedNote: markedAlwaysAllowed || Boolean(stepRecord && stepRecord.alwaysAllowed)
    readonly property var effectiveImages: {
        if (images && images.length > 0)
            return images;
        return (stepRecord && stepRecord.images && stepRecord.images.length > 0) ? stepRecord.images : [];
    }

    readonly property bool isDiff: {
        if (!detail)
            return false;
        const lines = detail.split("\n");
        let hasHunk = false;
        let hasPlus = false;
        let hasMinus = false;
        for (let i = 0; i < lines.length; i++) {
            const l = lines[i];
            if (l.startsWith("@@"))
                hasHunk = true;
            else if (l.startsWith("+") && !l.startsWith("+++"))
                hasPlus = true;
            else if (l.startsWith("-") && !l.startsWith("---"))
                hasMinus = true;
        }
        return hasHunk || (hasPlus && hasMinus);
    }
    readonly property var diffLines: isDiff ? detail.split("\n") : []
    readonly property int diffPreviewLimit: isConfirm ? 12 : 6
    readonly property var visibleDiffLines: isDiff
        ? diffLines.slice(0, detailExpanded ? 200 : diffPreviewLimit)
        : []
    readonly property bool diffTruncated: isDiff && diffLines.length > diffPreviewLimit

    function openImage(path: string): void {
        if (!path)
            return;
        root.imageClicked(path);
        // Reuse ChatView's built-in lightbox when hosted inside ChatView.
        const prop = "previewImagePath";
        let p = root.parent;
        while (p) {
            if (typeof p[prop] === "string") {
                p[prop] = path;
                return;
            }
            p = p.parent;
        }
        // Fallback self-contained popup lightbox.
        previewPopup.imagePath = path;
        previewPopup.open();
    }

    implicitHeight: mainCol.implicitHeight + (isConfirm ? 22 : 16)
    radius: Tokens.rounding.md
    color: isConfirm
        ? Theme.alpha(Theme.primaryContainer, Theme.isDark ? 0.36 : 0.55)
        : stepState === "error"
            ? Theme.alpha(Theme.errorContainer, Theme.isDark ? 0.24 : 0.4)
            : Theme.alpha(Theme.surfaceContainerLow, 0.9)
    border.width: 1
    border.color: isConfirm
        ? Theme.primary
        : stepState === "error"
            ? Theme.alpha(Theme.error, 0.4)
            : Theme.alpha(Theme.outlineVariant, 0.4)

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: root.isConfirm ? 11 : 8
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Item {
                implicitWidth: 18
                implicitHeight: 18
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: 1

                MaterialIcon {
                    id: stateIcon
                    anchors.centerIn: parent
                    icon: root.isSpinning ? "progress_activity"
                        : root.isConfirm ? "shield"
                        : root.stepState === "done" ? "check_circle"
                        : root.stepState === "error" ? "warning"
                        : "block"
                    size: 16
                    color: root.isSpinning || root.isConfirm ? Theme.primary
                        : root.stepState === "done" ? Theme.success
                        : root.stepState === "error" ? Theme.error
                        : Theme.onSurfaceVariant

                    NumberAnimation on rotation {
                        from: 0
                        to: 360
                        duration: 950
                        loops: Animation.Infinite
                        running: root.isSpinning && Config.appearance.animationScale > 0
                    }
                    onVisibleChanged: if (!root.isSpinning) rotation = 0
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    StyledText {
                        Layout.fillWidth: true
                        text: root.title || "Action"
                        font.pixelSize: Tokens.font.size.small
                        font.weight: Tokens.font.weight.medium
                        color: Theme.onSurface
                        elide: Text.ElideRight
                    }

                    // Show/hide output toggle for done/error steps
                    Rectangle {
                        visible: root.hasOutput
                        implicitWidth: outToggleRow.implicitWidth + 12
                        implicitHeight: 20
                        radius: 10
                        color: outToggleArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.1) : "transparent"

                        RowLayout {
                            id: outToggleRow
                            anchors.centerIn: parent
                            spacing: 3

                            StyledText {
                                text: root.outputExpanded ? "Hide output" : "Show output"
                                font.pixelSize: Tokens.font.size.tiny + 1
                                color: Theme.primary
                            }

                            MaterialIcon {
                                icon: root.outputExpanded ? "expand_less" : "expand_more"
                                size: 14
                                color: Theme.primary
                            }
                        }

                        MouseArea {
                            id: outToggleArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.outputExpanded = !root.outputExpanded
                        }
                    }
                }

                // Detail in mono font (wrapped, max ~4 lines unless expanded)
                Text {
                    id: detailText
                    visible: !root.isDiff && root.detail.length > 0
                    Layout.fillWidth: true
                    text: root.detail
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: root.detailExpanded ? 200 : 4
                    elide: Text.ElideRight
                    font.family: Tokens.font.family.mono
                    font.pixelSize: Tokens.font.size.tiny + 1
                    color: Theme.onSurfaceVariant
                }

                // Colour-coded unified diff view (mono font, clamped/expandable)
                Rectangle {
                    id: diffBox
                    visible: root.isDiff
                    Layout.fillWidth: true
                    implicitHeight: diffCol.implicitHeight + 10
                    radius: Tokens.rounding.sm
                    color: Theme.surfaceContainerLowest
                    border.width: 1
                    border.color: Theme.alpha(Theme.outlineVariant, 0.45)
                    clip: true

                    Column {
                        id: diffCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.topMargin: 5
                        spacing: 1

                        Repeater {
                            model: root.visibleDiffLines

                            Rectangle {
                                id: diffLineRow
                                required property string modelData
                                required property int index

                                readonly property bool isAdded: modelData.startsWith("+") && !modelData.startsWith("+++")
                                readonly property bool isRemoved: modelData.startsWith("-") && !modelData.startsWith("---")
                                readonly property bool isHunk: modelData.startsWith("@@")
                                readonly property bool isHeader: modelData.startsWith("---") || modelData.startsWith("+++")
                                readonly property bool isPathLine: index === 0 && !isAdded && !isRemoved && !isHunk && !isHeader

                                width: diffCol.width
                                height: diffLineText.implicitHeight + 2
                                color: isAdded
                                    ? Theme.alpha(Theme.success, Theme.isDark ? 0.16 : 0.13)
                                    : isRemoved
                                        ? Theme.alpha(Theme.error, Theme.isDark ? 0.18 : 0.13)
                                        : isHunk
                                            ? Theme.alpha(Theme.primary, Theme.isDark ? 0.12 : 0.09)
                                            : "transparent"

                                Text {
                                    id: diffLineText
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: diffLineRow.modelData
                                    textFormat: Text.PlainText
                                    wrapMode: Text.Wrap
                                    horizontalAlignment: Text.AlignLeft
                                    font.family: Tokens.font.family.mono
                                    font.pixelSize: Tokens.font.size.tiny + 1
                                    color: diffLineRow.isAdded
                                        ? Theme.success
                                        : diffLineRow.isRemoved
                                            ? Theme.error
                                            : diffLineRow.isHunk
                                                ? Theme.primary
                                                : diffLineRow.isPathLine
                                                    ? Theme.onSurface
                                                    : Theme.onSurfaceVariant
                                }
                            }
                        }
                    }
                }

                // Expand/collapse long detail or diff
                StyledText {
                    visible: root.isDiff
                        ? (root.diffTruncated || root.detailExpanded)
                        : (root.detail.length > 0 && (detailText.truncated || root.detailExpanded))
                    text: root.detailExpanded
                        ? "Show less"
                        : root.isDiff
                            ? ("Show full diff (" + (root.diffLines.length - root.diffPreviewLimit) + " more lines)")
                            : "Show more"
                    font.pixelSize: Tokens.font.size.tiny + 1
                    color: Theme.primary

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.detailExpanded = !root.detailExpanded
                    }
                }

                // Thumbnails for pictures returned by a tool (e.g. look_at_screen)
                Flow {
                    visible: root.effectiveImages.length > 0
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: 6

                    Repeater {
                        model: root.effectiveImages

                        ClippingRectangle {
                            id: stepImgTile
                            required property string modelData
                            width: 96
                            height: 64
                            radius: Tokens.rounding.sm
                            color: Theme.alpha(Theme.surface, 0.4)
                            border.width: 1
                            border.color: Theme.alpha(Theme.outlineVariant, 0.5)

                            Image {
                                anchors.fill: parent
                                source: stepImgTile.modelData.startsWith("file://")
                                    ? stepImgTile.modelData
                                    : "file://" + stepImgTile.modelData
                                fillMode: Image.PreserveAspectCrop
                                sourceSize.width: 240
                                sourceSize.height: 160
                                asynchronous: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.openImage(stepImgTile.modelData)
                            }
                        }
                    }
                }
            }
        }

        // Confirmation prompt + click-only Allow / Don't allow buttons
        // (Keyboard Enter intentionally never triggers approval.)
        ColumnLayout {
            visible: root.isConfirm
            Layout.fillWidth: true
            Layout.leftMargin: 26
            spacing: 8

            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                elide: Text.ElideNone
                text: "Allow the assistant to make this change on your computer?"
                font.pixelSize: Tokens.font.size.small - 1
                color: Theme.onSurface
            }

            Flow {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    implicitWidth: allowLabel.implicitWidth + 24
                    implicitHeight: 30
                    radius: 15
                    color: allowArea.containsMouse
                        ? Theme.layer(Theme.primary, Theme.onPrimary, 0.14)
                        : Theme.primary

                    StyledText {
                        id: allowLabel
                        anchors.centerIn: parent
                        text: "Allow"
                        font.pixelSize: Tokens.font.size.small
                        font.weight: Tokens.font.weight.bold
                        color: Theme.onPrimary
                    }

                    MouseArea {
                        id: allowArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Assistant.approve(root.stepId)
                    }
                }

                Rectangle {
                    implicitWidth: denyLabel.implicitWidth + 24
                    implicitHeight: 30
                    radius: 15
                    color: denyArea.containsMouse
                        ? Theme.alpha(Theme.onSurface, 0.12)
                        : Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: Theme.alpha(Theme.outlineVariant, 0.6)

                    StyledText {
                        id: denyLabel
                        anchors.centerIn: parent
                        text: "Don't allow"
                        font.pixelSize: Tokens.font.size.small
                        font.weight: Tokens.font.weight.medium
                        color: Theme.onSurface
                    }

                    MouseArea {
                        id: denyArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Assistant.deny(root.stepId)
                    }
                }

                Rectangle {
                    visible: root.allowAlwaysChoice
                    implicitWidth: alwaysLabel.implicitWidth + 16
                    implicitHeight: 30
                    radius: 15
                    color: alwaysArea.containsMouse
                        ? Theme.alpha(Theme.primary, 0.14)
                        : "transparent"

                    StyledText {
                        id: alwaysLabel
                        anchors.centerIn: parent
                        text: "Always allow"
                        font.pixelSize: Tokens.font.size.tiny + 1
                        font.weight: Tokens.font.weight.medium
                        color: Theme.primary
                    }

                    MouseArea {
                        id: alwaysArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.markedAlwaysAllowed = true;
                            Assistant.approveAlways(root.stepId, root.resolvedToolName || root.title);
                        }
                    }
                }
            }
        }

        // Confirmation note after choosing "Always allow"
        RowLayout {
            visible: root.showAlwaysAllowedNote
            Layout.fillWidth: true
            Layout.leftMargin: 26
            spacing: 5

            MaterialIcon {
                icon: "verified_user"
                size: 13
                color: Theme.primary
            }

            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                elide: Text.ElideNone
                text: "Won't ask again — change it in Settings"
                font.pixelSize: Tokens.font.size.tiny + 1
                color: Theme.onSurfaceVariant
            }
        }

        // Expandable output viewer in mono font
        Rectangle {
            visible: root.hasOutput && root.outputExpanded
            Layout.fillWidth: true
            Layout.leftMargin: 26
            implicitHeight: Math.min(180, outEdit.contentHeight + 16)
            radius: Tokens.rounding.sm
            color: Theme.surfaceContainerLowest
            border.width: 1
            border.color: Theme.alpha(Theme.outlineVariant, 0.45)
            clip: true

            Flickable {
                id: outFlick
                anchors.fill: parent
                anchors.margins: 8
                contentWidth: width
                contentHeight: outEdit.contentHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                TextEdit {
                    id: outEdit
                    width: outFlick.width
                    readOnly: true
                    selectByMouse: true
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    horizontalAlignment: TextEdit.AlignLeft
                    text: root.output
                    font.family: Tokens.font.family.mono
                    font.pixelSize: Tokens.font.size.tiny + 1
                    color: Theme.onSurface
                    selectionColor: Theme.alpha(Theme.primary, 0.35)
                    selectedTextColor: Theme.onSurface
                }
            }
        }
    }

    // Fallback lightbox popup when ToolStepRow is not hosted inside ChatView.
    QQC.Popup {
        id: previewPopup
        property string imagePath: ""

        parent: QQC.Overlay.overlay
        anchors.centerIn: parent
        width: parent ? parent.width : 640
        height: parent ? parent.height : 480
        modal: true
        focus: true
        padding: 0
        closePolicy: QQC.Popup.CloseOnEscape | QQC.Popup.CloseOnPressOutside

        background: Rectangle {
            color: Qt.rgba(0, 0, 0, 0.82)
        }

        contentItem: Item {
            MouseArea {
                anchors.fill: parent
                onClicked: previewPopup.close()
            }

            Image {
                anchors.fill: parent
                anchors.margins: 24
                source: previewPopup.imagePath
                    ? (previewPopup.imagePath.startsWith("file://")
                        ? previewPopup.imagePath
                        : "file://" + previewPopup.imagePath)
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
                color: popupCloseArea.containsMouse
                    ? Theme.surfaceContainerHighest
                    : Theme.alpha(Theme.surfaceContainerHigh, 0.9)

                MaterialIcon {
                    anchors.centerIn: parent
                    icon: "close"
                    size: 18
                    color: Theme.onSurface
                }

                MouseArea {
                    id: popupCloseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: previewPopup.close()
                }
            }
        }
    }
}
