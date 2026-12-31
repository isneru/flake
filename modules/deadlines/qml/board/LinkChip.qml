import QtQuick
import "root:/singletons"
import "root:/store"
import "root:/data"

Rectangle {
    id: root

    required property var link

    implicitWidth: Math.min(label.implicitWidth, root.parent ? root.parent.width - 16 : label.implicitWidth) + 16
    implicitHeight: 24
    radius: Style.r(7)
    color: hover.hovered ? Theme.alpha(Theme.named, 0.24) : Theme.alpha(Theme.named, 0.13)

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: Board.openLink(root.link)
    }

    Text {
        id: label
        anchors.centerIn: parent
        width: Math.min(implicitWidth, root.width - 16)
        elide: Text.ElideMiddle
        text: root.link.label
        font.family: Style.monoFamily
        font.pixelSize: Style.small
        color: Theme.named
    }
}
