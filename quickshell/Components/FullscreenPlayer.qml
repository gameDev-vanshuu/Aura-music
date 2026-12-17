import QtQuick
import QtQuick.Layouts
import Quickshell
import "../Singletons"

FloatingWindow {
    id: root

    title: "AURA Immersive"
    visible: Config.visible && Config.displayMode === "fullscreen"
    fullscreen: true
    property int activeTab: 0 // 0: Lyrics, 1: History, 2: Theme & DSP
    color: "#05040a"

    Item {
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_F) {
                Config.cycleDisplayMode();
                event.accepted = true;
            } else if (event.key === Qt.Key_Escape) {
                Config.displayMode = "full";
                event.accepted = true;
            } else if (event.key === Qt.Key_Space) {
                MprisService.togglePlaying();
                event.accepted = true;
            } else if (event.key === Qt.Key_N) {
                MprisService.next();
                event.accepted = true;
            } else if (event.key === Qt.Key_P) {
                MprisService.previous();
                event.accepted = true;
            } else if (event.key === Qt.Key_Right) {
                MprisService.seekBy(5);
                event.accepted = true;
            } else if (event.key === Qt.Key_Left) {
                MprisService.seekBy(-5);
                event.accepted = true;
            } else if (event.key === Qt.Key_V) {
                Config.cycleVisualizerMode();
                event.accepted = true;
            } else if (event.key === Qt.Key_T) {
                Config.cycleTheme();
                event.accepted = true;
            } else if (event.key === Qt.Key_C) {
                Config.crtEnabled = !Config.crtEnabled;
                Config.save();
                event.accepted = true;
            }
        }

        // Dynamic album-art gradient background
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Theme.animatedBgPrimary }
                GradientStop { position: 0.55; color: Theme.animatedBgSecondary }
                GradientStop { position: 1.0; color: Theme.bgPrimary }
            }
        }

        // Subtle beat-reactive ambient stage glow
        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 0.75
            height: parent.height * 0.55
            color: Theme.animatedAccent
            opacity: 0.03 + AudioService.beat * 0.08 * Config.animationIntensity
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 28
            spacing: 18

            // Top HUD bar
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    text: "AURA // IMMERSIVE STAGE"
                    font.family: Theme.displayFont
                    font.pixelSize: 22
                    color: Theme.animatedAccent
                }

                Rectangle {
                    Layout.preferredWidth: pBadge.implicitWidth + 12
                    Layout.preferredHeight: 22
                    color: Theme.bgPanel
                    border.width: 2
                    border.color: Theme.border
                    Text {
                        id: pBadge
                        anchors.centerIn: parent
                        text: MprisService.playerBadge + " // " + Theme.activeBase.name.toUpperCase()
                        font.family: Theme.monoFont
                        font.pixelSize: 11
                        color: Theme.textPrimary
                    }
                }

                Item { Layout.fillWidth: true }

                PixelButton {
                    text: "VIS: " + Config.visualizerMode.toUpperCase()
                    fontSize: 11
                    onClicked: Config.cycleVisualizerMode()
                }

                PixelButton {
                    text: "THEME"
                    fontSize: 11
                    onClicked: Config.cycleTheme()
                }

                PixelButton {
                    text: "EXIT [ESC]"
                    accentColor: Theme.animatedSecondary
                    fontSize: 11
                    onClicked: Config.displayMode = "full"
                }
            }

            // Full player workspace: artwork and controls beside the feature tabs.
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 20

                PixelFrame {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: root.width * 0.43
                    activeGlow: MprisService.isPlaying

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 12

                        PixelArtDisplay {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.maximumWidth: 390
                            Layout.maximumHeight: 390
                            Layout.alignment: Qt.AlignHCenter
                        }

                        PlayerControls {
                            Layout.fillWidth: true
                            Layout.fillHeight: false
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: root.width * 0.57
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        PixelButton {
                            Layout.fillWidth: true
                            text: "[1] LYRICS"
                            active: root.activeTab === 0
                            fontSize: 12
                            onClicked: root.activeTab = 0
                        }
                        PixelButton {
                            Layout.fillWidth: true
                            text: "[2] HISTORY"
                            active: root.activeTab === 1
                            fontSize: 12
                            onClicked: root.activeTab = 1
                        }
                        PixelButton {
                            Layout.fillWidth: true
                            text: "[3] THEME & DSP"
                            active: root.activeTab === 2
                            fontSize: 12
                            onClicked: root.activeTab = 2
                        }
                    }

                    LyricsPanel {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: root.activeTab === 0
                        centeredMode: true
                    }

                    TrackHistoryPanel {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: root.activeTab === 1
                    }

                    ThemeCustomizerPanel {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: root.activeTab === 2
                    }
                }
            }

            // Full-width Real-Time Visualizer
            PixelFrame {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(170, root.height * 0.24)
                activeGlow: AudioService.beat > 0.35

                VisualizerCanvas {
                    anchors.fill: parent
                }
            }


        }

        CrtOverlay {
            anchors.fill: parent
        }
    }
}
