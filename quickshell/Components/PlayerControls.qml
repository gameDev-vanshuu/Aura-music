import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import "../Singletons"

ColumnLayout {
    id: root
    clip: true
    spacing: 8

    // Active MPRIS Player Switcher Bar
    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: "SRC:"
            font.family: Theme.monoFont
            font.pixelSize: 10
            color: Theme.textMuted
        }

        Flow {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: MprisService.playerCount
                delegate: PixelButton {
                    required property int index
                    readonly property var plr: MprisService.players[index]
                    text: plr ? MprisService.detectPlayerBadge(plr.identity || "", plr.desktopEntry || "") : ("P" + index)
                    active: index === MprisService.selectedIndex
                    fontSize: 10
                    padH: 7
                    padV: 3
                    onClicked: MprisService.selectPlayer(index)
                }
            }

            Rectangle {
                visible: MprisService.playerCount === 0
                width: noPlrTxt.implicitWidth + 12
                height: 20
                color: Theme.bgPrimary
                border.width: 1
                border.color: Theme.border
                Text {
                    id: noPlrTxt
                    anchors.centerIn: parent
                    text: "NO MPRIS PLAYER"
                    font.family: Theme.monoFont
                    font.pixelSize: 10
                    color: Theme.textMuted
                }
            }
        }
    }

    // Track Metadata
    ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: 2

        Text {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            wrapMode: Text.NoWrap
            text: MprisService.trackTitle !== "" ? MprisService.trackTitle : "STANDBY // INSERT TAPE"
            font.family: Theme.uiFont
            font.pixelSize: 20
            font.bold: true
            color: Theme.textPrimary
            elide: Text.ElideRight
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                wrapMode: Text.NoWrap
                text: MprisService.trackArtist !== ""
                    ? (MprisService.trackArtist + (MprisService.trackAlbum !== "" ? ("  //  " + MprisService.trackAlbum) : ""))
                    : "Start Spotify, MPV, VLC, Firefox, or Chrome media"
                font.family: Theme.monoFont
                font.pixelSize: 11
                color: Theme.animatedAccent
                elide: Text.ElideRight
            }
        }
    }

    // Progress Bar & Timestamps
    ColumnLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: 3

        PixelSlider {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            value: MprisService.trackLength > 0 ? (MprisService.smoothPosition / MprisService.trackLength) : 0.0
            interactive: MprisService.canSeek && MprisService.trackLength > 0
            segments: 32
            onSeekRequested: ratio => {
                if (MprisService.trackLength > 0) {
                    MprisService.seekTo(ratio * MprisService.trackLength);
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: MprisService.formatTime(MprisService.smoothPosition)
                font.family: Theme.monoFont
                font.pixelSize: 11
                color: Theme.textPrimary
            }
            Item { Layout.fillWidth: true }
            Text {
                text: MprisService.trackLength > 0 ? MprisService.formatTime(MprisService.trackLength) : "--:--"
                font.family: Theme.monoFont
                font.pixelSize: 11
                color: Theme.textMuted
            }
        }
    }

    // Transport Controls + Volume
    Flow {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: 6

        PixelButton {
            text: "SHF"
            active: MprisService.shuffle
            enabled: MprisService.shuffleSupported
            fontSize: 10
            padH: 4
            padV: 5
            onClicked: MprisService.toggleShuffle()
        }

        PixelButton {
            text: "|<<"
            enabled: MprisService.canGoPrevious
            fontSize: 12
            padH: 6
            padV: 6
            onClicked: MprisService.previous()
        }

        PixelButton {
            text: MprisService.isPlaying ? "|| PAUSE" : "> PLAY"
            active: MprisService.isPlaying
            enabled: MprisService.hasPlayer && (MprisService.canTogglePlaying || MprisService.canPlay || MprisService.canPause)
            fontSize: 13
            padH: 8
            padV: 6
            onClicked: MprisService.togglePlaying()
        }

        PixelButton {
            text: ">>|"
            enabled: MprisService.canGoNext
            fontSize: 12
            padH: 6
            padV: 6
            onClicked: MprisService.next()
        }

        PixelButton {
            text: MprisService.loopState === MprisLoopState.Track ? "LP:1"
                : (MprisService.loopState === MprisLoopState.Playlist ? "LP:A" : "LP:-")
            active: MprisService.loopState !== MprisLoopState.None
            enabled: MprisService.loopSupported
            fontSize: 10
            padH: 4
            padV: 5
            onClicked: MprisService.cycleLoop()
        }

        // Volume Control (shown whenever supported by player)
        RowLayout {
            visible: MprisService.volumeSupported
            spacing: 5

            Text {
                text: "VOL"
                font.family: Theme.monoFont
                font.pixelSize: 10
                color: Theme.textMuted
            }

            PixelSlider {
                Layout.preferredWidth: 78
                value: MprisService.volume
                segments: 10
                interactive: true
                fillColor: Theme.animatedSecondary
                onSeekRequested: v => MprisService.setVolume(v)
            }
        }
    }
}
