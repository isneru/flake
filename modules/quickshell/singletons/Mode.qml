pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Singleton {
    id: root

    readonly property int barFont: Theme.themeSizeSmall
    readonly property int barHeight: barFont + 12
    readonly property int barIcon: Math.round(barFont * 0.8)

    readonly property int inset: 8
    readonly property int round: 14
    readonly property int roundCard: 10
    readonly property int roundRow: 7

    property bool solid: false

    function alpha(c, a) {
        return Theme.alpha(c, solid ? 1 : a);
    }

    signal popRequested(string kind)

    property bool cheatsheet: false
    property bool overview: false

    function current() {
        return solid ? "solid" : "flat";
    }

    function set(v) {
        if (v === solid)
            return;
        solid = v;
        applier.running = false;
        applier.command = ["system-manager", "look", current()];
        applier.running = true;
    }

    function toggle() {
        set(!solid);
    }

    Process { id: applier }

    FileView {
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/quickshell/look`
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.solid = text().trim() === "solid"
    }
}
