import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["clip", "clipdel"]
    readonly property var width: ({ clip: 1000, clipdel: 1000 })
    readonly property var grid: ["clip", "clipdel"]
    property var clip: []
    property bool clipLoaded: false
    property var clipReady: []
    readonly property string clipDir: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/palette/clip"

    function rows(lv) {
        if (!root.clipLoaded)
            return [];
        if (!root.clip.length)
            return PaletteSources.info("nothing copied yet");
        const all = root.clip.map(c => root.clipRow(c));
        if (lv.key === "clipdel")
            return all;
        return all.concat([{ key: "delete", label: "delete an entry", menu: "clipdel", action: true }, { key: "wipe", label: "wipe the history", ask: true, action: true }]);
    }

    function clipRow(c) {
        const m = /^\[\[ binary data (.+) (\w+) (\d+)x(\d+) \]\]$/.exec(c.text);
        if (!m)
            return { key: c.id, label: c.text };
        return { key: c.id, label: `image ${m[3]}×${m[4]}`, tint: { right: "number" }, right: `${m[2]} - ${m[1]}`, thumb: root.clipReady.includes(c.id) ? root.clipDir + "/" + c.id : "" };
    }

    function busy(lv) {
        return !root.clipLoaded;
    }

    function enter(lv) {
        clipProc.running = true;
    }

    function run(lv, it) {
        const k = it.key;
        if (lv.key === "clipdel") {
            Quickshell.execDetached(["sh", "-c", 'printf "%s\\n" "$1" | cliphist delete', "sh", k]);
            root.clip = root.clip.filter(c => c.id !== k);
            return;
        }
        if (k === "wipe") {
            Quickshell.execDetached(["cliphist", "wipe"]);
            return PaletteState.close();
        }
        PaletteState.close();
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | cliphist decode | wl-copy', "sh", k]);
    }

    Process {
        id: clipProc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.clip = text.split("\n").filter(l => l.indexOf("\t") > 0).slice(0, 300)
                    .map(l => ({ id: l.slice(0, l.indexOf("\t")), text: l.slice(l.indexOf("\t") + 1) }));
                root.clipLoaded = true;
                clipThumbs.command = ["sh", "-c", 'mkdir -p "$1"; d=$1; shift; '
                    + 'for f in "$d"/*; do [ -e "$f" ] || continue; case " $* " in *" ${f##*/} "*) ;; *) rm -f -- "$f" ;; esac; done; '
                    + 'for id; do [ -s "$d/$id" ] || { cliphist decode "$id" >"$d/.$id" 2>/dev/null && mv -f "$d/.$id" "$d/$id"; } && echo "$id"; done', "sh", root.clipDir]
                    .concat(root.clip.filter(c => c.text.startsWith("[[ binary data ")).map(c => c.id));
                clipThumbs.running = true;
            }
        }
    }

    Process {
        id: clipThumbs
        property var seen: []
        onStarted: clipThumbs.seen = []
        stdout: SplitParser {
            onRead: id => {
                clipThumbs.seen.push(id);
                if (!root.clipReady.includes(id) && !publish.running)
                    publish.start();
            }
        }
        onExited: {
            publish.stop();
            root.clipReady = clipThumbs.seen;
        }
    }

    Timer {
        id: publish
        interval: 120
        onTriggered: root.clipReady = Array.from(new Set(root.clipReady.concat(clipThumbs.seen)))
    }
}
