import QtQuick
import Quickshell
import "root:/singletons"

Scope {
    readonly property var levels: ["record"]

    function rows(lv) {
        if (BareState.recording)
            return [{ key: "stop", label: "stop recording" }];
        return [["none", "no audio"], ["system", "system audio"], ["mic", "microphone"], ["both", "system audio and microphone"]]
            .map(r => ({ key: r[0], label: r[1] }))
            .concat([{ key: "screen", label: "this screen with system audio" }]);
    }

    function run(lv, it) {
        PaletteState.close();
        if (it.key === "stop")
            Quickshell.execDetached(["system-manager", "rec"]);
        else if (it.key === "screen")
            Quickshell.execDetached(["system-manager", "rec", "system", "screen"]);
        else
            Quickshell.execDetached(["system-manager", "rec", it.key]);
    }
}
