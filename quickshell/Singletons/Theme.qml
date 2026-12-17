pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property var themeCatalog: [
        {
            id: "cyberpunk",
            name: "Cyberpunk Neon",
            badge: "CYB-01",
            bgPrimary: "#080712",
            bgSecondary: "#121024",
            bgPanel: "#16132d",
            border: "#342e66",
            accent: "#00f0ff",
            secondary: "#ff2a85",
            tertiary: "#ffe600",
            textPrimary: "#f2f6ff",
            textMuted: "#8d92b8",
            scanlineTint: "#00f0ff"
        },
        {
            id: "vaporwave",
            name: "Vaporwave",
            badge: "VAP-84",
            bgPrimary: "#130921",
            bgSecondary: "#1f1037",
            bgPanel: "#261445",
            border: "#5e338c",
            accent: "#ff71ce",
            secondary: "#01cdfe",
            tertiary: "#ffb86c",
            textPrimary: "#fff0fb",
            textMuted: "#b99ad6",
            scanlineTint: "#ff71ce"
        },
        {
            id: "gameboy",
            name: "Retro Gameboy",
            badge: "DMG-89",
            bgPrimary: "#0a1f0c",
            bgSecondary: "#0f380f",
            bgPanel: "#184618",
            border: "#306230",
            accent: "#9bbc0f",
            secondary: "#8bac0f",
            tertiary: "#cadc9f",
            textPrimary: "#e0f8d0",
            textMuted: "#7fa858",
            scanlineTint: "#9bbc0f"
        },
        {
            id: "arcade",
            name: "Midnight Arcade",
            badge: "ARC-92",
            bgPrimary: "#070910",
            bgSecondary: "#101423",
            bgPanel: "#161c30",
            border: "#2f3d66",
            accent: "#ffd166",
            secondary: "#ff4d6d",
            tertiary: "#4cc9f0",
            textPrimary: "#f8f9fa",
            textMuted: "#8b98bd",
            scanlineTint: "#ffd166"
        },
        {
            id: "sunset",
            name: "Pixel Sunset",
            badge: "SUN-99",
            bgPrimary: "#140916",
            bgSecondary: "#231024",
            bgPanel: "#2d152b",
            border: "#682c4f",
            accent: "#ff5e5b",
            secondary: "#ff9e44",
            tertiary: "#ffd166",
            textPrimary: "#fff3ea",
            textMuted: "#c88ea2",
            scanlineTint: "#ff9e44"
        },
        {
            id: "adaptive",
            name: "Album-Art Adaptive",
            badge: "ADAPT",
            bgPrimary: "#090a14",
            bgSecondary: "#131626",
            bgPanel: "#181c30",
            border: "#364066",
            accent: "#00f0ff",
            secondary: "#ff2a85",
            tertiary: "#ffe600",
            textPrimary: "#f4f7ff",
            textMuted: "#9aa5c9",
            scanlineTint: "#00f0ff"
        }
    ]

    function findTheme(id: string): var {
        for (let i = 0; i < themeCatalog.length; i++) {
            if (themeCatalog[i].id === id) return themeCatalog[i];
        }
        return themeCatalog[0];
    }

    readonly property var activeBase: findTheme(Config.themeId)

    readonly property bool isAdaptive: Config.themeId === "adaptive"

    // Reactive colors (smoothly animated on theme/album change)
    readonly property color bgPrimary: {
        if (Config.customBg !== "") return Config.customBg;
        if (isAdaptive && ArtworkService.hasPalette) return ArtworkService.adaptiveBg;
        return activeBase.bgPrimary;
    }

    readonly property color bgSecondary: {
        if (Config.customBg !== "") return Qt.lighter(Config.customBg, 1.35);
        if (isAdaptive && ArtworkService.hasPalette) return Qt.lighter(ArtworkService.adaptiveBg, 1.45);
        return activeBase.bgSecondary;
    }

    readonly property color bgPanel: {
        if (Config.customBg !== "") return Qt.lighter(Config.customBg, 1.6);
        if (isAdaptive && ArtworkService.hasPalette) return Qt.lighter(ArtworkService.adaptiveBg, 1.75);
        return activeBase.bgPanel;
    }

    readonly property color border: {
        if (isAdaptive && ArtworkService.hasPalette) return Qt.tint(activeBase.border, Qt.rgba(accent.r, accent.g, accent.b, 0.35));
        return activeBase.border;
    }

    readonly property color accent: {
        if (Config.customAccent !== "") return Config.customAccent;
        if (isAdaptive && ArtworkService.hasPalette) return ArtworkService.adaptiveAccent;
        return activeBase.accent;
    }

    readonly property color secondary: {
        if (Config.customSecondary !== "") return Config.customSecondary;
        if (isAdaptive && ArtworkService.hasPalette) return ArtworkService.adaptiveSecondary;
        return activeBase.secondary;
    }

    readonly property color tertiary: activeBase.tertiary
    readonly property color textPrimary: activeBase.textPrimary
    readonly property color textMuted: activeBase.textMuted
    readonly property color scanlineTint: accent

    // Animated color channels for fluid transitions between songs and themes
    property color animatedBgPrimary: bgPrimary
    property color animatedBgSecondary: bgSecondary
    property color animatedAccent: accent
    property color animatedSecondary: secondary

    Behavior on animatedBgPrimary { ColorAnimation { duration: 480; easing.type: Easing.OutCubic } }
    Behavior on animatedBgSecondary { ColorAnimation { duration: 480; easing.type: Easing.OutCubic } }
    Behavior on animatedAccent { ColorAnimation { duration: 380; easing.type: Easing.OutCubic } }
    Behavior on animatedSecondary { ColorAnimation { duration: 380; easing.type: Easing.OutCubic } }

    // Pixel typography helpers
    readonly property string uiFont: Config.fontFamily
    readonly property string displayFont: "ArcadeClassic"
    readonly property string dotFont: "Doto"
    readonly property string monoFont: Config.monoFontFamily
}
