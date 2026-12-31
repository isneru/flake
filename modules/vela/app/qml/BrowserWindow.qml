import QtQuick
import QtQuick.Effects
import QtQuick.Window
import QtWebEngine
import Vela.Core

Window {
    id: win

    required property var browser
    property bool isPrivate: false
    readonly property string winId: "w" + (Math.random() * 1e9 | 0)

    property string mode: "normal"
    property string keychain: ""
    property string countText: ""
    property bool showTabs: true
    property bool fullscreen: false
    property int windowedVisibility: Window.Windowed

    property string currentUid: ""
    property string previousUid: ""
    property var pages: ({})
    property var groups: ({})
    property var splits: ({})
    property var claudeBusy: ({})
    property var dropTarget: null
    property int seq: 0

    property var prompts: []
    readonly property var prompt: prompts.length ? prompts[0] : null

    readonly property var currentPage: pages[currentUid] ?? null
    readonly property int currentIndex: indexOf(currentUid)
    readonly property var currentSplit: splitOf(currentUid)
    readonly property string partnerUid: currentSplit ? (currentSplit.left === currentUid ? currentSplit.right : currentSplit.left) : ""
    readonly property var partnerPage: pages[partnerUid] ?? null
    readonly property bool splitShown: partnerPage !== null && !(fullscreen && currentPage && currentPage.view && currentPage.view.isFullScreen)
    readonly property string leftUid: splitShown ? currentSplit.left : currentUid
    readonly property string rightUid: splitShown ? currentSplit.right : ""
    readonly property real splitX: splitShown ? Math.round((pageHost.width - Theme.inset) * currentSplit.ratio) : pageHost.width
    readonly property string commandText: commandBar.text

    property alias commands: commandsObj
    property ListModel tabs: ListModel {}

    width: 1400
    height: 900
    visible: true
    color: "transparent"
    title: currentPage ? currentPage.title : "Vela"

    function indexOf(uid) {
        for (let i = 0; i < tabs.count; i++)
            if (tabs.get(i).uid === uid)
                return i;
        return -1;
    }

    function tabValue(uid, key) {
        const i = indexOf(uid);
        return i < 0 ? undefined : tabs.get(i)[key];
    }

    function toggleMute(uid) {
        const page = pages[uid];
        if (page && page.view)
            page.view.audioMuted = !page.view.audioMuted;
    }

    function syncTab(page) {
        const i = indexOf(page.uid);
        if (i < 0)
            return;
        const row = tabs.get(i);
        const values = {
            title: page.title,
            url: page.url,
            icon: page.favicon,
            loading: page.loading,
            progress: page.progress,
            audible: page.audible,
            muted: page.muted,
            asleep: page.asleep
        };
        for (const k in values)
            if (row[k] !== values[k])
                tabs.setProperty(i, k, values[k]);
        browser.sessionChanged();
    }

    function pinnedCount() {
        let n = 0;
        for (let i = 0; i < tabs.count; i++)
            if (tabs.get(i).pinned)
                n++;
        return n;
    }

    function openTab(url, opts) {
        opts = opts || {};
        const uid = winId + "-" + (++seq);
        const page = browser.createPage(pageHost, {
            uid: uid,
            win: win,
            isPrivate: win.isPrivate,
            startUrl: url || "",
            lazy: !!opts.lazy,
            restoredTitle: opts.title || "",
            requested: !!opts.requested
        });
        return insertPage(page, opts);
    }

    function bindPage(page) {
        const uid = page.uid;
        page.win = win;
        page.parent = pageHost;
        Core.adopt(page, pageHost);
        page.current = Qt.binding(() => win.currentUid === uid);
        page.shown = Qt.binding(() => uid === win.leftUid || uid === win.rightUid);
        page.x = Qt.binding(() => !page.shown ? win.width : uid === win.rightUid ? win.splitX + Theme.inset : 0);
        page.width = Qt.binding(() => uid === win.rightUid ? pageHost.width - page.x : uid === win.leftUid ? win.splitX : pageHost.width);
        page.height = Qt.binding(() => pageHost.height);
        page.visible = Qt.binding(() => page.shown || page.keepRendering);
        page.enabled = Qt.binding(() => page.shown);
        page.z = Qt.binding(() => page.shown ? 0 : -1);
    }

    function insertPage(page, opts) {
        const uid = page.uid;
        bindPage(page);
        const p = Object.assign({}, pages);
        p[uid] = page;
        pages = p;
        let at = tabs.count;
        if (opts.index !== undefined)
            at = Math.min(Math.max(opts.index, 0), tabs.count);
        else if (opts.related && currentIndex >= 0)
            at = (currentSplit ? indexOf(currentSplit.right) : currentIndex) + 1;
        if (!opts.pinned)
            at = Math.max(at, pinnedCount());
        tabs.insert(at, {
            uid: uid,
            title: page.title,
            url: page.url,
            icon: page.favicon,
            loading: page.loading,
            progress: page.progress,
            pinned: !!opts.pinned,
            group: opts.group || "",
            split: "",
            audible: page.audible,
            muted: page.muted,
            asleep: page.asleep
        });
        page.keepRendering = opts.group === "claude";
        repairSplits();
        if (!opts.background || (currentUid === "" && !opts.lazy))
            select(uid);
        browser.sessionChanged();
        return page;
    }

    function select(uid) {
        if (uid === currentUid || !pages[uid])
            return;
        if (mode === "hint")
            hintLayer.stop();
        if (mode === "insert" || mode === "passthrough")
            setMode("normal");
        menu.hide();
        previousUid = currentUid;
        currentUid = uid;
        const g = tabValue(uid, "group");
        if (g && groups[g] && groups[g].collapsed)
            toggleGroup(g);
        browser.sessionChanged();
    }

    function focusIndex(n) {
        if (tabs.count === 0)
            return;
        let i = n < 0 ? tabs.count + n : n - 1;
        i = Math.min(Math.max(i, 0), tabs.count - 1);
        select(tabs.get(i).uid);
    }

    function focusLast() {
        if (previousUid && pages[previousUid])
            select(previousUid);
    }

    function step(n) {
        if (tabs.count < 2)
            return;
        const i = ((currentIndex + n) % tabs.count + tabs.count) % tabs.count;
        select(tabs.get(i).uid);
    }

    function closeTab(uid, opts) {
        opts = opts || {};
        const i = indexOf(uid);
        if (i < 0)
            return;
        const row = tabs.get(i);
        if (row.pinned && !opts.force) {
            ask({
                kind: "yesno",
                title: "Close pinned tab?",
                text: row.title,
                accept: v => {
                    if (v === "yes" || v === "always")
                        closeTab(uid, {
                            left: opts.left,
                            force: true
                        });
                }
            });
            return;
        }
        const page = pages[uid];
        if (page && page.url && !isPrivate)
            browser.pushClosed({
                url: page.url,
                title: page.title,
                pinned: row.pinned,
                group: row.group,
                index: i
            });
        if (tabs.count === 1) {
            page.load("");
            tabs.setProperty(0, "pinned", false);
            tabs.setProperty(0, "group", "");
            return;
        }
        detach(uid, opts);
        page.destroy();
    }

    function detach(uid, opts) {
        const i = indexOf(uid);
        const page = pages[uid];
        const partner = splitOf(uid);
        unsplit(uid);
        if (tabs.count === 1)
            currentUid = "";
        else if (uid === currentUid) {
            let next;
            if (partner)
                next = partner.left === uid ? partner.right : partner.left;
            else if (previousUid && pages[previousUid] && opts.previous)
                next = previousUid;
            else if (opts.left)
                next = tabs.get(i > 0 ? i - 1 : i + 1).uid;
            else
                next = tabs.get(i < tabs.count - 1 ? i + 1 : i - 1).uid;
            select(next);
        }
        tabs.remove(i);
        const p = Object.assign({}, pages);
        delete p[uid];
        pages = p;
        if (previousUid === uid)
            previousUid = "";
        cleanGroups();
        browser.sessionChanged();
        return page;
    }

    function placeTab(uid, index) {
        const from = indexOf(uid);
        if (from < 0)
            return;
        unsplit(uid);
        const pinned = tabs.get(from).pinned;
        const count = pinnedCount();
        let to = index > from ? index - 1 : index;
        to = pinned ? Math.min(Math.max(to, 0), count - 1) : Math.min(Math.max(to, count), tabs.count - 1);
        if (to !== from)
            tabs.move(from, to, 1);
        if (!pinned) {
            const before = to > 0 ? tabs.get(to - 1).group : "";
            const after = to < tabs.count - 1 ? tabs.get(to + 1).group : "";
            tabs.setProperty(to, "group", before === after ? before : "");
        }
        repairSplits();
        select(uid);
        cleanGroups();
        browser.sessionChanged();
    }

    function splitDrop(uid, side) {
        const sp = currentSplit;
        if (sp && (sp.left === uid || sp.right === uid)) {
            if ((side === "left") !== (sp.left === uid))
                swapSplit();
            select(uid);
            return;
        }
        const other = sp ? (side === "left" ? sp.right : sp.left) : currentUid;
        if (side === "left")
            pair(uid, other, sp ? sp.ratio : 0.5);
        else
            pair(other, uid, sp ? sp.ratio : 0.5);
        select(uid);
    }

    function dropHint(uid, x, y) {
        if (y < pageFrame.y) {
            const spot = strip.dropSpot(x);
            return {
                kind: "strip",
                index: spot.index,
                x: spot.x
            };
        }
        const side = x - pageFrame.x < pageHost.width / 2 ? "left" : "right";
        if ((splitShown ? (side === "left" ? leftUid : rightUid) : currentUid) === uid)
            return null;
        return {
            kind: "split",
            side: side
        };
    }

    function closeOthers() {
        const keep = currentUid;
        const victims = [];
        for (let i = 0; i < tabs.count; i++) {
            const r = tabs.get(i);
            if (r.uid !== keep && r.uid !== partnerUid && !r.pinned)
                victims.push(r.uid);
        }
        for (const uid of victims)
            closeTab(uid, {});
    }

    function giveTab(uid) {
        const page = pages[uid];
        if (!page || tabs.count < 2)
            return;
        const url = page.url;
        closeTab(uid, {
            force: true
        });
        browser.newWindow({
            url: url,
            private: isPrivate
        });
    }

    function moveTab(spec, n) {
        const sp = currentSplit;
        const i = sp ? indexOf(sp.left) : currentIndex;
        const size = sp ? 2 : 1;
        if (i < 0)
            return;
        let to;
        if (spec === "+")
            to = i + n;
        else if (spec === "-")
            to = i - n;
        else if (spec === "start")
            to = 0;
        else if (spec === "end")
            to = tabs.count - 1;
        else
            to = parseInt(spec) - 1;
        const pinned = pinnedCount();
        const row = tabs.get(i);
        to = row.pinned ? Math.min(Math.max(to, 0), pinned - size) : Math.min(Math.max(to, pinned), tabs.count - size);
        if (to !== i)
            tabs.move(i, to, size);
        repairSplits();
        browser.sessionChanged();
    }

    function shiftTab(uid, dir) {
        const sp = splitOf(uid);
        const from = indexOf(sp ? sp.left : uid);
        const size = sp ? 2 : 1;
        const edge = dir > 0 ? from + size : from - 1;
        if (from < 0 || edge < 0 || edge >= tabs.count)
            return;
        const other = tabs.get(edge);
        if (other.pinned !== tabs.get(from).pinned)
            return;
        const group = other.group;
        const to = from + dir * (other.split ? 2 : 1);
        tabs.move(from, to, size);
        for (let k = to; k < to + size; k++)
            if (tabs.get(k).group !== group)
                tabs.setProperty(k, "group", group);
        cleanGroups();
        browser.sessionChanged();
    }

    function togglePin(uid) {
        const sp = splitOf(uid);
        if (sp) {
            const pin = !tabValue(sp.left, "pinned");
            flipPin(pin ? sp.left : sp.right);
            flipPin(pin ? sp.right : sp.left);
        } else
            flipPin(uid);
        cleanGroups();
        browser.sessionChanged();
    }

    function flipPin(uid) {
        const i = indexOf(uid);
        if (i < 0)
            return;
        const pinned = !tabs.get(i).pinned;
        const count = pinnedCount();
        tabs.setProperty(i, "pinned", pinned);
        if (pinned) {
            tabs.setProperty(i, "group", "");
            if (i !== count)
                tabs.move(i, count, 1);
        } else if (i !== count - 1) {
            tabs.move(i, count - 1, 1);
        }
    }

    function claudeMark(uid, step) {
        const next = Object.assign({}, claudeBusy);
        const n = (next[uid] ?? 0) + step;
        if (n > 0)
            next[uid] = n;
        else
            delete next[uid];
        claudeBusy = next;
    }

    function setGroup(uid, name) {
        const sp = splitOf(uid);
        if (sp) {
            groupOne(sp.left, name);
            groupOne(sp.right, name);
        } else
            groupOne(uid, name);
        cleanGroups();
        browser.sessionChanged();
    }

    function groupOne(uid, name) {
        const i = indexOf(uid);
        if (i < 0 || tabs.get(i).pinned)
            return;
        tabs.setProperty(i, "group", name);
        if (name) {
            const g = Object.assign({}, groups);
            if (!g[name])
                g[name] = {
                    collapsed: false
                };
            groups = g;
            let last = -1;
            for (let j = 0; j < tabs.count; j++)
                if (j !== i && tabs.get(j).group === name)
                    last = j;
            if (last >= 0) {
                const to = last < i ? last + 1 : last;
                if (to !== i)
                    tabs.move(i, to, 1);
            }
        }
    }

    function toggleGroup(name) {
        if (!name || !groups[name])
            return;
        const g = Object.assign({}, groups);
        g[name] = {
            collapsed: !g[name].collapsed
        };
        groups = g;
        if (g[name].collapsed && tabValue(currentUid, "group") === name) {
            for (let i = 0; i < tabs.count; i++) {
                if (tabs.get(i).group !== name) {
                    previousUid = currentUid;
                    currentUid = tabs.get(i).uid;
                    break;
                }
            }
        }
        browser.sessionChanged();
    }

    function closeGroup(name) {
        if (!name)
            return;
        const victims = [];
        for (let i = 0; i < tabs.count; i++)
            if (tabs.get(i).group === name)
                victims.push(tabs.get(i).uid);
        for (const uid of victims)
            closeTab(uid, {
                force: true
            });
    }

    function cleanGroups() {
        const used = {};
        for (let i = 0; i < tabs.count; i++) {
            const t = tabs.get(i);
            if (t.group)
                used[t.group] = true;
            if (pages[t.uid])
                pages[t.uid].keepRendering = t.group === "claude";
        }
        const g = {};
        let changed = false;
        for (const k in groups) {
            if (used[k])
                g[k] = groups[k];
            else
                changed = true;
        }
        if (changed)
            groups = g;
    }

    function splitOf(uid) {
        for (const id in splits)
            if (splits[id].left === uid || splits[id].right === uid)
                return splits[id];
        return null;
    }

    function pair(left, right, ratio) {
        if (left === right || !pages[left] || !pages[right])
            return;
        unsplit(left);
        unsplit(right);
        const li = indexOf(left);
        const ri = indexOf(right);
        tabs.setProperty(ri, "pinned", tabs.get(li).pinned);
        tabs.setProperty(ri, "group", tabs.get(li).group);
        tabs.move(ri, ri > li ? li + 1 : li, 1);
        const id = winId + "-s" + (++seq);
        tabs.setProperty(indexOf(left), "split", id);
        tabs.setProperty(indexOf(right), "split", id);
        const s = Object.assign({}, splits);
        s[id] = {
            id: id,
            left: left,
            right: right,
            ratio: ratio || 0.5
        };
        splits = s;
        cleanGroups();
        browser.sessionChanged();
    }

    function unsplit(uid) {
        const sp = splitOf(uid);
        if (!sp)
            return;
        const s = Object.assign({}, splits);
        delete s[sp.id];
        splits = s;
        for (const u of [sp.left, sp.right]) {
            const i = indexOf(u);
            if (i >= 0)
                tabs.setProperty(i, "split", "");
        }
        browser.sessionChanged();
    }

    function splitOpen(url) {
        if (currentSplit) {
            const other = partnerUid;
            if (url)
                pages[other].load(url);
            select(other);
            return;
        }
        const left = currentUid;
        const page = openTab(url, {
            related: true
        });
        pair(left, page.uid);
    }

    function splitWith(uid) {
        if (uid !== currentUid)
            pair(currentUid, uid);
    }

    function swapSplit() {
        const sp = currentSplit;
        if (!sp)
            return;
        const s = Object.assign({}, splits);
        s[sp.id] = Object.assign({}, sp, {
            left: sp.right,
            right: sp.left
        });
        splits = s;
        tabs.move(indexOf(sp.right), indexOf(sp.left), 1);
        browser.sessionChanged();
    }

    function setSplitRatio(r) {
        const sp = currentSplit;
        if (!sp)
            return;
        const s = Object.assign({}, splits);
        s[sp.id] = Object.assign({}, sp, {
            ratio: Math.min(0.8, Math.max(0.2, r))
        });
        splits = s;
        browser.sessionChanged();
    }

    function repairSplits() {
        let s = null;
        for (const id in splits) {
            const sp = splits[id];
            const li = indexOf(sp.left);
            const ri = indexOf(sp.right);
            if (li < 0 || ri < 0) {
                s = s || Object.assign({}, splits);
                delete s[id];
                if (li >= 0)
                    tabs.setProperty(li, "split", "");
                if (ri >= 0)
                    tabs.setProperty(ri, "split", "");
                continue;
            }
            const row = tabs.get(li);
            if (tabs.get(ri).pinned !== row.pinned)
                tabs.setProperty(ri, "pinned", row.pinned);
            if (tabs.get(ri).group !== row.group)
                tabs.setProperty(ri, "group", row.group);
            if (ri !== li + 1)
                tabs.move(ri, ri > li ? li + 1 : li, 1);
        }
        if (s)
            splits = s;
    }

    function snapshot() {
        const list = [];
        for (let i = 0; i < tabs.count; i++) {
            const r = tabs.get(i);
            const page = pages[r.uid];
            list.push({
                url: page ? page.url : r.url,
                title: page ? page.title : r.title,
                pinned: r.pinned,
                group: r.group
            });
        }
        const sl = [];
        for (const id in splits)
            sl.push({
                left: indexOf(splits[id].left),
                right: indexOf(splits[id].right),
                ratio: splits[id].ratio
            });
        return {
            tabs: list,
            current: currentIndex,
            groups: groups,
            splits: sl,
            showTabs: showTabs
        };
    }

    function restore(state) {
        groups = state.groups || {};
        showTabs = state.showTabs !== false;
        const current = Math.max(0, state.current || 0);
        state.tabs.forEach((t, i) => {
            const page = openTab(t.url, {
                lazy: i !== current,
                background: i !== current,
                title: t.title,
                pinned: t.pinned,
                group: t.group,
                index: i
            });
            if (t.zoom && t.zoom !== 1)
                page.setZoom(t.zoom);
        });
        for (const sp of state.splits || [])
            if (sp.left >= 0 && sp.right >= 0 && sp.left < tabs.count && sp.right < tabs.count)
                pair(tabs.get(sp.left).uid, tabs.get(sp.right).uid, sp.ratio);
        if (tabs.count > current)
            select(tabs.get(current).uid);
    }

    function message(kind, text) {
        notices.push(kind, text);
    }

    function ask(p) {
        prompts = prompts.concat([p]);
        if (prompts.length === 1)
            enterPrompt();
    }

    function enterPrompt() {
        if (!prompt)
            return;
        if (mode === "command")
            commandBar.close();
        mode = prompt.kind === "yesno" ? "yesno" : "prompt";
        if (mode === "prompt")
            promptCard.focusInput();
    }

    function finishPrompt(value, accepted) {
        const p = prompt;
        if (!p)
            return;
        prompts = prompts.slice(1);
        mode = overview.shown ? "overview" : "normal";
        focusPage();
        if (accepted && p.accept)
            p.accept(value);
        else if (!accepted && p.reject)
            p.reject();
        if (prompts.length)
            enterPrompt();
    }

    function promptAccept(value) {
        if (!prompt)
            return;
        if (prompt.kind === "yesno")
            finishPrompt(value || "yes", true);
        else
            promptCard.submit();
    }

    function focusPage() {
        if (currentPage && currentPage.front)
            currentPage.front.forceActiveFocus();
        else
            pageHost.forceActiveFocus();
    }

    function setMode(m) {
        if (m === mode)
            return;
        if (mode === "hint")
            hintLayer.stop();
        if (mode === "command")
            commandBar.close();
        overview.shown = false;
        sitePanel.shown = false;
        if (m === "prompt" || m === "yesno") {
            enterPrompt();
            return;
        }
        mode = m;
        if ((m === "insert" || m === "passthrough") && currentPage)
            currentPage.typed = true;
        if (m !== "command")
            focusPage();
    }

    function leaveMode() {
        if (mode === "yesno" || mode === "prompt") {
            finishPrompt("", false);
            return;
        }
        if (mode === "insert" && currentPage)
            currentPage.run("document.activeElement && document.activeElement.blur()", 1);
        setMode("normal");
    }

    function clear() {
        menu.hide();
        tip.hide();
        keychain = "";
        countText = "";
        if (currentPage && currentPage.search !== "")
            currentPage.find("", false);
        notices.clear();
        browser.downloadAction("clear");
        if (fullscreen)
            setFullscreen(false);
    }

    function toggleOverview() {
        if (overview.shown) {
            setMode("normal");
            return;
        }
        setMode("overview");
        overview.open();
    }

    function toggleSite() {
        if (sitePanel.shown || !currentPage || !currentPage.host) {
            setMode("normal");
            return;
        }
        setMode("site");
        sitePanel.open(currentPage);
    }

    function openCommand(text) {
        if (mode === "hint")
            hintLayer.stop();
        mode = "command";
        commandBar.open(text);
    }

    function setFullscreen(on) {
        if (on === fullscreen)
            return;
        if (on) {
            windowedVisibility = visibility === Window.FullScreen ? Window.Windowed : visibility;
            fullscreen = true;
            showFullScreen();
        } else {
            fullscreen = false;
            visibility = windowedVisibility;
            if (currentPage && currentPage.view && currentPage.view.isFullScreen)
                currentPage.view.fullScreenCancelled();
        }
    }

    function press(key) {
        if (mode === "hint") {
            hintLayer.press(key);
            return;
        }
        if (mode === "overview") {
            overview.press(key);
            return;
        }
        if (mode === "site") {
            sitePanel.press(key);
            return;
        }
        const table = Core.bindings[mode] || {};
        if (mode === "normal" && keychain === "" && /^[0-9]$/.test(key) && !(key === "0" && countText === "")) {
            countText += key;
            return;
        }
        const chain = keychain + key;
        if (table[chain] !== undefined) {
            const count = countText ? parseInt(countText) : 0;
            keychain = "";
            countText = "";
            commands.run(table[chain], count);
            return;
        }
        for (const k in table) {
            if (k.length > chain.length && k.startsWith(chain)) {
                keychain = chain;
                return;
            }
        }
        keychain = "";
        if (chain !== key && table[key] !== undefined) {
            const count = countText ? parseInt(countText) : 0;
            countText = "";
            commands.run(table[key], count);
            return;
        }
        countText = "";
    }

    function pageLoadStarted(page) {
        if (page === currentPage && mode === "insert")
            setMode("normal");
    }

    function checkInsert() {
        const page = currentPage;
        if (!page || !page.front || mode === "command" || mode === "prompt" || mode === "yesno" || mode === "hint" || mode === "passthrough")
            return;
        page.call("focus", [], state => {
            if (state === "edit")
                setMode("insert");
            else if (state === "frame")
                checkFrames(page);
            else if (mode === "insert")
                setMode("normal");
        });
    }

    function checkFrames(page) {
        const frame = page.front.mainFrame;
        if (!frame || !frame.children)
            return;
        const code = "(" + page.js("focus") + ")()";
        let pending = 0;
        let found = false;
        const visit = f => {
            for (const child of f.children) {
                pending++;
                child.runJavaScript(code, 1, r => {
                    pending--;
                    if (r === "edit" && !found) {
                        found = true;
                        setMode("insert");
                    }
                    if (pending === 0 && !found && mode === "insert")
                        setMode("normal");
                });
                visit(child);
            }
        };
        visit(frame);
    }

    function startHints(group, target, args, opts) {
        const page = currentPage;
        if (!page)
            return;
        if (mode === "command")
            commandBar.close();
        const begin = list => {
            if (!list || list.length === 0) {
                message("error", "No elements found");
                return;
            }
            if (opts.first) {
                followHint(page, list[0], 0, target, args, opts);
                return;
            }
            mode = "hint";
            hintLayer.start(list, page.blank ? 1 : page.zoom, target, args, opts, page);
        };
        page.call("hints", [group], begin);
    }

    function hintCentre(hint, zoom) {
        const x = (hint.x + Math.min(hint.w / 2, 12)) * zoom;
        const y = (hint.y + hint.h / 2) * zoom;
        return hintLayer.mapToItem(win.contentItem, x, y);
    }

    function followHint(page, hint, index, target, args, opts) {
        const zoom = page.blank ? 1 : page.zoom;
        const href = hint.href || "";
        switch (target) {
        case "normal":
            if (hint.editable) {
                const c = hintCentre(hint, zoom);
                Input.click(win, c.x, c.y, 1);
                page.run("(function (i) { const el = window.__velaHints[i]; if (el && document.activeElement !== el) el.focus(); })(" + index + ")", 1);
                setMode("insert");
            } else {
                const c = hintCentre(hint, zoom);
                Input.click(win, c.x, c.y, 1);
                Qt.callLater(checkInsert);
            }
            return;
        case "tab":
        case "tab-fg":
        case "tab-bg":
        case "window":
            if (href)
                commands.open(href, target === "window" ? "window" : target, {
                    related: true
                });
            else {
                const c = hintCentre(hint, zoom);
                Input.click(win, c.x, c.y, 2);
            }
            return;
        case "split":
            if (href)
                splitOpen(href);
            else
                message("error", "Not a link");
            return;
        case "yank":
        case "yank-primary":
            Sys.copy(href || hint.text, target === "yank-primary");
            message("info", "Yanked " + (href || hint.text));
            return;
        case "hover":
            {
                const c = hintCentre(hint, zoom);
                Input.hover(win, c.x, c.y);
                return;
            }
        case "fill":
            commands.run("cmd-set-text " + args, 0, {
                hintUrl: href
            });
            return;
        case "userscript":
            commands.run("spawn --userscript " + args, 0, {
                hintUrl: href
            });
            return;
        case "spawn":
            commands.run("spawn " + args, 0, {
                hintUrl: href
            });
            return;
        case "run":
            commands.run(args, 0, {
                hintUrl: href
            });
            return;
        }
        message("error", "Unknown hint target " + target);
    }

    function newWindowRequested(page, request) {
        const background = request.destination === WebEngineNewWindowRequest.InNewBackgroundTab;
        const created = openTab("", {
            background: background,
            related: true,
            requested: true
        });
        created.ensure();
        request.openIn(created.view);
    }

    function contextMenu(page, request) {
        menu.show(page, request);
    }

    function jsDialog(page, request) {
        const T = JavaScriptDialogRequest;
        const host = page.host || "page";
        switch (request.type) {
        case T.DialogTypeAlert:
            ask({
                kind: "yesno",
                alert: true,
                title: host + " says",
                text: request.message,
                accept: () => request.dialogAccept(),
                reject: () => request.dialogAccept()
            });
            return;
        case T.DialogTypeConfirm:
            ask({
                kind: "yesno",
                title: host + " asks",
                text: request.message,
                accept: v => v === "yes" || v === "always" ? request.dialogAccept() : request.dialogReject(),
                reject: () => request.dialogReject()
            });
            return;
        case T.DialogTypePrompt:
            ask({
                kind: "text",
                title: host + " asks",
                text: request.message,
                value: request.defaultText,
                accept: v => request.dialogAccept(v),
                reject: () => request.dialogReject()
            });
            return;
        case T.DialogTypeBeforeUnload:
            ask({
                kind: "yesno",
                title: "Leave this page?",
                text: "Changes you made may not be saved",
                accept: v => v === "yes" || v === "always" ? request.dialogAccept() : request.dialogReject(),
                reject: () => request.dialogReject()
            });
            return;
        }
        request.dialogReject();
    }

    function colorDialog(page, request) {
        ask({
            kind: "color",
            title: (page.host || "This page") + " asks for a colour",
            value: request.color.toString(),
            accept: v => request.dialogAccept(v),
            reject: () => request.dialogReject()
        });
    }

    function saveDialog(page, request) {
        const name = request.defaultFileName || "download";
        const path = name.indexOf("/") >= 0 ? name : Sys.downloadDir + "/" + name;
        ask({
            kind: "path",
            title: (page.host || "This page") + " wants to save a file",
            value: path.replace(Sys.home, "~"),
            accept: v => v.trim() ? request.dialogAccept([Sys.expand(v.trim())]) : request.dialogReject(),
            reject: () => request.dialogReject()
        });
    }

    function authDialog(page, request) {
        ask({
            kind: "login",
            title: "Sign in to " + (request.proxyHost || request.url.toString().replace(/^[a-z]+:\/\/([^\/]+).*$/i, "$1")),
            text: request.realm,
            accept: v => request.dialogAccept(v.user, v.password),
            reject: () => request.dialogReject()
        });
    }

    function certificateError(page, error) {
        const host = error.url.toString().replace(/^[a-z]+:\/\/([^\/]+).*$/i, "$1");
        if (browser.trustedHosts[host]) {
            error.acceptCertificate();
            return;
        }
        if (!error.overridable) {
            error.rejectCertificate();
            message("error", "Certificate error on " + host + ": " + error.description);
            return;
        }
        error.defer();
        ask({
            kind: "yesno",
            title: "Certificate error on " + host,
            text: error.description + "\nLoad it anyway?",
            accept: v => {
                if (v === "yes" || v === "always") {
                    browser.trustHost(host);
                    error.acceptCertificate();
                } else
                    error.rejectCertificate();
            },
            reject: () => error.rejectCertificate()
        });
    }

    readonly property var permissionNames: {
        const P = WebEnginePermission;
        const names = {};
        names[P.PermissionType.Geolocation] = "Your location";
        names[P.PermissionType.MediaAudioCapture] = "Your microphone";
        names[P.PermissionType.MediaVideoCapture] = "Your camera";
        names[P.PermissionType.MediaAudioVideoCapture] = "Your camera and microphone";
        names[P.PermissionType.DesktopVideoCapture] = "Your screen";
        names[P.PermissionType.DesktopAudioVideoCapture] = "Your screen and audio";
        names[P.PermissionType.MouseLock] = "To lock the pointer";
        names[P.PermissionType.Notifications] = "To show notifications";
        names[P.PermissionType.ClipboardReadWrite] = "Your clipboard";
        names[P.PermissionType.LocalFontsAccess] = "Your fonts";
        return names;
    }

    function permission(page, perm) {
        const P = WebEnginePermission;
        const type = perm.permissionType;
        if (type === P.PermissionType.ClipboardReadWrite || type === P.PermissionType.MouseLock) {
            perm.grant();
            return;
        }
        const origin = perm.origin.toString();
        const feature = String(type);
        const grant = () => {
            if (type === P.PermissionType.MediaAudioCapture || type === P.PermissionType.MediaVideoCapture || type === P.PermissionType.MediaAudioVideoCapture)
                page.capturing = true;
            perm.grant();
        };
        const stored = Store.permission(origin, feature);
        if (stored === true) {
            grant();
            return;
        }
        if (stored === false) {
            perm.deny();
            return;
        }
        ask({
            kind: "yesno",
            permission: true,
            title: origin.replace(/^[a-z]+:\/\//i, "").replace(/\/$/, "") + " wants",
            text: permissionNames[type] ?? "A permission",
            accept: v => {
                if (v === "always")
                    Store.remember(origin, feature, true);
                if (v === "never")
                    Store.remember(origin, feature, false);
                if (v === "yes" || v === "always")
                    grant();
                else
                    perm.deny();
            },
            reject: () => perm.deny()
        });
    }

    function desktopMedia(page, request) {
        const screens = request.screensModel.rowCount();
        const windows = request.windowsModel.rowCount();
        if (screens === 0 && windows === 0) {
            request.cancel();
            message("error", "No screen to share, PipeWire capture is unavailable");
            return;
        }
        ask({
            kind: "yesno",
            title: (page.host || "This page") + " wants",
            text: "To share your screen",
            accept: v => {
                if (v === "yes" || v === "always") {
                    page.capturing = true;
                    if (screens > 0)
                        request.selectScreen(request.screensModel.index(0, 0));
                    else
                        request.selectWindow(request.windowsModel.index(0, 0));
                } else
                    request.cancel();
            },
            reject: () => request.cancel()
        });
    }

    function tooltip(page, request) {
        if (request.type === TooltipRequest.Hide)
            tip.hide();
        else
            tip.show(request.text, request.x * page.zoom + page.x, request.y * page.zoom);
    }

    function reader(page) {
        if (!page || !page.view)
            return;
        if (page.url.startsWith("vela://reader")) {
            if (page.view.canGoBack)
                page.view.goBack();
            return;
        }
        page.run(Sys.readability + "\n;(" + page.js("reader") + ")()", 1, article => {
            if (!article) {
                message("error", "No article found on this page");
                return;
            }
            page.load(Pages.reader(article));
        });
    }

    readonly property var status: ({
            mode: mode,
            selection: false,
            keys: countText + keychain,
            url: currentPage ? (currentPage.hovered || currentPage.url) : "",
            urlType: !currentPage ? "normal" : currentPage.hovered ? "hover" : currentPage.error ? "error" : currentPage.url.startsWith("https://") ? "success_https" : currentPage.url.startsWith("http://") ? "success" : "normal",
            scroll: currentPage ? currentPage.scrollPerc : 0,
            back: currentPage ? currentPage.canBack : false,
            forward: currentPage ? currentPage.canForward : false,
            tab: currentIndex + 1,
            tabs: tabs.count,
            match: currentPage && currentPage.match ? currentPage.match : null,
            loading: currentPage ? currentPage.loading : false,
            progress: currentPage ? currentPage.progress : 0,
            private: isPrivate
        })

    onStatusChanged: {
        if (active)
            Bridge.status(status);
    }
    onActiveChanged: {
        if (active) {
            browser.lastWindow = win;
            Bridge.status(status);
        }
    }
    onClosing: browser.windowClosed(win)

    Component.onCompleted: Input.attach(win)

    Connections {
        target: Input
        function onPressed(window, key) {
            if (window === win)
                win.press(key);
        }
        function onClicked(window) {
            if (window === win)
                clickCheck.restart();
        }
    }

    Connections {
        target: Sys
        function onCommand(id, line) {
            if (id === win.winId)
                win.commands.run(line, 0);
        }
    }

    Timer {
        id: clickCheck
        interval: 60
        onTriggered: win.checkInsert()
    }

    Commands {
        id: commandsObj
        win: win
        browser: win.browser
    }

    Rectangle {
        anchors.fill: parent
        color: Theme.alpha(Theme.bgDim, Theme.flat)
    }

    TabStrip {
        id: strip
        win: win
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: win.showTabs && !win.fullscreen ? implicitHeight : 0
        visible: height > 0
    }

    Item {
        id: pageFrame

        anchors.fill: parent
        anchors.topMargin: win.fullscreen ? 0 : strip.height + (win.showTabs ? 0 : Theme.inset)
        anchors.leftMargin: win.fullscreen ? 0 : Theme.inset
        anchors.rightMargin: win.fullscreen ? 0 : Theme.inset
        anchors.bottomMargin: win.fullscreen ? 0 : Theme.inset

        Item {
            id: pageHost
            anchors.fill: parent
            layer.enabled: Theme.radius > 0 && !win.fullscreen
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: mask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }

            MouseArea {
                z: 5
                visible: win.splitShown
                x: win.currentUid === win.rightUid ? 0 : win.splitX + Theme.inset
                width: win.currentUid === win.rightUid ? win.splitX : parent.width - x
                height: parent.height
                acceptedButtons: Qt.AllButtons
                onPressed: mouse => {
                    win.select(win.partnerUid);
                    mouse.accepted = false;
                }
            }

            Rectangle {
                z: 9
                visible: win.splitShown
                x: win.currentPage ? win.currentPage.x : 0
                width: win.currentPage ? win.currentPage.width : 0
                height: parent.height
                radius: Theme.radius
                color: "transparent"
                border.width: 2
                border.color: Theme.raw(Theme.accent, 0.7)
            }

            Rectangle {
                z: 10
                x: win.currentPage ? win.currentPage.x : 0
                width: (win.currentPage ? win.currentPage.width : parent.width) * (win.currentPage ? Math.max(0.04, win.currentPage.progress / 100) : 0)
                height: 2
                color: Theme.accent
                opacity: win.currentPage && win.currentPage.loading && !win.fullscreen ? 1 : 0
                visible: opacity > 0

                Behavior on width {
                    NumberAnimation {
                        duration: Motion.glide
                        easing.type: Motion.curve
                    }
                }
                Behavior on opacity {
                    NumberAnimation {
                        duration: Motion.exit
                    }
                }
            }
        }

        Item {
            id: mask
            anchors.fill: parent
            visible: false
            layer.enabled: true
            layer.smooth: true

            Rectangle {
                width: win.splitX
                height: parent.height
                radius: Theme.radius
            }

            Rectangle {
                x: win.splitX + Theme.inset
                width: Math.max(0, parent.width - x)
                height: parent.height
                radius: Theme.radius
            }
        }

        Item {
            anchors.fill: parent
            visible: !win.fullscreen

            Rectangle {
                width: win.splitX
                height: parent.height
                radius: Theme.radius
                color: "transparent"
                border.width: 1
                border.color: Theme.border
            }

            Rectangle {
                visible: win.splitShown
                x: win.splitX + Theme.inset
                width: Math.max(0, parent.width - x)
                height: parent.height
                radius: Theme.radius
                color: "transparent"
                border.width: 1
                border.color: Theme.border
            }
        }

        MouseArea {
            id: divider

            visible: win.splitShown
            x: win.splitX - 4
            width: Theme.inset + 8
            height: parent.height
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.SplitHCursor
            onPositionChanged: mouse => {
                if (pressed)
                    win.setSplitRatio((mapToItem(pageHost, mouse.x, 0).x - Theme.inset / 2) / (pageHost.width - Theme.inset));
            }
            onDoubleClicked: win.setSplitRatio(0.5)

            Rectangle {
                anchors.centerIn: parent
                width: 3
                height: 40
                radius: 1.5
                color: divider.containsMouse || divider.pressed ? Theme.accent : Theme.fgMuted

                Behavior on color {
                    ColorAnimation {
                        duration: Motion.glide
                    }
                }
            }
        }

        Rectangle {
            id: dropZone

            readonly property var hint: win.dropTarget && win.dropTarget.kind === "split" ? win.dropTarget : null
            property string side: "right"

            onHintChanged: {
                if (hint)
                    side = hint.side;
            }
            x: side === "left" ? 0 : win.splitShown ? win.splitX + Theme.inset : Math.round((parent.width + Theme.inset) / 2)
            width: win.splitShown ? (side === "left" ? win.splitX : parent.width - win.splitX - Theme.inset) : Math.round((parent.width - Theme.inset) / 2)
            height: parent.height
            radius: Theme.radius
            color: Theme.raw(Theme.accent, 0.12)
            border.width: 2
            border.color: Theme.raw(Theme.accent, 0.7)
            opacity: hint ? 1 : 0
            visible: opacity > 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Motion.glide
                    easing.type: Motion.curve
                }
            }
            Behavior on x {
                NumberAnimation {
                    duration: Motion.morph
                    easing.type: Motion.curve
                }
            }
        }

        HintLayer {
            id: hintLayer
            x: win.currentPage ? win.currentPage.x : 0
            width: win.currentPage ? win.currentPage.width : parent.width
            height: parent.height
            win: win
        }

        HoverLink {
            readonly property var source: win.currentPage && win.currentPage.hovered ? win.currentPage : win.splitShown && win.partnerPage.hovered ? win.partnerPage : null
            property real paneX: 0
            property real paneWidth: parent.width

            onSourceChanged: {
                if (source) {
                    paneX = source.x;
                    paneWidth = source.width;
                }
            }
            x: paneX + 8
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 8
            url: source ? source.hovered : ""
            maxWidth: paneWidth * 0.6
        }

        Overview {
            id: overview
            anchors.fill: parent
            win: win
        }

        SitePanel {
            id: sitePanel
            win: win
            anchors.horizontalCenter: parent.horizontalCenter
            y: 16
            width: Math.min(440, parent.width - 32)
        }

        Notices {
            id: notices
            browser: win.browser
            anchors.horizontalCenter: parent.horizontalCenter
            y: commandBar.shown ? commandBar.y + commandBar.height + 8 : sitePanel.shown ? sitePanel.y + sitePanel.height + 8 : win.prompt ? promptCard.y + promptCard.height + 8 : 16
            width: Math.min(560, parent.width - 32)

            Behavior on y {
                NumberAnimation {
                    duration: Motion.morph
                    easing.type: Motion.curve
                }
            }
        }

        PromptCard {
            id: promptCard
            win: win
            anchors.horizontalCenter: parent.horizontalCenter
            y: 16
            width: Math.min(560, parent.width - 32)
        }

        CommandBar {
            id: commandBar
            win: win
            anchors.horizontalCenter: parent.horizontalCenter
            y: 10
            width: Math.min(900, parent.width - 24)
            maxHeight: parent.height - 40
        }

        WhichKey {
            win: win
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 16
            maxWidth: Math.min(900, parent.width - 32)
        }

        Tooltip {
            id: tip
        }

        ContextMenu {
            id: menu
            anchors.fill: parent
            win: win
        }
    }

    DropArea {
        anchors.fill: parent
        enabled: win.browser.dragUid !== ""
        keys: ["application/x-vela-tab"]

        function update(x, y) {
            const from = win.browser.windowOf(win.browser.dragUid);
            win.dropTarget = from && from.isPrivate === win.isPrivate ? win.dropHint(win.browser.dragUid, x, y) : null;
        }

        onEntered: drag => {
            win.browser.dragOver = win;
            update(drag.x, drag.y);
        }
        onPositionChanged: drag => update(drag.x, drag.y)
        onExited: {
            win.dropTarget = null;
            if (win.browser.dragOver === win)
                win.browser.dragOver = null;
        }
        onDropped: drop => {
            win.browser.dropPlan = {
                win: win,
                hint: win.dropTarget
            };
            win.dropTarget = null;
            drop.accept(Qt.MoveAction);
        }
    }
}
