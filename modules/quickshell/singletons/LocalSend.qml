pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Singleton {
    id: root

    readonly property string dir: (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/quickshell/localsend"

    property var peers: []
    property var incoming: []
    property var transfers: []
    property string alias: ""
    property string dest: ""
    property bool alive: false

    readonly property var ask: incoming.length > 0 ? incoming[0] : null
    readonly property var running: transfers.find(t => t.state === "running") ?? null

    property bool seeded: false
    property string lastDone: ""
    function finished(list) {
        return list.find(x => ["done", "declined", "failed", "cancelled", "expired"].includes(x.state)) ?? null;
    }

    onTransfersChanged: {
        const t = finished(transfers);
        if (!t || t.id === lastDone)
            return;
        lastDone = t.id;
        if (t.dir === "in" && t.state === "done" && (t.files ?? []).length) {
            arrival = t;
            if (t.id === hiddenId) {
                unseen = true;
                unseenTimer.restart();
            } else
                show(t);
            return;
        }
        if (t.id === hiddenId && t.state === "done")
            return;
        show(t);
    }

    readonly property var trusted: Persist.trusted
    readonly property var targets: trusted.map(d => {
        const live = peers.find(p => p.fingerprint === d.fingerprint);
        return { fingerprint: d.fingerprint, alias: live?.alias ?? d.alias, visible: !!live };
    })

    function isTrusted(fingerprint) {
        return trusted.some(d => d.fingerprint === fingerprint);
    }

    function trust(fingerprint, alias) {
        if (fingerprint && !isTrusted(fingerprint))
            Persist.setTrusted(trusted.concat([{ fingerprint: fingerprint, alias: alias }]));
    }

    function untrust(fingerprint) {
        Persist.setTrusted(trusted.filter(d => d.fingerprint !== fingerprint));
    }

    function toggleTrust(fingerprint) {
        if (isTrusted(fingerprint))
            untrust(fingerprint);
        else
            trust(fingerprint, peers.find(p => p.fingerprint === fingerprint)?.alias ?? fingerprint);
    }

    readonly property var waiting: transfers.find(t => t.dir === "out" && t.state === "asking") ?? null

    function beam(urls, text, fingerprint) {
        const target = targets.find(d => d.fingerprint === fingerprint);
        if (!target)
            return false;
        if (!target.visible) {
            BareState.showOsd("lsdone", { label: target.alias + " is not visible", sub: "open LocalSend on it", bad: true });
            scan();
            return false;
        }
        const paths = decodeAll(urls);
        const body = paths.length ? "" : (text || urls.map(String).join("\n")).trim();
        if (!paths.length && !body)
            return false;
        if (paths.length)
            send({ cmd: "send", peer: fingerprint, paths: paths });
        else
            send({ cmd: "send", peer: fingerprint, text: body });
        return true;
    }

    property var queued: null

    function beamWaking(urls, fingerprint) {
        const target = targets.find(d => d.fingerprint === fingerprint);
        if (!target)
            return false;
        if (target.visible)
            return beam(urls, "", fingerprint);
        queued = { urls: urls, fingerprint: fingerprint };
        BareState.showOsd("lsdone", { label: "waking " + target.alias, sub: "sending as soon as it answers" });
        send({ cmd: "wake" });
        queueTimer.restart();
        return true;
    }

    function flushQueued() {
        const q = queued;
        queued = null;
        queueTimer.stop();
        beam(q.urls, "", q.fingerprint);
    }

    onTargetsChanged: {
        if (queued && targets.some(d => d.fingerprint === queued.fingerprint && d.visible))
            flushQueued();
    }

    Timer {
        id: queueTimer
        interval: 6000
        onTriggered: if (root.queued) root.flushQueued()
    }

    property var arrival: null
    property var outcome: null
    property string hiddenId: ""
    property var offered: []
    property string offeredFrom: ""
    property bool unseen: false
    property bool stripHovered: false

    readonly property var inRun: running?.dir === "in" ? running : null
    readonly property var outT: transfers.find(t => t.dir === "out" && (t.state === "asking" || t.state === "running")) ?? null
    readonly property string stripMode: ask ? "ask"
        : inRun && inRun.id !== hiddenId ? "receiving"
        : outT && outT.id !== hiddenId ? (outT.state === "asking" ? "waiting" : "sending")
        : outcome ? "outcome" : ""

    function show(t) {
        outcome = t;
        outcomeTimer.interval = t.dir === "in" && t.state === "done" ? 60000 : 4000;
        outcomeTimer.restart();
    }

    function hideStrip() {
        if (stripMode === "receiving")
            hiddenId = inRun.id;
        else if (stripMode === "waiting" || stripMode === "sending")
            hiddenId = outT.id;
        else if (stripMode === "outcome")
            outcome = null;
    }

    function openStrip() {
        if (inRun || outT) {
            hiddenId = "";
            return;
        }
        if (unseen && arrival) {
            unseen = false;
            show(arrival);
        }
    }

    Timer {
        id: outcomeTimer
        onTriggered: {
            if (root.stripHovered) {
                restart();
                return;
            }
            const t = root.outcome;
            if (t?.dir === "in" && t.state === "done") {
                root.unseen = true;
                unseenTimer.restart();
            }
            root.outcome = null;
        }
    }

    Timer {
        id: unseenTimer
        interval: 300000
        onTriggered: root.unseen = false
    }

    function openFile(path) {
        Quickshell.execDetached(["xdg-open", path]);
    }

    function showInYazi(path) {
        Menu.spawn(["env", "YAZI_BAR=1", "kitty", "--class", "yazi", "yazi", path]);
    }

    function copyPaths(paths) {
        Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | wl-copy', "sh", paths.join("\n")]);
    }

    function copyFiles(paths) {
        Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | wl-copy --type x-special/gnome-copied-files', "sh", "copy\n" + paths.map(Shelf.uri).join("\n")]);
    }

    function copyText(path) {
        Quickshell.execDetached(["sh", "-c", 'wl-copy < "$1"', "sh", path]);
    }

    function deviceIcon(kind) {
        switch (kind) {
        case "mobile": return "smartphone";
        case "web": return "public";
        case "headless": return "terminal";
        case "server": return "dns";
        default: return "computer";
        }
    }

    function fileIcon(f) {
        const mime = (f?.type ?? "").split("/")[0];
        if (mime === "image") return "image";
        if (mime === "video") return "movie";
        if (mime === "audio") return "music_note";
        if (mime === "text") return "description";
        const e = (f?.name ?? "").split(".").pop().toLowerCase();
        if (e === "pdf") return "picture_as_pdf";
        if (["zip", "tar", "gz", "xz", "zst", "7z", "rar"].includes(e)) return "folder_zip";
        return "draft";
    }

    function fmtSize(n) {
        return Shelf.fmtSize(n) || "0 B";
    }

    function fmtBytes(n) {
        return String(n ?? 0).replace(/\B(?=(\d{3})+(?!\d))/g, " ") + " B";
    }

    function fmtWhen(iso) {
        if (!iso)
            return "";
        const d = new Date(iso);
        if (isNaN(d.getTime()))
            return iso;
        const now = new Date();
        const clock = Qt.formatDateTime(d, "HH:mm");
        if (d.toDateString() === now.toDateString())
            return "today " + clock;
        if (d.getFullYear() === now.getFullYear())
            return Qt.formatDateTime(d, "d MMM ") + clock;
        return Qt.formatDateTime(d, "d MMM yyyy ") + clock;
    }

    function summary(req) {
        const n = req?.count ?? 0;
        return n === 1 ? (req.files[0]?.name ?? "a file") : n + " files";
    }

    property var outbox: []

    function decodeAll(urls) {
        const out = [];
        for (const u of urls) {
            const p = Shelf.decode(u);
            if (p && !out.includes(p))
                out.push(p);
        }
        return out;
    }

    function stage(urls) {
        const fresh = decodeAll(urls).filter(p => !outbox.includes(p));
        if (fresh.length)
            outbox = outbox.concat(fresh);
        return fresh.length;
    }

    function stageShelf() {
        return stage(Shelf.items.filter(i => i.state === "file").map(i => i.path));
    }

    property var sizes: ({})
    readonly property int outboxBytes: outbox.reduce((n, p) => n + (sizes[p] ?? 0), 0)

    onOutboxChanged: probe()

    Process {
        id: sizer
        stdout: StdioCollector {
            onStreamFinished: {
                const seen = ({});
                for (const line of text.split("\n")) {
                    const tab = line.indexOf("\t");
                    if (tab < 0)
                        continue;
                    seen[line.slice(tab + 1)] = parseInt(line.slice(0, tab)) || 0;
                }
                root.sizes = seen;
            }
        }
    }

    function probe() {
        if (!outbox.length || sizer.running)
            return;
        sizer.command = ["sh", "-c",
            'for p in "$@"; do printf "%s\t%s\n" "$(du -sb "$p" 2>/dev/null | cut -f1)" "$p"; done',
            "sh"].concat(outbox);
        sizer.running = true;
    }

    property string compose: ""

    readonly property string pasteScript: `
        dir=$XDG_RUNTIME_DIR
        [ -n "$dir" ] || dir=/tmp
        dir=$dir/quickshell/localsend/outbox
        types=$(wl-paste --list-types 2>/dev/null || true)
        has() { printf "%s\\n" "$types" | grep -qx "$1"; }
        uris() { sed -e 's/\\r$//' -e '/^#/d' -e '/^$/d' -e '/^copy$/d' -e '/^cut$/d'; }

        if has x-special/gnome-copied-files; then
            printf "files\\n"
            wl-paste --type x-special/gnome-copied-files | uris
        elif has text/uri-list; then
            printf "files\\n"
            wl-paste --type text/uri-list | uris
        else
            bin=$(printf "%s\\n" "$types" | grep -m1 "^image/" || true)
            [ -n "$bin" ] || bin=$(printf "%s\\n" "$types" \\
                | grep -E "^(audio|video|application|font|model)/" \\
                | grep -vE "x-internal|-source-|x-qt-image" | head -n1)
            if [ -n "$bin" ]; then
                mkdir -p "$dir"
                find "$dir" -maxdepth 1 -type f -mtime +0 -delete 2>/dev/null
                ext=$(printf %s "$bin" | cut -d/ -f2 | sed -e 's/^x-//' -e 's/[;+].*$//')
                case "$ext" in
                jpeg) ext=jpg ;;
                octet-stream) ext=bin ;;
                esac
                f=$dir/clipboard-$(date +%Y%m%d-%H%M%S).$ext
                wl-paste --type "$bin" > "$f" && printf "files\\n%s\\n" "$f"
            else
                body=$(wl-paste --no-newline 2>/dev/null)
                if [ -e "$body" ]; then
                    printf "files\\n%s\\n" "$body"
                else
                    printf "text\\n%s" "$body"
                fi
            fi
        fi
    `

    Process {
        id: paster
        command: ["sh", "-c", root.pasteScript]
        stdout: StdioCollector {
            onStreamFinished: {
                const nl = text.indexOf("\n");
                if (nl < 0)
                    return;
                const body = text.slice(nl + 1);
                const files = body.split("\n").filter(l => l.length);
                if (text.slice(0, nl) === "files" && root.pasteTo === "shelf")
                    Shelf.add(files);
                else if (text.slice(0, nl) === "files")
                    root.stage(files);
                else if (body)
                    root.compose = body;
            }
        }
    }

    property string pasteTo: ""

    function paste(where) {
        if (paster.running)
            return;
        root.pasteTo = where ?? "";
        paster.running = true;
    }

    function clearCompose() {
        compose = "";
    }

    function sendText(peer) {
        if (!compose || !peer)
            return;
        send({ cmd: "send", peer: peer.fingerprint, text: compose });
        compose = "";
    }

    readonly property bool armed: outbox.length > 0 || compose.length > 0

    function unstage(path) {
        outbox = outbox.filter(p => p !== path);
    }

    function clearOutbox() {
        outbox = [];
    }

    function sendTo(peer) {
        if (!peer)
            return;
        if (compose) {
            sendText(peer);
            return;
        }
        if (!outbox.length)
            return;
        send({ cmd: "send", peer: peer.fingerprint, paths: outbox });
        outbox = [];
    }

    function sendPaths(peer, urls) {
        const paths = decodeAll(urls);
        if (paths.length && peer)
            send({ cmd: "send", peer: peer.fingerprint, paths: paths });
        return paths.length;
    }

    function name(path) {
        return path.slice(path.lastIndexOf("/") + 1);
    }

    property bool scanning: false
    property real wokeAt: 0

    function wake() {
        const now = Date.now();
        if (now - wokeAt < 15000)
            return;
        wokeAt = now;
        send({ cmd: "wake" });
    }

    function scan() {
        send({ cmd: "scan" });
        scanning = true;
        scanTimer.restart();
    }

    Timer {
        id: scanTimer
        interval: 2500
        onTriggered: root.scanning = false
    }

    function accept(id) {
        const req = incoming.find(r => r.id === id);
        offered = req?.files ?? [];
        offeredFrom = req?.alias ?? "";
        hiddenId = "";
        send({ cmd: "accept", id: id });
    }
    function deny(id) { send({ cmd: "deny", id: id }); }
    function cancel(id) { send({ cmd: "cancel", id: id }); }

    function send(cmd) {
        writer.createObject(root, {
            fifo: dir + "/control",
            payload: JSON.stringify(cmd) + "\n"
        });
    }

    FileView {
        id: file
        path: root.dir + "/state.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.apply(text())
        onLoadFailed: root.clear()
    }

    Timer {
        running: true
        repeat: true
        interval: (root.ask || root.running) ? 250 : (root.alive ? 2000 : 4000)
        onTriggered: file.reload()
    }

    function put(cur, next) {
        return JSON.stringify(cur) === JSON.stringify(next) ? cur : next;
    }

    function apply(txt) {
        try {
            const j = JSON.parse(txt);
            peers = put(peers, j.peers ?? []);
            incoming = put(incoming, j.incoming ?? []);
            if (!seeded) {
                seeded = true;
                lastDone = finished(j.transfers ?? [])?.id ?? "";
            }
            transfers = put(transfers, j.transfers ?? []);
            alias = j.self?.alias ?? "";
            dest = j.self?.dest ?? "";
            alive = true;
        } catch (e) {
            clear();
        }
    }

    function clear() {
        peers = [];
        incoming = [];
        transfers = [];
        alive = false;
    }

    Component {
        id: writer

        Process {
            required property string fifo
            required property string payload

            command: ["timeout", "5", "sh", "-c", 'test -p "$1" && exec cat > "$1"', "sh", fifo]
            running: true
            stdinEnabled: true

            onStarted: {
                write(payload);
                stdinEnabled = false;
            }
            onExited: destroy()
        }
    }
}
