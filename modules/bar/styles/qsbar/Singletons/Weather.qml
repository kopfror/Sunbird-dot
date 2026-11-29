pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config as SbConfig
import "../weather.js" as Wx

// Weather service for qsbar: geo-IP (ip-api.com -> ipwho.is) + Open-Meteo
// (current conditions + 8-hour forecast), with wttr.in fallback.
Singleton {
    id: root

    readonly property bool _styleActive: SbConfig.Config.bar.style === "qsbar"
    readonly property int _refreshIntervalMs: 900000 // 15 min
    property double _lastFetchMs: 0
    property int _retryCount: 0

    property bool available: false
    property string status: "loading" // "loading" | "ready" | "error"
    property var current: null
    property var hourly: []
    property string location: ""
    property string city: ""
    property string condition: "Loading…"
    property real tempNow: 20
    property string temp: "--"

    property real _lat: 0
    property real _lon: 0
    property bool _hasCoords: false

    function _stopAll(): void {
        retryTimer.stop();
        ipApiProc.running = false;
        ipWhoProc.running = false;
        openMeteoProc.running = false;
        wttrProc.running = false;
    }

    function _degToCompass(deg): string {
        if (deg === undefined || deg === null || isNaN(deg)) return "N";
        const dirs = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"];
        return dirs[Math.round(((Number(deg) % 360) + 360) % 360 / 22.5) % 16];
    }

    function _wttrToWmo(code): int {
        const c = parseInt(code) || 113;
        switch (c) {
            case 113: return 0;
            case 116: return 2;
            case 119: return 2;
            case 122: return 3;
            case 143: case 248: case 260: return 45;
            case 200: case 386: case 389: case 392: case 395: return 95;
            case 263: case 266: case 281: case 284: return 51;
            case 293: case 296: case 353: return 61;
            case 299: case 302: case 305: case 308: case 311: case 314: case 356: case 359: return 63;
            case 179: case 182: case 185: case 227: case 230: case 317: case 320:
            case 323: case 326: case 329: case 332: case 335: case 338: case 350:
            case 368: case 371: case 374: case 377: return 71;
            default: return 2;
        }
    }

    function _scheduleRetry(): void {
        if (!root._styleActive)
            return;
        if (root._retryCount < 3) {
            root._retryCount++;
            retryTimer.interval = 4000 * Math.pow(2, root._retryCount - 1);
            retryTimer.restart();
        } else if (!root.available) {
            root.status = "error";
            root.condition = "Offline";
        }
    }

    function refresh(): void {
        if (!root._styleActive)
            return;
        if (ipApiProc.running || ipWhoProc.running || openMeteoProc.running || wttrProc.running)
            return;
        if (!root.available)
            root.status = "loading";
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
            + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,wind_direction_10m,precipitation_probability,weather_code,is_day"
            + "&hourly=temperature_2m,weather_code,is_day"
            + "&forecast_days=2&timezone=auto";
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

    function _parseOpenMeteo(raw: string): bool {
        try {
            const data = JSON.parse(raw);
            const cur = data?.current;
            if (!cur || cur.temperature_2m === undefined)
                return false;

            const tempC = Number(cur.temperature_2m);
            const rounded = Math.round(tempC);
            const feels = Math.round(Number(cur.apparent_temperature ?? tempC));
            const code = parseInt(cur.weather_code) || 0;
            const isDay = cur.is_day === 1;
            const wind = Math.round(Number(cur.wind_speed_10m ?? 0));
            const humidity = Math.round(Number(cur.relative_humidity_2m ?? 0));
            const precipProb = Math.round(Number(cur.precipitation_probability ?? 0));

            root.tempNow = tempC;
            root.temp = rounded + "\u00b0C";
            root.condition = Wx.describe(code, isDay);
            root.current = {
                code: code,
                isDay: isDay,
                temperature: rounded + "\u00b0C",
                windDir: root._degToCompass(cur.wind_direction_10m),
                windValue: wind + " km/h",
                humidity: humidity,
                precipProb: precipProb,
                feels: feels
            };

            const hTimes = data?.hourly?.time ?? [];
            const hTemps = data?.hourly?.temperature_2m ?? [];
            const hCodes = data?.hourly?.weather_code ?? [];
            const hDays = data?.hourly?.is_day ?? [];
            const nowMs = Date.now();
            const slots = [];
            for (let i = 0; i < hTimes.length && slots.length < 8; i++) {
                const ts = String(hTimes[i]);
                const dt = new Date(ts);
                if (isNaN(dt.getTime()) || dt.getTime() < nowMs - 3600000)
                    continue;
                const hhmm = ts.indexOf("T") >= 0 ? ts.split("T")[1].slice(0, 5) : Qt.formatTime(dt, "HH:mm");
                slots.push({
                    temp: Math.round(Number(hTemps[i] ?? rounded)),
                    code: parseInt(hCodes[i]) || 0,
                    isDay: hDays[i] !== undefined ? (hDays[i] === 1) : (dt.getHours() >= 6 && dt.getHours() < 19),
                    time: hhmm
                });
            }
            root.hourly = slots;
            root.available = true;
            root.status = "ready";
            root._lastFetchMs = Date.now();
            root._retryCount = 0;
            return true;
        } catch (e) {
            return false;
        }
    }

    function _parseWttr(raw: string): bool {
        try {
            const data = JSON.parse(raw);
            const cur = data?.current_condition?.[0];
            if (!cur) return false;

            const area = data?.nearest_area?.[0];
            const cityName = area?.areaName?.[0]?.value || "";
            const regionName = area?.region?.[0]?.value || "";
            const countryName = area?.country?.[0]?.value || "";
            const parts = [cityName, regionName, countryName].filter(p => p && p.length > 0);
            if (cityName) root.city = cityName;
            if (parts.length > 0) root.location = parts.join(", ");

            const tempC = parseFloat(cur.temp_C) || 0;
            const rounded = Math.round(tempC);
            const code = root._wttrToWmo(cur.weatherCode);
            const hr = new Date().getHours();
            const isDay = hr >= 6 && hr < 20;

            root.tempNow = tempC;
            root.temp = rounded + "\u00b0C";
            root.condition = cur.weatherDesc?.[0]?.value || Wx.describe(code, isDay);
            root.current = {
                code: code,
                isDay: isDay,
                temperature: rounded + "\u00b0C",
                windDir: cur.winddir16Point || "N",
                windValue: (parseInt(cur.windspeedKmph) || 0) + " km/h",
                humidity: parseInt(cur.humidity) || 0,
                precipProb: 0,
                feels: Math.round(parseFloat(cur.FeelsLikeC) || tempC)
            };

            const days = Array.isArray(data?.weather) ? data.weather : [];
            const slots = [];
            for (let d = 0; d < Math.min(2, days.length) && slots.length < 8; d++) {
                const hrs = days[d]?.hourly ?? [];
                for (let j = 0; j < hrs.length && slots.length < 8; j++) {
                    const h = hrs[j];
                    const hNum = Math.floor((parseInt(h.time) || 0) / 100);
                    if (d === 0 && hNum < hr - 1) continue;
                    slots.push({
                        temp: Math.round(parseFloat(h.tempC) || rounded),
                        code: root._wttrToWmo(h.weatherCode),
                        isDay: hNum >= 6 && hNum < 19,
                        time: (hNum < 10 ? "0" : "") + hNum + ":00"
                    });
                }
            }
            root.hourly = slots;
            root.available = true;
            root.status = "ready";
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
        command: ["curl", "-s", "--max-time", "8", "http://ip-api.com/json/?fields=status,lat,lon,city,regionName,country"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root._styleActive) return;
                try {
                    const data = JSON.parse(this.text);
                    if (data && data.status === "success" && data.lat !== undefined && data.lon !== undefined) {
                        root._lat = Number(data.lat);
                        root._lon = Number(data.lon);
                        root._hasCoords = true;
                        root.city = data.city || "";
                        const parts = [data.city, data.regionName, data.country].filter(p => p && p.length > 0);
                        root.location = parts.join(", ");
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
                        root.city = data.city || "";
                        const parts = [data.city, data.region, data.country].filter(p => p && p.length > 0);
                        root.location = parts.join(", ");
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
                if (!root._parseOpenMeteo(this.text)) {
                    root._fetchWttr();
                }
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
