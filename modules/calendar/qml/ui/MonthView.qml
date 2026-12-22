import QtQuick
import "root:/singletons"
import "root:/store"

Item {
    id: root

    readonly property double month: Cal.monthOf(Cal.day)
    readonly property double first: Cal.monday(root.month)
    readonly property int weeks: {
        const end = new Date(root.month);
        end.setMonth(end.getMonth() + 1);
        return Math.ceil(Math.round((end.getTime() - root.first) / 86400000) / 7);
    }
    readonly property int header: 26
    readonly property real cellW: width / 7
    readonly property real cellH: (height - root.header) / root.weeks
    readonly property int chipH: 19
    readonly property int fits: Math.max(1, Math.floor((root.cellH - 28) / root.chipH))

    Repeater {
        model: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

        delegate: Text {
            required property string modelData
            required property int index

            x: index * root.cellW
            width: root.cellW
            height: root.header
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: modelData
            font.family: Style.family
            font.pixelSize: Style.small
            font.weight: Font.Medium
            color: Style.muted
        }
    }

    Repeater {
        model: root.weeks * 7

        delegate: Rectangle {
            id: cell

            required property int index
            readonly property double start: Cal.addDays(root.first, cell.index)
            readonly property bool inMonth: new Date(cell.start).getMonth() === new Date(root.month).getMonth()
            readonly property bool today: Cal.midnight(Cal.now) === cell.start
            readonly property var items: Cal.within(Cal.shown, cell.start, Cal.addDays(cell.start, 1)).sort((a, b) => (b.allDay - a.allDay) || a.s - b.s)
            readonly property int room: cell.items.length > root.fits ? root.fits - 1 : root.fits

            x: (cell.index % 7) * root.cellW
            y: root.header + Math.floor(cell.index / 7) * root.cellH
            width: root.cellW - 4
            height: root.cellH - 4
            radius: Style.r(10)
            color: cellHover.hovered ? Theme.alpha(Theme.bgAlt, 0.8) : (cell.inMonth ? Theme.alpha(Theme.bgAlt, 0.45) : Style.clear)

            HoverHandler {
                id: cellHover
            }

            TapHandler {
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: {
                    Cal.day = cell.start;
                    Cal.view = "day";
                }
            }

            Rectangle {
                x: 6
                y: 5
                width: Math.max(20, num.implicitWidth + 10)
                height: 20
                radius: Style.r(10)
                color: cell.today ? Theme.accent : Style.clear

                Text {
                    id: num
                    anchors.centerIn: parent
                    text: new Date(cell.start).getDate()
                    font.family: Style.family
                    font.pixelSize: Style.small
                    font.weight: cell.today ? Font.DemiBold : Font.Medium
                    color: cell.today ? Style.onAccent : (cell.inMonth ? Style.text : Style.faint)
                }
            }

            Repeater {
                model: cell.items.slice(0, cell.room)

                delegate: EventChip {
                    required property var modelData
                    required property int index
                    event: modelData
                    x: 3
                    y: 26 + index * root.chipH
                    width: cell.width - 6
                    height: root.chipH - 2
                }
            }

            Text {
                visible: cell.items.length > cell.room
                x: 9
                y: 26 + cell.room * root.chipH
                height: root.chipH - 2
                verticalAlignment: Text.AlignVCenter
                text: `+${cell.items.length - cell.room} more`
                font.family: Style.family
                font.pixelSize: Style.tiny
                color: Style.muted
            }
        }
    }
}
