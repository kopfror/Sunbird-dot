pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Weather (wttr.in, Open-Meteo fallback; no API key). Shared by the dashboard.
// Same source as the Kairos bar's weather.
Singleton {
    id: root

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

    // Material Symbols name for the current WMO weather code.
    readonly property string icon: {
        const c = root.current?.code ?? 0;
        if (c === 0) return root.isDay ? "clear_day" : "clear_night";
        if (c <= 2) return root.isDay ? "partly_cloudy_day" : "partly_cloudy_night";
        if (c === 3) return "cloud";
        if (c === 45 || c === 48) return "foggy";
        if (c >= 51 && c <= 67) return "rainy";
        if (c >= 71 && c <= 77) return "weather_snowy";
        if (c >= 80 && c <= 82) return "rainy";
        if (c >= 85 && c <= 86) return "weather_snowy";
        if (c >= 95) return "thunderstorm";
        return "cloud";
    }
    readonly property string tempText: root.available ? Math.round(root.tempNow) + "°" : "--°"

    // Details for the dashboard's Weather tab.
    property string region: ""
    property real feelsLike: 0
    property int humidity: 0
    property real windKmh: 0
    property string sunrise: ""
    property string sunset: ""
    // [{ day: "Thu", code: WMO, max, min }] for up to 7 days (Open-Meteo)
    property var forecast: []
    property real lat: 0
    property real lon: 0

    function iconFor(code: int, day: bool): string {
        if (code === 0) return day ? "clear_day" : "clear_night";
        if (code <= 2) return day ? "partly_cloudy_day" : "partly_cloudy_night";
        if (code === 3) return "cloud";
        if (code === 45 || code === 48) return "foggy";
        if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) return "rainy";
        if ((code >= 71 && code <= 77) || code === 85 || code === 86) return "weather_snowy";
        if (code >= 95) return "thunderstorm";
        return "cloud";
    }
    function reload(): void { wttrProc.running = true }

    function setUnit(u: string): void {
        root.unit = (u === "fahrenheit") ? "fahrenheit" : "celsius";
        root.tempNow = (root.unit === "fahrenheit") ? root._tempF : root._tempC;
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

            root._tempC = parseFloat(curr.temp_C) || 0;
            root._tempF = parseFloat(curr.temp_F) || Math.round(root._tempC * 9 / 5 + 32);
            root.tempNow = (root.unit === "fahrenheit") ? root._tempF : root._tempC;

            root.city = areaName;
            root.region = [area?.region?.[0]?.value, area?.country?.[0]?.value].filter(x => x).join(", ");
            root.feelsLike = parseFloat(root.unit === "fahrenheit" ? curr.FeelsLikeF : curr.FeelsLikeC) || 0;
            root.humidity = parseInt(curr.humidity) || 0;
            root.windKmh = parseFloat(curr.windspeedKmph) || 0;
            const astro = data?.weather?.[0]?.astronomy?.[0];
            root.sunrise = astro?.sunrise || "";
            root.sunset = astro?.sunset || "";
            root.lat = parseFloat(area?.latitude) || 0;
            root.lon = parseFloat(area?.longitude) || 0;
            if (root.lat || root.lon) forecastProc.running = true;
            root.location = areaName;
            root.condition = curr.weatherDesc?.[0]?.value || "Clear";

            const code = root._wttrToWmo(curr.weatherCode);
            root.current = { code: code };

            const hr = new Date().getHours();
            root.isDay = (hr >= 6 && hr < 21);
            root.available = true;
            return true;
        } catch (e) {
            return false;
        }
    }

    Process {
        id: wttrProc
        command: ["curl", "-s", "--max-time", "10", "https://wttr.in/?format=j1"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root._parseWttr(this.text)) {
                    // Fallback to open-meteo
                    openMeteoProc.running = true;
                }
            }
        }
    }

    Process {
        id: openMeteoProc
        command: ["curl", "-s", "--max-time", "10", "https://api.open-meteo.com/v1/forecast?latitude=52.52&longitude=13.41&current=temperature_2m,weather_code,is_day"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(this.text);
                    const curr = data?.current;
                    if (curr) {
                        root._tempC = parseFloat(curr.temperature_2m) || 0;
                        root._tempF = Math.round(root._tempC * 9 / 5 + 32);
                        root.tempNow = (root.unit === "fahrenheit") ? root._tempF : root._tempC;
                        root.isDay = curr.is_day === 1;
                        root.current = { code: parseInt(curr.weather_code) || 0 };
                        if (!root.city) root.city = "Local";
                        root.location = root.city;
                        root.available = true;
                    }
                } catch (e) {}
            }
        }
    }

    // 7-day forecast for the place wttr.in found.
    Process {
        id: forecastProc
        command: ["curl", "-s", "--max-time", "10",
            "https://api.open-meteo.com/v1/forecast?latitude=" + root.lat + "&longitude=" + root.lon +
            "&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=7" +
            (root.unit === "fahrenheit" ? "&temperature_unit=fahrenheit" : "")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(this.text).daily;
                    const out = [];
                    for (let i = 0; i < d.time.length; i++) {
                        const date = new Date(d.time[i] + "T12:00:00");
                        out.push({ day: i === 0 ? "Today" : Qt.formatDate(date, "ddd"),
                                   code: d.weather_code[i], max: Math.round(d.temperature_2m_max[i]),
                                   min: Math.round(d.temperature_2m_min[i]) });
                    }
                    root.forecast = out;
                } catch (e) {}
            }
        }
    }

    Timer {
        id: refreshTimer
        interval: 900000 // 15 mins
        repeat: true
        running: true
        onTriggered: wttrProc.running = true
    }

    Component.onCompleted: {
        wttrProc.running = true;
    }
}
