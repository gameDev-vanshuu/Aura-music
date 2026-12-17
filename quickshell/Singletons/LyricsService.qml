pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var lines: []
    property bool synced: false
    property string source: "none"
    property bool loading: false
    property int currentIndex: -1
    property string _lastQueryKey: ""

    function fetchForCurrentTrack(): void {
        const title = MprisService.trackTitle;
        const artist = MprisService.trackArtist;
        const album = MprisService.trackAlbum;
        const trackUrl = MprisService.trackUrl;

        if (!title && !trackUrl) {
            lines = [];
            synced = false;
            source = "none";
            currentIndex = -1;
            _lastQueryKey = "";
            return;
        }

        const key = artist + "::" + title + "::" + trackUrl;
        if (key === _lastQueryKey) return;
        _lastQueryKey = key;

        loading = true;
        lines = [];
        synced = false;
        currentIndex = -1;
        fetchTimer.restart();
    }

    Timer {
        id: fetchTimer
        interval: 150
        repeat: false
        onTriggered: {
            if (lyricsProc.running) {
                lyricsProc.signal(15);
            }
            const cmd = [
                "python3",
                Config.helperScriptPath,
                "lyrics",
                "--title", MprisService.trackTitle,
                "--artist", MprisService.trackArtist,
                "--album", MprisService.trackAlbum,
                "--duration", String(Math.round(MprisService.trackLength)),
                "--track-url", MprisService.trackUrl,
                "--cache-dir", Config.cacheDir
            ];
            if (!Config.onlineLyricsEnabled) {
                cmd.push("--offline");
            }
            lyricsProc.command = cmd;
            lyricsProc.running = true;
        }
    }

    Process {
        id: lyricsProc
        running: false
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                root.loading = false;
                const raw = text.trim();
                if (!raw) return;
                try {
                    const res = JSON.parse(raw);
                    root.lines = Array.isArray(res.lines) ? res.lines : [];
                    root.synced = !!res.synced;
                    root.source = res.source || "none";
                    root.updateCurrentIndex();
                } catch (e) {
                    root.lines = [];
                    root.synced = false;
                    root.source = "none";
                }
            }
        }
        onExited: (code, status) => {
            if (code !== 0) root.loading = false;
        }
    }

    function updateCurrentIndex(): void {
        if (!synced || !lines || lines.length === 0) {
            currentIndex = -1;
            return;
        }
        const pos = MprisService.smoothPosition + 0.15;
        let lo = 0;
        let hi = lines.length - 1;
        let found = -1;
        while (lo <= hi) {
            const mid = (lo + hi) >> 1;
            if (lines[mid].time <= pos) {
                found = mid;
                lo = mid + 1;
            } else {
                hi = mid - 1;
            }
        }
        if (found !== currentIndex) {
            currentIndex = found;
        }
    }

    Connections {
        target: MprisService
        function onTrackTitleChanged(): void { root.fetchForCurrentTrack(); }
        function onTrackArtistChanged(): void { root.fetchForCurrentTrack(); }
        function onTrackUrlChanged(): void { root.fetchForCurrentTrack(); }
        function onSmoothPositionChanged(): void { root.updateCurrentIndex(); }
    }

    Component.onCompleted: fetchForCurrentTrack()
}
