import QtQuick
import QtQuick.Layouts
import Quickshell
import "../Singletons"

FloatingWindow {
    id: root

    title: "AURA Mini"
    visible: Config.visible && Config.displayMode === "mini"
    implicitWidth: 440
    implicitHeight: 124
    minimumSize: Qt.size(360, 112)
    maximumSize: Qt.size(680, 160)
    color: "transparent"

    Item {
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Space) {
                MprisService.togglePlaying();
                event.accepted = true;
            } else if (event.key === Qt.Key_N) {
                MprisService.next();
                event.accepted = true;
            } else if (event.key === Qt.Key_P) {
                MprisService.previous();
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
            } else if (event.key === Qt.Key_Escape) {
                Config.displayMode = "full";
                event.accepted = true;
            }
        }

        // Drag anywhere to reposition mini player
        DragHandler {
            target: null
            onActiveChanged: {
                if (active) root.startSystemMove();
            }
        }

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: Theme.animatedBgPrimary }
                GradientStop { position: 1.0; color: Theme.animatedBgSecondary }
            }
            border.width: 2
            border.color: AudioService.beat > 0.4 ? Theme.animatedAccent : Theme.border

            // Corner pixels
            Rectangle { width: 4; height: 4; anchors.top: parent.top; anchors.left: parent.left; color: Theme.animatedAccent }
            Rectangle { width: 4; height: 4; anchors.top: parent.top; anchors.right: parent.right; color: Theme.animatedAccent }
            Rectangle { width: 4; height: 4; anchors.bottom: parent.bottom; anchors.left: parent.left; color: Theme.animatedSecondary }
            Rectangle { width: 4; height: 4; anchors.bottom: parent.bottom; anchors.right: parent.right; color: Theme.animatedSecondary }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 10

                PixelArtDisplay {
                    Layout.preferredWidth: 92
                    Layout.preferredHeight: 92
                    Layout.alignment: Qt.AlignVCenter
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                Layout.fillWidth: true
                                text: MprisService.trackTitle !== "" ? MprisService.trackTitle : "AURA STANDBY"
                                font.family: Theme.uiFont
                                font.pixelSize: 14
                                font.bold: true
                                color: Theme.textPrimary
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: MprisService.trackArtist !== "" ? MprisService.trackArtist : MprisService.playerBadge
                                font.family: Theme.monoFont
                                font.pixelSize: 10
                                color: Theme.animatedAccent
                                elide: Text.ElideRight
                            }
                        }

                        PixelButton {
                            text: "FULL"
                            fontSize: 9
                            padH: 6
                            padV: 3
                            onClicked: Config.displayMode = "full"
                        }

                        PixelButton {
                            text: "X"
                            fontSize: 9
                            padH: 6
                            padV: 3
                            accentColor: Theme.animatedSecondary
                            onClicked: Config.visible = false
                        }
                    }

                    VisualizerCanvas {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        compact: true
                        showHudLabel: false
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        PixelButton {
                            text: "<<"
                            enabled: MprisService.canGoPrevious
                            fontSize: 9
                            padH: 6
                            padV: 2
                            onClicked: MprisService.previous()
                        }
                        PixelButton {
                            text: MprisService.isPlaying ? "||" : ">"
                            active: MprisService.isPlaying
                            enabled: MprisService.hasPlayer
                            fontSize: 9
                            padH: 8
                            padV: 2
                            onClicked: MprisService.togglePlaying()
                        }
                        PixelButton {
                            text: ">>"
                            enabled: MprisService.canGoNext
                            fontSize: 9
                            padH: 6
                            padV: 2
                            onClicked: MprisService.next()
                        }

                        PixelSlider {
                            Layout.fillWidth: true
                            value: MprisService.trackLength > 0 ? (MprisService.smoothPosition / MprisService.trackLength) : 0.0
                            interactive: MprisService.canSeek && MprisService.trackLength > 0
                            segments: 16
                            onSeekRequested: r => {
                                if (MprisService.trackLength > 0) MprisService.seekTo(r * MprisService.trackLength);
                            }
                        }

                        Text {
                            text: MprisService.formatTime(MprisService.smoothPosition)
                            font.family: Theme.monoFont
                            font.pixelSize: 9
                            color: Theme.textMuted
                        }
                    }
                }
            }

            CrtOverlay {
                anchors.fill: parent
            }
        }
    }
}
