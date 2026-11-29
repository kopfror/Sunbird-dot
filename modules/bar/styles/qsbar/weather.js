.pragma library

// WMO weather code helpers for qsbar's bar glyph, DashboardPopup Material
// Symbols, and WeatherFX canvas animations.

function nerdFor(code, isDay) {
    var c = Number(code) | 0;
    var day = isDay !== false;
    if (c === 0) return day ? "\ue30d" : "\ue32b"; // sunny / clear night
    if (c === 1 || c === 2) return day ? "\ue302" : "\ue32e"; // partly cloudy
    if (c === 3) return "\ue312"; // overcast / cloudy
    if (c === 45 || c === 48) return day ? "\ue313" : "\ue346"; // fog
    if ((c >= 51 && c <= 57)) return day ? "\ue309" : "\ue326"; // drizzle
    if ((c >= 61 && c <= 67) || (c >= 80 && c <= 82)) return "\ue318"; // rain
    if ((c >= 71 && c <= 77) || c === 85 || c === 86) return "\ue31a"; // snow
    if (c >= 95) return "\ue31d"; // thunderstorm
    return "\ue33d";
}

function glyphFor(code) {
    var c = Number(code) | 0;
    if (c === 0 || c === 1) return "sun";
    if (c === 2 || c === 3) return "cloud";
    if (c === 45 || c === 48) return "fog";
    if ((c >= 51 && c <= 67) || (c >= 80 && c <= 82)) return "rain";
    if ((c >= 71 && c <= 77) || c === 85 || c === 86) return "snow";
    if (c >= 95) return "storm";
    return "cloud";
}

function symbolFor(code, isDay) {
    var c = Number(code) | 0;
    var day = isDay !== false;
    if (c === 0) return day ? "clear_day" : "clear_night";
    if (c === 1 || c === 2) return day ? "partly_cloudy_day" : "partly_cloudy_night";
    if (c === 3) return "cloud";
    if (c === 45 || c === 48) return "foggy";
    if ((c >= 51 && c <= 67) || (c >= 80 && c <= 82)) return "rainy";
    if ((c >= 71 && c <= 77) || c === 85 || c === 86) return "weather_snowy";
    if (c >= 95) return "thunderstorm";
    return "cloud";
}

function describe(code, isDay) {
    var c = Number(code) | 0;
    var day = isDay !== false;
    if (c === 0) return day ? "Clear" : "Clear night";
    if (c === 1) return day ? "Mostly clear" : "Mostly clear";
    if (c === 2) return "Partly cloudy";
    if (c === 3) return "Overcast";
    if (c === 45 || c === 48) return "Fog";
    if (c >= 51 && c <= 55) return "Drizzle";
    if (c === 56 || c === 57) return "Freezing drizzle";
    if (c === 61 || c === 80) return "Light rain";
    if (c === 63 || c === 81) return "Rain";
    if (c === 65 || c === 82) return "Heavy rain";
    if (c === 66 || c === 67) return "Freezing rain";
    if ((c >= 71 && c <= 77) || c === 85 || c === 86) return "Snow";
    if (c === 95) return "Thunderstorm";
    if (c === 96 || c === 99) return "Hailstorm";
    return "Cloudy";
}
