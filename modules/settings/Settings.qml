import QtQuick 2.15
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.config
import qs.services
import "components"

// Sunbird Settings: FloatingWindow, system service wiring, live profile
// extraction and IPC interface. Runs as its own app (settings.qml at the repo
// root, started by scripts/settings.sh), not inside the shell.
//
//   scripts/settings.sh open | close | toggle | openPage Network
//   (qs -c sunbird ipc call settings ... is forwarded there by the shell)
Scope {
    id: root

    property bool open: false
    property string currentPage: "Display"
    property string screenName: ""

    onOpenChanged: {
        if (!open) {
            screenName = "";
        } else if (!screenName) {
            screenName = Hypr.focusedMonitor?.name ?? (Quickshell.screens[0]?.name ?? "");
        }
    }

    // Real system profile values extracted directly via QML (no external scripts or profile.json).
    property string profileUser: "—"
    property string profileDistro: "—"
    property string profileDistroVersion: "—"
    property string profileKernel: "—"
    property string profileHostname: "—"

    function show(): void {
        screenName = Hypr.focusedMonitor?.name ?? (Quickshell.screens[0]?.name ?? "");
        open = true;
    }
    // ── Unsaved changes ─────────────────────────────────────
    // Pages call change(key, value) instead of Config.set: the value shows at
    // once (live preview) and the first old value of each key is remembered.
    // Save keeps them (and regenerates colours when the mode changed); Reset,
    // or closing the window without saving, puts the old values back.
    property var originals: ({})
    readonly property int unsavedCount: Object.keys(originals).length

    // Hyprland options ("hypr:" keys), read live from Hyprland by scripts/hypr-settings.py.
    readonly property string hyprScript: Quickshell.env("HOME") + "/.config/quickshell/sunbird/scripts/hypr-settings.py"
    property var hyprValues: ({})
    function hypr(path: string, fallback: var): var {
        return hyprValues[path] !== undefined && hyprValues[path] !== null ? hyprValues[path] : fallback;
    }
    function _hyprApply(values: var, persist: bool): void {
        Quickshell.execDetached(["python3", hyprScript, persist ? "save" : "apply", JSON.stringify(values)]);
    }
    // Fit mode applies to the wallpaper already shown, also when Reset puts the old fit back
    // (here, not on the Wallpaper page, so it works whichever page is open)
    Connections {
        target: Config.wallpaper
        function onFitChanged(): void {
            Quickshell.execDetached([Quickshell.env("HOME") + "/.config/quickshell/sunbird/scripts/wallpaper-refit.sh"]);
        }
    }

    Process {
        id: hyprReader
        running: root.open
        command: ["python3", root.hyprScript, "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.hyprValues = JSON.parse(text); }
                catch (e) { console.warn("Settings: cannot read Hyprland options: " + e); }
            }
        }
    }

    function _get(key: string): var {
        return key.startsWith("hypr:") ? hyprValues[key.slice(5)] : Config.get(key, undefined);
    }

    function change(key: string, value: var): bool {
        if (!(key in originals)) {
            const o = Object.assign({}, originals);
            o[key] = _get(key);
            originals = o;
        }
        let ok = true;
        if (key.startsWith("hypr:")) {
            const path = key.slice(5);
            const hv = Object.assign({}, hyprValues);
            hv[path] = value;
            hyprValues = hv;
            const one = {};
            one[path] = value;
            _hyprApply(one, false);   // live preview only; Save writes it
        } else {
            ok = Config.set(key, value);
        }
        if (JSON.stringify(_get(key)) === JSON.stringify(originals[key])) {
            const o = Object.assign({}, originals);
            delete o[key];   // back to the saved value: nothing to save for this key
            originals = o;
        }
        return ok;
    }
    function save(): void {
        const hyprChanged = {};
        for (const key in originals)
            if (key.startsWith("hypr:"))
                hyprChanged[key.slice(5)] = hyprValues[key.slice(5)];
        if (Object.keys(hyprChanged).length > 0)
            _hyprApply(hyprChanged, true);
        const look = ["appearance.mode", "appearance.accent", "appearance.palette", "appearance.iconTheme",
                      "appearance.cursorTheme", "appearance.cursorSize"];
        if (Object.keys(originals).some(k => k.startsWith("lock.")))
            // Idle timers (hypridle) and the lock theme.
            Quickshell.execDetached(["python3", Quickshell.env("HOME") + "/.config/quickshell/sunbird/scripts/idle.py"]);
        if (look.some(k => k in originals))
            // Colours (wallpaper or accent), icons, cursor, light/dark for apps.
            Quickshell.execDetached(["python3", Quickshell.env("HOME") + "/.config/quickshell/sunbird/scripts/look.py", "apply"]);
        originals = ({});
    }
    function reset(): void {
        const back = {};
        const hv = Object.assign({}, hyprValues);
        for (const key in originals) {
            if (key.startsWith("hypr:")) {
                back[key.slice(5)] = originals[key];
                hv[key.slice(5)] = originals[key];
            } else {
                Config.set(key, originals[key]);
            }
        }
        if (Object.keys(back).length > 0) {
            hyprValues = hv;
            _hyprApply(back, false);
        }
        if ("appearance.palette" in originals) {
            // A colour theme is applied at once on click: put the old colours back.
            const p = originals["appearance.palette"] || "";
            Quickshell.execDetached(["python3", Quickshell.env("HOME") + "/.config/quickshell/sunbird/scripts/palette.py",
                                     "apply", p === "" ? "wallpaper" : p]);
        }
        originals = ({});
    }

    function hide(): void {
        if (unsavedCount > 0)
            reset();
        open = false;
        screenName = "";
    }
    function toggle(): void {
        open ? hide() : show();
    }
    function openPage(name: string): void {
        screenName = Hypr.focusedMonitor?.name ?? (Quickshell.screens[0]?.name ?? "");
        const pages = [
            "Display", "Appearance", "Wallpaper", "Windows",
            "Bars", "Dock", "Dashboard", "Launcher", "Assistant", "Notifications", "Lock",
            "BigScreen", "Network", "Bluetooth", "Audio", "Input", "Keybinds",
            "Power", "Storage", "Apps", "DateTime", "About"
        ];
        let clean = name.trim().toLowerCase().replace(/[-_ ]/g, "");
        if (clean === "profile" || clean === "account")       // the account is on About now
            clean = "about";
        const match = pages.find(p => p.toLowerCase() === clean);
        if (match)
            currentPage = match;
        else if (name && name.length > 0)
            currentPage = name;
        show();
    }

    // ── Profile Data Extraction ──────────────────────────────
    Process {
        id: procUser
        command: ["id", "-un"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const val = text.trim();
                if (val.length > 0)
                    root.profileUser = val;
            }
        }
    }

    Process {
        id: procKernel
        command: ["uname", "-r"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const val = text.trim();
                if (val.length > 0)
                    root.profileKernel = val;
            }
        }
    }

    Process {
        id: procHost
        command: ["uname", "-n"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const val = text.trim();
                if (val.length > 0)
                    root.profileHostname = val;
            }
        }
    }

    FileView {
        id: osReleaseFile
        path: "/etc/os-release"
        printErrors: false
        onLoaded: {
            const lines = text().split("\n");
            let name = "";
            let versionId = "";
            let buildId = "";
            for (const line of lines) {
                const trimmed = line.trim();
                if (trimmed.startsWith("NAME=")) {
                    name = trimmed.slice(5).replace(/^["']|["']$/g, "");
                } else if (trimmed.startsWith("VERSION_ID=")) {
                    versionId = trimmed.slice(11).replace(/^["']|["']$/g, "");
                } else if (trimmed.startsWith("BUILD_ID=")) {
                    buildId = trimmed.slice(9).replace(/^["']|["']$/g, "");
                }
            }
            if (name)
                root.profileDistro = name;
            root.profileDistroVersion = versionId || buildId || "rolling";
        }
    }

    // ── IPC Interface ────────────────────────────────────────
    IpcHandler {
        target: "settings"

        // "Display" when open (the current page), "" when closed.
        function openedPage(): string {
            return root.open ? root.currentPage : "";
        }

        function open(): void {
            root.show();
        }
        function close(): void {
            root.hide();
        }
        function toggle(): void {
            root.toggle();
        }
        function openPage(name: string): void {
            root.openPage(name);
        }
    }

    // ── Lazily Created Floating Window ───────────────────────
    LazyLoader {
        active: root.open

        FloatingWindow {
            id: win
            title: "Sunbird Settings"
            implicitWidth: 1100
            implicitHeight: 720
            color: Palette.page
            screen: Quickshell.screens.find(s => s.name === root.screenName) ?? Quickshell.screens[0]

            property bool hasBeenShown: false
            property bool screenChanging: false

            Timer {
                id: screenChangeTimer
                interval: 500
                onTriggered: win.screenChanging = false
            }

            onScreenChanged: {
                screenChanging = true;
                screenChangeTimer.restart();
            }

            Component.onCompleted: {
                if (visible)
                    hasBeenShown = true;
            }

            onVisibleChanged: {
                if (visible) {
                    hasBeenShown = true;
                } else if (hasBeenShown && !screenChanging) {
                    Qt.callLater(() => {
                        if (!visible && hasBeenShown && !screenChanging && root.open)
                            root.hide();
                    });
                }
            }

            readonly property var sections: [
                {
                    title: "DESKTOP",
                    items: [
                        { name: "Display", icon: "monitor", page: "Display" },
                        { name: "Appearance", icon: "palette", page: "Appearance" },
                        { name: "Wallpaper", icon: "wallpaper", page: "Wallpaper" },
                        { name: "Windows", icon: "grid_view", page: "Windows" }
                    ]
                },
                {
                    title: "SHELL",
                    items: [
                        { name: "Bars", icon: "dock_to_bottom", page: "Bars" },
                        { name: "Dock", icon: "dock", page: "Dock" },
                        { name: "Dashboard", icon: "dashboard", page: "Dashboard" },
                        { name: "Launcher", icon: "apps", page: "Launcher" },
                        { name: "Blue Line", icon: "auto_awesome", page: "Assistant" },
                        { name: "Notifications", icon: "notifications", page: "Notifications" },
                        { name: "Lock & idle", icon: "lock", page: "Lock" },
                        { name: "Big screen mode", icon: "sports_esports", page: "BigScreen" }
                    ]
                },
                {
                    title: "DEVICES",
                    items: [
                        { name: "Network", icon: "wifi", page: "Network" },
                        { name: "Bluetooth", icon: "bluetooth", page: "Bluetooth" },
                        { name: "Audio", icon: "volume_up", page: "Audio" },
                        { name: "Input", icon: "keyboard", page: "Input" },
                        { name: "Shortcuts", icon: "keyboard_command_key", page: "Keybinds" }
                    ]
                },
                {
                    title: "SYSTEM",
                    items: [
                        { name: "Power", icon: "battery_full", page: "Power" },
                        { name: "Storage", icon: "hard_drive", page: "Storage" },
                        { name: "Default apps", icon: "apps", page: "Apps" },
                        { name: "Date, time & language", icon: "schedule", page: "DateTime" },
                        { name: "About", icon: "info", page: "About" }
                    ]
                }
            ]

            function getVisibleItems() {
                var q = searchInput.text.trim().toLowerCase();
                var list = [];
                for (var s = 0; s < win.sections.length; ++s) {
                    var items = win.sections[s].items;
                    for (var i = 0; i < items.length; ++i) {
                        if (q === "" || items[i].name.toLowerCase().indexOf(q) !== -1) {
                            list.push(items[i]);
                        }
                    }
                }
                // The account (user and computer name) is on About: searching for it finds About
                if (q !== "" && !list.some(it => it.page === "About")
                        && ("profile".indexOf(q) !== -1 || "account".indexOf(q) !== -1
                            || (root.profileUser !== "—" && root.profileUser.toLowerCase().indexOf(q) !== -1)))
                    list.push({ name: "About", icon: "info", page: "About" });
                return list;
            }

            function moveSelection(step) {
                var list = getVisibleItems();
                if (list.length === 0) return;
                var idx = -1;
                for (var i = 0; i < list.length; ++i) {
                    if (list[i].page === root.currentPage) {
                        idx = i;
                        break;
                    }
                }
                if (idx === -1) {
                    idx = 0;
                } else {
                    idx = (idx + step + list.length) % list.length;
                }
                root.currentPage = list[idx].page;
            }

            ColumnLayout {
                id: rootLayout
                anchors.fill: parent
                spacing: 0
                focus: true

                Keys.onUpPressed: function(event) {
                    win.moveSelection(-1);
                    event.accepted = true;
                }

                Keys.onDownPressed: function(event) {
                    win.moveSelection(1);
                    event.accepted = true;
                }

                Keys.onEscapePressed: function(event) {
                    root.hide();
                    event.accepted = true;
                }

                // ── Titlebar (48px) ──────────────────────────────────
                Rectangle {
                    id: titlebar
                    Layout.fillWidth: true
                    Layout.preferredHeight: 48
                    color: Palette.titlebar

                    // Drag the window by its top bar (no Super needed); the search and close button above it
                    // still take their own clicks
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        onPressed: win.startSystemMove()
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: Palette.border
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        spacing: 12

                        Text {
                            text: "Settings"
                            color: Palette.text
                            font.family: "Inter"
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            Layout.alignment: Qt.AlignVCenter
                        }

                        Item {
                            Layout.fillWidth: true
                        }

                        // Interactive search box
                        Rectangle {
                            Layout.preferredWidth: 200
                            Layout.preferredHeight: 30
                            radius: 12
                            color: searchBoxMouseArea.containsMouse || searchInput.activeFocus ? Palette.cardHover : Palette.page
                            border.width: 1
                            border.color: searchInput.activeFocus ? Palette.borderFocus : (searchBoxMouseArea.containsMouse ? Palette.borderHover : Palette.border)
                            Layout.alignment: Qt.AlignVCenter

                            Behavior on color { ColorAnimation { duration: 150 } }
                            Behavior on border.color { ColorAnimation { duration: 150 } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Icon {
                                    name: "search"
                                    size: 16
                                    color: searchInput.activeFocus ? Palette.text : Palette.dim
                                    Layout.alignment: Qt.AlignVCenter
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    Text {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Search settings…"
                                        font.family: "Inter"
                                        font.pixelSize: 12
                                        color: Palette.dim
                                        visible: searchInput.text === ""
                                    }

                                    TextInput {
                                        id: searchInput
                                        anchors.fill: parent
                                        verticalAlignment: TextInput.AlignVCenter
                                        font.family: "Inter"
                                        font.pixelSize: 12
                                        color: Palette.text
                                        selectionColor: Palette.accent
                                        selectedTextColor: Palette.accentText
                                        selectByMouse: true
                                        clip: true

                                        Keys.onEscapePressed: function(event) {
                                            searchInput.text = "";
                                            searchInput.focus = false;
                                            event.accepted = true;
                                        }

                                        Keys.onUpPressed: function(event) {
                                            win.moveSelection(-1);
                                            event.accepted = true;
                                        }

                                        Keys.onDownPressed: function(event) {
                                            win.moveSelection(1);
                                            event.accepted = true;
                                        }
                                    }
                                }

                                Icon {
                                    name: "close"
                                    size: 14
                                    color: Palette.muted
                                    visible: searchInput.text !== ""
                                    Layout.alignment: Qt.AlignVCenter

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            searchInput.text = "";
                                            searchInput.focus = true;
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                id: searchBoxMouseArea
                                anchors.fill: parent
                                cursorShape: Qt.IBeamCursor
                                acceptedButtons: Qt.NoButton
                            }
                        }

                        // Close window button
                        Rectangle {
                            width: 28
                            height: 28
                            radius: 6
                            color: closeBtnMouse.containsMouse ? Palette.borderStrong : Palette.transparent
                            Layout.alignment: Qt.AlignVCenter

                            Icon {
                                anchors.centerIn: parent
                                name: "close"
                                size: 16
                                color: closeBtnMouse.containsMouse ? Palette.accent : Palette.muted
                            }

                            MouseArea {
                                id: closeBtnMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.hide()
                            }
                        }
                    }
                }

                // ── Body: Sidebar + Content ─────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0

                    // ── Sidebar (240px) ──────────────────────────────
                    Rectangle {
                        id: sidebar
                        Layout.preferredWidth: 240
                        Layout.fillHeight: true
                        color: Palette.sidebar

                        Rectangle {
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right
                            width: 1
                            color: Palette.border
                        }

                        Flickable {
                            id: sidebarFlickable
                            anchors.fill: parent
                            // No click-and-drag scrolling: only the wheel, the
                            // touchpad and the scroll bar move the list.
                            interactive: false

                            WheelHandler {
                                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                onWheel: function(event) {
                                    const f = sidebarFlickable;
                                    // Faster scrolling (user): 400 px per wheel notch, touchpad x1.6.
                                    const step = event.pixelDelta.y !== 0 ? event.pixelDelta.y * 1.6 : event.angleDelta.y / 120 * 400;
                                    f.contentY = Math.max(0, Math.min(Math.max(0, f.contentHeight - f.height), f.contentY - step));
                                }
                            }
                            contentWidth: width
                            contentHeight: sidebarCol.implicitHeight + 16
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            ColumnLayout {
                                id: sidebarCol
                                x: 8
                                y: 8
                                width: sidebarFlickable.width - 16
                                spacing: 4

                                // Account card (above DESKTOP, no section title): opens About, where the account is
                                Rectangle {
                                    id: profileCard
                                    readonly property bool isMatched: {
                                        var q = searchInput.text.trim().toLowerCase();
                                        return q === "" || "profile".indexOf(q) !== -1 || "account".indexOf(q) !== -1 || (root.profileUser !== "—" && root.profileUser.toLowerCase().indexOf(q) !== -1);
                                    }
                                    visible: isMatched
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: visible ? 64 : 0
                                    Layout.bottomMargin: 6
                                    radius: 10
                                    color: root.currentPage === "About" ? Palette.cardSelected : (profileMouseArea.containsMouse ? Palette.cardHover : Palette.surfaceLow)
                                    border.width: 1
                                    border.color: root.currentPage === "About" ? Palette.borderFocus : (profileMouseArea.containsMouse ? Palette.borderHover : Palette.border)
                                    clip: true

                                    Behavior on color { ColorAnimation { duration: 150 } }
                                    Behavior on border.color { ColorAnimation { duration: 150 } }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 10

                                        // Round avatar (first letter of user name in circle)
                                        Rectangle {
                                            width: 36
                                            height: 36
                                            radius: 18
                                            color: Palette.surfaceElevated
                                            border.width: 1
                                            border.color: root.currentPage === "About" ? Palette.borderFocus : Palette.borderStrong
                                            Layout.alignment: Qt.AlignVCenter

                                            Text {
                                                anchors.centerIn: parent
                                                text: root.profileUser !== "—" && root.profileUser.length > 0 ? root.profileUser.charAt(0).toUpperCase() : "—"
                                                font.family: "Inter"
                                                font.pixelSize: 15
                                                font.weight: Font.DemiBold
                                                color: Palette.text
                                            }
                                        }

                                        // User details
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.alignment: Qt.AlignVCenter
                                            spacing: 1

                                            Text {
                                                text: root.profileUser
                                                font.family: "Inter"
                                                font.pixelSize: 13
                                                font.weight: Font.DemiBold
                                                color: root.currentPage === "About" || profileMouseArea.containsMouse ? Palette.accent : Palette.text
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }

                                            Text {
                                                text: (root.profileDistro !== "—" || root.profileDistroVersion !== "—")
                                                      ? (root.profileDistro + (root.profileDistroVersion !== "—" ? (" · " + root.profileDistroVersion) : ""))
                                                      : "—"
                                                font.family: "Inter"
                                                font.pixelSize: 11
                                                color: Palette.muted
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }

                                            Text {
                                                text: root.profileKernel !== "—" ? ("Linux " + root.profileKernel) : "—"
                                                font.family: "JetBrainsMono Nerd Font"
                                                font.pixelSize: 10
                                                color: Palette.subtext
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: profileMouseArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.currentPage = "About";
                                        }
                                    }
                                }

                                Repeater {
                                    model: win.sections

                                    ColumnLayout {
                                        id: sectionGroup
                                        required property var modelData

                                        readonly property bool hasMatches: {
                                            var q = searchInput.text.trim().toLowerCase();
                                            if (q === "") return true;
                                            for (var i = 0; i < sectionGroup.modelData.items.length; ++i) {
                                                if (sectionGroup.modelData.items[i].name.toLowerCase().indexOf(q) !== -1) {
                                                    return true;
                                                }
                                            }
                                            return false;
                                        }

                                        visible: hasMatches
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            text: sectionGroup.modelData.title
                                            font.family: "JetBrainsMono Nerd Font"
                                            font.pixelSize: 10
                                            font.weight: Font.Medium
                                            font.capitalization: Font.AllUppercase
                                            font.letterSpacing: 1.0
                                            color: Palette.dim
                                            Layout.leftMargin: 8
                                            Layout.topMargin: 4
                                            Layout.bottomMargin: 2
                                        }

                                        Repeater {
                                            model: sectionGroup.modelData.items

                                            Rectangle {
                                                id: itemRect
                                                required property var modelData

                                                readonly property bool isMatched: {
                                                    var q = searchInput.text.trim().toLowerCase();
                                                    return q === "" || itemRect.modelData.name.toLowerCase().indexOf(q) !== -1;
                                                }

                                                visible: isMatched
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: visible ? 32 : 0
                                                radius: 8
                                                color: root.currentPage === itemRect.modelData.page ? Palette.card : (itemMouseArea.containsMouse ? Palette.cardHover : Palette.transparent)
                                                border.width: root.currentPage === itemRect.modelData.page ? 1 : 0
                                                border.color: Palette.border

                                                Behavior on color { ColorAnimation { duration: 150 } }

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 8
                                                    spacing: 10

                                                    Icon {
                                                        name: itemRect.modelData.icon
                                                        size: 18
                                                        color: root.currentPage === itemRect.modelData.page ? Palette.text : (itemMouseArea.containsMouse ? Palette.text : Palette.muted)
                                                        Layout.alignment: Qt.AlignVCenter
                                                    }

                                                    Text {
                                                        text: itemRect.modelData.name
                                                        font.family: "Inter"
                                                        font.pixelSize: 13
                                                        font.weight: root.currentPage === itemRect.modelData.page ? Font.Medium : Font.Normal
                                                        color: root.currentPage === itemRect.modelData.page ? Palette.text : (itemMouseArea.containsMouse ? Palette.text : Palette.muted)
                                                        Layout.fillWidth: true
                                                        Layout.alignment: Qt.AlignVCenter
                                                    }
                                                }

                                                MouseArea {
                                                    id: itemMouseArea
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        root.currentPage = itemRect.modelData.page;
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Thin scroll indicator on right edge
                        Rectangle {
                            id: sidebarScrollIndicator
                            anchors.right: parent.right
                            anchors.rightMargin: 2
                            width: 3
                            radius: 1.5
                            color: Palette.borderStrong
                            visible: sidebarFlickable.contentHeight > sidebarFlickable.height
                            height: visible ? Math.max(24, sidebarFlickable.height * (sidebarFlickable.height / sidebarFlickable.contentHeight)) : 0
                            y: visible && (sidebarFlickable.contentHeight > sidebarFlickable.height)
                               ? Math.max(0, Math.min(sidebarFlickable.height - height, (sidebarFlickable.contentY / (sidebarFlickable.contentHeight - sidebarFlickable.height)) * (sidebarFlickable.height - height)))
                               : 0
                        
                            // Drag the bar to scroll (it is thin, so the grab area is wider).
                            MouseArea {
                                anchors.fill: parent
                                anchors.leftMargin: -8
                                anchors.rightMargin: -2
                                cursorShape: Qt.PointingHandCursor
                                property real grabOffset: 0
                                function scrollTo(mouseY) {
                                    const bar = parent;
                                    const track = sidebarFlickable.height - bar.height;
                                    const pos = bar.mapToItem(sidebarFlickable, 0, mouseY).y - grabOffset;
                                    const frac = track > 0 ? Math.max(0, Math.min(1, pos / track)) : 0;
                                    sidebarFlickable.contentY = frac * (sidebarFlickable.contentHeight - sidebarFlickable.height);
                                }
                                onPressed: function(mouse) { grabOffset = mouse.y; }
                                onPositionChanged: function(mouse) { if (pressed) scrollTo(mouse.y); }
                            }
                        }
                    }

                    // ── Content Area ─────────────────────────────────
                    Rectangle {
                        id: contentArea
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: Palette.window

                        Flickable {
                            id: flickable
                            anchors.fill: parent
                            // No click-and-drag scrolling: only the wheel, the
                            // touchpad and the scroll bar move the list.
                            interactive: false

                            WheelHandler {
                                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                onWheel: function(event) {
                                    const f = flickable;
                                    // Faster scrolling (user): 400 px per wheel notch, touchpad x1.6.
                                    const step = event.pixelDelta.y !== 0 ? event.pixelDelta.y * 1.6 : event.angleDelta.y / 120 * 400;
                                    f.contentY = Math.max(0, Math.min(Math.max(0, f.contentHeight - f.height), f.contentY - step));
                                }
                            }
                            contentWidth: width
                            contentHeight: pageLoader.item ? pageLoader.item.implicitHeight + 56 : 0
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            Loader {
                                id: pageLoader
                                x: 28
                                y: 28
                                width: flickable.width - 56
                                source: Qt.resolvedUrl("pages/" + root.currentPage + "Page.qml")
                                onLoaded: {
                                    if (item && "settings" in item)
                                        item.settings = root;
                                }
                            }
                        }

                        // Thin scroll indicator on right edge
                        Rectangle {
                            id: contentScrollIndicator
                            anchors.right: parent.right
                            anchors.rightMargin: 2
                            width: 3
                            radius: 1.5
                            color: Palette.borderStrong
                            visible: flickable.contentHeight > flickable.height
                            height: visible ? Math.max(24, flickable.height * (flickable.height / flickable.contentHeight)) : 0
                            y: visible && (flickable.contentHeight > flickable.height)
                               ? Math.max(0, Math.min(flickable.height - height, (flickable.contentY / (flickable.contentHeight - flickable.height)) * (flickable.height - height)))
                               : 0
                        
                            // Drag the bar to scroll (it is thin, so the grab area is wider).
                            MouseArea {
                                anchors.fill: parent
                                anchors.leftMargin: -8
                                anchors.rightMargin: -2
                                cursorShape: Qt.PointingHandCursor
                                property real grabOffset: 0
                                function scrollTo(mouseY) {
                                    const bar = parent;
                                    const track = flickable.height - bar.height;
                                    const pos = bar.mapToItem(flickable, 0, mouseY).y - grabOffset;
                                    const frac = track > 0 ? Math.max(0, Math.min(1, pos / track)) : 0;
                                    flickable.contentY = frac * (flickable.contentHeight - flickable.height);
                                }
                                onPressed: function(mouse) { grabOffset = mouse.y; }
                                onPositionChanged: function(mouse) { if (pressed) scrollTo(mouse.y); }
                            }
                        }

                        // ── Save / Reset bar (only while something is unsaved) ──
                        Rectangle {
                            id: saveBar
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 16
                            height: 52
                            radius: 14
                            color: Palette.surfaceElevated
                            border.width: 1
                            border.color: Palette.borderStrong
                            visible: opacity > 0
                            opacity: root.unsavedCount > 0 ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 150 } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 18
                                anchors.rightMargin: 10
                                spacing: 10

                                Text {
                                    text: root.unsavedCount === 1 ? "You have 1 unsaved change" : "You have " + root.unsavedCount + " unsaved changes"
                                    font.family: "Inter"
                                    font.pixelSize: 13
                                    color: Palette.text
                                    Layout.fillWidth: true
                                }

                                Rectangle {
                                    implicitWidth: resetText.implicitWidth + 28
                                    implicitHeight: 34
                                    radius: 10
                                    color: resetMouse.containsMouse ? Palette.cardHover : Palette.card
                                    border.width: 1
                                    border.color: Palette.borderStrong
                                    Text {
                                        id: resetText
                                        anchors.centerIn: parent
                                        text: "Reset"
                                        font.family: "Inter"
                                        font.pixelSize: 13
                                        color: Palette.text
                                    }
                                    MouseArea {
                                        id: resetMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.reset()
                                    }
                                }

                                Rectangle {
                                    implicitWidth: saveText.implicitWidth + 32
                                    implicitHeight: 34
                                    radius: 10
                                    color: saveMouse.containsMouse ? Palette.buttonHover : Palette.accent
                                    Text {
                                        id: saveText
                                        anchors.centerIn: parent
                                        text: "Save"
                                        font.family: "Inter"
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                        color: Palette.accentText
                                    }
                                    MouseArea {
                                        id: saveMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.save()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
