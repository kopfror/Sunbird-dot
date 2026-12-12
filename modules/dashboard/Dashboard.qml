import QtQuick
import QtQuick.Shapes
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.services
import qs.components

// Dashboard (Super+D), ported from Caelestia's dashboard "Dash" tab: user and
// uptime, weather, a big clock, the month calendar, CPU / memory / disk rings,
// and the media player. Drops down from the top of the screen.
//   Esc or a click outside closes it; scroll the calendar to change month.
// IPC: qs -c sunbird ipc call dashboard toggle
Scope {
    id: root

    property bool open: false
    // Big screen mode (scripts/bigscreen.py): the screen to open on instead, while Big Picture has the main one
    property string awayScreen: ""
    property bool bigScreen: false         // big screen mode on: a plain box you can drag, not hanging from the bar
    function toggle(): void { root.open ? root.hide() : root.show() }
    function show(): void { root.open = true }
    function hide(): void { root.open = false }

    IpcHandler {
        target: "dashboard"
        function toggle(): void { root.toggle() }
        function isOpen(): bool { return root.open }
        function open(): void { root.show() }
        function close(): void { root.hide() }
        function away(screen: string): void { root.awayScreen = screen }
        function bigScreen(on: bool): void { root.bigScreen = on }
    }

    LazyLoader {
        active: root.open

        PanelWindow {
            id: win

            // With the bar on one screen only (Settings > Bars > Show on monitors), it stays there;
            // with bars everywhere, it opens on the screen you are using.
            screen: (root.awayScreen !== "" ? Quickshell.screens.find(s => s.name === root.awayScreen) : null)
                ?? (Config.bar.monitors === "primary"
                ? (Quickshell.screens.find(s => s.name === Config.display.primary) ?? Quickshell.screens.find(s => /^(eDP|LVDS|DSI)/.test(s.name)) ?? Quickshell.screens[0])
                : (Quickshell.screens.find(s => s.name === (Hypr.focusedMonitor?.name ?? "")) ?? Quickshell.screens[0]))
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            // Normal: the window starts below the bar, so the panel hangs from it.
            // Sunbird L: the window covers the bar too, so the panel can start
            // exactly at the bar's bottom edge (no gap); other bars: below them.
            exclusionMode: win.hang ? ExclusionMode.Ignore : ExclusionMode.Normal
            WlrLayershell.namespace: "sunbird-dashboard"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            // Usage numbers are sampled only while the dashboard is open.
            Component.onCompleted: { SystemStats.acquire(); reveal = 1; diskProc.running = true; uptimeFile.reload() }
            Component.onDestruction: SystemStats.release()

            property real reveal: 0
            // 0 Dashboard, 1 Notifications, 2 Performance, 3 Weather
            property int tab: 0
            // With the Sunbird L bar the panel hangs from the top edge (it
            // joins the bar); with every other bar it opens in the middle.
            // In big screen mode it is a plain box on any bar, and only the box can be dragged.
            readonly property bool hang: (Config.bar.style || "sunbird") === "sunbird" && !root.bigScreen
            // where the box was dragged to, from the middle (back to the middle each time it opens)
            property real dx: 0
            property real dy: 0

            function mmss(sec: real): string {
                const t = Math.max(0, Math.floor(sec));
                const h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60), x = t % 60;
                return (h > 0 ? h + ":" + String(m).padStart(2, "0") : m) + ":" + String(x).padStart(2, "0");
            }
            // Keep the media position ticking while the dashboard is open.
            Timer {
                running: Media.isPlaying
                interval: 1000
                repeat: true
                onTriggered: Media.player?.positionChanged()
            }
            // Tabs turned on in Settings > Dashboard (Dashboard and Notifications are always there).
            readonly property var tabs: [
                { id: 0, icon: "dashboard", text: "Dashboard", on: true },
                { id: 1, icon: "notifications", text: "Notifications", on: true },
                { id: 2, icon: "speed", text: "Performance", on: Config.dashboard.showPerformance },
                { id: 3, icon: "cloud", text: "Weather", on: Config.dashboard.showWeather }
            ].filter(t => t.on)
            readonly property int tabPos: Math.max(0, tabs.findIndex(t => t.id === tab))
            function stepTab(d: int): void { tab = tabs[(tabPos + d + tabs.length) % tabs.length].id }
            Behavior on reveal { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

            property real diskPercent: 0
            Process {
                id: diskProc
                command: ["df", "--output=pcent", "/"]
                stdout: StdioCollector {
                    onStreamFinished: {
                        const m = this.text.match(/(\d+)%/);
                        if (m) win.diskPercent = Number(m[1]) / 100;
                    }
                }
            }
            FileView { id: uptimeFile; path: "/proc/uptime" }
            readonly property string uptimeText: {
                const secs = Number((uptimeFile.text() || "0").split(" ")[0]);
                const h = Math.floor(secs / 3600), m = Math.floor((secs % 3600) / 60);
                return h > 0 ? `up ${h} h ${m} min` : `up ${m} min`;
            }

            // Dim the screen when the panel opens in the middle.
            Rectangle {
                anchors.fill: parent
                visible: !win.hang
                color: Qt.rgba(0, 0, 0, 0.3)
                opacity: win.reveal
            }
            MouseArea { anchors.fill: parent; onClicked: root.hide() }
            Item {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: root.hide()
                // Tab / arrows / 1-3 switch tabs.
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Tab || event.key === Qt.Key_Right) win.stepTab(1);
                    else if (event.key === Qt.Key_Backtab || event.key === Qt.Key_Left) win.stepTab(-1);
                    else if (event.key >= Qt.Key_1 && event.key < Qt.Key_1 + win.tabs.length) win.tab = win.tabs[event.key - Qt.Key_1].id;
                    else return;
                    event.accepted = true;
                }
            }

            // Clips the panel to below the bar, so it never covers the bar
            // (or the clock) while it slides down.
            Item {
                id: hangClip
                // 1 px inside the bar: at fractional scales (1.25) the bar's
                // bottom edge falls between pixels, and two edges meeting there
                // leave a thin line. Overlapping by 1 px hides it.
                y: win.hang ? Tokens.bar.height - 1 : 0
                width: parent.width
                height: parent.height - y
                clip: win.hang

                // Hanging panel background: one path with the concave flares
                // into the bar and the rounded bottom corners, so there are no
                // joints between separate pieces (the L bar is drawn the same way).
                Shape {
                    id: hangShape
                    visible: win.hang
                    anchors.fill: parent
                    opacity: panel.opacity
                    preferredRendererType: Shape.CurveRenderer
                    readonly property real x0: panel.x
                    readonly property real x1: panel.x + panel.width
                    readonly property real by: Math.max(0, panel.y + panel.height)
                    readonly property real rr: Math.max(0.01, Math.min(panel.radius, by / 2))
                    readonly property real fr: Math.max(0.01, Math.min(Tokens.bar.flareRadius, by - rr))
                    ShapePath {
                        strokeWidth: -1
                        strokeColor: "transparent"
                        // Opaque, not the bar's 0.94: the bar sits over the dark wallpaper but
                        // this panel over windows, so the same see-through fill came out a shade
                        // lighter than the bar and the panel looked stuck on.
                        fillColor: Theme.surface
                        startX: hangShape.x0 - hangShape.fr
                        startY: 0
                        PathLine { x: hangShape.x1 + hangShape.fr; y: 0 }
                        PathArc {
                            x: hangShape.x1; y: hangShape.fr
                            radiusX: hangShape.fr; radiusY: hangShape.fr
                            direction: PathArc.Counterclockwise
                        }
                        PathLine { x: hangShape.x1; y: hangShape.by - hangShape.rr }
                        PathArc {
                            x: hangShape.x1 - hangShape.rr; y: hangShape.by
                            radiusX: hangShape.rr; radiusY: hangShape.rr
                        }
                        PathLine { x: hangShape.x0 + hangShape.rr; y: hangShape.by }
                        PathArc {
                            x: hangShape.x0; y: hangShape.by - hangShape.rr
                            radiusX: hangShape.rr; radiusY: hangShape.rr
                        }
                        PathLine { x: hangShape.x0; y: hangShape.fr }
                        PathArc {
                            x: hangShape.x0 - hangShape.fr; y: 0
                            radiusX: hangShape.fr; radiusY: hangShape.fr
                            direction: PathArc.Counterclockwise
                        }
                    }
                }

                // The panel
                Rectangle {
                    id: panel
                    x: Math.round((parent.width - width) / 2) + (win.hang ? 0 : win.dx)
                    // Hangs from the top edge: the top corners are above the
                    // window edge, so only the bottom corners show rounded.
                    y: win.hang ? -radius - (height - radius) * (1 - win.reveal)
                                : (win.height - height) / 2 + 30 * (1 - win.reveal) + win.dy
                    scale: win.hang ? 1 : 0.94 + 0.06 * win.reveal
                    opacity: Math.min(1, win.reveal * 2)
                    width: content.implicitWidth + 28
                    height: content.implicitHeight + 28 + (win.hang ? radius : 0)
                    Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                    clip: true
                    radius: 28
                    // Same fill as the L bar so the joint is seamless.
                    color: win.hang ? "transparent" : Theme.alpha(Theme.surface, 0.96)
                    border.width: win.hang ? 0 : 1
                    border.color: Theme.alpha(Theme.outlineVariant, 0.5)

                    // clicks inside do not close; as a box, dragging an empty part of it moves it (kept on screen)
                    MouseArea {
                        anchors.fill: parent
                        property point from
                        cursorShape: !win.hang && pressed ? Qt.ClosedHandCursor : Qt.ArrowCursor
                        onPressed: m => from = Qt.point(m.x, m.y)
                        onPositionChanged: m => {
                            if (win.hang || !pressed)
                                return;
                            const mx = Math.max(0, (win.width - panel.width) / 2);
                            const my = Math.max(0, (win.height - panel.height) / 2);
                            win.dx = Math.max(-mx, Math.min(mx, win.dx + m.x - from.x));
                            win.dy = Math.max(-my, Math.min(my, win.dy + m.y - from.y));
                        }
                    }

                    ColumnLayout {
                        id: content
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.topMargin: 14 + (win.hang ? panel.radius : 0)
                        spacing: 10

                        // ── Sunbird header: logo + greeting, and pill tabs ──
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 4
                            Layout.rightMargin: 4
                            spacing: 12

                            SunbirdLogo { size: 30; color: Theme.primary }
                            ColumnLayout {
                                spacing: 0
                                StyledText {
                                    readonly property int h: Time.hours
                                    text: (h < 5 ? "Good night" : h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening")
                                          + ", " + (Quickshell.env("USER") || "friend")
                                    color: Theme.onSurface
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold
                                }
                                StyledText {
                                    text: Qt.formatDate(Time.date, "dddd, d MMMM")
                                    color: Theme.onSurfaceVariant
                                    font.pixelSize: 11
                                }
                            }
                            Item { Layout.fillWidth: true }

                            // Pill tabs (a sliding pill behind the chosen one)
                            Rectangle {
                                implicitWidth: pillRow.implicitWidth + 8
                                implicitHeight: 38
                                radius: 19
                                color: Theme.surfaceContainer
                                Rectangle {
                                    id: pill
                                    readonly property Item cur: pillRow.children[win.tabPos] ?? null
                                    x: 4 + (cur ? cur.x : 0)
                                    y: 4
                                    width: cur ? cur.width : 0
                                    height: 30
                                    radius: 15
                                    color: Theme.primary
                                    Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                                    Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                                }
                                Row {
                                    id: pillRow
                                    x: 4
                                    y: 4
                                    Repeater {
                                        model: win.tabs
                                        Item {
                                            id: tabItem
                                            required property var modelData
                                            readonly property bool current: win.tab === modelData.id
                                            width: tabLabel.implicitWidth + tabIcon.width + 26
                                            height: 30
                                            Row {
                                                anchors.centerIn: parent
                                                spacing: 6
                                                MaterialIcon {
                                                    id: tabIcon
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    icon: tabItem.modelData.icon
                                                    size: 17
                                                    fill: tabItem.current ? 1 : 0
                                                    color: tabItem.current ? Theme.onPrimary : Theme.onSurfaceVariant
                                                }
                                                StyledText {
                                                    id: tabLabel
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: tabItem.modelData.text
                                                    font.pixelSize: 12
                                                    font.weight: tabItem.current ? Font.DemiBold : Font.Normal
                                                    color: tabItem.current ? Theme.onPrimary : Theme.onSurfaceVariant
                                                }
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: win.tab = tabItem.modelData.id
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        Loader {
                            active: win.tab === 1
                            visible: active
                            Layout.preferredWidth: 620
                            Layout.alignment: Qt.AlignHCenter
                            source: "NotificationsTab.qml"
                        }
                        Performance {
                            visible: win.tab === 2
                            active: win.tab === 2
                            Layout.alignment: Qt.AlignHCenter
                        }
                        WeatherTab {
                            visible: win.tab === 3
                            Layout.preferredWidth: 620
                            Layout.alignment: Qt.AlignHCenter
                        }

                    GridLayout {
                        id: grid
                        visible: win.tab === 0
                        Layout.alignment: Qt.AlignHCenter
                        rowSpacing: 10
                        columnSpacing: 10
                        columns: 6

                        // ── User ───────────────────────────────
                        Card {
                            Layout.column: 2
                            Layout.row: 0
                            Layout.columnSpan: 3
                            Layout.preferredWidth: 300
                            Layout.fillHeight: true
                            radius: 24

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 14

                                Rectangle {
                                    Layout.preferredWidth: 64
                                    Layout.preferredHeight: 64
                                    radius: 32
                                    color: Theme.primaryContainer
                                    SunbirdLogo {
                                        anchors.centerIn: parent
                                        size: 44
                                        color: Theme.onPrimaryContainer
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    Line { icon: "person"; text: Quickshell.env("USER") || "user"; colour: Theme.primary; bold: true }
                                    Line { icon: "computer"; text: "Sunbird · Hyprland"; colour: Theme.secondary }
                                    Line { icon: "schedule"; text: win.uptimeText; colour: Theme.tertiary }
                                }
                            }
                        }

                        // ── Weather ────────────────────────────
                        Card {
                            Layout.column: 0
                            Layout.row: 0
                            Layout.columnSpan: 2
                            Layout.preferredWidth: 210
                            Layout.preferredHeight: 96
                            radius: 36

                            Row {
                                anchors.centerIn: parent
                                spacing: 14
                                MaterialIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    icon: Weather.icon
                                    size: 52
                                    color: Theme.secondary
                                }
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    StyledText {
                                        text: Weather.tempText
                                        color: Theme.primary
                                        font.pixelSize: 26
                                        font.weight: Font.DemiBold
                                    }
                                    StyledText {
                                        text: Weather.available ? Weather.condition : "No data"
                                        color: Theme.onSurfaceVariant
                                        font.pixelSize: 12
                                        width: Math.min(implicitWidth, 110)
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }

                        // ── Clock ──────────────────────────────
                        Card {
                            Layout.column: 0
                            Layout.row: 1
                            Layout.preferredWidth: 96
                            Layout.fillHeight: true
                            radius: 20

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: -6
                                StyledText {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: Time.format(Time.use24h ? "HH" : "hh")
                                    color: Theme.secondary
                                    font.pixelSize: 34
                                    font.weight: Font.DemiBold
                                }
                                StyledText {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: "•••"
                                    visible: false
                                    color: Theme.primary
                                    font.pixelSize: 26
                                }
                                // Sunbird's mark between hours and minutes.
                                SunbirdLogo {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.topMargin: 6
                                    Layout.bottomMargin: 6
                                    size: 22
                                    color: Theme.primary
                                }
                                StyledText {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: Time.format("mm")
                                    color: Theme.secondary
                                    font.pixelSize: 34
                                    font.weight: Font.DemiBold
                                }
                                StyledText {
                                    visible: !Time.use24h
                                    Layout.topMargin: 8
                                    Layout.alignment: Qt.AlignHCenter
                                    text: Time.format("AP")
                                    color: Theme.primary
                                    font.pixelSize: 16
                                    font.weight: Font.DemiBold
                                }
                            }
                        }

                        // ── Calendar ───────────────────────────
                        Card {
                            id: calCard
                            Layout.column: 1
                            Layout.row: 1
                            Layout.columnSpan: 3
                            Layout.preferredWidth: 300
                            Layout.preferredHeight: cal.implicitHeight + 24
                            radius: 24

                            property date shownMonth: new Date(Time.date.getFullYear(), Time.date.getMonth(), 1)

                            WheelHandler {
                                onWheel: event => {
                                    const d = calCard.shownMonth;
                                    calCard.shownMonth = new Date(d.getFullYear(), d.getMonth() + (event.angleDelta.y > 0 ? -1 : 1), 1);
                                }
                            }
                            TapHandler {
                                acceptedButtons: Qt.MiddleButton
                                onTapped: calCard.shownMonth = new Date(Time.date.getFullYear(), Time.date.getMonth(), 1)
                            }

                            ColumnLayout {
                                id: cal
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 12
                                spacing: 6

                                StyledText {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: Qt.formatDate(calCard.shownMonth, "MMMM yyyy")
                                    color: Theme.primary
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }
                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 7
                                    rowSpacing: 2
                                    columnSpacing: 2
                                    Repeater {
                                        model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                                        StyledText {
                                            required property string modelData
                                            Layout.fillWidth: true
                                            horizontalAlignment: Text.AlignHCenter
                                            text: modelData
                                            color: Theme.onSurfaceVariant
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                        }
                                    }
                                    Repeater {
                                        model: 42
                                        Item {
                                            id: day
                                            required property int index
                                            readonly property date first: calCard.shownMonth
                                            // Monday first.
                                            readonly property int offset: (first.getDay() + 6) % 7
                                            readonly property date d: new Date(first.getFullYear(), first.getMonth(), index - offset + 1)
                                            readonly property bool inMonth: d.getMonth() === first.getMonth()
                                            readonly property bool today: d.toDateString() === Time.date.toDateString()
                                            Layout.fillWidth: true
                                            implicitHeight: 28
                                            visible: index < 35 || (offset + new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate() > 35)

                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 28
                                                height: 28
                                                radius: 14
                                                color: day.today ? Theme.primary : "transparent"
                                            }
                                            StyledText {
                                                anchors.centerIn: parent
                                                text: day.d.getDate()
                                                color: day.today ? Theme.onPrimary
                                                     : day.inMonth ? Theme.onSurface : Theme.alpha(Theme.onSurface, 0.35)
                                                font.pixelSize: 12
                                                font.weight: day.today ? Font.DemiBold : Font.Normal
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ── CPU / memory / disk ────────────────
                        Card {
                            Layout.column: 4
                            Layout.row: 1
                            Layout.preferredWidth: 84
                            Layout.fillHeight: true
                            radius: 20

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 12
                                spacing: 10
                                Ring { icon: "memory"; value: SystemStats.cpu; fg: Theme.primary; label: "CPU" }
                                Ring { icon: "memory_alt"; value: SystemStats.memPercent; fg: Theme.tertiary; label: "RAM" }
                                Ring { icon: "hard_disk"; value: win.diskPercent; fg: Theme.secondary; label: "Disk" }
                            }
                        }

                        // ── Media ──────────────────────────────
                        Card {
                            Layout.column: 5
                            Layout.row: 0
                            Layout.rowSpan: 2
                            Layout.preferredWidth: 200
                            Layout.fillHeight: true
                            radius: 40

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 16
                                spacing: 8

                                // Cover inside a progress ring (song position).
                                Item {
                                    Layout.alignment: Qt.AlignHCenter
                                    implicitWidth: 150
                                    implicitHeight: 150
                                    CircularProgress {
                                        anchors.fill: parent
                                        strokeWidth: 5
                                        value: Media.length > 0 ? Media.position / Media.length : 0
                                        fgColour: Theme.primary
                                    }
                                    ClippingRectangle {
                                        anchors.centerIn: parent
                                        width: 124
                                        height: 124
                                        radius: 62
                                        color: Theme.alpha(Theme.onSurface, 0.08)
                                        Image {
                                            anchors.fill: parent
                                            source: Media.artUrl
                                            fillMode: Image.PreserveAspectCrop
                                            sourceSize.width: 248
                                            sourceSize.height: 248
                                            asynchronous: true
                                            visible: status === Image.Ready
                                            layer.enabled: true
                                        }
                                        MaterialIcon {
                                            anchors.centerIn: parent
                                            visible: !Media.artUrl
                                            icon: "art_track"
                                            size: 44
                                            color: Theme.onSurfaceVariant
                                        }
                                    }
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: Media.hasPlayer ? (Media.title || "Unknown") : "Nothing playing"
                                    color: Theme.primary
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: Media.artist || Media.identity
                                    visible: text !== ""
                                    color: Theme.onSurfaceVariant
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                                Item { Layout.fillHeight: true }

                                // Small time bar + elapsed / total (click to jump).
                                Item {
                                    Layout.fillWidth: true
                                    implicitHeight: 10
                                    visible: Media.length > 0
                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width
                                        height: 4
                                        radius: 2
                                        color: Theme.alpha(Theme.primary, 0.2)
                                        Rectangle {
                                            width: parent.width * Math.min(1, Media.position / Math.max(1, Media.length))
                                            height: parent.height
                                            radius: 2
                                            color: Theme.primary
                                        }
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: Media.canSeek
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mouse => Media.setPosition(mouse.x / width * Media.length)
                                    }
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    visible: Media.length > 0
                                    StyledText { text: win.mmss(Media.position); color: Theme.onSurfaceVariant; font.pixelSize: 10 }
                                    Item { Layout.fillWidth: true }
                                    StyledText { text: win.mmss(Media.length); color: Theme.onSurfaceVariant; font.pixelSize: 10 }
                                }
                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 6
                                    CtrlButton { icon: "skip_previous"; enabled: Media.canPrevious; onClicked: Media.previous() }
                                    CtrlButton { icon: Media.isPlaying ? "pause" : "play_arrow"; big: true; enabled: Media.canTogglePlaying; onClicked: Media.togglePlaying() }
                                    CtrlButton { icon: "skip_next"; enabled: Media.canNext; onClicked: Media.next() }
                                }
                            }
                        }
                    }
                    }
                }
            }

            component Card: Rectangle {
                color: Theme.surfaceContainer
            }

            component Line: RowLayout {
                property string icon
                property string text
                property color colour
                property bool bold: false
                spacing: 8
                MaterialIcon { icon: parent.icon; size: 18; color: parent.colour }
                StyledText {
                    Layout.fillWidth: true
                    text: parent.text
                    color: Theme.onSurface
                    font.pixelSize: 13
                    font.weight: parent.bold ? Font.DemiBold : Font.Normal
                    elide: Text.ElideRight
                }
            }

            component Ring: Item {
                property string icon
                property string label
                property real value
                property color fg
                Layout.fillHeight: true
                Layout.fillWidth: true
                implicitHeight: 56
                CircularProgress {
                    anchors.centerIn: parent
                    width: Math.min(parent.width, parent.height)
                    height: width
                    strokeWidth: 5
                    value: parent.value
                    fgColour: parent.fg
                }
                MaterialIcon {
                    anchors.centerIn: parent
                    icon: parent.icon
                    size: 20
                    color: parent.fg
                }
            }

            component CtrlButton: Rectangle {
                id: cb
                property string icon
                property bool big: false
                signal clicked()
                implicitWidth: big ? 44 : 36
                implicitHeight: implicitWidth
                radius: implicitWidth / 2
                opacity: enabled ? 1 : 0.4
                color: big ? Theme.primary : (cbArea.containsMouse ? Theme.alpha(Theme.onSurface, 0.1) : "transparent")
                MaterialIcon {
                    anchors.centerIn: parent
                    icon: cb.icon
                    size: cb.big ? 24 : 22
                    color: cb.big ? Theme.onPrimary : Theme.onSurface
                }
                MouseArea {
                    id: cbArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: cb.clicked()
                }
            }
        }
    }
}
