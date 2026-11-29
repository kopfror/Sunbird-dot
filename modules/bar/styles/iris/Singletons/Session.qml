pragma Singleton
import QtQuick
import qs.config as SunbirdConfig

QtObject {
    id: root
    property string livePoster: ""
    readonly property string wallpaper: SunbirdConfig.Config.wallpaper?.path ?? ""
}
