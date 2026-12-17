import QtQuick
import "../Singletons"

Item {
    id: root

    property bool showPixelGrid: true
    property bool beatPulse: true
    property int cornerRadius: 0

    property real _wipeProgress: 1.0

    Connections {
        target: ArtworkService
        function onArtRevisionChanged(): void {
            if (Config.animationIntensity > 0.05) {
                wipeAnim.restart();
            }
        }
    }

    NumberAnimation {
        id: wipeAnim
        target: root
        property: "_wipeProgress"
        from: 0.0
        to: 1.0
        duration: Math.round(280 + 240 * Config.animationIntensity)
        easing.type: Easing.OutCubic
    }

    // Beat-reactive outer halo
    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        color: "transparent"
        border.width: 2
        border.color: Theme.animatedAccent
        opacity: root.beatPulse ? (0.15 + AudioService.beat * 0.65 * Config.animationIntensity) : 0.25
    }

    Rectangle {
        id: artContainer
        anchors.fill: parent
        color: Theme.bgPrimary
        border.width: 2
        border.color: Theme.border
        clip: true

        // Pixelated artwork image
        Image {
            id: artImg
            anchors.fill: parent
            anchors.margins: 2
            source: ArtworkService.pixelatedArtUrl
            visible: ArtworkService.hasArtwork && status === Image.Ready
            smooth: false
            mipmap: false
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
        }

        // Animated pixel-art cassette/vinyl fallback when no cover art exists
        Canvas {
            id: idleArtCanvas
            anchors.fill: parent
            anchors.margins: 2
            visible: !ArtworkService.hasArtwork || artImg.status !== Image.Ready

            property real phase: 0.0

            Timer {
                interval: 120
                repeat: true
                running: idleArtCanvas.visible && root.visible
                onTriggered: {
                    idleArtCanvas.phase += 0.35;
                    idleArtCanvas.requestPaint();
                }
            }

            onPaint: {
                const ctx = getContext("2d");
                const w = width;
                const h = height;
                ctx.clearRect(0, 0, w, h);

                // Dark checkered pixel backdrop
                const cell = Math.max(8, Math.floor(Math.min(w, h) / 14));
                const cols = Math.ceil(w / cell);
                const rows = Math.ceil(h / cell);
                for (let y = 0; y < rows; y++) {
                    for (let x = 0; x < cols; x++) {
                        ctx.fillStyle = ((x + y) % 2 === 0) ? Theme.bgPrimary.toString() : Theme.bgSecondary.toString();
                        ctx.fillRect(x * cell, y * cell, cell, cell);
                    }
                }

                // Draw pixel cassette / vinyl icon centered
                const cx = Math.floor(w / 2);
                const cy = Math.floor(h / 2);
                const u = Math.max(4, Math.floor(Math.min(w, h) / 18));

                // Outer cassette shell
                ctx.fillStyle = Theme.bgPanel.toString();
                ctx.fillRect(cx - 6 * u, cy - 4 * u, 12 * u, 8 * u);
                ctx.fillStyle = Theme.animatedAccent.toString();
                ctx.fillRect(cx - 6 * u, cy - 4 * u, 12 * u, u);
                ctx.fillRect(cx - 6 * u, cy + 3 * u, 12 * u, u);
                ctx.fillRect(cx - 6 * u, cy - 4 * u, u, 8 * u);
                ctx.fillRect(cx + 5 * u, cy - 4 * u, u, 8 * u);

                // Label stripe
                ctx.fillStyle = Theme.animatedSecondary.toString();
                ctx.fillRect(cx - 4 * u, cy - 2 * u, 8 * u, u);

                // Spinning tape reels
                const spin = Math.floor(phase) % 2;
                ctx.fillStyle = Theme.textPrimary.toString();
                ctx.fillRect(cx - 4 * u, cy, 2 * u, 2 * u);
                ctx.fillRect(cx + 2 * u, cy, 2 * u, 2 * u);
                ctx.fillStyle = Theme.bgPrimary.toString();
                if (spin === 0) {
                    ctx.fillRect(cx - 3 * u, cy, u, u);
                    ctx.fillRect(cx + 3 * u, cy + u, u, u);
                } else {
                    ctx.fillRect(cx - 4 * u, cy + u, u, u);
                    ctx.fillRect(cx + 2 * u, cy, u, u);
                }
            }
        }

        // Subtle pixel grid lines for authentic CRT/LCD dot-matrix feel
        Canvas {
            anchors.fill: parent
            anchors.margins: 2
            visible: root.showPixelGrid && ArtworkService.hasArtwork
            opacity: 0.16

            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                const step = Math.max(4, Math.round(width / Math.max(16, Config.pixelDensity)));
                ctx.fillStyle = "#000000";
                for (let x = 0; x < width; x += step) {
                    ctx.fillRect(x, 0, 1, height);
                }
                for (let y = 0; y < height; y += step) {
                    ctx.fillRect(0, y, width, 1);
                }
            }
        }

        // Track-change retro scan-wipe shutter
        Rectangle {
            visible: root._wipeProgress < 0.99
            anchors.left: parent.left
            anchors.right: parent.right
            y: parent.height * root._wipeProgress
            height: Math.max(4, parent.height * (1.0 - root._wipeProgress))
            color: Theme.bgPrimary
            opacity: 0.88

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 3
                color: Theme.animatedAccent
            }
        }
    }
}
