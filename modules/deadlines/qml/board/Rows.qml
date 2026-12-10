import QtQuick
import QtQuick.Layouts
import "root:/singletons"
import "root:/store"
import "root:/data"

ListView {
    id: root

    required property var items
    readonly property real codeW: Math.max(0, ...root.items.map(d => codeMetrics.advanceWidth(d.course.toUpperCase())))
    readonly property real whenW: Math.max(0, ...root.items.map(d => smallMetrics.advanceWidth(Board.hours(d))))
    readonly property real leftW: Math.max(0, ...root.items.map(d => strongMetrics.advanceWidth(Board.countdown(d))))

    model: root.items
    spacing: 4
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    function reveal(i: int): void {
        root.positionViewAtIndex(i, ListView.Contain);
    }

    FontMetrics {
        id: codeMetrics
        font.family: Style.monoFamily
        font.pixelSize: Style.small
        font.weight: Font.Bold
    }

    FontMetrics {
        id: smallMetrics
        font.family: Style.family
        font.pixelSize: Style.small
    }

    FontMetrics {
        id: strongMetrics
        font.family: Style.family
        font.pixelSize: Style.small
        font.weight: Font.Medium
    }

    delegate: Rectangle {
        id: row

        required property var modelData
        readonly property bool picked: Board.selected === modelData.file
        readonly property color tone: Board.tone(modelData.due)
        readonly property var steps: Board.progress(modelData)

        width: ListView.view.width
        height: 44
        color: row.picked ? Style.surfaceHover : hover.hovered ? Theme.alpha(Theme.bgAlt, 0.8) : Style.surface
        border.width: row.picked ? 1 : 0
        border.color: Theme.alpha(row.tone, 0.7)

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
                Board.select(row.modelData.file);
                Board.detail = true;
            }
            onDoubleTapped: Board.edit(row.modelData)
        }

        Rectangle {
            width: 3
            height: parent.height
            color: row.tone
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 14
            spacing: 14

            Text {
                Layout.preferredWidth: root.codeW
                text: row.modelData.course.toUpperCase()
                font: codeMetrics.font
                color: row.tone
            }

            Text {
                Layout.fillWidth: true
                text: row.modelData.title
                elide: Text.ElideRight
                font.family: Style.family
                font.pixelSize: Style.row
                font.weight: Font.DemiBold
                color: Style.text
            }

            Text {
                visible: Board.inClass(row.modelData) && row.width >= 720
                Layout.maximumWidth: 160
                text: Board.label(row.modelData)
                elide: Text.ElideRight
                font.family: Style.family
                font.pixelSize: Style.tiny
                font.weight: Font.Medium
                color: Theme.info
            }

            Item {
                visible: row.width >= 640
                Layout.preferredWidth: 110
                Layout.preferredHeight: 16

                Progress {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    visible: row.steps.total > 0
                    done: row.steps.done
                    total: row.steps.total
                    tint: row.tone
                }
            }

            Text {
                visible: row.width >= 480
                Layout.preferredWidth: root.whenW
                text: Board.hours(row.modelData)
                font: smallMetrics.font
                color: Style.muted
            }

            Text {
                Layout.preferredWidth: root.leftW
                horizontalAlignment: Text.AlignRight
                text: Board.countdown(row.modelData)
                font: strongMetrics.font
                color: row.tone
            }
        }
    }
}
