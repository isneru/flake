import QtQuick
import "root:/singletons"

Rectangle {
    id: root

    property string key: ""
    property bool inked: false
    property int size: Mode.barFont
    readonly property int lip: 2

    implicitWidth: Math.max(implicitHeight - root.lip, text.implicitWidth + Math.round(root.size * 0.7))
    implicitHeight: Math.round(root.size * 1.25) + root.lip
    radius: 5
    color: root.inked ? Theme.alpha(Theme.bg, 0.55) : Theme.edge

    Rectangle {
        x: 1
        y: 1
        width: parent.width - 2
        height: parent.height - 2 - root.lip
        radius: 4
        color: root.inked ? Theme.accent : Theme.bgAlt

        Text {
            id: text
            anchors.centerIn: parent
            text: root.key.toLowerCase()
            color: root.inked ? Theme.bg : Theme.fgDim
            font.family: Theme.themeMono
            font.pixelSize: Math.round(root.size * 0.8)
            renderType: Text.NativeRendering
        }
    }
}
