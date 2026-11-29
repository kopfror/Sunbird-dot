import QtQuick
import QtQuick.Window
import QtQuick.Shapes

// Sunbird promo video title cards and animated lower-third captions (original QML art).
// Uses pure QtQuick + Shapes + Canvas2D so it renders identically both headless
// (QT_QPA_PLATFORM=offscreen QT_SCALE_FACTOR=1) and on Wayland (QT_SCALE_FACTOR=0.8).
//
// Scenes:
//   intro  - Sunbird constellation & bird reveal, "SUNBIRD", tagline (opaque 1920x1080)
//   cap1   - Lower-third: "Your colours follow your wallpaper"        (RGBA alpha)
//   cap2   - Lower-third: "Six bar styles"                            (RGBA alpha)
//   cap3   - Lower-third: "Liquid glass & smooth motion"              (RGBA alpha)
//   cap4   - Lower-third: "Install in a few clicks"                   (RGBA alpha)
//   outro  - Dawn horizon, logo, GitHub URL, "Free and open source"   (opaque 1920x1080)
//
// Usage:
//   QT_QPA_PLATFORM=offscreen QT_SCALE_FACTOR=1 qml6 promo/cards.qml -- intro /tmp/out 105
//   QT_SCALE_FACTOR=0.8 qml6 promo/cards.qml -- cap1 /tmp/out 105
Window {
    id: win
    width: 1920
    height: 1080
    visible: true
    color: isCaption ? "transparent" : "#03040c"

    // Parse CLI arguments after "--": SCENE OUT_DIR FRAMES [SINGLE_FRAME_INDEX]
    readonly property var cliArgs: {
        const a = Qt.application.arguments;
        const sep = a.indexOf("--");
        return sep >= 0 ? a.slice(sep + 1) : a.slice(Math.max(0, a.length - 3));
    }
    readonly property string sceneName: cliArgs.length > 0 ? cliArgs[0] : "intro"
    readonly property string outDir: cliArgs.length > 1 ? cliArgs[1] : "/tmp/sunbird-cards"
    readonly property int frames: cliArgs.length > 2 ? (Number(cliArgs[2]) || 1) : 105
    readonly property int singleFrame: cliArgs.length > 3 ? Number(cliArgs[3]) : -1

    readonly property bool isCaption: sceneName === "cap1" || sceneName === "cap2"
                                   || sceneName === "cap3" || sceneName === "cap4"
    readonly property real fps: 30
    readonly property real totalSec: frames / fps
    property int frame: singleFrame >= 0 ? singleFrame : 0
    property real t: 0
    readonly property real progress: frames > 1 ? Math.min(1, frame / (frames - 1)) : 0

    readonly property url birdSrc: Qt.resolvedUrl("../assets/logo/sunbird-bird-256.png")

    // Load Rubik TTF directly (falls back to system fontconfig "Rubik")
    FontLoader {
        id: rubikLoader
        source: "file:///usr/share/fonts/TTF/Rubik%255Bwght%255D.ttf"
    }
    readonly property string fontName: rubikLoader.status === FontLoader.Ready ? rubikLoader.name : "Rubik"

    // Sunbird blue / amber brand palette
    readonly property color blueGlow: "#4d7cff"
    readonly property color blueBright: "#9cb8ff"
    readonly property color blueIce: "#dfe7ff"
    readonly property color amberBright: "#ffc27a"
    readonly property color amberWarm: "#f5b46e"
    readonly property color amberCream: "#fff1c9"
    readonly property color textPrimary: "#f2f5ff"
    readonly property color textMuted: "#b6c2e2"

    // Deterministic hash for organic star distribution (0..1)
    function hash01(seed) {
        const x = Math.sin(seed * 127.1 + 311.7) * 43758.5453123;
        return x - Math.floor(x);
    }

    // Easing & timing helpers
    function clamp01(v) { return Math.max(0, Math.min(1, v)); }
    function span(a, b) { return clamp01((t - a) / Math.max(0.0001, b - a)); }
    function easeOutCubic(v) { const u = 1 - clamp01(v); return 1 - u * u * u; }
    function easeInCubic(v) { const u = clamp01(v); return u * u * u; }
    function easeOutQuint(v) { const u = 1 - clamp01(v); return 1 - u * u * u * u * u; }

    // Reusable Canvas radial glow (works identically in offscreen software & Wayland GPU)
    component RadialGlow: Canvas {
        property color innerColor: "#444d7cff"
        property color midColor: "#00000000"
        property real midStop: 0.45
        property color outerColor: "#00000000"
        renderTarget: Canvas.Image
        onPaint: {
            const c = getContext("2d");
            c.clearRect(0, 0, width, height);
            c.save();
            c.translate(width / 2, height / 2);
            const r = Math.min(width, height) / 2;
            c.scale(width / (2 * r), height / (2 * r));
            const g = c.createRadialGradient(0, 0, 0, 0, 0, r);
            g.addColorStop(0.0, innerColor);
            g.addColorStop(midStop, midColor);
            g.addColorStop(1.0, outerColor);
            c.fillStyle = g;
            c.beginPath();
            c.arc(0, 0, r, 0, Math.PI * 2);
            c.fill();
            c.restore();
        }
        Component.onCompleted: requestPaint()
    }

    readonly property var captionData: ({
        cap1: {
            kicker: "DYNAMIC THEME",
            headline: "Your colours follow your wallpaper",
            detail: "Live Material 3 palette powered by matugen"
        },
        cap2: {
            kicker: "CUSTOM SHELL",
            headline: "Six bar styles",
            detail: "Sunbird L  ·  Kairos  ·  Shima  ·  QS Bar  ·  Python  ·  Sumi"
        },
        cap3: {
            kicker: "DESKTOP CRAFT",
            headline: "Liquid glass & smooth motion",
            detail: "Hyprland  ·  Quickshell  ·  frosted dashboard & lock screen"
        },
        cap4: {
            kicker: "READY TO BOOT",
            headline: "Install in a few clicks",
            detail: "Arch Linux live ISO with the graphical Sunbird installer"
        }
    })
    readonly property var activeCaption: captionData[sceneName] || captionData.cap1

    readonly property Item targetItem: sceneName === "intro" ? introScene
                                     : sceneName === "outro" ? outroScene
                                     : captionScene

    Timer {
        interval: 300
        running: true
        onTriggered: win.shoot()
    }

    function shoot() {
        t = frame / fps;
        targetItem.grabToImage(function(result) {
            const name = String(frame).padStart(4, "0") + ".png";
            result.saveToFile(outDir + "/" + name);
            if (singleFrame >= 0) {
                Qt.quit();
                return;
            }
            frame++;
            if (frame >= frames) {
                Qt.quit();
            } else {
                win.shoot();
            }
        });
    }

    // =========================================================================
    // 1. INTRO CARD (3.5 s default = 105 frames)
    // =========================================================================
    Item {
        id: introScene
        width: 1920
        height: 1080
        visible: win.sceneName === "intro"

        // Deep night sky gradient
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#03040c" }
                GradientStop { position: 0.52; color: "#0a1230" }
                GradientStop { position: 1.0; color: "#17224d" }
            }
        }

        // Soft diagonal milky-way nebula washes
        Item {
            anchors.fill: parent
            opacity: 0.58 + 0.08 * Math.sin(win.t * 1.4)
            Repeater {
                model: 7
                RadialGlow {
                    required property int index
                    x: -160 + index * 300
                    y: 640 - index * 105
                    width: 820
                    height: 540
                    innerColor: index % 3 === 0 ? "#2e5d6bd8"
                              : index % 3 === 1 ? "#248a5fc0"
                              : "#20d6966a"
                    midColor: "#0a4d7cff"
                    midStop: 0.48
                }
            }
        }

        // Warm amber & blue dawn glow emerging behind the bird
        RadialGlow {
            x: 960 - 540
            y: 360 - 340
            width: 1080
            height: 680
            opacity: 0.85 * win.easeOutCubic(win.span(0.45, 1.85))
            innerColor: "#42ffc27a"
            midColor: "#264d7cff"
            midStop: 0.36
        }

        // Organic twinkling, gently drifting starfield
        Item {
            anchors.fill: parent
            x: -14 * win.progress
            y: -6 * win.progress
            Repeater {
                model: 260
                Rectangle {
                    required property int index
                    readonly property real sx: win.hash01(index * 1.7 + 3.1)
                    readonly property real sy: win.hash01(index * 2.9 + 17.4)
                    readonly property real sz: win.hash01(index * 5.3 + 9.2)
                    x: sx * 1950
                    y: sy * 1090
                    width: index % 19 === 0 ? 3.2 : index % 5 === 0 ? 2.1 : 1.3
                    height: width
                    radius: width / 2
                    color: index % 11 === 0 ? "#ffe3b8" : index % 7 === 0 ? "#bcd0ff" : "white"
                    opacity: (0.24 + 0.62 * sz) * (0.48 + 0.52 * Math.sin(win.t * (1.8 + (index % 4) * 0.7) + sz * 6.28))
                }
            }
        }

        // Two subtle shooting stars
        Repeater {
            model: [
                { startT: 0.35, dur: 0.75, sx: 1640, sy: 120 },
                { startT: 1.75, dur: 0.75, sx: 680, sy: 95 }
            ]
            Item {
                required property var modelData
                readonly property real p: (win.t - modelData.startT) / modelData.dur
                visible: p >= 0 && p <= 1
                x: modelData.sx - p * 680
                y: modelData.sy + p * 240
                rotation: 160
                Rectangle {
                    width: 240
                    height: 2.5
                    radius: 1.25
                    opacity: Math.sin(Math.PI * parent.p) * 0.85
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#fff5dc" }
                        GradientStop { position: 0.35; color: "#b9ccff" }
                        GradientStop { position: 1.0; color: "#00ffffff" }
                    }
                }
            }
        }

        // Sunbird constellation + luminous bird reveal
        Item {
            id: introConstellation
            readonly property real boxSize: 420
            x: (1920 - boxSize) / 2
            y: 120
            width: boxSize
            height: boxSize

            readonly property var pts: ({
                beak: [0.07, 0.42], head: [0.36, 0.40], crown: [0.42, 0.33], chest: [0.44, 0.55],
                wb: [0.56, 0.36], w1: [0.72, 0.05], w2: [0.80, 0.20], w3: [0.77, 0.33], back: [0.66, 0.45],
                belly: [0.56, 0.68], tb: [0.55, 0.80], t1: [0.58, 0.96], t2: [0.70, 0.92]
            })
            readonly property var links: [
                ["beak", "head"], ["head", "crown"], ["crown", "wb"], ["wb", "w1"],
                ["w1", "w2"], ["w2", "w3"], ["w3", "back"], ["back", "belly"],
                ["head", "chest"], ["chest", "belly"], ["belly", "tb"], ["tb", "t1"], ["tb", "t2"]
            ]

            readonly property real drawP: win.easeOutCubic(win.span(0.10, 1.35))
            readonly property real birdReveal: win.easeOutCubic(win.span(0.65, 1.65))
            readonly property real glowPulse: 0.85 + 0.15 * Math.sin(win.t * 2.4)

            // Layered blue + amber backlight halo behind the bird
            RadialGlow {
                anchors.centerIn: parent
                width: 480
                height: 480
                opacity: 0.82 * introConstellation.birdReveal * introConstellation.glowPulse
                innerColor: "#66ffc27a"
                midColor: "#405c88ff"
                midStop: 0.34
            }

            // Sunbird silhouette emerging cleanly out of the constellation
            Image {
                source: win.birdSrc
                anchors.centerIn: parent
                width: introConstellation.boxSize
                height: introConstellation.boxSize
                sourceSize.width: 512
                sourceSize.height: 512
                smooth: true
                opacity: 0.88 * introConstellation.birdReveal
                scale: 0.94 + 0.06 * introConstellation.birdReveal
            }

            // Constellation lines drawing sequentially
            Repeater {
                model: introConstellation.links.length
                Shape {
                    required property int index
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    readonly property var a: introConstellation.pts[introConstellation.links[index][0]]
                    readonly property var b: introConstellation.pts[introConstellation.links[index][1]]
                    readonly property real segK: win.clamp01(introConstellation.drawP * introConstellation.links.length - index)
                    opacity: 0.82 - 0.34 * introConstellation.birdReveal
                    ShapePath {
                        strokeColor: index % 4 === 0 ? "#ffd49e" : "#b9ccff"
                        strokeWidth: 2.0
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        startX: a[0] * introConstellation.boxSize
                        startY: a[1] * introConstellation.boxSize
                        PathLine {
                            x: (a[0] + (b[0] - a[0]) * segK) * introConstellation.boxSize
                            y: (a[1] + (b[1] - a[1]) * segK) * introConstellation.boxSize
                        }
                    }
                }
            }

            // Constellation star vertices
            Repeater {
                model: Object.keys(introConstellation.pts)
                Item {
                    required property string modelData
                    required property int index
                    readonly property var pt: introConstellation.pts[modelData]
                    readonly property real appear: win.easeOutCubic(win.span(0.05 + index * 0.05, 0.35 + index * 0.05))
                    readonly property real tw: 0.65 + 0.35 * Math.sin(win.t * (2.5 + index % 3) + index)
                    x: pt[0] * introConstellation.boxSize
                    y: pt[1] * introConstellation.boxSize
                    opacity: appear
                    Rectangle {
                        anchors.centerIn: parent
                        width: 28; height: 28; radius: 14
                        color: index % 3 === 0 ? "#ffc27a" : "#4d7cff"
                        opacity: 0.28 * tw
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 11; height: 11; radius: 5.5
                        color: "#dce6ff"
                        opacity: 0.58 * tw
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 5; height: 5; radius: 2.5
                        color: "white"
                        opacity: tw
                    }
                }
            }
        }

        // Title block
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 590
            width: 1400
            height: 250

            // Animated blue-amber-blue accent divider
            readonly property real lineP: win.easeOutQuint(win.span(0.85, 1.65))
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 0
                width: 460 * parent.lineP
                height: 2.5
                radius: 1.25
                opacity: parent.lineP * 0.95
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "#004d7cff" }
                    GradientStop { position: 0.22; color: "#8aa8ff" }
                    GradientStop { position: 0.50; color: "#ffc27a" }
                    GradientStop { position: 0.78; color: "#8aa8ff" }
                    GradientStop { position: 1.0; color: "#004d7cff" }
                }
            }

            // "SUNBIRD" wordmark
            readonly property real titleP: win.easeOutCubic(win.span(0.95, 1.75))
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: 11
                y: 34 + 22 * (1 - parent.titleP)
                opacity: parent.titleP
                text: "SUNBIRD"
                color: win.textPrimary
                font.family: win.fontName
                font.pixelSize: 82
                font.weight: Font.Medium
                font.letterSpacing: 22
            }

            // Tagline
            readonly property real tagP: win.easeOutCubic(win.span(1.45, 2.20))
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 146 + 14 * (1 - parent.tagP)
                opacity: parent.tagP
                spacing: 18

                Text {
                    text: "Arch Linux"
                    color: win.textMuted
                    font.family: win.fontName
                    font.pixelSize: 27
                    font.weight: Font.Normal
                }
                Text {
                    text: "·"
                    color: win.amberBright
                    font.family: win.fontName
                    font.pixelSize: 27
                    font.weight: Font.Bold
                }
                Text {
                    text: "Hyprland"
                    color: win.textMuted
                    font.family: win.fontName
                    font.pixelSize: 27
                    font.weight: Font.Normal
                }
                Text {
                    text: "·"
                    color: win.amberBright
                    font.family: win.fontName
                    font.pixelSize: 27
                    font.weight: Font.Bold
                }
                Text {
                    text: "made in Palestine"
                    color: win.amberCream
                    font.family: win.fontName
                    font.pixelSize: 27
                    font.weight: Font.Medium
                }
            }
        }

        // Bottom atmospheric horizon wash
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 220
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#00000000" }
                GradientStop { position: 0.65; color: "#2822357a" }
                GradientStop { position: 1.0; color: "#4830438c" }
            }
        }

        // Gentle opening fade-in from black (0..0.28 s)
        Rectangle {
            anchors.fill: parent
            color: "#03040c"
            opacity: 1 - win.easeOutCubic(win.span(0.0, 0.28))
        }
    }

    // =========================================================================
    // 2. LOWER-THIRD CAPTION CARDS (cap1..cap4, RGBA transparent)
    // =========================================================================
    Item {
        id: captionScene
        width: 1920
        height: 1080
        visible: win.isCaption

        // Entrance 0..0.52 s, hold, exit last 0.55 s
        readonly property real enterP: win.easeOutQuint(win.span(0.02, 0.54))
        readonly property real exitP: win.easeInCubic(win.span(win.totalSec - 0.55, win.totalSec - 0.02))
        readonly property real visAlpha: win.clamp01(enterP * (1 - exitP))
        readonly property real slideX: -36 * (1 - enterP)
        readonly property real slideY: 12 * (1 - enterP) + 16 * exitP
        readonly property real barGrow: win.easeOutCubic(win.span(0.10, 0.58))
        readonly property real textP: win.easeOutCubic(win.span(0.14, 0.64))
        readonly property real shimmerX: -140 + 1040 * win.span(0.45, 2.55)

        Item {
            id: lowerThirdCard
            x: 72 + captionScene.slideX
            y: 1080 - 188 + captionScene.slideY
            width: Math.max(540, Math.min(940, contentRow.implicitWidth + 72))
            height: 122
            opacity: captionScene.visAlpha

            // Soft layered shadow (pure QML rounded rects, clean alpha)
            Rectangle {
                x: -6; y: 6
                width: parent.width + 12
                height: parent.height + 10
                radius: 26
                color: "#2a02040c"
            }
            Rectangle {
                x: -2; y: 4
                width: parent.width + 4
                height: parent.height + 4
                radius: 22
                color: "#4402040c"
            }

            // Frosted midnight glass pill
            Rectangle {
                id: cardBg
                anchors.fill: parent
                radius: 20
                clip: true
                border.width: 1.5
                border.color: "#789cb8ff"
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "#ea0b1228" }
                    GradientStop { position: 0.55; color: "#e0101a38" }
                    GradientStop { position: 1.0; color: "#d8151f40" }
                }

                // Subtle top highlight edge (inset inside rounded corners)
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18
                    anchors.topMargin: 1
                    height: 1.5
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#00ffc27a" }
                        GradientStop { position: 0.18; color: "#99ffc27a" }
                        GradientStop { position: 0.55; color: "#559cb8ff" }
                        GradientStop { position: 1.0; color: "#009cb8ff" }
                    }
                }

                // Warm amber-blue glow inside left corner
                RadialGlow {
                    x: -60; y: -35
                    width: 260; height: 200
                    opacity: 0.55
                    innerColor: "#48ffc27a"
                    midColor: "#244d7cff"
                    midStop: 0.52
                }

                // Gentle passing light sheen across the glass pill
                Rectangle {
                    x: captionScene.shimmerX
                    y: -30
                    width: 140
                    height: 185
                    rotation: 18
                    opacity: 0.11
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#00ffffff" }
                        GradientStop { position: 0.5; color: "#ffffffff" }
                        GradientStop { position: 1.0; color: "#00ffffff" }
                    }
                }
            }

            // Left amber-to-blue glowing accent bar
            Rectangle {
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                width: 5
                height: 76 * captionScene.barGrow
                radius: 2.5
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#ffc27a" }
                    GradientStop { position: 0.55; color: "#f5b46e" }
                    GradientStop { position: 1.0; color: "#6f8dff" }
                }
            }

            // Icon + text content
            Row {
                id: contentRow
                x: 40
                anchors.verticalCenter: parent.verticalCenter
                spacing: 20

                // Sunbird circular badge
                Rectangle {
                    width: 64
                    height: 64
                    radius: 32
                    anchors.verticalCenter: parent.verticalCenter
                    color: "#2e4d7cff"
                    border.width: 1.4
                    border.color: "#77ffc27a"

                    Image {
                        source: win.birdSrc
                        anchors.centerIn: parent
                        width: 40
                        height: 40
                        sourceSize.width: 96
                        sourceSize.height: 96
                        smooth: true
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    opacity: captionScene.textP

                    Text {
                        text: win.activeCaption.kicker
                        color: win.amberBright
                        font.family: win.fontName
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        font.letterSpacing: 2.8
                    }

                    Text {
                        text: win.activeCaption.headline
                        color: win.textPrimary
                        font.family: win.fontName
                        font.pixelSize: 31
                        font.weight: Font.Medium
                    }

                    Text {
                        text: win.activeCaption.detail
                        color: win.textMuted
                        font.family: win.fontName
                        font.pixelSize: 17
                        font.weight: Font.Normal
                    }
                }
            }
        }
    }

    // =========================================================================
    // 3. OUTRO CARD (4.0 s default = 120 frames)
    // =========================================================================
    Item {
        id: outroScene
        width: 1920
        height: 1080
        visible: win.sceneName === "outro"

        // Deep sky gradient
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#04050b" }
                GradientStop { position: 0.58; color: "#0a1024" }
                GradientStop { position: 1.0; color: "#131e42" }
            }
        }

        // Organic quiet twinkling stars above the horizon
        Repeater {
            model: 200
            Rectangle {
                required property int index
                readonly property real sx: win.hash01(index * 3.1 + 7.7)
                readonly property real sy: win.hash01(index * 4.7 + 19.3)
                readonly property real sz: win.hash01(index * 6.1 + 2.9)
                x: sx * 1920
                y: sy * 760
                width: index % 11 === 0 ? 2.6 : 1.4
                height: width
                radius: width / 2
                color: index % 9 === 0 ? "#ffe3b8" : "white"
                opacity: (0.16 + 0.48 * sz) * (0.55 + 0.45 * Math.sin(win.t * (1.7 + index % 3) + sz * 6.28))
            }
        }

        // Earth curvature & blue atmosphere rings (echoing Sunbird's rEFInd horizon)
        Repeater {
            model: [
                { g: 52, c: "#1c3a5bd9" },
                { g: 26, c: "#3c3a5bd9" },
                { g: 11, c: "#783a5bd9" },
                { g: 0,  c: "#ff06080f" }
            ]
            Shape {
                required property var modelData
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: -1
                    fillColor: modelData.c
                    PathAngleArc {
                        centerX: 960
                        centerY: 855 + 2600
                        radiusX: 2600 + modelData.g
                        radiusY: 2600 + modelData.g
                        startAngle: 0
                        sweepAngle: 360
                    }
                }
            }
        }

        // First light breaking along the horizon in warm amber
        readonly property real dawnP: win.easeOutCubic(win.span(0.10, 1.50))
        RadialGlow {
            x: 960 - 760
            y: 855 - 350
            width: 1520
            height: 700
            opacity: 0.35 + 0.65 * outroScene.dawnP
            innerColor: "#d4fff1c9"
            midColor: "#66ffc27a"
            midStop: 0.22
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 854
            width: 960 * outroScene.dawnP
            height: 2
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#00fff1c9" }
                GradientStop { position: 0.5; color: "#fff1c9" }
                GradientStop { position: 1.0; color: "#00fff1c9" }
            }
        }
        Rectangle {
            x: 960 - 5
            y: 855 - 5
            width: 10
            height: 10
            radius: 5
            color: "#fff6dc"
            opacity: outroScene.dawnP
        }

        // Faint woven keffiyeh band along the bottom edge (Sunbird signature)
        Canvas {
            x: 0; y: 1010; width: 1920; height: 70
            opacity: 0.14 * outroScene.dawnP
            onPaint: {
                const c = getContext("2d");
                c.clearRect(0, 0, width, height);
                c.fillStyle = "#c9d6ff";
                c.strokeStyle = "#c9d6ff";
                c.fillRect(0, 0, 1920, 3);
                c.fillRect(0, 8, 1920, 1.5);
                c.lineWidth = 1.5;
                const gx = 34, gy = 17;
                for (let row = 0; row < 3; row++) {
                    const y = 22 + row * gy;
                    const off = row % 2 ? gx / 2 : 0;
                    for (let x = off; x < 1920; x += gx) {
                        c.save();
                        c.translate(x, y);
                        c.rotate(-0.7);
                        c.beginPath();
                        c.ellipse(-5, -3.5, 10, 7);
                        c.fill();
                        c.restore();
                        if (row < 2) {
                            for (const d of [-1, 1]) {
                                for (let k = 0; k < 3; k++) {
                                    const t1 = (k + 0.2) / 3;
                                    const t2 = (k + 0.75) / 3;
                                    c.beginPath();
                                    c.moveTo(x + d * gx / 2 * t1, y + gy * t1);
                                    c.lineTo(x + d * gx / 2 * t2, y + gy * t2);
                                    c.stroke();
                                }
                            }
                        }
                    }
                }
            }
            Component.onCompleted: requestPaint()
        }

        // Centered outro logo, repo URL, and open-source tagline
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 145
            width: 1200
            height: 620

            readonly property real logoP: win.easeOutCubic(win.span(0.15, 0.95))
            readonly property real nameP: win.easeOutCubic(win.span(0.45, 1.15))
            readonly property real urlP: win.easeOutCubic(win.span(0.85, 1.55))
            readonly property real subP: win.easeOutCubic(win.span(1.25, 1.90))

            // Bird emblem + soft blue/amber halo + fine constellation ring
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 0 + 18 * (1 - parent.logoP) + 4 * Math.sin(win.t * 1.8)
                width: 260
                height: 260
                opacity: parent.logoP

                RadialGlow {
                    anchors.centerIn: parent
                    width: 380
                    height: 380
                    innerColor: "#58ffc27a"
                    midColor: "#384d7cff"
                    midStop: 0.36
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 228
                    height: 228
                    radius: 114
                    color: "#220a122a"
                    border.width: 1.5
                    border.color: "#669cb8ff"
                }

                Image {
                    source: win.birdSrc
                    anchors.centerIn: parent
                    width: 186
                    height: 186
                    sourceSize.width: 256
                    sourceSize.height: 256
                    smooth: true
                }
            }

            // "SUNBIRD"
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: 9
                y: 288 + 16 * (1 - parent.nameP)
                opacity: parent.nameP
                text: "SUNBIRD"
                color: win.textPrimary
                font.family: win.fontName
                font.pixelSize: 64
                font.weight: Font.Medium
                font.letterSpacing: 18
            }

            // GitHub repository pill
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 394 + 16 * (1 - parent.urlP)
                width: urlText.implicitWidth + 72
                height: 64
                radius: 32
                opacity: parent.urlP
                color: "#cc0d142a"
                border.width: 1.5
                border.color: "#88ffc27a"

                Text {
                    id: urlText
                    anchors.centerIn: parent
                    text: "github.com/kopfror/Sunbird-dot"
                    color: win.amberCream
                    font.family: win.fontName
                    font.pixelSize: 28
                    font.weight: Font.Medium
                    font.letterSpacing: 0.5
                }
            }

            // "Free and open source"
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 486 + 12 * (1 - parent.subP)
                opacity: parent.subP
                text: "Free and open source"
                color: win.textMuted
                font.family: win.fontName
                font.pixelSize: 24
                font.weight: Font.Normal
                font.letterSpacing: 1.2
            }
        }

        // Smooth fade to black on the final 0.45 s
        Rectangle {
            anchors.fill: parent
            color: "#03040c"
            opacity: win.easeInCubic(win.span(win.totalSec - 0.45, win.totalSec))
        }
    }
}
