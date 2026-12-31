import QtQuick
import Quickshell
import "root:/singletons"

Item {
    id: root

    visible: false

    property string live: LocalSend.stripMode
    property string mode: ""
    property var t: null
    property real d: 0
    property var demo: null
    property string flashed: ""

    readonly property var liveT: demo ? demo.t : live === "ask" ? LocalSend.ask
        : live === "receiving" ? LocalSend.inRun
        : live === "waiting" || live === "sending" ? LocalSend.outT
        : live === "outcome" ? LocalSend.outcome : null

    readonly property bool incoming: mode === "ask" || mode === "receiving" || (mode === "outcome" && t?.dir === "in")
    readonly property bool ok: mode !== "outcome" || t?.state === "done"
    readonly property var files: {
        if (mode === "ask")
            return t?.files ?? [];
        if (mode === "receiving") {
            const got = t?.files ?? [];
            return (demo?.offered ?? LocalSend.offered).map(f => {
                const s = got.find(x => x.id === f.id);
                return s ? Object.assign({}, s, { saved: true }) : Object.assign({}, f, { path: "", saved: false, current: t?.name === f.name });
            });
        }
        if (mode === "outcome" && t?.dir === "in" && t.state === "done")
            return (t.files ?? []).map(f => Object.assign({}, f, { saved: true }));
        return [];
    }
    readonly property bool photos: !isText && files.length > 0 && files.every(f => (f.type ?? "").startsWith("image/"))
    readonly property bool isText: files.length === 1 && (files[0]?.preview ?? "") !== ""
    readonly property string link: isText && /^https?:\/\/\S+$/.test(files[0].preview.trim()) ? files[0].preview.trim() : ""
    readonly property string what: {
        const n = files.length || (t?.count ?? 0);
        if (isText)
            return "a message";
        if (n <= 1)
            return files.length ? (photos ? "a photo" : "a file") : (t?.name ?? "a file");
        return n + (photos ? " photos" : " files");
    }
    readonly property string pct: `${Math.floor(100 * (t?.sent ?? 0) / Math.max(1, t?.total ?? 1))}%`
    readonly property real progress: (mode === "receiving" || mode === "sending") ? (t?.sent ?? 0) / Math.max(1, t?.total ?? 1) : 0
    readonly property string peer: mode === "receiving" ? (demo?.from ?? LocalSend.offeredFrom) : mode === "ask" ? (t?.alias ?? "") : (t?.peer ?? "")
    readonly property string title: {
        switch (mode) {
        case "ask":
            return isText ? `${peer} sent a message: ${files[0].preview}` : `${peer} wants to send you ${what}`;
        case "receiving":
            return `receiving ${what} from ${peer}`;
        case "waiting":
            return `waiting for ${peer} to accept ${what}`;
        case "sending":
            return `sending ${what} to ${peer}`;
        case "outcome":
            if (t?.state === "done")
                return t.dir === "in" ? (isText ? `${peer}: ${files[0].preview}` : `${peer} sent you ${what}`) : `sent ${what} to ${peer}`;
            if (t?.state === "declined")
                return t.dir === "in" ? `declined ${what} from ${peer}` : `${peer} declined ${what}`;
            if (t?.state === "cancelled")
                return `cancelled ${what}`;
            if (t?.state === "expired")
                return t.dir === "in" ? `missed ${what} from ${peer}` : `${peer} did not answer`;
            return `transfer failed${t?.error ? ": " + t.error : ""}`;
        }
        return "";
    }
    readonly property bool canTrust: mode === "outcome" && t?.dir === "in" && t.state === "done" && (t.fingerprint ?? "") !== "" && !LocalSend.isTrusted(t.fingerprint) && LocalSend.peers.some(p => p.fingerprint === t.fingerprint)
    readonly property var paths: files.filter(f => f.saved).map(f => f.path)

    readonly property var acts: {
        switch (mode) {
        case "ask":
            return [{ k: "accept", key: "Enter", label: "accept", primary: true }, { k: "decline", key: "Esc", label: "decline" }];
        case "receiving":
        case "waiting":
        case "sending":
            return [{ k: "hide", key: "Esc", label: "hide" }, { k: "cancel", key: "X", label: "cancel" }];
        case "outcome":
            if (t?.dir === "in" && t.state === "done") {
                if (link)
                    return [{ k: "link", key: "Enter", label: "open link", primary: true }, { k: "text", key: "C", label: "copy link", done: "copied" }, { k: "close", key: "Esc", label: "close" }];
                if (isText)
                    return [{ k: "text", key: "Enter", label: "copy text", done: "copied", primary: true }, { k: "close", key: "Esc", label: "close" }];
                const one = paths.length === 1;
                return [
                    { k: "open", key: "Enter", label: one ? "open" : "open all", primary: true },
                    { k: "yazi", key: "F", label: "show in yazi" },
                    { k: "path", key: "Y", label: one ? "copy path" : "copy paths", done: "copied" },
                    { k: "file", key: "C", label: one ? "copy file" : "copy files", done: "copied" },
                    { k: "shelf", key: "S", label: "to shelf", done: "shelved" }
                ].concat(canTrust ? [{ k: "trust", key: "T", label: "trust " + peer, done: "trusted" }] : []).concat([{ k: "close", key: "Esc", label: "close" }]);
            }
            return [{ k: "close", key: "Esc", label: "close" }];
        }
        return [];
    }

    function act(k) {
        switch (k) {
        case "accept":
            LocalSend.accept(t.id);
            break;
        case "decline":
            LocalSend.deny(t.id);
            break;
        case "hide":
        case "close":
            LocalSend.hideStrip();
            break;
        case "cancel":
            LocalSend.cancel(t.id);
            break;
        case "open":
            for (const p of paths)
                LocalSend.openFile(p);
            LocalSend.hideStrip();
            break;
        case "yazi":
            LocalSend.showInYazi(paths[0]);
            LocalSend.hideStrip();
            break;
        case "path":
            LocalSend.copyPaths(paths);
            break;
        case "file":
            LocalSend.copyFiles(paths);
            break;
        case "shelf":
            Shelf.add(paths);
            break;
        case "text":
            LocalSend.copyText(paths[0]);
            break;
        case "link":
            Menu.spawn(["vela", link]);
            LocalSend.hideStrip();
            break;
        case "trust":
            LocalSend.trust(t.fingerprint, t.peer);
            break;
        }
    }

    function extOf(name) {
        const parts = name.split(".");
        return (parts.length > 1 ? parts.pop().toLowerCase() : "file").slice(0, 5);
    }

    function flash(k) {
        flashed = k;
        flashTimer.restart();
    }

    Timer {
        id: flashTimer
        interval: 1200
        onTriggered: root.flashed = ""
    }

    Binding {
        target: root
        property: "t"
        value: root.liveT
        when: root.live !== "" && root.live === root.mode
        restoreMode: Binding.RestoreNone
    }

    signal crossing

    onLiveChanged: swap()
    Component.onCompleted: if (live !== "") {
        mode = live;
        t = liveT;
        d = 1;
    }

    function swap() {
        if (live === "") {
            enter.stop();
            leave.restart();
            return;
        }
        if (mode === "" || leave.running || d === 0) {
            leave.stop();
            mode = live;
            t = liveT;
            enter.restart();
            return;
        }
        if (live !== mode)
            crossing();
    }

    function commit() {
        if (live === "")
            return;
        mode = live;
        t = liveT;
    }

    NumberAnimation {
        id: enter
        target: root
        property: "d"
        to: 1
        duration: 320
        easing.type: Easing.OutCubic
    }

    NumberAnimation {
        id: leave
        target: root
        property: "d"
        to: 0
        duration: 260
        easing.type: Easing.InCubic
        onFinished: root.mode = ""
    }
}
