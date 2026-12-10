import QtQuick
import "root:/singletons"
import "root:/store"
import "root:/components"
import "root:/data"

Item {
    id: root

    required property var lane
    readonly property var course: lane.course ?? null

    Column {
        id: head
        width: parent.width
        spacing: 10

        Item {
            width: parent.width
            height: 28

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.lane.title
                font.family: root.course ? Style.monoFamily : Style.family
                font.pixelSize: Style.row
                font.weight: Font.Bold
                color: Style.text
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                text: root.lane.deadlines.length + " open" + (root.course?.done ? ", " + root.course.done + " done" : "")
                font.family: Style.family
                font.pixelSize: Style.small
                color: Style.muted
            }
        }
    }

    Flickable {
        id: flick
        anchors.top: head.bottom
        anchors.topMargin: 12
        anchors.bottom: parent.bottom
        width: parent.width
        contentHeight: cards.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: cards
            width: flick.width
            spacing: 10

            Repeater {
                model: root.lane.deadlines

                Card {
                    required property var modelData
                    item: modelData
                    width: cards.width
                }
            }

            Column {
                id: notes
                width: parent.width
                topPadding: 14
                spacing: 2
                visible: !!root.course && (root.course.notes.length > 0 || root.course.file !== "")

                Text {
                    bottomPadding: 4
                    text: "Notes"
                    font.family: Style.family
                    font.pixelSize: Style.tiny
                    font.weight: Font.Medium
                    color: Style.muted
                }

                Repeater {
                    model: !root.course ? [] : (root.course.file ? [{ path: root.course.file, title: root.course.code.toUpperCase() + " overview", when: 0 }] : []).concat(root.course.notes)

                    Rectangle {
                        id: row
                        required property var modelData
                        width: notes.width
                        height: 28
                        color: rowHover.hovered ? Style.surfaceHover : "transparent"

                        HoverHandler {
                            id: rowHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: Board.openNote(row.modelData.path, root.course.home)
                        }

                        Icon {
                            x: 6
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.when ? (row.modelData.path.endsWith(".md") ? "description" : "public") : "menu_book"
                            size: 15
                            color: Style.muted
                        }

                        Text {
                            x: 30
                            width: parent.width - 36 - age.implicitWidth
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.title
                            elide: Text.ElideRight
                            font.family: Style.family
                            font.pixelSize: Style.body
                            color: rowHover.hovered ? Style.text : Style.dim
                        }

                        Text {
                            id: age
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.when ? Qt.formatDate(new Date(row.modelData.when), "d MMM") : ""
                            font.family: Style.family
                            font.pixelSize: Style.tiny
                            color: Style.faint
                        }
                    }
                }
            }
        }
    }
}
