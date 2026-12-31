import QtQuick
import "root:/singletons"

Rectangle {
    id: root

    property string label: ""
    property string key: ""
    property bool primary: false
    property bool spread: false
    property int size: Mode.barFont
    readonly property bool hovered: area.containsMouse
    signal clicked

    implicitWidth: row.implicitWidth + Math.round(root.size * (root.key ? 1 : 1.2))
    implicitHeight: Math.round(root.size * 1.8)
    radius: Mode.roundRow
    color: root.primary ? (area.containsMouse ? Qt.lighter(Theme.accent, 1.1) : Theme.accent) : area.containsMouse ? Theme.bgAlt : "transparent"

    Behavior on color {
        ColorAnimation { duration: Motion.glide; easing.type: Motion.curve }
    }

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        x: root.spread ? Math.round(root.size * 0.5) : Math.round((parent.width - width) / 2)
        spacing: root.spread ? Math.max(0, root.width - x * 2 - text.width - cap.width) : Math.round(root.size * 0.5)

        Text {
            id: text
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.primary ? Theme.bg : area.containsMouse ? Theme.fg : Theme.fgDim
            font.family: Theme.themeMono
            font.pixelSize: root.size
            renderType: Text.NativeRendering
        }

        Kbd {
            id: cap
            anchors.verticalCenter: parent.verticalCenter
            visible: root.key !== ""
            key: root.key
            inked: root.primary
            size: root.size
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
