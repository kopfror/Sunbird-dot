import QtQuick
import QtQuick.Window
import QtQuick.Shapes as QS

// Sunbird trailer, Claude edition (97.5 s, 1920x1080, 30 fps).
//
// A day in four acts: night (the constellation draws the bird), sunrise (boot
// menu, the dawn login screen, the bird flies off), day (the desktop and what
// it does) and "get it" (the installer, end card). Every picture is real:
// screenshots in promo/footage, the real wallpapers and boot theme, and the
// real lock theme filmed by trailer-claude-lock.qml. Captions only say what
// README.md says the project does.
//
// qml6 trailer-claude.qml -- <work dir> <repo dir> <out dir> <first> <end>
// qml6 trailer-claude.qml -- <work dir> <repo dir> <out dir> @f1,f2,...   (stills)
// Frame time is driven by hand, so every frame is exact and repeatable.
Window {
    id: win
    width: 1920
    height: 1080
    visible: true
    color: "#05070f"

    // ------------------------------------------------------------ arguments
    readonly property var cliArgs: {
        const a = Qt.application.arguments;
        const i = a.indexOf("--");
        return i >= 0 ? a.slice(i + 1) : [];
    }
    readonly property string work: cliArgs.length > 0 ? cliArgs[0] : "/tmp"
    readonly property string repo: cliArgs.length > 1 ? cliArgs[1] : "."
    readonly property string outDir: cliArgs.length > 2 ? cliArgs[2] : "/tmp"
    readonly property string argStart: cliArgs.length > 3 ? cliArgs[3] : "0"
    readonly property string argEnd: cliArgs.length > 4 ? cliArgs[4] : String(totalFrames)
    readonly property bool listMode: argStart.indexOf("@") === 0
    readonly property var frameList: listMode
        ? argStart.slice(1).split(",").map(Number).filter(function(n) { return !isNaN(n); }) : []
    readonly property int startFrame: listMode ? 0 : Number(argStart)
    readonly property int endFrame: listMode ? frameList.length : Number(argEnd)

    readonly property real fps: 30
    readonly property int totalFrames: 2925          // 97.5 s
    property int cursor: startFrame
    property int frame: listMode ? (frameList.length ? frameList[0] : 0) : startFrame
    readonly property real t: frame / fps

    readonly property string footage: "file://" + repo + "/promo/footage/"
    // screenshots of the running system, taken for this trailer (see trailer-claude.sh)
    readonly property string live: "file://" + repo + "/promo/footage/live/"
    readonly property string walls: "file://" + repo + "/assets/wallpapers/"
    readonly property string workUrl: "file://" + work + "/"

    // ------------------------------------------------------------ look
    readonly property color navy: "#0C132F"
    readonly property color deep: "#070b1d"
    readonly property color gold: "#F2B866"
    readonly property color sky: "#91CEF5"
    readonly property color lav: "#B9C3E8"
    readonly property color cream: "#F4EEE2"
    readonly property color muted: "#AAB4D8"

    FontLoader { id: rubik; source: win.footage + "rubik.ttf" }
    readonly property string font: rubik.status === FontLoader.Ready ? rubik.name : "Rubik"

    // ------------------------------------------------------------ time helpers
    function clamp01(x) { return Math.max(0, Math.min(1, x)); }
    function seg(a, b) { return clamp01((t - a) / (b - a)); }
    function sm(x) { x = clamp01(x); return x * x * (3 - 2 * x); }
    function inOut(x) { x = clamp01(x); return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2; }
    function outCubic(x) { x = clamp01(x); return 1 - Math.pow(1 - x, 3); }
    function inCubic(x) { x = clamp01(x); return x * x * x; }
    function inOutSine(x) { x = clamp01(x); return -(Math.cos(Math.PI * x) - 1) / 2; }
    function lerp(a, b, k) { return a + (b - a) * k; }
    // 0 before a, eases up to 1 at b, holds, eases down to 0 at d
    function env(a, b, c, d) {
        if (t <= a || t >= d) return 0;
        if (t < b) return sm((t - a) / (b - a));
        if (t <= c) return 1;
        return 1 - sm((t - c) / (d - c));
    }
    function pad4(n) { return ("0000" + n).slice(-4); }
    function fr(n, maxN) { return pad4(Math.max(0, Math.min(maxN, Math.floor(n)))); }
    function hash(i) { const x = Math.sin(i * 12.9898 + 78.233) * 43758.5453; return x - Math.floor(x); }

    // Desktop camera: [time, scale, focus x, focus y]; eased between keys.
    readonly property var deskKeys: [
        [27.5, 1.00, 960, 540],
        [33.3, 1.00, 960, 467],
        [36.9, 1.06, 960, 467],
        [37.7, 1.00, 950, 300],
        [41.9, 1.08, 950, 300],
        [42.7, 1.00, 960, 540],
        [46.9, 1.08, 960, 540],
        [47.8, 1.00, 960, 540],
        [49.4, 1.00, 960, 540],
        [50.7, 1.18, 456, 626],
        [51.9, 1.18, 456, 626],
        [53.2, 1.25, 1142, 756],
        [54.8, 1.25, 1142, 756],
        [56.1, 1.00, 960, 540],
        [65.5, 1.03, 960, 540]
    ]
    function camAt(keys) {
        if (t <= keys[0][0]) return keys[0];
        for (let i = 0; i < keys.length - 1; i++) {
            const a = keys[i], b = keys[i + 1];
            if (t <= b[0]) {
                const k = inOut((t - a[0]) / (b[0] - a[0]));
                return [t, lerp(a[1], b[1], k), lerp(a[2], b[2], k), lerp(a[3], b[3], k)];
            }
        }
        return keys[keys.length - 1];
    }
    readonly property var deskCam: camAt(deskKeys)

    // ------------------------------------------------------------ components
    component Caption: Item {
        id: cap
        property real a: 0
        property string kicker: ""
        property var lines: []
        property string sub: ""
        property string sub2: ""
        property real titleSize: 64
        property color titleColor: "#F4EEE2"
        property int align: Text.AlignLeft
        property string fontFamily: "Rubik"
        width: 860
        height: col.height
        visible: a > 0.001
        function st(k) { return Math.max(0, Math.min(1, (a - k * 0.14) / (1 - k * 0.14))); }
        Column {
            id: col
            width: parent.width
            spacing: 6
            Text {
                visible: cap.kicker.length > 0
                width: parent.width
                horizontalAlignment: cap.align
                text: cap.kicker
                color: "#F2B866"
                font.family: cap.fontFamily
                font.pixelSize: 19
                font.weight: Font.Medium
                font.letterSpacing: 5
                opacity: cap.st(0)
                transform: Translate { y: (1 - cap.st(0)) * 14 }
                bottomPadding: 10
            }
            Repeater {
                model: cap.lines
                Text {
                    width: col.width
                    horizontalAlignment: cap.align
                    text: modelData
                    color: cap.titleColor
                    font.family: cap.fontFamily
                    font.pixelSize: cap.titleSize
                    font.weight: Font.Normal
                    lineHeight: 0.98
                    style: Text.Raised
                    styleColor: "#40000000"
                    opacity: cap.st(1 + index * 0.5)
                    transform: Translate { y: (1 - cap.st(1 + index * 0.5)) * 22 }
                }
            }
            Item { width: 1; height: cap.sub.length ? 8 : 0 }
            Text {
                visible: cap.sub.length > 0
                width: parent.width
                horizontalAlignment: cap.align
                wrapMode: Text.WordWrap
                text: cap.sub
                color: "#AAB4D8"
                font.family: cap.fontFamily
                font.pixelSize: 29
                lineHeight: 1.12
                style: Text.Raised
                styleColor: "#40000000"
                opacity: cap.st(2.2)
                transform: Translate { y: (1 - cap.st(2.2)) * 16 }
            }
            Text {
                visible: cap.sub2.length > 0
                width: parent.width
                horizontalAlignment: cap.align
                wrapMode: Text.WordWrap
                text: cap.sub2
                color: "#AAB4D8"
                font.family: cap.fontFamily
                font.pixelSize: 29
                style: Text.Raised
                styleColor: "#40000000"
                opacity: cap.st(2.8)
                transform: Translate { y: (1 - cap.st(2.8)) * 16 }
            }
        }
    }

    // Two keycaps, e.g. Super + Space; the first is held while the second taps.
    component KeyCombo: Row {
        id: kc
        property real now: 0
        property var keys: []
        property real tShow: 0
        property real tHide: 0
        property real tPress1: 0
        property real tPress2: 0
        property string fontFamily: "Rubik"
        function sm(x) { x = Math.max(0, Math.min(1, x)); return x * x * (3 - 2 * x); }
        function env(a, b, c, d) {
            if (now <= a || now >= d) return 0;
            if (now < b) return sm((now - a) / (b - a));
            if (now <= c) return 1;
            return 1 - sm((now - c) / (d - c));
        }
        spacing: 18
        opacity: env(tShow, tShow + 0.35, tHide, tHide + 0.35)
        visible: opacity > 0.001
        Repeater {
            model: kc.keys
            Row {
                spacing: 18
                Text {
                    visible: index > 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: "+"
                    color: "#AAB4D8"
                    font.family: kc.fontFamily
                    font.pixelSize: 32
                }
                Item {
                    id: keyItem
                    readonly property real press: index === 0
                        ? kc.env(kc.tPress1, kc.tPress1 + 0.06, kc.tPress2 + 0.2, kc.tPress2 + 0.38)
                        : kc.env(kc.tPress2, kc.tPress2 + 0.06, kc.tPress2 + 0.2, kc.tPress2 + 0.38)
                    width: Math.max(84, label.implicitWidth + 48)
                    height: 76
                    Rectangle {
                        anchors.fill: parent
                        anchors.topMargin: 7
                        radius: 15
                        color: "#060914"
                    }
                    Rectangle {
                        width: parent.width
                        height: parent.height - 7
                        y: keyItem.press * 5
                        radius: 15
                        color: Qt.rgba(0.106 + 0.25 * keyItem.press, 0.137 + 0.18 * keyItem.press, 0.278 + 0.02 * keyItem.press, 0.96)
                        border.width: 1.5
                        border.color: Qt.rgba(0.36 + 0.58 * keyItem.press, 0.42 + 0.3 * keyItem.press, 0.66 - 0.26 * keyItem.press, 1)
                        Rectangle {
                            x: 10; y: 3
                            width: parent.width - 20
                            height: 1.5
                            radius: 1
                            color: "#2effffff"
                        }
                        Text {
                            id: label
                            anchors.centerIn: parent
                            text: modelData
                            color: "#F4EEE2"
                            font.family: kc.fontFamily
                            font.pixelSize: 27
                            font.weight: Font.Medium
                        }
                    }
                }
            }
        }
    }

    // Four inverse-rounded corners in a solid colour, to round a picture's corners.
    component Corners: Item {
        id: cn
        property real r: 18
        property color c: "black"
        property color c2: c
        Repeater {
            model: 4
            QS.Shape {
                readonly property bool isRight: index === 1 || index === 2
                readonly property bool isBottom: index >= 2
                x: isRight ? cn.width - cn.r : 0
                y: isBottom ? cn.height - cn.r : 0
                width: cn.r
                height: cn.r
                transform: Scale {
                    origin.x: cn.r / 2
                    origin.y: cn.r / 2
                    xScale: isRight ? -1 : 1
                    yScale: isBottom ? -1 : 1
                }
                QS.ShapePath {
                    strokeWidth: -1
                    strokeColor: "transparent"
                    fillColor: index >= 2 ? cn.c2 : cn.c
                    startX: 0; startY: 0
                    PathLine { x: cn.r; y: 0 }
                    PathArc { x: 0; y: cn.r; radiusX: cn.r; radiusY: cn.r; direction: PathArc.Counterclockwise }
                    PathLine { x: 0; y: 0 }
                }
            }
        }
    }

    component Stars: Item {
        id: sf
        property int count: 120
        property real seed: 1
        property real now: 0
        Repeater {
            model: sf.count
            Rectangle {
                readonly property real h1: { const x = Math.sin((index + sf.seed * 101) * 12.9898) * 43758.5453; return x - Math.floor(x); }
                readonly property real h2: { const x = Math.sin((index + sf.seed * 101) * 78.233) * 12543.123; return x - Math.floor(x); }
                readonly property real h3: { const x = Math.sin((index + sf.seed * 101) * 39.425) * 24634.634; return x - Math.floor(x); }
                x: h1 * sf.width
                y: h2 * sf.height
                width: 1.2 + h3 * 2.2
                height: width
                radius: width / 2
                color: "#dfe6ff"
                opacity: (0.15 + 0.5 * h3) * (0.65 + 0.35 * Math.sin(sf.now * (0.6 + h1 * 1.4) + h2 * 20))
            }
        }
    }

    component RadialGlow: QS.Shape {
        id: rg
        property color c: "#F2B866"
        property real r: 300
        property real cx: 0
        property real cy: 0
        x: cx - r
        y: cy - r
        width: 2 * r
        height: 2 * r
        QS.ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillGradient: QS.RadialGradient {
                centerX: rg.r; centerY: rg.r; focalX: rg.r; focalY: rg.r
                centerRadius: rg.r
                GradientStop { position: 0.0; color: Qt.rgba(rg.c.r, rg.c.g, rg.c.b, 0.9) }
                GradientStop { position: 0.25; color: Qt.rgba(rg.c.r, rg.c.g, rg.c.b, 0.45) }
                GradientStop { position: 0.6; color: Qt.rgba(rg.c.r, rg.c.g, rg.c.b, 0.12) }
                GradientStop { position: 1.0; color: Qt.rgba(rg.c.r, rg.c.g, rg.c.b, 0.0) }
            }
            startX: 0; startY: 0
            PathLine { x: 2 * rg.r; y: 0 }
            PathLine { x: 2 * rg.r; y: 2 * rg.r }
            PathLine { x: 0; y: 2 * rg.r }
            PathLine { x: 0; y: 0 }
        }
    }

    // ======================================================================
    Item {
        id: stage
        width: 1920
        height: 1080
        clip: true

        Rectangle { anchors.fill: parent; color: "#05070f" }

        // ================================================== ACT I: night + title (0 - 15.4 s)
        Item {
            id: night
            anchors.fill: parent
            visible: win.t < 15.45
            opacity: 1 - win.sm(win.seg(14.6, 15.4))

            Item {
                id: nightCam
                width: 1920
                height: 1080
                transform: [
                    Scale {
                        origin.x: 945; origin.y: 517
                        xScale: win.lerp(1.0, 1.12, win.inOutSine(win.seg(0, 15.4)))
                        yScale: xScale
                    },
                    Translate { x: -330 * win.inOut(win.seg(10.2, 11.9)) }
                ]

                Image {
                    width: 1920
                    height: 1080
                    asynchronous: false
                    cache: false
                    // the real live wallpaper, played 1.2x so the bird is drawn by 10 s
                    source: night.visible ? win.workUrl + "night/" + win.fr(win.t * 36, 599) + ".jpg" : ""
                }
                Image {
                    x: 1920
                    width: 1920
                    height: 1080
                    mirror: true
                    asynchronous: false
                    cache: false
                    visible: win.t > 10.1
                    source: visible ? win.workUrl + "night/" + win.fr(win.t * 36, 599) + ".jpg" : ""
                }
                RadialGlow {
                    cx: 930; cy: 520; r: 560
                    c: "#4f6fe8"
                    opacity: 0.55 * win.sm(win.seg(9.6, 10.8))
                }
                Image {
                    // the Sunbird bird (from the Glow wallpaper) lights up over the constellation
                    x: 470; y: 42
                    width: 912; height: 960
                    source: win.workUrl + "bird-blue.png"
                    smooth: true
                    mipmap: true
                    opacity: win.outCubic(win.seg(9.7, 10.45))
                }
            }

            // bilingual name
            Text {
                x: 1060; width: 740
                y: 606
                horizontalAlignment: Text.AlignRight
                text: "عصفور الشمس\nالفلسطيني"
                color: win.cream
                font.family: win.font
                font.pixelSize: 80
                font.weight: Font.Medium
                lineHeight: 1.15
                opacity: win.env(1.0, 1.9, 4.3, 4.9) * (1 - win.seg(9.6, 9.7))
                transform: Translate { y: (1 - win.outCubic(win.seg(1.0, 2.2))) * 20 }
            }
            Column {
                x: 130
                y: 598
                spacing: 8
                opacity: win.env(1.4, 2.3, 4.3, 4.9)
                transform: Translate { y: (1 - win.outCubic(win.seg(1.4, 2.6))) * 20 }
                Text {
                    text: "CINNYRIS OSEA"
                    color: win.gold
                    font.family: win.font
                    font.pixelSize: 19
                    font.weight: Font.Medium
                    font.letterSpacing: 6
                    bottomPadding: 8
                }
                Text {
                    text: "The Palestinian\nsunbird"
                    color: win.cream
                    font.family: win.font
                    font.pixelSize: 72
                    font.weight: Font.Light
                    lineHeight: 1.05
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 948
                text: "The national bird of Palestine."
                color: win.cream
                font.family: win.font
                font.pixelSize: 42
                font.weight: Font.Light
                opacity: win.env(5.0, 5.7, 7.0, 7.5)
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 948
                text: "Sunbird is a desktop named after it."
                color: win.cream
                font.family: win.font
                font.pixelSize: 42
                font.weight: Font.Light
                opacity: win.env(7.6, 8.3, 9.3, 9.8)
            }

            // title
            Item {
                x: 1050
                y: 392
                width: 800
                height: 300
                Row {
                    id: word
                    spacing: 16
                    Repeater {
                        model: ["S", "U", "N", "B", "I", "R", "D"]
                        Text {
                            readonly property real k: win.outCubic(win.seg(10.9 + index * 0.07, 11.45 + index * 0.07))
                            text: modelData
                            color: win.cream
                            font.family: win.font
                            font.pixelSize: 138
                            font.weight: Font.Medium
                            opacity: k
                            transform: Translate { y: (1 - k) * 34 }
                        }
                    }
                }
                Text {
                    y: 178
                    text: "A complete desktop for Arch Linux"
                    color: win.lav
                    font.family: win.font
                    font.pixelSize: 38
                    font.weight: Font.Light
                    opacity: win.outCubic(win.seg(11.7, 12.4))
                    transform: Translate { y: (1 - win.outCubic(win.seg(11.7, 12.4))) * 16 }
                }
                Text {
                    y: 240
                    text: "HYPRLAND   ·   QUICKSHELL"
                    color: win.gold
                    font.family: win.font
                    font.pixelSize: 21
                    font.weight: Font.Medium
                    font.letterSpacing: 7
                    opacity: win.outCubic(win.seg(12.1, 12.8))
                }
            }

            Rectangle {
                anchors.fill: parent
                color: "black"
                opacity: 1 - win.sm(win.seg(0.0, 1.5))
            }
        }

        // ================================================== ACT II: boot menu (14.6 - 20.3 s)
        Item {
            id: boot
            anchors.fill: parent
            visible: win.t > 14.55 && win.t < 20.35
            opacity: win.env(14.6, 15.4, 19.5, 20.3)

            Image {
                width: 1920
                height: 1080
                source: "file://" + win.repo + "/extras/refind/sunbird/background.png"
                smooth: true
                transform: Scale {
                    origin.x: 960; origin.y: 780
                    xScale: win.lerp(1.0, 1.07, win.inOutSine(win.seg(14.6, 20.3)))
                    yScale: xScale
                }
            }
            RadialGlow {
                cx: 960
                cy: win.lerp(860, 800, win.inOutSine(win.seg(14.6, 20.3)))
                r: 460
                c: "#ffc98a"
                opacity: 0.16 + 0.16 * win.inOutSine(win.seg(15.0, 20.0))
            }
            Caption {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 380
                width: 1200
                align: Text.AlignHCenter
                fontFamily: win.font
                a: win.env(15.6, 16.3, 19.0, 19.6)
                kicker: "SWITCH IT ON"
                lines: ["Its own boot menu."]
                sub: "Dual boot through a themed rEFInd menu."
            }
        }

        // ================================================== ACT II: dawn login (19.5 - 28.3 s)
        Item {
            id: lock
            anchors.fill: parent
            visible: win.t > 19.45 && win.t < 28.35
            opacity: win.sm(win.seg(19.5, 20.3))

            Image {
                width: 1920
                height: 1080
                asynchronous: false
                cache: false
                // the real sunbird-dawn theme, filmed frame by frame
                source: lock.visible ? win.workUrl + "lock/" + win.fr((win.t - 19.5) * 30, 254) + ".png" : ""
            }
            Caption {
                x: 1790 - width
                y: 176
                width: 760
                align: Text.AlignRight
                fontFamily: win.font
                a: win.env(20.8, 21.5, 25.0, 25.7)
                kicker: "LOG IN"
                lines: ["Sunbird Dawn"]
                sub: "The same dawn on the login screen and the lock screen."
            }
        }

        // ================================================== ACT III: the desktop (27.3 - 65.6 s)
        Item {
            id: desk
            anchors.fill: parent
            visible: win.t > 27.3 && win.t < 65.65

            Item {
                id: deskCamItem
                width: 1920
                height: 1080
                transform: Scale {
                    origin.x: win.deskCam[2]
                    origin.y: win.deskCam[3]
                    xScale: win.deskCam[1]
                    yScale: win.deskCam[1]
                }

                Image {
                    id: deskNight
                    width: 1920; height: 1080
                    source: win.live + "desktop-night.png"
                    smooth: true
                }

                // launcher (Super + Space)
                Image {
                    x: 600; y: 116; width: 720; height: 702
                    source: win.live + "launcher.png"
                    sourceClipRect: Qt.rect(600, 116, 720, 702)
                    smooth: true
                    opacity: win.sm(win.seg(33.3, 33.62)) * (1 - win.sm(win.seg(36.9, 37.25)))
                    visible: opacity > 0.001
                    scale: win.lerp(0.95, 1, win.outCubic(win.seg(33.3, 33.75)))
                }

                // dashboard (Super + D) hangs down from the top bar
                Item {
                    x: 480; y: 36; width: 958; height: 538
                    clip: true
                    visible: win.t > 38.25 && win.t < 42.5
                    Image {
                        width: 958; height: 538
                        y: -538 * (1 - win.outCubic(win.seg(38.3, 38.9))) - 538 * win.inCubic(win.seg(41.95, 42.4))
                        source: win.live + "dashboard.png"
                        sourceClipRect: Qt.rect(480, 36, 958, 538)
                        smooth: true
                        opacity: win.sm(win.seg(38.3, 38.6)) * (1 - win.sm(win.seg(42.1, 42.4)))
                    }
                }

                // overview (Super + Tab)
                Image {
                    x: 176; y: 396; width: 1572; height: 284
                    source: win.live + "overview.png"
                    sourceClipRect: Qt.rect(176, 396, 1572, 284)
                    smooth: true
                    opacity: win.sm(win.seg(43.3, 43.65)) * (1 - win.sm(win.seg(46.9, 47.25)))
                    visible: opacity > 0.001
                    scale: win.lerp(1.05, 1, win.outCubic(win.seg(43.3, 43.8)))
                }

                // settings window (Super + I)
                Image {
                    x: 296; y: 106; width: 1390; height: 914
                    source: win.live + "settings.png"
                    sourceClipRect: Qt.rect(296, 106, 1390, 914)
                    smooth: true
                    opacity: win.sm(win.seg(47.8, 48.15))
                    visible: win.t > 47.75
                    scale: win.lerp(0.965, 1, win.outCubic(win.seg(47.8, 48.3)))
                }

                // spotlight: sidebar, then the colour themes
                Item {
                    id: spot
                    anchors.fill: parent
                    readonly property real k: win.inOut(win.seg(51.9, 53.2))
                    readonly property real rx: win.lerp(314, 636, k)
                    readonly property real ry: win.lerp(276, 538, k)
                    readonly property real rw: win.lerp(284, 1012, k)
                    readonly property real rh: win.lerp(700, 436, k)
                    opacity: 0.82 * win.env(49.5, 50.3, 54.5, 55.5)
                    visible: opacity > 0.001
                    Rectangle { x: 0; y: 0; width: 1920; height: spot.ry; color: "#04060d" }
                    Rectangle { x: 0; y: spot.ry + spot.rh; width: 1920; height: 1080 - spot.ry - spot.rh; color: "#04060d" }
                    Rectangle { x: 0; y: spot.ry; width: spot.rx; height: spot.rh; color: "#04060d" }
                    Rectangle { x: spot.rx + spot.rw; y: spot.ry; width: 1920 - spot.rx - spot.rw; height: spot.rh; color: "#04060d" }
                }
                Rectangle {
                    x: spot.rx - 3; y: spot.ry - 3
                    width: spot.rw + 6; height: spot.rh + 6
                    radius: 10
                    color: "transparent"
                    border.width: 2
                    border.color: win.gold
                    opacity: 0.8 * win.env(49.7, 50.4, 54.4, 55.2)
                    visible: opacity > 0.001
                }

                // the wallpaper changes: Settings repaints in the Keffiyeh colours
                Item {
                    id: wipe
                    readonly property real k: win.inOut(win.seg(57.5, 58.8))
                    width: 1920 * k
                    height: 1080
                    clip: true
                    visible: win.t > 57.5
                    Image {
                        width: 1920; height: 1080
                        source: win.live + "settings-keffiyeh.png"
                        smooth: true
                    }
                }
                Rectangle {
                    x: wipe.width - 40; width: 80; height: 1080
                    visible: wipe.k > 0 && wipe.k < 1
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#00F2B866" }
                        GradientStop { position: 0.5; color: "#aaF2B866" }
                        GradientStop { position: 0.53; color: "#ffFFF1D6" }
                        GradientStop { position: 0.56; color: "#aaF2B866" }
                        GradientStop { position: 1.0; color: "#00F2B866" }
                    }
                }
                Image {
                    width: 1920; height: 1080
                    source: win.live + "desktop-keffiyeh.png"
                    smooth: true
                    opacity: win.sm(win.seg(61.2, 61.9))
                    visible: win.t > 61.2
                }

                // ... and back to Night, opening from the bird in the middle
                Item {
                    id: iris
                    readonly property real r: 1180 * win.inOut(win.seg(62.5, 64.1))
                    readonly property real cx: 960
                    readonly property real cy: 545
                    anchors.fill: parent
                    visible: win.t > 62.5
                    Repeater {
                        model: 216
                        Item {
                            readonly property real yc: index * 5 + 2.5
                            readonly property real half: Math.sqrt(Math.max(0, iris.r * iris.r - (yc - iris.cy) * (yc - iris.cy)))
                            x: iris.cx - half
                            y: index * 5
                            width: 2 * half
                            height: 5
                            clip: true
                            visible: half > 0.5
                            Image {
                                x: -parent.x
                                y: -parent.y
                                width: 1920; height: 1080
                                source: win.live + "desktop-night.png"
                                smooth: true
                            }
                        }
                    }
                    QS.Shape {
                        anchors.fill: parent
                        visible: iris.r > 1 && iris.r < 1170
                        opacity: 1 - win.sm(win.seg(63.6, 64.1))
                        QS.ShapePath {
                            strokeColor: "#F2B866"
                            strokeWidth: 5
                            fillColor: "transparent"
                            PathAngleArc {
                                centerX: iris.cx; centerY: iris.cy
                                radiusX: iris.r; radiusY: iris.r
                                startAngle: 0; sweepAngle: 360
                            }
                        }
                    }
                }

                // the L bar: one shape, top bar + left rail
                QS.Shape {
                    id: lTrace
                    anchors.fill: parent
                    readonly property real p: win.inOut(win.seg(28.7, 30.0))
                    readonly property real l1: 1060 - 19
                    readonly property real l2: 1900 - 30
                    readonly property real d: p * (l1 + l2)
                    opacity: win.env(28.6, 28.8, 30.7, 31.5)
                    visible: opacity > 0.001
                    QS.ShapePath {
                        strokeColor: "#F2B866"
                        strokeWidth: 3
                        fillColor: "transparent"
                        capStyle: QS.ShapePath.RoundCap
                        joinStyle: QS.ShapePath.RoundJoin
                        startX: 30; startY: 1060
                        PathLine { x: 30; y: 1060 - Math.min(lTrace.d, lTrace.l1) }
                        PathLine { x: 30 + Math.max(0, lTrace.d - lTrace.l1); y: lTrace.d > lTrace.l1 ? 19 : 1060 - Math.min(lTrace.d, lTrace.l1) }
                    }
                }
            }

            // ---- screen-space captions for the desktop act
            Text {
                x: 78; y: 58
                text: "the Sunbird L bar: top bar and side rail in one shape"
                color: win.gold
                font.family: win.font
                font.pixelSize: 22
                font.weight: Font.Medium
                opacity: win.env(29.3, 29.8, 30.9, 31.5)
            }
            Caption {
                x: 140; y: 690
                fontFamily: win.font
                a: win.env(28.4, 29.1, 32.0, 32.6)
                kicker: "THE DESKTOP"
                lines: ["Hyprland that looks good", "and just works."]
                sub: "Without spending a weekend on config files."
            }
            Caption {
                x: 140; y: 742; width: 470
                fontFamily: win.font
                a: win.env(33.5, 34.1, 36.8, 37.3)
                kicker: "ONE SHELL"
                lines: ["Launcher"]
                sub: "Search and start any app."
            }
            Caption {
                x: 140; y: 742; width: 520
                fontFamily: win.font
                a: win.env(38.5, 39.1, 41.8, 42.3)
                kicker: "ONE SHELL"
                lines: ["Dashboard"]
                sub: "Weather, calendar, media and system usage."
            }
            Caption {
                x: 140; y: 742; width: 560
                fontFamily: win.font
                a: win.env(43.5, 44.1, 46.8, 47.3)
                kicker: "ONE SHELL"
                lines: ["Overview"]
                sub: "Every workspace at a glance."
                sub2: "Plus quick settings, notifications and clipboard history."
            }
            Caption {
                x: 760; y: 330; width: 900
                fontFamily: win.font
                a: win.env(50.1, 50.7, 51.6, 52.1)
                kicker: "SETTINGS"
                lines: ["A real Settings app."]
                sub: "Display, bars, colours, keybinds, power and more."
                sub2: "No config files to edit."
            }
            Caption {
                x: 560; y: 250; width: 1100
                fontFamily: win.font
                a: win.env(53.3, 53.9, 54.6, 55.3)
                kicker: "SETTINGS"
                lines: ["14 colour themes."]
                sub: "Four made for Sunbird, or colours from your wallpaper."
            }

            // lower third for the colours act
            Rectangle {
                y: 700; width: 1920; height: 380
                opacity: win.env(56.0, 56.6, 64.5, 65.3)
                visible: opacity > 0.001
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#00070b1d" }
                    GradientStop { position: 0.45; color: "#c8070b1d" }
                    GradientStop { position: 1.0; color: "#f0070b1d" }
                }
            }
            Caption {
                x: 140; y: 800; width: 1400
                fontFamily: win.font
                a: win.env(56.3, 56.9, 64.4, 65.2)
                kicker: "COLOURS"
                lines: ["Change the wallpaper."]
            }
            Text {
                x: 140; y: 905
                text: "The whole desktop follows."
                color: win.gold
                font.family: win.font
                font.pixelSize: 64
                style: Text.Raised
                styleColor: "#40000000"
                opacity: win.env(58.5, 59.1, 64.4, 65.2)
                transform: Translate { y: (1 - win.outCubic(win.seg(58.5, 59.2))) * 20 }
            }
            Text {
                x: 140; y: 995
                text: "Bar, menus, terminal and apps take their colours from it."
                color: win.muted
                font.family: win.font
                font.pixelSize: 29
                opacity: win.env(59.3, 59.9, 64.4, 65.2)
            }

            KeyCombo {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 930
                now: win.t
                fontFamily: win.font
                keys: ["Super", "Space"]
                tShow: 32.75; tPress1: 33.05; tPress2: 33.25; tHide: 36.85
            }
            KeyCombo {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 930
                now: win.t
                fontFamily: win.font
                keys: ["Super", "D"]
                tShow: 37.75; tPress1: 38.05; tPress2: 38.25; tHide: 41.85
            }
            KeyCombo {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 930
                now: win.t
                fontFamily: win.font
                keys: ["Super", "Tab"]
                tShow: 42.75; tPress1: 43.05; tPress2: 43.25; tHide: 46.85
            }
            KeyCombo {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 930
                now: win.t
                fontFamily: win.font
                keys: ["Super", "I"]
                tShow: 47.2; tPress1: 47.55; tPress2: 47.75; tHide: 49.3
            }
        }

        // ================================================== bar styles (64.8 - 73.1 s)
        Item {
            id: bars
            anchors.fill: parent
            visible: win.t > 64.75 && win.t < 73.15
            opacity: win.env(64.8, 65.6, 72.4, 73.1)

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#0d1534" }
                    GradientStop { position: 1.0; color: "#060917" }
                }
            }
            Stars { anchors.fill: parent; count: 110; seed: 3; now: win.t }
            RadialGlow { cx: 960; cy: 640; r: 900; c: "#3b4f9e"; opacity: 0.25 }

            Item {
                id: barsCard
                readonly property real sc: 1.35
                x: (1920 - 1004 * sc) / 2
                y: 372
                width: 1004 * sc
                height: 422 * sc
                transform: Scale {
                    origin.x: barsCard.width / 2; origin.y: barsCard.height / 2
                    xScale: win.lerp(0.965, 1.0, win.outCubic(win.seg(64.8, 65.9))) * win.lerp(1.0, 1.025, win.seg(66.0, 72.9))
                    yScale: xScale
                }
                Rectangle { x: -1; y: 10; width: parent.width + 2; height: parent.height + 4; radius: 24; color: "#55000000" }
                Rectangle { x: 4; y: 22; width: parent.width - 8; height: parent.height; radius: 24; color: "#33000000" }
                Image {
                    anchors.fill: parent
                    source: win.workUrl + "bars-empty.png"
                    smooth: true
                    mipmap: true
                }
                // cards appear one by one, on the music's eighth notes
                Repeater {
                    model: [[20, 18, 312, 188], [345, 18, 314, 188], [672, 18, 314, 188],
                            [20, 220, 312, 188], [345, 220, 314, 188], [672, 220, 314, 188]]
                    Item {
                        readonly property real rt: 65.625 + index * 0.3125
                        x: modelData[0] * barsCard.sc
                        y: modelData[1] * barsCard.sc
                        width: modelData[2] * barsCard.sc
                        height: modelData[3] * barsCard.sc
                        Image {
                            anchors.fill: parent
                            source: win.live + "settings-bars.png"
                            sourceClipRect: Qt.rect(modelData[0], modelData[1], modelData[2], modelData[3])
                            smooth: true
                            mipmap: true
                            opacity: win.sm(win.seg(parent.rt, parent.rt + 0.3))
                        }
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 2
                            radius: 16
                            color: "transparent"
                            border.width: 3
                            border.color: win.gold
                            opacity: 0.9 * win.env(parent.rt, parent.rt + 0.12, parent.rt + 0.3, parent.rt + 0.95)
                        }
                    }
                }
                Corners { anchors.fill: parent; r: 20; c: "#0b112a"; c2: "#070b1b" }
            }

            Caption {
                x: barsCard.x
                y: 128
                width: 1300
                fontFamily: win.font
                a: win.env(65.3, 65.9, 72.0, 72.7)
                kicker: "BARS"
                lines: ["Six bar styles."]
                sub: "Switch any time in Settings, without restarting."
            }
        }

        // ================================================== wallpapers (72.3 - 80.5 s)
        Item {
            id: wp
            anchors.fill: parent
            visible: win.t > 72.3 && win.t < 80.55
            opacity: win.sm(win.seg(72.4, 73.1)) * (1 - win.sm(win.seg(79.8, 80.5)))
            readonly property real k: win.inOut(win.seg(74.6, 75.7))

            Rectangle { anchors.fill: parent; color: "#0a0f24" }

            // cells: 720x405, gap 36
            readonly property var cells: [[222, 165], [978, 165], [222, 606], [978, 606]]

            Repeater {
                model: [
                    { name: "Night", note: "animated", kind: "night", t0: 75.15 },
                    { name: "Grove", note: "animated", kind: "grove", t0: 0 },
                    { name: "Glow", note: "", kind: "glow", t0: 75.3 },
                    { name: "Keffiyeh", note: "", kind: "keffiyeh", t0: 75.45 }
                ]
                Item {
                    id: card
                    readonly property bool hero: modelData.kind === "grove"
                    readonly property real appear: hero ? 1 : win.outCubic(win.seg(modelData.t0, modelData.t0 + 0.55))
                    readonly property real gx: wp.cells[index][0]
                    readonly property real gy: wp.cells[index][1]
                    x: hero ? win.lerp(0, gx, wp.k) : gx
                    y: hero ? win.lerp(0, gy, wp.k) : gy
                    width: hero ? win.lerp(1920, 720, wp.k) : 720
                    height: hero ? win.lerp(1080, 405, wp.k) : 405
                    opacity: appear
                    scale: hero ? 1 : win.lerp(0.92, 1, appear)
                    visible: opacity > 0.001
                    z: hero ? 2 : 1

                    Rectangle { x: 6; y: 14; width: parent.width - 12; height: parent.height; radius: 18; color: "#59000000"; visible: !card.hero || wp.k > 0.5 }
                    Image {
                        anchors.fill: parent
                        asynchronous: false
                        cache: modelData.kind === "glow" || modelData.kind === "keffiyeh"
                        smooth: true
                        mipmap: true
                        source: {
                            if (!wp.visible) return "";
                            switch (modelData.kind) {
                            case "grove": return win.workUrl + "grove/" + win.fr((win.t - 72.3) * 30, 299) + ".jpg";
                            case "night": return win.workUrl + "night/" + win.fr(360 + (win.t - 75.0) * 30, 599) + ".jpg";
                            case "glow": return win.walls + "sunbird-glow.png";
                            default: return win.walls + "sunbird-keffiyeh.png";
                            }
                        }
                    }
                    Rectangle {
                        anchors.fill: parent
                        color: "transparent"
                        radius: 18
                        border.width: 1
                        border.color: "#26ffffff"
                        opacity: card.hero ? wp.k : 1
                    }
                    Rectangle {
                        x: 18; y: parent.height - height - 18
                        width: tag.implicitWidth + 32
                        height: 44
                        radius: 22
                        color: "#c0070b1d"
                        opacity: card.hero ? win.sm(win.seg(75.6, 76.0)) : win.sm(win.seg(modelData.t0 + 0.3, modelData.t0 + 0.7))
                        Text {
                            id: tag
                            anchors.centerIn: parent
                            text: modelData.note.length ? modelData.name + "  ·  " + modelData.note : modelData.name
                            color: win.cream
                            font.family: win.font
                            font.pixelSize: 21
                            font.weight: Font.Medium
                        }
                    }
                    Corners { anchors.fill: parent; r: card.hero ? 18 * wp.k : 18; c: "#0a0f24" }
                }
            }

            // a scrim under the caption while Grove fills the screen
            Rectangle {
                width: 1920; height: 300
                z: 3
                opacity: 1 - wp.k
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#d80a0f24" }
                    GradientStop { position: 1.0; color: "#000a0f24" }
                }
            }
            Caption {
                x: 222; y: 40; width: 1500
                z: 4
                fontFamily: win.font
                titleSize: 50
                a: win.env(73.0, 73.6, 79.4, 80.0)
                kicker: "WALLPAPERS"
                lines: ["Drawn for Sunbird, still or animated."]
            }
        }

        // ================================================== installer (79.8 - 90.4 s)
        Item {
            id: inst
            anchors.fill: parent
            visible: win.t > 79.75 && win.t < 90.45
            opacity: win.sm(win.seg(79.8, 80.5)) * (1 - win.sm(win.seg(89.8, 90.4)))
            readonly property var starts: [80.0, 83.75, 86.875]

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#0b1230" }
                    GradientStop { position: 1.0; color: "#05070f" }
                }
            }
            Stars { anchors.fill: parent; count: 90; seed: 9; now: win.t }
            RadialGlow { cx: 1428; cy: 540; r: 700; c: "#3f63d8"; opacity: 0.3 }

            Repeater {
                model: ["installer-welcome.png", "installer-disks.png", "installer-drivers.png"]
                Item {
                    // the old screen is gone before the new one is half in (no double header)
                    readonly property real t0: inst.starts[index] + (index > 0 ? 0.22 : 0)
                    readonly property real a: win.outCubic(win.seg(t0, t0 + 0.55))
                    readonly property real d: index < 2 ? win.inOut(win.seg(inst.starts[index + 1], inst.starts[index + 1] + 0.25)) : 0
                    x: 995 + (1 - a) * 70 - d * 40
                    y: 63
                    width: 865
                    height: 955
                    opacity: a * (1 - d)
                    scale: win.lerp(0.97, 1, a) - 0.05 * d
                    visible: opacity > 0.001
                    Rectangle { x: 8; y: 18; width: parent.width - 16; height: parent.height; radius: 20; color: "#66000000" }
                    Image {
                        anchors.fill: parent
                        source: win.footage + modelData
                        sourceClipRect: Qt.rect(10, 10, 865, 955)
                        smooth: false
                    }
                }
            }

            Caption {
                x: 140; y: 300; width: 780
                fontFamily: win.font
                a: win.env(80.4, 81.0, 83.3, 83.8)
                kicker: "INSTALL"
                lines: ["One ISO.", "A guided installer."]
                sub: "Wi-Fi, keyboard, disk, drivers, time zone and account."
            }
            Caption {
                x: 140; y: 340; width: 780
                fontFamily: win.font
                a: win.env(84.0, 84.6, 86.5, 86.95)
                kicker: "INSTALL"
                lines: ["Next to Windows."]
                sub: "It can install beside Windows or another Linux on the same disk."
            }
            Caption {
                x: 140; y: 340; width: 780
                fontFamily: win.font
                a: win.env(87.1, 87.7, 89.6, 90.1)
                kicker: "INSTALL"
                lines: ["The right driver."]
                sub: "It finds your graphics card and offers the matching NVIDIA, AMD or Intel driver."
            }
            // the installer's eight steps, current one lit
            Row {
                x: 140; y: 760
                spacing: 14
                opacity: win.env(80.6, 81.2, 89.6, 90.1)
                readonly property int cur: win.t < 83.75 ? 0 : (win.t < 86.875 ? 3 : 4)
                Repeater {
                    model: 8
                    Rectangle {
                        width: index === parent.cur ? 42 : 14
                        height: 14
                        radius: 7
                        color: index === parent.cur ? win.gold : (index < parent.cur ? "#8091CEF5" : "#33B9C3E8")
                    }
                }
            }
        }

        // ================================================== end card (89.8 - 97.5 s)
        Item {
            id: endCard
            anchors.fill: parent
            visible: win.t > 89.75
            opacity: win.sm(win.seg(89.8, 90.5))

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#05070f" }
                    GradientStop { position: 0.55; color: "#0C132F" }
                    GradientStop { position: 1.0; color: "#2a1a3a" }
                }
            }
            Stars { anchors.fill: parent; count: 130; seed: 17; now: win.t }
            RadialGlow {
                cx: 960
                cy: win.lerp(1330, 1150, win.outCubic(win.seg(90.0, 97.0)))
                r: 980
                c: "#F2A65A"
                opacity: 0.55
            }
            RadialGlow { cx: 960; cy: 330; r: 330; c: "#F2B866"; opacity: 0.22 * win.sm(win.seg(90.2, 91.2)) }

            QS.Shape {
                anchors.fill: parent
                readonly property real k: win.outCubic(win.seg(90.0, 91.6))
                opacity: 0.7 * (1 - k)
                visible: k > 0 && k < 1
                QS.ShapePath {
                    strokeColor: "#F2B866"
                    strokeWidth: 3
                    fillColor: "transparent"
                    PathAngleArc {
                        centerX: 960; centerY: 330
                        radiusX: win.lerp(140, 520, win.outCubic(win.seg(90.0, 91.6)))
                        radiusY: radiusX
                        startAngle: 0; sweepAngle: 360
                    }
                }
            }
            Image {
                x: 770; y: 130; width: 380; height: 400
                source: win.workUrl + "bird-gold.png"
                smooth: true
                mipmap: true
                opacity: win.sm(win.seg(90.0, 90.6))
                scale: win.lerp(0.88, 1, win.outCubic(win.seg(90.0, 91.2)))
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 528
                spacing: 18
                Repeater {
                    model: ["S", "U", "N", "B", "I", "R", "D"]
                    Text {
                        readonly property real k: win.outCubic(win.seg(90.5 + index * 0.06, 91.0 + index * 0.06))
                        text: modelData
                        color: win.cream
                        font.family: win.font
                        font.pixelSize: 120
                        font.weight: Font.Medium
                        opacity: k
                        transform: Translate { y: (1 - k) * 26 }
                    }
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 690
                text: "عصفور الشمس الفلسطيني"
                color: win.gold
                font.family: win.font
                font.pixelSize: 42
                font.weight: Font.Medium
                opacity: win.outCubic(win.seg(91.0, 91.6))
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 772
                text: "Free and open source   ·   GPL-3.0"
                color: win.muted
                font.family: win.font
                font.pixelSize: 28
                opacity: win.outCubic(win.seg(91.4, 92.0))
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 838
                width: url.implicitWidth + 64
                height: 66
                radius: 33
                color: "#26F2B866"
                border.width: 1.5
                border.color: "#80F2B866"
                opacity: win.outCubic(win.seg(91.7, 92.3))
                Text {
                    id: url
                    anchors.centerIn: parent
                    text: "github.com/kopfror/Sunbird-dot"
                    color: win.cream
                    font.family: win.font
                    font.pixelSize: 32
                    font.weight: Font.Medium
                }
            }
        }

        // ================================================== global overlays
        // warm flash as the bird flies off and the desktop opens
        Rectangle {
            anchors.fill: parent
            color: "#FFF4E2"
            opacity: 0.94 * win.env(26.95, 27.5, 27.5, 28.4)
            visible: opacity > 0.001
        }
        Rectangle {
            anchors.fill: parent
            color: "black"
            opacity: win.sm(win.seg(96.5, 97.45))
            visible: opacity > 0.001
        }
    }

    // ------------------------------------------------------------ frame loop
    Timer {
        interval: 400
        running: true
        onTriggered: win.shoot()
    }

    function shoot() {
        if (listMode) {
            if (cursor >= frameList.length) { Qt.quit(); return; }
            frame = frameList[cursor];
        } else {
            if (cursor >= endFrame) { Qt.quit(); return; }
            frame = cursor;
        }
        Qt.callLater(function() {
            stage.grabToImage(function(res) {
                res.saveToFile(outDir + "/" + pad4(frame) + ".png");
                cursor++;
                win.shoot();
            });
        });
    }
}
