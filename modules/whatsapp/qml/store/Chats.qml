pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string stateDir: `${Quickshell.env("HOME")}/.local/state/whatsapp`

    property var index: ({})
    property bool ready: false
    readonly property var chats: root.index.chats ?? []
    readonly property string state: root.index.state ?? ""
    readonly property string me: root.index.me ?? ""
    readonly property string meAvatar: root.index.meAvatar ?? ""

    property string jid: ""
    property string query: ""
    property bool archived: false
    property bool sidebar: true
    property string error: ""
    property var loading: ({})
    property bool threadReady: false
    property var outbox: []
    property var reply: null
    property var attachments: []
    property var members: []
    property var editing: null
    property var doomed: null
    property string playing: ""
    property string notice: ""
    property string find: ""
    property var hits: []
    property int hit: -1
    readonly property string hitKey: root.hit >= 0 && root.hit < root.hits.length ? root.hits[root.hit] : ""
    property int unreadAt: 0
    property string divider: ""

    signal compose
    signal choose(var item)
    signal seek(string key)
    signal textPaste
    signal unsent(string jid, string text)
    signal sent

    readonly property var chat: root.chats.find(c => c.jid === root.jid) ?? null
    readonly property ListModel thread: ListModel {}

    readonly property var shown: {
        const q = root.query.trim().toLowerCase();
        if (q)
            return root.chats.filter(c => c.name.toLowerCase().includes(q));
        return root.chats.filter(c => c.archived === root.archived);
    }

    readonly property int archivedUnread: root.chats.filter(c => c.archived && c.unread > 0).length

    readonly property bool active: Qt.application.state === Qt.ApplicationActive

    onActiveChanged: {
        root.markRead();
        root.presence();
    }
    onChatChanged: root.markRead()
    onJidChanged: root.presence()
    onFindChanged: root.search()

    Timer {
        interval: 60000
        repeat: true
        running: root.active
        onTriggered: root.presence()
    }

    Timer {
        id: noticeTimer
        interval: 1800
        onTriggered: root.notice = ""
    }

    function flash(text: string): void {
        root.notice = text;
        noticeTimer.restart();
    }

    function presence(): void {
        Quickshell.execDetached(["system-manager", "whatsapp", "presence", root.active ? "on" : "off"].concat(root.active && root.jid ? [root.jid] : []));
    }

    function offline(): void {
        Quickshell.execDetached(["system-manager", "whatsapp", "presence", "off"]);
    }

    property real typedAt: 0

    Timer {
        id: pause
        interval: 5000
        onTriggered: root.typing(false)
    }

    function typing(on: bool): void {
        if (!root.jid)
            return;
        const now = Date.now();
        if (on) {
            pause.restart();
            if (now - root.typedAt < 8000)
                return;
            root.typedAt = now;
        } else {
            pause.stop();
            if (!root.typedAt)
                return;
            root.typedAt = 0;
        }
        Quickshell.execDetached(["system-manager", "whatsapp", "typing", root.jid, on ? "on" : "off"]);
    }
    onShownChanged: if (!root.chat && root.shown.length)
        root.select(root.shown[0].jid)

    FileView {
        path: `${root.stateDir}/chats.json`
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.index = JSON.parse(text());
            } catch (e) {
                root.index = {};
            }
            root.ready = true;
        }
        onLoadFailed: {
            root.index = {};
            root.ready = true;
        }
    }

    FileView {
        path: root.jid ? `${root.stateDir}/chat/${root.jid}.json` : ""
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const detail = JSON.parse(text());
                if (detail.jid === root.jid) {
                    const first = root.thread.count === 0;
                    root.threadReady = true;
                    root.members = detail.members ?? [];
                    root.sync(detail.messages ?? []);
                    if (first)
                        root.mark();
                    if (root.find)
                        root.search();
                }
            } catch (e) {}
        }
        onLoadFailed: root.threadReady = true
    }

    function flat(m): var {
        const row = {
            key: m.id,
            me: m.me,
            who: m.who ?? "",
            ts: m.ts,
            kind: m.kind,
            text: m.text ?? "",
            file: m.file ?? "",
            name: m.name ?? "",
            mime: m.mime ?? "",
            size: m.size ?? 0,
            status: m.status ?? "",
            edited: !!m.edited,
            deleted: !!m.deleted,
            quoteWho: m.quote ? m.quote.who : "",
            quoteText: m.quote ? m.quote.text : "",
            thumb: m.thumb ?? "",
            w: m.w ?? 0,
            h: m.h ?? 0,
            secs: m.secs ?? 0,
            wave: (m.wave ?? []).join(","),
            from: m.from ?? "",
            avatar: m.avatar ?? "",
            reacts: JSON.stringify(m.reacts ?? [])
        };
        row.sig = JSON.stringify(row);
        return row;
    }

    function sync(messages: var): void {
        const rows = messages.map(root.flat);
        const keep = new Set(rows.map(r => r.key));
        for (let i = root.thread.count - 1; i >= 0; i--)
            if (!keep.has(root.thread.get(i).key))
                root.thread.remove(i);
        for (let i = 0; i < rows.length; i++) {
            if (i < root.thread.count && root.thread.get(i).key === rows[i].key) {
                if (root.thread.get(i).sig !== rows[i].sig)
                    root.thread.set(i, rows[i]);
            } else {
                root.thread.insert(i, rows[i]);
            }
        }
        while (root.thread.count > rows.length)
            root.thread.remove(root.thread.count - 1);
    }

    function select(jid: string): void {
        if (jid === root.jid)
            return;
        root.typing(false);
        root.threadReady = false;
        root.thread.clear();
        root.reply = null;
        root.editing = null;
        root.doomed = null;
        root.attachments = [];
        root.members = [];
        root.find = "";
        root.hits = [];
        root.hit = -1;
        root.divider = "";
        root.playing = "";
        root.unreadAt = root.chats.find(c => c.jid === jid)?.unread ?? 0;
        root.jid = jid;
        root.opened();
    }

    function mark(): void {
        let left = root.unreadAt;
        if (left <= 0)
            return;
        for (let i = root.thread.count - 1; i >= 0; i--) {
            const row = root.thread.get(i);
            if (row.me)
                continue;
            if (--left === 0) {
                root.divider = row.key;
                return;
            }
        }
        if (root.thread.count)
            root.divider = root.thread.get(0).key;
    }

    function search(): void {
        const q = root.find.trim().toLowerCase();
        const found = [];
        if (q)
            for (let i = root.thread.count - 1; i >= 0; i--) {
                const row = root.thread.get(i);
                if (!row.deleted && (row.text.toLowerCase().includes(q) || row.name.toLowerCase().includes(q)))
                    found.push(row.key);
            }
        const was = root.hitKey;
        root.hits = found;
        const keep = found.indexOf(was);
        root.hit = keep >= 0 ? keep : found.length ? 0 : -1;
        if (keep < 0 && root.hitKey)
            root.seek(root.hitKey);
    }

    function step(n: int): void {
        if (!root.hits.length)
            return;
        root.hit = (root.hit + n + root.hits.length) % root.hits.length;
        root.seek(root.hitKey);
    }

    function indexOf(key: string): int {
        for (let i = root.thread.count - 1; i >= 0; i--)
            if (root.thread.get(i).key === key)
                return i;
        return -1;
    }

    function act(args: var): void {
        Quickshell.execDetached(["sh", "-c", 'out=$(system-manager whatsapp "$@" 2>&1) || notify-send -a WhatsApp "WhatsApp" "$out"', "sh"].concat(args));
    }

    function react(key: string, emoji: string): void {
        root.act(["react", root.jid, key, emoji]);
    }

    function edit(m): void {
        if (m.deleted || !m.me || m.kind !== "text" || Date.now() - m.ts > 20 * 60000)
            return;
        root.reply = null;
        root.editing = {
            key: m.key,
            text: m.text
        };
        root.compose();
    }

    function lastEditable(): var {
        for (let i = root.thread.count - 1; i >= 0; i--) {
            const row = root.thread.get(i);
            if (row.me && !row.deleted && row.kind === "text" && Date.now() - row.ts < 20 * 60000)
                return row;
            if (Date.now() - row.ts > 20 * 60000)
                break;
        }
        return null;
    }

    function commitEdit(text: string): void {
        const e = root.editing;
        root.editing = null;
        if (e && text.trim() && text.trim() !== e.text)
            root.act(["edit", root.jid, e.key, text]);
    }

    function remove(): void {
        const d = root.doomed;
        root.doomed = null;
        if (d)
            root.act(["delete", root.jid, d.key]);
    }

    function copy(text: string): void {
        Quickshell.clipboardText = text;
        root.flash("Copied");
    }

    function markRead(): void {
        if (root.chat && root.active && root.chat.unread > 0)
            Quickshell.execDetached(["system-manager", "whatsapp", "open", root.jid]);
    }

    function opened(): void {
        if (root.jid)
            Quickshell.execDetached(["system-manager", "whatsapp", "open", root.jid]);
    }

    function queue(args: var, text: string): void {
        if (root.reply)
            args.push(root.reply.key);
        root.reply = null;
        root.outbox = root.outbox.concat([{ args: args, jid: root.jid, text: text }]);
        root.sent();
        root.pump();
    }

    function send(text: string): void {
        root.typing(false);
        if (root.jid && text.trim())
            root.queue(["system-manager", "whatsapp", "send", root.jid, text], text);
    }

    function sendFile(path: string, as: string): void {
        root.attachments = root.attachments.slice(1);
        if (root.jid)
            root.queue(["system-manager", "whatsapp", "file", root.jid, path, as], "");
    }

    function pump(): void {
        if (sender.running || !root.outbox.length)
            return;
        sender.entry = root.outbox[0];
        sender.command = sender.entry.args;
        root.outbox = root.outbox.slice(1);
        sender.running = true;
    }

    function quote(m): void {
        if (m.deleted)
            return;
        root.reply = {
            key: m.key,
            who: m.me ? "You" : (m.who || (root.chat ? root.chat.name : "")),
            text: root.label(m.kind, m.text, m.name)
        };
        root.compose();
    }

    function attach(path: string): void {
        if (root.jid && path)
            root.attachments = root.attachments.concat([path]);
    }

    function isImage(path: string): bool {
        return /\.(png|jpe?g|gif|webp|bmp|avif|tiff?)$/i.test(path);
    }

    function pick(): void {
        if (root.jid)
            Quickshell.execDetached(["sh", "-c", 'f=$(mktemp) && YAZI_BAR=1 kitty --class filepicker --title "Send to WhatsApp" -e yazi --chooser-file="$f"; while IFS= read -r p || [ -n "$p" ]; do quickshell ipc -c whatsapp call whatsapp attach "$p"; done < "$f"; rm -f "$f"']);
    }

    function paste(): void {
        if (!paster.running)
            paster.running = true;
    }

    Process {
        id: paster
        command: ["whatsapp-paste"]
        stdout: StdioCollector {
            onStreamFinished: {
                const path = text.trim();
                if (path)
                    root.attach(path);
                else
                    root.textPaste();
            }
        }
    }

    Process {
        id: sender
        property var entry: null
        stderr: StdioCollector {
            id: sendErrors
        }
        onExited: code => {
            root.error = code === 0 ? "" : sendErrors.text.trim();
            if (code !== 0 && sender.entry?.text)
                root.unsent(sender.entry.jid, sender.entry.text);
            root.pump();
        }
    }

    function load(key: string): void {
        root.loading = Object.assign({}, root.loading, {
            [key]: true
        });
        Quickshell.execDetached(["sh", "-c", 'p=$(system-manager whatsapp fetch "$1" "$2" 2>&1) || { quickshell ipc -c whatsapp call whatsapp unload "$2"; notify-send -a WhatsApp "Download failed" "$p"; }', "sh", root.jid, key]);
    }

    function unload(key: string): void {
        const next = Object.assign({}, root.loading);
        delete next[key];
        root.loading = next;
    }

    function save(key: string): void {
        Quickshell.execDetached(["sh", "-c", 'p=$(system-manager whatsapp save "$1" "$2" 2>&1) && notify-send -a WhatsApp "Saved" "$p" || notify-send -a WhatsApp "Save failed" "$p"', "sh", root.jid, key]);
    }

    function openMedia(m): void {
        if (m.file) {
            Quickshell.execDetached(["xdg-open", m.file]);
            return;
        }
        root.loading = Object.assign({}, root.loading, {
            [m.key]: true
        });
        Quickshell.execDetached(["sh", "-c", 'if p=$(system-manager whatsapp fetch "$1" "$2" 2>&1); then xdg-open "$p"; else quickshell ipc -c whatsapp call whatsapp unload "$2"; notify-send -a WhatsApp "Download failed" "$p"; fi', "sh", root.jid, m.key]);
    }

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
        return Qt.formatDateTime(day, "dd/MM/yy");
    }

    function stampDay(ms: real): string {
        const day = new Date(ms);
        const now = new Date();
        if (day.toDateString() === now.toDateString())
            return "Today";
        const yesterday = new Date(now);
        yesterday.setDate(now.getDate() - 1);
        if (day.toDateString() === yesterday.toDateString())
            return "Yesterday";
        return Qt.formatDateTime(day, day.getFullYear() === now.getFullYear() ? "dddd, d MMMM" : "dddd, d MMMM yyyy");
    }

    function seenLine(c): string {
        if (!c)
            return "";
        if (c.typing)
            return c.typing;
        if (c.group) {
            const names = root.members.map(m => m.name).sort((a, b) => a.localeCompare(b));
            if (!names.length)
                return "group";
            const shown = names.slice(0, 4).concat(["You"]).join(", ");
            return names.length > 4 ? `${names.length + 1} members: ${shown} and ${names.length - 4} more` : shown;
        }
        if (c.online)
            return "online";
        if (c.seen > 0) {
            const at = Qt.formatDateTime(new Date(c.seen), "HH:mm");
            const day = root.stampDay(c.seen);
            return day === "Today" ? `last seen today at ${at}` : day === "Yesterday" ? `last seen yesterday at ${at}` : `last seen ${Qt.formatDateTime(new Date(c.seen), "d MMM")} at ${at}`;
        }
        return `+${c.jid.split("@")[0]}`;
    }

    function tick(status: string): string {
        return status === "pending" ? "clock-3" : status === "failed" ? "circle-alert" : status === "sent" ? "check" : "check-check";
    }

    function label(kind: string, text: string, name: string): string {
        const labels = {
            image: "Photo",
            sticker: "Sticker",
            video: "Video",
            audio: "Voice message",
            document: name || "Document",
            location: "Location",
            contact: "Contact",
            poll: "Poll"
        };
        const l = labels[kind] ?? "";
        if (!l)
            return text;
        return text ? `${l}: ${text}` : l;
    }

    function glyph(kind: string): string {
        return {
            image: "image",
            sticker: "smile",
            video: "film",
            audio: "mic",
            document: "file-text",
            location: "map-pin",
            contact: "user",
            poll: "list-checks"
        }[kind] ?? "";
    }

    function bytes(n: real): string {
        if (n < 1024)
            return `${n} B`;
        if (n < 1048576)
            return `${Math.round(n / 1024)} KB`;
        return `${(n / 1048576).toFixed(1)} MB`;
    }
}
