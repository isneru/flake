pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import "root:/singletons"

Singleton {
    id: root

    readonly property int stack: 3
    property var shown: []
    readonly property var cards: shown.map(e => ({ uid: e.uid, app: e.app, title: e.title, body: e.body, urgent: e.urgent, image: e.image ?? "", icon: e.icon ?? "", acts: JSON.stringify(e.acts ?? []) }))
    property bool hovered: false
    property int seq: 0

    NotificationServer {
        bodySupported: true
        bodyMarkupSupported: true
        imageSupported: true
        actionsSupported: true

        onNotification: n => {
            if (n.lastGeneration) {
                n.expire();
                return;
            }
            const urgent = n.urgency === NotificationUrgency.Critical;
            if (BareState.dnd && !urgent)
                return;
            n.tracked = true;
            const e = { uid: ++root.seq, n: n, key: "" };
            root.read(e);
            n.closed.connect(() => root.gone(e));
            const changed = () => {
                root.read(e);
                root.show(e);
            };
            n.summaryChanged.connect(changed);
            n.bodyChanged.connect(changed);
            root.show(e);
        }
    }

    function read(e) {
        const n = e.n;
        e.app = n.appName || n.desktopEntry || "Unknown";
        e.title = n.summary || "";
        e.body = root.strip(n.body || "");
        e.urgent = n.urgency === NotificationUrgency.Critical;
        e.persist = e.urgent || Number(n.expireTimeout) === 0;
        e.dwell = root.dwellFor(n);
        const themed = (n.image || "").startsWith("image://icon/");
        e.image = themed ? "" : n.image || "";
        e.icon = e.image ? "" : root.swap(themed ? n.image : root.appIcon(n), e.app);
        e.acts = Array.from(n.actions ?? []).filter(a => a.identifier !== "default" && a.text).map(a => ({ id: a.identifier, label: a.text.toLowerCase() }));
    }

    function swap(icon, app) {
        if (icon.endsWith("/outlook-app"))
            return Quickshell.shellPath("bare/mail.svg");
        return /^(vesktop|discord)$/i.test(app) ? Quickshell.iconPath("discord", true) : icon;
    }

    function appIcon(n) {
        const icon = n.appIcon || DesktopEntries.heuristicLookup(n.desktopEntry || n.appName || "")?.icon || "";
        if (!icon)
            return "";
        return icon.startsWith("/") || icon.startsWith("file:") || icon.startsWith("image:") ? icon : Quickshell.iconPath(icon, true);
    }

    function note(spec) {
        if (BareState.dnd)
            return;
        if (spec.key) {
            const old = root.shown.find(x => x.key === spec.key);
            if (old)
                root.hide(old);
        }
        root.show({
            uid: ++root.seq,
            n: null,
            key: spec.key ?? "",
            app: spec.app ?? "",
            title: spec.title ?? "",
            body: spec.body ?? "",
            urgent: false,
            persist: false,
            dwell: spec.dwell ?? 4200
        });
    }

    function show(e) {
        e.left = e.dwell;
        const all = [e].concat(root.shown.filter(x => x !== e));
        root.shown = all.slice(0, root.stack);
        for (const old of all.slice(root.stack))
            root.release(old);
    }

    function hide(e) {
        if (!root.shown.includes(e))
            return;
        root.shown = root.shown.filter(x => x !== e);
        root.release(e);
    }

    function release(e) {
        const n = e.n;
        e.n = null;
        if (n)
            n.expire();
    }

    function gone(e) {
        e.n = null;
        root.hide(e);
    }

    function dismiss(uid) {
        const e = root.shown.find(x => x.uid === uid);
        if (!e)
            return;
        const n = e.n;
        e.n = null;
        root.hide(e);
        if (n)
            n.dismiss();
    }

    function activate(uid) {
        const e = root.shown.find(x => x.uid === uid);
        if (!e)
            return;
        const act = Array.from(e.n?.actions ?? []).find(x => x.identifier === "default");
        if (!act)
            return root.dismiss(uid);
        e.n = null;
        root.hide(e);
        act.invoke();
    }

    function invoke(uid, id) {
        const e = root.shown.find(x => x.uid === uid);
        const act = Array.from(e?.n?.actions ?? []).find(x => x.identifier === id);
        if (!act)
            return;
        e.n = null;
        root.hide(e);
        act.invoke();
    }

    Timer {
        interval: 250
        repeat: true
        running: root.shown.length > 0 && !root.hovered
        onTriggered: {
            const done = root.shown.filter(e => !e.persist && (e.left -= interval) <= 0);
            for (const e of done)
                root.hide(e);
        }
    }

    function dwellFor(n) {
        const base = n.urgency === NotificationUrgency.Critical ? 6000 : 4200;
        const ms = Number(n.expireTimeout);
        return isFinite(ms) && ms > 0 ? Math.min(30000, Math.max(base, Math.round(ms))) : base;
    }

    function strip(s) {
        return s.replace(/<[^>]*>/g, "").replace(/&amp;/g, "&").replace(/&lt;/g, "<")
                .replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/\s+/g, " ").trim();
    }
}
