import QtQuick
import "root:/singletons"
import "root:/store"
import "root:/components"

Rectangle {
    id: root

    property string text: ""
    property string glyph: ""
    property bool filled: false
    property color tint: Style.dim
    signal activated

    implicitWidth: row.implicitWidth + 22
    implicitHeight: 34
    radius: Style.r(10)
    color: root.filled ? Theme.alpha(Theme.accent, hover.hovered ? 0.85 : 1) : (hover.hovered ? Theme.bgAlt : Style.well)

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
        onTapped: root.activated()
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6

        Icon {
            visible: root.glyph
            anchors.verticalCenter: parent.verticalCenter
            text: root.glyph
            size: 16
            color: root.filled ? Style.onAccent : root.tint
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            font.family: Style.family
            font.pixelSize: Style.body
            font.weight: Font.Medium
            color: root.filled ? Style.onAccent : (hover.hovered ? Style.text : root.tint)
        }
    }
}
