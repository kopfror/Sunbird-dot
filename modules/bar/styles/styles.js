.pragma library

// Registry of available bar styles.
// Each entry must provide:
//   - id: unique string identifier matching the folder name under styles/<id>/
//   - name: human-readable name for UI / settings
//   - description: short summary of the bar style
var styles = [
    {
        id: "sunbird",
        name: "Sunbird",
        description: "L-shaped bar: top bar + left rail in one continuous surface."
    },
    { id: "kairos",  name: "Kairos",  description: "Floating island clock at the top." },
    { id: "qsbar",   name: "QS Bar",  description: "Full-width top bar." },
    { id: "python",  name: "Python",  description: "Serpantinum-based bar style with morphing stages." },
    { id: "iris",    name: "Shima",   description: "Top bar with islands." },
    { id: "sumi",    name: "Sumi",    description: "Left rail: paper, ink, and a vertical working edge." }
];

function getStyles() {
    return styles;
}

function getStyle(id) {
    for (var i = 0; i < styles.length; i++) {
        if (styles[i].id === id) {
            return styles[i];
        }
    }
    return null;
}

function hasStyle(id) {
    return getStyle(id) !== null;
}
