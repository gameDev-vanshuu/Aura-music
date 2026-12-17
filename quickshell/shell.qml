//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "Singletons"
import "Components"
import "Windows"

ShellRoot {
    id: shellRoot

    // Main Full Interface
    AuraMainWindow {}

    // Compact Mini-Player Dock
    MiniPlayer {}

    // Fullscreen Immersive Stage
    FullscreenPlayer {}

    // External IPC control via `qs -c aura ipc call aura <fn>` or `aura-ctl`
    IpcHandler {
        target: "aura"

        function toggle(): void {
            Config.visible = !Config.visible;
        }
        function show(): void {
            Config.visible = true;
        }
        function hide(): void {
            Config.visible = false;
        }
        function mode(nextMode: string): void {
            if (nextMode === "full" || nextMode === "mini" || nextMode === "fullscreen") {
                Config.displayMode = nextMode;
                Config.visible = true;
            }
        }
        function playPause(): void {
            MprisService.togglePlaying();
        }
        function next(): void {
            MprisService.next();
        }
        function previous(): void {
            MprisService.previous();
        }
        function cycleVisualizer(): void {
            Config.cycleVisualizerMode();
        }
        function cycleTheme(): void {
            Config.cycleTheme();
        }
    }

    // Optional Hyprland Global Shortcuts (can be bound in Hyprland config via `global, aura:toggle`)
    GlobalShortcut {
        appid: "aura"
        name: "toggle"
        description: "Toggle AURA music player window"
        onPressed: Config.visible = !Config.visible
    }

    GlobalShortcut {
        appid: "aura"
        name: "playpause"
        description: "Play or pause active MPRIS track in AURA"
        onPressed: MprisService.togglePlaying()
    }

    GlobalShortcut {
        appid: "aura"
        name: "next"
        description: "Skip to next track in AURA"
        onPressed: MprisService.next()
    }

    GlobalShortcut {
        appid: "aura"
        name: "previous"
        description: "Return to previous track in AURA"
        onPressed: MprisService.previous()
    }
}
