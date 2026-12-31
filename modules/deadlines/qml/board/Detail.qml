import QtQuick
import "root:/singletons"
import "root:/store"
import "root:/components"
import "root:/ui"
import "root:/data"

Rectangle {
    id: root

    property bool pinned: false
    readonly property var item: Board.current
    readonly property color tone: root.item ? Board.tone(root.item.due) : Style.muted
    readonly property var steps: root.item ? Board.progress(root.item) : ({ done: 0, total: 0 })

    radius: Style.r(14)
    color: Style.card

    Rectangle {
        z: 100
        anchors.fill: parent
        radius: parent.radius
        color: "transparent"
        border.width: 1
        border.color: Theme.border
    }

    component Markdown: Text {
        wrapMode: Text.Wrap
        textFormat: Text.MarkdownText
        font.family: Style.family
        font.pixelSize: Style.body
        color: Style.dim
        linkColor: Theme.info
        onLinkActivated: link => Board.openLink({ kind: "url", target: link })

        HoverHandler {
            cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor
        }
    }

    Column {
        id: top
        x: 24
        y: 22
        width: parent.width - 48
        spacing: 10

        Item {
            width: parent.width
            height: 28

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Chip {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.item ? root.item.course.toUpperCase() : ""
                    tint: Theme.named
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.item !== null && Board.inClass(root.item)
                    text: root.item ? root.item.kind.toUpperCase() : ""
                    font.family: Style.family
                    font.pixelSize: Style.tiny
                    font.weight: Font.Medium
                    color: Theme.kind
                }
            }

            IconButton {
                visible: !root.pinned
                anchors.right: parent.right
                glyph: "x"
                onActivated: Board.detail = false
            }
        }

        Text {
            width: parent.width
            text: root.item ? root.item.title : ""
            wrapMode: Text.Wrap
            font.family: Style.family
            font.pixelSize: Style.title
            font.weight: Font.DemiBold
            color: Style.text
        }

        Flow {
            width: parent.width
            spacing: 10

            Text {
                text: root.item ? Board.span(root.item) : ""
                font.family: Style.family
                font.pixelSize: Style.body
                color: Theme.time
            }

            Text {
                text: root.item ? Board.countdown(root.item) : ""
                font.family: Style.family
                font.pixelSize: Style.body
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
            visible: root.item && root.item.links.length > 0
            width: parent.width
            spacing: 6

            Repeater {
                model: root.item ? root.item.links : []

                LinkChip {
                    required property var modelData
                    link: modelData
                }
            }
        }

        Text {
            visible: !!root.item?.for
            width: parent.width
            text: root.item?.for ? "FOR " + root.item.for.title.toUpperCase() : ""
            elide: Text.ElideRight
            font.family: Style.family
            font.pixelSize: Style.tiny
            font.weight: Font.Medium
            color: Theme.kind
        }

        Flow {
            visible: !!root.item?.for
            width: parent.width
            spacing: 6

            Repeater {
                model: root.item?.for?.files ?? []

                LinkChip {
                    required property var modelData
                    link: modelData
                }
            }
        }

        Text {
            visible: (root.item?.files?.length ?? 0) > 0
            text: "FILES"
            font.family: Style.family
            font.pixelSize: Style.tiny
            font.weight: Font.Medium
            color: Theme.kind
        }

        Flow {
            visible: (root.item?.files?.length ?? 0) > 0
            width: parent.width
            spacing: 6

            Repeater {
                model: root.item?.files ?? []

                LinkChip {
                    required property var modelData
                    link: modelData
                }
            }
        }
    }

    Flickable {
        id: flick
        x: 24
        anchors.top: top.bottom
        anchors.topMargin: 18
        anchors.bottom: actions.top
        anchors.bottomMargin: 14
        width: parent.width - 48
        contentHeight: blocks.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: blocks
            width: flick.width
            spacing: 12

            Text {
                visible: root.item && root.item.blocks.length === 0
                width: parent.width
                text: "Nothing written yet"
                wrapMode: Text.Wrap
                font.family: Style.family
                font.pixelSize: Style.body
                color: Style.faint
            }

            Repeater {
                model: root.visible && root.item ? root.item.blocks : []

                Item {
                    id: block
                    required property var modelData
                    readonly property bool task: modelData.kind === "task"
                    readonly property bool ticked: task && Board.ticked(root.item, modelData)
                    readonly property bool figure: modelData.kind === "typst"
                    width: blocks.width
                    implicitHeight: task ? Math.max(box.height, taskText.implicitHeight) : figure ? drawn.height : prose.implicitHeight

                    Markdown {
                        id: prose
                        visible: !block.task && !block.figure
                        width: parent.width
                        text: block.modelData.kind === "text" ? block.modelData.md : ""
                    }

                    Image {
                        id: drawn
                        visible: block.figure
                        anchors.horizontalCenter: parent.horizontalCenter
                        source: block.figure ? "file://" + block.modelData.image : ""
                        width: Math.min(parent.width, sourceSize.width * Style.body / 40)
                        height: sourceSize.width > 0 ? width * sourceSize.height / sourceSize.width : 0
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                    }

                    Rectangle {
                        id: box
                        visible: block.task
                        y: 1
                        width: 18
                        height: 18
                        color: block.ticked ? Theme.success : boxHover.hovered ? Style.hover : Style.clear
                        border.width: block.ticked ? 0 : 1
                        border.color: boxHover.hovered ? Style.text : Style.muted

                        HoverHandler {
                            id: boxHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: Board.toggle(root.item, block.modelData)
                        }

                        Icon {
                            visible: block.ticked
                            anchors.centerIn: parent
                            text: "check"
                            size: 14
                            color: Style.onAccent
                        }
                    }

                    Column {
                        id: taskText
                        visible: block.task
                        x: 30
                        width: parent.width - 30
                        spacing: 4

                        Text {
                            width: parent.width
                            text: block.task ? block.modelData.text : ""
                            wrapMode: Text.Wrap
                            font.family: Style.family
                            font.pixelSize: Style.row
                            font.weight: Font.Medium
                            font.strikeout: block.ticked
                            color: block.ticked ? Style.muted : Style.text
                        }

                        Markdown {
                            visible: block.task && block.modelData.more !== ""
                            width: parent.width
                            text: block.task ? block.modelData.more : ""
                            color: block.ticked ? Style.faint : Style.dim
                        }
                    }
                }
            }
        }
    }

    Row {
        id: actions
        x: 24
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 20
        spacing: 8

        TextButton {
            text: "Open note"
            glyph: "notebook-pen"
            filled: true
            onActivated: Board.edit(root.item)
        }

        TextButton {
            text: "Mark done"
            glyph: "circle-check"
            onActivated: Board.done(root.item.file)
        }
    }
}
