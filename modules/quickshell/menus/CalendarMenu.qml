import QtQuick
import Quickshell
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["calendar", "event"]
    readonly property var targets: ["cal"]
    readonly property var width: ({ calendar: 900 })
    readonly property var visual: ({ calendar: PaletteState.q === "" ? "DayView" : "" })

    function rows(lv) {
        if (lv.key === "calendar")
            return [{ key: "add", label: "add an event", menu: "input", title: "new event (gym tomorrow 7pm)", args: { target: "cal" } }, { key: "sync", label: "sync now" }]
                .concat(root.eventRows());
        const e = root.event(lv.id);
        if (!e)
            return [];
        const list = [];
        if (e.meetLink)
            list.push(["join", "join the call"]);
        if (e.link)
            list.push(["open", "open in the browser"]);
        list.push(["delete", "delete the event", { ask: true }]);
        return Menu.rows(list);
    }

    function eventRows() {
        const now = Date.now();
        const day = d => Qt.formatDateTime(d, "ddd") + " " + String(d.getDate()).padStart(2) + " " + Qt.formatDateTime(d, "MMM");
        return Agenda.events
            .filter(e => new Date(e.end).getTime() > now)
            .sort((a, b) => new Date(a.start).getTime() - new Date(b.start).getTime())
            .map(e => ({ key: e.id, tint: { lead: "time", right: "named" }, lead: day(new Date(e.start)) + "  " + (!e.allDay && e.start === e.end ? Agenda.hhmm(e.start) : Agenda.span(e)), label: Menu.line(e.title), right: e.location && !e.title.includes(e.location) ? Menu.line(e.location) : "",
                menu: "event", title: Menu.name(e.title), args: { id: e.id } }));
    }

    function event(id) {
        return Agenda.events.find(e => e.id === id) ?? null;
    }

    function header(lv) {
        if (lv.key !== "calendar")
            return [];
        const state = !Agenda.connected ? "not connected, run system-manager cal sync"
            : Agenda.syncing ? "syncing" : (Agenda.writing ? "saving" : "");
        return state ? [{ type: "text", label: state }] : [];
    }

    function run(lv, it) {
        const k = it.key;
        if (lv.key === "calendar") {
            if (k === "sync") {
                Agenda.refresh();
                PaletteSources.busy("Calendar", "syncing");
                PaletteSources.settleSoon();
            }
            return;
        }
        if (k === "delete") {
            const gone = root.event(lv.id);
            if (gone)
                Agenda.remove(gone);
            return PaletteState.back();
        }
        PaletteState.close();
        const e = root.event(lv.id);
        if (!e)
            return;
        if (k === "join")
            Agenda.launch(e.meetLink);
        else if (k === "open")
            Agenda.launch(e.link);
    }

    function submit(lv, text) {
        Agenda.add(text);
        PaletteState.close();
    }
}
