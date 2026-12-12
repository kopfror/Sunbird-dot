import QtQuick 2.15
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.config
import qs.services
import "../components"

// Settings > Storage: a ring that shows how full the computer is; Scan (only when pressed) colours it by what uses
// the space (scripts/storage-scan.py), and each part opens to what is inside: apps to uninstall, cache to clear.
// Everything that deletes asks first, on the row itself.
ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    // [{ mount, size, used, avail, pct }] in bytes, from df (real disks only; the boot partition is left out)
    property var disks: []
    readonly property var rootDisk: disks.find(d => d.mount === "/") ?? null
    readonly property var otherDisks: disks.filter(d => d.mount !== "/")
    // the scan: { used, parts, system, home, apps, cache, models, pacmanCache, trash } (see storage-scan.py)
    property var scan: null
    property date scannedAt: new Date()
    property date now: new Date()
    // the row asking "are you sure?": "app:PKG", "cache:NAME", "trash", "pacman" or ""
    property string confirmKey: ""
    // the part under the mouse (ring or list): the ring shows it in the middle
    property string hoverKey: ""
    // the parts opened (key -> true); all closed when the page opens
    property var openParts: ({})
    // after a clean-up: the space used before it, and how much it freed
    property real usedBefore: 0
    property real freed: 0

    function isOpen(key: string): bool {
        return root.openParts[key] === true;
    }
    function toggleOpen(key: string): void {
        const o = Object.assign({}, root.openParts);
        o[key] = !o[key];
        root.openParts = o;
        root.confirmKey = "";
    }
    // the parts biggest first: the ring goes round in this order and the list follows it
    readonly property var sortedParts: scan ? scan.parts.slice().sort((a, b) => b.size - a.size) : []
    function rankOf(key: string): int {
        return root.sortedParts.findIndex(p => p.key === key);
    }
    function part(key: string): var {
        return root.scan ? (root.scan.parts.find(p => p.key === key) ?? null) : null;
    }

    readonly property string scanner: Quickshell.shellDir + "/scripts/storage-scan.py"
    // fixed order, one hue per part (checked for colour-blind and dark-surface contrast); Other is plain grey
    readonly property var partColors: ({
        system: "#338ced", apps: "#e76624", user: "#00a888", models: "#d28e05",
        cache: "#e24d8b", logs: "#0aac23", trash: "#9887ef", other: "#5c5c5c"
    })

    function human(b: real): string {
        const u = ["B", "KB", "MB", "GB", "TB"];
        let i = 0;
        while (b >= 1024 && i < u.length - 1) {
            b /= 1024;
            i++;
        }
        return (i >= 3 ? b.toFixed(1) : Math.round(b)) + " " + u[i];
    }
    function percent(part: real, whole: real): string {
        if (whole <= 0)
            return "";
        const p = part / whole * 100;
        return p < 1 ? "<1%" : Math.round(p) + "%";
    }
    function ago(): string {
        const s = Math.max(0, (root.now - root.scannedAt) / 1000);
        if (s < 60)
            return "just now";
        if (s < 3600)
            return Math.floor(s / 60) + " min ago";
        return Math.floor(s / 3600) + " h ago";
    }

    function rescan(): void {
        root.confirmKey = "";
        dfProc.running = true;
        scanProc.running = true;
    }
    // a clean-up is starting: remember the space used, to say afterwards how much it freed
    function beforeCleaning(): void {
        root.usedBefore = root.scan ? root.scan.used : 0;
    }

    // A step that needs the password (uninstall, package cache): Sunbird's password window asks, with the plain
    // words given here (scripts/as-admin.sh); the row shows it working, the ring says how it went, then a new scan
    property string busyKey: ""
    property string actionMsg: ""
    property bool actionOk: true
    function runAdmin(key: string, title: string, detail: string, doneText: string, cmd: var): void {
        root.beforeCleaning();
        root.busyKey = key;
        root.actionMsg = "";
        adminProc.doneText = doneText;
        adminProc.command = ["bash", Quickshell.shellDir + "/scripts/as-admin.sh", title, detail, "--"].concat(cmd);
        adminProc.running = true;
    }

    // Uninstall: first what would go (pacman can tell without the password), then the question on the row
    property var preview: null      // { pkg, names: [...], size, error }
    function askUninstall(pkg: string): void {
        root.confirmKey = "app:" + pkg;
        root.preview = null;
        previewProc.pkg = pkg;
        previewProc.command = ["pacman", "-Rsp", "--print-format", "%n %s", "--", pkg];
        previewProc.running = true;
    }
    function previewText(name: string): string {
        const p = root.preview;
        if (!p)
            return "Checking what goes…";
        if (p.error)
            return p.error;
        const others = p.names.filter(n => n !== p.pkg);
        return "Uninstall " + name + "? Frees " + root.human(p.size)
            + (others.length ? " (with " + others.length + " package" + (others.length > 1 ? "s" : "") + " only it used: "
               + others.slice(0, 3).join(", ") + (others.length > 3 ? "…" : "") + ")" : "") + ".";
    }
    function runClean(args: var): void {
        root.beforeCleaning();
        cleanProc.command = ["python3", root.scanner].concat(args);
        cleanProc.running = true;
    }

    Process {
        id: dfProc
        running: true
        command: ["df", "-B1", "--output=target,size,used,avail,fstype", "-x", "tmpfs", "-x", "devtmpfs",
                  "-x", "efivarfs", "-x", "squashfs", "-x", "overlay"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                const lines = text.trim().split("\n").slice(1);
                for (const l of lines) {
                    const p = l.trim().split(/\s+/);
                    if (p.length < 5 || Number(p[1]) <= 0)
                        continue;
                    // the boot partition: small, the system's own, nothing to do there
                    if (p[0] === "/boot" || p[0].startsWith("/boot/") || p[0] === "/efi")
                        continue;
                    out.push({ mount: p[0], size: Number(p[1]), used: Number(p[2]), avail: Number(p[3]),
                               pct: Number(p[2]) / Number(p[1]) });
                }
                root.disks = out;
            }
        }
    }

    // the scan starts only when the user presses Scan
    Process {
        id: scanProc
        command: ["python3", root.scanner, "scan"]
        stdout: StdioCollector {
            onStreamFinished: {
                let s = null;
                try {
                    s = JSON.parse(text);
                } catch (e) {}
                if (!s)
                    return;
                if (root.usedBefore > 0) {
                    root.freed = Math.max(0, root.usedBefore - s.used);
                    root.usedBefore = 0;
                    if (root.freed > 1048576)
                        freedHide.restart();
                    else
                        root.freed = 0;
                }
                ring.reveal = 0;
                root.scan = s;
                root.scannedAt = new Date();
                root.now = root.scannedAt;
                revealAnim.restart();
            }
        }
    }

    Process {
        id: cleanProc
        property string doneText: ""        // said on the ring when it worked (moving an app to the Trash)
        stderr: StdioCollector { id: cleanErr }
        onExited: code => {
            if (doneText !== "") {
                root.busyKey = "";
                root.actionOk = code === 0;
                root.actionMsg = code === 0 ? doneText
                    : "It did not work" + (cleanErr.text.trim() ? ": " + cleanErr.text.trim().split("\n").pop() : ".");
                if (code !== 0)
                    root.usedBefore = 0;
                actionHide.restart();
                doneText = "";
            }
            root.rescan();
        }
    }

    Process {
        id: previewProc
        property string pkg: ""
        stdout: StdioCollector { id: previewOut }
        stderr: StdioCollector { id: previewErr }
        onExited: code => {
            if (code !== 0) {
                // another app needs it: say which, and offer no "Yes"
                const m = previewErr.text.match(/required by (\S+)/);
                root.preview = { pkg: pkg, names: [], size: 0,
                                 error: m ? "Can't uninstall: " + m[1].replace(/'/g, "") + " needs it." : "Can't uninstall this one." };
                return;
            }
            const names = [];
            let size = 0;
            for (const l of previewOut.text.trim().split("\n")) {
                const p = l.trim().split(/\s+/);
                if (p.length >= 2) {
                    names.push(p[0]);
                    size += Number(p[1]) || 0;
                }
            }
            root.preview = { pkg: pkg, names: names, size: size, error: "" };
        }
    }

    Process {
        id: adminProc
        property string doneText: ""
        stderr: StdioCollector { id: adminErr }
        onExited: code => {
            root.busyKey = "";
            if (code === 0) {
                root.actionOk = true;
                root.actionMsg = doneText;
            } else {
                root.actionOk = false;
                root.usedBefore = 0;
                const last = adminErr.text.trim().split("\n").pop();
                root.actionMsg = code === 126 ? "Cancelled: nothing was changed."
                    : code === 127 ? "Not allowed: nothing was changed."
                    : "It did not work" + (last ? ": " + last.replace(/^error:\s*/, "") : ".");
            }
            actionHide.restart();
            root.rescan();
        }
    }
    Timer {
        id: actionHide
        interval: 9000
        onTriggered: root.actionMsg = ""
    }

    Timer {
        interval: 30000
        repeat: true
        running: root.scan !== null
        onTriggered: root.now = new Date()
    }
    Timer {
        id: freedHide
        interval: 8000
        onTriggered: root.freed = 0
    }

    Text {
        text: "Storage"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── The ring ──────────────────────────────
    Card {
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 24
            spacing: 32

            Item {
                id: ring
                implicitWidth: 196
                implicitHeight: 196
                // 0..1 while the parts sweep in after the first scan
                property real reveal: 1
                readonly property real total: root.rootDisk ? root.rootDisk.size : 0
                readonly property real thickness: 16
                readonly property real gap: 0.03   // radians between parts: the card shows through

                NumberAnimation {
                    id: revealAnim
                    target: ring
                    property: "reveal"
                    from: 0
                    to: 1
                    duration: 1100
                    easing.type: Easing.OutCubic
                }
                onRevealChanged: canvas.requestPaint()

                Canvas {
                    id: canvas
                    anchors.fill: parent
                    antialiasing: true
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        const c = width / 2;
                        const r = c - 14;
                        ctx.lineCap = "butt";
                        // the track: the whole disk
                        ctx.globalAlpha = 1;
                        ctx.lineWidth = ring.thickness;
                        ctx.strokeStyle = Palette.surfaceElevated;
                        ctx.beginPath();
                        ctx.arc(c, c, r, 0, Math.PI * 2);
                        ctx.stroke();
                        // while scanning only the running light shows on the track
                        if (ring.total <= 0 || scanProc.running)
                            return;
                        const start0 = -Math.PI / 2;
                        if (!root.scan) {
                            // before a scan: just how full it is
                            const used = root.rootDisk.used / ring.total;
                            ctx.strokeStyle = Palette.muted;
                            ctx.beginPath();
                            ctx.arc(c, c, r, start0, start0 + Math.PI * 2 * used);
                            ctx.stroke();
                            return;
                        }
                        let a = start0;
                        const limit = start0 + Math.PI * 2 * (root.scan.used / ring.total) * ring.reveal;
                        for (const p of root.sortedParts) {
                            if (p.size <= 0)
                                continue;
                            const sweep = Math.PI * 2 * p.size / ring.total;
                            const end = Math.min(a + sweep, limit);
                            if (end > a) {
                                const hovered = root.hoverKey === p.key;
                                ctx.globalAlpha = root.hoverKey === "" || hovered ? 1 : 0.28;
                                ctx.lineWidth = hovered ? ring.thickness + 6 : ring.thickness;
                                ctx.strokeStyle = root.partColors[p.key] ?? Palette.dim;
                                ctx.beginPath();
                                ctx.arc(c, c, r, a, Math.max(a + 0.004, end - (sweep > ring.gap * 2 ? ring.gap : 0)));
                                ctx.stroke();
                            }
                            a += sweep;
                        }
                        ctx.globalAlpha = 1;
                    }

                    Connections {
                        target: root
                        function onScanChanged() { canvas.requestPaint(); }
                        function onHoverKeyChanged() { canvas.requestPaint(); }
                        function onRootDiskChanged() { canvas.requestPaint(); }
                    }
                    Connections {
                        target: scanProc
                        function onRunningChanged() { canvas.requestPaint(); }
                    }
                }

                // while scanning: a light runs round the ring
                Canvas {
                    id: sweeper
                    anchors.fill: parent
                    visible: scanProc.running
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        const c = width / 2;
                        const r = c - 14;
                        ctx.lineWidth = ring.thickness;
                        ctx.lineCap = "round";
                        const steps = 14;
                        for (let i = 0; i < steps; i++) {
                            ctx.globalAlpha = (i + 1) / steps * 0.9;
                            ctx.strokeStyle = Palette.text;
                            ctx.beginPath();
                            ctx.arc(c, c, r, i * 0.08, (i + 1) * 0.08);
                            ctx.stroke();
                        }
                    }
                    RotationAnimation on rotation {
                        running: scanProc.running
                        loops: Animation.Infinite
                        from: 0
                        to: 360
                        duration: 1200
                    }
                }

                // the part under the mouse: found from the angle round the middle
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.scan !== null
                    onExited: root.hoverKey = ""
                    onPositionChanged: mouse => {
                        const c = width / 2;
                        const dx = mouse.x - c, dy = mouse.y - c;
                        const d = Math.sqrt(dx * dx + dy * dy);
                        const r = c - 14;
                        if (Math.abs(d - r) > ring.thickness) {
                            root.hoverKey = "";
                            return;
                        }
                        let ang = Math.atan2(dy, dx) + Math.PI / 2;
                        if (ang < 0)
                            ang += Math.PI * 2;
                        let a = 0, hit = "";
                        for (const p of root.sortedParts) {
                            const sweep = Math.PI * 2 * p.size / ring.total;
                            if (ang >= a && ang < a + sweep) {
                                hit = p.key;
                                break;
                            }
                            a += sweep;
                        }
                        root.hoverKey = hit;
                    }
                    onClicked: if (root.hoverKey !== "") root.toggleOpen(root.hoverKey)
                }

                // the middle: what is used, or the part under the mouse
                Column {
                    anchors.centerIn: parent
                    spacing: 2
                    readonly property var hp: root.part(root.hoverKey)

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: scanProc.running ? "Scanning" : parent.hp ? parent.hp.label : "Used"
                        font.family: "Inter"
                        font.pixelSize: 11
                        color: parent.hp ? (root.partColors[parent.hp.key] ?? Palette.muted) : Palette.muted
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: parent.hp ? root.human(parent.hp.size)
                                        : (root.rootDisk ? root.human(root.scan ? root.scan.used : root.rootDisk.used) : "—")
                        font.family: "Inter"
                        font.pixelSize: 24
                        font.weight: Font.DemiBold
                        color: Palette.text
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: parent.hp ? root.percent(parent.hp.size, ring.total) + " of the disk"
                                        : (root.rootDisk ? "of " + root.human(root.rootDisk.size) : "")
                        font.family: "Inter"
                        font.pixelSize: 11
                        color: Palette.muted
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 6

                Text {
                    text: "THIS COMPUTER"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                    font.letterSpacing: 1.2
                    color: Palette.muted
                }
                Text {
                    text: root.rootDisk ? root.human(root.rootDisk.avail) + " free" : "—"
                    font.family: "Inter"
                    font.pixelSize: 30
                    font.weight: Font.DemiBold
                    color: Palette.text
                }
                Text {
                    Layout.fillWidth: true
                    text: scanProc.running ? "Looking through every folder…"
                        : root.scan ? "Scanned " + root.ago() + ". Hover the ring or open a part below."
                        : "Scan to see what takes up the space, and what you can clear."
                    font.family: "Inter"
                    font.pixelSize: 13
                    color: Palette.muted
                    wrapMode: Text.Wrap
                }
                // how the last change went: done (and what it freed) or why not
                Text {
                    Layout.fillWidth: true
                    visible: root.freed > 0 || root.actionMsg !== ""
                    text: root.actionMsg !== ""
                          ? root.actionMsg + (root.actionOk && root.freed > 0 ? " · freed " + root.human(root.freed) : "")
                          : "Freed " + root.human(root.freed)
                    font.family: "Inter"
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: root.actionOk || root.actionMsg === "" ? "#0aac23" : "#eb6263"
                    wrapMode: Text.Wrap
                }

                // Scan: the one strong button on the page
                Rectangle {
                    Layout.topMargin: 10
                    implicitWidth: scanRow.implicitWidth + 32
                    implicitHeight: 36
                    radius: 18
                    color: scanProc.running ? Palette.surfaceElevated
                         : (scanArea.containsMouse ? Palette.buttonHover : Palette.accent)
                    Behavior on color { ColorAnimation { duration: 150 } }

                    RowLayout {
                        id: scanRow
                        anchors.centerIn: parent
                        spacing: 8
                        Icon {
                            name: root.scan ? "refresh" : "search"
                            size: 16
                            color: scanProc.running ? Palette.muted : Palette.accentText
                        }
                        Text {
                            text: scanProc.running ? "Scanning…" : (root.scan ? "Scan again" : "Scan")
                            font.family: "Inter"
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: scanProc.running ? Palette.muted : Palette.accentText
                        }
                    }

                    MouseArea {
                        id: scanArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !scanProc.running
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.rescan()
                    }
                }
            }
        }
    }

    // ── Other disks (the computer's own is the ring) ──
    SectionLabel {
        text: "Other disks"
        Layout.topMargin: 4
        visible: root.otherDisks.length > 0
    }

    Card {
        visible: root.otherDisks.length > 0
        Repeater {
            model: root.otherDisks

            SettingRow {
                id: diskRow
                required property var modelData
                required property int index
                icon: "storage"
                showDivider: index > 0
                title: modelData.mount
                description: root.human(modelData.used) + " used of " + root.human(modelData.size)
                             + " · " + root.human(modelData.avail) + " free"

                Rectangle {
                    implicitWidth: 160
                    implicitHeight: 6
                    radius: 3
                    color: Palette.surfaceElevated

                    Rectangle {
                        width: parent.width * Math.min(1, diskRow.modelData.pct)
                        height: parent.height
                        radius: 3
                        color: diskRow.modelData.pct > 0.9 ? "#eb6263" : Palette.accent
                    }
                }
            }
        }
    }

    // ── What uses the space: one row per part, each opens to what is inside ──
    SectionLabel {
        text: "What uses the space"
        Layout.topMargin: 4
        visible: root.scan !== null
    }

    Card {
        visible: root.scan !== null

        // one column; each part takes the row of its rank, so the biggest is on top
        GridLayout {
            Layout.fillWidth: true
            columns: 1
            rowSpacing: 0

        PartBlock {
            key: "system"; icon: "settings"
            text: "Linux, drivers and the programs the desktop needs"
            Repeater {
                model: root.scan ? root.scan.system : []
                SubRow {
                    required property var modelData
                    icon: "folder"
                    title: modelData.name
                    description: "System folder (the apps' own files are counted under Apps)"
                    SizeText { bytes: modelData.size }
                }
            }
        }

        PartBlock {
            key: "apps"; icon: "apps"
            text: "Open to uninstall one; their files count under Your files"
            Repeater {
                model: root.scan ? root.scan.apps : []
                SubRow {
                    id: appRow
                    required property var modelData
                    readonly property bool asking: root.confirmKey === "app:" + modelData.pkg
                    readonly property bool busy: root.busyKey === "app:" + modelData.pkg
                    readonly property bool canGo: modelData.local === true
                                                  || (root.preview !== null && root.preview.pkg === modelData.pkg && !root.preview.error)
                    icon: busy ? "hourglass_top" : "apps"
                    image: busy ? "" : (modelData.icon || "")   // the app's own icon; "apps" when it has none
                    title: modelData.name
                    readonly property bool local: modelData.local === true
                    description: busy ? (local ? "Moving to the Trash…" : "Uninstalling… (asks for your password)")
                               : asking && local ? "Uninstall " + modelData.name + "? Moves " + modelData.whereShown + " ("
                                 + root.human(modelData.size) + ") and its menu entry to the Trash, so you can bring it back."
                                 + ((modelData.data || 0) > 0 ? " Its " + root.human(modelData.data) + " of files in your home folder stay." : "")
                               : asking ? root.previewText(modelData.name)
                                 + ((modelData.data || 0) > 0 ? " Its " + root.human(modelData.data) + " of files in your home folder stay." : "")
                               : local ? "Installed by hand in " + modelData.whereShown + ((modelData.data || 0) > 0
                                 ? " · " + root.human(modelData.size) + " app + " + root.human(modelData.data) + " of its files" : "")
                               : (modelData.data || 0) > 0
                                 ? modelData.pkg + " · " + root.human(modelData.size) + " app + " + root.human(modelData.data) + " of its files in your home folder"
                                 : modelData.pkg
                    RowLayout {
                        spacing: 8
                        // the app and what it keeps in the home folder (Steam's games, Discord's updates)
                        SizeText { bytes: appRow.modelData.size + (appRow.modelData.data || 0); visible: !appRow.asking && !appRow.busy }
                        Chip {
                            text: "Uninstall"
                            visible: !appRow.asking && !appRow.busy && root.busyKey === ""
                            onClicked: appRow.local ? root.confirmKey = "app:" + appRow.modelData.pkg
                                                    : root.askUninstall(appRow.modelData.pkg)
                        }
                        Chip {
                            text: "Yes, uninstall"
                            visible: appRow.asking && appRow.canGo
                            checked: true
                            onClicked: {
                                root.confirmKey = "";
                                if (appRow.local) {         // no password: it goes to the Trash
                                    root.busyKey = "app:" + appRow.modelData.pkg;
                                    cleanProc.doneText = "Moved " + appRow.modelData.name + " to the Trash";
                                    root.runClean(["remove-local", appRow.modelData.pkg.replace(/^local:/, "")]);
                                    return;
                                }
                                const n = root.preview.names.length;
                                root.runAdmin("app:" + appRow.modelData.pkg, "Uninstall " + appRow.modelData.name,
                                              "Removes " + appRow.modelData.name
                                              + (n > 1 ? " and " + (n - 1) + " package" + (n > 2 ? "s" : "") + " only it used" : "")
                                              + ", freeing " + root.human(root.preview.size) + ".",
                                              "Uninstalled " + appRow.modelData.name,
                                              ["pacman", "-Rns", "--noconfirm", "--", appRow.modelData.pkg]);
                            }
                        }
                        Chip { text: "Cancel"; visible: appRow.asking; onClicked: root.confirmKey = "" }
                    }
                }
            }
        }

        PartBlock {
            key: "user"; icon: "folder"
            text: "Your home folder; open to see the biggest folders"
            Repeater {
                model: root.scan ? root.scan.home : []
                SubRow {
                    required property var modelData
                    icon: "folder"
                    title: "~/" + modelData.name
                    SizeText { bytes: modelData.size }
                }
            }
        }

        // AI models: shown, never cleared from here
        PartBlock {
            key: "models"; icon: "neurology"
            text: "Downloaded AI models (kept: they are slow to download again)"
            Repeater {
                model: root.scan ? root.scan.models : []
                SubRow {
                    required property var modelData
                    icon: "neurology"
                    title: modelData.name
                    description: "Models AI and voice apps use. Not cleared with the cache."
                    SizeText { bytes: modelData.size }
                }
            }
        }

        PartBlock {
            key: "cache"; icon: "cached"
            text: "Temporary files apps can make again; open to clear them"

            // downloaded packages pacman keeps: the newest of each stays (to go back if an update breaks)
            SubRow {
                id: pacRow
                readonly property bool asking: root.confirmKey === "pacman"
                visible: root.scan !== null && root.scan.pacmanCache > 0
                icon: "inventory_2"
                title: "Downloaded packages"
                readonly property bool busy: root.busyKey === "pacman"
                description: busy ? "Cleaning… (asks for your password)"
                           : asking ? "Delete old downloaded packages? The newest of each stays."
                           : "Updates already installed; the newest copy of each is kept"
                RowLayout {
                    spacing: 8
                    SizeText { bytes: root.scan ? root.scan.pacmanCache : 0; visible: !pacRow.asking }
                    Chip { text: "Clean"; visible: !pacRow.asking && !pacRow.busy && root.busyKey === ""; onClicked: root.confirmKey = "pacman" }
                    Chip {
                        text: "Yes, clean"
                        visible: pacRow.asking
                        checked: true
                        onClicked: {
                            root.confirmKey = "";
                            root.runAdmin("pacman", "Clean downloaded packages",
                                          "Deletes old copies of updates already installed. The newest of each stays.",
                                          "Old downloaded packages deleted",
                                          ["sh", "-c", "paccache -rk1 && paccache -ruk0"]);
                        }
                    }
                    Chip { text: "Cancel"; visible: pacRow.asking; onClicked: root.confirmKey = "" }
                }
            }
            Repeater {
                model: root.scan ? root.scan.cache : []
                SubRow {
                    id: cacheRow
                    required property var modelData
                    readonly property bool asking: root.confirmKey === "cache:" + modelData.name
                    icon: "cached"
                    title: modelData.name
                    description: asking ? "Delete this cache? The app makes it again when it needs it (it may be slower the first time)."
                                        : "~/.cache/" + modelData.name
                    RowLayout {
                        spacing: 8
                        SizeText { bytes: cacheRow.modelData.size; visible: !cacheRow.asking }
                        Chip {
                            text: "Delete"
                            visible: !cacheRow.asking
                            onClicked: root.confirmKey = "cache:" + cacheRow.modelData.name
                        }
                        Chip {
                            text: "Yes, delete"
                            visible: cacheRow.asking
                            checked: true
                            onClicked: {
                                root.confirmKey = "";
                                root.runClean(["clean-cache", cacheRow.modelData.name]);
                            }
                        }
                        Chip { text: "Cancel"; visible: cacheRow.asking; onClicked: root.confirmKey = "" }
                    }
                }
            }
        }

        PartBlock {
            key: "logs"; icon: "description"; expandable: false
            text: "The system's records of what happened"
        }

        PartBlock {
            key: "trash"; icon: "delete"
            expandable: root.scan !== null && root.scan.trash > 0
            text: "Deleted files waiting in the Trash; open to empty it"
            SubRow {
                id: trashRow
                readonly property bool asking: root.confirmKey === "trash"
                icon: "delete_forever"
                title: "Empty the Trash"
                description: asking ? "Empty the Trash? These files are gone for good." : "Deletes the files in the Trash for good"
                RowLayout {
                    spacing: 8
                    Chip { text: "Empty"; visible: !trashRow.asking; onClicked: root.confirmKey = "trash" }
                    Chip {
                        text: "Yes, empty"
                        visible: trashRow.asking
                        checked: true
                        onClicked: {
                            root.confirmKey = "";
                            root.runClean(["empty-trash"]);
                        }
                    }
                    Chip { text: "Cancel"; visible: trashRow.asking; onClicked: root.confirmKey = "" }
                }
            }
        }

        PartBlock {
            key: "other"; icon: "help"; expandable: false
            text: "Parts that need the password to read, swap and the rest"
        }
        }
    }

    // One part of the scan: colour, name, a bar of its share, size and an arrow; a click opens what is inside
    // (it slides open). Hovering it lights its piece of the ring.
    component PartBlock: ColumnLayout {
        id: pb
        property string key: ""
        property string icon: ""
        property string text: ""
        readonly property int rank: root.rankOf(key)
        readonly property bool first: rank === 0
        property bool expandable: true
        default property alias body: inner.data
        readonly property var part: root.part(key)
        readonly property bool open: expandable && root.isOpen(key)
        readonly property color tint: root.partColors[key] ?? Palette.dim
        visible: part !== null
        Layout.fillWidth: true
        Layout.row: Math.max(0, rank)
        Layout.column: 0
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Palette.border
            visible: !pb.first
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 64
            color: headArea.containsMouse || root.hoverKey === pb.key ? Palette.cardHover : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 16
                spacing: 14

                Rectangle {
                    implicitWidth: 32
                    implicitHeight: 32
                    radius: 10
                    color: Qt.rgba(pb.tint.r, pb.tint.g, pb.tint.b, 0.16)
                    Icon {
                        anchors.centerIn: parent
                        name: pb.icon
                        size: 17
                        color: pb.tint
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: pb.part ? pb.part.label : ""
                        font.family: "Inter"
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Palette.text
                    }
                    Text {
                        Layout.fillWidth: true
                        text: pb.text
                        font.family: "Inter"
                        font.pixelSize: 11
                        color: Palette.muted
                        elide: Text.ElideRight
                    }
                }

                // its share of what is used
                Rectangle {
                    implicitWidth: 110
                    implicitHeight: 6
                    radius: 3
                    color: Palette.surfaceElevated
                    Rectangle {
                        width: pb.part && root.scan && root.scan.used > 0
                               ? Math.max(3, parent.width * pb.part.size / root.scan.used * ring.reveal) : 0
                        height: parent.height
                        radius: 3
                        color: pb.tint
                    }
                }
                Text {
                    text: pb.part && root.scan ? root.percent(pb.part.size, root.scan.used) : ""
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    color: Palette.muted
                    Layout.preferredWidth: 34
                    horizontalAlignment: Text.AlignRight
                }
                Text {
                    text: pb.part ? root.human(pb.part.size) : ""
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 12
                    color: Palette.text
                    Layout.preferredWidth: 64
                    horizontalAlignment: Text.AlignRight
                }
                Icon {
                    name: "expand_more"
                    size: 20
                    color: Palette.muted
                    opacity: pb.expandable ? 1 : 0
                    rotation: pb.open ? 180 : 0
                    Behavior on rotation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                }
            }

            MouseArea {
                id: headArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: pb.expandable ? Qt.PointingHandCursor : Qt.ArrowCursor
                onEntered: root.hoverKey = pb.key
                onExited: if (root.hoverKey === pb.key) root.hoverKey = ""
                onClicked: if (pb.expandable) root.toggleOpen(pb.key)
            }
        }

        // what is inside: slides open
        Item {
            id: bodyBox
            property real openHeight: pb.open ? inner.implicitHeight : 0
            Behavior on openHeight { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Layout.fillWidth: true
            Layout.preferredHeight: openHeight
            clip: true
            visible: openHeight > 0.5

            ColumnLayout {
                id: inner
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 0
            }
        }
    }

    // A row inside an open part: on a slightly lower ground, in from the left
    component SubRow: SettingRow {
        showDivider: true
        color: Palette.surfaceLow
    }

    component SizeText: Text {
        property real bytes: 0
        text: root.human(bytes)
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 12
        color: Palette.text
    }
}
