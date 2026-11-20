import QtQuick
import "root:/singletons"

Item {
    id: root

    readonly property real day: 86400000
    property real now: Date.now()
    readonly property var source: PaletteSources.of("dltimeline")
    readonly property var items: source.deadlines.filter(d => d.state !== "unparsed").map(d => ({ file: d.file, title: d.title, course: d.course, due: source.dueTime(d.when) }))
        .filter(d => d.due > 0).sort((a, b) => a.due - b.due)
    readonly property real start: Math.min(now, ...items.map(d => d.due)) - day
    readonly property real last: Math.max(now + 14 * day, ...items.map(d => d.due))
    readonly property real end: last + (last - start) * 0.2
    readonly property int gutter: Math.round(Mode.barFont * 16)
    readonly property int lane: Mode.barFont + 14
    readonly property real plotW: width - gutter

    implicitHeight: items.length ? items.length * lane + axis.height + 16 : empty.implicitHeight

    function xAt(t) {
        return gutter + (t - start) / (end - start) * plotW;
    }
    function remaining(t) {
        const d = Math.round((t - now) / day);
        if (t < now)
            return d === 0 ? "due today, passed" : -d + (d === -1 ? " day late" : " days late");
        const h = Math.round((t - now) / 3600000);
        return h < 24 ? "in " + h + (h === 1 ? " hour" : " hours") : "in " + d + (d === 1 ? " day" : " days");
    }
    function tint(t) {
        return t < now || t - now < 3 * day ? Theme.error : t - now < 7 * day ? Theme.warning : Theme.accent;
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: root.now = Date.now()
    }

    component Label: Text {
        color: Theme.fg
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
        elide: Text.ElideRight
    }

    Label {
        id: empty
        visible: root.items.length === 0
        text: "No dated deadlines."
        color: Theme.fgMuted
    }

    Repeater {
        model: Math.ceil((root.end - root.start) / (7 * root.day)) + 1

        Rectangle {
            required property int index
            readonly property real t: {
                const d = new Date(root.start);
                d.setHours(0, 0, 0, 0);
                d.setDate(d.getDate() + ((8 - d.getDay()) % 7) + index * 7);
                return d.getTime();
            }
            visible: t <= root.end && root.items.length > 0
            x: Math.round(root.xAt(t))
            width: 1
            height: root.items.length * root.lane
            color: Theme.border

            Label {
                x: -width / 2
                y: parent.height + 6
                text: Qt.formatDateTime(new Date(parent.t), "d MMM")
                color: Theme.fgMuted
            }
        }
    }

    Rectangle {
        visible: root.items.length > 0
        x: Math.round(root.xAt(root.now))
        y: -4
        width: 2
        height: root.items.length * root.lane + 4
        color: Theme.fg

        Label {
            x: -width / 2
            y: parent.height + 6 + Mode.barFont + 4
            text: "now"
        }
    }

    Item {
        id: axis
        y: root.items.length * root.lane
        width: 1
        height: (Mode.barFont + 6) * 2 + 4
    }

    Repeater {
        model: root.items

        Item {
            required property var modelData
            required property int index
            readonly property bool picked: PaletteState.current?.key === modelData.file
            readonly property color tone: root.tint(modelData.due)
            y: index * root.lane
            width: root.width
            height: root.lane

            Rectangle {
                anchors.fill: parent
                visible: parent.picked
                color: Theme.bgAlt
            }

            Label {
                x: 8
                width: root.gutter - 24
                anchors.verticalCenter: parent.verticalCenter
                text: modelData.title + "  " + modelData.course
                color: parent.picked ? Theme.fg : Theme.fgDim
            }

            Rectangle {
                readonly property real a: root.xAt(Math.min(root.now, modelData.due))
                readonly property real b: root.xAt(Math.max(root.now, modelData.due))
                x: Math.round(a)
                width: Math.max(2, Math.round(b - a))
                height: 8
                anchors.verticalCenter: parent.verticalCenter
                color: Mode.alpha(parent.tone, modelData.due < root.now ? 0.5 : 0.35)
            }

            Rectangle {
                x: Math.round(root.xAt(modelData.due)) - 5
                anchors.verticalCenter: parent.verticalCenter
                width: 10
                height: 10
                color: parent.tone
            }

            Label {
                readonly property real at: root.xAt(modelData.due)
                readonly property bool flip: at + 14 + implicitWidth > root.width
                x: flip ? at - 14 - width : at + 14
                anchors.verticalCenter: parent.verticalCenter
                text: root.remaining(modelData.due)
                color: parent.tone
            }
        }
    }
}
