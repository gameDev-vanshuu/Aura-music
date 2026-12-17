pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string originalArtUrl: ""
    property string pixelatedArtUrl: ""
    property bool hasArtwork: pixelatedArtUrl !== ""
    property bool hasPalette: false

    property color adaptiveBg: "#090a14"
    property color adaptiveAccent: "#00f0ff"
    property color adaptiveSecondary: "#ff2a85"
    property var palette: []
    property int artRevision: 0

    property string _pendingUrl: ""
    property int _pendingDensity: 32

    function refreshArtwork(): void {
        const url = MprisService.trackArtUrl;
        const density = Config.pixelDensity;
        if (!url) {
            originalArtUrl = "";
            pixelatedArtUrl = "";
            hasPalette = false;
            palette = [];
            artRevision++;
            return;
        }
        _pendingUrl = url;
        _pendingDensity = density;
        fetchDebounce.restart();
    }

    Timer {
        id: fetchDebounce
        interval: 80
        repeat: false
        onTriggered: {
            if (artProc.running) {
                artProc.signal(15);
            }
            artProc.command = [
                "python3",
                Config.helperScriptPath,
                "artwork",
                "--url", root._pendingUrl,
                "--pixel-size", String(root._pendingDensity),
                "--cache-dir", Config.cacheDir
            ];
            artProc.running = true;
        }
    }

    // Built-in Quickshell ColorQuantizer acts as instant local supplement when original image loads
    ColorQuantizer {
        id: localQuantizer
        source: root.originalArtUrl
        depth: 3
        rescaleSize: 48
        onColorsChanged: {
            if (!root.hasPalette && colors && colors.length >= 2) {
                root.adaptiveAccent = colors[0];
                root.adaptiveSecondary = colors[1];
                root.hasPalette = true;
            }
        }
    }

    Process {
        id: artProc
        running: false
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                const raw = text.trim();
                if (!raw) return;
                try {
                    const res = JSON.parse(raw);
                    if (res.ok) {
                        root.originalArtUrl = res.original ? ("file://" + res.original) : "";
                        root.pixelatedArtUrl = res.pixelated ? ("file://" + res.pixelated) : root.originalArtUrl;
                        if (res.bg) root.adaptiveBg = res.bg;
                        if (res.accent) root.adaptiveAccent = res.accent;
                        if (res.secondary) root.adaptiveSecondary = res.secondary;
                        if (Array.isArray(res.palette)) root.palette = res.palette;
                        root.hasPalette = true;
                        root.artRevision++;
                    } else {
                        root.originalArtUrl = MprisService.trackArtUrl;
                        root.pixelatedArtUrl = MprisService.trackArtUrl;
                        root.artRevision++;
                    }
                } catch (e) {
                    // Graceful fallback to direct URL if helper fails
                    root.originalArtUrl = MprisService.trackArtUrl;
                    root.pixelatedArtUrl = MprisService.trackArtUrl;
                }
            }
        }
    }

    Connections {
        target: MprisService
        function onTrackArtUrlChanged(): void { root.refreshArtwork(); }
    }

    Connections {
        target: Config
        function onPixelDensityChanged(): void { root.refreshArtwork(); }
    }

    Component.onCompleted: refreshArtwork()
}
