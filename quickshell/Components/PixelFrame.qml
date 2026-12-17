import QtQuick
import "../Singletons"

Item {
    id: root

    default property alias contentData: body.data
    property color fillColor: Theme.bgPanel
    property color borderColor: Theme.border
    property color accentColor: Theme.animatedAccent
    property bool activeGlow: false
    property int borderWidth: 2
    property int cornerCut: 4
    property int innerPadding: 10

    // Stepped pixel drop shadow
    Rectangle {
        x: 3
        y: 3
        width: parent.width
        height: parent.height
        color: Qt.rgba(0, 0, 0, 0.55)
    }

    // Main pixel body
    Rectangle {
        id: frameRect
        anchors.fill: parent
        color: root.fillColor
        border.width: root.borderWidth
        border.color: root.activeGlow ? root.accentColor : root.borderColor

        Behavior on border.color { ColorAnimation { duration: 220 } }
        Behavior on color { ColorAnimation { duration: 280 } }

        // Top phosphor highlight strip
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: root.borderWidth
            anchors.leftMargin: root.borderWidth + root.cornerCut
            anchors.rightMargin: root.borderWidth + root.cornerCut
            height: 2
            color: root.activeGlow ? root.accentColor : Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.35)
        }

        // Corner pixel brackets (gives crisp retro hardware silhouette)
        Rectangle {
            width: root.cornerCut; height: root.cornerCut
            anchors.top: parent.top; anchors.left: parent.left
            color: root.accentColor
        }
        Rectangle {
            width: root.cornerCut; height: root.cornerCut
            anchors.top: parent.top; anchors.right: parent.right
            color: root.accentColor
        }
        Rectangle {
            width: root.cornerCut; height: root.cornerCut
            anchors.bottom: parent.bottom; anchors.left: parent.left
            color: root.activeGlow ? root.accentColor : root.borderColor
        }
        Rectangle {
            width: root.cornerCut; height: root.cornerCut
            anchors.bottom: parent.bottom; anchors.right: parent.right
            color: root.activeGlow ? root.accentColor : root.borderColor
        }

        Item {
            id: body
            anchors.fill: parent
            anchors.margins: root.innerPadding
        }
    }
}
