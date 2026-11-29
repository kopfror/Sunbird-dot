import QtQuick
import QtQuick.Layouts
import qs.theme
import qs.services
import qs.components

// Dashboard "Weather" tab, after Caelestia's: place, big temperature and
// condition, sunrise/sunset, humidity / feels like / wind, and a 7-day row.
ColumnLayout {
    id: root

    spacing: 12
    Component.onCompleted: if (!Weather.available) Weather.reload()

    // ── Header: place + sunrise/sunset ──
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        spacing: 16
        ColumnLayout {
            spacing: 0
            StyledText {
                text: Weather.city || "Weather"
                color: Theme.onSurface
                font.pixelSize: 20
                font.weight: Font.DemiBold
            }
            StyledText {
                text: Weather.region || Qt.formatDate(Time.date, "dddd, d MMMM")
                color: Theme.onSurfaceVariant
                font.pixelSize: 12
            }
        }
        Item { Layout.fillWidth: true }
        Repeater {
            model: [{ icon: "wb_twilight", label: "Sunrise", value: Weather.sunrise },
                    { icon: "bedtime", label: "Sunset", value: Weather.sunset }]
            RowLayout {
                required property var modelData
                spacing: 6
                visible: modelData.value !== ""
                MaterialIcon { icon: modelData.icon; size: 20; color: Theme.tertiary }
                ColumnLayout {
                    spacing: 0
                    StyledText { text: modelData.label; color: Theme.onSurfaceVariant; font.pixelSize: 10 }
                    StyledText { text: modelData.value; color: Theme.onSurface; font.pixelSize: 12; font.weight: Font.Medium }
                }
            }
        }
    }

    // ── Now ──
    Row {
        Layout.alignment: Qt.AlignHCenter
        spacing: 16
        MaterialIcon {
            anchors.verticalCenter: parent.verticalCenter
            icon: Weather.icon
            size: 64
            color: Theme.secondary
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            StyledText {
                text: Weather.tempText
                color: Theme.primary
                font.pixelSize: 44
                font.weight: Font.DemiBold
            }
            StyledText {
                text: Weather.available ? Weather.condition : "No data"
                color: Theme.onSurfaceVariant
                font.pixelSize: 13
            }
        }
    }

    // ── Details ──
    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        Repeater {
            model: [{ icon: "humidity_percentage", label: "Humidity", value: Weather.humidity + "%" },
                    { icon: "device_thermostat", label: "Feels like", value: Math.round(Weather.feelsLike) + "°" },
                    { icon: "air", label: "Wind", value: Math.round(Weather.windKmh) + " km/h" }]
            Rectangle {
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: 52
                radius: 16
                color: Theme.surfaceContainer
                RowLayout {
                    anchors.centerIn: parent
                    spacing: 10
                    MaterialIcon { icon: modelData.icon; size: 22; color: Theme.primary }
                    ColumnLayout {
                        spacing: 0
                        StyledText { text: modelData.label; color: Theme.onSurfaceVariant; font.pixelSize: 11 }
                        StyledText { text: modelData.value; color: Theme.onSurface; font.pixelSize: 14; font.weight: Font.Medium }
                    }
                }
            }
        }
    }

    // ── 7-day forecast ──
    StyledText {
        Layout.leftMargin: 8
        visible: Weather.forecast.length > 0
        text: Weather.forecast.length + "-Day Forecast"
        color: Theme.onSurface
        font.pixelSize: 13
        font.weight: Font.DemiBold
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        visible: Weather.forecast.length > 0
        Repeater {
            model: Weather.forecast
            Rectangle {
                required property var modelData
                required property int index
                Layout.fillWidth: true
                implicitWidth: 70
                implicitHeight: 96
                radius: 16
                color: index === 0 ? Theme.primaryContainer : Theme.surfaceContainer
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 4
                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: modelData.day
                        color: index === 0 ? Theme.onPrimaryContainer : Theme.onSurfaceVariant
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                    MaterialIcon {
                        Layout.alignment: Qt.AlignHCenter
                        icon: Weather.iconFor(modelData.code, true)
                        size: 26
                        color: index === 0 ? Theme.onPrimaryContainer : Theme.secondary
                    }
                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: modelData.max + "° / " + modelData.min + "°"
                        color: index === 0 ? Theme.onPrimaryContainer : Theme.onSurface
                        font.pixelSize: 11
                    }
                }
            }
        }
    }
}
