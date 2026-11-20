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
}
