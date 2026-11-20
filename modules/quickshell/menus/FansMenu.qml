import QtQuick
import Quickshell
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["fans"]
    readonly property var kinds: ["fan"]
    readonly property var width: ({ fans: 1120 })
    readonly property var visual: ({ fans: "FanGraph" })

    function rows(lv) {
        return root.fanRows(false);
    }

    function rootRows() {
        return root.fanRows(true);
    }

    function fanRows(top) {
        return Fans.modes.map(m => ({ key: "fan:" + m[0], label: top ? "fans: " + m[1] : m[1], aliases: ["fan", "noise", "loud", "silent", "cooling"], cat: top ? "power" : "",
            box: "radio", on: Fans.mode === m[0], detail: top ? "" : m[2] }));
    }

    function emptyText(lv) {
        return "no match";
    }

    function header(lv) {
        return [PaletteSources.of("power").profileControl()];
    }

    function act(kind, arg) {
        Fans.set(arg);
    }
}
