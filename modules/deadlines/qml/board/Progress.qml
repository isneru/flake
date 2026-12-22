import QtQuick
import "root:/singletons"
import "root:/components"
import "root:/store"

Row {
    id: root

    property int done: 0
    property int total: 0
    property color tint: Theme.accent

    spacing: 8

    Led {
        anchors.verticalCenter: parent.verticalCenter
        width: root.width - count.implicitWidth - root.spacing
        cell: 4
        rows: 2
        outline: false
        interactive: false
        glide: 180
        track: Theme.alpha(Style.muted, 0.25)
        segments: [{ start: 0, end: root.total ? root.done / root.total : 0, color: root.done === root.total ? Theme.success : root.tint, density: 0.6, gain: 1 }]
    }

    Text {
        id: count
        text: root.done + "/" + root.total
        font.family: Style.monoFamily
        font.pixelSize: Style.small
        color: Style.dim
    }
}
