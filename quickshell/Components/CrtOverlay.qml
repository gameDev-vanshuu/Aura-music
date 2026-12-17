import QtQuick
import "../Singletons"

Item {
    id: root
    enabled: false // Never intercepts mouse events

    visible: Config.crtEnabled && Config.crtIntensity > 0.02

    readonly property real strength: Config.crtIntensity

    // Crisp horizontal CRT scanlines
    Canvas {
        id: scanlines
        anchors.fill: parent
        opacity: 0.10 + root.strength * 0.22

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.fillStyle = "#000000";
            for (let y = 0; y < height; y += 3) {
                ctx.fillRect(0, y, width, 1);
            }
        }
    }

    // Subtle phosphor edge vignette
    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: Math.round(4 + root.strength * 10)
        border.color: Qt.rgba(0, 0, 0, 0.25 + root.strength * 0.30)
    }

    // Beat-synced subtle CRT beam pulse
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        height: 2
        y: (AudioService.frameCounter * 7) % Math.max(10, parent.height)
        color: Theme.animatedAccent
        opacity: AudioService.active ? (0.04 + AudioService.beat * 0.12 * root.strength) : 0.03
    }
}
