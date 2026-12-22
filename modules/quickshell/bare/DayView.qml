import QtQuick
import "root:/singletons"
import "root:/components"

Column {
    id: root

    readonly property int hour: 3600000
    readonly property double now: Agenda.now
    readonly property double day: new Date(new Date(now).setHours(0, 0, 0, 0)).getTime()
    readonly property var events: Agenda.events
        .map(e => ({ e: e, s: new Date(e.start).getTime(), t: Math.max(new Date(e.end).getTime(), new Date(e.start).getTime() + 900000) }))
        .filter(x => !x.e.allDay && x.t > day && x.s < day + 24 * hour)
        .sort((a, b) => a.s - b.s)
    readonly property double from: Math.max(day, Math.min(day + 8 * hour, ...events.map(x => Math.floor(x.s / hour) * hour)))
    readonly property double to: Math.min(day + 24 * hour, Math.max(day + 22 * hour, ...events.map(x => Math.ceil(x.t / hour) * hour)))
    readonly property var tones: [Theme.ansiBlue, Theme.ansiGreen, Theme.ansiMagenta, Theme.ansiCyan, Theme.ansiYellow, Theme.ansiRed]
    readonly property var picked: events.find(x => x.e.id === led.hot) ?? null
    readonly property var current: events.find(x => x.s <= now && x.t > now) ?? null
    readonly property var next: events.find(x => x.s > now) ?? null

    spacing: 8

    function frac(t) {
        return Math.max(0, Math.min(1, (t - from) / (to - from)));
    }

    function where(x) {
        return x.e.location && !x.e.title.includes(x.e.location) ? ", " + x.e.location : "";
    }

    component Label: Text {
        color: Theme.fgMuted
        font.family: Theme.themeMono
        font.pixelSize: Mode.barFont
        renderType: Text.NativeRendering
        elide: Text.ElideRight
    }

    Led {
        id: led
        width: parent.width
        rows: 10
        outline: false
        front: root.now >= root.from && root.now <= root.to ? root.frac(root.now) : -1
        heat: 0.8
        segments: root.events.map((x, i) => ({
            key: x.e.id,
            event: true,
            start: root.frac(x.s),
            end: root.frac(x.t),
            color: root.tones[i % root.tones.length],
            density: x.t <= root.now ? 0.3 : (x.s <= root.now ? 0.7 : 0.5),
            gain: x.t <= root.now ? 0.45 : (x.s <= root.now ? 1 : 0.85)
        }))
    }

    Item {
        width: parent.width
        height: Mode.barFont + 2

        Repeater {
            model: {
                const out = [];
                for (let t = Math.ceil(root.from / (2 * root.hour)) * 2 * root.hour; t <= root.to; t += 2 * root.hour)
                    out.push(t);
                return out;
            }

            Label {
                required property double modelData
                x: Math.max(0, Math.min(parent.width - width, root.frac(modelData) * parent.width - width / 2))
                text: Qt.formatDateTime(new Date(modelData), "HH")
            }
        }
    }

    Label {
        width: parent.width
        color: root.picked || root.current ? Theme.fg : Theme.fgMuted
        text: root.picked ? `${root.picked.e.title}, ${Agenda.span(root.picked.e)}${root.where(root.picked)}`
            : root.current ? `now ${root.current.e.title} until ${Agenda.hhmm(root.current.e.end)}${root.where(root.current)}`
            : root.next ? `next ${root.next.e.title} at ${Agenda.hhmm(root.next.e.start)}${root.where(root.next)}`
            : root.events.length ? "nothing else today" : "nothing on today"
    }
}
