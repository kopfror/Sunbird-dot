pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.config
import qs.theme
import qs.components
import "graphLayout.js" as GL

// Interactive Obsidian-like notes graph view with Canvas rendering, Barnes-Hut
// force-directed layout, pan/zoom/node-drag, hover neighbour highlight, search,
// and a Markdown side preview card with clickable [[wikilinks]].
Item {
    id: view

    property bool active: true
    signal closeRequested()
    signal statsChanged(int nodes, int edges, real fps)

    // Graph state
    property var sim: null
    property string vaultPath: ""
    property bool loadingGraph: false
    property string errorText: ""
    property int nodeCount: 0
    property int realNoteCount: 0
    property int ghostCount: 0
    property int edgeCount: 0
    property bool settling: false

    // Camera transform: screen = world * zoom + pan
    property real zoom: 1.0
    property real panX: 0
    property real panY: 0
    property bool userMovedCamera: false

    // Interaction state
    property int hoveredIdx: -1
    property int selectedIdx: -1
    property int draggedIdx: -1
    property string searchQuery: ""
    property var matchSet: ({})
    property var matchIndices: []
    property int matchCursor: -1
    property var hoverNeighborSet: ({})

    // Preview card state
    property var selectedNoteData: null
    property bool loadingNote: false
    property string pendingNoteId: ""

    // FPS tracking while physics/animation runs
    property real measuredFps: 0
    property int _fpsFrames: 0
    property real _fpsWindowStart: 0

    readonly property string scriptPath: Paths.scriptsDir + "/notes-index.py"

    focus: true
    Keys.onEscapePressed: event => {
        event.accepted = true;
        view.closeRequested();
    }

    onActiveChanged: {
        if (active) {
            forceActiveFocus();
            if (!sim && !loadingGraph)
                reloadGraph();
        }
    }

    Component.onCompleted: {
        if (active)
            reloadGraph();
    }

    // ---- Helpers ------------------------------------------------------------

    function worldToScreenX(wx: real): real {
        return wx * zoom + panX;
    }
    function worldToScreenY(wy: real): real {
        return wy * zoom + panY;
    }
    function screenToWorldX(sx: real): real {
        return (sx - panX) / zoom;
    }
    function screenToWorldY(sy: real): real {
        return (sy - panY) / zoom;
    }

    function reloadGraph(): void {
        loadingGraph = true;
        errorText = "";
        graphProc.running = false;
        graphProc.running = true;
    }

    function openExternal(filePath: string): void {
        if (!filePath)
            return;
        Quickshell.execDetached(["xdg-open", filePath]);
    }

    function fitToView(): void {
        if (!sim || sim.n === 0 || graphCanvas.width <= 0 || graphCanvas.height <= 0)
            return;
        const b = GL.computeBounds(sim);
        const pad = sim.n > 200 ? 120 : 150;
        const bw = Math.max(80, b.maxX - b.minX + pad);
        const bh = Math.max(80, b.maxY - b.minY + pad);
        const availW = Math.max(200, graphCanvas.width - (selectedIdx >= 0 ? 376 : 48));
        const availH = Math.max(200, graphCanvas.height - 64);
        const z = Math.max(0.1, Math.min(2.0, Math.min(availW / bw, availH / bh)));
        const cx = (b.minX + b.maxX) * 0.5;
        const cy = (b.minY + b.maxY) * 0.5;
        zoom = z;
        panX = (availW * 0.5 + 24) - cx * z;
        panY = (graphCanvas.height * 0.5) - cy * z;
        graphCanvas.requestPaint();
    }

    function centerOnNode(idx: int): void {
        if (!sim || idx < 0 || idx >= sim.n)
            return;
        const availW = Math.max(200, graphCanvas.width - (selectedIdx >= 0 ? 360 : 0));
        if (zoom < 0.75)
            zoom = 1.05;
        panX = availW * 0.5 - sim.x[idx] * zoom;
        panY = graphCanvas.height * 0.5 - sim.y[idx] * zoom;
        graphCanvas.requestPaint();
    }

    function reheat(alphaVal: real): void {
        if (!sim || sim.n === 0)
            return;
        sim.alpha = Math.max(sim.alpha, alphaVal);
        sim.tickCount = Math.min(sim.tickCount, Math.max(0, sim.maxTicks - 80));
        settling = true;
        _fpsFrames = 0;
        _fpsWindowStart = Date.now();
        simTimer.running = true;
    }

    function relayout(): void {
        if (!sim || sim.n === 0)
            return;
        sim.alpha = 1.0;
        sim.tickCount = 0;
        settling = true;
        _fpsFrames = 0;
        _fpsWindowStart = Date.now();
        simTimer.running = true;
    }

    function updateHoverNeighbors(idx: int): void {
        const set = {};
        if (sim && idx >= 0 && idx < sim.n) {
            set[idx] = true;
            const nb = sim.adj[idx];
            for (let i = 0; i < nb.length; i++)
                set[nb[i]] = true;
        }
        hoverNeighborSet = set;
    }

    function updateSearchMatches(): void {
        const q = GL.normSearch(searchQuery.trim());
        const set = {};
        const arr = [];
        if (sim && q.length > 0) {
            for (let i = 0; i < sim.n; i++) {
                if (sim.searchHaystack[i].indexOf(q) >= 0) {
                    set[i] = true;
                    arr.push(i);
                }
            }
        }
        matchSet = set;
        matchIndices = arr;
        matchCursor = -1;
        graphCanvas.requestPaint();
    }

    function focusNextMatch(): void {
        if (matchIndices.length === 0)
            return;
        matchCursor = (matchCursor + 1) % matchIndices.length;
        const idx = matchIndices[matchCursor];
        selectNode(idx, true);
    }

    function hitTest(sx: real, sy: real): int {
        if (!sim || sim.n === 0)
            return -1;
        const wx = screenToWorldX(sx);
        const wy = screenToWorldY(sy);
        const pad = Math.max(5.0 / zoom, 3.0);
        let best = -1;
        let bestDistSq = 1e18;
        const x = sim.x;
        const y = sim.y;
        const rad = sim.radius;
        for (let i = 0; i < sim.n; i++) {
            const dx = wx - x[i];
            const dy = wy - y[i];
            const r = rad[i] + pad;
            const d2 = dx * dx + dy * dy;
            if (d2 <= r * r && d2 < bestDistSq) {
                bestDistSq = d2;
                best = i;
            }
        }
        return best;
    }

    function selectNode(idx: int, shouldCenter: bool): void {
        if (!sim || idx < 0 || idx >= sim.n) {
            selectedIdx = -1;
            selectedNoteData = null;
            graphCanvas.requestPaint();
            return;
        }
        selectedIdx = idx;
        if (shouldCenter)
            centerOnNode(idx);
        else
            graphCanvas.requestPaint();

        const nid = sim.ids[idx];
        pendingNoteId = nid;
        loadingNote = true;
        noteProc.running = false;
        noteProc.command = ["python3", view.scriptPath, "note", nid];
        noteProc.running = true;
    }

    function jumpToNoteByName(target: string): void {
        if (!sim || !target)
            return;
        let idx = sim.idToIdx[target];
        if (idx === undefined) {
            const norm = GL.normSearch(target);
            for (let i = 0; i < sim.n; i++) {
                if (GL.normSearch(sim.ids[i]) === norm || GL.normSearch(sim.titles[i]) === norm) {
                    idx = i;
                    break;
                }
            }
        }
        if (idx !== undefined)
            selectNode(idx, true);
    }

    // ---- Processes ----------------------------------------------------------

    Process {
        id: graphProc
        command: ["python3", view.scriptPath, "graph"]
        stdout: StdioCollector {
            onStreamFinished: {
                view.loadingGraph = false;
                let data;
                try {
                    data = JSON.parse(this.text);
                } catch (e) {
                    view.errorText = "Could not parse graph JSON: " + e;
                    return;
                }
                if (data.error) {
                    view.errorText = String(data.error);
                    return;
                }
                view.vaultPath = String(data.vault || "");
                const nodes = Array.isArray(data.nodes) ? data.nodes : [];
                const edges = Array.isArray(data.edges) ? data.edges : [];
                const s = GL.createSimulation(nodes, edges);
                // Run a few warmup steps synchronously so initial frame is already structured
                const warmup = s.n > 500 ? 6 : 16;
                for (let i = 0; i < warmup; i++)
                    GL.stepSimulation(s);
                view.sim = s;
                view.nodeCount = s.n;
                view.edgeCount = s.m;
                let ghosts = 0;
                for (let i = 0; i < s.n; i++)
                    if (s.ghost[i]) ghosts++;
                view.ghostCount = ghosts;
                view.realNoteCount = s.n - ghosts;
                view.hoveredIdx = -1;
                view.selectedIdx = -1;
                view.selectedNoteData = null;
                view.hoverNeighborSet = ({});
                view.userMovedCamera = false;
                view.updateSearchMatches();
                view.fitToView();
                view.statsChanged(view.nodeCount, view.edgeCount, view.measuredFps);

                if (s.n > 0) {
                    view.settling = true;
                    view._fpsFrames = 0;
                    view._fpsWindowStart = Date.now();
                    simTimer.running = true;
                } else {
                    view.settling = false;
                    simTimer.running = false;
                }
            }
        }
    }

    Process {
        id: noteProc
        stdout: StdioCollector {
            onStreamFinished: {
                view.loadingNote = false;
                try {
                    const data = JSON.parse(this.text);
                    if (!data.error)
                        view.selectedNoteData = data;
                } catch (e) {
                    // Ignore malformed output
                }
            }
        }
    }

    // ---- Physics animation loop ---------------------------------------------

    Timer {
        id: simTimer
        interval: 16
        repeat: true
        running: false
        onTriggered: {
            if (!view.sim || !view.active) {
                running = false;
                view.settling = false;
                return;
            }
            const more = GL.stepSimulation(view.sim);
            if (!view.userMovedCamera && view.sim.tickCount % 8 === 0)
                view.fitToView();
            else
                graphCanvas.requestPaint();

            view._fpsFrames++;
            const now = Date.now();
            const dt = now - view._fpsWindowStart;
            if (dt >= 400) {
                view.measuredFps = (view._fpsFrames * 1000.0) / dt;
                view._fpsFrames = 0;
                view._fpsWindowStart = now;
                view.statsChanged(view.nodeCount, view.edgeCount, view.measuredFps);
            }

            if (!more && view.draggedIdx < 0) {
                running = false;
                view.settling = false;
                if (!view.userMovedCamera)
                    view.fitToView();
                view.statsChanged(view.nodeCount, view.edgeCount, view.measuredFps);
            }
        }
    }

    // Repaint if theme colours reload
    Connections {
        target: Theme
        function onPrimaryChanged(): void { graphCanvas.requestPaint(); }
        function onSurfaceChanged(): void { graphCanvas.requestPaint(); }
    }

    // ---- UI Layout ----------------------------------------------------------

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ---- Top toolbar ----------------------------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 56
            color: Theme.surfaceContainerLow

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Tokens.padding.lg
                anchors.rightMargin: Tokens.padding.lg
                spacing: Tokens.spacing.md

                MaterialIcon {
                    icon: "hub"
                    size: 22
                    color: Theme.primary
                }

                ColumnLayout {
                    spacing: 0

                    StyledText {
                        text: "Notes Graph"
                        font.pixelSize: Tokens.font.size.large
                        font.weight: Tokens.font.weight.bold
                        color: Theme.onSurface
                    }

                    StyledText {
                        text: view.loadingGraph
                            ? "Loading vault…"
                            : (view.realNoteCount + " notes"
                               + (view.ghostCount > 0 ? " · " + view.ghostCount + " unresolved" : "")
                               + " · " + view.edgeCount + " links")
                        font.pixelSize: Tokens.font.size.tiny + 1
                        color: Theme.onSurfaceVariant
                    }
                }

                Item { Layout.fillWidth: true }

                // Search input
                Rectangle {
                    id: searchBox
                    Layout.preferredWidth: Math.min(300, Math.max(180, view.width * 0.25))
                    implicitHeight: 36
                    radius: Tokens.rounding.full
                    color: Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: searchInput.activeFocus
                        ? Theme.primary
                        : Theme.alpha(Theme.outlineVariant, 0.5)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 6

                        MaterialIcon {
                            icon: "search"
                            size: 17
                            color: Theme.onSurfaceVariant
                        }

                        TextInput {
                            id: searchInput
                            Layout.fillWidth: true
                            color: Theme.onSurface
                            selectionColor: Theme.primaryContainer
                            selectedTextColor: Theme.onPrimaryContainer
                            font.family: Tokens.font.family.sans
                            font.pixelSize: Tokens.font.size.small + 1
                            clip: true
                            onTextChanged: {
                                view.searchQuery = text;
                                view.updateSearchMatches();
                            }
                            Keys.onReturnPressed: view.focusNextMatch()
                            Keys.onEnterPressed: view.focusNextMatch()
                            Keys.onEscapePressed: {
                                if (text.length > 0) {
                                    text = "";
                                } else {
                                    view.closeRequested();
                                }
                            }

                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: searchInput.text.length === 0
                                text: "Highlight notes or #tags…"
                                color: Theme.alpha(Theme.onSurfaceVariant, 0.7)
                                font.pixelSize: Tokens.font.size.small + 1
                            }
                        }

                        StyledText {
                            visible: view.searchQuery.trim().length > 0
                            text: String(view.matchIndices.length)
                            font.pixelSize: Tokens.font.size.tiny + 1
                            font.weight: Tokens.font.weight.bold
                            color: view.matchIndices.length > 0 ? Theme.primary : Theme.error
                        }

                        MaterialIcon {
                            visible: searchInput.text.length > 0
                            icon: "close"
                            size: 16
                            color: Theme.onSurfaceVariant

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: searchInput.text = ""
                            }
                        }
                    }
                }

                // Toolbar icon buttons
                RowLayout {
                    spacing: Tokens.spacing.xs

                    // Zoom out
                    Rectangle {
                        implicitWidth: 34
                        implicitHeight: 34
                        radius: Tokens.rounding.sm
                        color: zOutMa.containsMouse ? Theme.surfaceContainerHighest : "transparent"
                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: "remove"
                            size: 18
                            color: Theme.onSurfaceVariant
                        }
                        MouseArea {
                            id: zOutMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const cx = graphCanvas.width * 0.5;
                                const cy = graphCanvas.height * 0.5;
                                const oldZ = view.zoom;
                                const newZ = Math.max(0.08, oldZ * 0.8);
                                view.panX = cx - (cx - view.panX) * (newZ / oldZ);
                                view.panY = cy - (cy - view.panY) * (newZ / oldZ);
                                view.zoom = newZ;
                                graphCanvas.requestPaint();
                            }
                        }
                    }

                    // Zoom in
                    Rectangle {
                        implicitWidth: 34
                        implicitHeight: 34
                        radius: Tokens.rounding.sm
                        color: zInMa.containsMouse ? Theme.surfaceContainerHighest : "transparent"
                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: "add"
                            size: 18
                            color: Theme.onSurfaceVariant
                        }
                        MouseArea {
                            id: zInMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const cx = graphCanvas.width * 0.5;
                                const cy = graphCanvas.height * 0.5;
                                const oldZ = view.zoom;
                                const newZ = Math.min(5.0, oldZ * 1.25);
                                view.panX = cx - (cx - view.panX) * (newZ / oldZ);
                                view.panY = cy - (cy - view.panY) * (newZ / oldZ);
                                view.zoom = newZ;
                                graphCanvas.requestPaint();
                            }
                        }
                    }

                    // Fit to view
                    Rectangle {
                        implicitWidth: 34
                        implicitHeight: 34
                        radius: Tokens.rounding.sm
                        color: fitMa.containsMouse ? Theme.surfaceContainerHighest : "transparent"
                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: "fit_screen"
                            size: 18
                            color: Theme.onSurfaceVariant
                        }
                        MouseArea {
                            id: fitMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.fitToView()
                        }
                    }

                    // Refresh vault
                    Rectangle {
                        implicitWidth: 34
                        implicitHeight: 34
                        radius: Tokens.rounding.sm
                        color: refMa.containsMouse ? Theme.surfaceContainerHighest : "transparent"
                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: "refresh"
                            size: 18
                            color: Theme.onSurfaceVariant
                        }
                        MouseArea {
                            id: refMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.reloadGraph()
                        }
                    }

                    // Close panel
                    Rectangle {
                        implicitWidth: 34
                        implicitHeight: 34
                        radius: Tokens.rounding.sm
                        color: clsMa.containsMouse ? Theme.alpha(Theme.error, 0.16) : "transparent"
                        MaterialIcon {
                            anchors.centerIn: parent
                            icon: "close"
                            size: 18
                            color: clsMa.containsMouse ? Theme.error : Theme.onSurfaceVariant
                        }
                        MouseArea {
                            id: clsMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.closeRequested()
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Theme.alpha(Theme.outlineVariant, 0.4)
        }

        // ---- Graph workspace ------------------------------------------------
        Item {
            id: workspace
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            Canvas {
                id: graphCanvas
                anchors.fill: parent
                antialiasing: view.nodeCount <= 500
                renderStrategy: Canvas.Cooperative
                renderTarget: Canvas.FramebufferObject

                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()

                onPaint: {
                    const ctx = getContext("2d");
                    const w = width;
                    const h = height;
                    ctx.clearRect(0, 0, w, h);

                    const s = view.sim;
                    if (!s || s.n === 0)
                        return;

                    const z = view.zoom;
                    const px = view.panX;
                    const py = view.panY;
                    const n = s.n;
                    const m = s.m;
                    const sxArr = s.x;
                    const syArr = s.y;
                    const radArr = s.radius;
                    const ghostArr = s.ghost;
                    const bucketArr = s.colorBucket;

                    const hov = view.hoveredIdx;
                    const sel = view.selectedIdx;
                    const hasFocus = hov >= 0;
                    const hasSearch = view.searchQuery.trim().length > 0;
                    const nbSet = view.hoverNeighborSet;
                    const mSet = view.matchSet;

                    // Viewport bounds in world coords for culling
                    const margin = 40.0 / z;
                    const minWX = -px / z - margin;
                    const maxWX = (w - px) / z + margin;
                    const minWY = -py / z - margin;
                    const maxWY = (h - py) / z + margin;

                    const cPrimary = Theme.primary.toString();
                    const cSecondary = Theme.secondary.toString();
                    const cTertiary = Theme.tertiary.toString();
                    const cOutline = Theme.outlineVariant.toString();
                    const cOnSurface = Theme.onSurface.toString();
                    const cOnSurfaceVar = Theme.onSurfaceVariant.toString();
                    const cSurface = Theme.surfaceContainer.toString();

                    // ---- 1. Edges (batched) ---------------------------------
                    const eSrc = s.edgeSrc;
                    const eDst = s.edgeDst;

                    // Base edges
                    ctx.save();
                    ctx.lineWidth = Math.max(0.6, Math.min(1.5, 1.0 * Math.sqrt(z)));
                    ctx.strokeStyle = cOutline;
                    ctx.globalAlpha = hasFocus ? 0.12 : (n > 500 ? 0.22 : 0.42);
                    ctx.beginPath();
                    for (let i = 0; i < m; i++) {
                        const a = eSrc[i];
                        const b = eDst[i];
                        if (hasFocus && (a === hov || b === hov))
                            continue;
                        const ax = sxArr[a], ay = syArr[a];
                        const bx = sxArr[b], by = syArr[b];
                        if ((ax < minWX && bx < minWX) || (ax > maxWX && bx > maxWX)
                            || (ay < minWY && by < minWY) || (ay > maxWY && by > maxWY))
                            continue;
                        ctx.moveTo(ax * z + px, ay * z + py);
                        ctx.lineTo(bx * z + px, by * z + py);
                    }
                    ctx.stroke();

                    // Highlighted edges (incident to hovered or selected node)
                    const activeEdgeNode = hov >= 0 ? hov : sel;
                    if (activeEdgeNode >= 0) {
                        ctx.lineWidth = Math.max(1.4, Math.min(2.6, 1.8 * Math.sqrt(z)));
                        ctx.strokeStyle = cPrimary;
                        ctx.globalAlpha = 0.85;
                        ctx.beginPath();
                        for (let i = 0; i < m; i++) {
                            const a = eSrc[i];
                            const b = eDst[i];
                            if (a !== activeEdgeNode && b !== activeEdgeNode)
                                continue;
                            ctx.moveTo(sxArr[a] * z + px, syArr[a] * z + py);
                            ctx.lineTo(sxArr[b] * z + px, syArr[b] * z + py);
                        }
                        ctx.stroke();
                    }
                    ctx.restore();

                    // ---- 2. Nodes (batched by colour bucket) ----------------
                    const PI2 = Math.PI * 2;
                    const bucketColors = [cPrimary, cSecondary, cTertiary, cOutline];
                    // For very large graphs (> 500), draw tiny background nodes as crisp
                    // fast rectangles/octagons during motion so 2000+ nodes stay 60 FPS.
                    const fastRectNodes = (n > 500 && z < 0.9);

                    // Dim pass when hover or search is active, or normal pass
                    for (let pass = 0; pass < 2; pass++) {
                        // pass 0 = dimmed/normal nodes; pass 1 = emphasized nodes
                        if (pass === 1 && !hasFocus && !hasSearch && sel < 0)
                            break;

                        for (let b = 0; b < 4; b++) {
                            ctx.save();
                            ctx.fillStyle = bucketColors[b];
                            if (pass === 0) {
                                if (hasFocus)
                                    ctx.globalAlpha = b === 3 ? 0.12 : 0.20;
                                else if (hasSearch)
                                    ctx.globalAlpha = b === 3 ? 0.14 : 0.24;
                                else
                                    ctx.globalAlpha = b === 3 ? 0.36 : 0.92;
                            } else {
                                ctx.globalAlpha = b === 3 ? 0.65 : 1.0;
                            }

                            const useRect = fastRectNodes && pass === 0;
                            if (!useRect)
                                ctx.beginPath();
                            let drew = false;
                            for (let i = 0; i < n; i++) {
                                if (bucketArr[i] !== b)
                                    continue;
                                const wx = sxArr[i], wy = syArr[i];
                                if (wx < minWX || wx > maxWX || wy < minWY || wy > maxWY)
                                    continue;

                                const isEmph = (i === hov) || (i === sel)
                                    || (hasFocus && nbSet[i])
                                    || (hasSearch && mSet[i]);

                                if (pass === 0 && (hasFocus || hasSearch || sel >= 0) && isEmph)
                                    continue;
                                if (pass === 1 && !isEmph)
                                    continue;

                                const scrX = wx * z + px;
                                const scrY = wy * z + py;
                                const r = Math.max(1.8, radArr[i] * Math.pow(z, 0.72));
                                if (useRect && r < 4.5) {
                                    ctx.fillRect(scrX - r, scrY - r, r * 2, r * 2);
                                } else if (useRect) {
                                    ctx.beginPath();
                                    ctx.arc(scrX, scrY, r, 0, PI2);
                                    ctx.fill();
                                } else {
                                    ctx.moveTo(scrX + r, scrY);
                                    ctx.arc(scrX, scrY, r, 0, PI2);
                                    drew = true;
                                }
                            }
                            if (!useRect && drew)
                                ctx.fill();
                            ctx.restore();
                        }
                    }

                    // Focus rings on search matches, selected, and hovered nodes
                    ctx.save();
                    if (hasSearch) {
                        ctx.strokeStyle = cPrimary;
                        ctx.lineWidth = 2.0;
                        ctx.globalAlpha = 0.9;
                        ctx.beginPath();
                        for (let k = 0; k < view.matchIndices.length; k++) {
                            const i = view.matchIndices[k];
                            const scrX = sxArr[i] * z + px;
                            const scrY = syArr[i] * z + py;
                            const r = Math.max(3, radArr[i] * Math.pow(z, 0.72)) + 3.5;
                            ctx.moveTo(scrX + r, scrY);
                            ctx.arc(scrX, scrY, r, 0, PI2);
                        }
                        ctx.stroke();
                    }
                    if (sel >= 0 && sel < n) {
                        const scrX = sxArr[sel] * z + px;
                        const scrY = syArr[sel] * z + py;
                        const r = Math.max(3, radArr[sel] * Math.pow(z, 0.72)) + 4.0;
                        ctx.strokeStyle = cOnSurface;
                        ctx.lineWidth = 2.2;
                        ctx.globalAlpha = 0.95;
                        ctx.beginPath();
                        ctx.arc(scrX, scrY, r, 0, PI2);
                        ctx.stroke();
                    }
                    if (hov >= 0 && hov < n && hov !== sel) {
                        const scrX = sxArr[hov] * z + px;
                        const scrY = syArr[hov] * z + py;
                        const r = Math.max(3, radArr[hov] * Math.pow(z, 0.72)) + 3.5;
                        ctx.strokeStyle = cPrimary;
                        ctx.lineWidth = 2.0;
                        ctx.globalAlpha = 0.95;
                        ctx.beginPath();
                        ctx.arc(scrX, scrY, r, 0, PI2);
                        ctx.stroke();
                    }
                    ctx.restore();

                    // ---- 3. Labels (hubs, hover + neighbours, search) -------
                    const labelIndices = [];
                    const labeled = {};
                    function addLabel(idx) {
                        if (idx < 0 || idx >= n || labeled[idx])
                            return;
                        const wx = sxArr[idx], wy = syArr[idx];
                        if (wx < minWX || wx > maxWX || wy < minWY || wy > maxWY)
                            return;
                        labeled[idx] = true;
                        labelIndices.push(idx);
                    }

                    if (hov >= 0) {
                        addLabel(hov);
                        const nb = s.adj[hov];
                        for (let i = 0; i < Math.min(nb.length, 24); i++)
                            addLabel(nb[i]);
                    }
                    if (sel >= 0)
                        addLabel(sel);
                    if (hasSearch) {
                        for (let i = 0; i < Math.min(view.matchIndices.length, 36); i++)
                            addLabel(view.matchIndices[i]);
                    }
                    if (!hasFocus && !hasSearch) {
                        const maxBaseLabels = n <= 50 ? n : (z > 1.2 ? 75 : (z > 0.6 ? 48 : 28));
                        const order = s.byDegree;
                        for (let i = 0; i < n && labelIndices.length < maxBaseLabels; i++) {
                            const idx = order[i];
                            if (n > 50 && ghostArr[idx] && z < 1.1)
                                continue;
                            if (n > 80 && s.degree[idx] < 2 && z < 1.3)
                                break;
                            addLabel(idx);
                        }
                    }

                    if (labelIndices.length > 0) {
                        ctx.save();
                        const fontPx = Math.max(10, Math.min(13, Math.round(11 * Math.pow(z, 0.25))));
                        ctx.font = fontPx + "px \"" + Tokens.font.family.sans + "\"";
                        ctx.textAlign = "center";
                        ctx.textBaseline = "top";
                        ctx.lineWidth = 3.0;
                        ctx.strokeStyle = cSurface;

                        for (let k = 0; k < labelIndices.length; k++) {
                            const i = labelIndices[k];
                            const scrX = sxArr[i] * z + px;
                            const scrY = syArr[i] * z + py;
                            const r = Math.max(2, radArr[i] * Math.pow(z, 0.72));
                            const label = s.titles[i];
                            const shown = label.length > 30 ? label.slice(0, 29) + "…" : label;
                            const ty = scrY + r + 4;

                            ctx.globalAlpha = (i === hov || i === sel) ? 1.0 : (ghostArr[i] ? 0.58 : 0.88);
                            ctx.strokeText(shown, scrX, ty);
                            ctx.fillStyle = (i === hov || i === sel) ? cOnSurface : (ghostArr[i] ? cOnSurfaceVar : cOnSurface);
                            ctx.fillText(shown, scrX, ty);
                        }
                        ctx.restore();
                    }
                }
            }

            // ---- Pointer interaction (pan, zoom, drag node, click, dblclick) ----
            MouseArea {
                id: canvasMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton

                property bool panning: false
                property bool moved: false
                property real downX: 0
                property real downY: 0
                property real startPanX: 0
                property real startPanY: 0
                property int pressedNode: -1

                cursorShape: view.draggedIdx >= 0 || panning
                    ? Qt.ClosedHandCursor
                    : (view.hoveredIdx >= 0 ? Qt.PointingHandCursor : Qt.OpenHandCursor)

                onPressed: mouse => {
                    view.forceActiveFocus();
                    downX = mouse.x;
                    downY = mouse.y;
                    moved = false;
                    const hit = mouse.button === Qt.LeftButton ? view.hitTest(mouse.x, mouse.y) : -1;
                    if (hit >= 0) {
                        pressedNode = hit;
                        view.draggedIdx = hit;
                        if (view.sim)
                            view.sim.pinned = hit;
                        panning = false;
                    } else {
                        pressedNode = -1;
                        view.draggedIdx = -1;
                        panning = true;
                        startPanX = view.panX;
                        startPanY = view.panY;
                    }
                }

                onPositionChanged: mouse => {
                    if (view.draggedIdx >= 0 && view.sim) {
                        const dx = mouse.x - downX;
                        const dy = mouse.y - downY;
                        if (!moved && dx * dx + dy * dy > 25) {
                            moved = true;
                            view.reheat(0.35);
                        }
                        if (moved) {
                            view.sim.x[view.draggedIdx] = view.screenToWorldX(mouse.x);
                            view.sim.y[view.draggedIdx] = view.screenToWorldY(mouse.y);
                            view.sim.vx[view.draggedIdx] = 0;
                            view.sim.vy[view.draggedIdx] = 0;
                            graphCanvas.requestPaint();
                        }
                    } else if (panning) {
                        const dx = mouse.x - downX;
                        const dy = mouse.y - downY;
                        if (!moved && dx * dx + dy * dy > 16) {
                            moved = true;
                            view.userMovedCamera = true;
                        }
                        view.panX = startPanX + dx;
                        view.panY = startPanY + dy;
                        graphCanvas.requestPaint();
                    } else {
                        const h = view.hitTest(mouse.x, mouse.y);
                        if (h !== view.hoveredIdx) {
                            view.hoveredIdx = h;
                            view.updateHoverNeighbors(h);
                            graphCanvas.requestPaint();
                        }
                    }
                }

                onReleased: mouse => {
                    const wasMoved = moved;
                    const node = pressedNode;
                    if (view.sim)
                        view.sim.pinned = -1;
                    view.draggedIdx = -1;
                    pressedNode = -1;
                    panning = false;

                    if (!wasMoved) {
                        if (node >= 0) {
                            view.selectNode(node, false);
                        } else if (view.selectedIdx >= 0) {
                            view.selectNode(-1, false);
                        }
                    }
                }

                onDoubleClicked: mouse => {
                    const hit = view.hitTest(mouse.x, mouse.y);
                    if (hit >= 0 && view.sim && !view.sim.ghost[hit] && view.sim.paths[hit])
                        view.openExternal(view.sim.paths[hit]);
                }

                onExited: {
                    if (view.draggedIdx < 0 && view.hoveredIdx >= 0) {
                        view.hoveredIdx = -1;
                        view.hoverNeighborSet = ({});
                        graphCanvas.requestPaint();
                    }
                }

                onWheel: wheel => {
                    const factor = wheel.angleDelta.y > 0 ? 1.15 : (1.0 / 1.15);
                    const oldZ = view.zoom;
                    const newZ = Math.max(0.08, Math.min(5.0, oldZ * factor));
                    if (Math.abs(newZ - oldZ) < 1e-5)
                        return;
                    view.userMovedCamera = true;
                    view.panX = wheel.x - (wheel.x - view.panX) * (newZ / oldZ);
                    view.panY = wheel.y - (wheel.y - view.panY) * (newZ / oldZ);
                    view.zoom = newZ;
                    graphCanvas.requestPaint();
                }
            }

            // ---- Empty vault state ------------------------------------------
            ColumnLayout {
                anchors.centerIn: parent
                visible: !view.loadingGraph && view.nodeCount === 0 && view.errorText.length === 0
                spacing: Tokens.spacing.md
                width: Math.min(440, parent.width - 48)

                MaterialIcon {
                    Layout.alignment: Qt.AlignHCenter
                    icon: "auto_stories"
                    size: 48
                    color: Theme.alpha(Theme.primary, 0.7)
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Your notes vault is empty"
                    font.pixelSize: Tokens.font.size.title
                    font.weight: Tokens.font.weight.bold
                    color: Theme.onSurface
                }

                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: "Ask Blue Line to make a note, or put Markdown files in ~/Notes"
                    font.pixelSize: Tokens.font.size.body
                    color: Theme.onSurfaceVariant
                }

                StyledText {
                    visible: view.vaultPath.length > 0
                    Layout.alignment: Qt.AlignHCenter
                    text: view.vaultPath
                    font.family: Tokens.font.family.mono
                    font.pixelSize: Tokens.font.size.small
                    color: Theme.alpha(Theme.onSurfaceVariant, 0.75)
                }
            }

            // ---- Error banner -----------------------------------------------
            Rectangle {
                anchors.centerIn: parent
                visible: view.errorText.length > 0
                width: Math.min(480, parent.width - 48)
                implicitHeight: errCol.implicitHeight + 28
                radius: Tokens.rounding.md
                color: Theme.errorContainer

                ColumnLayout {
                    id: errCol
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 6

                    StyledText {
                        text: "Could not load notes graph"
                        font.weight: Tokens.font.weight.bold
                        color: Theme.onErrorContainer
                    }
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: view.errorText
                        font.pixelSize: Tokens.font.size.small
                        color: Theme.onErrorContainer
                    }
                }
            }

            // ---- Bottom-left subtle legend / status pill --------------------
            Rectangle {
                visible: view.nodeCount > 0
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: Tokens.padding.md
                implicitWidth: statusRow.implicitWidth + 20
                implicitHeight: 28
                radius: Tokens.rounding.full
                color: Theme.alpha(Theme.surfaceContainerLow, 0.88)
                border.width: 1
                border.color: Theme.alpha(Theme.outlineVariant, 0.35)

                RowLayout {
                    id: statusRow
                    anchors.centerIn: parent
                    spacing: 8

                    StyledText {
                        text: view.settling
                            ? ("Layout active" + (view.measuredFps > 0 ? " · " + Math.round(view.measuredFps) + " FPS" : ""))
                            : "Drag to pan · Scroll to zoom · Click note to preview · Esc to close"
                        font.pixelSize: Tokens.font.size.tiny + 1
                        color: Theme.onSurfaceVariant
                    }
                }
            }

            // ---- Side preview card ------------------------------------------
            NotePreviewCard {
                id: previewCard
                visible: view.selectedIdx >= 0
                width: Math.min(360, Math.max(260, workspace.width * 0.32))
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                anchors.margins: Tokens.padding.md
                noteData: view.selectedNoteData
                loading: view.loadingNote
                onCloseRequested: view.selectNode(-1, false)
                onOpenExternalRequested: fp => view.openExternal(fp)
                onJumpToNote: nid => view.jumpToNoteByName(nid)
            }
        }
    }
}
