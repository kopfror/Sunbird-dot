import QtQuick 2.15
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.config
import qs.services
import "../components"

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    // System time zone / sync / language (scripts/system-settings.py; the
    // system asks for the password itself). These apply at once, not via Save.
    readonly property string sysScript: Quickshell.env("HOME") + "/.config/quickshell/sunbird/scripts/system-settings.py"
    property var sys: ({ ntp: true, timezone: "", timezones: [], locales: [], lang: "", region: "" })
    property string sysMessage: ""
    function sysSet(what, value) {
        sysSetter.command = ["python3", sysScript, "set", what, value];
        sysSetter.running = true;
    }
    Process {
        id: sysReader
        running: true
        command: ["python3", root.sysScript, "get"]
        stdout: StdioCollector { onStreamFinished: { try { root.sys = JSON.parse(text); } catch (e) {} } }
    }
    Process {
        id: sysSetter
        stdout: StdioCollector {
            onStreamFinished: {
                const out = text.trim();
                root.sysMessage = out === "ok" ? "" : out.replace(/^error: /, "");
                sysReader.running = true;
            }
        }
    }
    function localeName(l) {
        const names = { "en_US.UTF-8": "English (United States)", "en_GB.UTF-8": "English (United Kingdom)",
                        "ar_SA.UTF-8": "Arabic (Saudi Arabia)", "ar_PS.UTF-8": "Arabic (Palestine)",
                        "ar_JO.UTF-8": "Arabic (Jordan)", "de_DE.UTF-8": "German", "fr_FR.UTF-8": "French",
                        "C.UTF-8": "Plain (C)" };
        return names[l] || l;
    }

    Text {
        text: "Date, time & language"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── Current Time Preview ───────────────────
    Card {
        Item {
            Layout.fillWidth: true
            implicitHeight: 70

            RowLayout {
                anchors.centerIn: parent
                spacing: 16

                Text {
                    text: Time.timeString
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 28
                    font.weight: Font.DemiBold
                    color: Palette.text
                }

                Rectangle {
                    width: 1
                    height: 28
                    color: Palette.border
                }

                Text {
                    text: Time.longDateString
                    font.family: "Inter"
                    font.pixelSize: 14
                    color: Palette.muted
                }
            }
        }
    }

    // ── Time & Date ────────────────────────────
    SectionLabel {
        text: "Date & time"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "sync"
            title: "Automatic date & time"
            description: "Sync clock automatically over the network"
            Toggle {
                checked: root.sys.ntp
                onToggled: function(c) { root.sysSet("ntp", c ? "on" : "off"); }
            }
        }

        SettingRow {
            icon: "public"
            title: "Time zone"
            description: "Local time zone region"
            showDivider: true
            Dropdown {
                options: root.sys.timezones.length ? root.sys.timezones : [root.sys.timezone || "—"]
                currentIndex: Math.max(0, options.indexOf(root.sys.timezone))
                onSelected: function(i, opt) { if (opt !== root.sys.timezone) root.sysSet("timezone", opt); }
            }
        }

        SettingRow {
            icon: "schedule"
            title: "24-hour time"
            description: "Use 24-hour format (e.g., 20:30)"
            showDivider: true
            Toggle {
                checked: Config.general.clock24h
                onClicked: root.settings.change("general.clock24h", !Config.general.clock24h)
            }
        }

        SettingRow {
            icon: "timer"
            title: "Show seconds"
            description: "Show seconds in clock displays"
            showDivider: true
            Toggle {
                checked: Config.general.clockSeconds
                onClicked: root.settings.change("general.clockSeconds", !Config.general.clockSeconds)
            }
        }
    }

    // ── Regional Formats ───────────────────────
    SectionLabel {
        text: "Language & region"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "translate"
            title: "Interface language"
            description: "Default language for apps and system messages"
            showDivider: true
            Dropdown {
                options: root.sys.locales.map(l => root.localeName(l))
                currentIndex: Math.max(0, root.sys.locales.indexOf(root.sys.lang))
                onSelected: function(i, opt) { const l = root.sys.locales[i]; if (l && l !== root.sys.lang) root.sysSet("lang", l); }
            }
        }

        SettingRow {
            icon: "flag"
            title: "Region format"
            description: "Format for dates, numbers, currency, and units"
            showDivider: true
            Dropdown {
                options: root.sys.locales.map(l => root.localeName(l))
                currentIndex: Math.max(0, root.sys.locales.indexOf(root.sys.region))
                onSelected: function(i, opt) { const l = root.sys.locales[i]; if (l && l !== root.sys.region) root.sysSet("region", l); }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: (root.sysMessage !== "" ? "⚠ " + root.sysMessage + "\n" : "")
              + "Languages listed are the ones installed. Language changes apply at the next login. "
              + "To add one (e.g. Arabic), enable it in /etc/locale.gen and run sudo locale-gen."
        font.family: "Inter"
        font.pixelSize: 11
        color: Palette.muted
    }
}
