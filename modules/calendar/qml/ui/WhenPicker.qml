import QtQuick
import QtQuick.Layouts
import "root:/singletons"
import "root:/store"
import "root:/components"

Column {
    id: root

    property string label: ""
    property double value: Date.now()
    property bool showTime: true
    property bool readOnly: false
    property string open: ""
    property double month: root.monthOf(root.value)
    readonly property double first: root.addDays(root.month, -((new Date(root.month).getDay() + 6) % 7))
    readonly property int hour: new Date(root.value).getHours()
    readonly property int minute: new Date(root.value).getMinutes()
    readonly property real cell: (root.width - 20) / 7
    signal dayPicked(double day)
    signal timePicked(int mins)
    signal stepped(string part, int n)

    spacing: 4

    onOpenChanged: if (root.open === "date")
        root.month = root.monthOf(root.value)

    function midnight(ms: double): double {
        const d = new Date(ms);
        d.setHours(0, 0, 0, 0);
        return d.getTime();
    }

    function monthOf(ms: double): double {
        const d = new Date(ms);
        return new Date(d.getFullYear(), d.getMonth(), 1).getTime();
    }

    function addDays(ms: double, n: int): double {
        const d = new Date(ms);
        d.setDate(d.getDate() + n);
        return d.getTime();
    }

    function shift(n: int): void {
        const d = new Date(root.month);
        d.setMonth(d.getMonth() + n);
        root.month = d.getTime();
    }

    function toggle(part: string): void {
        if (!root.readOnly)
            root.open = root.open === part ? "" : part;
    }

    function pickDay(day: double): void {
        root.dayPicked(day);
        root.open = root.showTime ? "time" : "";
    }

    component Box: Rectangle {
        id: box

        property string text: ""
        property string glyph: ""
        property bool active: false
        signal tapped
        signal wheeled(int n)

        implicitHeight: 32
        radius: Style.r(9)
        color: box.active ? Style.picked : (boxHover.hovered && !root.readOnly ? Theme.bgAlt : Style.well)

        Behavior on color {
            ColorAnimation {
                duration: 140
            }
        }

        HoverHandler {
            id: boxHover
            cursorShape: root.readOnly ? Qt.ArrowCursor : Qt.PointingHandCursor
        }

        TapHandler {
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: box.tapped()
        }

        WheelHandler {
            enabled: !root.readOnly
            onWheel: event => box.wheeled(event.angleDelta.y > 0 ? 1 : -1)
        }

        Icon {
            id: boxIcon
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            text: box.glyph
            size: 16
            color: box.active ? Theme.accent : Style.muted
        }

        Text {
            x: 34
            width: parent.width - 44
            anchors.verticalCenter: parent.verticalCenter
            text: box.text
            elide: Text.ElideRight
            font.family: Style.family
            font.pixelSize: Style.body
            color: Style.text
        }
    }

    component Cell: Rectangle {
        id: cell

        property string text: ""
        property bool picked: false
        property bool marked: false
        property bool dim: false
        signal tapped

        radius: Style.r(9)
        color: cell.picked ? Theme.accent : (cellHover.hovered ? Style.hover : Style.clear)

        HoverHandler {
            id: cellHover
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            gesturePolicy: TapHandler.ReleaseWithinBounds
            onTapped: cell.tapped()
        }

        Text {
            anchors.centerIn: parent
            text: cell.text
            font.family: Style.family
            font.pixelSize: Style.small
            font.weight: cell.picked || cell.marked ? Font.DemiBold : Font.Normal
            color: cell.picked ? Style.onAccent : cell.marked ? Theme.accent : cell.dim ? Style.faint : Style.dim
        }
    }

    component Heading: Text {
        font.family: Style.family
        font.pixelSize: Style.tiny
        font.weight: Font.Medium
        color: Style.muted
    }

    Heading {
        visible: root.label
        text: root.label
    }

    RowLayout {
        width: root.width
        spacing: 8

        Box {
            Layout.fillWidth: true
            glyph: "calendar"
            text: Qt.formatDateTime(new Date(root.value), "ddd d MMM yyyy")
            active: root.open === "date"
            onTapped: root.toggle("date")
            onWheeled: n => root.stepped("date", n)
        }

        Box {
            visible: root.showTime
            Layout.preferredWidth: 96
            glyph: "clock-3"
            text: Qt.formatDateTime(new Date(root.value), "HH:mm")
            active: root.open === "time"
            onTapped: root.toggle("time")
            onWheeled: n => root.stepped("time", n)
        }
    }

    Rectangle {
        visible: root.open !== ""
        width: root.width
        height: visible ? (root.open === "date" ? days.implicitHeight : times.implicitHeight) + 20 : 0
        radius: Style.r(10)
        color: Style.well

        Column {
            id: days
            visible: root.open === "date"
            x: 10
            y: 10
            width: parent.width - 20

            RowLayout {
                width: parent.width
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    text: Qt.formatDateTime(new Date(root.month), "MMMM yyyy")
                    font.family: Style.family
                    font.pixelSize: Style.body
                    font.weight: Font.DemiBold
                    color: Style.text
                }

                TextButton {
                    implicitHeight: 28
                    text: "Today"
                    onActivated: root.pickDay(root.midnight(Date.now()))
                }

                IconButton {
                    glyph: "chevron-left"
                    onActivated: root.shift(-1)
                }

                IconButton {
                    glyph: "chevron-right"
                    onActivated: root.shift(1)
                }
            }

            Row {
                topPadding: 4

                Repeater {
                    model: ["M", "T", "W", "T", "F", "S", "S"]

                    Text {
                        required property string modelData
                        width: root.cell
                        height: 22
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: modelData
                        font.family: Style.family
                        font.pixelSize: Style.tiny
                        color: Style.faint
                    }
                }
            }

            Grid {
                columns: 7

                Repeater {
                    model: 42

                    Cell {
                        required property int index
                        readonly property double day: root.addDays(root.first, index)
                        width: root.cell
                        height: 30
                        text: new Date(day).getDate()
                        picked: day === root.midnight(root.value)
                        marked: day === root.midnight(Date.now())
                        dim: new Date(day).getMonth() !== new Date(root.month).getMonth()
                        onTapped: root.pickDay(day)
                    }
                }
            }
        }

        Column {
            id: times
            visible: root.open === "time"
            x: 10
            y: 10
            width: parent.width - 20
            spacing: 6

            Heading {
                text: "Hour"
            }

            Grid {
                columns: 8

                Repeater {
                    model: 24

                    Cell {
                        required property int index
                        width: times.width / 8
                        height: 30
                        text: String(index).padStart(2, "0")
                        picked: index === root.hour
                        onTapped: root.timePicked(index * 60 + root.minute)
                    }
                }
            }

            Heading {
                topPadding: 4
                text: "Minute"
            }

            Grid {
                columns: 7

                Repeater {
                    model: [0, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 59]

                    Cell {
                        required property int modelData
                        width: times.width / 7
                        height: 30
                        text: ":" + String(modelData).padStart(2, "0")
                        picked: modelData === root.minute
                        onTapped: {
                            root.timePicked(root.hour * 60 + modelData);
                            root.open = "";
                        }
                    }
                }
            }
        }
    }
}
