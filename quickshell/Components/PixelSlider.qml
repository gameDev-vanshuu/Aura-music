import QtQuick
import "../Singletons"

Item {
    id: root

    property real value: 0.0       // 0.0 .. 1.0
    property bool interactive: true
    property color fillColor: Theme.animatedAccent
    property color secondaryColor: Theme.animatedSecondary
    property int segments: 28
    property bool segmented: true

    signal seekRequested(real newValue)

    implicitHeight: 18
    implicitWidth: 200

    readonly property bool dragging: ma.pressed
    property real dragValue: value

    readonly property real displayValue: Math.max(0.0, Math.min(1.0, dragging ? dragValue : value))

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 10
        color: Theme.bgPrimary
        border.width: 2
        border.color: ma.containsMouse ? root.fillColor : Theme.border

        Row {
            id: segRow
            visible: root.segmented
            anchors.fill: parent
            anchors.margins: 2
            spacing: 2

            Repeater {
                model: root.segments
                delegate: Rectangle {
                    required property int index
                    readonly property real threshold: (index + 0.5) / root.segments
                    readonly property bool lit: root.displayValue >= threshold
                    width: Math.max(2, (segRow.width - (root.segments - 1) * segRow.spacing) / root.segments)
                    height: segRow.height
                    color: lit
                        ? (index > root.segments * 0.78 ? root.secondaryColor : root.fillColor)
                        : Qt.rgba(1, 1, 1, 0.06)
                }
            }
        }

        // Smooth pixel bar fallback when segmented=false
        Rectangle {
            visible: !root.segmented
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.margins: 2
            width: Math.max(0, (parent.width - 4) * root.displayValue)
            color: root.fillColor
        }
    }

    // Crisp pixel playhead block
    Rectangle {
        visible: root.interactive
        width: 6
        height: 14
        y: (parent.height - height) / 2
        x: Math.max(0, Math.min(parent.width - width, root.displayValue * (parent.width - width)))
        color: Theme.textPrimary
        border.width: 1
        border.color: root.fillColor
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: true
        cursorShape: root.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor

        function updateFromMouse(mx: real): void {
            const v = Math.max(0.0, Math.min(1.0, mx / Math.max(1, width)));
            root.dragValue = v;
        }

        onPressed: mouse => updateFromMouse(mouse.x)
        onPositionChanged: mouse => {
            if (pressed) updateFromMouse(mouse.x);
        }
        onReleased: mouse => {
            updateFromMouse(mouse.x);
            root.seekRequested(root.dragValue);
        }
    }
}
