pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.config as SbConfig
import "../../"

Item {
    id: root

    readonly property bool _styleActive: SbConfig.Config.bar.style === "python"
    on_StyleActiveChanged: {
        if (!_styleActive) {
            autoProcess.running = false;
            manualProcess.running = false;
            root.isDetecting = false;
        }
    }

    property var locationData: (typeof Config !== "undefined" && Config.rawSettings && Config.rawSettings.general && Config.rawSettings.general.location) ? Config.rawSettings.general.location : ({})
    property bool isDetecting: false

    readonly property string ip: locationData.ip || ""
    readonly property real latitude: locationData.latitude !== undefined ? Number(locationData.latitude) : 0.0
    readonly property real longitude: locationData.longitude !== undefined ? Number(locationData.longitude) : 0.0
    readonly property string city: locationData.city || "Unknown"
    readonly property string region: locationData.region || "Unknown"
    readonly property string regionCode: locationData.region_code || ""
    readonly property string countryName: locationData.country_name || locationData.country || "Unknown"
    readonly property string countryCode: locationData.country_code || ""
    readonly property string postal: locationData.postal || locationData.zip || ""
    readonly property string timezone: locationData.timezone || "UTC"
    readonly property string utcOffset: locationData.utc_offset || ""
    readonly property string currency: locationData.currency || ""
    readonly property string languages: locationData.languages || ""
    readonly property string asn: locationData.asn || ""
    readonly property string org: locationData.org || ""
    readonly property string source: locationData.source || "unknown"
    readonly property var updatedAt: locationData.updated_at !== undefined ? locationData.updated_at : 0

    readonly property var entries: {
        let arr = [];
        if (root.locationData) {
            for (let key in root.locationData) {
                let val = root.locationData[key];
                if (key === "updated_at" && typeof val === "number") {
                    val = new Date(val * 1000).toLocaleString();
                }
                arr.push({ label: key, value: String(val) });
            }
        }
        return arr;
    }

    signal locationUpdated()

    Connections {
        target: typeof Config !== "undefined" ? Config : null
        function onSettingsLoaded() {
            let gs = Config.getSetting("general", {});
            root.locationData = gs && gs.location ? gs.location : {};
            root.isDetecting = false;
            root.locationUpdated();
        }
    }

    onLocationDataChanged: {
        root.locationUpdated();
    }

    function get(key, fallbackValue) {
        if (root.locationData && root.locationData.hasOwnProperty(key)) {
            return root.locationData[key];
        }
        return fallbackValue !== undefined ? fallbackValue : "";
    }

    function detectAuto() {
        if (!root._styleActive || !Caching.payloadDir) return;
        if (autoProcess.running) return;
        root.isDetecting = true;
        autoProcess.running = true;
    }

    function setManual(lat, lon) {
        if (!root._styleActive || !Caching.payloadDir) return;
        root.isDetecting = true;
        manualProcess.lat = lat.toString();
        manualProcess.lon = lon.toString();
        manualProcess.running = false;
        manualProcess.running = true;
    }

    function _loadFromCache(rawText) {
        if (!rawText) return;
        let txt = typeof rawText === "function" ? rawText() : rawText;
        if (typeof txt !== "string") txt = String(txt || "");
        txt = txt.trim();
        if (!txt) return;
        try {
            let parsed = JSON.parse(txt);
            if (parsed && typeof parsed === "object" && parsed.latitude !== undefined && parsed.longitude !== undefined) {
                let gs = (typeof Config !== "undefined" && Config.dataReady) ? Config.getSetting("general", {}) : null;
                if (!gs || !gs.location || Object.keys(gs.location).length === 0) {
                    root.locationData = parsed;
                }
            }
        } catch (e) {}
    }

    FileView {
        id: locationCacheWatcher
        path: Caching.cacheDir ? (Caching.cacheDir + "/location.json") : ""
        watchChanges: true
        printErrors: false
        onLoaded: root._loadFromCache(typeof locationCacheWatcher.text === "function" ? locationCacheWatcher.text() : locationCacheWatcher.text)
        onFileChanged: {
            locationCacheWatcher.reload();
        }
    }

    Process {
        id: autoProcess
        command: ["bash", "-c", "exec " + Caching.scriptsPath + "/location.sh --refresh"]
        onExited: {
            root.isDetecting = false;
            locationCacheWatcher.reload();
        }
    }

    Process {
        id: manualProcess
        property string lat: ""
        property string lon: ""
        command: ["bash", "-c", "exec " + Caching.scriptsPath + "/location_manual.sh '" + lat + "' '" + lon + "'"]
        onExited: {
            root.isDetecting = false;
            locationCacheWatcher.reload();
        }
    }

    Component.onCompleted: {
        if (typeof Config !== "undefined" && Config.dataReady) {
            let gs = Config.getSetting("general", {});
            if (gs && gs.location && Object.keys(gs.location).length > 0) {
                root.locationData = gs.location;
            }
        }
    }
}
