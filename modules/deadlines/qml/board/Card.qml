import QtQuick
import "root:/singletons"
import "root:/store"
import "root:/data"

Rectangle {
    id: root

    required property var item
    readonly property bool picked: Board.selected === root.item.file
    readonly property color tone: Board.tone(root.item.due)
    readonly property var steps: Board.progress(root.item)

    implicitHeight: body.implicitHeight + 24
    color: root.picked ? Style.surfaceHover : hover.hovered ? Theme.alpha(Theme.bgAlt, 0.8) : Style.surface
    border.width: root.picked ? 1 : 0
    border.color: Theme.alpha(root.tone, 0.7)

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
        onTapped: {
            Board.select(root.item.file);
            Board.detail = true;
        }
        onDoubleTapped: Board.edit(root.item)
    }

    Rectangle {
        width: 3
        height: parent.height
        color: root.tone
    }

    Column {
        id: body
        x: 16
        y: 12
        width: parent.width - 30
        spacing: 8

        Row {
            visible: Board.view !== "course" || Board.inClass(root.item)
            spacing: 8

            Text {
                visible: Board.view !== "course"
                text: root.item.course.toUpperCase()
                font.family: Style.monoFamily
                font.pixelSize: Style.tiny
                font.weight: Font.Bold
                color: root.tone
            }

            Text {
                visible: Board.inClass(root.item)
                text: Board.label(root.item)
                font.family: Style.family
                font.pixelSize: Style.tiny
                font.weight: Font.Medium
                color: Theme.info
            }
        }

        Text {
            width: parent.width
            text: root.item.title
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
            font.family: Style.family
            font.pixelSize: Style.row
            font.weight: Font.DemiBold
            color: Style.text
        }

        Item {
            width: parent.width
            height: due.implicitHeight

            Text {
                id: due
                width: Math.min(implicitWidth, parent.width - left.implicitWidth - 10)
                text: Board.hours(root.item)
                elide: Text.ElideRight
                font.family: Style.family
                font.pixelSize: Style.small
                color: Style.muted
            }

            Text {
                id: left
                anchors.right: parent.right
                text: Board.countdown(root.item)
                font.family: Style.family
                font.pixelSize: Style.small
                font.weight: Font.Medium
                color: root.tone
            }
        }

        Progress {
            visible: root.steps.total > 0
            width: parent.width
            done: root.steps.done
            total: root.steps.total
            tint: root.tone
        }

        Flow {
            visible: root.item.links.length > 0
            width: parent.width
            spacing: 6

            Repeater {
                model: root.item.links

                LinkChip {
                    required property var modelData
                    link: modelData
                }
            }
        }

        Text {
            visible: root.steps.total === 0 && root.item.blocks.length === 0
            text: "empty note"
            font.family: Style.family
            font.pixelSize: Style.tiny
            color: Style.faint
        }
    }
}
