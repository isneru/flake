import QtQuick
import "root:/singletons"

Column {
    id: root

    property bool loading: false
    property int count: 6
    property bool face: false
    property int lines: 2
    property real rowHeight: 56
    property bool due: false

    readonly property bool shown: root.loading && root.due

    visible: root.shown
    spacing: 6

    onLoadingChanged: root.due = false

    Timer {
        interval: 150
        running: root.loading
        onTriggered: root.due = true
    }

    SequentialAnimation on opacity {
        running: root.shown && root.Window.visibility !== Window.Hidden
        loops: Animation.Infinite

        NumberAnimation {
            from: 1
            to: 0.45
            duration: 700
            easing.type: Easing.InOutSine
        }

        NumberAnimation {
            from: 0.45
            to: 1
            duration: 700
            easing.type: Easing.InOutSine
        }
    }

    Repeater {
        model: root.shown ? root.count : 0

        Item {
            id: row

            required property int index
            readonly property real room: width - bars.x - 16

            width: root.width
            height: root.rowHeight

            Rectangle {
                visible: root.face
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 36
                height: 36
                radius: 12
                color: Theme.alpha(Theme.fg, 0.08)
            }

            Column {
                id: bars
                x: root.face ? 60 : 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 9

                Rectangle {
                    width: row.room * [0.52, 0.38, 0.61, 0.45, 0.57, 0.34][row.index % 6]
                    height: 10
                    radius: 5
                    color: Theme.alpha(Theme.fg, 0.1)
                }

                Rectangle {
                    visible: root.lines > 1
                    width: row.room * [0.78, 0.9, 0.66, 0.84, 0.72, 0.88][row.index % 6]
                    height: 8
                    radius: 4
                    color: Theme.alpha(Theme.fg, 0.06)
                }
            }
        }
    }
}
