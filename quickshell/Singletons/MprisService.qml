pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris

Singleton {
    id: root

    readonly property var players: Mpris.players.values
    readonly property int playerCount: players ? players.length : 0

    property int selectedIndex: 0
    readonly property var activePlayer: {
        if (!players || players.length === 0) return null;
        if (selectedIndex >= 0 && selectedIndex < players.length) {
            return players[selectedIndex];
        }
        return players[0];
    }

    readonly property bool hasPlayer: activePlayer !== null
    readonly property string playerIdentity: activePlayer ? (activePlayer.identity || activePlayer.dbusName || "Player") : "No Player"
    readonly property string playerDesktopEntry: activePlayer ? (activePlayer.desktopEntry || "") : ""
    readonly property string playerBadge: detectPlayerBadge(playerIdentity, playerDesktopEntry)

    readonly property string trackTitle: activePlayer ? (activePlayer.trackTitle || "") : ""
    readonly property string trackArtist: activePlayer ? (activePlayer.trackArtist || "") : ""
    readonly property string trackAlbum: activePlayer ? (activePlayer.trackAlbum || "") : ""
    readonly property string trackArtUrl: activePlayer ? (activePlayer.trackArtUrl || "") : ""
    readonly property string trackUrl: {
        if (!activePlayer || !activePlayer.metadata) return "";
        const u = activePlayer.metadata["xesam:url"];
        return u ? String(u) : "";
    }

    readonly property bool isPlaying: activePlayer ? activePlayer.isPlaying : false
    readonly property int playbackState: activePlayer ? activePlayer.playbackState : MprisPlaybackState.Stopped
    readonly property double trackLength: activePlayer && activePlayer.lengthSupported ? Math.max(0, activePlayer.length) : 0
    readonly property bool positionSupported: activePlayer ? activePlayer.positionSupported : false
    readonly property bool canControl: activePlayer ? activePlayer.canControl : false
    readonly property bool canPlay: activePlayer ? activePlayer.canPlay : false
    readonly property bool canPause: activePlayer ? activePlayer.canPause : false
    readonly property bool canTogglePlaying: activePlayer ? activePlayer.canTogglePlaying : false
    readonly property bool canGoNext: activePlayer ? activePlayer.canGoNext : false
    readonly property bool canGoPrevious: activePlayer ? activePlayer.canGoPrevious : false
    readonly property bool canSeek: activePlayer ? activePlayer.canSeek : false
    readonly property bool volumeSupported: activePlayer ? activePlayer.volumeSupported : false
    readonly property double volume: activePlayer && activePlayer.volumeSupported ? Math.max(0, Math.min(1, activePlayer.volume)) : 1.0
    readonly property bool shuffleSupported: activePlayer ? activePlayer.shuffleSupported : false
    readonly property bool shuffle: activePlayer ? activePlayer.shuffle : false
    readonly property bool loopSupported: activePlayer ? activePlayer.loopSupported : false
    readonly property int loopState: activePlayer ? activePlayer.loopState : MprisLoopState.None

    // Smooth interpolated position in seconds (handles players that only emit Position on seek/track change)
    property double smoothPosition: 0.0
    property double _lastSyncedPos: 0.0
    property double _lastSyncWallMs: 0.0
    property string _lastRecordedTrackKey: ""

    function detectPlayerBadge(identity: string, entry: string): string {
        const s = (identity + " " + entry).toLowerCase();
        if (s.indexOf("spotify") !== -1) return "SPOTIFY";
        if (s.indexOf("firefox") !== -1) return "FIREFOX";
        if (s.indexOf("chromium") !== -1 || s.indexOf("chrome") !== -1 || s.indexOf("brave") !== -1) return "BROWSER";
        if (s.indexOf("vlc") !== -1) return "VLC";
        if (s.indexOf("mpv") !== -1) return "MPV";
        if (s.indexOf("mpd") !== -1 || s.indexOf("rmpc") !== -1) return "MPD";
        if (s.indexOf("cider") !== -1) return "CIDER";
        return (identity || "MPRIS").toUpperCase().slice(0, 10);
    }

    function autoPickPlayer(): void {
        if (!players || players.length === 0) {
            selectedIndex = 0;
            return;
        }
        // Prefer user-selected preferred player if present and playing, or keep current valid selection
        if (selectedIndex >= 0 && selectedIndex < players.length) {
            const cur = players[selectedIndex];
            if (cur && cur.isPlaying) return;
        }
        // Otherwise pick first playing player
        for (let i = 0; i < players.length; i++) {
            if (players[i] && players[i].isPlaying) {
                selectedIndex = i;
                return;
            }
        }
        // Otherwise check Config.preferredPlayer
        if (Config.preferredPlayer !== "") {
            for (let i = 0; i < players.length; i++) {
                if (players[i] && players[i].identity === Config.preferredPlayer) {
                    selectedIndex = i;
                    return;
                }
            }
        }
        if (selectedIndex >= players.length) {
            selectedIndex = 0;
        }
    }

    function selectPlayer(index: int): void {
        if (!players || index < 0 || index >= players.length) return;
        selectedIndex = index;
        if (players[index] && players[index].identity) {
            Config.preferredPlayer = players[index].identity;
            Config.save();
        }
        syncPositionFromPlayer();
    }

    function cyclePlayer(): void {
        if (playerCount <= 1) return;
        selectPlayer((selectedIndex + 1) % playerCount);
    }

    function syncPositionFromPlayer(): void {
        if (!activePlayer || !activePlayer.positionSupported) {
            smoothPosition = 0.0;
            return;
        }
        const p = Math.max(0.0, activePlayer.position);
        _lastSyncedPos = p;
        _lastSyncWallMs = Date.now();
        smoothPosition = trackLength > 0 ? Math.min(trackLength, p) : p;
    }

    function formatTime(seconds: double): string {
        if (!isFinite(seconds) || seconds < 0) return "0:00";
        const total = Math.floor(seconds);
        const mins = Math.floor(total / 60);
        const secs = total % 60;
        return mins + ":" + (secs < 10 ? "0" + secs : secs);
    }

    function togglePlaying(): void {
        if (!activePlayer) return;
        if (activePlayer.canTogglePlaying) {
            activePlayer.togglePlaying();
        } else if (activePlayer.isPlaying && activePlayer.canPause) {
            activePlayer.pause();
        } else if (!activePlayer.isPlaying && activePlayer.canPlay) {
            activePlayer.play();
        }
    }

    function next(): void {
        if (activePlayer && activePlayer.canGoNext) activePlayer.next();
    }

    function previous(): void {
        if (activePlayer && activePlayer.canGoPrevious) activePlayer.previous();
    }

    function seekTo(targetSec: double): void {
        if (!activePlayer || !activePlayer.canSeek || !activePlayer.positionSupported) return;
        const clamped = Math.max(0.0, trackLength > 0 ? Math.min(trackLength, targetSec) : targetSec);
        const delta = clamped - smoothPosition;
        activePlayer.seek(delta);
        _lastSyncedPos = clamped;
        _lastSyncWallMs = Date.now();
        smoothPosition = clamped;
    }

    function seekBy(deltaSec: double): void {
        if (!activePlayer || !activePlayer.canSeek) return;
        activePlayer.seek(deltaSec);
        _lastSyncedPos = Math.max(0.0, smoothPosition + deltaSec);
        _lastSyncWallMs = Date.now();
        smoothPosition = _lastSyncedPos;
    }

    function setVolume(vol: double): void {
        if (!activePlayer || !activePlayer.volumeSupported) return;
        activePlayer.volume = Math.max(0.0, Math.min(1.0, vol));
    }

    function toggleShuffle(): void {
        if (!activePlayer || !activePlayer.shuffleSupported) return;
        activePlayer.shuffle = !activePlayer.shuffle;
    }

    function cycleLoop(): void {
        if (!activePlayer || !activePlayer.loopSupported) return;
        if (activePlayer.loopState === MprisLoopState.None) {
            activePlayer.loopState = MprisLoopState.Playlist;
        } else if (activePlayer.loopState === MprisLoopState.Playlist) {
            activePlayer.loopState = MprisLoopState.Track;
        } else {
            activePlayer.loopState = MprisLoopState.None;
        }
    }

    Connections {
        target: Mpris.players
        function onValuesChanged(): void {
            root.autoPickPlayer();
            root.syncPositionFromPlayer();
        }
    }

    Connections {
        target: root.activePlayer
        function onPositionChanged(): void {
            root.syncPositionFromPlayer();
        }
        function onTrackChanged(): void {
            root.syncPositionFromPlayer();
            root.maybeRecordTrack();
        }
        function onTrackTitleChanged(): void {
            root.maybeRecordTrack();
        }
        function onIsPlayingChanged(): void {
            root.syncPositionFromPlayer();
            if (root.isPlaying) root.maybeRecordTrack();
        }
    }

    function maybeRecordTrack(): void {
        if (!trackTitle) return;
        const key = trackArtist + "::" + trackTitle;
        if (key === _lastRecordedTrackKey) return;
        _lastRecordedTrackKey = key;
        Config.recordRecentTrack({
            title: trackTitle,
            artist: trackArtist,
            album: trackAlbum,
            artUrl: trackArtUrl,
            player: playerBadge
        });
    }

    Timer {
        id: posTick
        interval: 100
        repeat: true
        running: root.hasPlayer && root.isPlaying
        onTriggered: {
            if (!root.activePlayer || !root.activePlayer.positionSupported) return;
            const elapsed = (Date.now() - root._lastSyncWallMs) / 1000.0;
            const rate = root.activePlayer.rate > 0 ? root.activePlayer.rate : 1.0;
            const est = root._lastSyncedPos + elapsed * rate;
            root.smoothPosition = root.trackLength > 0 ? Math.min(root.trackLength, est) : est;
        }
    }

    // Periodic resync for players (e.g. browsers) that may drift or update quietly
    Timer {
        interval: 2000
        repeat: true
        running: root.hasPlayer && root.isPlaying
        onTriggered: {
            if (root.activePlayer && root.activePlayer.positionSupported) {
                const realPos = Math.max(0.0, root.activePlayer.position);
                if (Math.abs(realPos - root.smoothPosition) > 1.2) {
                    root.syncPositionFromPlayer();
                }
            }
        }
    }

    Component.onCompleted: {
        autoPickPlayer();
        syncPositionFromPlayer();
    }
}
