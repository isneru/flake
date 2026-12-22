import QtQuick
import "root:/singletons"

Rectangle {
    id: root

    property string label: ""
    property bool primary: false
    property int size: Mode.barFont
    signal clicked

    implicitWidth: text.implicitWidth + Math.round(root.size * 1.2)
    implicitHeight: Math.round(root.size * 1.8)
    color: root.primary ? (area.containsMouse ? Qt.lighter(Theme.accent, 1.1) : Theme.accent) : area.containsMouse ? Theme.bgAlt : "transparent"

    Behavior on color {
        ColorAnimation { duration: Motion.glide; easing.type: Motion.curve }
    }

    Text {
        id: text
        anchors.centerIn: parent
        text: root.label
        color: root.primary ? Theme.bg : area.containsMouse ? Theme.fg : Theme.fgDim
        font.family: Theme.themeMono
        font.pixelSize: root.size
        renderType: Text.NativeRendering
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
