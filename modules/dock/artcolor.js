function vibrance(c) {
    var mx = Math.max(c.r, c.g, c.b);
    var mn = Math.min(c.r, c.g, c.b);
    return (mx > 0 ? (mx - mn) / mx : 0) * mx;
}

function accentOf(colors, fallback) {
    var list = colors || [];
    var best = fallback;
    var score = 0.10;
    for (var i = 0; i < list.length; i++) {
        var v = vibrance(list[i]);
        if (v > score) {
            score = v;
            best = list[i];
        }
    }
    return Qt.hsla(best.hslHue,
                   Math.max(0.5, best.hslSaturation),
                   Math.max(0.52, Math.min(0.68, best.hslLightness)),
                   1);
}

function plateOf(accent, surface) {
    return Qt.rgba(
        surface.r + (accent.r - surface.r) * 0.10,
        surface.g + (accent.g - surface.g) * 0.10,
        surface.b + (accent.b - surface.b) * 0.10,
        0.90);
}
