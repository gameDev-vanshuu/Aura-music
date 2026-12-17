import QtQuick
import QtQuick.Layouts
import Quickshell
import "../Singletons"
import "../Components"

FloatingWindow {
    id: root

    title: "AURA // Pixel Audio Deck"
    visible: Config.visible && Config.displayMode === "full"
    implicitWidth: 800
    implicitHeight: 480
    minimumSize: Qt.size(560, 440)
    maximumSize: Qt.size(800, 480)
    color: "transparent"

    // 0: Lyrics, 1: History, 2: Theme & DSP
    property int activeTab: 0
    readonly property bool wideLayout: width >= 760

    Item {
        id: keyScope
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Space) {
                MprisService.togglePlaying();
                event.accepted = true;
            } else if (event.key === Qt.Key_N || (event.key === Qt.Key_Right && (event.modifiers & Qt.ShiftModifier))) {
                MprisService.next();
                event.accepted = true;
            } else if (event.key === Qt.Key_P || event.key === Qt.Key_B || (event.key === Qt.Key_Left && (event.modifiers & Qt.ShiftModifier))) {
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
            } else if (event.key === Qt.Key_F) {
                Config.cycleDisplayMode();
                event.accepted = true;
            } else if (event.key === Qt.Key_C) {
                Config.crtEnabled = !Config.crtEnabled;
                Config.save();
                event.accepted = true;
            } else if (event.key === Qt.Key_1) {
                root.activeTab = 0;
                event.accepted = true;
            } else if (event.key === Qt.Key_2) {
                root.activeTab = 1;
                event.accepted = true;
            } else if (event.key === Qt.Key_3) {
                root.activeTab = 2;
                event.accepted = true;
            } else if (event.key === Qt.Key_Escape) {
                Config.visible = false;
                event.accepted = true;
            }
        }

        // Main Retro Hardware Shell Frame
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Theme.animatedBgPrimary }
                GradientStop { position: 0.6; color: Theme.animatedBgSecondary }
                GradientStop { position: 1.0; color: Theme.bgPrimary }
            }
            border.width: 2
            border.color: AudioService.beat > 0.45 ? Theme.animatedAccent : Theme.border

            // Corner pixel rivets
            Rectangle { width: 6; height: 6; anchors.top: parent.top; anchors.left: parent.left; color: Theme.animatedAccent }
            Rectangle { width: 6; height: 6; anchors.top: parent.top; anchors.right: parent.right; color: Theme.animatedAccent }
            Rectangle { width: 6; height: 6; anchors.bottom: parent.bottom; anchors.left: parent.left; color: Theme.animatedSecondary }
            Rectangle { width: 6; height: 6; anchors.bottom: parent.bottom; anchors.right: parent.right; color: Theme.animatedSecondary }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                // Top Hardware Titlebar (Drag to move)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    color: Theme.bgPanel
                    border.width: 2
                    border.color: Theme.border

                    DragHandler {
                        target: null
                        onActiveChanged: {
                            if (active) root.startSystemMove();
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 8

                        // Status LED cluster
                        Row {
                            spacing: 4
                            Rectangle {
                                width: 8; height: 8
                                color: MprisService.isPlaying ? Theme.animatedAccent : Theme.border
                            }
                            Rectangle {
                                width: 8; height: 8
                                color: AudioService.connected ? Theme.tertiary : Theme.animatedSecondary
                            }
                        }

                        Text {
                            text: "AURA"
                            font.family: Theme.displayFont
                            font.pixelSize: 20
                            color: Theme.animatedAccent
                        }

                        Text {
                            visible: root.wideLayout
                            text: "// " + Theme.activeBase.name.toUpperCase()
                            font.family: Theme.monoFont
                            font.pixelSize: 11
                            color: Theme.textMuted
                        }

                        Item { Layout.fillWidth: true }

                        // Quick visualizer switcher
                        PixelButton {
                            text: "VIS:" + Config.visualizerMode.toUpperCase()
                            fontSize: 10
                            padH: 8
                            padV: 4
                            onClicked: Config.cycleVisualizerMode()
                        }

                        // Quick theme switcher
                        PixelButton {
                            text: "THM:" + Theme.activeBase.badge
                            fontSize: 10
                            padH: 8
                            padV: 4
                            accentColor: Theme.animatedSecondary
                            onClicked: Config.cycleTheme()
                        }

                        PixelButton {
                            text: "MINI"
                            fontSize: 10
                            padH: 8
                            padV: 4
                            onClicked: Config.displayMode = "mini"
                        }

                        PixelButton {
                            text: "FULL"
                            fontSize: 10
                            padH: 8
                            padV: 4
                            onClicked: Config.displayMode = "full"
                        }

                        PixelButton {
                            text: "X"
                            fontSize: 10
                            padH: 8
                            padV: 4
                            accentColor: Theme.animatedSecondary
                            onClicked: Config.visible = false
                        }
                    }
                }

                // Responsive Main Workspace
                GridLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.fillHeight: true
                    columns: root.wideLayout ? 2 : 1
                    columnSpacing: 10
                    rowSpacing: 10

                    // LEFT COLUMN: Artwork + Player Controls + Real-Time Visualizer
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: root.wideLayout ? (root.width - 34) * 0.52 : root.width
                        spacing: 10

                        // Top Card: Pixel Art + Player Metadata & Controls
                        PixelFrame {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.preferredHeight: root.wideLayout ? 226 : 210
                            activeGlow: MprisService.isPlaying

                            RowLayout {
                                anchors.fill: parent
                                spacing: 14

                                PixelArtDisplay {
                                    Layout.preferredWidth: root.wideLayout ? 186 : 144
                                    Layout.preferredHeight: root.wideLayout ? 186 : 144
                                    Layout.alignment: Qt.AlignVCenter
                                }

                                PlayerControls {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    Layout.fillHeight: true
                                }
                            }
                        }

                        // Bottom Card: Real-Time PipeWire Audio Visualizer
                        PixelFrame {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            activeGlow: AudioService.beat > 0.35

                            VisualizerCanvas {
                                anchors.fill: parent
                            }
                        }
                    }

                    // RIGHT COLUMN: Tabbed Lyrics / History / Theme & DSP Engine
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: root.wideLayout ? (root.width - 34) * 0.48 : root.width
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            PixelButton {
                                Layout.fillWidth: true
                                text: "[1] LYRICS"
                                active: root.activeTab === 0
                                fontSize: 10
                                padV: 5
                                onClicked: root.activeTab = 0
                            }
                            PixelButton {
                                Layout.fillWidth: true
                                text: "[2] HISTORY"
                                active: root.activeTab === 1
                                fontSize: 10
                                padV: 5
                                onClicked: root.activeTab = 1
                            }
                            PixelButton {
                                Layout.fillWidth: true
                                text: "[3] THEME & DSP"
                                active: root.activeTab === 2
                                fontSize: 10
                                padV: 5
                                onClicked: root.activeTab = 2
                            }
                        }

                        LyricsPanel {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            visible: root.activeTab === 0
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

                // Bottom Shortcut / Telemetry Footer
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Text {
                        text: "[SPACE] PLAY  [N/P] TRACK  [V] VIS  [T] THEME  [F] CYCLE MODE  [C] CRT"
                        font.family: Theme.monoFont
                        font.pixelSize: 9
                        color: Theme.textMuted
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Text {
                        text: "RMS:" + Math.round(AudioService.rms * 100) + "%  BASS:" + Math.round(AudioService.bass * 100) + "%"
                        font.family: Theme.monoFont
                        font.pixelSize: 9
                        color: Theme.animatedAccent
                    }
                }
            }

            CrtOverlay {
                anchors.fill: parent
            }
        }
    }
}
