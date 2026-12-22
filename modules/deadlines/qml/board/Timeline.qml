import QtQuick
import "root:/singletons"
import "root:/components"
import "root:/store"
import "root:/data"

Item {
    id: root

    readonly property real day: Board.day
    readonly property var items: Board.columns.reduce((all, c) => all.concat(c.deadlines.filter(d => d.due > 0).map(d => ({ file: d.file, title: d.label, course: c.code, due: d.due }))), [])
        .sort((a, b) => a.due - b.due)
    readonly property real start: Math.min(Board.now, ...items.map(d => d.due)) - root.day
    readonly property real last: Math.max(Board.now + 14 * root.day, ...items.map(d => d.due))
    readonly property real end: last
    readonly property real plotW: width - Math.max(0, ...items.map(d => root.labelWidth(d))) - 10
    readonly property int rowH: Style.small + 10
    readonly property var placed: root.place()
    readonly property int rows: Math.max(1, ...placed.map(p => p.row + 1))
    readonly property real trackY: rows * rowH + 10

    readonly property int cell: 5

    implicitHeight: trackY + 38
    visible: items.length > 0

    function labelWidth(d): real {
        return codeMetrics.advanceWidth(d.course.toUpperCase()) + 8 + titleMetrics.advanceWidth(d.title) + 10;
    }

    function snap(x: real): real {
        return Math.floor(x / root.cell) * root.cell;
    }

    function xAt(t: real): real {
        return (t - root.start) / (root.end - root.start) * root.plotW;
    }

    function place(): var {
        const done = [];
        for (const d of root.items) {
            const w = root.labelWidth(d);
            const at = root.xAt(d.due);
            const left = at + 5;
            let row = 0;
            while (!done.every(o => o.row === row ? left >= o.left + o.width + 8 : o.row > row ? !(at >= o.left - 4 && at <= o.left + o.width + 4) : true))
                row++;
            done.push(Object.assign({ at: at, row: row, left: left, width: w }, d));
        }
        return done;
    }

    FontMetrics {
        id: codeMetrics
        font.family: Style.monoFamily
        font.pixelSize: Style.small
        font.weight: Font.Bold
    }

    FontMetrics {
        id: titleMetrics
        font.family: Style.family
        font.pixelSize: Style.small
    }

    Led {
        y: root.trackY - root.cell
        width: parent.width
        cell: root.cell
        rows: 2
        outline: false
        interactive: false
        front: root.xAt(Board.now) / width
        heat: 1
        segments: [{ start: 0, end: root.xAt(Board.now) / width, color: Style.muted, density: 0.35, gain: 0.5 }].concat(root.placed.map(d => {
            const x = root.snap(d.at);
            const picked = Board.selected === d.file;
            return { start: x / width, end: (x + root.cell * 2) / width, color: Board.tone(d.due), density: 1, gain: picked ? 1 : 0.8 };
        }))
    }

    Repeater {
        model: Math.ceil((root.end - root.start) / (7 * root.day)) + 1

        Item {
            required property int index
            readonly property real t: {
                const d = new Date(root.start);
                d.setHours(0, 0, 0, 0);
                d.setDate(d.getDate() + ((8 - d.getDay()) % 7) + index * 7);
                return d.getTime();
            }
            visible: t <= root.end + 3 * root.day
            x: Math.round(root.xAt(t))
            y: root.trackY

            Rectangle {
                x: root.snap(parent.x) - parent.x
                y: root.cell + 3
                width: 3
                height: 3
                color: Style.muted
            }

            Text {
                x: -width / 2
                y: 14
                visible: parent.x - width / 2 >= 0 && Math.abs(parent.x - root.xAt(Board.now)) > width / 2 + 20
                text: Qt.formatDate(new Date(parent.t), "d MMM")
                font.family: Style.family
                font.pixelSize: Style.tiny
                color: Style.faint
            }
        }
    }

    Item {
        x: Math.round(root.xAt(Board.now))
        y: root.trackY

        Text {
            x: -width / 2
            y: 14
            text: "now"
            font.family: Style.family
            font.pixelSize: Style.tiny
            font.weight: Font.Medium
            color: Style.text
        }
    }

    Repeater {
        model: root.placed

        Item {
            id: stem
            required property var modelData
            readonly property bool picked: Board.selected === modelData.file
            readonly property color tone: Board.tone(modelData.due)

            Repeater {
                model: Math.max(0, Math.floor((root.trackY - root.cell - (stem.modelData.row * root.rowH + root.rowH / 2)) / root.cell))

                Rectangle {
                    required property int index
                    x: root.snap(stem.modelData.at)
                    y: root.trackY - root.cell - (index + 1) * root.cell
                    width: 3
                    height: 3
                    color: Theme.alpha(stem.tone, stem.picked ? 0.9 : 0.4)
                }
            }
        }
    }

    Repeater {
        model: root.placed

        Rectangle {
            id: mark
            required property var modelData
            readonly property bool picked: Board.selected === modelData.file
            readonly property color tone: Board.tone(modelData.due)
            x: Math.round(modelData.left)
            y: modelData.row * root.rowH
            width: label.implicitWidth + 14
            height: root.rowH - 2
            radius: Style.r(6)
            color: Style.card

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: mark.picked ? Theme.alpha(mark.tone, 0.22) : hover.hovered ? Theme.bgAlt : Style.well
            }

            HoverHandler {
                id: hover
                cursorShape: Qt.PointingHandCursor
            }

            TapHandler {
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: {
                    Board.select(mark.modelData.file);
                    Board.detail = true;
                }
            }

            Row {
                id: label
                x: 5
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Text {
                    text: mark.modelData.course.toUpperCase()
                    font: codeMetrics.font
                    color: mark.tone
                }

                Text {
                    text: mark.modelData.title
                    font: titleMetrics.font
                    color: mark.picked || hover.hovered ? Style.text : Style.dim
                }
            }
        }
    }
}
