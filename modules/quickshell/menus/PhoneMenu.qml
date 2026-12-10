import QtQuick
import Quickshell
import "root:/singletons"

Scope {
    readonly property var levels: ["phone"]

    function rows(lv) {
        return Menu.rows([
            ["clip", "send the clipboard to the phone"],
            ["screen", "mirror the phone's screen"],
            ["camera back", BareState.webcam === "back" ? "on now, select to stop" : BareState.webcam ? "switch the webcam to the back camera" : "phone camera as a webcam"],
            ["camera front", BareState.webcam === "front" ? "on now, select to stop" : BareState.webcam ? "switch the webcam to the front camera" : "front camera as a webcam"],
            ["sync", "push the theme and wallpaper now"]
        ]);
    }

    function enter(lv) {
        LocalSend.wake();
    }

    function run(lv, it) {
        PaletteState.close();
        const args = it.key.split(" ");
        Menu.spawn(["system-manager", "phone"].concat(args[0] === "camera" ? ["screen"].concat(args) : args));
    }
}
