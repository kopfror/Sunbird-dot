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

// The screen Sunbird's "primary only" setting means: the laptop panel (eDP-*)
// when there is one, else the first screen (same rule as modules/bar/Bar.qml).
function primaryName(screens) {
    var list = uniqueByName(screens);
    for (var i = 0; i < list.length; i++)
        if (list[i].name.indexOf("eDP") === 0) return list[i].name;
    return list.length > 0 ? list[0].name : "";
}
