pragma Singleton
import QtQuick
import Quickshell
import "root:/singletons"

Singleton {
    id: root

    property bool active: false
    property string path: ""
    property string output: ""

    function edit(file, out) {
        if (active)
            return;
        path = file;
        output = out;
        active = true;
    }

    function close() {
        active = false;
    }

    function copy(file) {
        Quickshell.execDetached(["sh", "-c", 'wl-copy -t image/png < "$1"', "sh", file]);
        close();
        BareState.showOsd("shot", { path: file });
    }

    function save(file) {
        Quickshell.execDetached(["system-manager", "shot", "--save", file]);
        close();
    }
}
