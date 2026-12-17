import QtQuick
import QtQuick.Layouts
import "../Singletons"

PixelFrame {
    id: root

    Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: mainCol.implicitHeight + 12
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: mainCol
            width: parent.width
            spacing: 10

            // Section: Theme Engine
            Text {
                text: "// THEME ENGINE"
                font.family: Theme.monoFont
                font.pixelSize: 11
                font.bold: true
                color: Theme.animatedAccent
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 6
                rowSpacing: 6

                Repeater {
                    model: Theme.themeCatalog
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isSel: Config.themeId === modelData.id
                        readonly property bool isFav: Config.isFavoriteTheme(modelData.id)

                        Layout.fillWidth: true
                        height: 40
                        color: isSel
                            ? Qt.rgba(Theme.animatedAccent.r, Theme.animatedAccent.g, Theme.animatedAccent.b, 0.16)
                            : Theme.bgPrimary
                        border.width: 2
                        border.color: isSel ? modelData.accent : Theme.border

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 6

                            // Color swatch trio
                            Row {
                                spacing: 2
                                Rectangle { width: 8; height: 18; color: modelData.bgSecondary; border.width: 1; border.color: "#000" }
                                Rectangle { width: 8; height: 18; color: modelData.accent }
                                Rectangle { width: 8; height: 18; color: modelData.secondary }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.name
                                    font.family: Theme.uiFont
                                    font.pixelSize: 11
                                    font.bold: isSel
                                    color: Theme.textPrimary
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: modelData.badge
                                    font.family: Theme.monoFont
                                    font.pixelSize: 9
                                    color: Theme.textMuted
                                }
                            }

                            // Favorite Star Button
                            PixelButton {
                                text: isFav ? "*" : "+"
                                active: isFav
                                accentColor: Theme.tertiary
                                fontSize: 11
                                padH: 6
                                padV: 2
                                onClicked: Config.toggleFavoriteTheme(modelData.id)
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.rightMargin: 34
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Config.themeId = modelData.id;
                                Config.save();
                            }
                        }
                    }
                }
            }

            // Custom Accent Overrides
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "ACCENT:"
                    font.family: Theme.monoFont
                    font.pixelSize: 10
                    color: Theme.textMuted
                }

                Repeater {
                    model: ["", "#00f0ff", "#ff2a85", "#9bbc0f", "#ffd166", "#ff5e5b", "#b967ff"]
                    delegate: Rectangle {
                        required property string modelData
                        width: 20
                        height: 20
                        color: modelData === "" ? Theme.bgSecondary : modelData
                        border.width: 2
                        border.color: Config.customAccent === modelData ? Theme.textPrimary : Theme.border

                        Text {
                            visible: modelData === ""
                            anchors.centerIn: parent
                            text: "R"
                            font.family: Theme.monoFont
                            font.pixelSize: 9
                            color: Theme.textMuted
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Config.customAccent = modelData;
                                Config.save();
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                PixelButton {
                    visible: Config.customAccent !== "" || Config.customSecondary !== "" || Config.customBg !== ""
                    text: "RESET"
                    fontSize: 9
                    padH: 6
                    padV: 2
                    onClicked: {
                        Config.customAccent = "";
                        Config.customSecondary = "";
                        Config.customBg = "";
                        Config.save();
                    }
                }
            }

            // Section: Visualizer Presets & Mode
            Text {
                text: "// VISUALIZER DSP"
                font.family: Theme.monoFont
                font.pixelSize: 11
                font.bold: true
                color: Theme.animatedAccent
            }

            Flow {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: [
                        { id: "spectrum", label: "SPECTRUM" },
                        { id: "waveform", label: "WAVEFORM" },
                        { id: "orbit", label: "ORBIT" },
                        { id: "matrix", label: "PARTICLES" },
                        { id: "dual", label: "DUAL" }
                    ]
                    delegate: PixelButton {
                        required property var modelData
                        text: modelData.label
                        active: Config.visualizerMode === modelData.id
                        fontSize: 10
                        padH: 8
                        padV: 4
                        onClicked: {
                            Config.visualizerMode = modelData.id;
                            Config.save();
                        }
                    }
                }
            }

            // Presets
            Flow {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: Config.customPresets
                    delegate: PixelButton {
                        required property var modelData
                        text: modelData.name
                        fontSize: 9
                        padH: 7
                        padV: 3
                        accentColor: Theme.animatedSecondary
                        onClicked: Config.applyPreset(modelData)
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    color: Theme.bgPrimary
                    border.width: 2
                    border.color: presetInput.activeFocus ? Theme.animatedAccent : Theme.border

                    TextInput {
                        id: presetInput
                        anchors.fill: parent
                        anchors.margins: 5
                        color: Theme.textPrimary
                        font.family: Theme.monoFont
                        font.pixelSize: 10
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "New preset name..."
                            color: Theme.textMuted
                            font.family: Theme.monoFont
                            font.pixelSize: 10
                            visible: parent.text === "" && !parent.activeFocus
                        }
                    }
                }

                PixelButton {
                    text: "SAVE PRESET"
                    fontSize: 9
                    padH: 8
                    padV: 4
                    onClicked: {
                        if (presetInput.text.trim() !== "") {
                            Config.saveCustomPreset(presetInput.text);
                            presetInput.text = "";
                        }
                    }
                }
            }

            // DSP Sliders
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "SENSITIVITY (" + Config.sensitivity.toFixed(2) + "x)"; font.family: Theme.monoFont; font.pixelSize: 10; color: Theme.textMuted }
                    Item { Layout.fillWidth: true }
                    PixelSlider {
                        Layout.preferredWidth: 140
                        value: (Config.sensitivity - 0.3) / 3.2
                        segments: 14
                        onSeekRequested: r => { Config.sensitivity = 0.3 + r * 3.2; Config.save(); }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "SMOOTHING (" + Math.round(Config.smoothing * 100) + "%)"; font.family: Theme.monoFont; font.pixelSize: 10; color: Theme.textMuted }
                    Item { Layout.fillWidth: true }
                    PixelSlider {
                        Layout.preferredWidth: 140
                        value: (Config.smoothing - 0.1) / 0.82
                        segments: 14
                        onSeekRequested: r => { Config.smoothing = 0.1 + r * 0.82; Config.save(); }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "FPS (" + Config.refreshRate + " Hz)"; font.family: Theme.monoFont; font.pixelSize: 10; color: Theme.textMuted }
                    Item { Layout.fillWidth: true }
                    PixelSlider {
                        Layout.preferredWidth: 140
                        value: (Config.refreshRate - 20) / 70.0
                        segments: 14
                        onSeekRequested: r => { Config.refreshRate = Math.round(20 + r * 70); Config.save(); }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "BARS (" + Config.barCount + ")"; font.family: Theme.monoFont; font.pixelSize: 10; color: Theme.textMuted }
                    Item { Layout.fillWidth: true }
                    PixelSlider {
                        Layout.preferredWidth: 140
                        value: (Config.barCount - 16) / 48.0
                        segments: 12
                        onSeekRequested: r => { Config.barCount = Math.round(16 + r * 48); Config.save(); }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "ANIM INTENSITY (" + Math.round(Config.animationIntensity * 100) + "%)"; font.family: Theme.monoFont; font.pixelSize: 10; color: Theme.textMuted }
                    Item { Layout.fillWidth: true }
                    PixelSlider {
                        Layout.preferredWidth: 140
                        value: Config.animationIntensity
                        segments: 10
                        onSeekRequested: r => { Config.animationIntensity = r; Config.save(); }
                    }
                }
            }

            // Section: Pixel Density & Typography
            Text {
                text: "// PIXEL & CRT FX"
                font.family: Theme.monoFont
                font.pixelSize: 11
                font.bold: true
                color: Theme.animatedAccent
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                Text { text: "ART GRID:"; font.family: Theme.monoFont; font.pixelSize: 10; color: Theme.textMuted }
                Repeater {
                    model: [16, 24, 32, 48, 64]
                    delegate: PixelButton {
                        required property int modelData
                        text: modelData + "px"
                        active: Config.pixelDensity === modelData
                        fontSize: 9
                        padH: 6
                        padV: 3
                        onClicked: { Config.pixelDensity = modelData; Config.save(); }
                    }
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 4
                Repeater {
                    model: ["Pixelify Sans", "ArcadeClassic", "Doto", "Space Mono", "Iosevka Nerd Font Mono"]
                    delegate: PixelButton {
                        required property string modelData
                        text: modelData.split(" ")[0]
                        active: Config.fontFamily === modelData
                        fontSize: 9
                        padH: 7
                        padV: 3
                        onClicked: { Config.fontFamily = modelData; Config.save(); }
                    }
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 5

                PixelButton {
                    text: "CRT: " + (Config.crtEnabled ? "ON" : "OFF")
                    active: Config.crtEnabled
                    fontSize: 9
                    padH: 7
                    padV: 4
                    onClicked: { Config.crtEnabled = !Config.crtEnabled; Config.save(); }
                }
                PixelButton {
                    text: "MIRROR: " + (Config.mirrorSpectrum ? "ON" : "OFF")
                    active: Config.mirrorSpectrum
                    fontSize: 9
                    padH: 7
                    padV: 4
                    onClicked: { Config.mirrorSpectrum = !Config.mirrorSpectrum; Config.save(); }
                }
                PixelButton {
                    text: "PARTICLES: " + (Config.audioParticles ? "ON" : "OFF")
                    active: Config.audioParticles
                    fontSize: 9
                    padH: 7
                    padV: 4
                    onClicked: { Config.audioParticles = !Config.audioParticles; Config.save(); }
                }
                PixelButton {
                    text: "IDLE ART: " + (Config.showIdleSprites ? "ON" : "OFF")
                    active: Config.showIdleSprites
                    fontSize: 9
                    padH: 7
                    padV: 4
                    onClicked: { Config.showIdleSprites = !Config.showIdleSprites; Config.save(); }
                }
                PixelButton {
                    text: "LRCLIB: " + (Config.onlineLyricsEnabled ? "ON" : "OFF")
                    active: Config.onlineLyricsEnabled
                    fontSize: 9
                    padH: 7
                    padV: 4
                    onClicked: { Config.onlineLyricsEnabled = !Config.onlineLyricsEnabled; Config.save(); }
                }
            }
        }
    }
}
