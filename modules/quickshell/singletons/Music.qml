pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Singleton {
    id: root

    property var home: []
    property double homeAt: 0
    property bool loading: false
    property var results: []
    property string resultsFor: ""
    property string want: ""
    property string error: ""
    property var queue: []
    property int pos: -1
    property bool auth: false
    property bool down: false
    property int seq: 0
    property var pending: ({})
    property Socket sock: null

    readonly property bool ready: root.sock?.connected ?? false
    readonly property var current: root.pos >= 0 ? (root.queue[root.pos] ?? null) : null

    function send(cmd, args, done) {
        if (!root.ready)
            return false;
        const id = ++root.seq;
        if (done)
            root.pending[id] = done;
        root.sock.write(JSON.stringify(Object.assign({ id: id, cmd: cmd }, args ?? {})) + "\n");
        root.sock.flush();
        return true;
    }

    function receive(line) {
        let m;
        try {
            m = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (m.event === "state") {
            root.queue = m.queue ?? [];
            root.pos = m.pos ?? -1;
            root.auth = !!m.auth;
            return;
        }
        const done = root.pending[m.id];
        delete root.pending[m.id];
        if (done)
            done(m);
    }

    function refresh() {
        if (!root.ready)
            return root.reconnect();
        if (root.loading || (root.home.length && Date.now() - root.homeAt < 600000))
            return;
        root.loading = root.send("home", {}, r => {
            root.loading = false;
            if (r.sections) {
                root.home = r.sections;
                root.homeAt = Date.now();
            }
        });
    }

    function reconnect() {
        root.sock?.destroy();
        root.sock = link.createObject(root);
    }

    function search(q) {
        root.want = q.trim();
        root.error = "";
        if (root.want)
            debounce.restart();
        else
            debounce.stop();
    }

    function report(r, verb) {
        if (r.error)
            BareState.showOsd("msg", { label: "Music", sub: r.error, color: Theme.error });
        else if (verb)
            BareState.showOsd("msg", { label: "Music", sub: verb + " " + Menu.name(r.title ?? "") });
    }

    function play(it) {
        root.send("play", { item: it }, r => root.report(r, ""));
    }

    function playNext(it) {
        root.send("next", { item: it }, r => root.report(r, "playing next:"));
    }

    function radio() {
        root.send("radio", {}, r => root.report(r, "radio from"));
    }

    function jump(i) {
        root.send("jump", { index: i });
    }

    Timer {
        id: debounce
        interval: 250
        onTriggered: {
            const q = root.want;
            root.send("search", { q: q }, r => {
                if (q !== root.want)
                    return;
                root.results = r.items ?? [];
                root.error = r.error ?? "";
                root.resultsFor = q;
            });
        }
    }

    Component.onCompleted: root.reconnect()

    Component {
        id: link

        Socket {
            path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/ytm/ctl.sock"
            connected: true
            parser: SplitParser {
                onRead: line => root.receive(line)
            }
            onConnectionStateChanged: {
                if (connected) {
                    root.down = false;
                    Qt.callLater(root.refresh);
                    return;
                }
                root.pending = {};
                root.loading = false;
                root.homeAt = 0;
                root.down = true;
                retry.start();
            }
            onError: {
                root.down = true;
                retry.start();
            }
        }
    }

    Timer {
        id: retry
        interval: 15000
        onTriggered: root.reconnect()
    }
}
