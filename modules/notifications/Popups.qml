import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Notifications
import qs.config
import qs.theme
import qs.services
import qs.components

// Notification popups on the focused screen. Settings > Notifications decides
// where (position), how many (maxVisible), how long (timeoutMs), quiet hours,
// sound and which apps are muted. Do not disturb is handled by the service.
Scope {
    id: root

    readonly property string pos: Config.notifications.position || "top-right"
    readonly property bool atTop: pos.startsWith("top")
    readonly property bool atLeft: pos.endsWith("left")

    function inQuietHours(): bool {
        const q = Config.notifications.quietHours;
        if (!q || q === "off")
            return false;
        const parts = q.split("-").map(Number);
        const h = new Date().getHours();
        return parts[0] > parts[1] ? (h >= parts[0] || h < parts[1]) : (h >= parts[0] && h < parts[1]);
    }

    // { id, n } for each popup on screen, oldest first.
    ListModel { id: shown }

    // Waiting to appear; one leaves the queue every staggerMs.
    property var pending: []
    readonly property int staggerMs: 350
    Timer {
        id: stagger
        interval: root.staggerMs
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (root.pending.length === 0) { stop(); return; }
            const id = root.pending[0];
            root.pending = root.pending.slice(1);
            if (!Notifications.byId(id)) return;   // closed while waiting
            shown.append({ nid: id });
            while (shown.count > Math.max(1, Config.notifications.maxVisible))
                shown.remove(0);
        }
    }

    function remove(id: int): void {
        root.pending = root.pending.filter(x => x !== id);
        for (let i = 0; i < shown.count; i++)
            if (shown.get(i).nid === id) { shown.remove(i); return; }
    }

    Connections {
        target: Notifications
        function onPopup(n) {
            const critical = n.urgency === NotificationUrgency.Critical;
            if (!critical && (Config.notifications.mutedApps || []).indexOf(n.appName) !== -1)
                return;
            if (!critical && root.inQuietHours())
                return;
            if (Config.notifications.sound && Config.notifications.soundVolume > 0)   // 0 % means no sound
                Quickshell.execDetached(["sh", "-c", "command -v canberra-gtk-play >/dev/null && canberra-gtk-play -i message-new-instant -V " +
                    (20 * Math.log10(Math.max(0.01, Config.notifications.soundVolume))).toFixed(1)]);
            // While the Sunbird L bar style is active, the live island announces
            // normal notifications; only show right-side popups for critical
            // urgency or notifications with action buttons.
            const sunbirdBar = (Config.bar.style || "sunbird") === "sunbird";
            const hasActions = n.actions && n.actions.some(a => a.identifier !== "default" && a.text);
            if (sunbirdBar && !critical && !hasActions)
                return;
            // Shown one after another (not all in the same moment).
            root.pending = root.pending.concat([n.id]);
            if (!stagger.running) stagger.start();
            n.closed.connect(() => root.remove(n.id));
        }
    }

    // The window exists only while popups are on screen (memory).
    LazyLoader {
        active: shown.count > 0

        PanelWindow {
            id: win
            visible: shown.count > 0
            screen: Quickshell.screens.find(s => s.name === Hypr.focusedMonitor?.name) ?? Quickshell.screens[0]
            WlrLayershell.namespace: "sunbird-notifications"
            WlrLayershell.layer: WlrLayer.Overlay
            exclusionMode: ExclusionMode.Normal
            color: "transparent"

            anchors.top: root.atTop
            anchors.bottom: !root.atTop
            anchors.left: root.atLeft
            anchors.right: !root.atLeft
            margins.top: 12
            margins.bottom: 12
            margins.left: 12
            margins.right: 12

            implicitWidth: 380
            implicitHeight: column.implicitHeight
            mask: Region { item: column }

            ColumnLayout {
                id: column
                width: parent.width
                spacing: 8

                Repeater {
                    model: shown

                    Item {
                        id: slot
                        required property int nid
                        Layout.fillWidth: true
                        implicitHeight: card.implicitHeight
                        visible: card.n !== null

                    Rectangle {
                        id: card
                        readonly property int nid: slot.nid
                        readonly property var n: Notifications.byId(nid)
                        readonly property bool critical: n && n.urgency === NotificationUrgency.Critical
                        readonly property var buttons: n ? n.actions.filter(a => a.identifier !== "default" && a.text) : []
                        // 1 → 0 while the notification is on screen (the bar at the bottom).
                        property real remaining: 1

                        width: slot.width
                        implicitHeight: content.implicitHeight + 24 + (card.critical ? 0 : 10)
                        radius: 16
                        color: Theme.alpha(Theme.surfaceContainer, 0.97)
                        border.width: 1
                        border.color: critical ? Theme.error : Theme.alpha(Theme.outlineVariant, 0.6)

                        // Slides in from the screen edge.
                        x: root.atLeft ? -24 : 24
                        opacity: 0
                        Component.onCompleted: { x = 0; opacity = 1 }
                        Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                        Behavior on opacity { NumberAnimation { duration: 180 } }

                        function close(): void {
                            const id = card.nid;
                            if (card.n) card.n.dismiss();
                            // The card may already be gone once the notification closes.
                            if (typeof root !== "undefined" && root) root.remove(id);
                        }

                        // Time left; pauses while the pointer is on the card.
                        NumberAnimation on remaining {
                            id: countdown
                            running: !card.critical
                            paused: running && hover.containsMouse
                            from: 1
                            to: 0
                            duration: Math.max(1000, Config.notifications.timeoutMs)
                            // Also fires when the animation is merely stopped (critical
                            // ones never run it), so only expire when time is really up.
                            onFinished: {
                                if (card.critical || card.remaining > 0.001) return;
                                const id = card.nid;
                                if (card.n) card.n.expire();
                                if (typeof root !== "undefined" && root) root.remove(id);
                            }
                        }

                        MouseArea {
                            id: hover
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: function(mouse) {
                                if (!card.n) return;
                                if (mouse.button === Qt.LeftButton) {
                                    const a = card.n.actions.find(x => x.identifier === "default");
                                    if (a) a.invoke();
                                }
                                card.close();
                            }
                        }

                        RowLayout {
                            id: content
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 12
                            spacing: 12

                            // Picture sent with the notification, else the app icon, else a bell.
                            Item {
                                Layout.alignment: Qt.AlignTop
                                implicitWidth: 40
                                implicitHeight: 40

                                ClippingRectangle {
                                    anchors.fill: parent
                                    radius: 10
                                    color: "transparent"
                                    visible: picture.status === Image.Ready
                                    Image {
                                        id: picture
                                        anchors.fill: parent
                                        source: card.n && card.n.image ? card.n.image : ""
                                        fillMode: Image.PreserveAspectCrop
                                        sourceSize.width: 80
                                        sourceSize.height: 80
                                        asynchronous: true
                                    }
                                }
                                IconImage {
                                    id: appIcon
                                    anchors.centerIn: parent
                                    implicitSize: 34
                                    visible: picture.status !== Image.Ready && status === Image.Ready
                                    source: card.n && card.n.appIcon ? Quickshell.iconPath(card.n.appIcon, true) : ""
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 20
                                    visible: picture.status !== Image.Ready && !appIcon.visible
                                    color: Theme.alpha(Theme.primary, 0.16)
                                    MaterialIcon {
                                        anchors.centerIn: parent
                                        icon: card.critical ? "priority_high" : "notifications"
                                        size: 20
                                        color: card.critical ? Theme.error : Theme.primary
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Text {
                                        Layout.fillWidth: true
                                        text: card.n ? card.n.appName : ""
                                        font.family: Config.appearance.fontSans
                                        font.pixelSize: 11
                                        color: Theme.onSurfaceVariant
                                        elide: Text.ElideRight
                                    }
                                    // Close (shows while the pointer is on the card).
                                    Rectangle {
                                        implicitWidth: 22
                                        implicitHeight: 22
                                        radius: 11
                                        opacity: hover.containsMouse || closeArea.containsMouse ? 1 : 0
                                        Behavior on opacity { NumberAnimation { duration: 120 } }
                                        color: closeArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.12) : "transparent"
                                        MaterialIcon {
                                            anchors.centerIn: parent
                                            icon: "close"
                                            size: 15
                                            color: Theme.onSurfaceVariant
                                        }
                                        MouseArea {
                                            id: closeArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: card.close()
                                        }
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: card.n ? card.n.summary : ""
                                    font.family: Config.appearance.fontSans
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                    color: Theme.onSurface
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: card.n ? card.n.body : ""
                                    visible: text !== ""
                                    textFormat: Text.StyledText
                                    font.family: Config.appearance.fontSans
                                    font.pixelSize: 12
                                    color: Theme.onSurfaceVariant
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 4
                                    elide: Text.ElideRight
                                }

                                // Buttons the app sent (Reply, Open, ...).
                                Flow {
                                    Layout.fillWidth: true
                                    Layout.topMargin: 6
                                    spacing: 6
                                    visible: card.buttons.length > 0
                                    Repeater {
                                        model: card.buttons
                                        Rectangle {
                                            required property var modelData
                                            implicitWidth: actText.implicitWidth + 20
                                            implicitHeight: 26
                                            radius: 13
                                            color: actArea.containsMouse ? Theme.alpha(Theme.primary, 0.28) : Theme.alpha(Theme.primary, 0.14)
                                            Text {
                                                id: actText
                                                anchors.centerIn: parent
                                                text: modelData.text
                                                font.family: Config.appearance.fontSans
                                                font.pixelSize: 12
                                                font.weight: Font.Medium
                                                color: Theme.primary
                                            }
                                            MouseArea {
                                                id: actArea
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: { modelData.invoke(); card.close(); }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Time left: a thin bar inside the card, along its bottom.
                        Rectangle {
                            visible: !card.critical
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            anchors.bottomMargin: 8
                            height: 3
                            radius: 1.5
                            color: Theme.alpha(Theme.onSurface, 0.08)
                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                width: parent.width * card.remaining
                                radius: 1.5
                                // Turns red near the end.
                                color: card.remaining < 0.25 ? Theme.error : Theme.primary
                                Behavior on color { ColorAnimation { duration: 200 } }
                            }
                        }
                    }
                    }
                }
            }
        }
    }
}
