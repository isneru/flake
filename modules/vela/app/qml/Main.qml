import QtQuick
import QtWebEngine
import Vela.Core

QtObject {
    id: browser

    property var windows: []
    property var lastWindow: null
    property var closedTabs: []
    property var trustedHosts: ({})
    readonly property var startTheme: ({
            bg: Theme.bg.toString(),
            bgDim: Theme.bgDim.toString(),
            bgAlt: Theme.bgAlt.toString(),
            edge: Theme.edge.toString(),
            fg: Theme.fg.toString(),
            fgDim: Theme.fgDim.toString(),
            fgMuted: Theme.fgMuted.toString(),
            accent: Theme.accent.toString(),
            error: Theme.readable(Theme.error).toString(),
            warning: Theme.readable(Theme.warning).toString(),
            success: Theme.readable(Theme.success).toString(),
            number: Theme.number.toString(),
            named: Theme.named.toString(),
            kind: Theme.kind.toString(),
            time: Theme.time.toString(),
            sans: JSON.stringify(Theme.sans),
            mono: JSON.stringify(Theme.mono),
            size: Theme.size + "px",
            small: Theme.sizeSmall + "px",
            tiny: Theme.sizeTiny + "px",
            "color-scheme": Theme.dark ? "dark" : "light"
        })
    property bool quitting: false
    property bool ready: false
    property var downloadObjects: ({})
    property var downloadSeen: ({})
    property int downloadSeq: 0
    property var notifications: ({})
    property string dragUid: ""
    property var dragOver: null
    property var dropPlan: null

    property ListModel downloads: ListModel {}

    property Component windowComponent: Component {
        BrowserWindow {}
    }

    property Component devtoolsComponent: Component {
        DevTools {}
    }

    property Component pageComponent: Component {
        Page {}
    }

    function createPage(host, props) {
        const page = pageComponent.createObject(host, props);
        page.changed.connect(() => page.win.syncTab(page));
        return page;
    }

    function newWindow(opts) {
        opts = opts || {};
        const w = windowComponent.createObject(null, {
            browser: browser,
            isPrivate: !!opts.private
        });
        windows = windows.concat([w]);
        lastWindow = w;
        if (opts.state)
            w.restore(opts.state);
        if (opts.page)
            w.insertPage(opts.page, {});
        if (w.tabs.count === 0)
            w.openTab(opts.url || "", {});
        w.requestActivate();
        return w;
    }

    function windowOf(uid) {
        for (const w of windows)
            if (w.pages[uid])
                return w;
        return null;
    }

    function finishTabDrag() {
        const uid = dragUid;
        const plan = dropPlan;
        const over = dragOver;
        dragUid = "";
        dropPlan = null;
        dragOver = null;
        const from = windowOf(uid);
        if (!from)
            return;
        if (plan) {
            if (plan.hint)
                dropTab(from, uid, plan.win, plan.hint);
            return;
        }
        if (!over && from.tabs.count > 1)
            newWindow({
                page: from.detach(uid, {}),
                private: from.isPrivate
            });
    }

    function dropTab(from, uid, to, hint) {
        if (to !== from) {
            to.insertPage(from.detach(uid, {}), {
                background: true,
                related: true,
                index: hint.kind === "strip" ? hint.index : undefined
            });
            if (from.tabs.count === 0)
                from.close();
            to.requestActivate();
        }
        if (hint.kind === "strip")
            to.placeTab(uid, hint.index);
        else
            to.splitDrop(uid, hint.side);
    }

    function windowClosed(w) {
        if (quitting)
            return;
        const rest = windows.filter(x => x !== w);
        if (rest.length === 0) {
            quit();
            return;
        }
        windows = rest;
        if (lastWindow === w)
            lastWindow = rest[rest.length - 1];
        Qt.callLater(() => w.destroy());
        sessionChanged();
    }

    function quit() {
        if (quitting)
            return;
        saveSession();
        quitting = true;
        Core.quit();
    }

    function target() {
        if (lastWindow && windows.indexOf(lastWindow) >= 0 && !lastWindow.isPrivate)
            return lastWindow;
        const normal = windows.filter(w => !w.isPrivate);
        return normal.length ? normal[normal.length - 1] : null;
    }

    function handleArgs(args, raise) {
        let win = null;
        for (const arg of args) {
            if (arg.startsWith(":")) {
                if (arg === ":open -w") {
                    win = newWindow({});
                    continue;
                }
                const w = win || target() || newWindow({});
                w.commands.run(arg, 0);
            } else if (arg.trim() !== "") {
                const w = target();
                if (w) {
                    w.commands.open(w.commands.resolve(arg), "tab");
                    win = w;
                } else {
                    win = newWindow({});
                    win.commands.open(win.commands.resolve(arg), "here");
                }
            }
        }
        if (raise && win) {
            win.raise();
            win.requestActivate();
        }
    }

    property Timer saveTimer: Timer {
        interval: 1000
        onTriggered: browser.saveSession()
    }

    function sessionChanged() {
        if (ready && !quitting)
            saveTimer.restart();
    }

    function saveSession() {
        if (!ready || quitting)
            return;
        const list = windows.filter(w => !w.isPrivate).map(w => w.snapshot());
        if (list.length === 0)
            return;
        const active = windows.filter(w => !w.isPrivate).indexOf(lastWindow);
        Store.saveSession(JSON.stringify({
            windows: list,
            active: Math.max(active, 0),
            closed: closedTabs
        }));
    }

    function restoreSession() {
        const s = Store.loadSession();
        if (!s || !s.windows || !s.windows.length)
            return false;
        closedTabs = s.closed || [];
        for (const state of s.windows)
            if (state.tabs && state.tabs.length)
                newWindow({
                    state: state
                });
        const active = windows[s.active || 0];
        if (active) {
            lastWindow = active;
            active.requestActivate();
        }
        return windows.length > 0;
    }

    function pushClosed(entry) {
        closedTabs = closedTabs.concat([entry]).slice(-50);
        sessionChanged();
    }

    function undo(win) {
        if (!closedTabs.length) {
            win.message("warning", "Nothing to undo");
            return;
        }
        reopen(win, closedTabs.length - 1);
    }

    function reopen(win, at) {
        const e = closedTabs[at];
        closedTabs = closedTabs.filter((_, i) => i !== at);
        win.openTab(e.url, {
            index: e.index,
            pinned: e.pinned,
            group: e.group,
            title: e.title
        });
    }

    function allTabs() {
        const out = [];
        windows.forEach((w, wi) => {
            for (let i = 0; i < w.tabs.count; i++) {
                const t = w.tabs.get(i);
                out.push({
                    uid: t.uid,
                    title: t.title,
                    url: t.url,
                    private: w.isPrivate,
                    window: wi,
                    label: (wi + 1) + "/" + (i + 1)
                });
            }
        });
        return out;
    }

    function selectTab(from, text) {
        const m = /^(\d+)\/(\d+)$/.exec(text);
        let found = null;
        if (m) {
            const w = windows[parseInt(m[1]) - 1];
            if (w && parseInt(m[2]) <= w.tabs.count)
                found = [w, w.tabs.get(parseInt(m[2]) - 1).uid];
        } else if (text) {
            const words = text.toLowerCase().split(/\s+/);
            for (const t of allTabs()) {
                if (words.every(x => (t.title + " " + t.url).toLowerCase().indexOf(x) >= 0)) {
                    found = [windows[t.window], t.uid];
                    break;
                }
            }
        }
        if (!found) {
            from.message("error", "No tab matches " + text);
            return;
        }
        showTab(from, found[0], found[1]);
    }

    function showTab(from, w, uid) {
        w.select(uid);
        if (w !== from) {
            w.raise();
            w.requestActivate();
        }
    }

    function closeTabAnywhere(windowIndex, uid) {
        const w = windows[windowIndex];
        if (w)
            w.closeTab(uid, {
                force: true
            });
    }

    function trustHost(host) {
        const t = Object.assign({}, trustedHosts);
        t[host] = true;
        trustedHosts = t;
    }

    function devtools(view) {
        if (view.devToolsView && view.devToolsView.Window.window) {
            view.devToolsView.Window.window.raise();
            return;
        }
        const w = devtoolsComponent.createObject(null, {
            inspected: view
        });
        w.show();
    }

    function fmtBytes(n) {
        if (n < 1024)
            return n + " B";
        if (n < 1048576)
            return Math.round(n / 1024) + " KB";
        if (n < 1073741824)
            return (n / 1048576).toFixed(1) + " MB";
        return (n / 1073741824).toFixed(1) + " GB";
    }

    function dropDownloadTab(url) {
        for (const w of windows) {
            for (const uid in w.pages) {
                const p = w.pages[uid];
                if (p.view && p.view.url.toString() === url && !p.view.canGoBack && p.view.history.items.rowCount() <= 1) {
                    if (w.tabs.count > 1)
                        w.closeTab(uid, {
                            force: true,
                            previous: true
                        });
                    else
                        p.load("");
                    return;
                }
            }
        }
    }

    function downloadRequested(d) {
        const w = target() || windows[windows.length - 1];
        if (!d.isSavePageDownload)
            Qt.callLater(() => dropDownloadTab(d.url.toString()));
        const dir = Sys.downloadDir;
        const name = d.downloadFileName || "download";
        const start = path => {
            const cut = path.lastIndexOf("/");
            d.downloadDirectory = cut > 0 ? Sys.expand(path.slice(0, cut)) : dir;
            d.downloadFileName = cut >= 0 ? path.slice(cut + 1) : path;
            d.accept();
            const key = ++downloadSeq;
            const objs = Object.assign({}, downloadObjects);
            objs[key] = d;
            downloadObjects = objs;
            downloads.append({
                key: key,
                name: d.downloadFileName,
                path: d.downloadDirectory + "/" + d.downloadFileName,
                received: 0,
                total: d.totalBytes,
                state: 1,
                reason: "",
                url: d.url.toString()
            });
            downloadTick.start();
        };
        if (!w) {
            start(dir + "/" + name);
            return;
        }
        w.ask({
            kind: "path",
            title: "Save download",
            text: d.url.toString().length > 120 ? d.url.toString().slice(0, 119) + "…" : d.url.toString(),
            value: dir.replace(Sys.home, "~") + "/" + name,
            accept: v => start(v.trim() || dir + "/" + name),
            reject: () => d.cancel()
        });
    }

    function downloadState(d) {
        switch (d.state) {
        case WebEngineDownloadRequest.DownloadRequested:
            return 0;
        case WebEngineDownloadRequest.DownloadInProgress:
            return 1;
        case WebEngineDownloadRequest.DownloadCompleted:
            return 2;
        case WebEngineDownloadRequest.DownloadCancelled:
            return 3;
        case WebEngineDownloadRequest.DownloadInterrupted:
            return 4;
        }
        return 1;
    }

    property Timer downloadTick: Timer {
        interval: 400
        repeat: true
        onTriggered: browser.refreshDownloads()
    }

    function refreshDownloads() {
        const now = Date.now();
        const published = [];
        let active = false;
        for (let i = downloads.count - 1; i >= 0; i--) {
            const row = downloads.get(i);
            const d = downloadObjects[row.key];
            if (!d)
                continue;
            const state = downloadState(d);
            const prev = downloadSeen[row.key] || {
                at: now,
                bytes: 0,
                finished: 0
            };
            const speed = now > prev.at ? Math.max(0, (d.receivedBytes - prev.bytes) * 1000 / (now - prev.at)) : 0;
            if (state !== row.state && (state === 2 || state === 3))
                prev.finished = now;
            if (state !== row.state && state === 4)
                downloads.setProperty(i, "reason", d.interruptReasonString);
            downloadSeen[row.key] = {
                at: now,
                bytes: d.receivedBytes,
                finished: prev.finished
            };
            downloads.setProperty(i, "received", d.receivedBytes);
            downloads.setProperty(i, "total", d.totalBytes);
            downloads.setProperty(i, "state", state);
            if (state <= 1)
                active = true;
            if (state <= 1 || (state === 2 && now - prev.finished < 1500))
                published.push({
                    name: row.name,
                    done: d.receivedBytes,
                    total: d.totalBytes,
                    percent: d.totalBytes > 0 ? Math.floor(100 * d.receivedBytes / d.totalBytes) : null,
                    speed: state === 1 ? Math.round(speed) : 0,
                    eta: state === 1 && speed > 0 && d.totalBytes > 0 ? Math.round((d.totalBytes - d.receivedBytes) / speed) : null
                });
            if ((state === 2 || state === 3) && now - (prev.finished || now) > (state === 2 ? 10000 : 3000))
                removeDownload(row.key);
        }
        Bridge.downloads(published);
        if (!active && published.length === 0 && !hasFinished())
            downloadTick.stop();
    }

    function hasFinished() {
        for (let i = 0; i < downloads.count; i++)
            if (downloads.get(i).state === 2 || downloads.get(i).state === 3)
                return true;
        return false;
    }

    function lastWindowMessage(kind, text) {
        const w = target() || windows[0];
        if (w)
            w.message(kind, text);
    }

    function removeDownload(key) {
        for (let i = 0; i < downloads.count; i++) {
            if (downloads.get(i).key === key) {
                downloads.remove(i);
                break;
            }
        }
        const objs = Object.assign({}, downloadObjects);
        delete objs[key];
        downloadObjects = objs;
    }

    function downloadAction(action, key) {
        const pick = pred => {
            if (key !== undefined)
                return key;
            for (let i = downloads.count - 1; i >= 0; i--)
                if (pred(downloads.get(i)))
                    return downloads.get(i).key;
            return -1;
        };
        if (action === "clear") {
            for (let i = downloads.count - 1; i >= 0; i--)
                if (downloads.get(i).state >= 2)
                    removeDownload(downloads.get(i).key);
            return;
        }
        if (action === "cancel") {
            const k = pick(r => r.state <= 1);
            if (downloadObjects[k])
                downloadObjects[k].cancel();
            return;
        }
        if (action === "open") {
            const k = pick(r => r.state === 2);
            for (let i = 0; i < downloads.count; i++)
                if (downloads.get(i).key === k)
                    Sys.open(downloads.get(i).path);
            return;
        }
        if (action === "retry") {
            const k = pick(r => r.state === 4);
            for (let i = 0; i < downloads.count; i++) {
                if (downloads.get(i).key === k) {
                    const url = downloads.get(i).url;
                    removeDownload(k);
                    const w = target();
                    if (w && url)
                        w.commands.open(url, "tab-bg");
                    return;
                }
            }
            return;
        }
        if (action === "remove" && key !== undefined)
            removeDownload(key);
    }

    function presentNotification(n) {
        const id = Sys.notify(n.title, n.message, n.origin.toString().replace(/^[a-z]+:\/\//i, "").replace(/\/$/, ""));
        const map = Object.assign({}, notifications);
        map[id] = n;
        notifications = map;
        n.show();
    }

    function syncScripts() {
        const list = Scripts.list.slice();
        const light = Store.lightSites;
        if (light.length) {
            list.push({
                name: "vela:light-sites",
                source: "// ==UserScript==\n// @name vela light sites\n" + light.map(h => "// @match *://" + h + "/*\n").join("") + "// @run-at document-end\n// ==/UserScript==\n(" + Sys.js("light").trim().replace(/;$/, "") + ")(true);\n"
            });
        }
        for (const profile of [Core.profile, Core.privateProfile]) {
            const scripts = profile.userScripts;
            scripts.clear();
            for (const s of list) {
                const script = WebEngine.script();
                script.name = s.name;
                script.worldId = s.world === "ISOLATED" ? WebEngineScript.ApplicationWorld : WebEngineScript.MainWorld;
                script.injectionPoint = WebEngineScript.DocumentReady;
                script.runOnSubframes = !!s.subframes;
                script.sourceCode = s.source;
                scripts.insert(script);
            }
        }
    }

    property Connections claude: Connections {
        target: Claude
        function onRequest(req, msg) {
            browser.claudeRequest(req, msg);
        }
        function onClosing() {
            for (const w of browser.windows)
                for (const uid in w.pages)
                    w.pages[uid].claudeDetach();
        }
    }

    function claudeRequest(req, msg) {
        const ok = v => Claude.respond(req, true, JSON.stringify(v === undefined ? null : v));
        const fail = e => Claude.respond(req, false, String(e && e.message ? e.message : e));
        try {
            switch (msg.op) {
            case "tabs":
                ok(claudeTabs());
                return;
            case "open":
                {
                    const w = target() || newWindow({});
                    const page = w.openTab(msg.url || "", {
                        background: true,
                        group: "claude"
                    });
                    w.setGroup(page.uid, "claude");
                    ok({
                        tabId: page.uid
                    });
                    return;
                }
            case "close":
                claudeFind(msg.tab).win.closeTab(msg.tab, {
                    force: true
                });
                ok(true);
                return;
            case "cdp":
                {
                    const found = claudeFind(msg.tab);
                    found.win.claudeMark(msg.tab, 1);
                    const done = reply => v => {
                        found.win.claudeMark(msg.tab, -1);
                        reply(v);
                    };
                    found.page.claudeCall(msg.method, msg.params, done(ok), done(fail));
                    return;
                }
            case "console":
                ok(claudeFind(msg.tab).page.claudeMessages(!!msg.clear));
                return;
            }
            fail("unknown op " + msg.op);
        } catch (e) {
            fail(e);
        }
    }

    function claudeFind(uid) {
        for (const w of windows) {
            const page = w.pages[uid];
            if (!page)
                continue;
            if (w.tabValue(uid, "group") !== "claude")
                throw new Error("tab " + uid + " is not in Vela's claude tab group. Open one with tabs_create, or ask the user to run ':group claude' on the tab.");
            return {
                win: w,
                page: page
            };
        }
        throw new Error("no tab " + uid);
    }

    function claudeTabs() {
        const tabs = [];
        let other = 0;
        for (const w of windows)
            for (let i = 0; i < w.tabs.count; i++) {
                const t = w.tabs.get(i);
                if (t.group !== "claude") {
                    other++;
                    continue;
                }
                const page = w.pages[t.uid];
                tabs.push({
                    tabId: t.uid,
                    title: page ? page.title : t.title,
                    url: page ? page.url : t.url,
                    shown: !!(page && page.shown)
                });
            }
        return {
            tabs: tabs,
            "tabs outside the group": other
        };
    }

    property Connections ipc: Connections {
        target: Core
        function onArgsReceived(args) {
            browser.handleArgs(args, true);
        }
    }

    property Connections scriptsWatch: Connections {
        target: Scripts
        function onChanged() {
            browser.syncScripts();
        }
    }

    property Connections lightWatch: Connections {
        target: Store
        function onLightSitesChanged() {
            browser.syncScripts();
        }
    }

    property Connections sysWatch: Connections {
        target: Sys
        function onMessage(kind, text) {
            browser.lastWindowMessage(kind, text);
        }
        function onNotificationClicked(id) {
            const n = browser.notifications[id];
            if (n)
                n.click();
            const w = browser.target();
            if (w) {
                w.raise();
                w.requestActivate();
            }
        }
        function onNotificationClosed(id) {
            const n = browser.notifications[id];
            if (n)
                n.close();
            const map = Object.assign({}, browser.notifications);
            delete map[id];
            browser.notifications = map;
        }
    }

    property Connections blockerWatch: Connections {
        target: Blocker
        function onMessage(kind, text) {
            browser.lastWindowMessage(kind, text);
        }
    }

    property Connections profileWatch: Connections {
        target: Core.profile
        function onDownloadRequested(download) {
            browser.downloadRequested(download);
        }
        function onPresentNotification(notification) {
            browser.presentNotification(notification);
        }
    }

    property Connections privateWatch: Connections {
        target: Core.privateProfile
        function onDownloadRequested(download) {
            browser.downloadRequested(download);
        }
        function onPresentNotification(notification) {
            browser.presentNotification(notification);
        }
    }

    property Connections quitWatch: Connections {
        target: Qt.application
        function onAboutToQuit() {
            browser.saveSession();
            browser.quitting = true;
        }
    }

    onStartThemeChanged: Start.setTheme(startTheme)
    onClosedTabsChanged: Start.setClosed(closedTabs.map(t => ({
                    title: t.title || "",
                    url: t.url
                })))

    Component.onCompleted: {
        Start.setTheme(startTheme);
        syncScripts();
        const args = Core.startArgs.filter(a => a !== ":open -w");
        restoreSession();
        ready = true;
        if (windows.length === 0)
            newWindow({});
        handleArgs(args, false);
        sessionChanged();
    }
}
