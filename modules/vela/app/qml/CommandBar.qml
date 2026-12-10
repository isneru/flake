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
        Store.pushCommand(line);
        close();
        if (line.startsWith("/"))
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

    function refresh() {
        const text = input.text;
        selected = -1;
        const out = [];
        const add = (name, items) => {
            if (!items.length)
                return;
            out.push({
                header: true,
                title: name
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
            for (const g of Store.complete(query, 80)) {
                if (cmd === "bookmark-load" && g.name !== "bookmarks")
                    continue;
                add(g.name, g.items.map(it => ({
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
            add("tabs", win.browser.allTabs().filter(t => words.every(w => (t.title + " " + t.url).toLowerCase().indexOf(w) >= 0)).map(t => ({
                        title: mark(t.title, words),
                        detail: mark(t.url, words),
                        index: t.label,
                        fill: prefix + t.label,
                        remove: {
                            kind: "tab",
                            key: t.uid,
                            window: t.window
                        }
                    })));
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
        if (r.kind === "history")
            Store.forget(r.key);
        else if (r.kind === "quickmark")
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
        border.color: Theme.border
        clip: true

        Item {
            id: field

            width: parent.width
            height: Theme.size + 24

            Text {
                id: modeLabel
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                text: input.text.startsWith("/") || input.text.startsWith("?") ? "find" : bar.kind === "open" ? "go" : "run"
                color: Theme.accent
                font.family: Theme.sans
                font.pixelSize: Theme.sizeSmall
                font.weight: Font.Medium
            }

            TextInput {
                id: input

                anchors.left: modeLabel.right
                anchors.leftMargin: 12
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
                    anchors.leftMargin: 16
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4
                    text: row.modelData.header ? row.modelData.title : ""
                    color: Theme.fgMuted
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

                    Text {
                        id: title
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, parent.width * (row.modelData.detail ? 0.45 : 0.9))
                        text: row.modelData.header ? "" : row.modelData.title
                        textFormat: Text.StyledText
                        elide: Text.ElideRight
                        color: row.active ? Theme.fg : Theme.fgDim
                        font.family: Theme.sans
                        font.pixelSize: Theme.sizeSmall
                    }

                    Text {
                        anchors.left: title.right
                        anchors.leftMargin: 16
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.modelData.header ? "" : (row.modelData.detail || "")
                        textFormat: Text.StyledText
                        elide: Text.ElideRight
                        color: Theme.fgMuted
                        font.family: Theme.mono
                        font.pixelSize: Theme.sizeTiny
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
