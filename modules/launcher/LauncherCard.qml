import QtQuick
import qs.config
import qs.theme
import qs.services
import qs.components

// The launcher card: search row, hairline, then either the resting view
// (greeting + most-used apps) or the filtered result list. Height follows the
// content; the card scales/fades in from its top edge.
Item {
    id: root

    required property var launcher
    property bool shown: false
    // Space the window can give the card; rows are dropped to stay inside it.
    property real maxHeight: 10000

    // ---- metrics ------------------------------------------------------------
    readonly property int cardWidth: Config.launcher.cardWidth > 0 ? Config.launcher.cardWidth : 560
    readonly property int padOuter: 16
    readonly property int padRow: 10
    readonly property int searchHeight: 46
    readonly property int rowHeight: 44
    readonly property int rowGap: 2
    readonly property int sectionHeight: 20
    readonly property int bodyGap: Tokens.spacing.md

    readonly property bool resting: launcher.resting
    readonly property int count: launcher.results.length
    readonly property bool askMode: launcher.askMode
    readonly property bool showAskRow: launcher.showAskRow

    // Fixed chrome above the body: padding, search row, hairline, gap.
    readonly property real chromeH: padOuter - 8 + searchHeight + 6 + 1 + bodyGap + padOuter
    readonly property real restHeaderH: greeting.height + bodyGap + sectionHeight
    readonly property real rowPitch: rowHeight + rowGap
    // Rows that fit on screen, computed for the (taller) resting layout so a
    // search never makes the card taller than at rest.
    readonly property int fitRows: Math.max(1, Math.floor((maxHeight - chromeH - restHeaderH) / rowPitch))
    readonly property int shownRows: Math.min(count, launcher.visibleRows, fitRows)
    readonly property real listH: shownRows * rowPitch
    readonly property real emptyH: askMode
        ? rowPitch
        : (showAskRow ? (emptyText.height + Tokens.spacing.xs + rowPitch) : emptyText.height)
    readonly property real bodyH: (resting ? restHeaderH : 0) + (count > 0 ? listH : emptyH)
    // Height at rest; the window anchors the card top off this so the search
    // row does not move while typing.
    readonly property real restingHeight: chromeH + restHeaderH + Math.min(Apps.count, launcher.visibleRows, fitRows) * rowPitch

    implicitWidth: cardWidth
    implicitHeight: chromeH + bodyH
    width: implicitWidth
    height: implicitHeight

    Behavior on implicitHeight {
        Anim {
            easing.bezierCurve: Tokens.anim.curve.emphasizedDecel
        }
    }

    // Open/close: grow from the top edge (where the search row is) and fade.
    transformOrigin: Item.Top
    opacity: shown ? 1 : 0
    scale: shown ? 1 : 0.92
    Behavior on opacity {
        Anim {
            easing.bezierCurve: Tokens.anim.curve.standardDecel
        }
    }
    Behavior on scale {
        Anim {
            easing.bezierCurve: Tokens.anim.curve.emphasizedDecel
        }
    }

    onShownChanged: if (shown)
        field.forceActiveFocus()

    // Card surface. Kept translucent (alpha above the compositor's
    // ignore_alpha threshold) so Hyprland's blur frosts it.
    Rectangle {
        anchors.fill: parent
        radius: Tokens.rounding.lg
        color: Theme.alpha(Theme.surfaceContainer, 0.86)
        border.width: 1
        border.color: Theme.alpha(Theme.outlineVariant, 0.55)
        clip: true

        // Faint top sheen.
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 1
            anchors.leftMargin: Tokens.rounding.lg
            anchors.rightMargin: Tokens.rounding.lg
            height: 1
            color: Theme.alpha(Theme.onSurface, 0.08)
        }
    }

    // Swallow clicks on empty card space so they do not reach the scrim.
    MouseArea {
        anchors.fill: parent
    }

    // ---- search row ---------------------------------------------------------
    Item {
        id: searchRow
        anchors.top: parent.top
        anchors.topMargin: root.padOuter - 8
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.searchHeight

        MaterialIcon {
            id: glyph
            anchors.left: parent.left
            anchors.leftMargin: root.padOuter
            anchors.verticalCenter: parent.verticalCenter
            icon: "search"
            size: 20
            weight: 500
            color: Theme.primary
        }

        TextInput {
            id: field
            anchors.left: glyph.right
            anchors.leftMargin: Tokens.spacing.lg
            anchors.right: counter.left
            anchors.rightMargin: Tokens.spacing.lg
            anchors.verticalCenter: parent.verticalCenter
            focus: true
            clip: true
            color: Theme.onSurface
            selectionColor: Theme.alpha(Theme.primary, 0.4)
            selectedTextColor: Theme.onSurface
            font.family: Tokens.font.family.sans
            font.pixelSize: Tokens.font.size.body
            renderType: Text.NativeRendering
            selectByMouse: true
            horizontalAlignment: (root.launcher.assistantEnabled && root.launcher.queryRtl && field.text.length > 0)
                ? TextInput.AlignRight
                : TextInput.AlignLeft

            text: root.launcher.query
            onTextEdited: root.launcher.query = text

            Keys.onPressed: event => {
                const l = root.launcher;
                switch (event.key) {
                case Qt.Key_Down:
                case Qt.Key_Tab:
                    l.move(1);
                    break;
                case Qt.Key_Up:
                case Qt.Key_Backtab:
                    l.move(-1);
                    break;
                case Qt.Key_Return:
                case Qt.Key_Enter:
                    l.activate(l.selectedIndex);
                    break;
                case Qt.Key_Escape:
                    l.hide();
                    break;
                default:
                    return;
                }
                event.accepted = true;
            }

            StyledText {
                anchors.fill: parent
                visible: field.text.length === 0
                text: "Search apps"
                color: Theme.alpha(Theme.onSurfaceVariant, 0.7)
                font.pixelSize: Tokens.font.size.body
            }
        }

        StyledText {
            id: counter
            anchors.right: parent.right
            anchors.rightMargin: root.padOuter
            anchors.verticalCenter: parent.verticalCenter
            text: (root.resting || root.askMode) ? "" : `${root.count} / ${Apps.count}`
            color: Theme.alpha(Theme.onSurfaceVariant, 0.7)
            font.pixelSize: Tokens.font.size.tiny
            font.features: ({
                    "tnum": 1
                })
        }
    }

    Rectangle {
        id: divider
        anchors.top: searchRow.bottom
        anchors.topMargin: 6
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: root.padOuter
        anchors.rightMargin: root.padOuter
        height: 1
        color: Theme.alpha(Theme.outlineVariant, 0.6)
    }

    // ---- body ---------------------------------------------------------------
    RestHeader {
        id: greeting
        visible: root.resting
        anchors.top: divider.bottom
        anchors.topMargin: root.bodyGap
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: root.padOuter
        anchors.rightMargin: root.padOuter
    }

    // Section label over the list: "Most used" at rest, "Apps" while searching.
    Item {
        id: sectionHeader
        anchors.top: root.resting ? greeting.bottom : divider.bottom
        anchors.topMargin: root.resting ? root.bodyGap : 0
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: root.padOuter
        anchors.rightMargin: root.padOuter
        height: root.resting ? root.sectionHeight : 0
        visible: root.resting

        StyledText {
            id: sectionLabel
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: Config.launcher.sortByUsage ? "MOST USED" : "ALL APPS"
            color: Theme.alpha(Theme.onSurfaceVariant, 0.75)
            font.pixelSize: Tokens.font.size.tiny
            font.letterSpacing: 1
        }
        Rectangle {
            anchors.left: sectionLabel.right
            anchors.leftMargin: Tokens.spacing.lg
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 1
            color: Theme.alpha(Theme.outlineVariant, 0.45)
        }
    }

    ListView {
        id: list
        anchors.top: sectionHeader.bottom
        anchors.topMargin: root.resting ? 0 : root.bodyGap
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: root.padOuter - root.padRow
        anchors.rightMargin: root.padOuter - root.padRow
        height: root.listH
        visible: root.count > 0
        clip: true
        spacing: root.rowGap
        boundsBehavior: Flickable.StopAtBounds
        // Selection is driven by the launcher; keep it in view without
        // animated scrolling fighting fast key repeat.
        highlightFollowsCurrentItem: false
        currentIndex: root.launcher.selectedIndex
        onCurrentIndexChanged: if (currentIndex >= 0)
            positionViewAtIndex(currentIndex, ListView.Contain)
        onCountChanged: positionViewAtBeginning()

        model: root.launcher.results

        delegate: AppRow {
            required property var modelData
            required property int index

            width: list.width
            height: root.rowHeight
            app: modelData
            query: root.launcher.query
            selected: index === root.launcher.selectedIndex
            padRow: root.padRow
            onClicked: root.launcher.activate(index)
        }
    }

    StyledText {
        id: emptyText
        visible: root.count === 0 && !root.askMode
        anchors.top: sectionHeader.bottom
        anchors.topMargin: root.bodyGap
        anchors.horizontalCenter: parent.horizontalCenter
        height: 40
        text: "No matching apps"
        color: Theme.alpha(Theme.onSurfaceVariant, 0.75)
        font.pixelSize: Tokens.font.size.small
    }

    AskRow {
        id: askRow
        visible: root.showAskRow
        anchors.top: root.askMode ? sectionHeader.bottom : emptyText.bottom
        anchors.topMargin: root.askMode ? root.bodyGap : Tokens.spacing.xs
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: root.padOuter - root.padRow
        anchors.rightMargin: root.padOuter - root.padRow
        height: root.rowHeight
        question: root.launcher.askQuestion
        rtl: root.launcher.queryRtl
        selected: true
        padRow: root.padRow
        onClicked: root.launcher.askBlueLine()
    }
}
