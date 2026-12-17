pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool connected: false
    property bool active: false
    property real rms: 0.0
    property real peak: 0.0
    property real beat: 0.0
    property real bass: 0.0
    property real mid: 0.0
    property real high: 0.0
    property var bars: []
    property var peaks: []
    property var wave: []
    property int frameCounter: 0
    property bool engineAvailable: true

    function pushLiveConfig(): void {
        if (!audioProc.running) return;
        const payload = JSON.stringify({
            fps: Config.refreshRate,
            bars: Config.barCount,
            sensitivity: Config.sensitivity,
            smoothing: Config.smoothing
        });
        audioProc.write(payload + "\n");
    }

    Connections {
        target: Config
        function onRefreshRateChanged(): void { root.pushLiveConfig(); }
        function onBarCountChanged(): void { root.pushLiveConfig(); }
        function onSensitivityChanged(): void { root.pushLiveConfig(); }
        function onSmoothingChanged(): void { root.pushLiveConfig(); }
    }

    Process {
        id: audioProc
        running: true
        stdinEnabled: true
        command: [
            Config.audioBinPath,
            "--fps", String(Config.refreshRate),
            "--bars", String(Config.barCount),
            "--wave", "64",
            "--sensitivity", String(Config.sensitivity),
            "--smoothing", String(Config.smoothing)
        ]

        stdout: SplitParser {
            onRead: line => {
                if (!line || line.charCodeAt(0) !== 123) return;
                try {
                    const data = JSON.parse(line);
                    root.connected = !!data.connected;
                    root.active = !!data.active;
                    root.rms = data.rms || 0.0;
                    root.peak = data.peak || 0.0;
                    root.beat = data.beat || 0.0;
                    root.bass = data.bass || 0.0;
                    root.mid = data.mid || 0.0;
                    root.high = data.high || 0.0;
                    if (Array.isArray(data.bars)) root.bars = data.bars;
                    if (Array.isArray(data.peaks)) root.peaks = data.peaks;
                    if (Array.isArray(data.wave)) root.wave = data.wave;
                    root.frameCounter = (root.frameCounter + 1) & 0x7fffffff;
                    root.engineAvailable = true;
                } catch (e) {
                    // Ignore partial JSON frame
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            root.connected = false;
            root.active = false;
            if (exitCode !== 0) {
                root.engineAvailable = false;
            }
            restartTimer.restart();
        }
    }

    Timer {
        id: restartTimer
        interval: 3000
        repeat: false
        onTriggered: {
            if (!audioProc.running) {
                audioProc.running = true;
            }
        }
    }
}
