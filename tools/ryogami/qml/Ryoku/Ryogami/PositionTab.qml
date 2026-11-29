import QtQuick
import "Singletons"

FolioTabData {
    tabKey: "position"
    title: I18n.tr("Position")
    note: I18n.tr("Position the picker and its search panel independently.")
    sections: [
        {
            title: I18n.tr("Slices"),
            subtitle: "",
            controls: [
                { id: "components.wallpaperSelector.sliceStageX",
                  key: "components.wallpaperSelector.sliceStageX",
                  kind: "number",
                  label: I18n.tr("Horizontal offset"),
                  help: I18n.tr("Move the picker left or right by a percentage of half the screen width. Positive values move it right."),
                  unit: I18n.tr("%"),
                  perMode: true,
                  search: ["components.wallpaperSelector.sliceStageX", "slices", "horizontal", "offset", "position", "number"] },
                { id: "components.wallpaperSelector.sliceStageY",
                  key: "components.wallpaperSelector.sliceStageY",
                  kind: "number",
                  label: I18n.tr("Vertical offset"),
                  help: I18n.tr("Move the picker up or down by a percentage of half the screen height. Positive values move it down."),
                  unit: I18n.tr("%"),
                  perMode: true,
                  search: ["components.wallpaperSelector.sliceStageY", "slices", "vertical", "offset", "position", "number"] }
            ]
        },
        {
            title: I18n.tr("Search panel"),
            subtitle: "",
            controls: [
                { id: "components.wallpaperSelector.tagCloudOffsetX",
                  key: "components.wallpaperSelector.tagCloudOffsetX",
                  kind: "number",
                  label: I18n.tr("Search panel horizontal offset"),
                  help: I18n.tr("Move the search panel left or right relative to this picker."),
                  unit: I18n.tr("px"),
                  search: ["components.wallpaperSelector.tagCloudOffsetX", "search", "panel", "tag", "cloud", "horizontal", "offset", "number"] },
                { id: "components.wallpaperSelector.tagCloudOffsetY",
                  key: "components.wallpaperSelector.tagCloudOffsetY",
                  kind: "number",
                  label: I18n.tr("Search panel vertical offset"),
                  help: I18n.tr("Move the search panel up or down relative to this picker."),
                  unit: I18n.tr("px"),
                  search: ["components.wallpaperSelector.tagCloudOffsetY", "search", "panel", "tag", "cloud", "vertical", "offset", "number"] }
            ]
        }
    ]
}
