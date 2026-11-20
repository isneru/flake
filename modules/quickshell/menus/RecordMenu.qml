import QtQuick
import Quickshell
import "root:/singletons"

Scope {
    readonly property var levels: ["record"]

    function rows(lv) {
        return [["none", "no audio"], ["system", "system audio"], ["mic", "microphone"], ["both", "system audio and microphone"]]
            .map(r => ({ key: r[0], label: r[1] }));
    }

    function run(lv, it) {
        PaletteState.close();
        Quickshell.execDetached(["system-manager", "rec", it.key]);
    }
}
