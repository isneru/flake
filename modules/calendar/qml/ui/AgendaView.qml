import QtQuick
import Quickshell
import "root:/singletons"
import "root:/components"
import "root:/store"

Item {
    id: root

    readonly property var rows: {
        const out = [];
        let head = -1;
        for (const e of Cal.shown.filter(x => x.t > Cal.day || (x.t === x.s && x.s >= Cal.day)).sort((a, b) => Math.max(a.s, Cal.day) - Math.max(b.s, Cal.day) || (b.allDay - a.allDay) || a.s - b.s)) {
            const day = Cal.midnight(Math.max(e.s, Cal.day));
            if (day !== head) {
                head = day;
                out.push({
                    key: `day/${day}`,
                    head: true,
                    day: day,
                    e: null
                });
            }
            out.push({
                key: `${e.key}/${e.s}`,
                head: false,
                day: day,
                e: e
            });
        }
        return out;
    }
    readonly property Flickable list: view

    Item {
        anchors.fill: parent
        visible: !root.rows.length

        Skeleton {
            width: parent.width
            rowHeight: 50
            loading: !Cal.ready
        }

        Empty {
            anchors.centerIn: parent
            visible: Cal.ready
            glyph: "calendar-check"
            title: "Nothing coming up"
        }
    }

    ListView {
        id: view

        anchors.fill: parent
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: ScriptModel {
            values: root.rows
            objectProp: "key"
        }

        Connections {
            target: Cal
            function onDayChanged(): void {
                Qt.callLater(view.positionViewAtBeginning);
            }
        }

        delegate: Item {
            id: row

            required property var modelData
            readonly property bool today: row.modelData.day === Cal.midnight(Cal.now)

            width: ListView.view.width
            height: row.modelData.head ? 44 : 50

            Text {
                visible: row.modelData.head
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                text: Qt.formatDateTime(new Date(row.modelData.day), "dddd, d MMMM") + (row.today ? " - today" : "")
                font.family: Style.family
                font.pixelSize: Style.row
                font.weight: Font.DemiBold
                color: row.today ? Theme.accent : Style.text
            }

            Rectangle {
                visible: !row.modelData.head
                anchors.fill: parent
                anchors.topMargin: 2
                readonly property bool selected: row.modelData.e !== null && Cal.editing !== null && Cal.editing.key === row.modelData.e.key

                opacity: row.modelData.e && row.modelData.e.pending ? 0.5 : 1
                radius: Style.r(9)
                color: selected ? Style.picked : (hover.hovered ? Style.hover : Style.clear)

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
                    onTapped: Cal.open(row.modelData.e)
                }

                Text {
                    id: time
                    x: 10
                    width: 110
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.e ? Cal.span(row.modelData.e) : ""
                    font.family: Style.monoFamily
                    font.pixelSize: Style.small
                    color: Theme.time
                }

                Rectangle {
                    id: bar
                    anchors.left: time.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: parent.height - 14
                    radius: 1.5
                    color: row.modelData.e ? row.modelData.e.tint : Style.clear
                }

                Column {
                    anchors.left: bar.right
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        width: parent.width
                        text: row.modelData.e ? row.modelData.e.title : ""
                        elide: Text.ElideRight
                        font.family: Style.family
                        font.pixelSize: Style.body
                        font.weight: Font.Medium
                        color: Style.text
                    }

                    Text {
                        width: parent.width
                        text: row.modelData.e ? [row.modelData.e.location, row.modelData.e.calendar].filter(s => s).join(" - ") : ""
                        elide: Text.ElideRight
                        font.family: Style.family
                        font.pixelSize: Style.small
                        color: Theme.named
                    }
                }
            }
        }
    }
}
