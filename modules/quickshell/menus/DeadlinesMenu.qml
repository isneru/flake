import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["deadlines", "deadline", "dlcourse", "dltimeline"]
    readonly property var targets: ["dltitle", "dldue"]
    readonly property var width: ({ dltimeline: 1000 })
    readonly property var visual: ({ dltimeline: "DeadlineView" })
    property var deadlines: []
    property var courses: []

    function rows(lv) {
        if (lv.key === "deadlines")
            return [{ key: "new", label: "add a deadline", menu: "dlcourse", title: "course" }, { key: "timeline", label: "see the timeline", menu: "dltimeline", title: "timeline" }]
                .concat(root.deadlineRows());
        if (lv.key === "dltimeline")
            return root.deadlineRows();
        if (lv.key === "deadline")
            return [{ key: "open", label: "open" }, { key: "done", label: "mark done" }];
        return root.courses.map(c => ({ key: c, label: c, menu: "input", title: c.toUpperCase() + " deadline title", args: { target: "dltitle", course: c } }));
    }

    function enter(lv) {
        if (lv.key === "dlcourse")
            coursesProc.running = true;
        else if (lv.key === "deadlines" || lv.key === "dltimeline")
            dlProc.running = true;
    }

    function run(lv, it) {
        if (lv.key !== "deadline")
            return;
        if (it.key === "done") {
            Quickshell.execDetached(["system-manager", "cal", "done", lv.file]);
            root.deadlines = root.deadlines.filter(d => d.file !== lv.file);
            return PaletteState.back();
        }
        PaletteState.close();
        Quickshell.execDetached(["system-manager", "deadline", "open", lv.file]);
    }

    function submit(lv, t) {
        if (lv.target === "dltitle")
            return PaletteState.push({ key: "input", title: "due (20/10/2026 23:59, 20/10 23:59, fri 23:59)", target: "dldue", course: lv.course, name: t });
        dueProc.lv = lv;
        dueProc.text = t;
        dueProc.running = true;
    }

    function deadlineRows() {
        return root.deadlines.map(d => ({ key: d.file, lead: d.when, label: Menu.line(d.title), right: d.course, late: d.state === "overdue",
            detail: d.state === "unparsed" ? "(due not understood)" : "",
            menu: "deadline", title: Menu.name(d.title), args: { file: d.file } }));
    }

    function dueTime(when) {
        const m = /^\w+\s+(\d+)\s+(\w+)\s+(\d+):(\d+)$/.exec(String(when).trim());
        if (!m)
            return 0;
        const month = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"].indexOf(m[2]);
        if (month < 0)
            return 0;
        const now = new Date();
        const d = new Date(now.getFullYear(), month, parseInt(m[1]), parseInt(m[3]), parseInt(m[4]));
        if (d.getTime() < now.getTime() - 180 * 86400000)
            d.setFullYear(d.getFullYear() + 1);
        return d.getTime();
    }

    Process {
        id: dlProc
        command: ["system-manager", "deadline", "list"]
        stdout: StdioCollector {
            onStreamFinished: root.deadlines = text.split("\n").filter(l => l).map(l => {
                const f = l.split("\t");
                return { file: f[0], when: f[1], course: f[2], title: f[3], state: f[4] ?? "" };
            })
        }
    }

    Process {
        id: coursesProc
        command: ["system-manager", "deadline", "courses"]
        stdout: StdioCollector {
            onStreamFinished: root.courses = text.split("\n").filter(l => l)
        }
    }

    Process {
        id: dueProc
        property var lv: null
        property string text: ""
        command: ["system-manager", "deadline", "due", text]
        onExited: code => {
            const S = PaletteState, lv = dueProc.lv;
            if (code === 0) {
                S.close();
                return Quickshell.execDetached(["system-manager", "deadline", "add", lv.course, lv.name, dueProc.text]);
            }
            if (S.level === lv)
                S.stack = S.stack.slice(0, -1).concat([Object.assign({}, lv, { title: `due (${Menu.name(dueProc.text)} not understood)` })]);
        }
    }
}
