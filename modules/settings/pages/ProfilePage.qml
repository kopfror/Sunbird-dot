import QtQuick 2.15
import QtQuick.Layouts
import "../components"

ColumnLayout {
    id: pageRoot
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    readonly property string valUser: (settings && settings.profileUser) ? settings.profileUser : (typeof root !== "undefined" && root.profileUser ? root.profileUser : "—")
    readonly property string valDistro: (settings && settings.profileDistro) ? settings.profileDistro : (typeof root !== "undefined" && root.profileDistro ? root.profileDistro : "—")
    readonly property string valDistroVersion: (settings && settings.profileDistroVersion) ? settings.profileDistroVersion : (typeof root !== "undefined" && root.profileDistroVersion ? root.profileDistroVersion : "—")
    readonly property string valKernel: (settings && settings.profileKernel) ? settings.profileKernel : (typeof root !== "undefined" && root.profileKernel ? root.profileKernel : "—")
    readonly property string valHostname: (settings && settings.profileHostname) ? settings.profileHostname : (typeof root !== "undefined" && root.profileHostname ? root.profileHostname : "—")

    Text {
        text: "Profile"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    SectionLabel {
        text: "System profile"
    }

    Card {
        SettingRow {
            icon: "person"
            title: "User"
            description: "Active system user account"
            Text {
                text: pageRoot.valUser
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
                color: Palette.text
            }
        }

        SettingRow {
            icon: "computer"
            title: "Distribution"
            description: "Operating system distribution name"
            showDivider: true
            Text {
                text: pageRoot.valDistro
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
                color: Palette.text
            }
        }

        SettingRow {
            icon: "tag"
            title: "Distribution version"
            description: "Release version or build identifier"
            showDivider: true
            Text {
                text: pageRoot.valDistroVersion
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
                color: Palette.text
            }
        }

        SettingRow {
            icon: "terminal"
            title: "Kernel"
            description: "Running Linux kernel release"
            showDivider: true
            Text {
                text: pageRoot.valKernel
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
                color: Palette.text
            }
        }

        SettingRow {
            icon: "dns"
            title: "Hostname"
            description: "System network hostname"
            showDivider: true
            Text {
                text: pageRoot.valHostname
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
                color: Palette.text
            }
        }
    }
}
