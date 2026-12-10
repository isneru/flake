import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["send", "peers", "trusted", "browse", "shelf", "shelfitem"]
    readonly property var targets: ["send"]
    readonly property string home: Quickshell.env("HOME")
    readonly property var imageExts: ["png", "jpg", "jpeg", "gif", "webp", "bmp", "avif"]
    property var dirs: ({})

    function rows(lv) {
        switch (lv.key) {
        case "send": return root.sendRows();
        case "peers": return LocalSend.peers.map(p => ({ key: p.fingerprint, label: Menu.line(p.alias), right: p.deviceModel || p.deviceType || "device" }))
            .concat([{ key: ":rescan", label: "rescan" }]);
        case "trusted": return root.trustedRows();
        case "browse": return root.browseRows(lv);
        case "shelf": return root.shelfRows();
        }
        return [["open", "open"], ["reveal", "reveal"], ["copy", "copy the file"], ["copyPath", "copy the path"], ["send", "send"], ["remove", "remove"]]
            .map(r => ({ key: r[0], label: r[1] }));
    }

    function header(lv) {
        if (lv.key !== "send")
            return [];
        const s = root.sendState();
        return s && s !== "down" ? [{ type: "text", label: "staged: " + s }] : [];
    }

    function enter(lv) {
        if (lv.key === "send" || lv.key === "shelf")
            LocalSend.wake();
        if (lv.key === "browse")
            root.list(lv.dir);
    }

    function run(lv, it) {
        const S = PaletteState, k = it.key;
        switch (lv.key) {
        case "send":
            if (k === "clipboard")
                return LocalSend.paste();
            if (k === "shelf")
                return LocalSend.stageShelf();
            if (k === "clear") {
                LocalSend.clearOutbox();
                LocalSend.clearCompose();
            }
            return;
        case "peers":
            if (k === ":rescan")
                return LocalSend.scan();
            S.close();
            return root.sendTo(k);
        case "trusted":
            if (k === ":rescan")
                return LocalSend.scan();
            return LocalSend.toggleTrust(k);
        case "browse": {
            const path = (lv.dir === "/" ? "" : lv.dir) + "/" + k;
            if (lv.purpose === "send") {
                LocalSend.stage([path]);
                return S.popTo("send");
            }
            Shelf.add([path]);
            return S.popTo(lv.home ?? "shelf");
        }
        case "shelf":
            if (k === ":clear")
                Shelf.clear();
            return;
        }
        const path = lv.path;
        if (k === "remove") {
            Shelf.remove(path);
            return S.back();
        }
        if (k === "send") {
            LocalSend.stage([path]);
            return S.push({ key: "send", title: "send" });
        }
        S.close();
        if (k === "open")
            return Shelf.open(path);
        if (k === "reveal") {
            const i = Shelf.items.find(x => x.path === path);
            return i ? Shelf.reveal(i) : null;
        }
        return k === "copy" ? Shelf.copyFile(path) : Shelf.copyPath(path);
    }

    function submit(lv, text) {
        LocalSend.compose = text;
        PaletteState.back();
    }

    function sendWhat() {
        const n = LocalSend.outbox.length;
        const parts = [];
        if (LocalSend.compose)
            parts.push("a message");
        if (n)
            parts.push(n === 1 ? LocalSend.name(LocalSend.outbox[0]) : n + " files");
        return parts.join(" and ");
    }

    function sendState() {
        return LocalSend.alive ? root.sendWhat() : "down";
    }

    function sendTo(fingerprint) {
        const peer = LocalSend.peers.find(x => x.fingerprint === fingerprint);
        if (!peer)
            return "no such device";
        if (!LocalSend.armed)
            return "nothing staged";
        const what = root.sendWhat();
        const both = LocalSend.compose && LocalSend.outbox.length;
        LocalSend.sendTo(peer);
        if (both)
            LocalSend.sendTo(peer);
        BareState.showOsd("lsdone", { label: "Sending to " + peer.alias, sub: what + ", waiting for them to accept" });
        return "sending to " + peer.alias;
    }

    function sendRows() {
        const state = root.sendState();
        if (state === "down")
            return PaletteSources.info("The LocalSend daemon is not running.");
        const list = [];
        if (state)
            list.push({ key: "to", label: "send to a device", menu: "peers", title: "device" });
        list.push({ key: "file", label: "add a file", menu: "browse", title: "~", args: { dir: root.home, purpose: "send" } },
            { key: "clipboard", label: "add the clipboard" }, { key: "shelf", label: "add the shelf" },
            { key: "text", label: "write a message", menu: "input", title: "message", args: { target: "send" } });
        if (state)
            list.push({ key: "clear", label: "clear everything" });
        list.push({ key: "trusted", label: "trusted devices", menu: "trusted", title: "trusted devices" });
        return list;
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
            return PaletteSources.info("Reading the folder.");
        const up = lv.dir === "/" ? [] : [{ key: "..", label: "../", menu: "browse", title: root.tilde(root.parent(lv.dir)), args: { dir: root.parent(lv.dir), purpose: lv.purpose, home: lv.home } }];
        return up.concat(entries.map(e => e.dir
            ? { key: e.name, label: e.name + "/", menu: "browse", title: root.tilde(lv.dir + "/" + e.name), args: { dir: (lv.dir === "/" ? "" : lv.dir) + "/" + e.name, purpose: lv.purpose, home: lv.home } }
            : { key: e.name, label: e.name, thumb: root.isImage(e.name) ? lv.dir + "/" + e.name : "" }));
    }

    function shelfRows() {
        const list = Shelf.items.map(i => ({
            key: i.path,
            label: Shelf.name(i.path) + (i.state === "dir" ? "/" : ""),
            detail: "(" + Shelf.dir(i.path).replace(root.home, "~") + ")" + (i.state === "missing" ? " [missing]" : ""),
            thumb: Shelf.isImage(i) ? i.path : "",
            menu: "shelfitem", title: Menu.name(Shelf.name(i.path)), args: { path: i.path }
        }));
        list.push({ key: ":add", label: "add a file", menu: "browse", title: "~", args: { dir: root.home, purpose: "shelf" } });
        if (Shelf.items.length)
            list.push({ key: ":clear", label: "clear the shelf" });
        return list;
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
