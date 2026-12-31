import QtQuick
import Quickshell
import Quickshell.Io
import "root:/singletons"

Scope {
    id: root

    readonly property var levels: ["notes", "topics"]
    property var books: []
    property var topics: ({})

    function rows(lv) {
        if (lv.key === "notes")
            return root.books.map(b => ({ key: b, label: b, menu: "topics", title: b + " topic", args: { book: b } }));
        return (root.topics[lv.book] ?? []).map(t => ({ key: t, label: t }));
    }

    function typed(lv, q) {
        const text = q.trim();
        if (lv.key === "notes")
            return [{ key: "new", label: "new notebook " + Menu.name(text), menu: "topics", title: text + " topic", args: { book: text } }];
        return [{ key: "new:" + text, label: "new topic " + Menu.name(text) }];
    }

    function busy(lv) {
        return lv.key === "notes" ? booksProc.running : topicsProc.running;
    }

    function emptyText(lv) {
        return lv.key === "notes" ? "no notebooks" : "no topics";
    }

    function enter(lv) {
        if (lv.key === "notes") {
            booksProc.running = true;
            return;
        }
        topicsProc.book = lv.book;
        topicsProc.running = true;
    }

    function run(lv, it) {
        if (lv.key !== "topics")
            return;
        const k = it.key;
        PaletteState.close();
        Quickshell.execDetached(["system-manager", "note", lv.book, k.startsWith("new:") ? k.slice(4) : k]);
    }

    Process {
        id: booksProc
        command: ["system-manager", "note", "--books"]
        stdout: StdioCollector {
            onStreamFinished: root.books = text.split("\n").filter(l => l)
        }
    }

    Process {
        id: topicsProc
        property string book
        command: ["system-manager", "note", "--topics", topicsProc.book]
        stdout: StdioCollector {
            onStreamFinished: {
                const next = Object.assign({}, root.topics);
                next[topicsProc.book] = text.split("\n").filter(l => l);
                root.topics = next;
            }
        }
    }
}
