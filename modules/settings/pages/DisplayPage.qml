import QtQuick 2.15
import QtQuick.Layouts
import qs.config
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.services
import "../components"
import "DisplayModel.js" as DM

// Settings > Display.
//
// Monitor data comes from `hyprctl -j monitors`. Edits go into `pending`;
// nothing touches the screens until Apply. Apply writes
// ~/.config/sunbird/monitors.lua and runs the same hl.monitor() calls live
// with `hyprctl eval`, then asks "Keep these settings?" for 15 seconds and
// puts the previous values (and the previous monitors.lua) back unless the
// user confirms.
//
// SUNBIRD_DISPLAY_DRYRUN=1 in the environment logs the commands instead of
// running them (used for testing without touching the real monitors).
ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    property bool sunsetInstalled: false
    Process {
        running: true
        command: ["sh", "-c", "command -v hyprsunset"]
        onExited: code => root.sunsetInstalled = code === 0
    }

    readonly property bool dryRun: Quickshell.env("SUNBIRD_DISPLAY_DRYRUN") === "1"
    readonly property string monitorsPath: (Quickshell.env("HOME") ?? "") + "/.config/sunbird/monitors.lua"
    readonly property int confirmSeconds: 15

    // ── State ──────────────────────────────────
    property var live: []        // raw `hyprctl -j monitors` objects
    property var current: ({})  // name -> state, as the screens are now
    property var pending: ({})  // name -> state, as edited on this page
    property string selectedName: ""
    property bool loaded: false

    readonly property var names: DM.sortedNames(pending)
    readonly property bool dirty: JSON.stringify(pending) !== JSON.stringify(current)

    readonly property var selLive: live.find(m => m.name === selectedName) ?? null
    readonly property var sel: pending[selectedName] ?? null
    readonly property bool selBuiltin: DM.isBuiltin(selectedName)

    // Reference screen for "two screens" options: the built-in panel, else
    // the first monitor. The "other" screen is the selected one when it is
    // not the reference, else the first non-reference one.
    readonly property string refName: names.find(n => DM.isBuiltin(n)) ?? (names[0] ?? "")
    readonly property string otherName: (selectedName && selectedName !== refName) ? selectedName : (names.find(n => n !== refName) ?? "")
    readonly property var other: pending[otherName] ?? null

    // Apply / confirm
    property bool confirming: false
    property int secondsLeft: 0
    property string statusText: ""
    property var _prevStates: null
    property string _prevFile: ""
    property bool _prevFileExisted: false

    // Per-monitor wallpapers (from ~/.local/state/sunbird/wallpapers.json, live
    // `awww query`, and fallback ~/.local/state/sunbird/wallpaper).
    property string mainWallpaper: ""
    property var perMonitorWallpapers: ({})
    property var liveWallpapers: ({})

    function wallpaperFor(name) {
        const raw = (perMonitorWallpapers && perMonitorWallpapers[name])
                    || (liveWallpapers && liveWallpapers[name])
                    || mainWallpaper
                    || "";
        if (!raw)
            return "";
        if (/\.(mp4|mkv|webm|mov|avi)$/i.test(raw))
            return Paths.stateDir + "/wallpaper-frame.png";
        return raw;
    }

    function monitorKind(name) {
        return DM.isBuiltin(name) ? "Built-in display" : "External display";
    }

    function setPending(name, patch) {
        const next = DM.clone(pending);
        if (!next[name])
            return;
        Object.assign(next[name], patch);
        if ("res" in patch || "scale" in patch || "transform" in patch)
            tidy(next);
        pending = next;
    }

    // After a size change, slide every screen except the reference back
    // against its neighbours so there is no gap or overlap.
    function tidy(states) {
        const shown = DM.sortedNames(states).filter(n => !states[n].mirror);
        const ref = shown.find(n => DM.isBuiltin(n)) ?? shown[0];
        for (const n of shown) {
            if (n === ref)
                continue;
            const others = shown.filter(o => o !== n).map(o => DM.rect(states[o]));
            const size = DM.logicalSize(states[n]);
            const p = DM.snap(states[n].x, states[n].y, size.w, size.h, others, 0);
            states[n].x = p.x;
            states[n].y = p.y;
        }
    }

    function resetPending() {
        pending = DM.clone(current);
    }

    function reload() {
        monitorsProc.running = true;
        awwwProc.running = true;
        mainWallFile.reload();
        perMonitorWallFile.reload();
    }

    function onMonitors(list) {
        live = list;
        const cur = {};
        for (const m of list)
            cur[m.name] = DM.stateFrom(m);
        current = cur;
        pending = DM.clone(cur);
        if (!cur[selectedName])
            selectedName = Object.keys(cur).find(n => DM.isBuiltin(n)) ?? (DM.sortedNames(cur)[0] ?? "");
        loaded = true;
    }

    // Runs a fire-and-forget command (or only logs it in dry-run mode).
    function exec(cmd) {
        if (dryRun) {
            console.log("[Display dry-run] would run:", JSON.stringify(cmd));
            return;
        }
        Quickshell.execDetached(cmd);
    }

    function writeFileCmd(text) {
        return ["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf "%s" "$2" > "$1.tmp" && mv "$1.tmp" "$1"', "sh", monitorsPath, text];
    }

    function apply() {
        if (!dirty || confirming || applyProc.running)
            return;
        _prevStates = DM.clone(current);
        monitorsFile.reload();
        const prevText = monitorsFile.text();
        _prevFileExisted = monitorsFile.exists;
        _prevFile = _prevFileExisted ? prevText : "";

        const lua = DM.luaAll(pending);
        exec(writeFileCmd(DM.monitorsFile(pending)));
        statusText = "";
        if (dryRun) {
            console.log("[Display dry-run] would run:", JSON.stringify(["hyprctl", "eval", lua]));
            startConfirm();
            return;
        }
        applyProc.command = ["hyprctl", "eval", lua];
        applyProc.running = true;
    }

    function startConfirm() {
        secondsLeft = confirmSeconds;
        confirming = true;
        countdown.restart();
    }

    function keep() {
        countdown.stop();
        confirming = false;
        _prevStates = null;
        statusText = "Settings kept.";
        reloadSoon.restart();
    }

    // Puts the previous monitor values back live and restores monitors.lua.
    function revert(reason) {
        countdown.stop();
        confirming = false;
        if (_prevStates) {
            exec(["hyprctl", "eval", DM.luaAll(_prevStates)]);
            exec(_prevFileExisted ? writeFileCmd(_prevFile) : ["rm", "-f", monitorsPath]);
        }
        _prevStates = null;
        statusText = reason ?? "Previous settings restored.";
        reloadSoon.restart();
    }

    Component.onCompleted: reload()
    // Leaving the page (or closing Settings) while the question is open
    // counts as "not confirmed".
    Component.onDestruction: {
        if (confirming)
            revert();
    }

    Process {
        id: monitorsProc
        command: ["hyprctl", "-j", "monitors"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.onMonitors(JSON.parse(text));
                } catch (e) {
                    console.warn(`DisplayPage: could not parse hyprctl monitors: ${e}`);
                }
            }
        }
    }

    Process {
        id: applyProc
        stderr: StdioCollector { id: applyErr }
        stdout: StdioCollector { id: applyOut }
        onExited: (code, status) => {
            if (code === 0) {
                root.startConfirm();
            } else {
                const msg = (applyErr.text + applyOut.text).trim();
                console.warn(`DisplayPage: hyprctl eval failed (${code}): ${msg}`);
                root.revert("Hyprland rejected the settings: " + msg);
            }
        }
    }

    FileView {
        id: monitorsFile
        path: root.monitorsPath
        blockLoading: true
        printErrors: false
        watchChanges: false
        property bool exists: false
        onLoaded: exists = true
        onLoadFailed: exists = false
    }

    FileView {
        id: mainWallFile
        path: Paths.stateDir + "/wallpaper"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.mainWallpaper = text().trim()
        onLoadFailed: root.mainWallpaper = ""
    }

    FileView {
        id: perMonitorWallFile
        path: Paths.stateDir + "/wallpapers.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(text().trim() || "{}");
                root.perMonitorWallpapers = (parsed && typeof parsed === "object") ? parsed : ({});
            } catch (e) {
                root.perMonitorWallpapers = ({});
            }
        }
        onLoadFailed: root.perMonitorWallpapers = ({})
    }

    Process {
        id: awwwProc
        command: ["awww", "query"]
        stdout: StdioCollector {
            onStreamFinished: {
                const map = {};
                for (const line of text.split("\n")) {
                    const m = /^:\s*([^:]+):.*currently displaying:\s*image:\s*(.+)$/.exec(line.trim());
                    if (m)
                        map[m[1].trim()] = m[2].trim();
                }
                root.liveWallpapers = map;
            }
        }
    }

    Timer {
        id: countdown
        interval: 1000
        repeat: true
        onTriggered: {
            root.secondsLeft -= 1;
            if (root.secondsLeft <= 0)
                root.revert("Not confirmed, previous settings restored.");
        }
    }

    Timer {
        id: reloadSoon
        interval: 800
        onTriggered: root.reload()
    }

    Connections {
        target: Hypr
        function onEvent(name, data) {
            if (["monitoradded", "monitoraddedv2", "monitorremoved", "monitorremovedv2", "configreloaded"].includes(name)
                    && !root.dirty && !root.confirming)
                reloadSoon.restart();
        }
    }

    // ── Small pill button used by the apply bar ──
    component PillButton: Rectangle {
        id: btn
        property string text: ""
        property bool primary: false
        signal clicked()

        implicitWidth: btnText.implicitWidth + 24
        implicitHeight: 32
        radius: 8
        opacity: enabled ? 1 : 0.4
        color: primary ? (btnMouse.containsMouse ? Palette.buttonHover : Palette.accent)
                       : (btnMouse.containsMouse ? Palette.cardHover : Palette.page)
        border.width: primary ? 0 : 1
        border.color: btnMouse.containsMouse ? Palette.dim : Palette.border

        Text {
            id: btnText
            anchors.centerIn: parent
            text: btn.text
            font.family: "Inter"
            font.pixelSize: 12
            font.weight: Font.Medium
            color: btn.primary ? Palette.accentText : Palette.text
        }

        MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    Text {
        text: "Display"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── Arrangement ────────────────────────────
    SectionLabel {
        text: "Arrangement"
    }

    Card {
        Item {
            id: stage
            Layout.fillWidth: true
            implicitHeight: 220

            // Screens shown in the preview (mirrored ones sit on their source).
            readonly property var shown: root.names.filter(n => !root.pending[n].mirror)

            // Drag state
            property string dragName: ""
            property var dragPos: null      // { x, y } in layout pixels
            property var frozenView: null

            function rectOf(n) {
                const st = root.pending[n];
                const r = DM.rect(st);
                if (n === dragName && dragPos) {
                    r.x = dragPos.x;
                    r.y = dragPos.y;
                }
                return r;
            }

            // Layout pixels -> preview pixels: { cx, cy, k }
            readonly property var liveView: {
                const rs = shown.map(n => DM.rect(root.pending[n]));
                if (rs.length === 0 || width <= 0)
                    return { cx: 0, cy: 0, k: 0.1 };
                const minX = Math.min(...rs.map(r => r.x));
                const minY = Math.min(...rs.map(r => r.y));
                const maxX = Math.max(...rs.map(r => r.x + r.w));
                const maxY = Math.max(...rs.map(r => r.y + r.h));
                const k = Math.min((width - 80) / (maxX - minX), (height - 56) / (maxY - minY), 0.15);
                return { cx: (minX + maxX) / 2, cy: (minY + maxY) / 2, k: k };
            }
            readonly property var view: frozenView ?? liveView

            Text {
                anchors.centerIn: parent
                visible: !root.loaded
                text: "Reading monitors…"
                font.family: "Inter"
                font.pixelSize: 12
                color: Palette.muted
            }

            Repeater {
                model: stage.shown

                Rectangle {
                    id: box
                    required property string modelData
                    readonly property var r: stage.rectOf(modelData)
                    readonly property bool isSel: modelData === root.selectedName
                    readonly property bool dragging: stage.dragName === modelData
                    readonly property var st: root.pending[modelData]
                    readonly property var mirrors: root.names.filter(n => root.pending[n].mirror === box.modelData)
                    readonly property string wallPath: root.wallpaperFor(modelData)
                    readonly property bool hasWall: wallImg.status === Image.Ready

                    x: stage.width / 2 + (r.x - stage.view.cx) * stage.view.k
                    y: (stage.height - 20) / 2 + (r.y - stage.view.cy) * stage.view.k
                    width: r.w * stage.view.k
                    height: r.h * stage.view.k
                    z: dragging ? 2 : (isSel ? 1 : 0)
                    radius: 6
                    color: dragMouse.containsMouse || dragging ? Palette.cardHover : Palette.surfaceLow
                    border.width: isSel ? 2 : 1
                    border.color: isSel ? Palette.borderFocus : Palette.borderStrong

                    ClippingRectangle {
                        anchors.fill: parent
                        anchors.margins: box.border.width
                        radius: Math.max(0, box.radius - box.border.width)
                        color: "transparent"
                        visible: box.wallPath !== ""

                        Image {
                            id: wallImg
                            anchors.fill: parent
                            source: box.wallPath ? ("file://" + box.wallPath) : ""
                            fillMode: Image.PreserveAspectCrop
                            sourceSize.width: 360
                            asynchronous: true
                            cache: true
                        }

                        Rectangle {
                            anchors.fill: parent
                            visible: box.hasWall
                            color: Qt.rgba(0, 0, 0, box.dragging ? 0.35 : (box.isSel ? 0.44 : (dragMouse.containsMouse ? 0.48 : 0.56)))
                        }
                    }

                    ColumnLayout {
                        anchors.centerIn: parent
                        width: parent.width - 8
                        spacing: 2

                        Text {
                            text: box.modelData
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            font.capitalization: Font.AllUppercase
                            font.letterSpacing: 0.8
                            color: box.hasWall ? "#ffffff" : (box.isSel ? Palette.text : Palette.muted)
                            elide: Text.ElideRight
                            horizontalAlignment: Text.AlignHCenter
                            Layout.fillWidth: true
                        }

                        Text {
                            text: root.monitorKind(box.modelData)
                                  + (box.mirrors.length ? " + " + box.mirrors.join(", ") : "")
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 9
                            color: box.hasWall ? Qt.rgba(1, 1, 1, 0.78) : Palette.dim
                            elide: Text.ElideRight
                            horizontalAlignment: Text.AlignHCenter
                            Layout.fillWidth: true
                        }

                        Text {
                            text: box.dragging
                                  ? (box.r.x + ", " + box.r.y)
                                  : (box.st.res.replace("x", " × ") + " (" + DM.fmtScale(box.st.scale) + "×)")
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 9
                            color: box.hasWall ? Qt.rgba(1, 1, 1, 0.9) : (box.dragging ? Palette.text : Palette.muted)
                            elide: Text.ElideRight
                            horizontalAlignment: Text.AlignHCenter
                            Layout.fillWidth: true
                        }
                    }

                    MouseArea {
                        id: dragMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        preventStealing: true
                        enabled: !root.confirming
                        cursorShape: stage.shown.length > 1 ? (box.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.PointingHandCursor

                        property point startMouse
                        property point startPos

                        onPressed: mouse => {
                            root.selectedName = box.modelData;
                            const p = mapToItem(stage, mouse.x, mouse.y);
                            startMouse = Qt.point(p.x, p.y);
                            startPos = Qt.point(box.st.x, box.st.y);
                        }
                        onPositionChanged: mouse => {
                            if (!pressed || stage.shown.length < 2)
                                return;
                            const p = mapToItem(stage, mouse.x, mouse.y);
                            const dx = p.x - startMouse.x;
                            const dy = p.y - startMouse.y;
                            if (!box.dragging) {
                                if (Math.abs(dx) + Math.abs(dy) < 4)
                                    return;
                                stage.frozenView = stage.liveView;
                                stage.dragName = box.modelData;
                            }
                            const k = stage.view.k;
                            const others = stage.shown.filter(n => n !== box.modelData).map(n => DM.rect(root.pending[n]));
                            const size = DM.logicalSize(box.st);
                            stage.dragPos = DM.snap(startPos.x + dx / k, startPos.y + dy / k, size.w, size.h, others, 16 / k);
                        }
                        onReleased: {
                            if (box.dragging && stage.dragPos)
                                root.setPending(box.modelData, { x: stage.dragPos.x, y: stage.dragPos.y });
                            stage.dragName = "";
                            stage.dragPos = null;
                            stage.frozenView = null;
                        }
                        onCanceled: {
                            stage.dragName = "";
                            stage.dragPos = null;
                            stage.frozenView = null;
                        }
                    }
                }
            }

            Text {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.loaded && root.sel !== null
                text: {
                    if (!root.sel)
                        return "";
                    if (root.sel.mirror)
                        return root.selectedName + " mirrors " + root.sel.mirror;
                    const pos = stage.dragName ? stage.rectOf(stage.dragName) : root.sel;
                    const n = stage.dragName || root.selectedName;
                    return (stage.shown.length > 1 ? "Drag a screen to move it  ·  " : "")
                        + n + " at " + pos.x + ", " + pos.y;
                }
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 10
                color: Palette.muted
            }
        }
    }

    // ── Two screens ────────────────────────────
    SectionLabel {
        visible: root.other !== null
        text: "Two screens"
        Layout.topMargin: 4
    }

    Card {
        visible: root.other !== null

        SettingRow {
            icon: "screen_share"
            title: "Mode"
            description: "Extend: separate desktops. Mirror: " + root.otherName + " shows the same as " + root.refName + "."
            Segmented {
                id: modeSeg
                options: ["Extend", "Mirror"]
                currentIndex: root.other && root.other.mirror ? 1 : 0
                onSelected: (index, option) => {
                    if (index === 1) {
                        root.setPending(root.otherName, { mirror: root.refName });
                    } else {
                        const patch = { mirror: "" };
                        if (DM.sideOf(root.other, root.pending[root.refName]) === "")
                            Object.assign(patch, DM.placeBeside(root.other, root.pending[root.refName], "right"));
                        root.setPending(root.otherName, patch);
                    }
                    currentIndex = Qt.binding(() => root.other && root.other.mirror ? 1 : 0);
                }
            }
        }

        // The main screen: Big Picture opens on it, the bar sits on it when it is on one screen only, and the
        // dashboard, the lock screen and the pointer at login go there. Saved with the other settings.
        SettingRow {
            icon: "star"
            title: "Main screen"
            description: "Where Big Picture, the lock screen and the bar (on one screen) go"
            showDivider: true
            Segmented {
                readonly property string current: {
                    const want = Config.display.primary;
                    if (want && root.names.indexOf(want) !== -1)
                        return want;
                    return root.names.find(n => DM.isBuiltin(n)) ?? (root.names[0] ?? "");
                }
                options: root.names
                currentIndex: root.names.indexOf(current)
                onSelected: (index, option) => {
                    root.settings.change("display.primary", option);
                    currentIndex = Qt.binding(() => root.names.indexOf(current));
                }
            }
        }

        SettingRow {
            icon: "swap_horiz"
            title: "Position of " + root.otherName
            description: "Where it sits next to " + root.refName + " (or drag it in the preview)"
            showDivider: true
            connected: root.other !== null && !root.other.mirror
            hint: "mirroring"
            Segmented {
                readonly property var sides: ["left", "right", "above", "below"]
                options: ["Left", "Right", "Above", "Below"]
                currentIndex: root.other ? sides.indexOf(DM.sideOf(root.other, root.pending[root.refName])) : -1
                onSelected: (index, option) => {
                    root.setPending(root.otherName, DM.placeBeside(root.other, root.pending[root.refName], sides[index]));
                    currentIndex = Qt.binding(() => root.other ? sides.indexOf(DM.sideOf(root.other, root.pending[root.refName])) : -1);
                }
            }
        }
    }

    // ── Monitor Selector ───────────────────────
    SectionLabel {
        text: "Monitor"
        Layout.topMargin: 4
    }

    RowLayout {
        spacing: 6

        Repeater {
            model: root.names

            Chip {
                required property string modelData
                text: modelData
                checked: root.selectedName === modelData
                onClicked: {
                    root.selectedName = modelData;
                    checked = Qt.binding(() => root.selectedName === modelData);
                }
            }
        }
    }

    // ── Settings for Selected Monitor ──────────
    SectionLabel {
        text: "Settings — " + root.selectedName + "  ·  " + root.monitorKind(root.selectedName)
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            id: resRow
            readonly property var opts: root.selLive ? DM.resolutions(root.selLive) : []
            icon: "aspect_ratio"
            title: "Resolution"
            description: "Modes this screen reports"
            connected: root.sel !== null
            Dropdown {
                options: resRow.opts.map(r => r.replace("x", " × "))
                currentIndex: root.sel ? resRow.opts.indexOf(root.sel.res) : -1
                onSelected: (index, option) => {
                    const res = resRow.opts[index];
                    const rs = DM.rates(root.selLive, res);
                    const keep = rs.find(r => DM.fmtRate(r) === DM.fmtRate(root.sel.rate));
                    root.setPending(root.selectedName, { res: res, rate: keep ?? rs[0] });
                    currentIndex = Qt.binding(() => root.sel ? resRow.opts.indexOf(root.sel.res) : -1);
                }
            }
        }

        SettingRow {
            id: rateRow
            readonly property var opts: root.selLive && root.sel ? DM.rates(root.selLive, root.sel.res) : []
            icon: "speed"
            title: "Refresh rate"
            description: "Frames per second at this resolution"
            showDivider: true
            connected: root.sel !== null
            Dropdown {
                options: rateRow.opts.map(r => DM.fmtRate(r) + " Hz")
                currentIndex: root.sel ? rateRow.opts.findIndex(r => DM.fmtRate(r) === DM.fmtRate(root.sel.rate)) : -1
                onSelected: (index, option) => {
                    root.setPending(root.selectedName, { rate: rateRow.opts[index] });
                    currentIndex = Qt.binding(() => root.sel ? rateRow.opts.findIndex(r => DM.fmtRate(r) === DM.fmtRate(root.sel.rate)) : -1);
                }
            }
        }

        SettingRow {
            id: scaleRow
            readonly property var values: {
                const v = [1, 1.25, 1.5, 2];
                if (root.sel && !v.includes(root.sel.scale))
                    v.push(root.sel.scale);
                return v;
            }
            icon: "density_medium"
            title: "Scale"
            description: "Size of text and windows"
            showDivider: true
            connected: root.sel !== null
            Segmented {
                options: scaleRow.values.map(v => DM.fmtScale(v) + "×")
                currentIndex: root.sel ? scaleRow.values.indexOf(root.sel.scale) : -1
                onSelected: (index, option) => {
                    root.setPending(root.selectedName, { scale: scaleRow.values[index] });
                    currentIndex = Qt.binding(() => root.sel ? scaleRow.values.indexOf(root.sel.scale) : -1);
                }
            }
        }

        SettingRow {
            icon: "screen_rotation"
            title: "Orientation"
            description: "Rotate the picture"
            showDivider: true
            connected: root.sel !== null
            Dropdown {
                options: ["Landscape", "Portrait (left)", "Landscape (flipped)", "Portrait (right)"]
                currentIndex: root.sel && root.sel.transform <= 3 ? root.sel.transform : -1
                onSelected: (index, option) => {
                    root.setPending(root.selectedName, { transform: index });
                    currentIndex = Qt.binding(() => root.sel && root.sel.transform <= 3 ? root.sel.transform : -1);
                }
            }
        }
    }

    // ── Apply ──────────────────────────────────
    Card {
        SettingRow {
            icon: root.confirming ? "help" : "check_circle"
            title: root.confirming ? "Keep these settings?" : (root.dirty ? "Unapplied changes" : "No changes")
            description: root.confirming
                         ? ("Going back to the previous settings in " + root.secondsLeft + " s.")
                         : (root.statusText !== "" ? root.statusText
                            : (root.dirty ? "Apply to try them; you get 15 seconds to keep or undo."
                                          : "Saved to ~/.config/sunbird/monitors.lua when applied."))

            PillButton {
                visible: !root.confirming && root.dirty
                text: "Reset"
                onClicked: root.resetPending()
            }
            PillButton {
                visible: !root.confirming
                enabled: root.dirty && !applyProc.running
                primary: true
                text: "Apply"
                onClicked: root.apply()
            }
            PillButton {
                visible: root.confirming
                text: "Revert"
                onClicked: root.revert()
            }
            PillButton {
                visible: root.confirming
                primary: true
                text: "Keep"
                onClicked: root.keep()
            }
        }
    }

    // ── Brightness ─────────────────────────────
    SectionLabel {
        text: "Brightness"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            readonly property bool ownsBacklight: root.selBuiltin && Brightness.available
            icon: "brightness_medium"
            title: "Brightness"
            description: ownsBacklight
                         ? "Screen backlight level"
                         : (root.selBuiltin ? "No backlight hardware detected"
                                            : "Only built-in screens are supported")
            connected: ownsBacklight
            hint: root.selBuiltin ? "not available" : "needs ddcutil"
            SliderControl {
                id: brightSlider
                value: Brightness.value
                onMoved: function(v) {
                    Brightness.set(v);
                }
                Binding on value {
                    value: Brightness.value
                    when: !brightSlider.pressed
                }
            }
        }
    }

    // ── Night Light ────────────────────────────
    SectionLabel {
        text: "Night light"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "bedtime"
            title: "Night light"
            readonly property bool inWindow: {
                const s = String(Config.display.nightSchedule || "").trim();
                if (s === "always") return true;
                const p = s.split("-").map(x => {
                    const m = /^(\d{1,2})(?::(\d{2}))?$/.exec(x.trim());
                    return m ? (Number(m[1]) % 24) * 60 + Number(m[2] || 0) : -1;
                });
                if (p.length !== 2 || p[0] < 0 || p[1] < 0) return false;
                const now = Time.hours * 60 + Time.minutes;
                return p[0] > p[1] ? (now >= p[0] || now < p[1]) : (now >= p[0] && now < p[1]);
            }
            description: !root.sunsetInstalled
                         ? "Needs hyprsunset: sudo pacman -S hyprsunset"
                         : (Config.display.nightLight
                            ? (inWindow ? "Active now — warmer colours to ease eye strain"
                                        : "Waiting for schedule (" + Config.display.nightSchedule.split("-").map(x => x.indexOf(":") >= 0 ? x : (x + ":00")).join(" – ") + ")")
                            : "Warmer colours to ease eye strain")
            Toggle {
                checked: Config.display.nightLight
                onToggled: function(c) { root.settings.change("display.nightLight", c); }
            }
        }

        SettingRow {
            icon: "thermostat"
            title: "Strength"
            description: "Colour temperature warmth"
            showDivider: true
            SliderControl {
                id: nightSlider
                minimumValue: 0
                maximumValue: 100
                unit: "%"
                // 0 % = 6500 K (no change), 100 % = 2500 K (very warm)
                Binding on value { value: (6500 - Config.display.nightTemp) / 4000; when: !nightSlider.pressed }
                onMoved: function(v) { root.settings.change("display.nightTemp", Math.round(6500 - v * 4000)); }
            }
        }

        SettingRow {
            icon: "schedule"
            title: "Schedule"
            description: "When to activate night light"
            showDivider: true
            Dropdown {
                readonly property var keys: ["20-07", "22-06", "always"]
                options: ["20:00 – 07:00", "22:00 – 06:00", "Always on"]
                currentIndex: Math.max(0, keys.indexOf(Config.display.nightSchedule))
                onSelected: function(i, opt) { root.settings.change("display.nightSchedule", keys[i]); }
            }
        }
    }
}
