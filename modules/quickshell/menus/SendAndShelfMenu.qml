import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["trusted", "browse"]
    readonly property string home: Quickshell.env("HOME")
    readonly property var imageExts: ["png", "jpg", "jpeg", "gif", "webp", "bmp", "avif"]
    property var dirs: ({})

    function rows(lv) {
        return lv.key === "trusted" ? root.trustedRows() : root.browseRows(lv);
    }

    function enter(lv) {
        if (lv.key === "browse")
            root.list(lv.dir);
    }

    function run(lv, it) {
        const S = PaletteState, k = it.key;
        if (lv.key === "trusted")
            return k === ":rescan" ? LocalSend.scan() : LocalSend.toggleTrust(k);
        Shelf.add([(lv.dir === "/" ? "" : lv.dir) + "/" + k]);
        return S.popTo(lv.home ?? "share");
    }

    function trustedRows() {
        const seen = LocalSend.peers.map(p => ({ key: p.fingerprint, label: Menu.line(p.alias), right: p.deviceModel || p.deviceType || "device" }));
        const gone = LocalSend.targets.filter(d => !d.visible).map(d => ({ key: d.fingerprint, label: Menu.line(d.alias), right: "not visible" }));
        return seen.concat(gone).map(r => Object.assign(r, { box: "check", on: LocalSend.isTrusted(r.key) }))
            .concat([{ key: ":rescan", label: "rescan" }]);
    }

    function browseRows(lv) {
        const entries = root.dirs[lv.dir];
        if (!entries)
            return PaletteSources.info("reading the folder");
        const up = lv.dir === "/" ? [] : [{ key: "..", label: "../", menu: "browse", title: root.tilde(root.parent(lv.dir)), args: { dir: root.parent(lv.dir), home: lv.home } }];
        return up.concat(entries.map(e => e.dir
            ? { key: e.name, label: e.name + "/", menu: "browse", title: root.tilde(lv.dir + "/" + e.name), args: { dir: (lv.dir === "/" ? "" : lv.dir) + "/" + e.name, home: lv.home } }
            : { key: e.name, label: e.name, thumb: root.isImage(e.name) ? lv.dir + "/" + e.name : "" }));
    }

    function parent(dir) {
        const p = dir.replace(/\/[^/]*$/, "");
        return p || "/";
    }

    function tilde(dir) {
        return dir.startsWith(root.home) ? "~" + dir.slice(root.home.length) : dir;
    }

    function isImage(name) {
        return root.imageExts.indexOf(name.split(".").pop().toLowerCase()) >= 0;
    }

    function list(dir) {
        const p = dirProc.createObject(root, { dir: dir });
        p.running = true;
    }

    Component {
        id: dirProc
        Process {
            id: proc
            property string dir
            command: ["sh", "-c", 'cd "$1" 2>/dev/null || exit 0; find -L . -mindepth 1 -maxdepth 1 -not -name ".*" -type d -printf "d\\t%f\\n" 2>/dev/null | sort; '
                + 'find -L . -mindepth 1 -maxdepth 1 -not -name ".*" -type f -printf "f\\t%f\\n" 2>/dev/null | sort', "sh", proc.dir]
            stdout: StdioCollector {
                onStreamFinished: {
                    const next = Object.assign({}, root.dirs);
                    next[proc.dir] = text.split("\n").filter(l => l).map(l => ({ dir: l[0] === "d", name: l.slice(2) }));
                    root.dirs = next;
                    proc.destroy();
                }
            }
        }
    }
}
