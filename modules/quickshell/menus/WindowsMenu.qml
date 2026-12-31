import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["windows"]
    property var lost: []

    function enter(lv) {
        lostProc.running = true;
    }

    function rows(lv) {
        const icon = cls => {
            const name = DesktopEntries.heuristicLookup(cls ?? "")?.icon || (cls ?? "").toLowerCase();
            return name ? Quickshell.iconPath(name, true) : "";
        };
        return Wm.api.toplevels.values
            .map(t => t.lastIpcObject)
            .filter(o => o?.address && (o.workspace?.id ?? 0) > 0)
            .sort((a, b) => (a.focusHistoryID === 0) - (b.focusHistoryID === 0) || (a.focusHistoryID < 0) - (b.focusHistoryID < 0) || a.focusHistoryID - b.focusHistoryID)
            .map(o => ({ key: o.address, label: Menu.line(o.title ?? ""), tint: { right: "named" }, right: Menu.short(o.class || "?") + (Wm.canvas ? "" : " - " + o.workspace.name), icon: icon(o.class) }))
            .concat(root.lost.map(o => ({ key: "x11:" + o.id, label: Menu.line(o.title), tint: { right: "warning" }, right: Menu.short(o.cls || "?") + " - lost", icon: icon(o.cls) })));
    }

    function run(lv, it) {
        PaletteState.close();
        if (it.key.startsWith("x11:"))
            Menu.spawn(["system-manager", "lost", it.key.slice(4)]);
        else
            Menu.focus(it.key);
    }

    Process {
        id: lostProc
        command: ["system-manager", "lost"]
        stdout: StdioCollector {
            onStreamFinished: root.lost = JSON.parse(text || "[]")
        }
    }
}
