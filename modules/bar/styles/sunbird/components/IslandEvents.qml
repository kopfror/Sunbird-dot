import QtQuick
import Quickshell.Services.Notifications
import qs.config
import qs.services
import qs.theme

// Event queue and service watchers for the Sunbird live clock island.
// Priority: recording (1) > privacy (2) > notification (3) > volume/brightness (4) > media (5) > charger (6).
// Zero timers run while idle.
Item {
    id: root

    required property var privacy

    visible: false
    width: 0
    height: 0

    property bool active: false
    property string kind: ""
    property var payload: ({})
    property int seq: 0

    signal privacyGliding(string privacyKind, color accentColor)

    property int _currentPriority: 99
    property var _queued: null
    property bool _armed: false
    property bool _lastRecActive: false

    // Baseline snapshots to ignore initial startup values.
    property real _lastVol: -1
    property bool _lastMuted: false
    property var _lastSink: null
    property real _lastBright: -1
    property bool _lastBrightAvail: false
    property bool _lastCharging: false
    property bool _lastPlaying: false
    property string _lastTitle: ""
    property bool _lastMic: false
    property bool _lastCam: false

    function _priorityFor(k: string): int {
        switch (k) {
        case "recording": return 1;
        case "privacy": return 2;
        case "notification": return 3;
        case "volume":
        case "brightness": return 4;
        case "media": return 5;
        case "charger": return 6;
        default: return 99;
        }
    }

    function trigger(k: string, data: var): void {
        const p = _priorityFor(k);
        if (!active) {
            kind = k;
            payload = data;
            _currentPriority = p;
            seq += 1;
            active = true;
            holdTimer.restart();
            return;
        }
        if (k === kind) {
            payload = data;
            // For continuous level bars (volume/brightness), update target smoothly
            // without re-triggering entrance/expand animations on every step.
            if (k !== "volume" && k !== "brightness")
                seq += 1;
            holdTimer.restart();
            return;
        }
        if (p <= _currentPriority) {
            kind = k;
            payload = data;
            _currentPriority = p;
            seq += 1;
            holdTimer.restart();
            return;
        }
        // Lower priority than current: queue newest.
        _queued = { kind: k, priority: p, payload: data };
    }

    function _snapshotBaselines(): void {
        _lastSink = Audio.sink;
        _lastVol = Audio.volume;
        _lastMuted = Audio.muted;
        _lastBrightAvail = Brightness.available;
        _lastBright = Brightness.value;
        _lastCharging = Battery.charging;
        _lastPlaying = Media.isPlaying;
        _lastTitle = Media.title;
        _lastMic = privacy.micActive;
        _lastCam = privacy.camActive;
        _lastRecActive = Recording.active;
    }

    // One-shot startup grace so initial service bindings do not trigger events.
    Timer {
        id: armTimer

        interval: 600
        running: true
        repeat: false
        onTriggered: {
            root._snapshotBaselines();
            root._armed = true;
        }
    }

    // Runs only while an event is displayed.
    Timer {
        id: holdTimer

        interval: 2000
        repeat: false
        onTriggered: {
            if (root.kind === "privacy") {
                const pk = root.payload.privacyKind ?? "mic";
                const acc = root.payload.accent ?? Theme.warning;
                root.privacyGliding(pk, acc);
            }
            if (root._queued !== null) {
                const next = root._queued;
                root._queued = null;
                root.kind = next.kind;
                root.payload = next.payload;
                root._currentPriority = next.priority;
                root.seq += 1;
                holdTimer.restart();
            } else {
                root.active = false;
                root._currentPriority = 99;
            }
        }
    }

    // ---- Audio (volume / mute) ----
    Connections {
        target: Audio

        function onSinkChanged(): void {
            root._lastSink = Audio.sink;
            root._lastVol = Audio.volume;
            root._lastMuted = Audio.muted;
        }
        function onVolumeChanged(): void {
            if (!root._armed || !Audio.sink)
                return;
            if (Math.abs(Audio.volume - root._lastVol) < 0.005)
                return;
            root._lastVol = Audio.volume;
            root.trigger("volume", { value: Audio.volume, muted: Audio.muted });
        }
        function onMutedChanged(): void {
            if (!root._armed || !Audio.sink)
                return;
            if (Audio.muted === root._lastMuted)
                return;
            root._lastMuted = Audio.muted;
            root.trigger("volume", { value: Audio.volume, muted: Audio.muted });
        }
    }

    // ---- Brightness ----
    Connections {
        target: Brightness

        function onAvailableChanged(): void {
            root._lastBrightAvail = Brightness.available;
            root._lastBright = Brightness.value;
        }
        function onValueChanged(): void {
            if (!root._armed || !Brightness.available)
                return;
            if (!root._lastBrightAvail) {
                root._lastBrightAvail = true;
                root._lastBright = Brightness.value;
                return;
            }
            if (Math.abs(Brightness.value - root._lastBright) < 0.005)
                return;
            root._lastBright = Brightness.value;
            // Brightness is not shown in the island (user, 2026-11-25).
        }
    }

    // ---- Notifications ----
    function inQuietHours(): bool {
        const q = Config.notifications.quietHours;
        if (!q || q === "off")
            return false;
        const parts = q.split("-").map(Number);
        const h = new Date().getHours();
        return parts[0] > parts[1] ? (h >= parts[0] || h < parts[1]) : (h >= parts[0] && h < parts[1]);
    }

    Connections {
        target: Notifications

        function onPopup(n): void {
            if (Notifications.doNotDisturb || !n)
                return;
            // Same filter as modules/notifications/Popups.qml: muted apps and
            // quiet hours hold back everything but critical notifications.
            const critical = n.urgency === NotificationUrgency.Critical;
            if (!critical && (Config.notifications.mutedApps || []).indexOf(n.appName) !== -1)
                return;
            if (!critical && root.inQuietHours())
                return;
            root.trigger("notification", {
                appName: n.appName || "Notification",
                appIcon: n.appIcon || "",
                summary: n.summary || n.body || n.appName || "Notification"
            });
        }
    }

    // ---- Media ----
    Connections {
        target: Media

        function onIsPlayingChanged(): void {
            if (!root._armed)
                return;
            const wasPlaying = root._lastPlaying;
            root._lastPlaying = Media.isPlaying;
            root._lastTitle = Media.title;
            if (Media.isPlaying && !wasPlaying && Media.title !== "") {
                root.trigger("media", { title: Media.title, artist: Media.artist });
            }
        }
        function onTitleChanged(): void {
            if (!root._armed)
                return;
            if (Media.title === root._lastTitle)
                return;
            root._lastTitle = Media.title;
            if (Media.isPlaying && Media.title !== "") {
                root.trigger("media", { title: Media.title, artist: Media.artist });
            }
        }
    }

    // ---- Battery / Charger ----
    Connections {
        target: Battery

        function onPresentChanged(): void {
            root._lastCharging = Battery.charging;
        }
        function onChargingChanged(): void {
            if (!root._armed || !Battery.present)
                return;
            if (Battery.charging === root._lastCharging)
                return;
            root._lastCharging = Battery.charging;
            root.trigger("charger", {
                charging: Battery.charging,
                percent: Math.round(Battery.percent)
            });
        }
    }

    // ---- Recording ----
    Connections {
        target: Recording

        function onActiveChanged(): void {
            if (!root._armed) {
                root._lastRecActive = Recording.active;
                return;
            }
            if (Recording.active && !root._lastRecActive) {
                root.trigger("recording", { state: "started" });
            } else if (!Recording.active && root._lastRecActive) {
                root.trigger("recording", { state: "saved" });
            }
            root._lastRecActive = Recording.active;
        }
    }

    // ---- Privacy (mic / camera) ----
    Connections {
        target: root.privacy

        function onMicActiveChanged(): void {
            if (!root._armed) {
                root._lastMic = root.privacy.micActive;
                return;
            }
            if (root.privacy.micActive && !root._lastMic) {
                root.trigger("privacy", {
                    privacyKind: "mic",
                    app: root.privacy.micApp,
                    accent: Theme.warning
                });
            }
            root._lastMic = root.privacy.micActive;
        }
        function onCamActiveChanged(): void {
            if (!root._armed) {
                root._lastCam = root.privacy.camActive;
                return;
            }
            if (root.privacy.camActive && !root._lastCam) {
                root.trigger("privacy", {
                    privacyKind: "cam",
                    app: root.privacy.camApp,
                    accent: Theme.success
                });
            }
            root._lastCam = root.privacy.camActive;
        }
    }
}
