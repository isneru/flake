import QtQuick
import "root:/singletons"
import "root:/components"
import "root:/store"

Item {
    id: root

    property int days: 7
    property Item editor: null

    property int sweepIndex: -1
    property double sweepA: 0
    property double sweepB: 0

    readonly property var active: root.editor && root.editor.source ? root.editor.source : null
    readonly property string activeKey: root.active ? root.active.key : ""
    readonly property color activeTint: root.active ? Cal.palette[Math.max(0, Cal.calendars.findIndex(c => c.id === root.editor.calendarId)) % Cal.palette.length] : Theme.accent
    readonly property bool movable: root.active !== null && root.editor.editable && !root.editor.allDay
    readonly property var working: {
        if (!root.active || root.editor.allDay)
            return [];
        const s = root.editor.s;
        const t = Math.max(root.editor.t, s);
        const out = [];
        for (let i = 0; i < root.days; i++) {
            const start = Cal.addDays(root.first, i);
            const end = Cal.addDays(start, 1);
            if (s < end && (t > start || (t === s && s >= start))) {
                const a = Math.max(s, start);
                out.push({
                    index: i,
                    a: a,
                    b: Math.max(a, Math.min(t, end)),
                    last: t <= end
                });
            }
        }
        return out;
    }

    readonly property double first: root.days === 1 ? Cal.day : Cal.monday(Cal.day)
    readonly property double last: Cal.addDays(root.first, root.days)
    readonly property var span: root.visible ? Cal.within(Cal.shown, root.first, root.last) : []
    readonly property var timed: root.span.filter(e => !e.allDay)
    readonly property var allDay: root.span.filter(e => e.allDay)
    readonly property int strip: Math.min(3, Math.max(0, ...root.starts().map(d => Cal.within(root.allDay, d, Cal.addDays(d, 1)).length)))

    readonly property int gutter: 52
    readonly property int header: 30
    readonly property int hourH: 64
    readonly property int chipH: 20
    readonly property int slim: 64
    readonly property var widths: {
        const need = root.starts().map(d => Cal.within(root.span, d, Cal.addDays(d, 1)).length ? Math.max(1, ...root.segments(d).map(s => s.lanes)) : 0);
        const lanes = need.reduce((a, b) => a + b, 0);
        const free = root.width - root.gutter;
        if (root.days === 1 || lanes === 0)
            return need.map(() => free / root.days);
        const lane = (free - need.filter(n => !n).length * root.slim) / lanes;
        return need.map(n => n ? n * lane : root.slim);
    }
    readonly property var lefts: root.widths.reduce((acc, w, i) => acc.concat([acc[i] + w]), [root.gutter])
    readonly property Flickable list: flick

    function starts(): var {
        const out = [];
        for (let i = 0; i < root.days; i++)
            out.push(Cal.addDays(root.first, i));
        return out;
    }

    function lanes(list): var {
        const out = [];
        let group = [];
        let groupEnd = 0;
        const close = () => group.forEach(item => item.lanes = Math.max(...group.map(g => g.lane)) + 1);
        for (const e of list) {
            if (e.a >= groupEnd) {
                close();
                group = [];
            }
            const taken = group.filter(g => g.z > e.a).map(g => g.lane);
            let lane = 0;
            while (taken.includes(lane))
                lane++;
            const item = Object.assign({}, e, {
                lane: lane,
                lanes: 1
            });
            group.push(item);
            out.push(item);
            groupEnd = Math.max(groupEnd, e.z);
        }
        close();
        return out;
    }

    function segments(start: double): var {
        const end = Cal.addDays(start, 1);
        return root.lanes(Cal.within(root.timed, start, end).map(e => {
            const a = Math.max(e.s, start);
            const b = Math.max(a, Math.min(e.t, end));
            return Object.assign({}, e, {
                a: a,
                b: b,
                z: Math.max(b, a + 1800000)
            });
        }).sort((x, y) => x.a - y.a || y.z - x.z));
    }

    function slotAt(start: double, y: real): double {
        const d = new Date(start);
        d.setMinutes(Math.floor(y / root.hourH * 2) * 30);
        return d.getTime();
    }

    function quarter(start: double, y: real, up: bool): double {
        const q = Math.max(0, Math.min(96, y / root.hourH * 4));
        const d = new Date(start);
        d.setMinutes((up ? Math.ceil(q) : Math.floor(q)) * 15);
        return d.getTime();
    }

    function rectOf(seg): var {
        return {
            x: root.lefts[seg.index] + 5,
            y: Cal.hourOf(seg.a) * root.hourH + 2,
            w: root.widths[seg.index] - 10,
            h: Math.max(20, (seg.b - seg.a) / 3600000 * root.hourH - 4)
        };
    }

    function hit(x: real, y: real): string {
        if (!root.movable)
            return "";
        for (const seg of root.working) {
            const r = root.rectOf(seg);
            if (x >= r.x && x <= r.x + r.w && y >= r.y && y <= r.y + r.h)
                return seg.last && !root.editor.note && y >= r.y + r.h - 8 ? "resize" : "move";
        }
        return "";
    }

    function column(x: real): int {
        return Math.max(0, Math.min(root.days - 1, root.lefts.filter(l => l <= x).length - 1));
    }

    function home(): void {
        const hour = Cal.now >= root.first && Cal.now < root.last ? Math.max(7, Cal.hourOf(Cal.now) - 3) : 7;
        flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, hour * root.hourH));
    }

    onFirstChanged: root.home()
    Component.onCompleted: Qt.callLater(root.home)

    Repeater {
        model: root.days

        delegate: Item {
            id: head

            required property int index
            readonly property double start: Cal.addDays(root.first, head.index)
            readonly property bool today: Cal.midnight(Cal.now) === head.start

            x: root.lefts[head.index]
            width: root.widths[head.index]
            height: root.header

            HoverHandler {
                id: headHover
                cursorShape: root.days > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
            }

            TapHandler {
                enabled: root.days > 1
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: {
                    Cal.day = head.start;
                    Cal.view = "day";
                }
            }

            Text {
                anchors.centerIn: parent
                text: Qt.formatDateTime(new Date(head.start), root.days === 1 ? "dddd d" : "ddd d")
                font.family: Style.family
                font.pixelSize: Style.small
                font.weight: head.today ? Font.DemiBold : Font.Medium
                color: head.today ? Theme.accent : (headHover.hovered && root.days > 1 ? Style.text : Style.muted)
            }
        }
    }

    Item {
        id: allDayRow

        y: root.header
        width: root.width
        height: root.strip ? root.strip * (root.chipH + 2) + 6 : 0

        Text {
            visible: root.strip > 0
            y: 3
            width: root.gutter - 8
            horizontalAlignment: Text.AlignRight
            text: "all day"
            font.family: Style.family
            font.pixelSize: Style.tiny
            color: Style.faint
        }

        Repeater {
            model: root.days

            delegate: Item {
                id: cell

                required property int index
                readonly property double start: Cal.addDays(root.first, cell.index)
                readonly property var items: Cal.within(root.allDay, cell.start, Cal.addDays(cell.start, 1))

                x: root.lefts[cell.index]
                width: root.widths[cell.index]
                height: allDayRow.height

                Repeater {
                    model: cell.items.length > root.strip ? cell.items.slice(0, root.strip - 1) : cell.items

                    delegate: EventChip {
                        required property var modelData
                        required property int index
                        event: modelData
                        x: 3
                        y: 3 + index * (root.chipH + 2)
                        width: cell.width - 6
                        height: root.chipH
                    }
                }

                Text {
                    visible: cell.items.length > root.strip
                    x: 9
                    y: 3 + (root.strip - 1) * (root.chipH + 2)
                    height: root.chipH
                    verticalAlignment: Text.AlignVCenter
                    text: `+${cell.items.length - root.strip + 1} more`
                    font.family: Style.family
                    font.pixelSize: Style.tiny
                    color: Theme.number

                    TapHandler {
                        onTapped: {
                            Cal.day = cell.start;
                            Cal.view = "day";
                        }
                    }
                }
            }
        }
    }


    Flickable {
        id: flick

        y: allDayRow.y + allDayRow.height + 1
        width: root.width
        height: root.height - y
        contentHeight: 24 * root.hourH + 12
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Item {
            y: 6
            width: flick.width
            height: 24 * root.hourH

            Repeater {
                model: 25

                delegate: Item {
                    required property int index

                    y: index * root.hourH
                    width: parent.width

                    Text {
                        visible: index > 0 && index < 24
                        anchors.verticalCenter: parent.top
                        width: root.gutter - 10
                        horizontalAlignment: Text.AlignRight
                        text: String(index).padStart(2, "0") + ":00"
                        font.family: Style.monoFamily
                        font.pixelSize: Style.tiny
                        color: Theme.time
                    }

                    Rectangle {
                        x: root.gutter
                        width: parent.width - root.gutter
                        height: 1
                        color: Theme.alpha(Theme.border, 0.6)
                    }
                }
            }

            Repeater {
                model: root.days

                delegate: Item {
                    id: day

                    required property int index
                    readonly property double start: Cal.addDays(root.first, day.index)
                    readonly property bool today: Cal.midnight(Cal.now) === day.start

                    x: root.lefts[day.index]
                    width: root.widths[day.index]
                    height: parent.height

                    Rectangle {
                        anchors.fill: parent
                        color: day.today ? Theme.alpha(Theme.accent, 0.05) : "transparent"
                    }

                    Rectangle {
                        width: 1
                        height: parent.height
                        color: Theme.alpha(Theme.border, 0.6)
                    }

                    MouseArea {
                        property real pressY: 0
                        property bool moved: false

                        anchors.fill: parent
                        preventStealing: true
                        onPressed: mouse => {
                            pressY = mouse.y;
                            moved = false;
                        }
                        onPositionChanged: mouse => {
                            if (!moved && Math.abs(mouse.y - pressY) < 6)
                                return;
                            moved = true;
                            root.sweepIndex = day.index;
                            root.sweepA = root.quarter(day.start, Math.min(pressY, mouse.y), false);
                            root.sweepB = Math.max(root.sweepA + 900000, root.quarter(day.start, Math.max(pressY, mouse.y), true));
                        }
                        onReleased: {
                            if (moved) {
                                Cal.draft(root.sweepA, root.sweepB, false);
                            } else if (Cal.editing) {
                                Cal.editing = null;
                            } else {
                                const s = root.slotAt(day.start, pressY);
                                Cal.draft(s, s + 3600000, false);
                            }
                            root.sweepIndex = -1;
                        }
                        onCanceled: root.sweepIndex = -1
                    }

                    Led {
                        visible: day.today
                        y: Math.round(Cal.hourOf(Cal.now) * root.hourH) - 1
                        width: parent.width
                        z: 2
                        rows: 1
                        outline: false
                        interactive: false
                        segments: [{ start: 0, end: 1, color: Theme.error, density: 1, gain: 1 }]
                    }

                    Repeater {
                        model: root.segments(day.start).filter(e => e.key !== root.activeKey)

                        delegate: Rectangle {
                            id: block

                            required property var modelData
                            readonly property real laneW: (day.width - 10) / block.modelData.lanes
                            readonly property bool over: block.modelData.t <= Cal.now
                            readonly property string label: fullTitle.advanceWidth <= block.width - 17 ? block.modelData.title : (block.modelData.short || block.modelData.title)

                            x: 5 + block.modelData.lane * block.laneW
                            y: Cal.hourOf(block.modelData.a) * root.hourH + 2
                            width: block.laneW - (block.modelData.lane < block.modelData.lanes - 1 ? 6 : 0)
                            height: Math.max(20, (block.modelData.b - block.modelData.a) / 3600000 * root.hourH - 4)
                            clip: true
                            radius: Style.r(8)
                            opacity: block.modelData.pending ? 0.5 : (block.over ? 0.55 : 1)
                            color: Qt.tint(Theme.bgAlt, Theme.alpha(Qt.lighter(block.modelData.tint, 1), blockHover.hovered ? 0.5 : 0.38))

                            Behavior on color {
                                ColorAnimation {
                                    duration: 140
                                }
                            }

                            HoverHandler {
                                id: blockHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: Cal.open(block.modelData)
                            }

                            TextMetrics {
                                id: fullTitle
                                text: block.modelData.title
                                font.family: Style.family
                                font.pixelSize: Style.body
                                font.weight: Font.DemiBold
                            }

                            Column {
                                anchors.fill: parent
                                anchors.leftMargin: 9
                                anchors.rightMargin: 6
                                anchors.topMargin: block.height < 30 ? 3 : 7
                                spacing: 1

                                Text {
                                    width: parent.width
                                    text: block.height < 36 ? `${block.label}  ${Qt.formatDateTime(new Date(block.modelData.s), "HH:mm")}` : block.label
                                    elide: Text.ElideRight
                                    font.family: Style.family
                                    font.pixelSize: Style.body
                                    font.weight: Font.DemiBold
                                    color: Style.text
                                }

                                Text {
                                    visible: block.height >= 36
                                    width: parent.width
                                    text: Cal.span(block.modelData)
                                    elide: Text.ElideRight
                                    font.family: Style.family
                                    font.pixelSize: Style.small
                                    color: Qt.tint(Style.dim, Theme.alpha(Qt.lighter(block.modelData.tint, 1), 0.45))
                                }

                                Text {
                                    visible: block.height >= 56 && block.modelData.location
                                    width: parent.width
                                    text: block.modelData.location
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
            Item {
                anchors.fill: parent
                z: 5

                Rectangle {
                    visible: root.sweepIndex >= 0
                    x: root.lefts[Math.max(0, root.sweepIndex)] + 5
                    y: Cal.hourOf(root.sweepA) * root.hourH + 2
                    width: root.widths[Math.max(0, root.sweepIndex)] - 10
                    height: (root.sweepB - root.sweepA) / 3600000 * root.hourH - 4
                    radius: Style.r(8)
                    color: Theme.alpha(Theme.accent, 0.3)

                    Text {
                        x: 8
                        y: 4
                        width: parent.width - 12
                        text: `${Qt.formatDateTime(new Date(root.sweepA), "HH:mm")} - ${Qt.formatDateTime(new Date(root.sweepB), "HH:mm")}`
                        elide: Text.ElideRight
                        font.family: Style.family
                        font.pixelSize: Style.small
                        font.weight: Font.DemiBold
                        color: Style.text
                    }
                }

                Repeater {
                    model: root.working

                    delegate: Item {
                        id: ghost

                        required property var modelData
                        readonly property var r: root.rectOf(ghost.modelData)

                        x: ghost.r.x
                        y: ghost.r.y
                        width: ghost.r.w
                        height: ghost.r.h

                        Rectangle {
                            x: 2
                            y: 3
                            width: parent.width
                            height: parent.height
                            radius: Style.r(8)
                            color: Theme.alpha(Theme.bgDim, 0.6)
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: Style.r(8)
                            color: root.activeTint
                            border.color: Theme.edge
                            border.width: 1
                            clip: true

                            HoverHandler {
                                cursorShape: root.movable ? Qt.OpenHandCursor : Qt.ArrowCursor
                            }

                            Column {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 6
                                anchors.topMargin: ghost.height < 30 ? 2 : 5
                                spacing: 1

                                Text {
                                    width: parent.width
                                    text: (root.editor.title || "(No title)") + (ghost.height < 36 ? `  ${Qt.formatDateTime(new Date(root.editor.s), "HH:mm")}` : "")
                                    elide: Text.ElideRight
                                    font.family: Style.family
                                    font.pixelSize: Style.body
                                    font.weight: Font.DemiBold
                                    color: Style.onAccent
                                }

                                Text {
                                    visible: ghost.height >= 36
                                    width: parent.width
                                    text: root.editor.t > root.editor.s ? `${Qt.formatDateTime(new Date(root.editor.s), "HH:mm")} - ${Qt.formatDateTime(new Date(root.editor.t), "HH:mm")}` : Qt.formatDateTime(new Date(root.editor.s), "HH:mm")
                                    elide: Text.ElideRight
                                    font.family: Style.family
                                    font.pixelSize: Style.small
                                    color: Theme.alpha(Style.onAccent, 0.75)
                                }
                            }

                            Item {
                                visible: ghost.modelData.last && root.movable && !root.editor.note
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: 8

                                HoverHandler {
                                    cursorShape: Qt.SizeVerCursor
                                }

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 18
                                    height: 2
                                    color: Theme.alpha(Style.onAccent, 0.6)
                                }
                            }
                        }
                    }
                }

                MouseArea {
                    property string mode: ""
                    property real pressX: 0
                    property real pressY: 0
                    property double fromS: 0
                    property double fromT: 0

                    anchors.fill: parent
                    preventStealing: true
                    cursorShape: mode === "resize" ? Qt.SizeVerCursor : mode === "move" ? Qt.ClosedHandCursor : undefined
                    onPressed: mouse => {
                        mode = root.hit(mouse.x, mouse.y);
                        if (!mode) {
                            mouse.accepted = false;
                            return;
                        }
                        pressX = mouse.x;
                        pressY = mouse.y;
                        fromS = root.editor.s;
                        fromT = root.editor.t;
                    }
                    onPositionChanged: mouse => {
                        if (!mode)
                            return;
                        const dy = (mouse.y - pressY) / root.hourH * 3600000;
                        const snap = ms => Math.round(ms / 900000) * 900000;
                        if (mode === "resize") {
                            root.editor.t = Math.max(root.editor.s + 900000, snap(fromT + dy));
                        } else {
                            const s = snap(Cal.addDays(fromS, root.column(mouse.x) - root.column(pressX)) + dy);
                            root.editor.s = s;
                            root.editor.t = s + (fromT - fromS);
                        }
                    }
                    onReleased: mode = ""
                    onCanceled: mode = ""
                }
            }
        }
    }
}
