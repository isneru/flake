pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Singleton {
    id: root

    readonly property real day: 86400000
    property real now: Date.now()
    property var courses: []
    property bool loaded: false
    property string listed: ""
    property string selected: ""
    property bool detail: false
    property bool adding: false
    property string error: ""
    property var ticks: ({})
    property string view: "course"
    readonly property var views: [
        { key: "course", label: "Course" },
        { key: "week", label: "Week" },
        { key: "kind", label: "Kind" },
        { key: "list", label: "List" }
    ]

    readonly property var columns: root.courses.filter(c => c.deadlines.length > 0)
        .sort((a, b) => root.first(a) - root.first(b))
    readonly property var codes: root.courses.map(c => c.code)
    readonly property var open: root.columns.reduce((all, c) => all.concat(c.deadlines.map(d => Object.assign({ course: c.code, home: c.home }, d))), [])
        .sort((a, b) => (a.due || Number.MAX_SAFE_INTEGER) - (b.due || Number.MAX_SAFE_INTEGER))
    readonly property var lanes: root.view === "week" ? root.byWeek() : root.view === "kind" ? root.byKind() : root.view === "list" ? [{ key: "list", title: "All", deadlines: root.open }] : root.columns.map(c => ({
                key: c.code,
                title: c.code.toUpperCase(),
                course: c,
                deadlines: c.deadlines.map(d => Object.assign({ course: c.code, home: c.home }, d))
            }))
    readonly property var current: root.find(root.selected)

    function first(c): real {
        const d = c.deadlines.find(d => d.due > 0);
        return d ? d.due : Number.MAX_SAFE_INTEGER;
    }

    function find(file: string): var {
        for (const c of root.courses)
            for (const d of c.deadlines)
                if (d.file === file)
                    return Object.assign({ course: c.code, home: c.home }, d);
        return null;
    }

    function byWeek(): var {
        const monday = new Date(root.now);
        monday.setHours(0, 0, 0, 0);
        monday.setDate(monday.getDate() + 7 - (monday.getDay() + 6) % 7);
        const after = monday.getTime() + 7 * root.day;
        return [
            { key: "this", title: "This week", deadlines: root.open.filter(d => d.due > 0 && d.due < monday.getTime()) },
            { key: "next", title: "Next week", deadlines: root.open.filter(d => d.due >= monday.getTime() && d.due < after) },
            { key: "later", title: "Later", deadlines: root.open.filter(d => d.due >= after) },
            { key: "none", title: "No date", deadlines: root.open.filter(d => !d.due) }
        ].filter(l => l.deadlines.length > 0);
    }

    function byKind(): var {
        return [["delivery", "Deliveries"], ["presentation", "Presentations"], ["test", "Tests"], ["exam", "Exams"]]
            .map(([k, title]) => ({ key: k, title: title, deadlines: root.open.filter(d => (d.kind || "delivery") === k) }))
            .filter(l => l.deadlines.length > 0);
    }

    function show(key: string): void {
        root.view = key;
        viewFile.setText(key + "\n");
    }

    function ticked(d, task): bool {
        const k = d.file + ":" + task.line;
        return k in root.ticks ? root.ticks[k] : task.done;
    }

    function progress(d): var {
        const tasks = d.blocks.filter(b => b.kind === "task");
        return { done: tasks.filter(t => root.ticked(d, t)).length, total: tasks.length };
    }

    function tone(due: real): color {
        if (!due)
            return Theme.fgMuted;
        return due < root.now || due - root.now < 3 * root.day ? Theme.error : due - root.now < 7 * root.day ? Theme.warning : Theme.accent;
    }

    function remaining(due: real): string {
        if (!due)
            return "no date";
        const d = Math.round((due - root.now) / root.day);
        if (due < root.now)
            return d === 0 ? "passed today" : -d + (d === -1 ? " day late" : " days late");
        const h = Math.round((due - root.now) / 3600000);
        return h < 24 ? "in " + h + (h === 1 ? " hour" : " hours") : "in " + d + (d === 1 ? " day" : " days");
    }

    function when(due: real): string {
        return due ? Qt.formatDateTime(new Date(due), "ddd d MMM, HH:mm") : "due not understood";
    }

    function digest(): string {
        const today = new Date(root.now);
        today.setHours(0, 0, 0, 0);
        const monday = new Date(today);
        monday.setDate(today.getDate() + 7 - (today.getDay() + 6) % 7);
        const after = new Date(monday);
        after.setDate(monday.getDate() + 7);
        const weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
        const rows = root.courses.reduce((all, c) => all.concat(c.deadlines.filter(d => d.due > root.now).map(d => {
            const due = new Date(d.due);
            const day = new Date(due);
            day.setHours(0, 0, 0, 0);
            const talk = root.inClass(d);
            return {
                due: d.due,
                stamp: Qt.formatDateTime(due, "dd/MM HH:mm") + (talk && d.end > d.due ? "-" + Qt.formatTime(new Date(d.end), "HH:mm") : ""),
                note: talk && d.room ? " " + d.room : "",
                days: String(Math.round((day - today) / root.day)),
                code: c.code.toUpperCase(),
                title: d.label,
                weekday: weekdays[due.getDay()],
                group: due < monday ? 0 : due < after ? 1 : 2
            };
        })), []).sort((a, b) => a.due - b.due);
        if (!rows.length)
            return "";
        const width = key => Math.max(...rows.map(r => r[key].length));
        const w = { days: Math.max(2, width("days")), code: width("code"), title: width("title"), weekday: width("weekday"), stamp: width("stamp") };
        const lines = ["Upcoming deadlines as of today (" + Qt.formatDate(today, "dd/MM") + "):"];
        ["This week", "Next week", "Later"].forEach((name, g) => {
            const group = rows.filter(r => r.group === g);
            if (!group.length)
                return;
            lines.push("", "= " + name + ":");
            for (const r of group) {
                const when = "(" + r.weekday.padEnd(w.weekday) + " " + r.stamp + ")";
                lines.push("- " + r.days.padStart(w.days, "0") + "d " + r.code.padEnd(w.code) + "  " + r.title.padEnd(w.title) + " " + (r.note ? when.padEnd(w.weekday + w.stamp + 3) + r.note : when));
            }
        });
        return lines.join("\n");
    }

    function copy(): bool {
        const text = root.digest();
        if (text)
            Quickshell.execDetached(["wl-copy", text]);
        return text !== "";
    }

    function inClass(d): bool {
        return !!d.kind && d.kind !== "delivery";
    }

    function label(d): string {
        return d.kind.toUpperCase() + (d.room ? " IN " + d.room : "");
    }

    function hours(d): string {
        return root.when(d.due) + (root.inClass(d) && d.end > d.due ? "-" + Qt.formatTime(new Date(d.end), "HH:mm") : "");
    }

    function span(d): string {
        return root.hours(d) + (root.inClass(d) && d.room ? ", " + d.room : "");
    }

    function countdown(d): string {
        const left = root.remaining(d.due);
        return root.inClass(d) && left.startsWith("in ") ? "starts " + left : left;
    }

    function take(text: string): void {
        if (text === root.listed)
            return;
        root.courses = JSON.parse(text).courses;
        root.listed = text;
        root.loaded = true;
    }

    function reload(): void {
        if (lister.running)
            lister.again = true;
        else
            lister.running = true;
    }

    function select(file: string): void {
        root.selected = file;
        root.adding = false;
    }

    function toggle(d, task): void {
        const k = d.file + ":" + task.line;
        const next = Object.assign({}, root.ticks);
        next[k] = !root.ticked(d, task);
        root.ticks = next;
        root.run(["system-manager", "board", "toggle", d.file, String(task.line)]);
    }

    function done(file: string): void {
        root.listed = "";
        root.courses = root.courses.map(c => Object.assign({}, c, { deadlines: c.deadlines.filter(d => d.file !== file) }));
        root.detail = false;
        root.selected = "";
        root.run(["system-manager", "cal", "done", file]);
    }

    function edit(d): void {
        Quickshell.execDetached(["system-manager", "deadline", "open", d.file]);
    }

    function openNote(path: string, home: string): void {
        if (path.endsWith(".md"))
            Quickshell.execDetached(["emacs", path]);
        else
            Quickshell.execDetached(["xdg-open", path]);
    }

    function openLink(link): void {
        if (link.kind === "repo" || link.kind === "dir")
            Quickshell.execDetached(["kitty", "--directory", link.target]);
        else
            Quickshell.execDetached(["xdg-open", link.target]);
    }

    function add(course: string, title: string, due: string, kind: string, work: string): void {
        root.adding = false;
        Quickshell.execDetached(["system-manager", "deadline", "add", course, title, due].concat(kind !== "delivery" ? [kind, work] : [kind]));
    }

    function run(argv): void {
        queue.items = queue.items.concat([argv]);
        if (!queue.running)
            queue.next();
    }

    Component.onCompleted: {
        root.reload();
        watcher.running = true;
    }

    FileView {
        id: lastFile
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/quickshell/deadlines-last.json`
        printErrors: false
        onLoaded: {
            if (root.loaded)
                return;
            try {
                root.take(text());
            } catch (e) {}
        }
    }

    FileView {
        id: viewFile
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/quickshell/deadlines-view`
        printErrors: false
        onLoaded: {
            const key = text().trim();
            if (root.views.some(v => v.key === key))
                root.view = key;
        }
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: root.now = Date.now()
    }

    Connections {
        target: Theme
        function onFgChanged(): void {
            root.reload();
        }
    }

    Timer {
        id: settle
        interval: 250
        onTriggered: root.reload()
    }

    Process {
        id: lister
        property bool again: false
        command: ["system-manager", "board", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const fresh = text !== root.listed;
                    root.take(text);
                    root.ticks = {};
                    if (fresh)
                        lastFile.setText(text);
                } catch (e) {
                    root.error = "could not read the deadline notes";
                }
            }
        }
        onExited: code => {
            if (code !== 0)
                root.error = "could not list the deadlines";
            if (lister.again) {
                lister.again = false;
                lister.running = true;
            }
        }
    }

    Process {
        id: watcher
        command: ["system-manager", "board", "watch"]
        stdout: SplitParser {
            onRead: settle.restart()
        }
    }

    Process {
        id: queue
        property var items: []
        stderr: StdioCollector {
            id: queueErr
        }
        function next(): void {
            if (!queue.items.length)
                return;
            queue.command = queue.items[0];
            queue.items = queue.items.slice(1);
            queue.running = true;
        }
        onExited: code => {
            if (code !== 0) {
                root.error = queueErr.text.trim() || "a change did not save";
                root.reload();
            }
            queue.next();
        }
    }
}
