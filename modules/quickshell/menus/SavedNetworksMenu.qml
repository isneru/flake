import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["saved"]
    property var saved: []

    function rows(lv) {
        return root.saved.length
            ? root.saved.map(n => ({ key: n, label: Menu.line(n), ask: true, askLabel: "forget " + Menu.name(n) }))
            : savedProc.running ? [] : PaletteSources.info("no saved networks");
    }

    function busy(lv) {
        return savedProc.running;
    }

    function enter(lv) {
        savedProc.running = true;
    }

    function run(lv, it) {
        Quickshell.execDetached(["nmcli", "connection", "delete", "id", it.key]);
        root.saved = root.saved.filter(n => n !== it.key);
    }

    Process {
        id: savedProc
        command: ["sh", "-c", 'nmcli -t -f TYPE,NAME connection show 2>/dev/null | sed -n "s/^802-11-wireless://p" | sed "s/\\\\\\\\:/:/g" | sort -u']
        stdout: StdioCollector {
            onStreamFinished: root.saved = text.split("\n").filter(l => l)
        }
    }
}
