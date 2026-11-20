import QtQuick
import "root:/singletons"
import "root:/store"

Rectangle {
    id: root

    property var event: ({})
    readonly property bool selected: Cal.editing !== null && Cal.editing.key === root.event.key
    readonly property bool over: root.event.t <= Cal.now && !(root.event.allDay && root.event.t > Cal.midnight(Cal.now))

    opacity: root.event.pending ? 0.5 : (root.over && !root.selected ? 0.55 : 1)
    border.color: root.selected ? Theme.accent : "transparent"
    border.width: root.selected ? 2 : 0
    color: root.event.allDay ? Theme.alpha(root.event.tint, hover.hovered ? 0.36 : 0.24) : (hover.hovered ? Style.surfaceHover : "transparent")

    Behavior on color {
        ColorAnimation {
            duration: 140
        }
    }

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: Cal.open(root.event)
    }

    Rectangle {
        id: dot
        visible: !root.event.allDay
        x: 5
        anchors.verticalCenter: parent.verticalCenter
        width: 6
        height: 6
        color: root.event.tint
    }

    Text {
        anchors.left: root.event.allDay ? parent.left : dot.right
        anchors.leftMargin: 6
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        text: root.event.allDay ? root.event.title : `${Qt.formatDateTime(new Date(root.event.s), "HH:mm")} ${root.event.title}`
        elide: Text.ElideRight
        font.family: Style.family
        font.pixelSize: Style.small
        font.weight: root.event.allDay ? Font.Medium : Font.Normal
        color: Style.text
    }
}
