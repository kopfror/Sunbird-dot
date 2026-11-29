pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property bool rtl: false
    readonly property var pickerOptions: ["auto", "en", "ja", "zh", "de", "fr", "es", "ru"]
    readonly property var pickerLabels: ({
        "en": "English",
        "ja": "日本語",
        "zh": "中文",
        "de": "Deutsch",
        "fr": "Français",
        "es": "Español",
        "ru": "Русский"
    })

    function tr(text) {
        return text ?? "";
    }
}
