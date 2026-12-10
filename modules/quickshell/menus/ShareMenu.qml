import QtQuick
import Quickshell
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["share", "shareitem", "sharepeers"]
    readonly property var targets: ["share"]
    readonly property var visual: ({ share: "ShareView" })
    readonly property var drawn: ["share"]
    readonly property var cols: ({ share: 6 })
    readonly property string home: Quickshell.env("HOME")
    property var marked: []

    function rows(lv) {
        switch (lv.key) {
        case "share": return root.shareRows();
        case "shareitem": return root.itemRows(lv.what);
        case "sharepeers": return LocalSend.peers.map(p => ({ key: p.fingerprint, label: Menu.line(p.alias), right: p.deviceModel || p.deviceType || "device" }))
            .concat([{ key: ":rescan", label: "rescan" }]);
        }
        return [];
    }

    function emptyText(lv) {
        return lv.key === "sharepeers" ? "Looking for devices." : "";
    }

    function tilde(p) {
        return p.startsWith(root.home) ? "~" + p.slice(root.home.length) : p;
    }

    function whatOf(paths) {
        return { paths: paths, text: "", label: paths.length === 1 ? Shelf.name(paths[0]) : paths.length + " files" };
    }

    function shareRows() {
        const marks = root.marked;
        const files = Shelf.items.map(i => {
            const group = marks.length > 1 && marks.includes(i.path);
            const what = root.whatOf(group ? marks : [i.path]);
            return {
                key: i.path, label: Shelf.name(i.path), path: i.path,
                kind: i.state === "dir" ? "dir" : i.state === "missing" ? "missing" : "file",
                image: Shelf.isImage(i), size: Shelf.fmtSize(i.size), dir: root.tilde(Shelf.dir(i.path)),
                on: marks.includes(i.path), menu: "shareitem", title: group ? what.label : Menu.name(Shelf.name(i.path)), args: { what: what },
                hint: "[Enter] open, copy or send   [Ctrl+Enter] mark   [drag] onto a device"
            };
        });
        const msg = LocalSend.compose ? [{
            key: ":msg", label: Menu.line(LocalSend.compose), kind: "message", body: LocalSend.compose,
            menu: "shareitem", title: "message", args: { what: { paths: [], text: LocalSend.compose, label: "a message" } },
            hint: "[Enter] send, copy or edit   [drag] onto a device"
        }] : [];
        const acts = [{ key: ":add", label: "add a file", action: true, menu: "browse", title: "~", args: { dir: root.home, purpose: "shelf", home: "share" } },
            { key: ":paste", label: "paste", action: true }];
        if (!LocalSend.compose)
            acts.push({ key: ":write", label: "write a message", action: true, menu: "input", title: "message", args: { target: "share" } });
        acts.push({ key: ":devices", label: "devices", action: true, menu: "trusted", title: "trusted devices" });
        if (Shelf.items.length)
            acts.push({ key: ":clear", label: "clear", action: true, ask: true, askLabel: "clear the shelf" });
        return files.concat(msg, acts);
    }

    function sendRows(w) {
        if (!LocalSend.alive)
            return PaletteSources.info("LocalSend is not running.");
        const folders = !w.text && root.sendable(w.paths).length < w.paths.length;
        const list = LocalSend.targets.map(d => ({ key: "send:" + d.fingerprint, label: "send to " + Menu.name(d.alias),
            right: !d.visible ? "not visible" : folders ? "files only" : "" }));
        list.push({ key: ":other", label: "send to another device", menu: "sharepeers", title: "send to", args: { what: w } });
        list[0] = Object.assign({}, list[0], { section: "send" });
        return list;
    }

    function itemRows(w) {
        if (w.text)
            return root.sendRows(w).concat(Menu.rows([["edit", "edit"], ["copyText", "copy the text"], ["remove", "remove"]]));
        const one = w.paths.length === 1;
        const there = Shelf.items.filter(i => w.paths.includes(i.path) && i.state !== "missing");
        const list = [];
        if (there.length) {
            list.push({ key: "open", label: one ? "open" : "open all" });
            if (one)
                list.push({ key: "reveal", label: "show in the folder" });
            list.push({ key: "copy", label: one ? "copy the file" : "copy the files" }, { key: "copyPath", label: one ? "copy the path" : "copy the paths" });
        }
        const out = root.sendable(w.paths).length ? root.sendRows(w) : [];
        return list.concat(out, [{ key: "remove", label: "remove from the shelf" }]);
    }

    function sendable(paths) {
        return Shelf.items.filter(i => paths.includes(i.path) && i.state === "file").map(i => i.path);
    }

    function enter(lv) {
        if (lv.key === "share")
            LocalSend.wake();
        if (lv.key === "sharepeers")
            LocalSend.scan();
    }

    function hide() {
        root.marked = [];
    }

    function mark(lv, it) {
        if (lv.key !== "share" || !it.path)
            return;
        root.marked = root.marked.includes(it.path) ? root.marked.filter(p => p !== it.path) : root.marked.concat([it.path]);
    }

    function deliver(fp, w) {
        const peer = LocalSend.peers.find(p => p.fingerprint === fp);
        if (!peer) {
            const alias = LocalSend.targets.find(d => d.fingerprint === fp)?.alias ?? "That device";
            BareState.showOsd("lsdone", { label: alias + " is not visible", sub: "open LocalSend on it", bad: true });
            LocalSend.scan();
            return false;
        }
        const paths = root.sendable(w.paths);
        if (w.text) {
            LocalSend.send({ cmd: "send", peer: fp, text: w.text });
            LocalSend.clearCompose();
        } else if (paths.length) {
            LocalSend.send({ cmd: "send", peer: fp, paths: paths });
            root.marked = [];
        } else {
            BareState.showOsd("lsdone", { label: "Nothing to send", sub: "folders and missing files cannot be sent", bad: true });
            return false;
        }
        return true;
    }

    function chosen() {
        const it = PaletteState.current;
        if (root.marked.length && !(it?.key === ":msg"))
            return root.whatOf(root.marked);
        return it?.args?.what ?? null;
    }

    function sendChosen(fp) {
        const w = root.chosen();
        if (!w) {
            BareState.showOsd("lsdone", { label: "Pick a file first", sub: "or drag one onto the device", bad: true });
            return false;
        }
        return root.deliver(fp, w);
    }

    function pickPeer(w) {
        if (w)
            PaletteState.push({ key: "sharepeers", title: "send to", what: w });
    }

    function submit(lv, text) {
        LocalSend.compose = text;
        PaletteState.back();
    }

    function run(lv, it) {
        const S = PaletteState, k = it.key;
        if (lv.key === "share") {
            if (k === ":paste")
                LocalSend.paste("shelf");
            else if (k === ":clear") {
                Shelf.clear();
                root.marked = [];
            }
            return;
        }
        if (lv.key === "sharepeers") {
            if (k === ":rescan")
                return LocalSend.scan();
            if (root.deliver(k, lv.what))
                S.close();
            return;
        }
        const w = lv.what;
        if (k.startsWith("send:")) {
            if (root.deliver(k.slice(5), w))
                S.close();
            return;
        }
        if (w.text) {
            if (k === "edit") {
                S.back();
                S.push({ key: "input", title: "message", target: "share" });
                S.query = w.text;
                return;
            }
            if (k === "remove") {
                LocalSend.clearCompose();
                return S.back();
            }
            S.close();
            return Quickshell.execDetached(["wl-copy", "--", w.text]);
        }
        if (k === "remove") {
            for (const p of w.paths)
                Shelf.remove(p);
            root.marked = root.marked.filter(p => !w.paths.includes(p));
            return S.back();
        }
        const there = Shelf.items.filter(i => w.paths.includes(i.path) && i.state !== "missing");
        S.close();
        if (k === "open")
            return there.forEach(i => Shelf.open(i.path));
        if (k === "reveal")
            return there.length ? Shelf.reveal(there[0]) : null;
        if (k === "copy")
            return LocalSend.copyFiles(there.map(i => i.path));
        return LocalSend.copyPaths(there.map(i => i.path));
    }
}
