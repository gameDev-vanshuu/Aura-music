pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Display mode: "full", "mini", "fullscreen"
    property string displayMode: "full"
    property bool visible: true

    // Runtime paths resolved cleanly whether launched via `qs -p .../quickshell` or `qs -c aura`
    readonly property string shellDir: Quickshell.shellDir
    readonly property string rootDir: shellDir.endsWith("/quickshell")
        ? shellDir.slice(0, shellDir.length - "/quickshell".length)
        : (Quickshell.env("AURA_ROOT") || (Quickshell.env("HOME") + "/.local/share/aura"))

    readonly property string audioBinPath: rootDir + "/bin/aura-audio"
    readonly property string helperScriptPath: rootDir + "/services/aura_helper.py"
    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/aura"

    // Persistent settings stored in Quickshell's isolated state directory
    FileView {
        id: settingsFile
        path: Quickshell.statePath("aura-settings.json")
        watchChanges: false
        atomicWrites: true
        printErrors: false

        onLoaded: root.loaded = true
        onLoadFailed: err => {
            // First launch: create default settings file
            root.loaded = true;
            saveTimer.restart();
        }

        JsonAdapter {
            id: store

            // Theme & appearance
            property string themeId: "cyberpunk"
            property var favoriteThemes: ["cyberpunk", "vaporwave", "adaptive"]
            property string customAccent: ""
            property string customSecondary: ""
            property string customBg: ""
            property string fontFamily: "Pixelify Sans"
            property string monoFontFamily: "Space Mono"

            // Pixel & retro display effects
            property int pixelDensity: 32       // 16, 24, 32, 48, 64
            property bool crtEnabled: true
            property real crtIntensity: 0.45    // 0.0 - 1.0
            property real animationIntensity: 0.85 // 0.0 - 1.0
            property bool showIdleSprites: true

            // Visualizer settings
            property string visualizerMode: "spectrum" // spectrum, waveform, orbit, matrix, dual
            property real sensitivity: 1.25            // 0.2 - 4.0
            property real smoothing: 0.68              // 0.1 - 0.92
            property int refreshRate: 45               // 20 - 90 fps
            property int barCount: 32                  // 16 - 64
            property bool mirrorSpectrum: false
            property bool audioParticles: true
            property var customPresets: [
                { name: "Arcade Punch", mode: "spectrum", sensitivity: 1.45, smoothing: 0.55, bars: 32, mirror: false },
                { name: "Chill Phosphor", mode: "waveform", sensitivity: 1.10, smoothing: 0.78, bars: 24, mirror: false },
                { name: "Orbital Pulse", mode: "orbit", sensitivity: 1.35, smoothing: 0.64, bars: 36, mirror: false },
                { name: "Ember Storm", mode: "matrix", sensitivity: 1.55, smoothing: 0.52, bars: 32, mirror: false }
            ]

            // Player & UI layout
            property string preferredPlayer: ""
            property bool showLyrics: true
            property bool showHistory: false
            property bool onlineLyricsEnabled: true
            property var recentTracks: []
        }
    }

    property bool loaded: false

    // Expose settings properties directly for clean QML bindings
    property alias themeId: store.themeId
    property alias favoriteThemes: store.favoriteThemes
    property alias customAccent: store.customAccent
    property alias customSecondary: store.customSecondary
    property alias customBg: store.customBg
    property alias fontFamily: store.fontFamily
    property alias monoFontFamily: store.monoFontFamily

    property alias pixelDensity: store.pixelDensity
    property alias crtEnabled: store.crtEnabled
    property alias crtIntensity: store.crtIntensity
    property alias animationIntensity: store.animationIntensity
    property alias showIdleSprites: store.showIdleSprites

    property alias visualizerMode: store.visualizerMode
    property alias sensitivity: store.sensitivity
    property alias smoothing: store.smoothing
    property alias refreshRate: store.refreshRate
    property alias barCount: store.barCount
    property alias mirrorSpectrum: store.mirrorSpectrum
    property alias audioParticles: store.audioParticles
    property alias customPresets: store.customPresets

    property alias preferredPlayer: store.preferredPlayer
    property alias showLyrics: store.showLyrics
    property alias showHistory: store.showHistory
    property alias onlineLyricsEnabled: store.onlineLyricsEnabled
    property alias recentTracks: store.recentTracks

    Timer {
        id: saveTimer
        interval: 350
        repeat: false
        onTriggered: settingsFile.writeAdapter()
    }

    function save(): void {
        saveTimer.restart();
    }

    function isFavoriteTheme(id: string): bool {
        return favoriteThemes.indexOf(id) !== -1;
    }

    function toggleFavoriteTheme(id: string): void {
        const list = favoriteThemes.slice();
        const idx = list.indexOf(id);
        if (idx >= 0) list.splice(idx, 1);
        else list.push(id);
        favoriteThemes = list;
        save();
    }

    function applyPreset(preset: var): void {
        if (!preset) return;
        visualizerMode = preset.mode || "spectrum";
        sensitivity = preset.sensitivity || 1.25;
        smoothing = preset.smoothing || 0.68;
        barCount = preset.bars || 32;
        mirrorSpectrum = !!preset.mirror;
        save();
    }

    function saveCustomPreset(name: string): void {
        const clean = name.trim();
        if (!clean) return;
        const list = customPresets.filter(p => p.name !== clean);
        list.unshift({
            name: clean,
            mode: visualizerMode,
            sensitivity: sensitivity,
            smoothing: smoothing,
            bars: barCount,
            mirror: mirrorSpectrum
        });
        customPresets = list.slice(0, 8);
        save();
    }

    function recordRecentTrack(track: var): void {
        if (!track || !track.title) return;
        const key = (track.artist || "") + "::" + track.title;
        const filtered = recentTracks.filter(t => ((t.artist || "") + "::" + t.title) !== key);
        filtered.unshift({
            title: track.title,
            artist: track.artist || "Unknown Artist",
            album: track.album || "",
            artUrl: track.artUrl || "",
            player: track.player || "",
            playedAt: new Date().toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })
        });
        recentTracks = filtered.slice(0, 18);
        save();
    }

    function cycleDisplayMode(): void {
        const modes = ["mini", "full", "fullscreen"];
        const idx = modes.indexOf(displayMode);
        displayMode = modes[(idx + 1) % modes.length];
        visible = true;
    }

    function cycleVisualizerMode(): void {
        const modes = ["spectrum", "waveform", "orbit", "matrix", "dual"];
        const idx = modes.indexOf(visualizerMode);
        visualizerMode = modes[(idx + 1) % modes.length];
        save();
    }

    function cycleTheme(): void {
        const ids = ["cyberpunk", "vaporwave", "gameboy", "arcade", "sunset", "adaptive"];
        const idx = ids.indexOf(themeId);
        themeId = ids[(idx + 1) % ids.length];
        save();
    }
}
