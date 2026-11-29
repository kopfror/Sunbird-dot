import QtQuick
import qs.theme

Item {
    id: root

    property string name: ""
    property color color: Theme.onSurface

    implicitWidth: 20
    implicitHeight: 20

    readonly property string iconLigature: {
        switch (root.name) {
        case "wifi": return "wifi";
        case "bluetooth": return "bluetooth";
        case "volume_up": return "volume_up";
        case "volume_off": return "volume_off";
        case "mic": return "mic";
        case "mic_off": return "mic_off";
        case "light_mode": return "light_mode";
        // Weather mappings
        case "wx-clear-day": return "wb_sunny";
        case "wx-clear-night": return "bedtime";
        case "wx-partly-cloudy-day": return "partly_cloudy_day";
        case "wx-partly-cloudy-night": return "partly_cloudy_night";
        case "wx-cloudy":
        case "wx-overcast": return "cloud";
        case "wx-mist":
        case "wx-fog": return "foggy";
        case "wx-drizzle":
        case "wx-sleet":
        case "wx-rain-light":
        case "wx-rain":
        case "wx-rain-heavy": return "rainy";
        case "wx-snow-light":
        case "wx-snow":
        case "wx-snow-heavy": return "weather_snowy";
        case "wx-thunderstorm":
        case "wx-hail": return "thunderstorm";
        case "wx-unknown": return "help";
        // Audio node mappings
        case "audio-card":
        case "audio-speakers":
        case "speaker": return "speaker";
        case "audio-headphones": return "headphones";
        case "audio-headset": return "headset";
        case "audio-input-microphone": return "mic";
        default:
            return root.name.replace(/^wx-/, "").replace(/-/g, "_");
        }
    }

    Text {
        anchors.centerIn: parent
        text: root.iconLigature
        color: root.color
        font.family: Tokens.font.family.icon
        font.pixelSize: Math.round(Math.min(root.width, root.height))
        elide: Text.ElideNone
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
}
