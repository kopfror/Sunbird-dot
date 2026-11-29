import QtQuick 2.15
import QtQuick.Layouts
import qs.config
import "../components"
import "bars"

ColumnLayout {
    id: root
    spacing: 16
    Layout.fillWidth: true

    property var settings: null

    readonly property var barStyles: [
        {
            id: "sunbird",
            name: "Sunbird L",
            desc: "Top bar and left rail as one L-shaped surface"
        },
        {
            id: "kairos",
            name: "Kairos",
            desc: "Floating island clock at the top"
        },
        {
            id: "iris",   // Shima: the style folder is styles/iris
            name: "Shima",
            desc: "Single island hanging from the top"
        },
        {
            id: "qsbar",
            name: "QS Bar",
            desc: "Classic full-width top bar"
        },
        {
            id: "python",
            name: "Python",
            desc: "Small pills across the top"
        },
        {
            id: "sumi",
            name: "Sumi",
            desc: "Minimal left rail"
        }
    ]

    // Bars that are ported and reviewed; the others show as "coming soon".
    readonly property var readyStyles: ["sunbird", "kairos", "iris", "qsbar", "python", "sumi"]
    // Follows the real setting (Config.bar.style), so the card shows what is running.
    readonly property int selectedBarIndex: Math.max(0, barStyles.findIndex(b => b.id === (Config.bar.style || "sunbird")))
    readonly property bool isSunbirdL: selectedBarIndex === 0
    readonly property bool isKairos: selectedBarIndex === 1
    readonly property bool isShima: selectedBarIndex === 2
    readonly property bool isQsBar: selectedBarIndex === 3
    readonly property bool isPython: selectedBarIndex === 4
    readonly property bool isSumi: selectedBarIndex === 5
    readonly property bool isIslandBar: selectedBarIndex === 1 || selectedBarIndex === 2

    Text {
        text: "Bars"
        font.family: "Inter"
        font.pixelSize: 16
        font.weight: Font.DemiBold
        color: Palette.text
        Layout.bottomMargin: 4
    }

    // ── Bar Picker Grid ────────────────────────
    SectionLabel {
        text: "Bar"
    }

    Card {
        Item {
            Layout.fillWidth: true
            implicitHeight: barGrid.implicitHeight + 32

            GridLayout {
                id: barGrid
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 16
                columns: 3
                rowSpacing: 12
                columnSpacing: 12

                Repeater {
                    model: root.barStyles

                    Rectangle {
                        id: barCard
                        required property var modelData
                        required property int index

                        readonly property bool isSelected: root.selectedBarIndex === index
                        readonly property bool ready: root.readyStyles.indexOf(modelData.id) !== -1
                        opacity: ready ? 1 : 0.45

                        Layout.fillWidth: true
                        implicitHeight: 148
                        radius: 12
                        color: isSelected ? Palette.cardHover : (cardMouse.containsMouse ? Palette.cardSelected : Palette.surfaceLow)
                        border.width: isSelected ? 2 : 1
                        border.color: isSelected ? Palette.accent : (cardMouse.containsMouse ? Palette.dim : Palette.border)

                        Behavior on color { ColorAnimation { duration: 150 } }
                        Behavior on border.color { ColorAnimation { duration: 150 } }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 8

                            // Mini screen outline
                            Rectangle {
                                id: miniScreen
                                width: 104
                                height: 58
                                radius: 6
                                color: "#080808"
                                border.width: 1
                                border.color: barCard.isSelected ? "#444444" : "#222222"
                                clip: true
                                Layout.alignment: Qt.AlignHCenter

                                Behavior on border.color { ColorAnimation { duration: 150 } }

                                // 1. Sunbird L: top bar + left rail (one L)
                                Item {
                                    anchors.fill: parent
                                    visible: barCard.index === 0

                                    Rectangle { x: 0; y: 0; width: parent.width; height: 4; color: barCard.isSelected ? "#ffffff" : "#888888" }
                                    Rectangle { x: 0; y: 0; width: 4; height: parent.height; color: barCard.isSelected ? "#ffffff" : "#888888" }
                                    Rectangle {
                                        x: 10; y: 10
                                        width: parent.width - 10 - 6
                                        height: parent.height - 10 - 6
                                        radius: 3
                                        color: "#141414"
                                        border.width: 1
                                        border.color: "#242424"
                                    }
                                }

                                // 2. Kairos: floating island clock
                                Item {
                                    anchors.fill: parent
                                    visible: barCard.index === 1

                                    Rectangle { y: 3; width: 30; height: 5; radius: 2.5; anchors.horizontalCenter: parent.horizontalCenter; color: barCard.isSelected ? "#ffffff" : "#888888" }
                                    Rectangle {
                                        x: 6; y: 12
                                        width: parent.width - 6 - 6
                                        height: parent.height - 12 - 6
                                        radius: 3
                                        color: "#141414"
                                        border.width: 1
                                        border.color: "#242424"
                                    }
                                }

                                // 3. Shima: one island hanging from the top edge
                                Item {
                                    anchors.fill: parent
                                    visible: barCard.index === 2

                                    Rectangle { y: -4; width: 36; height: 10; radius: 5; anchors.horizontalCenter: parent.horizontalCenter; color: barCard.isSelected ? "#ffffff" : "#888888" }
                                    Rectangle {
                                        x: 6; y: 12
                                        width: parent.width - 6 - 6
                                        height: parent.height - 12 - 6
                                        radius: 3
                                        color: "#141414"
                                        border.width: 1
                                        border.color: "#242424"
                                    }
                                }

                                // 4. QS Bar: full-width top bar
                                Item {
                                    anchors.fill: parent
                                    visible: barCard.index === 3

                                    Rectangle { x: 0; y: 0; width: parent.width; height: 4; color: barCard.isSelected ? "#ffffff" : "#888888" }
                                    Rectangle {
                                        x: 6; y: 10
                                        width: parent.width - 6 - 6
                                        height: parent.height - 10 - 6
                                        radius: 3
                                        color: "#141414"
                                        border.width: 1
                                        border.color: "#242424"
                                    }
                                }

                                // 5. Python: a row of small dots across the top
                                Item {
                                    anchors.fill: parent
                                    visible: barCard.index === 4

                                    Row {
                                        y: 3
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        spacing: 4
                                        Repeater {
                                            model: 9
                                            Rectangle { width: 5; height: 5; radius: 2.5; color: barCard.isSelected ? "#ffffff" : "#888888" }
                                        }
                                    }
                                    Rectangle {
                                        x: 6; y: 12
                                        width: parent.width - 6 - 6
                                        height: parent.height - 12 - 6
                                        radius: 3
                                        color: "#141414"
                                        border.width: 1
                                        border.color: "#242424"
                                    }
                                }

                                // 6. Sumi: a thin rail down the left edge
                                Item {
                                    anchors.fill: parent
                                    visible: barCard.index === 5

                                    Rectangle { x: 0; y: 0; width: 4; height: parent.height; color: barCard.isSelected ? "#ffffff" : "#888888" }
                                    Rectangle {
                                        x: 10; y: 6
                                        width: parent.width - 10 - 6
                                        height: parent.height - 6 - 6
                                        radius: 3
                                        color: "#141414"
                                        border.width: 1
                                        border.color: "#242424"
                                    }
                                }

                            }

                            // Bar Name
                            Text {
                                text: barCard.modelData.name
                                font.family: "Inter"
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                color: barCard.isSelected ? "#ffffff" : "#f5f5f5"
                                Layout.alignment: Qt.AlignHCenter
                            }

                            // Bar Description
                            Text {
                                text: barCard.ready ? barCard.modelData.desc : "Coming soon"
                                font.family: "Inter"
                                font.pixelSize: 11
                                color: barCard.isSelected ? "#cccccc" : "#888888"
                                wrapMode: Text.Wrap
                                horizontalAlignment: Text.AlignHCenter
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignHCenter
                            }
                        }

                        MouseArea {
                            id: cardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: barCard.ready ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                if (barCard.ready)
                                    root.settings.change("bar.style", barCard.modelData.id);
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Top Bar Style ──────────────────────────
    SectionLabel {
        text: "Monitors"
        Layout.topMargin: 4
    }

    Card {
        SettingRow {
            icon: "desktop_windows"
            title: "Show on monitors"
            description: "Display bar on all connected outputs or primary only"
            showDivider: true
            Segmented {
                options: ["All monitors", "Primary only"]
                currentIndex: Config.bar.monitors === "primary" ? 1 : 0
                onSelected: function(i, opt) { root.settings.change("bar.monitors", i === 1 ? "primary" : "all"); }
            }
        }
    }

    // ── Per-style Settings ─────────────────────
    SunbirdSection {
        settings: root.settings
        visible: root.isSunbirdL
    }

    KairosSection {
        visible: root.isKairos
    }

    QsbarSection {
        visible: root.isQsBar
    }

    SectionLabel {
        text: root.barStyles[root.selectedBarIndex].name
        Layout.topMargin: 4
        visible: root.isShima || root.isPython || root.isSumi
    }

    Card {
        visible: root.isShima || root.isPython || root.isSumi

        SettingRow {
            icon: "tune"
            title: "No extra options"
            description: "This bar style has no extra configurable options"
        }
    }
}
