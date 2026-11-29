pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config as SbConfig

// Real weather service for Kairos: geo-IP (ip-api.com -> ipwho.is) + Open-Meteo
// primary, with wttr.in fallback (no API key required).
Singleton {
    id: root

    readonly property bool _styleActive: SbConfig.Config.bar.style === "kairos"
    readonly property int _refreshIntervalMs: 900000 // 15 min
    property double _lastFetchMs: 0
    property int _retryCount: 0

    property bool available: false
    property var current: ({ code: 0 })
    property bool isDay: true
    property real tempNow: 20
    property string city: ""
    property string location: ""
    property string condition: "Clear"
    property string unit: "celsius" // "celsius" | "fahrenheit"

    property real _tempC: 20
    property real _tempF: 68
    property real _lat: 0
    property real _lon: 0
    property bool _hasCoords: false

    function setUnit(u: string): void {
        root.unit = (u === "fahrenheit") ? "fahrenheit" : "celsius";
        root.tempNow = (root.unit === "fahrenheit") ? root._tempF : root._tempC;
    }

    function _stopAll(): void {
        retryTimer.stop();
        ipApiProc.running = false;
        ipWhoProc.running = false;
        openMeteoProc.running = false;
        wttrProc.running = false;
    }

    function _scheduleRetry(): void {
        if (!root._styleActive || root._retryCount >= 3)
            return;
        root._retryCount++;
        retryTimer.interval = 4000 * Math.pow(2, root._retryCount - 1);
        retryTimer.restart();
    }

    function refresh(): void {
        if (!root._styleActive)
            return;
        if (ipApiProc.running || ipWhoProc.running || openMeteoProc.running || wttrProc.running)
            return;
        if (root._hasCoords) {
            root._fetchOpenMeteo();
        } else {
            ipApiProc.running = true;
        }
    }

    function _fetchOpenMeteo(): void {
        if (!root._styleActive || !root._hasCoords || openMeteoProc.running)
            return;
        const url = "https://api.open-meteo.com/v1/forecast?latitude=" + root._lat
            + "&longitude=" + root._lon
            + "&current=temperature_2m,weather_code,is_day&timezone=auto";
        openMeteoProc.command = ["curl", "-s", "--max-time", "10", url];
        openMeteoProc.running = true;
    }

    function _fetchWttr(): void {
        if (!root._styleActive || wttrProc.running)
            return;
        const query = root._hasCoords ? (root._lat + "," + root._lon) : "";
        wttrProc.command = ["curl", "-s", "--max-time", "10", "https://wttr.in/" + query + "?format=j1"];
        wttrProc.running = true;
    }

    function _wmoCondition(code: int, day: bool): string {
        if (code === 0) return day ? "Sunny" : "Clear";
        if (code === 1) return day ? "Mostly sunny" : "Mostly clear";
        if (code === 2) return "Partly cloudy";
        if (code === 3) return "Overcast";
        if (code === 45 || code === 48) return "Fog";
        if (code >= 51 && code <= 55) return "Drizzle";
        if (code === 56 || code === 57) return "Freezing drizzle";
        if (code === 61 || code === 80) return "Light rain";
        if (code === 63 || code === 81) return "Rain";
        if (code === 65 || code === 82) return "Heavy rain";
        if (code === 66 || code === 67) return "Freezing rain";
        if (code >= 71 && code <= 77 || code === 85 || code === 86) return "Snow";
        if (code === 95) return "Thunderstorm";
        if (code === 96 || code === 99) return "Hailstorm";
        return "Cloudy";
    }

    function _wttrToWmo(code: string): int {
        const c = parseInt(code) || 113;
        switch (c) {
            case 113: return 0; // Clear/Sunny
            case 116: return 1; // Partly cloudy
            case 119: return 2; // Cloudy
            case 122: return 3; // Overcast
            case 143:
            case 248:
            case 260: return 45; // Fog/Mist
            case 200:
            case 386:
            case 389:
            case 392:
            case 395: return 95; // Thunderstorm
            case 263:
            case 266:
            case 281:
            case 284:
            case 293:
            case 296:
            case 299:
            case 302:
            case 305:
            case 308:
            case 311:
            case 314:
            case 353:
            case 356:
            case 359: return 61; // Rain
            case 179:
            case 182:
            case 185:
            case 227:
            case 230:
            case 317:
            case 320:
            case 323:
            case 326:
            case 329:
            case 332:
            case 335:
            case 338:
            case 350:
            case 368:
            case 371:
            case 374:
            case 377: return 71; // Snow
            default: return 2;
        }
    }

    function _parseWttr(jsonStr: string): bool {
        try {
            const data = JSON.parse(jsonStr);
            const curr = data?.current_condition?.[0];
            if (!curr) return false;

            const area = data?.nearest_area?.[0];
            const areaName = area?.areaName?.[0]?.value || area?.region?.[0]?.value || "";
            const lat = parseFloat(area?.latitude);
            const lon = parseFloat(area?.longitude);
            if (!isNaN(lat) && !isNaN(lon)) {
                root._lat = lat;
                root._lon = lon;
                root._hasCoords = true;
            }

            root._tempC = parseFloat(curr.temp_C) || 0;
            root._tempF = parseFloat(curr.temp_F) || Math.round(root._tempC * 9 / 5 + 32);
            root.tempNow = (root.unit === "fahrenheit") ? root._tempF : root._tempC;

            if (areaName) {
                root.city = areaName;
                root.location = areaName;
            } else if (!root.city) {
                root.city = "Local";
                root.location = "Local";
            }
            root.condition = curr.weatherDesc?.[0]?.value || "Clear";

            const code = root._wttrToWmo(curr.weatherCode);
            root.current = { code: code };

            const hr = new Date().getHours();
            root.isDay = (hr >= 6 && hr < 21);
            root.available = true;
            root._lastFetchMs = Date.now();
            root._retryCount = 0;
            return true;
        } catch (e) {
            return false;
        }
    }

    on_StyleActiveChanged: {
        if (!_styleActive) {
            root._stopAll();
        } else if (!root.available || (Date.now() - root._lastFetchMs > root._refreshIntervalMs)) {
            root._retryCount = 0;
            root.refresh();
        }
    }

    Process {
        id: ipApiProc
        command: ["curl", "-s", "--max-time", "8", "http://ip-api.com/json/?fields=status,lat,lon,city,regionName"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root._styleActive) return;
                try {
                    const data = JSON.parse(this.text);
                    if (data && data.status === "success" && data.lat !== undefined && data.lon !== undefined) {
                        root._lat = Number(data.lat);
                        root._lon = Number(data.lon);
                        root._hasCoords = true;
                        root.city = data.city || data.regionName || "Local";
                        root.location = root.city;
                        root._fetchOpenMeteo();
                        return;
                    }
                } catch (e) {}
                ipWhoProc.running = true;
            }
        }
    }

    Process {
        id: ipWhoProc
        command: ["curl", "-s", "--max-time", "8", "https://ipwho.is/"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root._styleActive) return;
                try {
                    const data = JSON.parse(this.text);
                    if (data && data.success && data.latitude !== undefined && data.longitude !== undefined) {
                        root._lat = Number(data.latitude);
                        root._lon = Number(data.longitude);
                        root._hasCoords = true;
                        root.city = data.city || data.region || "Local";
                        root.location = root.city;
                        root._fetchOpenMeteo();
                        return;
                    }
                } catch (e) {}
                root._fetchWttr();
            }
        }
    }

    Process {
        id: openMeteoProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root._styleActive) return;
                try {
                    const data = JSON.parse(this.text);
                    const curr = data?.current;
                    if (curr && curr.temperature_2m !== undefined) {
                        root._tempC = parseFloat(curr.temperature_2m) || 0;
                        root._tempF = Math.round(root._tempC * 9 / 5 + 32);
                        root.tempNow = (root.unit === "fahrenheit") ? root._tempF : root._tempC;
                        root.isDay = curr.is_day === 1;
                        const code = parseInt(curr.weather_code) || 0;
                        root.current = { code: code };
                        root.condition = root._wmoCondition(code, root.isDay);
                        if (!root.city) root.city = "Local";
                        root.location = root.city;
                        root.available = true;
                        root._lastFetchMs = Date.now();
                        root._retryCount = 0;
                        return;
                    }
                } catch (e) {}
                root._fetchWttr();
            }
        }
    }

    Process {
        id: wttrProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root._styleActive) return;
                if (!root._parseWttr(this.text)) {
                    root._scheduleRetry();
                }
            }
        }
    }

    Timer {
        id: retryTimer
        interval: 4000
        repeat: false
        onTriggered: {
            if (root._styleActive)
                root.refresh();
        }
    }

    Timer {
        id: refreshTimer
        interval: root._refreshIntervalMs
        repeat: true
        running: root._styleActive
        onTriggered: root.refresh()
    }

    Component.onCompleted: {
        if (root._styleActive)
            root.refresh();
    }
}
