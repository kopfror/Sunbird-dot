import QtQuick
import QtQuick.Window

// Films the REAL sunbird-dawn lock/login theme for the trailer, frame by frame.
// trailer-claude.sh copies the theme and patches only its clocks (so time can be
// stepped per frame) and exposes the bird and password field; everything you
// see is the theme's own drawing.
//
// qml6 trailer-claude-lock.qml -- <patched Main.qml> <out dir> <first> <end>
// Lock-local time L = frame / 30. In the trailer, L = 0 is t = 19.5 s.
Window {
    id: win
    width: 1920
    height: 1080
    visible: true
    color: "black"

    readonly property var cliArgs: {
        const a = Qt.application.arguments;
        const i = a.indexOf("--");
        return i >= 0 ? a.slice(i + 1) : [];
    }
    readonly property string themeMain: cliArgs.length > 0 ? cliArgs[0] : ""
    readonly property string outDir: cliArgs.length > 1 ? cliArgs[1] : "/tmp"
    readonly property int startFrame: cliArgs.length > 2 ? Number(cliArgs[2]) : 0
    readonly property int endFrame: cliArgs.length > 3 ? Number(cliArgs[3]) : 250
    property int frame: startFrame

    Item {
        id: stage
        width: 1920
        height: 1080
        Loader {
            id: loader
            anchors.fill: parent
            source: win.themeMain.length ? "file://" + win.themeMain : ""
        }
    }

    function seg(L, a, b) { return Math.max(0, Math.min(1, (L - a) / (b - a))); }
    function inOutSine(x) { return -(Math.cos(Math.PI * x) - 1) / 2; }
    function outCubic(x) { return 1 - Math.pow(1 - x, 3); }
    function inCubic(x) { return x * x * x; }

    // The theme's own timings, stepped by hand: dawn rises (the real one takes
    // 14 s; here 6 s), the card fades in over 1.8 s, a password is typed, and
    // on Enter the bird turns round (280 ms) and flies off (900 ms, InCubic).
    function apply(L) {
        const it = loader.item;
        it.dawn = 0.28 + 0.72 * inOutSine(seg(L, 0.0, 6.2));
        it.ui = outCubic(seg(L, 0.5, 2.3));
        it.t = 3.0 + L;
        const typed = Math.floor(7 * seg(L, 5.0, 6.1) + 1e-6);
        it.promoPwd.text = "sunbird".slice(0, typed);
        it.promoBird.facing = 1 - 2 * inOutSine(seg(L, 6.5, 6.78));
        it.promoBird.away = inCubic(seg(L, 6.78, 7.68));
        it.promoBird.startle = 0;
    }

    function pad4(n) { return ("0000" + n).slice(-4); }

    Timer {
        interval: 600
        running: true
        onTriggered: win.shoot()
    }

    function shoot() {
        if (!loader.item) { console.log("lock theme failed to load"); Qt.exit(1); return; }
        if (frame >= endFrame) { Qt.quit(); return; }
        apply(frame / 30.0);
        Qt.callLater(function() {
            stage.grabToImage(function(res) {
                res.saveToFile(outDir + "/" + pad4(frame) + ".png");
                frame++;
                win.shoot();
            });
        });
    }
}
