pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string stateDir: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/outlook`

    property var index: ({})
    readonly property var folders: root.index.folders ?? []
    readonly property string status: root.index.state ?? ""
    readonly property string user: root.index.user ?? ""
    readonly property string name: root.index.name ?? ""
    readonly property real updated: root.index.updated ?? 0
    property bool indexLoaded: false

    property string folderPath: "INBOX"
    readonly property var folder: root.folders.find(f => f.path === root.folderPath) ?? null
    readonly property var trash: root.folders.find(f => f.role === "trash") ?? null
    readonly property var archive: root.folders.find(f => f.role === "archive") ?? null

    property var messages: []
    property bool messagesReady: false
    property var overlay: ({})
    property var removed: ({})
    property string query: ""

    readonly property var shown: {
        const q = root.query.trim().toLowerCase();
        return root.messages.filter(m => !root.removed[m.uid] && (!q || `${m.name} ${m.addr} ${m.subject}`.toLowerCase().includes(q))).map(m => root.overlay[m.uid] ? Object.assign({}, m, root.overlay[m.uid]) : m);
    }

    property int uid: 0
    readonly property var current: root.shown.find(m => m.uid === root.uid) ?? null
    property var message: ({})
    property bool messageReady: false
    property bool fetching: false
    property bool failed: false
    property bool simple: false

    property var contacts: []
    property var login: null

    property bool composing: false
    property var draft: ({})
    property bool sending: false

    property string error: ""
    property int busy: 0
    readonly property bool syncing: syncer.running

    readonly property string meAddr: root.user

    function stamp(ms: real): string {
        const day = new Date(ms);
        const now = new Date();
        if (day.toDateString() === now.toDateString())
            return Qt.formatDateTime(day, "HH:mm");
        const yesterday = new Date(now);
        yesterday.setDate(now.getDate() - 1);
        if (day.toDateString() === yesterday.toDateString())
            return "Yesterday";
        if (now - day < 6 * 86400000)
            return Qt.formatDateTime(day, "ddd");
        return Qt.formatDateTime(day, day.getFullYear() === now.getFullYear() ? "d MMM" : "d MMM yyyy");
    }

    function longStamp(ms: real): string {
        return Qt.formatDateTime(new Date(ms), "dddd, d MMMM yyyy, HH:mm");
    }

    function size(bytes: real): string {
        if (bytes < 1024)
            return `${bytes} B`;
        if (bytes < 1048576)
            return `${Math.round(bytes / 1024)} KB`;
        return `${(bytes / 1048576).toFixed(1)} MB`;
    }

    function person(p): string {
        return p && p[0] ? p[0] : (p ? p[1] : "");
    }

    function people(list): string {
        return (list ?? []).map(p => root.person(p)).join(", ");
    }

    function glyph(role: string): string {
        return ({
                inbox: "inbox",
                clutter: "list-filter",
                drafts: "file",
                sent: "send",
                archive: "archive",
                junk: "shield-alert",
                trash: "trash-2"
            })[role] ?? "folder";
    }

    FileView {
        path: `${root.stateDir}/index.json`
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.index = JSON.parse(text());
            } catch (e) {
                root.index = ({});
            }
            root.indexLoaded = true;
        }
        onLoadFailed: {
            root.index = ({});
            root.indexLoaded = true;
        }
    }

    FileView {
        id: folderView
        path: root.folder ? `${root.stateDir}/folders/${root.folder.slug}.json` : ""
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.messages = JSON.parse(text()).messages ?? [];
            } catch (e) {
                root.messages = [];
            }
            root.overlay = ({});
            root.removed = ({});
            root.messagesReady = true;
        }
        onLoadFailed: {
            root.messages = [];
            root.messagesReady = true;
        }
    }

    FileView {
        id: messageView
        blockLoading: true
        path: root.folder && root.uid ? `${root.stateDir}/messages/${root.folder.slug}/${root.uid}.json` : ""
        watchChanges: true
        onFileChanged: reload()
        onPathChanged: {
            root.messageReady = false;
            root.message = ({});
        }
        onLoaded: {
            try {
                root.message = JSON.parse(text());
                root.messageReady = true;
            } catch (e) {
                root.messageReady = false;
            }
        }
        onLoadFailed: root.messageReady = false
    }

    FileView {
        path: `${root.stateDir}/contacts.json`
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.contacts = JSON.parse(text()).contacts ?? [];
            } catch (e) {
                root.contacts = [];
            }
        }
    }

    FileView {
        id: loginView
        path: `${root.stateDir}/login.json`
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.login = JSON.parse(text());
            } catch (e) {
                root.login = null;
            }
        }
        onLoadFailed: root.login = null
    }

    Timer {
        interval: 9000
        running: root.error !== ""
        onTriggered: root.error = ""
    }

    Timer {
        interval: 2000
        running: signer.running
        repeat: true
        onTriggered: loginView.reload()
    }

    Component {
        id: job

        Process {
            id: proc

            property var done: null

            stderr: StdioCollector {
                id: err
            }
            onExited: code => {
                root.busy--;
                if (code !== 0) {
                    root.error = err.text.trim().split("\n").pop() || `outlook ${proc.command[1]} failed`;
                    if (["read", "mark", "move"].includes(proc.command[1])) {
                        root.overlay = ({});
                        root.removed = ({});
                    }
                }
                if (proc.done)
                    proc.done(code);
                proc.destroy();
            }
        }
    }

    function run(args: var, done: var): void {
        root.busy++;
        job.createObject(root, {
            command: ["outlook", ...args],
            done: done ?? null,
            running: true
        });
    }

    Process {
        id: syncer
        command: ["outlook", "sync"]
        stderr: StdioCollector {
            id: syncErr
        }
        onExited: code => {
            if (code !== 0 && !syncErr.text.includes("not signed in"))
                root.error = syncErr.text.trim().split("\n").pop() || "sync failed";
            else
                root.run(["prefetch"]);
        }
    }

    Process {
        id: signer
        command: ["outlook", "login"]
        stderr: StdioCollector {
            id: signErr
        }
        onExited: code => {
            loginView.reload();
            if (code !== 0)
                root.error = signErr.text.trim().split("\n").pop() || "sign-in failed";
        }
    }

    function sync(): void {
        if (!syncer.running)
            syncer.running = true;
    }

    function signIn(): void {
        if (!signer.running)
            signer.running = true;
    }

    function patch(uid: int, changes: var): void {
        const next = Object.assign({}, root.overlay);
        next[uid] = Object.assign({}, next[uid] ?? {}, changes);
        root.overlay = next;
    }

    function selectFolder(path: string): void {
        if (path === root.folderPath)
            return;
        root.uid = 0;
        root.messagesReady = false;
        root.messages = [];
        root.query = "";
        root.folderPath = path;
    }

    function open(uid: int): void {
        if (!root.shown.some(x => x.uid === uid))
            return;
        root.uid = uid;
        root.composing = false;
        root.simple = false;
        root.failed = false;
        root.fetching = true;
        fetchTimer.restart();
    }

    function fetch(): void {
        const m = root.current;
        if (!m)
            return;
        const uid = m.uid, path = root.folderPath;
        if (!m.seen)
            root.patch(uid, {
                seen: true
            });
        root.failed = false;
        root.fetching = true;
        root.run(["read", path, String(uid)], code => {
            if (root.uid !== uid || root.folderPath !== path)
                return;
            root.fetching = false;
            root.failed = code !== 0;
            messageView.reload();
        });
    }

    Timer {
        id: fetchTimer
        interval: 140
        onTriggered: root.fetch()
    }

    function step(n: int): void {
        const list = root.shown;
        if (!list.length)
            return;
        const i = list.findIndex(m => m.uid === root.uid);
        const next = i < 0 ? 0 : Math.max(0, Math.min(list.length - 1, i + n));
        root.open(list[next].uid);
    }

    function toggleSeen(): void {
        const m = root.current;
        if (!m)
            return;
        root.patch(m.uid, {
            seen: !m.seen
        });
        root.run(["mark", root.folderPath, String(m.uid), m.seen ? "unseen" : "seen"]);
    }

    function toggleFlag(): void {
        const m = root.current;
        if (!m)
            return;
        root.patch(m.uid, {
            flagged: !m.flagged
        });
        root.run(["mark", root.folderPath, String(m.uid), m.flagged ? "unflag" : "flag"]);
    }

    function moveTo(dest: string): void {
        const m = root.current;
        if (!m || !dest)
            return;
        const list = root.shown;
        const i = list.findIndex(x => x.uid === m.uid);
        const after = list[i + 1] ?? list[i - 1] ?? null;
        const gone = Object.assign({}, root.removed);
        gone[m.uid] = true;
        root.removed = gone;
        root.run(["move", root.folderPath, String(m.uid), dest]);
        root.uid = 0;
        if (after)
            root.open(after.uid);
    }

    function remove(): void {
        if (root.trash)
            root.moveTo(root.trash.path);
    }

    function file(): void {
        if (root.archive && root.folderPath !== root.archive.path)
            root.moveTo(root.archive.path);
    }

    function toInbox(): void {
        if (root.folderPath !== "INBOX")
            root.moveTo("INBOX");
    }

    function mine(p): bool {
        return p[1] === root.meAddr;
    }

    function quote(): string {
        const m = root.message;
        const head = `On ${root.longStamp(m.ts)}, ${root.person(m.from)} <${m.from[1]}> wrote:`;
        return "\n\n" + head + "\n" + (m.text ?? "").split("\n").map(l => "> " + l).join("\n");
    }

    function compose(mode: string): void {
        const m = root.messageReady ? root.message : null;
        if (mode !== "new" && !m)
            return;
        const addr = p => p[1];
        let to = [], cc = [], subject = "", body = "", files = [];
        if (mode === "reply" || mode === "all") {
            const back = m.replyTo && m.replyTo.length ? m.replyTo : [m.from];
            to = root.mine(m.from) ? m.to.map(addr) : back.map(addr);
            if (mode === "all") {
                to = to.concat(m.to.filter(p => !root.mine(p)).map(addr));
                cc = m.cc.filter(p => !root.mine(p)).map(addr);
            }
            subject = /^re:/i.test(m.subject) ? m.subject : `Re: ${m.subject}`;
            body = root.quote();
        } else if (mode === "forward") {
            subject = /^(fw|fwd):/i.test(m.subject) ? m.subject : `Fw: ${m.subject}`;
            body = root.quote();
            files = m.attachments.map(a => a.path);
        } else if (mode === "draft") {
            to = m.to.map(addr);
            cc = m.cc.map(addr);
            subject = m.subject === "(no subject)" ? "" : m.subject;
            body = m.text ?? "";
            files = m.attachments.map(a => a.path);
        }
        root.draft = {
            to: [...new Set(to)].join(", "),
            cc: [...new Set(cc)].join(", "),
            subject: subject,
            body: body,
            attachments: files,
            reply: mode === "new" || mode === "draft" ? null : {
                folder: root.folderPath,
                uid: root.uid,
                mode: mode
            },
            draft: mode === "draft" ? {
                folder: root.folderPath,
                uid: root.uid
            } : null
        };
        root.composing = true;
    }

    function edit(key: string, value: var): void {
        const next = Object.assign({}, root.draft);
        next[key] = value;
        root.draft = next;
    }

    function attach(path: string): void {
        const p = path.replace(/^file:\/\//, "");
        if (!root.composing || !p || root.draft.attachments.includes(p))
            return;
        root.edit("attachments", root.draft.attachments.concat([decodeURIComponent(p)]));
    }

    function detach(path: string): void {
        root.edit("attachments", root.draft.attachments.filter(p => p !== path));
    }

    function pick(): void {
        if (root.composing)
            Quickshell.execDetached(["sh", "-c", 'f=$(mktemp) && YAZI_BAR=1 kitty --class filepicker --title "Attach to mail" -e yazi --chooser-file="$f"; while IFS= read -r p || [ -n "$p" ]; do quickshell ipc -c outlook call outlook attach "$p"; done < "$f"; rm -f "$f"']);
    }

    function split(text: string): var {
        return text.split(/[,;\s]+/).map(s => s.trim()).filter(s => s);
    }

    function send(): void {
        if (root.sending)
            return;
        const d = root.draft;
        const to = root.split(d.to), cc = root.split(d.cc);
        const bad = to.concat(cc).filter(a => !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(a));
        if (!to.length && !cc.length) {
            root.error = "Add a recipient first";
            return;
        }
        if (bad.length) {
            root.error = `Not an address: ${bad.join(", ")}`;
            return;
        }
        root.sending = true;
        root.run(["send", JSON.stringify({
                to: to,
                cc: cc,
                subject: d.subject,
                body: d.body,
                attachments: d.attachments,
                reply: d.reply,
                draft: d.draft
            })], code => {
            root.sending = false;
            if (code === 0) {
                root.composing = false;
                root.draft = ({});
            }
        });
    }

    function discard(): void {
        root.composing = false;
        root.draft = ({});
    }

    function openFile(path: string): void {
        Quickshell.execDetached(["xdg-open", path]);
    }

    function saveFile(path: string): void {
        Quickshell.execDetached(["sh", "-c", 'd=$(xdg-user-dir DOWNLOAD) && n=$(basename "$1") && t="$d/$n" && i=1 && while [ -e "$t" ]; do t="$d/${n%.*} ($i).${n##*.}"; i=$((i+1)); done && cp "$1" "$t" && notify-send -a Mail -i outlook-app "Saved" "$t"', "sh", path]);
    }

    function suggest(text: string): var {
        const last = text.split(/[,;]/).pop().trim().toLowerCase();
        if (last.length < 2)
            return [];
        return root.contacts.filter(c => c.addr.includes(last) || c.name.toLowerCase().includes(last)).slice(0, 6);
    }

    Component.onCompleted: root.sync()
}
