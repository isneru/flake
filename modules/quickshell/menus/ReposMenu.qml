import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["repos"]
    property var repos: []

    function rows(lv) {
        return root.repos.map(r => ({ key: r, label: r.split("/").pop() }));
    }

    function enter(lv) {
        reposProc.running = true;
    }

    function run(lv, it) {
        PaletteState.close();
        Menu.spawn(["kitty", "--directory", it.key, "-e", "nvim", "."]);
    }

    Process {
        id: reposProc
        command: ["sh", "-c", 'find -L "$HOME/repos" -maxdepth 1 -mindepth 1 -type d 2>/dev/null | sort']
        stdout: StdioCollector {
            onStreamFinished: root.repos = text.split("\n").filter(l => l)
        }
    }
}
