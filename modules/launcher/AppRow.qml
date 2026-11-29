import QtQuick
import Quickshell
import qs.theme
import qs.components

// One result row: icon, name (matched characters in the accent colour),
// a dim subtitle, and a "Launch" hint on the selected row.
Item {
    id: root

    property var app: null
    property string query: ""
    property bool selected: false
    property int padRow: 10

    signal clicked()

    readonly property string subtitle: app ? (app.genericName || app.comment || "") : ""

    Rectangle {
        anchors.fill: parent
        radius: 9
        visible: root.selected || area.containsMouse
        color: root.selected ? Theme.alpha(Theme.primary, 0.14) : Theme.alpha(Theme.onSurface, 0.05)
        border.width: root.selected ? 1 : 0
        border.color: Theme.alpha(Theme.primary, 0.32)
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    Image {
        id: icon
        anchors.left: parent.left
        anchors.leftMargin: root.padRow
        anchors.verticalCenter: parent.verticalCenter
        width: 24
        height: 24
        sourceSize.width: 48
        sourceSize.height: 48
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        smooth: true
        source: root.app ? Quickshell.iconPath(root.app.icon, "application-x-executable") : ""
    }

    Column {
        anchors.left: icon.right
        anchors.leftMargin: 12
        anchors.right: hint.visible ? hint.left : parent.right
        anchors.rightMargin: root.padRow
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1

        StyledText {
            width: parent.width
            textFormat: Text.StyledText
            text: root.app ? root.markup(root.app.name, root.query) : ""
            color: root.selected ? Theme.onSurface : Theme.alpha(Theme.onSurface, 0.88)
            font.weight: root.selected ? Tokens.font.weight.medium : Tokens.font.weight.regular
        }
        StyledText {
            width: parent.width
            visible: root.subtitle.length > 0
            text: root.subtitle
            color: Theme.alpha(Theme.onSurfaceVariant, root.selected ? 0.9 : 0.7)
            font.pixelSize: Tokens.font.size.small - 1
        }
    }

    StyledText {
        id: hint
        anchors.right: parent.right
        anchors.rightMargin: root.padRow + 2
        anchors.verticalCenter: parent.verticalCenter
        visible: root.selected
        text: "Launch"
        color: Theme.primary
        font.pixelSize: Tokens.font.size.small - 1
    }

    // Name as StyledText markup with the query's characters tinted: a
    // contiguous match if there is one, otherwise the subsequence the
    // fuzzy search matched.
    function markup(name: string, q: string): string {
        const query = q.trim().toLowerCase();
        if (query.length === 0)
            return esc(name);
        const lower = name.toLowerCase();
        const hit = new Array(name.length).fill(false);
        const at = lower.indexOf(query);
        if (at >= 0) {
            for (let i = at; i < at + query.length; i++)
                hit[i] = true;
        } else {
            let from = 0;
            for (const ch of query) {
                const i = lower.indexOf(ch, from);
                if (i < 0)
                    return esc(name); // matched on keywords/comment, not the name
                hit[i] = true;
                from = i + 1;
            }
        }
        const accent = Theme.primary.toString();
        let out = "";
        let run = "";
        let runHit = false;
        const flush = () => {
            if (run.length)
                out += runHit ? `<font color="${accent}">${esc(run)}</font>` : esc(run);
            run = "";
        };
        for (let i = 0; i < name.length; i++) {
            if (hit[i] !== runHit) {
                flush();
                runHit = hit[i];
            }
            run += name[i];
        }
        flush();
        return out;
    }

    function esc(s: string): string {
        return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }
}
