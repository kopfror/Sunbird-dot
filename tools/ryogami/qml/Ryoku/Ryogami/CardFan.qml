import QtQuick
import Quickshell
import "Singletons"

// Sunbird "card fan" layout: wallpapers as tall playing cards held in a hand,
// spread in a half circle at the bottom of the screen. The current card
// (arrow keys, mouse wheel, or a click on a card) rises until its middle
// meets the top of the others. No mouse hover:
// clicking a card brings it up, clicking the raised card applies it.
Item {
    id: root

    // Public API matching CardField (used by PickerState and Keymap)
    property var source: null
    property int currentIndex: 0
    property int hoveredIndex: -1
    property bool active: true
    property bool previewAllowed: true
    property bool interactive: true
    property int flippedIndex: -1
    property rect currentRect: Qt.rect(0, 0, 0, 0)
    property point currentShear: Qt.point(0, 0)
    property rect stageRect: Qt.rect(0, 0, width, height)
    property size barReserve: Qt.size(0, 0)
    property real scrollPosition: currentIndex
    property real scrollExtent: count
    property int visibleEnd: Math.min(count - 1, currentIndex + half)
    property int columns: 1
    property string mode: "fan"

    signal activated(int row)
    signal contextRequested(int row, var pos)
    signal backgroundClicked()
    signal keyNavigated()

    readonly property int count: root.source ? root.source.count : 0

    // A playing card: narrow and tall.
    readonly property real cardWidth: Math.round(150 * Theme.scale)
    readonly property real cardHeight: Math.round(230 * Theme.scale)
    // Cards are held like a hand of playing cards: they turn around one point
    // far below the bottom edge, overlapping, in a wide arc that runs the
    // whole width of the screen.
    readonly property real pivotDrop: Math.round(1400 * Theme.scale)
    // Distance between neighbouring cards along the arc (they overlap).
    readonly property real spacing: root.cardWidth * 0.6
    readonly property real stepAngle: root.spacing / (root.pivotDrop + root.cardHeight) * 180 / Math.PI
    // Enough cards on each side to reach both screen edges.
    readonly property int half: Math.ceil(root.width / 2 / root.spacing) + 1
    // The card that is up: the hovered one, else the current one.
    readonly property int raisedIndex: root.currentIndex

    function _clamp(i) { return Math.max(0, Math.min(root.count - 1, i)) }
    function _wrap(i) { return root.count > 0 ? ((i % root.count) + root.count) % root.count : 0 }
    // Speed limit: at most one card per stepGapMs, so holding a key or
    // spinning the wheel cannot outrun the fan's animation (user, 2026-11-19).
    readonly property int stepGapMs: 333
    property real _lastStep: 0
    function step(dx, dy) {
        var d = dx !== 0 ? dx : dy
        if (d === 0 || root.count <= 0) return
        var now = Date.now()
        if (now - root._lastStep < root.stepGapMs) return
        root._lastStep = now
        root.hoveredIndex = -1
        // Endless loop: after the last card comes the first one again.
        root.currentIndex = root._wrap(root.currentIndex + (d > 0 ? 1 : -1))
    }
    function page(dir) {
        if (root.count <= 0) return
        root.hoveredIndex = -1
        root.currentIndex = root._wrap(root.currentIndex + (dir > 0 ? root.half : -root.half))
    }
    function home() { root.hoveredIndex = -1; root.currentIndex = 0 }
    function end() { root.hoveredIndex = -1; if (root.count > 0) root.currentIndex = root.count - 1 }
    function select(row) { if (row >= 0 && row < root.count) root.currentIndex = row }
    function flip(row) {}
    function unflip() {}
    function action(name) {}
    function rectOf(row) { return Qt.rect(0, 0, 0, 0) }

    onCountChanged: if (root.currentIndex >= root.count) root.currentIndex = Math.max(0, root.count - 1)

    // Clicking empty space closes the picker, as in the slices layout.
    MouseArea {
        anchors.fill: parent
        onClicked: root.backgroundClicked()
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: (event) => {
            var d = event.angleDelta.y !== 0 ? -event.angleDelta.y : event.angleDelta.x
            if (d === 0) return
            root.step(d > 0 ? 1 : -1, 0)
            root.keyNavigated()
        }
    }

    Repeater {
        model: root.source

        delegate: Item {
            id: card

            required property int index
            required property var model

            // Position in the hand relative to the current card.
            // Shortest way round the loop, so the hand has no ends.
            readonly property int slot: {
                var n = root.count
                var d = card.index - root.currentIndex
                if (n <= 0) return d
                d = ((d % n) + n) % n
                if (d > n / 2) d -= n
                return d
            }
            readonly property bool near: Math.abs(card.slot) <= root.half + 8
            property url thumbUrl: ""
            onNearChanged: card._loadThumb()
            Component.onCompleted: card._loadThumb()
            function _loadThumb() {
                if (!card.near || card.thumbUrl.toString() !== "") return
                var p = card.model.thumb || card.model.path || card.model.fullImage || ""
                if (p) card.thumbUrl = Library.fileUrl(p)
            }
            readonly property bool inHand: Math.abs(card.slot) <= root.half
            // Cards just outside the hand stay alive to fade in/out smoothly.
            readonly property bool shown: Math.abs(card.slot) <= root.half + 1
            readonly property bool raised: card.index === root.raisedIndex

            visible: card.shown && opacity > 0
            enabled: card.inHand
            opacity: card.inHand ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
            width: root.cardWidth
            height: root.cardHeight
            x: (root.width - root.cardWidth) / 2
            y: root.height - root.cardHeight * 0.92
            z: card.raised ? 1000 : 500 - Math.abs(card.slot)

            transform: Rotation {
                origin.x: card.width / 2
                origin.y: card.height + root.pivotDrop
                angle: card.slot * root.stepAngle
                Behavior on angle { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            }

            // Click a card to bring it up; click the raised card to apply it.
            MouseArea {
                anchors.fill: parent
                enabled: root.interactive
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: (mouse) => {
                    if (mouse.button === Qt.RightButton) {
                        root.contextRequested(card.index, mapToItem(root, mouse.x, mouse.y))
                    } else if (card.raised) {
                        root.activated(card.index)
                    } else {
                        root.currentIndex = card.index
                        root.keyNavigated()
                    }
                }
            }

            Item {
                id: face
                width: card.width
                height: card.height
                // The chosen card rises until its middle meets the top of the row.
                y: card.raised ? -Math.round(card.height / 2) : 0
                Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                // Shadow
                Rectangle {
                    anchors.fill: body
                    anchors.topMargin: card.raised ? 10 * Theme.scale : 3 * Theme.scale
                    anchors.leftMargin: -2
                    anchors.rightMargin: -2
                    radius: body.radius
                    color: "#60000000"
                }

                Rectangle {
                    id: body
                    anchors.fill: parent
                    radius: 10 * Theme.scale
                    color: Theme.surfaceContainer || "#222"
                    clip: true
                    border.color: card.raised ? Theme.primary : Theme.withAlpha(Theme.surfaceText, 0.25)
                    border.width: card.raised ? 2 : 1

                    Image {
                        anchors.fill: parent
                        anchors.margins: body.border.width
                        // Load once the card comes near the hand and keep it: clearing
                        // the source when a card leaves made fast scrolling show
                        // empty cards until the thumbnails loaded again.
                        source: card.thumbUrl
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: Math.round(root.cardWidth * 1.5)
                        sourceSize.height: Math.round(root.cardHeight * 1.5)
                        asynchronous: true
                        cache: true
                        retainWhileLoading: true
                    }

                    Rectangle {
                        visible: card.raised
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 44 * Theme.scale
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 1.0; color: "#cc000000" }
                        }
                    }
                    Text {
                        visible: card.raised
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 8 * Theme.scale
                        text: card.model.name || card.model.key || ""
                        font.family: Theme.sans
                        font.pixelSize: Theme.fontSmall
                        font.weight: Font.DemiBold
                        color: "#ffffff"
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        visible: card.model.type === "video"
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: 6 * Theme.scale
                        width: typeLabel.implicitWidth + 8 * Theme.scale
                        height: 18 * Theme.scale
                        radius: 4 * Theme.scale
                        color: "#99000000"
                        Text {
                            id: typeLabel
                            anchors.centerIn: parent
                            text: I18n.tr("VID")
                            font.family: Theme.sans
                            font.pixelSize: 10 * Theme.scale
                            font.weight: Font.Bold
                            color: "#ffffff"
                        }
                    }
                }
            }
        }
    }
}
