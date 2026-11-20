import QtQuick
import Quickshell
import "root:/singletons"

Scope {
    readonly property var levels: ["monitor"]
    readonly property var width: ({ monitor: 1000 })
    readonly property var visual: ({ monitor: "MonitorView" })

    function rows(lv) {
        return [];
    }

    function rootRows() {
        return [{ key: "monitor", label: "system monitor", aliases: ["cpu", "ram", "btop", "temps"], cat: "monitor", menu: "monitor", title: "system monitor" }];
    }
}
