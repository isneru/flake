import QtQuick
import Quickshell
import Quickshell.Hyprland
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["apps"]
    readonly property var kinds: ["app"]
    readonly property var apps: DesktopEntries.applications.values
        .filter(a => !a.noDisplay)
        .map(a => ({ id: a.id, name: a.name, aliases: [a.genericName || "", ...(a.keywords || [])].filter(x => x), icon: a.icon ? Quickshell.iconPath(a.icon, true) : "" }))


    function rows(lv) {
        return root.appRows().sort((a, b) => b.uses - a.uses || a.label.localeCompare(b.label));
    }

    function rootRows() {
        return root.appRows();
    }

    function emptyText(lv) {
        return "no match";
    }

    function act(kind, arg, key, fresh) {
        PaletteState.close();
        if (fresh)
            return Menu.launch(arg);
        const order = Hyprland.toplevels.values
            .map(t => t.lastIpcObject)
            .filter(o => o?.address)
            .sort((a, b) => (a.focusHistoryID === 0) - (b.focusHistoryID === 0) || (a.focusHistoryID < 0) - (b.focusHistoryID < 0) || a.focusHistoryID - b.focusHistoryID)
            .map(o => o.address).join(" ");
        Menu.open(arg, order);
    }

    function appRows() {
        return root.apps.map(a => ({ key: "app:" + a.id, label: a.name, aliases: a.aliases, icon: a.icon, cat: "app", uses: Usage.count(a.id) }));
    }
}
