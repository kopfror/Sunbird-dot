import QtQuick

// Multi-select chips: `chosen` is the list of picked keys.
Chips {
    id: multi
    property var chosen: []
    current: multi.chosen
}
