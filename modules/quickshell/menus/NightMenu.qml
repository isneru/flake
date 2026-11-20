import QtQuick
import Quickshell
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["night"]
    readonly property var kinds: ["temp"]
    readonly property var visual: ({ night: "NightView" })
    readonly property var temps: [2500, 3000, 3500, 4000, 4500, 5000, 5500, 6000]

    function rows(lv) {
        return root.temps.map(k => ({ key: "temp:" + k, label: k + " K", cat: "", box: "radio", on: NightLight.temperature === k }));
    }

    function emptyText(lv) {
        return "no match";
    }

    function header(lv) {
        return [{ type: "check", key: "night", label: "night light", on: BareState.toggles.night }];
    }

    function headAct(lv, c) {
        if (c.type === "check")
            PaletteState.flip(c.key);
    }

    function act(kind, arg) {
        NightLight.setTemperature(parseInt(arg));
        if (!NightLight.enabled)
            NightLight.setEnabled(true);
    }
}
