import QtQuick
import Vela.Core

Item {
    id: bar

    required property var win
    property real maxHeight: 600
    property alias text: input.text
    property bool shown: false
    property real t: shown ? 1 : 0
    property var rows: []
    property int selected: -1
    property int history: -1
    property string typed: ""
    property bool filling: false
    property string kind: ""

    readonly property int rowHeight: Theme.sizeSmall + 18
    readonly property int headerHeight: Theme.sizeTiny + 16
    readonly property int pad: 16
    readonly property int titleX: pad + (rows.some(r => r.site !== undefined || r.icon) ? 26 : 0)
    property real titleWidth: 0
    readonly property real detailX: titleX + Math.min(titleWidth, width * 0.42) + 28

    onRowsChanged: {
        let w = 0;
        for (const r of rows) {
            if (r.header || !r.detail)
                continue;
            titleMetrics.text = String(r.title).replace(/<[^>]*>/g, "").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&amp;/g, "&");
            w = Math.max(w, titleMetrics.advanceWidth);
        }
        titleWidth = Math.ceil(w);
    }

    TextMetrics {
        id: findMetrics
        text: "Find"
        font.family: Theme.sans
        font.pixelSize: Theme.sizeSmall
        font.weight: Font.Medium
    }

    TextMetrics {
        id: runMetrics
        text: "Run"
        font.family: Theme.sans
        font.pixelSize: Theme.sizeSmall
        font.weight: Font.Medium
    }

    TextMetrics {
        id: titleMetrics
        font.family: Theme.sans
        font.pixelSize: Theme.sizeSmall
    }

    visible: t > 0
    height: card.height
    opacity: t
    transform: Translate {
        y: Math.round((1 - bar.t) * -Motion.shift)
    }

    Behavior on t {
        NumberAnimation {
            duration: bar.shown ? Motion.enter : Motion.exit
            easing.type: Motion.curve
        }
    }

    function open(value) {
        shown = true;
        selected = -1;
        history = -1;
        filling = true;
        input.text = value;
        filling = false;
        input.cursorPosition = value.length;
        input.forceActiveFocus();
        refresh();
    }

    function close() {
        if (!shown)
            return;
        shown = false;
        rows = [];
        selected = -1;
        if (win.mode === "command") {
            win.mode = "normal";
            win.focusPage();
        }
    }

    function accept() {
        const line = input.text;
        const row = rows[selected];
        Store.pushCommand(line);
        close();
        if (row && row.run && row.fill === line)
            row.run();
        else if (line.startsWith("/"))
            win.commands.run("search " + line.slice(1), 0);
        else if (line.startsWith("?")) {
            if (win.currentPage)
                win.currentPage.find(line.slice(1), true);
        } else
            win.commands.run(line.replace(/^:/, ""), 0);
    }

    function esc(s) {
        return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }

    function mark(s, words) {
        const text = String(s).slice(0, 300);
        if (!words.length)
            return esc(text);
        const lower = text.toLowerCase();
        const hits = new Uint8Array(text.length);
        for (const w of words) {
            let i = lower.indexOf(w);
            while (w && i >= 0) {
                hits.fill(1, i, i + w.length);
                i = lower.indexOf(w, i + w.length);
            }
        }
        let out = "";
        let start = 0;
        for (let i = 1; i <= text.length; i++) {
            if (i < text.length && hits[i] === hits[start])
                continue;
            const part = esc(text.slice(start, i));
            out += hits[start] ? "<font color='" + Theme.accent + "'>" + part + "</font>" : part;
            start = i;
        }
        return out;
    }

    function keysFor(name) {
        const table = Core.bindings.normal || {};
        return Object.keys(table).filter(k => table[k] === name).sort((a, b) => (a[0] === "<") - (b[0] === "<") || a.length - b.length).slice(0, 3).map(k => k === " " ? "Space" : k.replace(/^<(.+)>$/, "$1"));
    }

    function best(query, words, text, go) {
        const c = win.commands;
        const search = {
            title: mark(query, []),
            detail: "Search Google",
            prose: true,
            icon: "\ue151",
            fill: text,
            run: () => go(c.searchUrl + encodeURIComponent(query))
        };
        const engine = c.engine(query);
        if (engine)
            return [
                {
                    title: mark(engine.query, []),
                    detail: "Search " + engine.name,
                    prose: true,
                    site: engine.url,
                    fill: text,
                    run: () => go(engine.url)
                },
                search
            ];
        const url = c.resolve(query);
        if (!url.startsWith(c.searchUrl))
            return [
                {
                    title: mark(Store.quickmarks[query] !== undefined ? query : c.pretty(url), words),
                    detail: Store.quickmarks[query] !== undefined ? esc(url) : "Open",
                    prose: Store.quickmarks[query] === undefined,
                    site: url,
                    fill: text,
                    run: () => go(url)
                }
            ];
        const site = query.length > 1 && words.length === 1 ? Store.siteFor(query) : {};
        if (!site.url)
            return [search];
        return [
            {
                title: mark(site.host, words),
                detail: "Open",
                prose: true,
                site: site.url,
                fill: text,
                run: () => go(site.url)
            },
            search
        ];
    }

    function tabRows(tabs, words, prefix) {
        return tabs.filter(t => words.every(w => (t.title + " " + t.url).toLowerCase().indexOf(w) >= 0)).map(t => ({
                    title: mark(t.title, words),
                    detail: mark(t.url, words),
                    site: t.url,
                    index: t.label,
                    fill: prefix + t.label,
                    remove: {
                        kind: "tab",
                        key: t.uid,
                        window: t.window
                    }
                }));
    }

    function refresh() {
        const text = input.text;
        selected = -1;
        const out = [];
        const add = (name, items) => {
            if (!items.length)
                return;
            out.push({
                header: true,
                title: name[0].toUpperCase() + name.slice(1)
            });
            for (const it of items)
                out.push(it);
        };
        if (!text.startsWith(":")) {
            rows = [];
            kind = "";
            return;
        }
        const body = text.slice(1);
        const m = /^(\S*)(\s+)?([\s\S]*)$/.exec(body);
        const cmd = m[1];
        if (m[2] === undefined) {
            const words = cmd ? [cmd.toLowerCase()] : [];
            kind = "command";
            add("commands", win.commands.commandNames().filter(n => n.indexOf(cmd) >= 0).map(n => ({
                        title: mark(n, words),
                        detail: esc(win.commands.help[n]),
                        keys: keysFor(n),
                        fill: ":" + n + " "
                    })));
            rows = out;
            return;
        }
        const arg = m[3];
        const fm = /^((?:\s*-[a-zA-Z]+\b)*\s*)([\s\S]*)$/.exec(arg);
        const prefix = ":" + cmd + " " + fm[1].replace(/^\s+/, "");
        const query = fm[2];
        const words = query.toLowerCase().split(/\s+/).filter(w => w);
        kind = cmd;
        switch (cmd) {
        case "open":
        case "bookmark-load":
            const open = {};
            if (cmd === "open" && words.length && !/\s;;\s/.test(query)) {
                const f = win.commands.flags(fm[1], ["-t", "-b", "-w", "-p", "-s", "-r", "-T"]);
                const go = url => win.commands.open(url, win.commands.openTarget(f), {
                        related: f["-r"]
                    });
                out.push(...best(query.trim(), words, text, go));
                selected = 0;
                const tabs = f["-p"] ? [] : win.browser.allTabs().filter(t => t.uid !== win.currentUid && t.private === win.isPrivate);
                const found = tabRows(tabs, words, prefix).slice(0, 5);
                for (const row of found) {
                    row.fill = prefix + row.site;
                    row.run = () => win.browser.showTab(win, win.browser.windows[row.remove.window], row.remove.key);
                    open[row.site] = true;
                }
                add("open tabs", found);
            }
            for (const g of Store.complete(query, 80)) {
                if (cmd === "bookmark-load" && g.name !== "bookmarks")
                    continue;
                add(g.name, g.items.filter(it => g.name !== "history" || !open[it.url]).map(it => ({
                            site: it.url,
                            title: mark(g.name === "quickmarks" ? it.key : (it.title || it.url), words),
                            detail: mark(it.url, words),
                            fill: prefix + (g.name === "quickmarks" ? it.key : it.url),
                            remove: g.name === "history" ? {
                                kind: "history",
                                key: it.url
                            } : g.name === "quickmarks" ? {
                                kind: "quickmark",
                                key: it.key
                            } : {
                                kind: "bookmark",
                                key: it.url
                            }
                        })));
            }
            break;
        case "tab-select":
            add("tabs", tabRows(win.browser.allTabs(), words, prefix));
            break;
        case "split-tab":
            {
                const own = [];
                for (let i = 0; i < win.tabs.count; i++) {
                    const t = win.tabs.get(i);
                    if (t.uid !== win.currentUid && words.every(w => (t.title + " " + t.url).toLowerCase().indexOf(w) >= 0))
                        own.push({
                            title: mark(t.title, words),
                            detail: mark(t.url, words),
                            site: t.url,
                            index: String(i + 1),
                            fill: prefix + (i + 1)
                        });
                }
                add("tabs", own);
                break;
            }
        case "quickmark-load":
        case "quickmark-del":
            {
                const marks = Store.quickmarks;
                add("quickmarks", Object.keys(marks).filter(k => words.every(w => (k + " " + marks[k]).toLowerCase().indexOf(w) >= 0)).map(k => ({
                            title: mark(k, words),
                            detail: mark(marks[k], words),
                            site: marks[k],
                            fill: prefix + k
                        })));
                break;
            }
        case "bookmark-del":
            {
                const books = Store.bookmarks;
                add("bookmarks", Object.keys(books).filter(k => words.every(w => (k + " " + books[k]).toLowerCase().indexOf(w) >= 0)).map(k => ({
                            title: mark(books[k] || k, words),
                            detail: mark(k, words),
                            fill: prefix + k
                        })));
                break;
            }
        case "group":
        case "group-close":
        case "group-collapse":
            add("groups", Object.keys(win.groups).filter(k => words.every(w => k.toLowerCase().indexOf(w) >= 0)).map(k => ({
                        title: mark(k, words),
                        detail: "",
                        fill: prefix + k
                    })));
            break;
        case "hint":
            add("groups", ["all", "links", "images", "inputs"].filter(k => k.startsWith(query)).map(k => ({
                        title: k,
                        detail: "",
                        fill: prefix + k + " "
                    })));
            break;
        case "spawn":
            break;
        }
        rows = out;
    }

    function move(delta) {
        if (!rows.length)
            return;
        let i = selected;
        for (let n = 0; n < rows.length; n++) {
            i = i + delta;
            if (i < 0)
                i = rows.length - 1;
            if (i >= rows.length)
                i = 0;
            if (!rows[i].header)
                break;
        }
        selected = i;
        list.positionViewAtIndex(i, ListView.Contain);
        filling = true;
        input.text = rows[i].fill;
        filling = false;
        input.cursorPosition = input.text.length;
    }

    function walkHistory(delta) {
        const hist = Store.commandHistory;
        if (!hist.length)
            return;
        if (history === -1)
            typed = input.text;
        let i = history === -1 ? hist.length : history;
        do {
            i += delta;
        } while (i >= 0 && i < hist.length && !hist[i].startsWith(typed))
        if (i < 0)
            return;
        filling = true;
        if (i >= hist.length) {
            history = -1;
            input.text = typed;
        } else {
            history = i;
            input.text = hist[i];
        }
        filling = false;
        input.cursorPosition = input.text.length;
        refresh();
    }

    function removeSelected() {
        if (selected < 0)
            return;
        const r = rows[selected].remove;
        if (!r)
            return;
        if (r.kind === "history") {
            Store.forget(r.key);
            Thumbs.forget(r.key);
        } else if (r.kind === "quickmark")
            Store.dropQuickmark(r.key);
        else if (r.kind === "bookmark")
            Store.toggleBookmark(r.key, "");
        else if (r.kind === "tab")
            win.browser.closeTabAnywhere(r.window, r.key);
        const keep = selected;
        filling = true;
        input.text = typed || input.text;
        filling = false;
        refresh();
        selected = Math.min(keep, rows.length - 1);
    }

    Rectangle {
        id: card

        width: parent.width
        height: field.height + (list.count ? Math.min(list.contentHeight + 8, bar.maxHeight - field.height) : 0)
        radius: Theme.radius
        color: Theme.bgDim
        border.width: 1
        border.color: Theme.edge
        clip: true

        Item {
            id: field

            width: parent.width
            height: Theme.size + 24

            Text {
                id: modeLabel
                anchors.left: parent.left
                anchors.leftMargin: bar.pad
                anchors.baseline: input.baseline
                text: input.text.startsWith("/") || input.text.startsWith("?") ? "Find" : bar.kind === "open" ? "Go" : "Run"
                color: Theme.accent
                font.family: Theme.sans
                font.pixelSize: Theme.sizeSmall
                font.weight: Font.Medium
            }

            TextInput {
                id: input

                anchors.left: parent.left
                anchors.leftMargin: bar.pad + Math.ceil(Math.max(findMetrics.advanceWidth, runMetrics.advanceWidth)) + 12
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                clip: true
                color: Theme.fg
                selectionColor: Theme.accent
                selectedTextColor: Theme.bg
                font.family: Theme.mono
                font.pixelSize: Theme.size
                selectByMouse: true

                onTextChanged: {
                    if (!bar.filling) {
                        bar.history = -1;
                        bar.typed = text;
                        bar.refresh();
                    }
                    if (bar.shown && text === "")
                        bar.close();
                }

                Keys.onPressed: event => {
                    const ctrl = event.modifiers & Qt.ControlModifier;
                    if (event.key === Qt.Key_Escape) {
                        bar.close();
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        bar.accept();
                    } else if (event.key === Qt.Key_Tab || (ctrl && event.key === Qt.Key_N)) {
                        bar.move(1);
                    } else if (event.key === Qt.Key_Backtab || (ctrl && event.key === Qt.Key_P)) {
                        bar.move(-1);
                    } else if (event.key === Qt.Key_Up) {
                        bar.walkHistory(-1);
                    } else if (event.key === Qt.Key_Down) {
                        bar.walkHistory(1);
                    } else if (ctrl && event.key === Qt.Key_D) {
                        bar.removeSelected();
                    } else if (ctrl && event.key === Qt.Key_W) {
                        const before = text.slice(0, cursorPosition);
                        const cut = before.replace(/[^\s\/:.?=&-]*[\s\/:.?=&-]*$/, "");
                        const keep = cut.length > 0 ? cut : before.replace(/\S*\s*$/, "");
                        text = keep + text.slice(cursorPosition);
                        cursorPosition = keep.length;
                    } else if (ctrl && event.key === Qt.Key_U) {
                        text = text.slice(cursorPosition);
                        cursorPosition = 0;
                    } else if (ctrl && event.key === Qt.Key_A) {
                        cursorPosition = 0;
                    } else if (ctrl && event.key === Qt.Key_E) {
                        cursorPosition = text.length;
                    } else {
                        return;
                    }
                    event.accepted = true;
                }
            }
        }

        Rectangle {
            visible: list.count > 0
            anchors.top: field.bottom
            width: parent.width
            height: 1
            color: Theme.border
        }

        ListView {
            id: list

            anchors.top: field.bottom
            anchors.topMargin: 4
            anchors.left: parent.left
            anchors.right: parent.right
            height: Math.min(contentHeight, bar.maxHeight - field.height - 8)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: bar.rows

            delegate: Item {
                id: row

                required property var modelData
                required property int index
                readonly property bool active: index === bar.selected

                width: list.width
                height: modelData.header ? bar.headerHeight : bar.rowHeight

                Text {
                    visible: row.modelData.header === true
                    anchors.left: parent.left
                    anchors.leftMargin: bar.pad
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4
                    text: row.modelData.header ? row.modelData.title : ""
                    color: Theme.kind
                    font.family: Theme.sans
                    font.pixelSize: Theme.sizeTiny
                    font.weight: Font.Medium
                }

                Rectangle {
                    visible: !row.modelData.header
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    radius: Theme.radius - 4
                    color: row.active ? Theme.bgAlt : rowMouse.containsMouse ? Theme.raw(Theme.bgAlt, 0.5) : "transparent"

                    Rectangle {
                        visible: row.active
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: parent.height - 14
                        radius: 1.5
                        color: Theme.accent
                    }

                    SiteIcon {
                        visible: row.modelData.site !== undefined
                        x: bar.pad - 6
                        anchors.verticalCenter: parent.verticalCenter
                        url: row.modelData.site ?? ""
                    }

                    Text {
                        visible: row.modelData.icon !== undefined
                        x: bar.pad - 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.icon ?? ""
                        color: Theme.fgMuted
                        font.family: Theme.icons
                        font.pixelSize: 16
                    }

                    Text {
                        id: title
                        anchors.left: parent.left
                        anchors.leftMargin: bar.titleX - 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, row.modelData.detail ? bar.detailX - bar.titleX - 28 : parent.width - bar.titleX - 4)
                        text: row.modelData.header ? "" : row.modelData.title
                        textFormat: Text.StyledText
                        elide: Text.ElideRight
                        color: Theme.fg
                        font.family: Theme.sans
                        font.pixelSize: Theme.sizeSmall
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: bar.detailX - 6
                        anchors.right: keyRow.left
                        anchors.rightMargin: keyRow.width > 0 ? 16 : 0
                        anchors.baseline: title.baseline
                        text: row.modelData.header ? "" : (row.modelData.detail || "")
                        textFormat: Text.StyledText
                        elide: Text.ElideRight
                        color: Theme.named
                        font.family: bar.kind === "command" || row.modelData.prose ? Theme.sans : Theme.mono
                        font.pixelSize: Theme.sizeTiny
                    }

                    Row {
                        id: keyRow
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Repeater {
                            model: row.modelData.keys || []

                            Rectangle {
                                id: keyCap

                                required property string modelData

                                width: Math.min(keyText.implicitWidth + 12, 160)
                                height: keyText.implicitHeight + 4
                                radius: 4
                                color: row.active ? Theme.raw(Theme.bg, 0.6) : Theme.raw(Theme.bgAlt, 0.6)
                                border.width: 1
                                border.color: Theme.border

                                Text {
                                    id: keyText
                                    anchors.centerIn: parent
                                    width: Math.min(implicitWidth, 148)
                                    elide: Text.ElideRight
                                    text: keyCap.modelData
                                    textFormat: Text.PlainText
                                    color: row.active ? Theme.fg : Theme.number
                                    font.family: Theme.mono
                                    font.pixelSize: Theme.sizeTiny
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            bar.selected = row.index;
                            bar.filling = true;
                            input.text = row.modelData.fill;
                            bar.filling = false;
                            bar.accept();
                        }
                    }
                }
            }
        }
    }
}
