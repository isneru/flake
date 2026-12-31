pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Singleton {
    id: root

    property var events: []
    property var calendars: []
    property string updated: ""
    property bool ready: false
    property var hidden: []

    property string view: "week"
    property double day: root.midnight(Date.now())
    property double now: Date.now()

    property var editing: null
    property string error: ""

    property var queue: []
    property var inflight: null
    readonly property bool syncing: syncer.running
    readonly property bool writing: writer.running || root.queue.length > 0

    readonly property var palette: [Theme.accent, Theme.info, Theme.success, Theme.warning, Theme.error]
    readonly property var eventColours: [
        { id: "11", name: "Tomato" },
        { id: "4", name: "Flamingo" },
        { id: "6", name: "Tangerine" },
        { id: "5", name: "Banana" },
        { id: "2", name: "Sage" },
        { id: "10", name: "Basil" },
        { id: "7", name: "Peacock" },
        { id: "9", name: "Blueberry" },
        { id: "1", name: "Lavender" },
        { id: "3", name: "Grape" },
        { id: "8", name: "Graphite" }
    ]
    readonly property var eventPalette: ({
        "1": Theme.ansiBrightBlue,
        "2": Theme.ansiBrightGreen,
        "3": Theme.ansiMagenta,
        "4": Theme.ansiBrightRed,
        "5": Theme.ansiBrightYellow,
        "6": Theme.ansiYellow,
        "7": Theme.ansiCyan,
        "8": Theme.fgMuted,
        "9": Theme.ansiBlue,
        "10": Theme.ansiGreen,
        "11": Theme.ansiRed
    })

    readonly property var writable: root.calendars.filter(c => c.writable)
    readonly property var home: root.writable.find(c => c.name === "My calendar") ?? root.writable[0] ?? null

    readonly property var shown: {
        const order = root.calendars.map(c => c.id);
        return root.events.filter(e => !root.hidden.includes(e.calendarId)).map(e => {
            const s = new Date(e.start).getTime();
            return Object.assign({}, e, {
                key: `${e.calendarId}/${e.id}`,
                s: s,
                t: Math.max(s, new Date(e.end).getTime()),
                tint: String(root.eventPalette[e.colorId] ?? root.palette[Math.max(0, order.indexOf(e.calendarId)) % root.palette.length]),
                course: e.file ? (String(e.title).match(/^(\S+) - /)?.[1] ?? "") : "",
                editable: e.writable && !e.pending
            });
        });
    }

    readonly property var byDay: {
        const out = {};
        for (const e of root.shown) {
            let d = root.midnight(e.s);
            do {
                (out[d] ?? (out[d] = [])).push(e);
                d = root.addDays(d, 1);
            } while (d < e.t);
        }
        return out;
    }

    readonly property double first: root.view === "day" || root.view === "agenda" ? root.day : root.view === "week" ? root.monday(root.day) : root.monday(root.monthOf(root.day))
    readonly property double last: root.view === "day" ? root.addDays(root.day, 1) : root.view === "week" ? root.addDays(root.first, 7) : root.view === "month" ? root.addDays(root.first, 42) : Infinity

    readonly property string title: {
        const d = new Date(root.day);
        switch (root.view) {
        case "day":
            return Qt.formatDateTime(d, "dddd, d MMMM yyyy");
        case "week":
            return `${Qt.formatDateTime(new Date(root.first), "d MMM")} - ${Qt.formatDateTime(new Date(root.addDays(root.first, 6)), "d MMM yyyy")}`;
        case "month":
            return Qt.formatDateTime(d, "MMMM yyyy");
        }
        return `From ${Qt.formatDateTime(d, "d MMMM yyyy")}`;
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: root.now = Date.now()
    }

    FileView {
        id: file
        path: `${Quickshell.env("HOME")}/.local/state/quickshell/agenda.json`
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const data = JSON.parse(text());
                const events = root.overlay(data.events ?? []);
                const calendars = data.calendars ?? [];
                if (JSON.stringify(events) !== JSON.stringify(root.events))
                    root.events = events;
                if (JSON.stringify(calendars) !== JSON.stringify(root.calendars))
                    root.calendars = calendars;
                root.updated = data.updated ?? "";
            } catch (e) {
                root.events = [];
            }
            root.ready = true;
        }
        onLoadFailed: root.ready = true
    }

    Process {
        id: syncer
        command: ["system-manager", "cal", "sync"]
        stderr: StdioCollector {
            onStreamFinished: if (text.trim())
                root.error = text.trim()
        }
    }

    Process {
        id: writer
        stderr: StdioCollector {
            onStreamFinished: if (text.trim())
                root.error = text.trim()
        }
        onExited: code => {
            root.inflight = null;
            if (code !== 0 && !root.error)
                root.error = `gcal exited with ${code}`;
            file.reload();
            root.pump();
        }
    }

    Timer {
        interval: 8000
        running: root.error !== ""
        onTriggered: root.error = ""
    }

    function sync(): void {
        if (!syncer.running)
            syncer.running = true;
    }

    function run(entry): void {
        root.events = root.apply(root.events, entry);
        root.editing = null;
        root.queue = root.queue.concat([entry]);
        root.pump();
    }

    function pump(): void {
        if (writer.running || !root.queue.length)
            return;
        root.inflight = root.queue[0];
        writer.command = ["system-manager", "cal"].concat(root.inflight.args);
        root.queue = root.queue.slice(1);
        writer.running = true;
    }

    function overlay(list): var {
        return (root.inflight ? [root.inflight] : []).concat(root.queue).reduce((l, q) => root.apply(l, q), list);
    }

    function apply(list, q): var {
        const d = q.d;
        if (q.op === "remove")
            return list.filter(e => !root.inScope(e, d, q.scope));
        if (d.file)
            return list.map(e => e.calendarId === d.calendarId && e.id === d.id ? Object.assign({}, e, {
                    title: d.course ? `${d.course} - ${d.title}` : d.title,
                    start: Qt.formatDateTime(new Date(d.s), "yyyy-MM-dd'T'HH:mm:ss"),
                    end: Qt.formatDateTime(new Date(d.s), "yyyy-MM-dd'T'HH:mm:ss"),
                    pending: true
                }) : e);
        return list.filter(e => !(d.id && e.calendarId === d.calendarId && e.id === d.id)).map(e => root.inScope(e, d, d.scope) ? Object.assign({}, e, {
                pending: true
            }) : e).concat([q.preview]);
    }

    function midnight(ms: double): double {
        const d = new Date(ms);
        d.setHours(0, 0, 0, 0);
        return d.getTime();
    }

    function addDays(ms: double, n: int): double {
        const d = new Date(ms);
        d.setDate(d.getDate() + n);
        return d.getTime();
    }

    function monday(ms: double): double {
        const d = new Date(root.midnight(ms));
        d.setDate(d.getDate() - (d.getDay() + 6) % 7);
        return d.getTime();
    }

    function monthOf(ms: double): double {
        const d = new Date(root.midnight(ms));
        d.setDate(1);
        return d.getTime();
    }

    function on(day: double): var {
        return root.byDay[day] ?? [];
    }

    function within(list, lo: double, hi: double): var {
        return list.filter(e => e.s < hi && (e.t > lo || (e.t === e.s && e.s >= lo)));
    }

    function hourOf(ms: double): real {
        const d = new Date(ms);
        return d.getHours() + d.getMinutes() / 60;
    }

    function span(e): string {
        if (e.allDay)
            return "All day";
        if (e.t === e.s)
            return Qt.formatDateTime(new Date(e.s), "HH:mm");
        return `${Qt.formatDateTime(new Date(e.s), "HH:mm")} - ${Qt.formatDateTime(new Date(e.t), "HH:mm")}`;
    }

    function step(n: int): void {
        if (root.view === "month") {
            const d = new Date(root.monthOf(root.day));
            d.setMonth(d.getMonth() + n);
            root.day = d.getTime();
        } else {
            root.day = root.addDays(root.day, n * (root.view === "day" ? 1 : 7));
        }
    }

    function today(): void {
        root.day = root.midnight(Date.now());
    }

    function toggle(id: string): void {
        root.hidden = root.hidden.includes(id) ? root.hidden.filter(h => h !== id) : root.hidden.concat([id]);
    }

    function open(e): void {
        root.editing = root.shown.find(x => x.key === e.key) ?? null;
    }

    function draft(s: double, t: double, allDay: bool): void {
        if (!root.home) {
            root.error = "no writable calendar, run system-manager cal sync";
            return;
        }
        root.editing = {
            key: "",
            id: "",
            calendarId: root.home.id,
            title: "",
            location: "",
            description: "",
            allDay: allDay,
            s: s,
            t: t,
            recurringId: "",
            recurrence: [],
            editable: true
        };
    }

    function stamp(ms: double, allDay: bool): string {
        return Qt.formatDateTime(new Date(ms), allDay ? "yyyy-MM-dd" : "yyyy-MM-dd'T'HH:mm");
    }

    function save(d): void {
        if (d.file) {
            root.run({ op: "save", d: d, args: ["note", d.file, JSON.stringify({
                        title: d.title,
                        start: root.stamp(d.s, false)
                    })] });
            return;
        }
        const fields = {
            title: d.title,
            location: d.location,
            description: d.description,
            allDay: d.allDay,
            start: root.stamp(d.s, d.allDay),
            end: root.stamp(d.t, d.allDay)
        };
        if (d.recurrence !== undefined)
            fields.recurrence = d.recurrence;
        fields.colorId = d.colorId ?? "";
        if (d.scope)
            fields.scope = d.scope;
        const cal = root.calendars.find(c => c.id === d.calendarId);
        const preview = {
            uid: "",
            id: d.id || `pending-${Date.now()}`,
            calendarId: d.calendarId,
            title: d.title || "(no title)",
            short: d.title,
            location: d.location,
            description: d.description,
            meetLink: "",
            link: "",
            writable: true,
            start: Qt.formatDateTime(new Date(d.s), "yyyy-MM-dd'T'HH:mm:ss"),
            end: Qt.formatDateTime(new Date(d.t), "yyyy-MM-dd'T'HH:mm:ss"),
            allDay: d.allDay,
            calendar: cal ? cal.name : "",
            color: cal ? cal.color : "",
            colorId: d.colorId ?? "",
            file: "",
            recurringId: d.recurringId ?? "",
            recurrence: d.recurrence ?? [],
            pending: true
        };
        root.run({ op: "save", d: d, preview: preview, args: d.id ? ["update", d.calendarId, d.id, JSON.stringify(fields)] : ["create", d.calendarId, JSON.stringify(fields)] });
    }

    function inScope(e, d, scope: string): bool {
        if (e.calendarId !== d.calendarId)
            return false;
        if (e.id === d.id)
            return true;
        if (!d.recurringId || e.recurringId !== d.recurringId)
            return false;
        return scope === "all" || (scope === "following" && new Date(e.start).getTime() >= d.from);
    }

    function remove(d, scope: string): void {
        root.run({ op: "remove", d: d, scope: scope, args: d.file ? ["done", d.file] : ["rm", d.calendarId, d.id, scope || "one"] });
    }

    function stampAgo(iso: string): string {
        if (!iso)
            return "never synced";
        const mins = Math.round((root.now - new Date(iso).getTime()) / 60000);
        if (mins < 1)
            return "synced just now";
        if (mins < 60)
            return `synced ${mins} min ago`;
        return `synced ${Qt.formatDateTime(new Date(iso), "d MMM HH:mm")}`;
    }
}
