import QtQuick
import "../Singletons"

Item {
    id: root

    property string text: ""
    property string subText: ""
    property bool active: false
    property color accentColor: Theme.animatedAccent
    property int fontSize: 13
    property int padH: 10
    property int padV: 6

    signal clicked()

    implicitWidth: Math.max(40, labelCol.implicitWidth + padH * 2 + 4)
    implicitHeight: Math.max(28, labelCol.implicitHeight + padV * 2 + 4)

    opacity: enabled ? 1.0 : 0.42

    readonly property bool hovered: ma.containsMouse
    readonly property bool pressed: ma.pressed && enabled

    // Stepped pixel shadow
    Rectangle {
        x: 2
        y: 2
        width: parent.width - 2
        height: parent.height - 2
        color: "#000000"
        opacity: 0.65
    }

    Rectangle {
        id: face
        x: root.pressed ? 2 : 0
        y: root.pressed ? 2 : 0
        width: parent.width - 2
        height: parent.height - 2
        color: root.active
            ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.24)
            : (root.hovered ? Theme.bgSecondary : Theme.bgPanel)
        border.width: 2
        border.color: (root.active || root.hovered) ? root.accentColor : Theme.border

        // Top inner bevel pixel line
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 2
            height: 2
            color: root.active ? root.accentColor : Qt.rgba(1, 1, 1, root.hovered ? 0.14 : 0.06)
        }

        Column {
            id: labelCol
            anchors.centerIn: parent
            spacing: 1

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.text
                font.family: Theme.uiFont
                font.pixelSize: root.fontSize
                font.bold: root.active
                color: root.active ? root.accentColor : (root.hovered ? Theme.textPrimary : Theme.textPrimary)
            }

            Text {
                visible: root.subText !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.subText
                font.family: Theme.monoFont
                font.pixelSize: Math.max(9, root.fontSize - 4)
                color: Theme.textMuted
            }
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
}
