import QtQuick
import QtQuick.Layouts
import "../Singletons"

PixelFrame {
    id: root

    property bool manualScrolling: false
    property bool centeredMode: false

    Timer {
        id: resyncTimeout
        interval: 6000
        repeat: false
        onTriggered: {
            root.manualScrolling = false;
            scrollToCurrent();
        }
    }

    function scrollToCurrent(): void {
        if (manualScrolling || LyricsService.currentIndex < 0) return;
        lyricList.positionViewAtIndex(LyricsService.currentIndex, ListView.Center);
    }

    Connections {
        target: LyricsService
        function onCurrentIndexChanged(): void { root.scrollToCurrent(); }
        function onLinesChanged(): void {
            root.manualScrolling = false;
            Qt.callLater(root.scrollToCurrent);
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 6

        // Header bar
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: "SYNC LYRICS"
                font.family: Theme.monoFont
                font.pixelSize: 11
                font.bold: true
                color: Theme.animatedAccent
            }

            Rectangle {
                Layout.preferredWidth: srcTxt.implicitWidth + 10
                Layout.preferredHeight: 16
                color: Theme.bgPrimary
                border.width: 1
                border.color: Theme.border
                Text {
                    id: srcTxt
                    anchors.centerIn: parent
                    text: LyricsService.loading ? "SCANNING..."
                        : (LyricsService.synced ? ("LRC:" + LyricsService.source.toUpperCase())
                        : (LyricsService.lines.length > 0 ? "PLAIN" : "NONE"))
                    font.family: Theme.monoFont
                    font.pixelSize: 9
                    color: LyricsService.synced ? Theme.tertiary : Theme.textMuted
                }
            }

            Item { Layout.fillWidth: true }

            PixelButton {
                visible: root.manualScrolling && LyricsService.synced
                text: "RESYNC"
                active: true
                fontSize: 9
                padH: 6
                padV: 2
                onClicked: {
                    root.manualScrolling = false;
                    root.scrollToCurrent();
                }
            }
        }

        // Lyrics list or graceful fallback
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: lyricList
                anchors.fill: parent
                clip: true
                spacing: 6
                model: LyricsService.lines
                visible: LyricsService.lines.length > 0

                onMovementStarted: {
                    root.manualScrolling = true;
                    resyncTimeout.restart();
                }

                WheelHandler {
                    onWheel: {
                        root.manualScrolling = true;
                        resyncTimeout.restart();
                    }
                }

                delegate: Item {
                    id: lineItem
                    required property int index
                    required property var modelData

                    readonly property bool isCurrent: LyricsService.synced && index === LyricsService.currentIndex
                    readonly property bool isPast: LyricsService.synced && LyricsService.currentIndex >= 0 && index < LyricsService.currentIndex
                    readonly property bool isNear: LyricsService.synced && Math.abs(index - LyricsService.currentIndex) <= 1

                    width: lyricList.width
                    height: lineText.implicitHeight + 10

                    Rectangle {
                        anchors.fill: parent
                        color: lineItem.isCurrent
                            ? Qt.rgba(Theme.animatedAccent.r, Theme.animatedAccent.g, Theme.animatedAccent.b, 0.14)
                            : (lineMa.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent")
                        border.width: lineItem.isCurrent ? 1 : 0
                        border.color: Theme.animatedAccent
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        spacing: 6

                        Text {
                            visible: LyricsService.synced
                            text: lineItem.isCurrent ? ">" : MprisService.formatTime(lineItem.modelData.time)
                            font.family: Theme.monoFont
                            font.pixelSize: 10
                            color: lineItem.isCurrent ? Theme.animatedAccent : Theme.textMuted
                            opacity: lineItem.isCurrent ? 1.0 : 0.45
                        }

                        Text {
                            id: lineText
                            Layout.fillWidth: true
                            horizontalAlignment: root.centeredMode ? Text.AlignHCenter : Text.AlignLeft
                            wrapMode: Text.WordWrap
                            text: lineItem.modelData.text || ""
                            font.family: Theme.uiFont
                            font.pixelSize: lineItem.isCurrent ? 16 : (lineItem.isNear ? 14 : 13)
                            font.bold: lineItem.isCurrent
                            color: lineItem.isCurrent
                                ? Theme.textPrimary
                                : (lineItem.isPast ? Theme.textMuted : Theme.textPrimary)
                            opacity: lineItem.isCurrent ? 1.0 : (lineItem.isNear ? 0.72 : (lineItem.isPast ? 0.38 : 0.55))

                            Behavior on opacity { NumberAnimation { duration: 180 } }
                        }
                    }

                    MouseArea {
                        id: lineMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: (LyricsService.synced && MprisService.canSeek) ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (LyricsService.synced && lineItem.modelData.time >= 0 && MprisService.canSeek) {
                                root.manualScrolling = false;
                                MprisService.seekTo(lineItem.modelData.time);
                            }
                        }
                    }
                }
            }

            // Clean Fallback when lyrics are unavailable
            Column {
                anchors.centerIn: parent
                spacing: 6
                visible: LyricsService.lines.length === 0

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: LyricsService.loading ? "[ SCANNING SIGNAL... ]" : "[ NO LYRICS FOUND ]"
                    font.family: Theme.monoFont
                    font.pixelSize: 12
                    color: Theme.animatedAccent
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(260, root.width - 32)
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                    text: MprisService.hasPlayer
                        ? "Place a matching .lrc file next to the track or enable online LRCLIB lookup in Settings."
                        : "Play a track to display synchronized LRC lyrics."
                    font.family: Theme.monoFont
                    font.pixelSize: 10
                    color: Theme.textMuted
                }
            }
        }
    }
}
