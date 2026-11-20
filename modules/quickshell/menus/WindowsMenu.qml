import QtQuick
import Quickshell
import Quickshell.Hyprland
import "root:/singletons"

Scope {
    readonly property var levels: ["windows"]

    function rows(lv) {
        return Hyprland.toplevels.values
            .map(t => t.lastIpcObject)
            .filter(o => o?.address && (o.workspace?.id ?? 0) > 0)
            .sort((a, b) => (a.focusHistoryID === 0) - (b.focusHistoryID === 0) || (a.focusHistoryID < 0) - (b.focusHistoryID < 0) || a.focusHistoryID - b.focusHistoryID)
            .map(o => {
                const cls = Menu.short(o.class || "?");
                const icon = DesktopEntries.heuristicLookup(o.class ?? "")?.icon || (o.class ?? "").toLowerCase();
                return { key: o.address, label: Menu.line(o.title ?? ""), right: cls + " - " + o.workspace.name, icon: icon ? Quickshell.iconPath(icon, true) : "" };
            });
    }

    function run(lv, it) {
        PaletteState.close();
        Menu.focus(it.key);
    }
}
