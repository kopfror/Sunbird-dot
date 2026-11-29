.pragma library

function uniqueByName(screens) {
    var seen = {};
    var res = [];
    if (!screens) return res;
    for (var i = 0; i < screens.length; i++) {
        var s = screens[i];
        if (s && s.name && s.width > 0 && s.height > 0 && !seen[s.name]) {
            seen[s.name] = true;
            res.push(s);
        }
    }
    return res;
}
