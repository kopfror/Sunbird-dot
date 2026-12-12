import QtQuick
import QtQuick.Window
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import qs.config
import qs.theme
import qs.components

// Rotating quotes in the Sunbird L top bar, delivered by the sunbird (user).
//   quote  -> the free space LEFT of the clock
//   author -> the free space RIGHT of the clock (same length, mirrored)
//
// Always playing: "wind" motes drift outward from the clock on both sides.
// One quote after another, ~6 s of quiet between: the sunbird (the bird from the logo) leaves the corner logo and
// flies along the bar with flapping wings and a sparkle trail; the quote is
// revealed behind it as it passes, the clock glows like a sunrise when it
// flies over, the author is revealed after it, and the bird climbs away at
// the right. About 12 s later the wind blows the words away, and about 6 s after
// they are gone the next one comes.
// Config.bar.quotes (on/off), quotes in assets/quotes/quotes.json.
Item {
    id: root

    // Free regions (x positions inside this item), given by Style.qml.
    property real leftStart: 0
    property real leftEnd: 0
    property real rightStart: 0
    property real rightEnd: 0

    readonly property bool enabledByUser: Config.bar.quotes
    readonly property real leftW: Math.max(0, leftEnd - leftStart)
    readonly property real rightW: Math.min(leftW, Math.max(0, rightEnd - rightStart))
    readonly property bool active: enabledByUser && leftW >= 120
    readonly property real clockX: (leftEnd + rightStart) / 2
    readonly property real midY: height / 2

    property var quotes: []
    property string quoteText: ""
    property string quoteAuthor: ""

    // Wind on the words: 0 = in place, -1 = blown away.
    property real drift: -1
    // Wind motes (always), 0..1.
    property real t: 0
    // Bird flight, 0..1 (0 = at the corner logo, 1 = gone at the right).
    property real fly: 0
    readonly property bool flying: fly > 0 && fly < 1

    // Flight path.
    readonly property real pathStart: 22
    readonly property real pathEnd: rightStart + rightW + 40
    function bx(f: real): real {
        return pathStart + (pathEnd - pathStart) * f;
    }
    function by(f: real): real {
        let y = midY + Math.sin(f * Math.PI * 6) * 3.5;
        if (f < 0.06)
            y -= (0.06 - f) / 0.06 * 5;
        if (f > 0.88)
            y -= Math.pow((f - 0.88) / 0.12, 2) * 18;
        return y;
    }
    readonly property real birdX: bx(fly)
    readonly property real birdY: by(fly)
    // How much has been revealed (the bird's beak position).
    readonly property real revealX: flying || fly >= 1 ? birdX + 6 : -1
    // Sunrise glow strength: peaks while the bird is over the clock.
    readonly property real sun: flying ? Math.exp(-Math.pow((birdX - clockX) / 70, 2)) : 0

    // Config.bar.quotesLang: "en", "ar" or "both" (each quote has l: "en" | "ar")
    readonly property var shown: {
        const lang = Config.bar.quotesLang || "en";
        return lang === "both" ? quotes : quotes.filter(q => (q.l || "en") === lang);
    }
    readonly property bool arabic: /[\u0600-\u06FF]/.test(quoteText)
    // Verses of the Quran carry the mushaf marks (pause signs, small letters) that Rubik lacks: they get a Naskh face
    readonly property bool quran: quoteAuthor.startsWith("سورة ")
    onShownChanged: {
        queue = [];
        queuePos = 0;
        pick();
    }

    // A shuffled queue of the shown quotes: each is taken once, and only when all have been shown
    // is the queue shuffled again (never starting with the quote that just ended the last round).
    property var queue: []
    property int queuePos: 0

    function pick(): void {
        const list = shown;
        if (list.length === 0)
            return;
        if (queuePos >= queue.length) {
            const order = list.map((_, i) => i);
            for (let i = order.length - 1; i > 0; i--) {
                const j = Math.floor(Math.random() * (i + 1));
                [order[i], order[j]] = [order[j], order[i]];
            }
            if (order.length > 1 && list[order[0]].t === quoteText)
                order.push(order.shift());
            queue = order;
            queuePos = 0;
        }
        const i = queue[queuePos++];
        quoteText = list[i].t;
        quoteAuthor = list[i].a;
    }

    FileView {
        path: Quickshell.shellDir + "/assets/quotes/quotes.json"
        onLoaded: {
            try {
                root.quotes = JSON.parse(text());
            } catch (e) {
                root.quotes = [];
            }
        }
    }

    // The motes move 30 times a second (the user's choice, 2026-12-09), the wind 60, not with every screen frame
    // (144 Hz): the strip and Hyprland redraw far less. The bird flies with every frame (user 2026-12-10: at 30 or 60
    // it looked choppy).
    // blowAt: ms into the wind taking the words (1.2 s, in cubic); -1 = not running
    property real blowAt: -1
    // the motes are faint while the words stand still, brighter while the bird flies or the wind blows
    property real motesOpacity: 0.85

    NumberAnimation {
        id: flight

        target: root
        property: "fly"
        from: 0
        to: 1
        duration: 6200
        easing.type: Easing.InOutSine
    }

    Timer {
        id: tick

        interval: root.blowAt >= 0 ? 16 : 33
        running: root.active
        repeat: true
        onTriggered: {
            root.t = (root.t + tick.interval / 9000) % 1;
            if (root.blowAt >= 0) {
                root.blowAt += tick.interval;
                const x = Math.min(1, root.blowAt / 1200);
                root.drift = -x * x * x;
                if (x >= 1) {
                    root.blowAt = -1;
                    if (cycle.playing)          // the words are gone: a short quiet, then the next quote
                        gap.restart();
                }
            }
            const target = root.drift === 0 && !root.flying ? 0.3 : 0.85;
            root.motesOpacity = Math.abs(target - root.motesOpacity) < 0.01 ? target : root.motesOpacity + (target - root.motesOpacity) * 0.12 * tick.interval / 33;
        }
    }

    // the quiet between two quotes (empty bar, only the wind)
    Timer {
        id: gap

        interval: 6300   // the quiet between two quotes (the user chose it: ~2.3 s at first, +2, +2)
        onTriggered: if (cycle.playing) cycle.next()
    }

    // On while quotes play; each quote starts the next one when it has gone (blowAway -> gap)
    QtObject {
        id: cycle

        readonly property bool playing: root.active && root.quotes.length > 0
        onPlayingChanged: if (playing) next(); else gap.stop()
        Component.onCompleted: if (playing) next()
        function next(): void {
            root.blowAt = -1;
            root.pick();
            root.drift = 0;
            root.fly = 0;
            flight.restart();
            blowTimer.restart();
        }
    }

    // Words stay ~12 s after the bird has gone, then the wind takes them.
    Timer {
        id: blowTimer

        interval: 18500
        onTriggered: root.blowAt = 0
    }

    onActiveChanged: if (!active) {
        flight.stop();
        blowAt = -1;
        fly = 0;
        drift = -1;
    }

    // ---- Wind motes ----
    Item {
        anchors.fill: parent
        visible: root.active
        opacity: root.motesOpacity

        Repeater {
            model: 30

            Rectangle {
                required property int index
                readonly property int side: index % 2 === 0 ? -1 : 1
                readonly property int k: Math.floor(index / 2)
                readonly property real off: (k * 0.618 + (side > 0 ? 0.31 : 0)) % 1
                readonly property int speed: k % 3 === 0 ? 2 : 1
                readonly property real f: (root.t * speed + off) % 1
                readonly property real span: side < 0 ? root.leftW : root.rightW
                readonly property real dist: f * span
                readonly property real size: k % 4 === 0 ? 4 : (k % 2 === 0 ? 3 : 2)
                readonly property real amp: 2 + (k % 3) * 1.5

                width: speed === 2 ? size + 6 : size
                height: size
                radius: size / 2
                x: side < 0 ? root.leftEnd - dist - width : root.rightStart + dist
                y: root.midY - size / 2 + Math.sin((f * 2 + k * 0.53) * Math.PI) * amp
                color: Theme.primary
                opacity: Math.sin(Math.PI * f) * (0.35 + 0.12 * (k % 4))
            }
        }
    }

    // ---- Sunrise: a warm halo around the clock while the bird passes ----
    Repeater {
        model: 3

        Rectangle {
            required property int index
            readonly property real grow: 4 + index * 7

            visible: root.sun > 0.01
            x: root.leftEnd + 20 - grow
            y: root.midY - (Tokens.bar.height - 9) / 2 - grow / 3
            width: root.rightStart - root.leftEnd - 40 + grow * 2
            height: Tokens.bar.height - 9 + grow * 2 / 3
            radius: height / 2
            color: "transparent"
            border.width: 2
            border.color: Theme.alpha(Theme.primary, root.sun * (0.5 - index * 0.15))
        }
    }

    // ---- The quote (left) and author (right), revealed behind the bird ----
    Item {
        x: root.leftStart
        width: Math.max(0, Math.min(root.leftW, root.revealX - root.leftStart))
        height: parent.height
        clip: true

        StyledText {
            width: root.leftW
            anchors.verticalCenter: parent.verticalCenter
            transform: Translate { x: root.drift * 26 }
            text: root.quoteText
            horizontalAlignment: Text.AlignHCenter
            color: Theme.onSurfaceVariant
            font.family: root.quran ? "Noto Naskh Arabic" : Tokens.font.family.sans
            font.pixelSize: root.quran ? Tokens.font.size.small + 2 : Tokens.font.size.small
            font.italic: !root.arabic
            font.letterSpacing: root.arabic ? 0 : Math.abs(root.drift) * 2.5
            elide: Text.ElideRight
            opacity: 1 - Math.abs(root.drift)
        }
    }

    Item {
        x: root.rightStart
        width: Math.max(0, Math.min(root.rightW, root.revealX - root.rightStart))
        height: parent.height
        clip: true

        StyledText {
            width: root.rightW
            anchors.verticalCenter: parent.verticalCenter
            transform: Translate { x: -root.drift * 26 }
            text: root.quoteAuthor ? "— " + root.quoteAuthor : ""
            horizontalAlignment: Text.AlignHCenter
            color: Theme.alpha(Theme.onSurfaceVariant, 0.8)
            font.pixelSize: Tokens.font.size.small
            font.weight: Font.Medium
            font.letterSpacing: root.arabic ? 0 : Math.abs(root.drift) * 2.5
            elide: Text.ElideRight
            opacity: 1 - Math.abs(root.drift)
        }
    }

    // ---- Sparkle trail ----
    Repeater {
        model: 9

        Rectangle {
            required property int index
            readonly property real f: root.fly - (index + 1) * 0.011
            readonly property real s: 3.2 - index * 0.28

            visible: root.flying && f > 0
            width: s
            height: s
            radius: s / 2
            x: root.bx(f) - s / 2 - 6
            y: root.by(f) - s / 2 + Math.sin((root.fly * 40 + index) * 1.3) * 1.5
            color: Theme.primary
            opacity: (1 - index / 9) * 0.7
        }
    }

    // ---- The sunbird ----
    Item {
        id: bird

        readonly property int size: 18
        readonly property real flap: Math.abs(Math.sin(root.fly * Math.PI * 34))

        visible: root.flying
        width: size
        height: size
        x: root.birdX - size / 2
        y: root.birdY - size / 2
        opacity: Math.min(1, root.fly / 0.04, (1 - root.fly) / 0.06)
        rotation: Math.cos(root.fly * Math.PI * 6) * 9 - (root.fly > 0.88 ? (root.fly - 0.88) / 0.12 * 25 : 0)

        // Wings beat (squash the height in rhythm); mirrored to face right.
        transform: Scale {
            origin.x: bird.size / 2
            origin.y: bird.size / 2
            yScale: 0.78 + 0.22 * bird.flap
            xScale: -1
        }

        Image {
            id: birdImg

            anchors.fill: parent
            source: Qt.resolvedUrl("../../../../../assets/logo/sunbird-bird-256.png")
            sourceSize.width: Math.ceil(bird.size * Screen.devicePixelRatio)
            sourceSize.height: Math.ceil(bird.size * Screen.devicePixelRatio)
            fillMode: Image.PreserveAspectFit
            smooth: true
            visible: false
        }

        ColorOverlay {
            anchors.fill: birdImg
            source: birdImg
            color: Theme.primary
        }
    }
}
