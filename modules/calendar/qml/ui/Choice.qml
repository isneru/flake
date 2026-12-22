import QtQuick
import "root:/singletons"
import "root:/store"

Rectangle {
    id: root

    property alias text: label.text
    property bool on: false
    signal activated

    implicitWidth: label.implicitWidth + 20
    implicitHeight: 30
    radius: Style.r(8)
    color: root.on ? Style.picked : (hover.hovered && root.enabled ? Theme.bgAlt : Style.well)

    Behavior on color {
        ColorAnimation {
            duration: 140
        }
    }

    HoverHandler {
        id: hover
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    }

    TapHandler {
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.activated()
    }

    Text {
        id: label
        anchors.centerIn: parent
        font.family: Style.family
        font.pixelSize: Style.small
        font.weight: root.on ? Font.Medium : Font.Normal
        color: root.on ? Theme.accent : Style.dim
    }
}
