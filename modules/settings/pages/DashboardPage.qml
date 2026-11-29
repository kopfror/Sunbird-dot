import QtQuick 2.15
import QtQuick.Layouts
import qs.config
import "../components"

// Settings > Dashboard: which extra tabs show in the dashboard (Super+D).
ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    Text {
        text: "Dashboard"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    SectionLabel { text: "Tabs" }

    Card {
        Repeater {
            model: [
                { key: "showPerformance", icon: "speed", title: "Performance", desc: "GPU and CPU temperature and usage, memory and storage" },
                { key: "showWeather", icon: "cloud", title: "Weather", desc: "Current weather, sunrise and sunset, and 7-day forecast" }
            ]
            SettingRow {
                required property var modelData
                required property int index
                icon: modelData.icon
                title: modelData.title
                description: modelData.desc
                showDivider: index > 0
                Toggle {
                    checked: Config.dashboard[modelData.key]
                    onToggled: function(c) { if (root.settings) root.settings.change("dashboard." + modelData.key, c); }
                }
            }
        }
    }
}
