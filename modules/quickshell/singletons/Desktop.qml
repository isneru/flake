pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var deadlines: []
    property double now: Date.now()

    readonly property var upcoming: root.deadlines.filter(d => d.due > root.now - 86400000)
    readonly property var nearest: root.upcoming[0] ?? null

    function untilText(due) {
        const mins = Math.round((due - root.now) / 60000);
        if (mins < 0)
            return "overdue";
        if (mins < 60)
            return `in ${mins}m`;
        if (mins < 1440)
            return `in ${Math.round(mins / 60)}h`;
        const days = Math.round(mins / 1440);
        return days === 1 ? "tomorrow" : `in ${days} days`;
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.now = Date.now();
            interval = 60000 - root.now % 60000 + 50;
        }
    }

    Timer {
        interval: 600000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!board.running) board.running = true
    }

    Process {
        id: board
        command: ["system-manager", "board", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const out = [];
                    for (const c of JSON.parse(text).courses ?? [])
                        for (const d of c.deadlines ?? [])
                            out.push({ code: c.code, title: d.label ?? d.title, kind: d.kind, due: d.due, room: d.room ?? "" });
                    root.deadlines = out.sort((a, b) => a.due - b.due);
                } catch (e) {
                    root.deadlines = [];
                }
            }
        }
    }
}
