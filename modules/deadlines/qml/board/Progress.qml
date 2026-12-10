import QtQuick
import "root:/singletons"
import "root:/store"

Row {
    id: root

    property int done: 0
    property int total: 0
    property color tint: Theme.accent

    spacing: 8

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: root.width - count.implicitWidth - root.spacing
        height: 4
        color: Theme.alpha(Style.muted, 0.25)

        Rectangle {
            width: root.total ? parent.width * root.done / root.total : 0
            height: parent.height
            color: root.done === root.total ? Theme.success : root.tint

            Behavior on width {
                NumberAnimation {
                    duration: 180
                    easing.type: Easing.OutQuint
                }
            }
        }
    }

    Text {
        id: count
        text: root.done + "/" + root.total
        font.family: Style.monoFamily
        font.pixelSize: Style.small
        color: Style.dim
    }
}
