import QtQuick
import QtQuick.Window
import QtQuick.Shapes

// Sunbird release trailer — Carbon edition (56.0 s, 1920x1080, 30 fps, 1680 frames).
// Uses ONLY real Sunbird desktop screenshots, real live wallpaper videos,
// real installer captures, and official Sunbird logos & wallpapers.
//
// Usage:
//   QT_QPA_PLATFORM=offscreen QT_SCALE_FACTOR=1 qml6 promo/trailer-carbon.qml -- OUT_DIR LIVE_DIR [START_FRAME] [END_FRAME]
//   QT_QPA_PLATFORM=offscreen QT_SCALE_FACTOR=1 qml6 promo/trailer-carbon.qml -- OUT_DIR LIVE_DIR @45,225,390
Window {
    id: win
    width: 1920
    height: 1080
    visible: true
    color: "#060a1d"

    // ---- CLI arguments ------------------------------------------------------
    readonly property var cliArgs: {
        const a = Qt.application.arguments;
        const sep = a.indexOf("--");
        return sep >= 0 ? a.slice(sep + 1) : [];
    }
    readonly property string outDir: cliArgs.length > 0 ? cliArgs[0] : "/tmp/sunbird-trailer-carbon-frames"
    readonly property string liveDir: cliArgs.length > 1 ? cliArgs[1] : ""
    readonly property string argStart: cliArgs.length > 2 ? cliArgs[2] : "0"
    readonly property string argEnd: cliArgs.length > 3 ? cliArgs[3] : "1680"

    readonly property bool listMode: argStart.indexOf("@") === 0
    readonly property var frameList: {
        if (!listMode) return [];
        return argStart.slice(1).split(",").map(function(s) { return Number(s); }).filter(function(n) { return !isNaN(n); });
    }
    readonly property int startFrame: listMode ? 0 : (Number(argStart) || 0)
    readonly property int endFrame: listMode ? frameList.length : (Number(argEnd) || 1680)

    readonly property real fps: 30.0
    readonly property int totalFrames: 1680
    readonly property real totalSec: totalFrames / fps

    property int cursor: startFrame
    property int frame: listMode ? (frameList.length > 0 ? frameList[0] : 0) : startFrame
    property real t: frame / fps

    // ---- Font & Brand Palette -----------------------------------------------
    FontLoader {
        id: rubikLoader
        source: Qt.resolvedUrl("footage/rubik.ttf")
    }
    readonly property string fontName: rubikLoader.status === FontLoader.Ready ? rubikLoader.name : "Rubik"

    readonly property color colSkyDeep: "#05091a"
    readonly property color colNavy: "#0C132F"
    readonly property color colNavyMid: "#131e47"
    readonly property color colBlue: "#91cef5"
    readonly property color colAmber: "#f2b866"
    readonly property color colText: "#eef1ff"
    readonly property color colSoftText: "#bdcae8"

    // ---- Real Sunbird Assets ------------------------------------------------
    readonly property url imgDesktopNight: Qt.resolvedUrl("footage/desktop-night.png")
    readonly property url imgDesktopKeff: Qt.resolvedUrl("footage/desktop-keffiyeh.png")
    readonly property url imgLauncher: Qt.resolvedUrl("footage/launcher.png")
    readonly property url imgDashboard: Qt.resolvedUrl("footage/dashboard.png")
    readonly property url imgSettings: Qt.resolvedUrl("footage/settings.png")
    readonly property url imgSettingsKeff: Qt.resolvedUrl("footage/settings-keffiyeh.png")
    readonly property url imgOverview: Qt.resolvedUrl("footage/overview.png")

    readonly property url imgInstWelcome: Qt.resolvedUrl("footage/installer-welcome.png")
    readonly property url imgInstDisks: Qt.resolvedUrl("footage/installer-disks.png")
    readonly property url imgInstDrivers: Qt.resolvedUrl("footage/installer-drivers.png")

    readonly property url imgWallNight: Qt.resolvedUrl("../assets/wallpapers/sunbird-night.png")
    readonly property url imgWallKeff: Qt.resolvedUrl("../assets/wallpapers/sunbird-keffiyeh.png")
    readonly property url imgWallGrove: Qt.resolvedUrl("../assets/wallpapers/sunbird-grove.png")
    readonly property url imgWallGlow: Qt.resolvedUrl("../assets/wallpapers/sunbird-glow.png")

    readonly property url imgLogoMono: Qt.resolvedUrl("../assets/logo/sunbird-mono-512.png")
    readonly property url imgBird: Qt.resolvedUrl("../assets/logo/sunbird-bird-256.png")

    // ---- Math & Easing Helpers ----------------------------------------------
    function clamp01(v) { return Math.max(0, Math.min(1, v)); }
    function span(a, b) { return clamp01((t - a) / Math.max(0.0001, b - a)); }
    function lerp(a, b, p) { return a + (b - a) * p; }
    function easeOutCubic(v) { const u = 1 - clamp01(v); return 1 - u * u * u; }
    function easeInCubic(v) { const u = clamp01(v); return u * u * u; }
    function easeOutQuint(v) { const u = 1 - clamp01(v); return 1 - u * u * u * u * u; }
    function easeInOutCubic(v) {
        const x = clamp01(v);
        return x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2;
    }
    function sceneEnvelope(startSec, endSec, fadeInSec, fadeOutSec) {
        const fi = easeOutCubic(span(startSec, startSec + fadeInSec));
        const fo = 1 - easeInCubic(span(endSec - fadeOutSec, endSec));
        return clamp01(Math.min(fi, fo));
    }
    function hash01(seed) {
        const x = Math.sin(seed * 127.1 + 311.7) * 43758.5453123;
        return x - Math.floor(x);
    }
    function pad4(n) {
        return String(Math.max(0, Math.floor(n))).padStart(4, "0");
    }

    // ---- Reusable Soft Radial Glow (Canvas2D, software/GPU identical) -------
    component RadialGlow: Canvas {
        property color innerColor: "#4091cef5"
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

    // ---- Reusable Top Scene Header (strictly y: 38..162, never overlaps UI) -
    component SceneHeader: Item {
        property string kickerText: ""
        property string headlineText: ""
        property real startSec: 0
        property real endSec: 5
        property color accentColor: win.colBlue

        readonly property real kickIn: win.easeOutQuint(win.span(startSec + 0.06, startSec + 0.62))
        readonly property real headIn: win.easeOutQuint(win.span(startSec + 0.16, startSec + 0.78))
        readonly property real fadeOut: 1 - win.easeInCubic(win.span(endSec - 0.45, endSec))

        x: 0; y: 36
        width: 1920; height: 136

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 8 + 10 * (1 - parent.kickIn)
            spacing: 16
            opacity: parent.kickIn * parent.fadeOut

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 36; height: 2; radius: 1
                color: accentColor
                opacity: 0.75
            }
            Text {
                text: kickerText
                color: accentColor
                font.family: win.fontName
                font.pixelSize: 22
                font.weight: Font.Bold
                font.letterSpacing: 4.2
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 36; height: 2; radius: 1
                color: accentColor
                opacity: 0.75
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 50 + 14 * (1 - parent.headIn)
            opacity: parent.headIn * parent.fadeOut
            text: headlineText
            color: win.colText
            font.family: win.fontName
            font.pixelSize: 52
            font.weight: Font.Medium
            font.letterSpacing: -0.4
        }
    }

    // ---- Reusable Tactile Shortcut Keycaps (strictly y >= 946) --------------
    component ShortcutRow: Row {
        property string firstKey: "Super"
        property string secondKey: "Space"
        property color accentColor: win.colBlue
        property real pulse: 0.0

        anchors.horizontalCenter: parent.horizontalCenter
        y: 946
        spacing: 16

        Rectangle {
            width: key1Text.implicitWidth + 46
            height: 54
            radius: 14
            color: "#dd0C132F"
            border.width: 1.6
            border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.55 + 0.45 * pulse)
            scale: 1.0 - 0.03 * pulse

            Rectangle {
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.margins: 2; height: 5; radius: 4
                color: "#4402040c"
            }
            Text {
                id: key1Text
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -1
                text: firstKey
                color: win.colText
                font.family: win.fontName
                font.pixelSize: 24
                font.weight: Font.Medium
                font.letterSpacing: 0.4
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "+"
            color: win.colAmber
            font.family: win.fontName
            font.pixelSize: 28
            font.weight: Font.Bold
        }

        Rectangle {
            width: key2Text.implicitWidth + 48
            height: 54
            radius: 14
            color: "#dd0C132F"
            border.width: 1.6
            border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.55 + 0.45 * pulse)
            scale: 1.0 - 0.03 * pulse

            Rectangle {
                anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.margins: 2; height: 5; radius: 4
                color: "#4402040c"
            }
            Text {
                id: key2Text
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -1
                text: secondKey
                color: win.colText
                font.family: win.fontName
                font.pixelSize: 24
                font.weight: Font.Medium
                font.letterSpacing: 0.4
            }
        }
    }

    // ---- Reusable Centered Bottom Callout Pill (strictly y >= 948) ----------
    component CalloutPill: Rectangle {
        property string labelText: ""
        property color accentColor: win.colBlue

        anchors.horizontalCenter: parent.horizontalCenter
        y: 948
        width: pillRow.implicitWidth + 52
        height: 52
        radius: 26
        color: "#d80C132F"
        border.width: 1.5
        border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.55)

        Row {
            id: pillRow
            anchors.centerIn: parent
            spacing: 14

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 9; height: 9; radius: 4.5
                color: accentColor
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: labelText
                color: win.colText
                font.family: win.fontName
                font.pixelSize: 24
                font.weight: Font.Normal
                font.letterSpacing: 0.2
            }
        }
    }

    // ---- Reusable Obsidian Display Frame for Real Screenshots ---------------
    component ObsidianFrame: Item {
        id: frameRoot
        property url imageSource: ""
        property real zoomScale: 1.0
        property real focusX: 0.5
        property real focusY: 0.5
        property real cornerRadius: 22
        property real bezelPad: 9
        property color bezelColor: "#080e24"
        property color rimColor: "#5891cef5"
        property bool cacheImage: true

        // Optional explicit top-aligned pan mode (used for portrait installer captures)
        property bool topCropMode: false
        property real sourceAspect: 16.0 / 9.0
        property real topCropOffsetY: 0.0
        property real bottomVignetteHeight: 0.0

        // Optional left-to-right wipe reveal
        property url wipeSource: ""
        property real wipeProgress: 0.0
        property color wipeGlowColor: win.colAmber

        readonly property real innerW: Math.max(1, frameRoot.width - frameRoot.bezelPad * 2)
        readonly property real innerH: Math.max(1, frameRoot.height - frameRoot.bezelPad * 2)
        readonly property real innerR: Math.max(6, frameRoot.cornerRadius - frameRoot.bezelPad)

        // Multi-layer soft elevation drop shadow
        Rectangle {
            x: -22; y: 14; width: frameRoot.width + 44; height: frameRoot.height + 40
            radius: frameRoot.cornerRadius + 22
            color: "#2202040d"
        }
        Rectangle {
            x: -10; y: 12; width: frameRoot.width + 20; height: frameRoot.height + 24
            radius: frameRoot.cornerRadius + 10
            color: "#4002040d"
        }
        Rectangle {
            x: -3; y: 8; width: frameRoot.width + 6; height: frameRoot.height + 12
            radius: frameRoot.cornerRadius + 3
            color: "#5c02040d"
        }

        // Outer obsidian bezel
        Rectangle {
            anchors.fill: parent
            radius: frameRoot.cornerRadius
            color: frameRoot.bezelColor
        }

        // Clipped inner screen viewport
        Item {
            id: vp
            x: frameRoot.bezelPad
            y: frameRoot.bezelPad
            width: frameRoot.innerW
            height: frameRoot.innerH
            clip: true

            readonly property real dispW: frameRoot.innerW * frameRoot.zoomScale
            readonly property real dispH: frameRoot.topCropMode
                ? (dispW / frameRoot.sourceAspect)
                : (frameRoot.innerH * frameRoot.zoomScale)
            readonly property real imgX: frameRoot.topCropMode
                ? ((frameRoot.innerW - dispW) / 2)
                : Math.max(frameRoot.innerW - dispW, Math.min(0, frameRoot.innerW * (0.5 - frameRoot.focusX * frameRoot.zoomScale)))
            readonly property real imgY: frameRoot.topCropMode
                ? frameRoot.topCropOffsetY
                : Math.max(frameRoot.innerH - dispH, Math.min(0, frameRoot.innerH * (0.5 - frameRoot.focusY * frameRoot.zoomScale)))

            Rectangle { anchors.fill: parent; color: "#090f24" }

            Image {
                x: vp.imgX
                y: vp.imgY
                width: vp.dispW
                height: vp.dispH
                source: frameRoot.imageSource
                fillMode: Image.PreserveAspectCrop
                smooth: true
                mipmap: true
                asynchronous: false
                cache: frameRoot.cacheImage
            }

            // Optional secondary image wipe reveal
            Item {
                visible: frameRoot.wipeSource !== "" && frameRoot.wipeProgress > 0.001
                x: 0; y: 0
                width: frameRoot.innerW * win.clamp01(frameRoot.wipeProgress)
                height: frameRoot.innerH
                clip: true

                Image {
                    x: vp.imgX
                    y: vp.imgY
                    width: vp.dispW
                    height: vp.dispH
                    source: frameRoot.wipeSource
                    fillMode: Image.PreserveAspectCrop
                    smooth: true
                    mipmap: true
                    asynchronous: false
                    cache: frameRoot.cacheImage
                }
            }

            // Luminous seam along wipe frontier
            Item {
                readonly property real wp: win.clamp01(frameRoot.wipeProgress)
                visible: frameRoot.wipeSource !== "" && wp > 0.004 && wp < 0.996
                x: frameRoot.innerW * wp - 36
                y: 0
                width: 72
                height: frameRoot.innerH
                opacity: Math.sin(Math.PI * wp)

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#00000000" }
                        GradientStop { position: 0.44; color: Qt.rgba(frameRoot.wipeGlowColor.r, frameRoot.wipeGlowColor.g, frameRoot.wipeGlowColor.b, 0.38) }
                        GradientStop { position: 0.50; color: "#f2fff6df" }
                        GradientStop { position: 0.56; color: Qt.rgba(frameRoot.wipeGlowColor.r, frameRoot.wipeGlowColor.g, frameRoot.wipeGlowColor.b, 0.38) }
                        GradientStop { position: 1.0; color: "#00000000" }
                    }
                }
            }

            // Optional soft bottom vignette (smoothly blends tall terminal captures into bottom bezel)
            Rectangle {
                visible: frameRoot.bottomVignetteHeight > 0
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: frameRoot.bottomVignetteHeight
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#000b1024" }
                    GradientStop { position: 1.0; color: "#f4080e24" }
                }
            }

            // Antialiased rounded inner-corner fillets
            Canvas {
                anchors.fill: parent
                renderTarget: Canvas.Image
                onPaint: {
                    const c = getContext("2d");
                    const w = width, h = height, r = frameRoot.innerR;
                    c.clearRect(0, 0, w, h);
                    c.fillStyle = frameRoot.bezelColor;
                    c.beginPath(); c.moveTo(0, 0); c.lineTo(r, 0); c.arcTo(0, 0, 0, r, r); c.closePath(); c.fill();
                    c.beginPath(); c.moveTo(w, 0); c.lineTo(w - r, 0); c.arcTo(w, 0, w, r, r); c.closePath(); c.fill();
                    c.beginPath(); c.moveTo(w, h); c.lineTo(w - r, h); c.arcTo(w, h, w, h - r, r); c.closePath(); c.fill();
                    c.beginPath(); c.moveTo(0, h); c.lineTo(r, h); c.arcTo(0, h, 0, h - r, r); c.closePath(); c.fill();
                }
                Component.onCompleted: requestPaint()
            }
        }

        // Inner screen border & outer luminous rim
        Rectangle {
            x: frameRoot.bezelPad; y: frameRoot.bezelPad
            width: frameRoot.innerW; height: frameRoot.innerH
            radius: frameRoot.innerR
            color: "transparent"
            border.width: 1
            border.color: "#22ffffff"
        }
        Rectangle {
            anchors.fill: parent
            radius: frameRoot.cornerRadius
            color: "transparent"
            border.width: 1.6
            border.color: frameRoot.rimColor
        }
        Rectangle {
            anchors.top: parent.top
            anchors.topMargin: 1
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width * 0.58
            height: 1.5
            opacity: 0.65
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#00ffffff" }
                GradientStop { position: 0.5; color: "#d8ffffff" }
                GradientStop { position: 1.0; color: "#00ffffff" }
            }
        }
    }

    // ---- Frame Capture Loop -------------------------------------------------
    Timer {
        interval: 250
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
        t = frame / fps;
        Qt.callLater(function() {
            stage.grabToImage(function(res) {
                res.saveToFile(outDir + "/" + pad4(frame) + ".png");
                cursor++;
                if ((listMode && cursor >= frameList.length) || (!listMode && cursor >= endFrame)) {
                    Qt.quit();
                } else {
                    win.shoot();
                }
            });
        });
    }

    // =========================================================================
    // MAIN 1920x1080 STAGE
    // =========================================================================
    Item {
        id: stage
        width: 1920
        height: 1080

        // ---- Persistent Night-to-Dawn Atmospheric Canvas --------------------
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#05091a" }
                GradientStop { position: 0.55; color: "#0C132F" }
                GradientStop { position: 1.0; color: "#14204c" }
            }
        }

        // Warmth bloom during Living Colours (23..29.5s), Grove Live (38..43.5s), and End Card (50..56s)
        readonly property real warmBloom: Math.max(
            win.easeInOutCubic(win.span(23.0, 24.8)) * (1 - win.easeInOutCubic(win.span(28.8, 30.0))),
            win.easeInOutCubic(win.span(38.0, 39.2)) * (1 - win.easeInOutCubic(win.span(42.8, 44.0))),
            win.easeOutCubic(win.span(50.0, 52.0))
        )

        RadialGlow {
            x: 120 + 80 * Math.sin(win.t * 0.16)
            y: -160 + 35 * Math.cos(win.t * 0.13)
            width: 1360; height: 900
            opacity: 0.50 - 0.18 * stage.warmBloom
            innerColor: "#3491cef5"
            midColor: "#144d7cff"
            midStop: 0.44
        }
        RadialGlow {
            x: 700 - 70 * Math.sin(win.t * 0.12)
            y: 340 + 30 * Math.cos(win.t * 0.15)
            width: 1280; height: 840
            opacity: 0.34
            innerColor: "#2691cef5"
            midColor: "#0e0C132F"
            midStop: 0.46
        }
        RadialGlow {
            x: 960 - 720
            y: 540 - 460
            width: 1440; height: 920
            opacity: 0.10 + 0.50 * stage.warmBloom
            innerColor: "#3ef2b866"
            midColor: "#16f2b866"
            midStop: 0.42
        }

        // Subtle twinkling starfield (kept inside inner sky with gentle drift)
        readonly property real starAlpha: {
            const introWeight = 1 - win.easeInOutCubic(win.span(5.0, 6.2));
            const outroWeight = win.easeInOutCubic(win.span(49.5, 51.0));
            return 0.22 + 0.78 * Math.max(introWeight, outroWeight);
        }
        Item {
            anchors.fill: parent
            opacity: stage.starAlpha
            Repeater {
                model: 240
                Rectangle {
                    required property int index
                    readonly property real sx: win.hash01(index * 1.91 + 5.3)
                    readonly property real sy: win.hash01(index * 3.17 + 11.8)
                    readonly property real sz: win.hash01(index * 4.73 + 2.9)
                    x: 24 + sx * 1872
                    y: 20 + sy * 1040
                    width: index % 17 === 0 ? 3.0 : index % 5 === 0 ? 2.0 : 1.3
                    height: width
                    radius: width / 2
                    color: index % 9 === 0 ? "#ffe5bf" : index % 6 === 0 ? "#bee2ff" : "#eef1ff"
                    opacity: (0.22 + 0.68 * sz) * (0.50 + 0.50 * Math.sin(win.t * (1.4 + (index % 5) * 0.4) + sz * 6.283))
                }
            }
        }

        // =====================================================================
        // SCENE 1: INTRO (0.0 – 5.5 s, frames 0 – 165)
        // Palestinian sunbird above (y: 186..374), clear centered lines below (y >= 468).
        // Zero text overlapping any image.
        // =====================================================================
        Item {
            id: sceneIntro
            anchors.fill: parent
            visible: win.t < 5.8
            readonly property real sceneOut: 1 - win.easeInCubic(win.span(4.95, 5.55))
            readonly property real birdIn: win.easeOutQuint(win.span(0.20, 1.35))
            opacity: sceneOut

            // Luminescent aura & Palestinian sunbird silhouette in upper sky (y: 184..376)
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 184 + 18 * (1 - sceneIntro.birdIn) + 4 * Math.sin(win.t * 1.6)
                width: 192; height: 192
                opacity: sceneIntro.birdIn
                scale: 0.90 + 0.10 * sceneIntro.birdIn

                RadialGlow {
                    anchors.centerIn: parent
                    width: 440; height: 360
                    innerColor: "#5891cef5"
                    midColor: "#1e4d7cff"
                    outerColor: "#004d7cff"
                    midStop: 0.44
                }

                Image {
                    source: win.imgBird
                    anchors.fill: parent
                    sourceSize.width: 256; sourceSize.height: 256
                    smooth: true
                    mipmap: true
                }
            }

            // Subtle horizontal accent rule between bird zone and typography zone (y: 424)
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 424
                width: 140 * sceneIntro.birdIn
                height: 2; radius: 1
                opacity: 0.55
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "#0091cef5" }
                    GradientStop { position: 0.5; color: "#91cef5" }
                    GradientStop { position: 1.0; color: "#0091cef5" }
                }
            }

            // Beat 1 (0.35 – 2.85 s): Origin & foundation
            Item {
                anchors.fill: parent
                readonly property real pIn: win.easeOutQuint(win.span(0.35, 1.15))
                readonly property real pOut: 1 - win.easeInCubic(win.span(2.35, 2.88))
                opacity: pIn * pOut

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 468 + 16 * (1 - parent.pIn)
                    text: "Inspired by the Palestinian sunbird."
                    color: win.colText
                    font.family: win.fontName
                    font.pixelSize: 58
                    font.weight: Font.Medium
                    font.letterSpacing: -0.4
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 556 + 14 * (1 - parent.pIn)
                    text: "Built on Arch Linux and Hyprland."
                    color: win.colBlue
                    font.family: win.fontName
                    font.pixelSize: 33
                    font.weight: Font.Light
                    font.letterSpacing: 0.3
                }
            }

            // Beat 2 (2.90 – 5.45 s): Introduction
            Item {
                anchors.fill: parent
                readonly property real pIn: win.easeOutQuint(win.span(2.90, 3.65))
                readonly property real pOut: 1 - win.easeInCubic(win.span(4.90, 5.48))
                opacity: pIn * pOut

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 464 + 16 * (1 - parent.pIn)
                    spacing: 0
                    Text {
                        text: "Meet "
                        color: win.colText
                        font.family: win.fontName
                        font.pixelSize: 66
                        font.weight: Font.Light
                        font.letterSpacing: -0.5
                    }
                    Text {
                        text: "Sunbird."
                        color: win.colBlue
                        font.family: win.fontName
                        font.pixelSize: 66
                        font.weight: Font.Medium
                        font.letterSpacing: -0.5
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 562 + 14 * (1 - parent.pIn)
                    text: "A complete desktop, ready from day one."
                    color: win.colAmber
                    font.family: win.fontName
                    font.pixelSize: 33
                    font.weight: Font.Light
                    font.letterSpacing: 0.3
                }
            }

            // Opening fade from deep night
            Rectangle {
                anchors.fill: parent
                color: "#040716"
                opacity: 1 - win.easeOutCubic(win.span(0.0, 0.65))
            }
        }

        // =====================================================================
        // SCENE 2: THE DESKTOP (5.5 – 10.5 s, frames 165 – 315)
        // Real desktop-night.png in 16:9 ObsidianFrame + centered callout pill
        // =====================================================================
        Item {
            id: sceneDesktop
            anchors.fill: parent
            visible: win.t >= 5.3 && win.t <= 10.8
            readonly property real alpha: win.sceneEnvelope(5.5, 10.5, 0.55, 0.50)
            readonly property real enterP: win.easeOutQuint(win.span(5.5, 6.45))
            readonly property real pushP: win.easeInOutCubic(win.span(5.6, 10.4))

            SceneHeader {
                kickerText: "THE DESKTOP"
                headlineText: "One calm shell that stays out of your way."
                startSec: 5.5; endSec: 10.5
                accentColor: win.colBlue
            }

            ObsidianFrame {
                x: (1920 - width) / 2
                y: 192 + 28 * (1 - sceneDesktop.enterP)
                width: 1266; height: 720
                opacity: sceneDesktop.alpha
                scale: (0.955 + 0.045 * sceneDesktop.enterP) * (1.00 + 0.022 * sceneDesktop.pushP)
                imageSource: win.imgDesktopNight
                zoomScale: 1.00
                focusX: 0.50
                focusY: 0.50
                rimColor: "#5491cef5"
            }

            CalloutPill {
                opacity: sceneDesktop.alpha * win.easeOutCubic(win.span(5.85, 6.55))
                labelText: "Bar, menus, and notifications share one look"
                accentColor: win.colBlue
            }
        }

        // =====================================================================
        // SCENE 3: APP LAUNCHER (10.5 – 15.5 s, frames 315 – 465)
        // Real launcher.png zooming smoothly into search & apps + Super + Space
        // =====================================================================
        Item {
            id: sceneLauncher
            anchors.fill: parent
            visible: win.t >= 10.3 && win.t <= 15.8
            readonly property real alpha: win.sceneEnvelope(10.5, 15.5, 0.52, 0.50)
            readonly property real enterP: win.easeOutQuint(win.span(10.5, 11.4))
            readonly property real zoomP: win.easeInOutCubic(win.span(11.1, 14.9))
            readonly property real keyPulse: Math.sin(Math.PI * win.clamp01((win.t - 11.15) / 0.85))

            SceneHeader {
                kickerText: "APP LAUNCHER"
                headlineText: "Open any app in a heartbeat."
                startSec: 10.5; endSec: 15.5
                accentColor: win.colBlue
            }

            ObsidianFrame {
                x: (1920 - width) / 2
                y: 192 + 26 * (1 - sceneLauncher.enterP)
                width: 1266; height: 720
                opacity: sceneLauncher.alpha
                scale: 0.965 + 0.035 * sceneLauncher.enterP
                imageSource: win.imgLauncher
                zoomScale: 1.04 + 0.48 * sceneLauncher.zoomP
                focusX: 0.50
                focusY: 0.44
                rimColor: "#5c91cef5"
            }

            ShortcutRow {
                opacity: sceneLauncher.alpha * win.easeOutCubic(win.span(10.8, 11.45))
                firstKey: "Super"
                secondKey: "Space"
                accentColor: win.colBlue
                pulse: sceneLauncher.keyPulse
            }
        }

        // =====================================================================
        // SCENE 4: DASHBOARD & WORKSPACES (15.5 – 22.0 s, frames 465 – 660)
        // Beat A (15.5 – 19.1 s): dashboard.png + Super + D
        // Beat B (19.1 – 22.0 s): overview.png + Super + Tab
        // =====================================================================
        Item {
            id: sceneDashOverview
            anchors.fill: parent
            visible: win.t >= 15.3 && win.t <= 22.3
            readonly property real alpha: win.sceneEnvelope(15.5, 22.0, 0.52, 0.50)
            readonly property real enterP: win.easeOutQuint(win.span(15.5, 16.4))
            readonly property real beatSwitch: win.easeInOutCubic(win.span(18.85, 19.45))

            readonly property real dashZoom: win.easeInOutCubic(win.span(16.0, 18.8))
            readonly property real ovZoom: win.easeInOutCubic(win.span(19.2, 21.8))
            readonly property real dashPulse: Math.sin(Math.PI * win.clamp01((win.t - 16.05) / 0.85))
            readonly property real ovPulse: Math.sin(Math.PI * win.clamp01((win.t - 19.45) / 0.80))

            SceneHeader {
                visible: sceneDashOverview.beatSwitch < 0.999
                opacity: 1 - sceneDashOverview.beatSwitch
                kickerText: "DASHBOARD"
                headlineText: "Weather, calendar, and system stats together."
                startSec: 15.5; endSec: 19.4
                accentColor: win.colBlue
            }

            SceneHeader {
                visible: sceneDashOverview.beatSwitch > 0.001
                opacity: sceneDashOverview.beatSwitch
                kickerText: "WORKSPACES"
                headlineText: "Every open workspace in a single view."
                startSec: 18.9; endSec: 22.0
                accentColor: win.colBlue
            }

            // Beat A: Dashboard
            ObsidianFrame {
                x: (1920 - width) / 2
                y: 192 + 26 * (1 - sceneDashOverview.enterP)
                width: 1266; height: 720
                visible: sceneDashOverview.beatSwitch < 0.999
                opacity: sceneDashOverview.alpha * (1 - sceneDashOverview.beatSwitch)
                scale: 0.965 + 0.035 * sceneDashOverview.enterP
                imageSource: win.imgDashboard
                zoomScale: 1.06 + 0.50 * sceneDashOverview.dashZoom
                focusX: 0.50
                focusY: 0.255
                rimColor: "#5c91cef5"
            }

            // Beat B: Workspace Overview
            ObsidianFrame {
                x: (1920 - width) / 2
                y: 192
                width: 1266; height: 720
                visible: sceneDashOverview.beatSwitch > 0.001
                opacity: sceneDashOverview.alpha * sceneDashOverview.beatSwitch
                imageSource: win.imgOverview
                zoomScale: 1.04 + 0.34 * sceneDashOverview.ovZoom
                focusX: 0.50
                focusY: 0.50
                rimColor: "#5c91cef5"
            }

            ShortcutRow {
                visible: sceneDashOverview.beatSwitch < 0.5
                opacity: sceneDashOverview.alpha * (1 - win.clamp01(sceneDashOverview.beatSwitch * 2)) * win.easeOutCubic(win.span(15.8, 16.4))
                firstKey: "Super"
                secondKey: "D"
                accentColor: win.colBlue
                pulse: sceneDashOverview.dashPulse
            }

            ShortcutRow {
                visible: sceneDashOverview.beatSwitch >= 0.5
                opacity: sceneDashOverview.alpha * win.clamp01((sceneDashOverview.beatSwitch - 0.5) * 2)
                firstKey: "Super"
                secondKey: "Tab"
                accentColor: win.colBlue
                pulse: sceneDashOverview.ovPulse
            }
        }

        // =====================================================================
        // SCENE 5: LIVING COLOURS (22.0 – 29.5 s, frames 660 – 885)
        // Part A: desktop-night wipes to desktop-keffiyeh
        // Part B: settings wipes to settings-keffiyeh
        // =====================================================================
        Item {
            id: sceneColours
            anchors.fill: parent
            visible: win.t >= 21.8 && win.t <= 29.8
            readonly property real alpha: win.sceneEnvelope(22.0, 29.5, 0.52, 0.52)
            readonly property real enterP: win.easeOutQuint(win.span(22.0, 22.9))
            readonly property real partB: win.easeInOutCubic(win.span(25.55, 26.20))
            readonly property real wipeA: win.easeInOutCubic(win.span(22.85, 24.85))
            readonly property real wipeB: win.easeInOutCubic(win.span(26.45, 28.35))
            readonly property real zoomB: win.easeInOutCubic(win.span(25.9, 29.3))

            SceneHeader {
                kickerText: "LIVING COLOURS"
                headlineText: "Your colours follow your wallpaper."
                startSec: 22.0; endSec: 29.5
                accentColor: win.colAmber
            }

            // Part A: Desktop Night -> Keffiyeh live colour shift
            ObsidianFrame {
                x: (1920 - width) / 2
                y: 192 + 26 * (1 - sceneColours.enterP)
                width: 1266; height: 720
                visible: sceneColours.partB < 0.999
                opacity: sceneColours.alpha * (1 - sceneColours.partB)
                scale: (0.965 + 0.035 * sceneColours.enterP) * (1.00 + 0.02 * win.easeInOutCubic(win.span(22.0, 25.8)))
                imageSource: win.imgDesktopNight
                wipeSource: win.imgDesktopKeff
                wipeProgress: sceneColours.wipeA
                wipeGlowColor: win.colAmber
                zoomScale: 1.00
                focusX: 0.50; focusY: 0.50
                rimColor: sceneColours.wipeA > 0.5 ? "#66f2b866" : "#5491cef5"
            }

            // Part B: Settings Night -> Settings Keffiyeh smooth palette transition
            Item {
                x: (1920 - width) / 2
                y: 192
                width: 1266; height: 720
                visible: sceneColours.partB > 0.001
                opacity: sceneColours.alpha * sceneColours.partB
                scale: 1.00 + 0.022 * sceneColours.zoomB

                ObsidianFrame {
                    anchors.fill: parent
                    visible: sceneColours.wipeB < 0.999
                    opacity: 1 - sceneColours.wipeB
                    imageSource: win.imgSettings
                    zoomScale: 1.00
                    focusX: 0.50; focusY: 0.50
                    rimColor: "#5491cef5"
                }

                ObsidianFrame {
                    anchors.fill: parent
                    visible: sceneColours.wipeB > 0.001
                    opacity: sceneColours.wipeB
                    imageSource: win.imgSettingsKeff
                    zoomScale: 1.00
                    focusX: 0.50; focusY: 0.50
                    rimColor: "#66f2b866"
                }
            }

            CalloutPill {
                opacity: sceneColours.alpha * win.easeOutCubic(win.span(22.35, 23.0))
                labelText: sceneColours.partB < 0.5
                    ? "Change the wallpaper and the whole desktop adapts"
                    : "Or choose a built-in colour theme any time"
                accentColor: win.colAmber
            }
        }

        // =====================================================================
        // SCENE 6: SETTINGS & SIX BAR STYLES (29.5 – 35.5 s, frames 885 – 1065)
        // Close pan across Sunbird Settings sidebar (Bars, Appearance, Shortcuts)
        // and built-in themes + Super + I
        // =====================================================================
        Item {
            id: sceneSettings
            anchors.fill: parent
            visible: win.t >= 29.3 && win.t <= 35.8
            readonly property real alpha: win.sceneEnvelope(29.5, 35.5, 0.52, 0.52)
            readonly property real enterP: win.easeOutQuint(win.span(29.5, 30.4))
            readonly property real panP: win.easeInOutCubic(win.span(30.0, 35.0))
            readonly property real keyPulse: Math.sin(Math.PI * win.clamp01((win.t - 30.1) / 0.85))

            SceneHeader {
                kickerText: "SETTINGS"
                headlineText: "Six bar styles, switched without config files."
                startSec: 29.5; endSec: 35.5
                accentColor: win.colBlue
            }

            ObsidianFrame {
                x: (1920 - width) / 2
                y: 192 + 26 * (1 - sceneSettings.enterP)
                width: 1266; height: 720
                opacity: sceneSettings.alpha
                scale: 0.965 + 0.035 * sceneSettings.enterP
                imageSource: win.imgSettings
                zoomScale: 1.15 + 0.08 * Math.sin(Math.PI * sceneSettings.panP)
                focusX: win.lerp(0.46, 0.54, sceneSettings.panP)
                focusY: win.lerp(0.46, 0.56, sceneSettings.panP)
                rimColor: "#5c91cef5"
            }

            ShortcutRow {
                opacity: sceneSettings.alpha * win.easeOutCubic(win.span(29.8, 30.45))
                firstKey: "Super"
                secondKey: "I"
                accentColor: win.colBlue
                pulse: sceneSettings.keyPulse
            }
        }

        // =====================================================================
        // SCENE 7: WALLPAPER PICKER & LIVE WALLPAPERS (35.5 – 43.5 s, frames 1065 – 1305)
        // Beat 1 (35.5 – 38.2 s): Full-stage LIVE Night video
        // Beat 2 (38.2 – 41.0 s): Full-stage LIVE Grove video
        // Beat 3 (41.0 – 43.5 s): Contained 2x2 gallery of all 4 Sunbird wallpapers
        // All frames stay 100% inside safe bounds; Super + W below.
        // =====================================================================
        Item {
            id: sceneWallpapers
            anchors.fill: parent
            visible: win.t >= 35.2 && win.t <= 43.8
            readonly property real alpha: win.sceneEnvelope(35.5, 43.5, 0.52, 0.52)
            readonly property real enterP: win.easeOutQuint(win.span(35.5, 36.4))

            readonly property real groveWipe: win.easeInOutCubic(win.span(38.0, 39.0))
            readonly property real gridMix: win.easeInOutCubic(win.span(40.85, 41.55))
            readonly property real keyPulse: Math.sin(Math.PI * win.clamp01((win.t - 36.1) / 0.85))

            // Real extracted 30 fps frames from promo/footage/sunbird-{night,grove}.mp4
            readonly property int liveIdx: Math.max(0, Math.min(269, Math.floor((win.t - 35.2) * 30)))
            readonly property bool hasLive: win.liveDir !== "" && win.t >= 35.2 && win.t <= 43.8
            readonly property url srcNightLive: hasLive
                ? ("file://" + win.liveDir + "/night/" + win.pad4(liveIdx) + ".jpg")
                : win.imgWallNight
            readonly property url srcGroveLive: hasLive
                ? ("file://" + win.liveDir + "/grove/" + win.pad4(liveIdx) + ".jpg")
                : win.imgWallGrove

            SceneHeader {
                kickerText: "WALLPAPER PICKER"
                headlineText: "Pick still or live wallpapers on the fly."
                startSec: 35.5; endSec: 43.5
                accentColor: win.colAmber
            }

            // Beats 1 & 2: Hero 16:9 Live Wallpaper Stage (Night -> Grove wipe)
            ObsidianFrame {
                x: (1920 - width) / 2
                y: 192 + 26 * (1 - sceneWallpapers.enterP)
                width: 1266; height: 720
                visible: sceneWallpapers.gridMix < 0.999
                opacity: sceneWallpapers.alpha * (1 - sceneWallpapers.gridMix)
                scale: (0.965 + 0.035 * sceneWallpapers.enterP) * (1.0 - 0.04 * sceneWallpapers.gridMix)
                imageSource: sceneWallpapers.srcNightLive
                wipeSource: sceneWallpapers.srcGroveLive
                wipeProgress: sceneWallpapers.groveWipe
                wipeGlowColor: win.colAmber
                cacheImage: false
                zoomScale: 1.00 + 0.04 * win.easeInOutCubic(win.span(35.5, 41.0))
                rimColor: sceneWallpapers.groveWipe > 0.5 ? "#66f2b866" : "#5891cef5"
            }

            // Beat 3: Contained 2x2 Mosaic of all four original Sunbird wallpapers
            Item {
                anchors.fill: parent
                visible: sceneWallpapers.gridMix > 0.001
                opacity: sceneWallpapers.alpha * sceneWallpapers.gridMix

                readonly property real gScale: 0.94 + 0.06 * sceneWallpapers.gridMix

                Item {
                    x: 340; y: 194
                    width: 1240; height: 716
                    scale: parent.gScale

                    // Top-left: Night (live)
                    ObsidianFrame {
                        x: 0; y: 0
                        width: 606; height: 347
                        cornerRadius: 18; bezelPad: 7
                        imageSource: sceneWallpapers.srcNightLive
                        cacheImage: false
                        rimColor: "#5891cef5"
                    }
                    // Top-right: Grove (live)
                    ObsidianFrame {
                        x: 634; y: 0
                        width: 606; height: 347
                        cornerRadius: 18; bezelPad: 7
                        imageSource: sceneWallpapers.srcGroveLive
                        cacheImage: false
                        rimColor: "#66f2b866"
                    }
                    // Bottom-left: Glow (still)
                    ObsidianFrame {
                        x: 0; y: 369
                        width: 606; height: 347
                        cornerRadius: 18; bezelPad: 7
                        imageSource: win.imgWallGlow
                        rimColor: "#5891cef5"
                    }
                    // Bottom-right: Keffiyeh (still)
                    ObsidianFrame {
                        x: 634; y: 369
                        width: 606; height: 347
                        cornerRadius: 18; bezelPad: 7
                        imageSource: win.imgWallKeff
                        rimColor: "#66f2b866"
                    }
                }
            }

            ShortcutRow {
                opacity: sceneWallpapers.alpha * win.easeOutCubic(win.span(35.8, 36.45))
                firstKey: "Super"
                secondKey: "W"
                accentColor: win.colAmber
                pulse: sceneWallpapers.keyPulse
            }
        }

        // =====================================================================
        // SCENE 8: GUIDED INSTALLER (43.5 – 50.0 s, frames 1305 – 1500)
        // Three real installer captures (Welcome -> Disks -> Drivers) framed large
        // and readable (1.265x scale) so every option reads clearly on a phone.
        // =====================================================================
        Item {
            id: sceneInstaller
            anchors.fill: parent
            visible: win.t >= 43.3 && win.t <= 50.3
            readonly property real alpha: win.sceneEnvelope(43.5, 50.0, 0.52, 0.55)
            readonly property real enterP: win.easeOutQuint(win.span(43.5, 44.4))

            readonly property real step1To2: win.easeInOutCubic(win.span(45.55, 46.15))
            readonly property real step2To3: win.easeInOutCubic(win.span(47.70, 48.30))
            readonly property real stepIndex: step1To2 + step2To3
            readonly property real driftY: -12 * win.easeInOutCubic(win.span(43.6, 49.8))

            SceneHeader {
                kickerText: "GUIDED INSTALLER"
                headlineText: "Its own installer sets up disks and drivers."
                startSec: 43.5; endSec: 50.0
                accentColor: win.colBlue
            }

            Item {
                x: (1920 - 1138) / 2
                y: 196 + 26 * (1 - sceneInstaller.enterP)
                width: 1138; height: 708
                opacity: sceneInstaller.alpha
                scale: 0.965 + 0.035 * sceneInstaller.enterP

                // Step 1: Welcome
                ObsidianFrame {
                    anchors.fill: parent
                    visible: sceneInstaller.step1To2 < 0.999
                    opacity: 1 - sceneInstaller.step1To2
                    imageSource: win.imgInstWelcome
                    topCropMode: true
                    sourceAspect: 885.0 / 975.0
                    topCropOffsetY: sceneInstaller.driftY
                    bottomVignetteHeight: 54
                    rimColor: "#6091cef5"
                }

                // Step 2: Disks
                ObsidianFrame {
                    anchors.fill: parent
                    visible: sceneInstaller.step1To2 > 0.001 && sceneInstaller.step2To3 < 0.999
                    opacity: sceneInstaller.step1To2 * (1 - sceneInstaller.step2To3)
                    imageSource: win.imgInstDisks
                    topCropMode: true
                    sourceAspect: 885.0 / 975.0
                    topCropOffsetY: sceneInstaller.driftY
                    bottomVignetteHeight: 54
                    rimColor: "#6091cef5"
                }

                // Step 3: Graphics Drivers
                ObsidianFrame {
                    anchors.fill: parent
                    visible: sceneInstaller.step2To3 > 0.001
                    opacity: sceneInstaller.step2To3
                    imageSource: win.imgInstDrivers
                    topCropMode: true
                    sourceAspect: 885.0 / 975.0
                    topCropOffsetY: sceneInstaller.driftY
                    bottomVignetteHeight: 54
                    rimColor: "#6091cef5"
                }
            }

            // Centered step indicator pills strictly below the installer frame (y: 952)
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 952
                spacing: 32
                opacity: sceneInstaller.alpha * win.easeOutCubic(win.span(43.8, 44.5))

                Repeater {
                    model: [
                        { label: "Welcome" },
                        { label: "Disks" },
                        { label: "Drivers" }
                    ]
                    Row {
                        required property int index
                        required property var modelData
                        readonly property real activeW: win.clamp01(1 - Math.abs(index - sceneInstaller.stepIndex))
                        spacing: 12

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 10 + 18 * activeW
                            height: 10
                            radius: 5
                            color: activeW > 0.5 ? win.colBlue : "#3c4f80"
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: activeW > 0.5 ? win.colText : win.colSoftText
                            opacity: 0.55 + 0.45 * activeW
                            font.family: win.fontName
                            font.pixelSize: 24
                            font.weight: activeW > 0.5 ? Font.Medium : Font.Normal
                        }
                    }
                }
            }
        }

        // =====================================================================
        // SCENE 9: END CARD (50.0 – 56.0 s, frames 1500 – 1680)
        // Dawn horizon, Sunbird bird logo, "Sunbird", "Your desktop, ready to fly.",
        // "Free and open source", and "github.com/kopfror/Sunbird-dot".
        // Zero text overlapping any image.
        // =====================================================================
        Item {
            id: sceneOutro
            anchors.fill: parent
            visible: win.t >= 49.7
            readonly property real dawnP: win.easeOutCubic(win.span(50.0, 51.8))
            readonly property real logoP: win.easeOutQuint(win.span(50.15, 51.15))
            readonly property real nameP: win.easeOutQuint(win.span(50.50, 51.45))
            readonly property real tagP: win.easeOutQuint(win.span(50.85, 51.80))
            readonly property real urlP: win.easeOutQuint(win.span(51.20, 52.15))

            opacity: win.easeOutCubic(win.span(49.85, 50.55))

            // Curved dawn horizon well below all text (y >= 905)
            Repeater {
                model: [
                    { g: 56, c: "#1e4d7cff" },
                    { g: 26, c: "#3a91cef5" },
                    { g: 10, c: "#72f2b866" },
                    { g: 0,  c: "#ff050816" }
                ]
                Shape {
                    required property var modelData
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    opacity: sceneOutro.dawnP
                    ShapePath {
                        strokeWidth: -1
                        fillColor: modelData.c
                        PathAngleArc {
                            centerX: 960
                            centerY: 905 + 2600
                            radiusX: 2600 + modelData.g
                            radiusY: 2600 + modelData.g
                            startAngle: 0
                            sweepAngle: 360
                        }
                    }
                }
            }

            RadialGlow {
                x: 960 - 860
                y: 905 - 290
                width: 1720; height: 580
                opacity: 0.25 + 0.70 * sceneOutro.dawnP
                innerColor: "#9ef2b866"
                midColor: "#3691cef5"
                midStop: 0.32
            }

            // Sunbird Bird Disc Logo (y: 136..344, strictly above text)
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 136 + 18 * (1 - sceneOutro.logoP) + 3 * Math.sin(win.t * 1.4)
                width: 208; height: 208
                opacity: sceneOutro.logoP
                scale: 0.90 + 0.10 * sceneOutro.logoP

                RadialGlow {
                    anchors.centerIn: parent
                    width: 440; height: 440
                    innerColor: "#5691cef5"
                    midColor: "#204d7cff"
                    outerColor: "#004d7cff"
                    midStop: 0.40
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 200; height: 200; radius: 100
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#1c316e" }
                        GradientStop { position: 1.0; color: "#0C132F" }
                    }
                }

                Image {
                    source: win.imgLogoMono
                    anchors.centerIn: parent
                    width: 206; height: 206
                    sourceSize.width: 512; sourceSize.height: 512
                    smooth: true
                    mipmap: true
                }
            }

            // "Sunbird" (y: 386, 42px clear below logo)
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 386 + 16 * (1 - sceneOutro.nameP)
                opacity: sceneOutro.nameP
                text: "Sunbird"
                color: win.colText
                font.family: win.fontName
                font.pixelSize: 80
                font.weight: Font.Medium
                font.letterSpacing: 1.2
            }

            // Short tagline (y: 496)
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 496 + 14 * (1 - sceneOutro.tagP)
                opacity: sceneOutro.tagP
                text: "Your desktop, ready to fly."
                color: win.colBlue
                font.family: win.fontName
                font.pixelSize: 36
                font.weight: Font.Light
                font.letterSpacing: 0.6
            }

            // "Free and open source" (y: 566)
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 566 + 12 * (1 - sceneOutro.urlP)
                opacity: sceneOutro.urlP
                text: "Free and open source"
                color: win.colAmber
                font.family: win.fontName
                font.pixelSize: 26
                font.weight: Font.Medium
                font.letterSpacing: 0.6
            }

            // GitHub repository pill (y: 626..690)
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 626 + 12 * (1 - sceneOutro.urlP)
                width: repoText.implicitWidth + 68
                height: 64
                radius: 32
                opacity: sceneOutro.urlP
                color: "#d40C132F"
                border.width: 1.8
                border.color: "#8891cef5"

                Text {
                    id: repoText
                    anchors.centerIn: parent
                    text: "github.com/kopfror/Sunbird-dot"
                    color: win.colText
                    font.family: win.fontName
                    font.pixelSize: 28
                    font.weight: Font.Medium
                    font.letterSpacing: 0.4
                }
            }

            // Final gentle fade out to night matching soundtrack fade
            Rectangle {
                anchors.fill: parent
                color: "#040716"
                opacity: win.easeInCubic(win.span(55.10, 56.0))
            }
        }
    }
}
