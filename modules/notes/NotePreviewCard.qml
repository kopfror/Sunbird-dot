pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.theme
import qs.components
import "graphLayout.js" as GL

// Side card showing the selected note's Markdown text, tags, outgoing links,
// and backlinks, with one-click jump to any linked note or xdg-open.
Rectangle {
    id: card

    property var noteData: null
    property bool loading: false

    signal closeRequested()
    signal openExternalRequested(string filePath)
    signal jumpToNote(string noteId)

    readonly property bool isGhost: Boolean(noteData && noteData.ghost)
    readonly property string noteTitle: noteData ? String(noteData.title || noteData.id || "") : ""
    readonly property string noteFolder: noteData ? String(noteData.folder || "") : ""
    readonly property string notePath: noteData ? String(noteData.path || "") : ""
    readonly property var noteTags: (noteData && Array.isArray(noteData.tags)) ? noteData.tags : []
    readonly property var noteLinks: (noteData && Array.isArray(noteData.links)) ? noteData.links : []
    readonly property var noteBacklinks: (noteData && Array.isArray(noteData.backlinks)) ? noteData.backlinks : []
    readonly property bool titleRtl: GL.isRtl(noteTitle)

    readonly property string renderedHtml: {
        if (!noteData || isGhost || !noteData.content)
            return "";
        return GL.renderMarkdownHtml(noteData.content, {
            bodySize: Tokens.font.size.small + 1,
            codeFont: Tokens.font.family.mono,
            codeBg: Theme.surfaceContainerHighest.toString(),
            codeFg: Theme.onSurface.toString(),
            linkColor: Theme.primary.toString(),
            tagColor: Theme.tertiary.toString(),
            quoteColor: Theme.onSurfaceVariant.toString()
        });
    }

    color: Theme.surfaceContainerLow
    border.width: 1
    border.color: Theme.alpha(Theme.outlineVariant, 0.45)
    radius: Tokens.rounding.lg
    clip: true

    // Swallow pointer events so clicks inside the card never pan the graph.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onWheel: wheel => { wheel.accepted = false; }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.lg
        spacing: Tokens.spacing.md

        // ---- Header ---------------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.sm

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                StyledText {
                    Layout.fillWidth: true
                    text: card.noteTitle
                    font.pixelSize: Tokens.font.size.large
                    font.weight: Tokens.font.weight.bold
                    color: card.isGhost ? Theme.onSurfaceVariant : Theme.onSurface
                    horizontalAlignment: card.titleRtl ? Text.AlignRight : Text.AlignLeft
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    maximumLineCount: 2
                }

                StyledText {
                    visible: card.noteFolder.length > 0 || card.isGhost
                    Layout.fillWidth: true
                    text: card.isGhost ? "Unresolved note (not created yet)" : card.noteFolder
                    font.pixelSize: Tokens.font.size.tiny + 1
                    color: Theme.onSurfaceVariant
                }
            }

            // Open in default .md app (xdg-open / Obsidian)
            Rectangle {
                visible: !card.isGhost && card.notePath.length > 0
                implicitWidth: 32
                implicitHeight: 32
                radius: Tokens.rounding.sm
                color: openMouse.containsMouse ? Theme.alpha(Theme.primary, 0.16) : Theme.surfaceContainerHigh

                MaterialIcon {
                    anchors.centerIn: parent
                    icon: "open_in_new"
                    size: 17
                    color: openMouse.containsMouse ? Theme.primary : Theme.onSurfaceVariant
                }

                MouseArea {
                    id: openMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.openExternalRequested(card.notePath)
                }
            }

            // Close side card
            Rectangle {
                implicitWidth: 32
                implicitHeight: 32
                radius: Tokens.rounding.sm
                color: closeMouse.containsMouse ? Theme.alpha(Theme.onSurface, 0.1) : Theme.surfaceContainerHigh

                MaterialIcon {
                    anchors.centerIn: parent
                    icon: "close"
                    size: 17
                    color: Theme.onSurfaceVariant
                }

                MouseArea {
                    id: closeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.closeRequested()
                }
            }
        }

        // ---- Tags -----------------------------------------------------------
        Flow {
            visible: card.noteTags.length > 0
            Layout.fillWidth: true
            layoutDirection: card.titleRtl ? Qt.RightToLeft : Qt.LeftToRight
            spacing: Tokens.spacing.sm

            Repeater {
                model: card.noteTags
                delegate: Rectangle {
                    required property string modelData
                    implicitHeight: 22
                    implicitWidth: tagLabel.implicitWidth + 14
                    radius: Tokens.rounding.full
                    color: Theme.alpha(Theme.tertiaryContainer, 0.7)

                    StyledText {
                        id: tagLabel
                        anchors.centerIn: parent
                        text: "#" + modelData
                        font.pixelSize: Tokens.font.size.tiny + 1
                        color: Theme.onTertiaryContainer
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Theme.alpha(Theme.outlineVariant, 0.4)
        }

        // ---- Scrollable body + links ----------------------------------------
        Flickable {
            id: bodyFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: bodyCol.implicitHeight + Tokens.padding.md
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: bodyCol
                width: bodyFlick.width
                spacing: Tokens.spacing.lg

                StyledText {
                    visible: card.loading
                    Layout.fillWidth: true
                    text: "Loading note…"
                    color: Theme.onSurfaceVariant
                    font.pixelSize: Tokens.font.size.small
                }

                // Markdown content
                Text {
                    visible: !card.loading && !card.isGhost && card.renderedHtml.length > 0
                    Layout.fillWidth: true
                    text: card.renderedHtml
                    textFormat: Text.RichText
                    wrapMode: Text.Wrap
                    color: Theme.onSurface
                    font.family: Tokens.font.family.sans
                    font.pixelSize: Tokens.font.size.small + 1
                    linkColor: Theme.primary
                    renderType: Text.NativeRendering
                    onLinkActivated: link => {
                        if (link.startsWith("note:"))
                            card.jumpToNote(decodeURIComponent(link.slice(5)));
                        else
                            Quickshell.execDetached(["xdg-open", link]);
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.NoButton
                        cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor
                    }
                }

                StyledText {
                    visible: !card.loading && !card.isGhost && card.renderedHtml.length === 0
                    Layout.fillWidth: true
                    text: "(Empty note)"
                    color: Theme.onSurfaceVariant
                    font.italic: true
                    font.pixelSize: Tokens.font.size.small
                }

                StyledText {
                    visible: !card.loading && card.isGhost
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: "This note is referenced by wikilinks below, but no .md file exists for it yet. Ask the assistant to create it."
                    color: Theme.onSurfaceVariant
                    font.pixelSize: Tokens.font.size.small
                }

                // Outgoing links
                ColumnLayout {
                    visible: !card.loading && card.noteLinks.length > 0
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.sm

                    StyledText {
                        text: "Links (" + card.noteLinks.length + ")"
                        font.pixelSize: Tokens.font.size.tiny + 1
                        font.weight: Tokens.font.weight.bold
                        color: Theme.onSurfaceVariant
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.sm

                        Repeater {
                            model: card.noteLinks
                            delegate: Rectangle {
                                required property string modelData
                                implicitHeight: 26
                                implicitWidth: Math.min(bodyCol.width, linkTxt.implicitWidth + 18)
                                radius: Tokens.rounding.sm
                                color: linkMa.containsMouse
                                    ? Theme.alpha(Theme.primary, 0.22)
                                    : Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: Theme.alpha(Theme.primary, linkMa.containsMouse ? 0.6 : 0.25)

                                StyledText {
                                    id: linkTxt
                                    anchors.centerIn: parent
                                    width: Math.min(implicitWidth, parent.width - 14)
                                    text: modelData
                                    font.pixelSize: Tokens.font.size.small
                                    color: Theme.primary
                                }

                                MouseArea {
                                    id: linkMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: card.jumpToNote(modelData)
                                }
                            }
                        }
                    }
                }

                // Backlinks
                ColumnLayout {
                    visible: !card.loading && card.noteBacklinks.length > 0
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.sm

                    StyledText {
                        text: "Backlinks (" + card.noteBacklinks.length + ")"
                        font.pixelSize: Tokens.font.size.tiny + 1
                        font.weight: Tokens.font.weight.bold
                        color: Theme.onSurfaceVariant
                    }

                    Flow {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.sm

                        Repeater {
                            model: card.noteBacklinks
                            delegate: Rectangle {
                                required property string modelData
                                implicitHeight: 26
                                implicitWidth: Math.min(bodyCol.width, backTxt.implicitWidth + 18)
                                radius: Tokens.rounding.sm
                                color: backMa.containsMouse
                                    ? Theme.alpha(Theme.secondary, 0.22)
                                    : Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: Theme.alpha(Theme.secondary, backMa.containsMouse ? 0.6 : 0.25)

                                StyledText {
                                    id: backTxt
                                    anchors.centerIn: parent
                                    width: Math.min(implicitWidth, parent.width - 14)
                                    text: modelData
                                    font.pixelSize: Tokens.font.size.small
                                    color: Theme.secondary
                                }

                                MouseArea {
                                    id: backMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: card.jumpToNote(modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
