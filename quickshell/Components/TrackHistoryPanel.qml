import QtQuick
import QtQuick.Layouts
import "../Singletons"

PixelFrame {
    id: root

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        // Favorite Themes Quick Strip
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: "FAV THEMES:"
                font.family: Theme.monoFont
                font.pixelSize: 10
                font.bold: true
                color: Theme.animatedAccent
            }

            Flow {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: Config.favoriteThemes
                    delegate: PixelButton {
                        required property string modelData
                        readonly property var th: Theme.findTheme(modelData)
                        text: th ? th.badge : modelData
                        active: Config.themeId === modelData
                        accentColor: th ? th.accent : Theme.animatedAccent
                        fontSize: 9
                        padH: 6
                        padV: 3
                        onClicked: {
                            Config.themeId = modelData;
                            Config.save();
                        }
                    }
                }
            }
        }

        // Recently Played Header
        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "RECENTLY PLAYED (" + Config.recentTracks.length + ")"
                font.family: Theme.monoFont
                font.pixelSize: 11
                font.bold: true
                color: Theme.textPrimary
            }
            Item { Layout.fillWidth: true }
            PixelButton {
                visible: Config.recentTracks.length > 0
                text: "CLEAR"
                fontSize: 9
                padH: 6
                padV: 2
                onClicked: {
                    Config.recentTracks = [];
                    Config.save();
                }
            }
        }

        // Track list
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                anchors.fill: parent
                clip: true
                spacing: 4
                model: Config.recentTracks
                visible: Config.recentTracks.length > 0

                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    height: 36
                    color: index % 2 === 0 ? Theme.bgPrimary : Qt.rgba(0, 0, 0, 0.25)
                    border.width: 1
                    border.color: Theme.border

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 6
                            Layout.preferredHeight: 6
                            color: index === 0 ? Theme.animatedAccent : Theme.animatedSecondary
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                Layout.fillWidth: true
                                text: modelData.title || "Unknown"
                                font.family: Theme.uiFont
                                font.pixelSize: 12
                                font.bold: true
                                color: Theme.textPrimary
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: modelData.artist || "Unknown Artist"
                                font.family: Theme.monoFont
                                font.pixelSize: 9
                                color: Theme.textMuted
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            text: (modelData.player || "MPRIS") + " " + (modelData.playedAt || "")
                            font.family: Theme.monoFont
                            font.pixelSize: 9
                            color: Theme.animatedAccent
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: Config.recentTracks.length === 0
                text: "[ NO RECENT TRACKS RECORDED ]"
                font.family: Theme.monoFont
                font.pixelSize: 11
                color: Theme.textMuted
            }
        }
    }
}
