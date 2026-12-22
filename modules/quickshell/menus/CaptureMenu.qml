import QtQuick
import Quickshell
import "root:/singletons"

Scope {
    readonly property var levels: ["capture"]

    function rows(lv) {
        return [
            { key: "ocr", label: "read the text in a region" },
            { key: "colorpicker", label: "pick a colour" },
            { key: "record", label: "record the screen", menu: "record" },
            { key: "replay", label: "clip the last seconds", menu: "replay" }
        ];
    }

    function run(lv, it) {
        PaletteState.close();
        Quickshell.execDetached(["sh", "-c", 'sleep 0.3; exec "$0"', it.key]);
    }
}
