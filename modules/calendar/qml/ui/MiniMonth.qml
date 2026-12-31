import QtQuick
import QtQuick.Layouts
import "root:/singletons"
import "root:/store"

Column {
    id: root

    property double month: Cal.monthOf(Cal.day)
    readonly property double first: Cal.monday(root.month)
    readonly property int gap: 4
    readonly property real cell: (width - 6 * gap) / 7

    function shift(n: int): void {
        const d = new Date(root.month);
        d.setMonth(d.getMonth() + n);
        root.month = d.getTime();
    }

    Connections {
        target: Cal
        function onDayChanged(): void {
            root.month = Cal.monthOf(Cal.day);
        }
    }

    spacing: 2

    RowLayout {
        width: root.width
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
        spacing: root.gap

        Repeater {
            model: ["M", "T", "W", "T", "F", "S", "S"]

            delegate: Text {
                required property string modelData
                width: root.cell
                height: 22
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: modelData
                font.family: Style.family
                font.pixelSize: Style.tiny
                color: Theme.kind
            }
        }
    }

    Grid {
        columns: 7
        spacing: root.gap

        Repeater {
            model: 42

            delegate: Rectangle {
                id: day

                required property int index
                readonly property double start: Cal.addDays(root.first, day.index)
                readonly property bool inMonth: new Date(day.start).getMonth() === new Date(root.month).getMonth()
                readonly property bool today: Cal.midnight(Cal.now) === day.start
                readonly property bool picked: Cal.view !== "agenda" && Cal.view !== "month" && day.start >= Cal.first && day.start < Cal.last
                readonly property bool busy: Cal.on(day.start).length > 0

                width: root.cell
                height: 28
                radius: Style.r(8)
                color: day.today ? Theme.accent : day.picked ? Style.picked : (hover.hovered ? Style.hover : Style.clear)

                HoverHandler {
                    id: hover
                    cursorShape: Qt.PointingHandCursor
                }

                TapHandler {
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: Cal.day = day.start
                }

                Text {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -1
                    text: new Date(day.start).getDate()
                    font.family: Style.family
                    font.pixelSize: Style.small
                    font.weight: day.today ? Font.DemiBold : Font.Normal
                    color: day.today ? Style.onAccent : (day.inMonth ? Style.dim : Style.faint)
                }

                Rectangle {
                    visible: day.busy
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 3
                    width: 3
                    height: 3
                    radius: Style.r(2)
                    color: day.today ? Style.onAccent : day.inMonth ? Style.muted : Style.faint
                }
            }
        }
    }
}
